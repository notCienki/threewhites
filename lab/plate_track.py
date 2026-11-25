"""Śledzenie talerza klatka po klatce (dopasowanie wzorca, NCC).

Talerz porusza się razem z gryfem, a jego średnica (450 mm wg IPF dla 25/20 kg)
daje skalę px -> m. Start: --init x,y,r (odpowiednik "stuknij w talerz" w aplikacji).

Wzorzec = wycinek z talerzem z pierwszej klatki; w każdej klatce szukamy go
w oknie wokół poprzedniej pozycji, z dokładnością subpikselową. Wzorzec jest
powoli odświeżany, gdy dopasowanie jest pewne (talerz może się lekko obracać).

Użycie: uv run plate_track.py <wideo> --init x,y,r [--width 540]
Wynik: cache/<nazwa>.plate.npz  (cx, cy, score na klatkę)
"""
import argparse
from pathlib import Path

import cv2
import numpy as np

from extract_pose import CACHE, frames, probe


def subpixel(res, loc):
    x, y = loc
    dx = dy = 0.0
    if 0 < x < res.shape[1] - 1:
        l, c, r = res[y, x - 1], res[y, x], res[y, x + 1]
        den = l - 2 * c + r
        dx = 0.5 * (l - r) / den if den != 0 else 0
    if 0 < y < res.shape[0] - 1:
        u, c, d = res[y - 1, x], res[y, x], res[y + 1, x]
        den = u - 2 * c + d
        dy = 0.5 * (u - d) / den if den != 0 else 0
    return x + dx, y + dy


def prep(frame):
    g = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
    return cv2.GaussianBlur(g, (3, 3), 0).astype(np.float32)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("video", type=Path)
    ap.add_argument("--width", type=int, default=540)
    ap.add_argument("--init", type=str, required=True, help="x,y,r w pikselach przy danej szerokości")
    ap.add_argument("--start-frame", type=int, default=0, help="klatka, w której podano --init")
    ap.add_argument("--search", type=float, default=0.6, help="okno szukania w pionie (ułamek r)")
    ap.add_argument("--search-x", type=float, default=0.12, help="okno szukania w poziomie (ułamek r)")
    args = ap.parse_args()

    info = probe(args.video)
    width = args.width
    height = int(round(info["h"] * width / info["w"] / 2) * 2)
    fps = info["fps"]
    x, y, r = map(float, args.init.split(","))
    half = int(r * 1.05)

    tpl = None
    pos = np.array([x, y])
    # wycinek wzorca przycięty do kadru; (ox, oy) = przesunięcie środka talerza w wycinku
    tx0, ty0 = int(max(0, x - half)), int(max(0, y - half))
    tx1, ty1 = int(min(width, x + half)), int(min(height, y + half))
    ox, oy = x - tx0, y - ty0
    out = []
    for fi, frame in enumerate(frames(args.video, width, height)):
        if fi < args.start_frame:
            out.append([np.nan, np.nan, 0.0])
            continue
        g = prep(frame)
        if tpl is None:
            tpl = g[ty0:ty1, tx0:tx1].copy()
            out.append([x, y, 1.0])
            continue
        # okno szukania: szerokie w pionie (gryf porusza się głównie w pionie), wąskie w poziomie,
        # żeby tracker nie przeskakiwał na sąsiedni identyczny talerz
        sy = int(r * args.search)
        sx = int(r * args.search_x)
        th, tw = tpl.shape
        x0 = int(max(0, pos[0] - ox - sx))
        y0 = int(max(0, pos[1] - oy - sy))
        x1 = int(min(width, pos[0] - ox + tw + sx))
        y1 = int(min(height, pos[1] - oy + th + sy))
        win = g[y0:y1, x0:x1]
        if win.shape[0] < tpl.shape[0] or win.shape[1] < tpl.shape[1]:
            out.append([np.nan, np.nan, 0.0])
            continue
        res = cv2.matchTemplate(win, tpl, cv2.TM_CCOEFF_NORMED)
        _, score, _, loc = cv2.minMaxLoc(res)
        sx, sy = subpixel(res, loc)
        new = np.array([x0 + sx + ox, y0 + sy + oy])
        if score > 0.4:
            pos = new
            if score > 0.85:  # powolne odświeżanie wzorca
                px0, py0 = int(round(x0 + sx)), int(round(y0 + sy))
                patch = g[py0:py0 + th, px0:px0 + tw]
                if patch.shape == tpl.shape:
                    tpl = 0.95 * tpl + 0.05 * patch
            out.append([new[0], new[1], score])
        else:
            out.append([np.nan, np.nan, score])

    arr = np.array(out, dtype=float)
    ok = ~np.isnan(arr[:, 0])
    CACHE.mkdir(exist_ok=True)
    dest = CACHE / f"{args.video.stem}.plate.npz"
    np.savez_compressed(dest, plate=arr, r=r, fps=fps, width=width, height=height,
                        video=str(args.video.resolve()))
    print(f"zapisano {dest}: talerz śledzony w {ok.mean() * 100:.0f}% klatek, "
          f"mediana pewności {np.nanmedian(arr[:, 2]):.2f}")


if __name__ == "__main__":
    main()
