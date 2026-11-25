"""Automatyczne wykrywanie talerza (bez stukania), test na pojedynczych klatkach.

Model z otwartym słownikiem (YOLO-World): podajemy opis słowny klas, bez trenowania.
Użycie: uv run detect_plate.py <wideo> [<wideo> ...] --at 1.0
Wynik: out/detect_<nazwa>.jpg z ramkami.
"""
import argparse
import subprocess
from pathlib import Path

import cv2
import numpy as np
from ultralytics import YOLO

from extract_pose import probe

CLASSES = ["barbell weight plate", "weight plate", "bumper plate"]
OUT = Path(__file__).parent / "out"


def grab(path: Path, t: float, width: int = 540):
    info = probe(path)
    height = int(round(info["h"] * width / info["w"] / 2) * 2)
    raw = subprocess.run(
        ["ffmpeg", "-v", "error", "-ss", f"{t:.3f}", "-i", str(path), "-frames:v", "1",
         "-vf", f"scale={width}:{height}", "-f", "rawvideo", "-pix_fmt", "bgr24", "-"],
        capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.uint8).reshape(height, width, 3).copy()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("videos", type=Path, nargs="+")
    ap.add_argument("--at", type=float, default=1.0)
    ap.add_argument("--model", default="yolov8x-worldv2.pt")
    args = ap.parse_args()

    model = YOLO(args.model)
    model.set_classes(CLASSES)
    OUT.mkdir(exist_ok=True)
    for v in args.videos:
        img = grab(v, args.at)
        r = model.predict(img, conf=0.05, device="mps", verbose=False)[0]
        boxes = r.boxes.xyxy.cpu().numpy()
        confs = r.boxes.conf.cpu().numpy()
        print(f"\n{v.name}")
        for b, c in sorted(zip(boxes, confs), key=lambda z: -z[1])[:5]:
            w, h = b[2] - b[0], b[3] - b[1]
            print(f"  conf={c:.2f}  środek=({(b[0] + b[2]) / 2:.0f},{(b[1] + b[3]) / 2:.0f})  {w:.0f}x{h:.0f}")
            cv2.rectangle(img, (int(b[0]), int(b[1])), (int(b[2]), int(b[3])), (0, 255, 0), 2)
            cv2.putText(img, f"{c:.2f}", (int(b[0]), int(b[1]) - 4), 0, 0.5, (0, 255, 0), 1)
        cv2.imwrite(str(OUT / f"detect_{v.stem}.jpg"), img)


if __name__ == "__main__":
    main()
