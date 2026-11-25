"""Automatyczne znalezienie talerza na sztandze (bez stukania).

1. Co ~1 s YOLOE (model z opisem słownym) proponuje kandydatów na talerz.
2. Każdego kandydata śledzimy zgrubnie (niska rozdzielczość, 15 kl./s) w obie strony.
3. Talerz na sztandze = kandydat, który wykonał duży ruch pionowy (rzędu własnej średnicy);
   talerze odłożone w tle stoją w miejscu.

Użycie: uv run auto_plate.py <wideo> [<wideo> ...]
Wypisuje dla każdego wideo: klatka startowa, x, y, r w skali szerokości 540 px
(gotowe do plate_track.py --init ... --start-frame ...).
"""
import argparse
import json
import subprocess
from pathlib import Path

import cv2
import numpy as np

from extract_pose import probe

COARSE_W = 360
COARSE_FPS = 15
FINE_W = 540
NAMES = ["weight plate", "barbell plate", "gym plate"]
OUT = Path(__file__).parent / "out"


def decode(path, width, fps):
    info = probe(path)
    height = int(round(info["h"] * width / info["w"] / 2) * 2)
    cmd = ["ffmpeg", "-v", "error", "-hwaccel", "videotoolbox", "-i", str(path),
           "-vf", f"fps={fps},scale={width}:{height}", "-f", "rawvideo", "-pix_fmt", "bgr24", "-"]
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE)
    size = width * height * 3
    grays, colors = [], {}
    i = 0
    while True:
        buf = proc.stdout.read(size)
        if len(buf) < size:
            break
        f = np.frombuffer(buf, np.uint8).reshape(height, width, 3)
        grays.append(cv2.GaussianBlur(cv2.cvtColor(f, cv2.COLOR_BGR2GRAY), (3, 3), 0))
        if i % fps == 0:
            colors[i] = f.copy()
        i += 1
    proc.wait()
    return grays, colors, info


def track(grays, k0, x, y, r, direction, sx_frac=0.3, sy_frac=0.9, min_score=0.6, max_lost=4):
    """Zgrubne śledzenie wzorca od klatki k0 w jedną stronę. Zwraca {klatka: (x, y, score)}."""
    h, w = grays[0].shape
    half = max(4, int(r * 1.0))
    tx0, ty0 = int(max(0, x - half)), int(max(0, y - half))
    tx1, ty1 = int(min(w, x + half)), int(min(h, y + half))
    if tx1 - tx0 < 8 or ty1 - ty0 < 8:
        return {}
    tpl = grays[k0][ty0:ty1, tx0:tx1].astype(np.float32)
    ox, oy = x - tx0, y - ty0
    th, tw = tpl.shape
    pos = np.array([x, y], float)
    out = {}
    lost = 0
    k = k0 + direction
    while 0 <= k < len(grays) and lost <= max_lost:
        sx, sy = int(r * sx_frac) + 2 * lost, int(r * sy_frac) + 2 * lost
        x0, y0 = int(max(0, pos[0] - ox - sx)), int(max(0, pos[1] - oy - sy))
        x1, y1 = int(min(w, pos[0] - ox + tw + sx)), int(min(h, pos[1] - oy + th + sy))
        win = grays[k][y0:y1, x0:x1].astype(np.float32)
        if win.shape[0] < th or win.shape[1] < tw:
            lost += 1
            k += direction
            continue
        res = cv2.matchTemplate(win, tpl, cv2.TM_CCOEFF_NORMED)
        _, score, _, loc = cv2.minMaxLoc(res)
        if score >= min_score:
            pos = np.array([x0 + loc[0] + ox, y0 + loc[1] + oy])
            out[k] = (pos[0], pos[1], score)
            lost = 0
        else:
            lost += 1
        k += direction
    return out


