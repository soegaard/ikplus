"""Run all native raster captures and verify complete PNG, CSV and viewer output.

Outputs use the game's ignored capture directories. This is an explicit native
check: it opens five windows in succession and never runs during imports.
"""
import argparse
import csv
from pathlib import Path
import subprocess
from PIL import Image
from common.paths import GAME_ROOT
from common.racket import racket_executable

CAPTURES = (("periscope", "periscope", 512),
            ("ambient", "ambient", 1024),
            ("bird", "bird", 1024),
            ("pacman", "pacman", 256),
            ("leaf-eater", "leaf", 768))


def verify_capture(directory, count):
    pngs = sorted(directory.glob("frame-*.png"))
    assert [p.name for p in pngs] == [f"frame-{i:04d}.png" for i in range(1, count + 1)]
    # Decode every file, not just the endpoints; incomplete compressed data fails.
    dimensions = set()
    for png in pngs:
        with Image.open(png) as image:
            image.load()
            dimensions.add(image.size)
    assert len(dimensions) == 1
    with (directory / "frames.csv").open(newline="") as stream:
        rows = list(csv.DictReader(stream))
    frame_key = next(key for key in rows[0] if key.lower() in ("frame", "tick"))
    assert set(int(row[frame_key]) for row in rows) == set(range(1, count + 1))
    viewers = list(directory.glob("*.html"))
    assert len(viewers) == 1
    html = viewers[0].read_text()
    assert "frame-0001.png" in html and "frames.csv" in html
    print(f"PASS: {directory.name}: {count} decoded PNGs, {len(rows)} CSV rows, viewer", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--only", choices=[row[0] for row in CAPTURES])
    args = parser.parse_args()
    for flag, folder, count in CAPTURES:
        if args.only and flag != args.only:
            continue
        root = GAME_ROOT / f"{folder}-captures"
        before = set(root.iterdir()) if root.exists() else set()
        result = subprocess.run([racket_executable(), str(GAME_ROOT / "main.rkt"),
                                 f"--{flag}-capture", "--mute", "--controller", "off"],
                                cwd=GAME_ROOT, text=True, capture_output=True, timeout=180)
        print(result.stdout + result.stderr, end="", flush=True)
        if result.returncode:
            raise RuntimeError(result.stderr or f"capture exited {result.returncode}")
        assert "capture ready:" in result.stdout + result.stderr, result.stdout + result.stderr
        added = set(root.iterdir()) - before
        assert len(added) == 1, added
        verify_capture(added.pop(), count)


if __name__ == "__main__":
    main()
