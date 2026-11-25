"""Export tracked plate trajectories as JSON fixtures for the Swift engine tests.

Usage: uv run export_fixtures.py <output-directory>
"""
import json
import math
import sys
from pathlib import Path

import numpy as np

CACHE = Path(__file__).parent / "cache"
FIXTURES = {
    "bench-6739": "2026-10-01_skos-od-nog_IMG_6739",
    "bench-6742": "2026-10-01_skos-od-nog_IMG_6742",
    "bench-6765": "2026-10-09_skos-od-nog_IMG_6765",
    "bench-6771": "2026-10-13_skos-od-nog_IMG_6771",
    "bench-6878": "2026-11-06_przod_IMG_6878",
    "bench-6737": "2026-10-01_skos-od-nog_POLOWA-inna-osoba_IMG_6737",
}


def point(row):
    x, y, score = (float(v) for v in row)
    if math.isnan(x) or math.isnan(y):
        return None
    return [round(x, 2), round(y, 2), round(score, 2)]


def main():
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    for name, stem in FIXTURES.items():
        data = np.load(CACHE / f"{stem}.plate.npz")
        fixture = {
            "fps": float(data["fps"]),
            "frameWidth": int(data["width"]),
            "plateRadiusPx": float(data["r"]),
            "points": [point(row) for row in data["plate"]],
        }
        (out / f"{name}.json").write_text(json.dumps(fixture, separators=(",", ":")))
        print(name, len(fixture["points"]))


if __name__ == "__main__":
    main()
