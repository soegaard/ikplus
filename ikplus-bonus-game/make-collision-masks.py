#!/usr/bin/env python3
"""Build reproducible provisional hit masks from verified retail sprite PNGs.

These visible-pixel masks are NOT the original Amiga initialized screen buffers.
The latter need emulator verification. This file emits no altered sprite art;
fighter flips are applied at runtime without changing the decoded pixels.
"""

from pathlib import Path
import json
from PIL import Image

ROOT = Path(__file__).resolve().parent
ASSETS = ROOT / "assets"


def opaque_rows(image):
    im = image.convert("RGBA")
    w, h = im.size
    rows = []
    for y in range(h):
        word = 0
        for x in range(w):
            if im.getpixel((x, y))[3] != 0:
                word |= 1 << (w - 1 - x)
        rows.append(word)
    return {"width": w, "height": h, "rows": rows}


def main():
    atlas = Image.open(ASSETS / "balls_and_head_atlas.png")
    assert atlas.size == (144, 88)
    balls = [[opaque_rows(atlas.crop((phase * 16, design * 11,
                                     (phase + 1) * 16, (design + 1) * 11)))
              for phase in range(9)] for design in range(8)]
    views = {}
    for name in ("side_left", "front_small_logo", "side_right", "front_large_logo"):
        views[name] = opaque_rows(Image.open(ASSETS / "shields" / f"{name}.png"))
    fighters = {}
    for path in sorted((ASSETS / "fighters").glob("fighter_*.png")):
        fighters[path.stem] = opaque_rows(Image.open(path))
    (ASSETS / "provisional_collision_masks.json").write_text(
        json.dumps({"source": "retail extracted PNG alpha, not initialized Amiga collision buffers",
                    "ball": balls, "shields": views, "fighters": fighters}, indent=2) + "\n")
    print(f"Wrote 72 ball, four shield, and {len(fighters)} 80x100 fighter masks")


if __name__ == "__main__":
    main()
