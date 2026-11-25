"""Krok 1: wideo -> punkty stawów wszystkich osób w każdej klatce (YOLO11-pose).

Użycie: uv run extract_pose.py <wideo> [--width 720]
Wynik: cache/<nazwa>.pose.npz
"""
import argparse
import json
import subprocess
from pathlib import Path

import numpy as np
from ultralytics import YOLO

CACHE = Path(__file__).parent / "cache"


def probe(path: Path) -> dict:
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "v:0",
         "-show_entries", "stream=width,height,r_frame_rate:stream_side_data=rotation",
         "-of", "json", str(path)],
        capture_output=True, text=True, check=True).stdout
    s = json.loads(out)["streams"][0]
    w, h = s["width"], s["height"]
    rot = 0
    for sd in s.get("side_data_list", []):
        if "rotation" in sd:
            rot = int(sd["rotation"])
    if abs(rot) == 90:
        w, h = h, w
    num, den = map(int, s["r_frame_rate"].split("/"))
    return {"w": w, "h": h, "fps": num / den}


def frames(path: Path, width: int, height: int):
    """Dekoduje wideo sprzętowo (VideoToolbox) i zwraca klatki BGR już po obrocie i skalowaniu."""
    cmd = ["ffmpeg", "-v", "error", "-hwaccel", "videotoolbox", "-i", str(path),
           "-vf", f"scale={width}:{height}", "-f", "rawvideo", "-pix_fmt", "bgr24", "-"]
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE)
    size = width * height * 3
    while True:
        buf = proc.stdout.read(size)
        if len(buf) < size:
            break
        yield np.frombuffer(buf, np.uint8).reshape(height, width, 3)
    proc.wait()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("video", type=Path)
    ap.add_argument("--width", type=int, default=720)
    ap.add_argument("--model", default="yolo11m-pose.pt")
    args = ap.parse_args()

    info = probe(args.video)
    width = args.width
    height = int(round(info["h"] * width / info["w"] / 2) * 2)
    model = YOLO(args.model)

    kps, boxes, counts = [], [], []
    for i, frame in enumerate(frames(args.video, width, height)):
        r = model.predict(frame, device="mps", verbose=False, conf=0.3)[0]
        k = r.keypoints.data.cpu().numpy() if r.keypoints is not None else np.zeros((0, 17, 3))
        b = r.boxes.xyxy.cpu().numpy() if r.boxes is not None else np.zeros((0, 4))
        kps.append(k)
        boxes.append(b)
        counts.append(len(k))
        if i % 300 == 0:
            print(f"klatka {i}, osób: {len(k)}", flush=True)

    CACHE.mkdir(exist_ok=True)
    out = CACHE / f"{args.video.stem}.pose.npz"
    np.savez_compressed(
        out,
        kps=np.array(kps, dtype=object), boxes=np.array(boxes, dtype=object),
        counts=np.array(counts), fps=info["fps"], width=width, height=height,
        video=str(args.video.resolve()))
    print(f"zapisano {out} ({len(kps)} klatek, {info['fps']:.2f} fps, {width}x{height})")


if __name__ == "__main__":
    main()