def plate_shape_ok(poly, person, shape):
    """Obrys talerza to elipsa i nie leży na sylwetce człowieka."""
    if poly is None or len(poly) < 6:
        return False, "brak obrysu"
    mask = np.zeros(shape, np.uint8)
    cv2.fillPoly(mask, [poly.astype(np.int32)], 1)
    area = mask.sum()
    if area < 30:
        return False, "za mały"
    (ex, ey), (ea, eb), ang = cv2.fitEllipse(poly.astype(np.float32))
    ell = np.zeros(shape, np.uint8)
    cv2.ellipse(ell, ((ex, ey), (ea, eb), ang), 1, -1)
    inter = (mask & ell).sum()
    iou = inter / max(1, (mask | ell).sum())
    if iou < 0.80:
        return False, f"kształt nie jest elipsą (IoU {iou:.2f})"
    on_person = (mask & person).sum() / area
    if on_person > 0.5:
        return False, f"leży na człowieku ({on_person:.0%})"
    return True, ""


DET_W = 720       # rozdzielczość klatek do detekcji (małe talerze w szerokich kadrach)
DET_IMGSZ = 1280


def sample_colors(path, every_s=1.0):
    """Kolorowe klatki co every_s sekund w rozdzielczości DET_W."""
    info = probe(path)
    height = int(round(info["h"] * DET_W / info["w"] / 2) * 2)
    cmd = ["ffmpeg", "-v", "error", "-hwaccel", "videotoolbox", "-i", str(path),
           "-vf", f"fps={1 / every_s},scale={DET_W}:{height}", "-f", "rawvideo", "-pix_fmt", "bgr24", "-"]
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE)
    size = DET_W * height * 3
    out = {}
    j = 0
    while True:
        buf = proc.stdout.read(size)
        if len(buf) < size:
            break
        out[int(round(j * every_s * COARSE_FPS))] = np.frombuffer(buf, np.uint8).reshape(height, DET_W, 3).copy()
        j += 1
    proc.wait()
    return out


def find(path: Path, model, debug=False):
    grays, _, info = decode(path, COARSE_W, COARSE_FPS)
    colors = {k: c for k, c in sample_colors(path).items() if k < len(grays)}
    ds = COARSE_W / DET_W  # przeliczenie współrzędnych detekcji na skalę zgrubną
    n = len(grays)
    seeds = []
    dets = {}  # klatka -> lista (x, y, r) wykrytych talerzy
    n_names = len(NAMES)
    for k, img in colors.items():
        r = model.predict(img, conf=0.08, imgsz=DET_IMGSZ, device="mps", verbose=False)[0]
        if r.boxes is None or len(r.boxes) == 0:
            continue
        cls = r.boxes.cls.cpu().numpy().astype(int)
        polys = r.masks.xy if r.masks is not None else [None] * len(cls)
        h, w = img.shape[:2]
        person = np.zeros((h, w), np.uint8)
        for c_, poly in zip(cls, polys):
            if c_ >= n_names and poly is not None and len(poly) >= 3:
                cv2.fillPoly(person, [poly.astype(np.int32)], 1)
        for b, c, c_, poly in zip(r.boxes.xyxy.cpu().numpy(), r.boxes.conf.cpu().numpy(), cls, polys):
            if c_ >= n_names:
                continue
            b = b * ds
            bw, bh = b[2] - b[0], b[3] - b[1]
            # talerz: w miarę okrągły z boku/skosu (wysokość >= szerokości*0,4), nie malutki
            if bh < 0.05 * COARSE_W or bh < 0.4 * bw:
                continue
            ok, why = plate_shape_ok(poly, person, (h, w))
            if debug and not ok:
                print(f"  odrzucony t={k / COARSE_FPS:5.1f}s ({(b[0] + b[2]) / 2:.0f},{(b[1] + b[3]) / 2:.0f}): {why}")
            if not ok:
                continue
            seeds.append((float(c), k, (b[0] + b[2]) / 2, (b[1] + b[3]) / 2, bh / 2))
            dets.setdefault(k, []).append(((b[0] + b[2]) / 2, (b[1] + b[3]) / 2, bh / 2))
    seeds.sort(key=lambda s: -s[0])
    # usuwanie duplikatów (ten sam obiekt w tej samej klatce)
    uniq = []
    for s in seeds:
        if all(not (u[1] == s[1] and abs(u[2] - s[2]) < u[4] and abs(u[3] - s[3]) < u[4]) for u in uniq):
            uniq.append(s)
    uniq = uniq[:25]

    best = None
    for conf, k0, x, y, r in uniq:
        traj = {k0: (x, y, 1.0)}
        traj.update(track(grays, k0, x, y, r, +1))
        traj.update(track(grays, k0, x, y, r, -1))
        ys = np.array([traj[k][1] for k in sorted(traj)])
        xs = np.array([traj[k][0] for k in sorted(traj)])
        amp = (np.percentile(ys, 98) - np.percentile(ys, 2)) / (2 * r)   # ruch pionowy w średnicach
        side = (np.percentile(xs, 98) - np.percentile(xs, 2)) / (2 * r)  # ruch poziomy
        cover = len(traj) / n
        # potwierdzenie: w próbkowanych klatkach w miejscu trajektorii YOLOE też widzi talerz
        ks = [k for k in dets if k in traj] + [k for k in colors if k in traj and k not in dets]
        hits = 0
        for k in ks:
            tx, ty, _ = traj[k]
            if any(np.hypot(dx - tx, dy - ty) < max(0.6 * r, 8) and 0.6 < dr / r < 1.6
                   for dx, dy, dr in dets.get(k, [])):
                hits += 1
        support = hits / max(1, len(ks))
        # ruch głównie pionowy; im większy i dłużej śledzony, tym lepiej
        score = amp * min(1.0, cover * 3) * (1.0 if side < amp else 0.3) * (0.5 + conf) * support * np.sqrt(r)  # większy (bliższy) talerz = dokładniejszy pomiar
        if debug:
            print(f"  kandydat conf={conf:.2f} t={k0 / COARSE_FPS:5.1f}s r={r:4.0f} "
                  f"ruch pion={amp:.2f} poz={side:.2f} pokrycie={cover:.2f} potw.={support:.2f} -> {score:.2f}")
        if amp >= 0.35 and support >= 0.3 and (best is None or score > best[0]):
            best = (score, traj, r, conf)
    if best is None:
        return None
    _, traj, r, conf = best
    k_first = min(traj)
    x, y, _ = traj[k_first]
    s = FINE_W / COARSE_W
    fps = info["fps"]
    return dict(start_frame=int(round(k_first / COARSE_FPS * fps)), x=x * s, y=y * s, r=r * s,
                t=k_first / COARSE_FPS, conf=conf,
                traj=[(k / COARSE_FPS, traj[k][0] * s, traj[k][1] * s) for k in sorted(traj)])


