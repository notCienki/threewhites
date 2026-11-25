"""Wideo z nałożoną analizą: tor gryfu, prędkość na żywo, karta wyniku ze światłami IPF.

Użycie: uv run overlay.py cache/<nazwa>.plate.npz [--width 720]
Wynik: out/<nazwa>_analiza.mp4
"""
import argparse
import subprocess
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

import bench
from extract_pose import frames

FONT = "/System/Library/Fonts/Supplemental/Arial Bold.ttf"
OUT = Path(__file__).parent / "out"


def font(size):
    try:
        return ImageFont.truetype(FONT, size)
    except OSError:
        return ImageFont.load_default()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("plate", type=Path)
    ap.add_argument("--width", type=int, default=720)
    args = ap.parse_args()

    d = np.load(args.plate)
    res = bench.analyze(args.plate, 450)
    reps = res["reps"]
    if not reps:
        raise SystemExit("brak powtórzeń do pokazania")
    fps = res["fps"]
    src_w, src_h = int(d["width"]), int(d["height"])
    W = args.width
    H = int(round(src_h * W / src_w / 2) * 2)
    k = W / src_w
    cx = d["plate"][:, 0] * k
    cy = res["cy"] * k  # wygładzone y
    h, v = res["h"], res["v"]

    # okno czasowe: od 1,5 s przed pierwszym opuszczaniem do 2,5 s po ostatnim wyciskaniu
    t0 = max(0.0, reps[0].t_bottom - reps[0].ecc_s - reps[0].pause_s - 1.5)
    t1 = reps[-1].t_bottom + reps[-1].pause_s + reps[-1].con_s + 2.5
    i0, i1 = int(t0 * fps), int(t1 * fps)

    name = args.plate.name.replace(".plate.npz", "")
    OUT.mkdir(exist_ok=True)
    dest = OUT / f"{name}_analiza.mp4"
    enc = subprocess.Popen(
        ["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
         "-r", f"{fps}", "-i", "-", "-c:v", "h264_videotoolbox", "-b:v", "6M",
         "-pix_fmt", "yuv420p", str(dest)],
        stdin=subprocess.PIPE)

    f_big, f_mid, f_small = font(34), font(24), font(19)
    trail = []
    for i, frame in enumerate(frames(Path(str(d["video"])), W, H)):
        if i < i0:
            continue
        if i > i1:
            break
        img = Image.fromarray(frame[:, :, ::-1])
        dr = ImageDraw.Draw(img, "RGBA")
        t = i / fps

        # bieżące powtórzenie (od początku opuszczania do końca karty)
        cur = None
        for r in reps:
            start = r.t_bottom - r.pause_s - r.ecc_s - 0.2
            if start <= t <= r.t_bottom + r.pause_s + r.con_s + 2.5:
                cur = r
        if cur is not None:
            start = cur.t_bottom - cur.pause_s - cur.ecc_s - 0.2
            if not np.isnan(cy[i]) and not np.isnan(cx[i]):
                trail.append((cx[i], cy[i], v[i]))
            if t < start + 0.05:
                trail = []
        # tor gryfu: niebieski = opuszczanie, zielony = wyciskanie, pomarańczowy = wolno (< 0,15 m/s)
        for a, b in zip(trail, trail[1:]):
            vv = b[2]
            col = (80, 160, 255, 255) if vv < -0.04 else ((255, 160, 40, 255) if vv < 0.15 else (60, 220, 120, 255))
            dr.line([a[:2], b[:2]], fill=col, width=5)
        if not np.isnan(cy[i]) and not np.isnan(cx[i]):
            dr.ellipse([cx[i] - 8, cy[i] - 8, cx[i] + 8, cy[i] + 8], outline=(255, 255, 255, 255), width=3)

        # panel prędkości
        dr.rounded_rectangle([16, 16, 300, 112], 14, fill=(0, 0, 0, 150))
        vtxt = f"{v[i]:+.2f} m/s" if not np.isnan(v[i]) else "--"
        dr.text((30, 24), vtxt, font=f_big, fill=(255, 255, 255))
        dr.text((30, 72), f"wysokość gryfu {h[i] * 100:+.0f} cm", font=f_small, fill=(210, 210, 210))

        # karta wyniku po zakończeniu powtórzenia
        if cur is not None and t > cur.t_bottom + cur.pause_s + cur.con_s:
            x0, y0 = 16, H - 330
            dr.rounded_rectangle([x0, y0, W - 16, H - 16], 18, fill=(0, 0, 0, 185))
            red = cur.verdict == "CZERWONE"
            for j in range(3):
                cxl = W // 2 - 70 + j * 70
                col = (230, 50, 50) if red else (250, 250, 250)
                dr.ellipse([cxl - 24, y0 + 18, cxl + 24, y0 + 66], fill=col)
            lines = [
                f"Zakres ruchu {cur.rom_m * 100:.0f} cm    Pauza {cur.pause_s:.2f} s",
                f"Śr. prędkość {cur.mcv:.2f} m/s    Szczyt {cur.peak_v:.2f} m/s",
            ]
            if cur.stick_cm is not None:
                lines.append(f"Zacięcie {cur.stick_cm:.0f} cm nad klatką ({cur.stick_pct:.0f}% ruchu)")
            for issue in cur.issues:
                lines.append(issue.split(": ", 1)[1] if ": " in issue else issue)
            y = y0 + 84
            for ln in lines:
                dr.text((x0 + 18, y), ln, font=f_small if y > y0 + 140 else f_mid, fill=(255, 255, 255))
                y += 34

        enc.stdin.write(np.asarray(img).tobytes())
    enc.stdin.close()
    enc.wait()
    print(dest)


if __name__ == "__main__":
    main()
