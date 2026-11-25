"""Podgląd: rysuje szkielety wszystkich wykrytych osób na wybranych klatkach.

Użycie: uv run debug_frames.py cache/<nazwa>.pose.npz 20 24 28 ...  (sekundy)
"""
import subprocess
import sys
from pathlib import Path

import cv2
import numpy as np

EDGES = [(5, 7), (7, 9), (6, 8), (8, 10), (5, 6), (5, 11), (6, 12), (11, 12),
         (11, 13), (13, 15), (12, 14), (14, 16), (0, 5), (0, 6)]
COLORS = [(0, 255, 0), (0, 0, 255), (255, 0, 0), (0, 255, 255), (255, 0, 255)]


def main():
    pose = Path(sys.argv[1])
    secs = [float(s) for s in sys.argv[2:]]
    d = np.load(pose, allow_pickle=True)  # lokalny cache z extract_pose.py
    fps, w, h = float(d["fps"]), int(d["width"]), int(d["height"])
    tiles = []
    for s in secs:
        i = int(s * fps)
        raw = subprocess.run(
            ["ffmpeg", "-v", "error", "-ss", f"{i / fps:.3f}", "-i", str(d["video"]),
             "-frames:v", "1", "-vf", f"scale={w}:{h}", "-f", "rawvideo", "-pix_fmt", "bgr24", "-"],
            capture_output=True, check=True).stdout
        img = np.frombuffer(raw, np.uint8).reshape(h, w, 3).copy()
        for p, k in enumerate(d["kps"][i]):
            c = COLORS[p % len(COLORS)]
            for a, b in EDGES:
                if k[a, 2] > 0.3 and k[b, 2] > 0.3:
                    cv2.line(img, tuple(map(int, k[a, :2])), tuple(map(int, k[b, :2])), c, 2)
            for j in (9, 10):
                if k[j, 2] > 0.3:
                    cv2.circle(img, tuple(map(int, k[j, :2])), 6, c, -1)
            cv2.putText(img, f"p{p}", tuple(map(int, k[0, :2])), 0, 0.6, c, 2)
        cv2.putText(img, f"{s:.1f}s", (10, 30), 0, 1, (255, 255, 255), 2)
        tiles.append(img)
    out = Path(__file__).parent / "out" / f"{pose.name.replace('.pose.npz', '')}_debug.jpg"
    out.parent.mkdir(exist_ok=True)
    cv2.imwrite(str(out), cv2.resize(np.hstack(tiles), None, fx=0.6, fy=0.6))
    print(out)


if __name__ == "__main__":
    main()