def main():
    from ultralytics import YOLOE
    ap = argparse.ArgumentParser()
    ap.add_argument("videos", type=Path, nargs="+")
    ap.add_argument("--debug", action="store_true")
    args = ap.parse_args()
    model = YOLOE("yoloe-11l-seg.pt")
    classes = NAMES + ["person"]
    model.set_classes(classes, model.get_text_pe(classes))
    OUT.mkdir(exist_ok=True)
    results = {}
    for v in args.videos:
        print(v.name)
        res = find(v, model, args.debug)
        if res is None:
            print("  NIE ZNALEZIONO talerza na sztandze")
            continue
        print(f"  talerz: start {res['t']:.1f}s  x={res['x']:.0f} y={res['y']:.0f} r={res['r']:.0f}")
        results[v.name] = {k: float(res[k]) for k in ("start_frame", "x", "y", "r", "t")}
        # podgląd: klatka startowa z zaznaczonym talerzem
        info = probe(v)
        h = int(round(info["h"] * FINE_W / info["w"] / 2) * 2)
        raw = subprocess.run(
            ["ffmpeg", "-v", "error", "-ss", f"{res['t']:.3f}", "-i", str(v), "-frames:v", "1",
             "-vf", f"scale={FINE_W}:{h}", "-f", "rawvideo", "-pix_fmt", "bgr24", "-"],
            capture_output=True, check=True).stdout
        img = np.frombuffer(raw, np.uint8).reshape(h, FINE_W, 3).copy()
        cv2.circle(img, (int(res["x"]), int(res["y"])), int(res["r"]), (0, 255, 0), 3)
        for _, tx, ty in res["traj"][::3]:
            cv2.circle(img, (int(tx), int(ty)), 2, (0, 200, 255), -1)
        cv2.imwrite(str(OUT / f"auto_{v.stem}.jpg"), img)
    (OUT / "auto_plate.json").write_text(json.dumps(results, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
