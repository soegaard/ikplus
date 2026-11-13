#!/usr/bin/env python3
"""Reproduce the Stage 23 fish/pillar masking error beside the Stage 24 fix.

Both panels use the same original still background and a single retail fish
pose at its true runtime position. The incorrect historical stencil position
is reconstructed here, so the comparison has no dependency on Stage 23 files.
"""

import importlib.util
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("retail_ambient", HERE / "extract-retail-ambient.py")
ambient = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ambient)

BASE = Image.open(HERE / "assets/game_background.png").convert("RGBA")
ATLAS = Image.open(HERE / "assets/retail_ambient_atlas.png").convert("RGBA")
INDEXED = Image.open(HERE / "assets/retail_effects_indexed.png")
MASK = (HERE / "assets/retail_periscope_mask.bin").read_bytes()
EVENTS = json.loads((HERE / "assets/retail_copper_palette.json").read_text())["events"]
PALETTES = ambient.palettes_by_row(EVENTS)

# The grey fish visible on the pillar in ambient-002/frame-0088.png.
LOCATION, DIRECTION, CYCLE, POSE = 8, 0, 1, 2
X = 2 * ambient.fish_half_x(LOCATION, DIRECTION, CYCLE, POSE) - 32
Y = ambient.FISH_Y[LOCATION]
SX, SY, W, H = ambient.fish_rect(LOCATION, DIRECTION, CYCLE, POSE)


def old_tile():
    """Reproduce only the old incorrect mask coordinate, not its movement."""
    old_half_x = ambient.FISH_X[LOCATION] - (8 * CYCLE + (4 if POSE >= 6 else 0))
    tile = Image.new("RGBA", (W, H))
    for row in range(H):
        for col in range(W):
            index = INDEXED.getpixel((16 * POSE + col, row))
            if index and ambient.stencil(MASK, 2 * old_half_x + col, Y - 16 + row):
                tile.putpixel((col, row), (*ambient.rgb12(PALETTES[Y + row][index]), 255))
    return tile


old = old_tile()
new = ATLAS.crop((SX, SY, SX + W, SY + H))
zoom = 8
crop = (168, 71, 231, 117)
margin, header = 16, 62
panel_width, panel_height = ((crop[2] - crop[0]) * zoom,
                             (crop[3] - crop[1]) * zoom)
sheet = Image.new("RGB", (2 * panel_width + 3 * margin,
                           panel_height + header + margin), "#171d27")
draw = ImageDraw.Draw(sheet)
font = ImageFont.load_default()
for index, (name, tile) in enumerate((("STAGE 23 / wrong mask", old),
                                      ("STAGE 24 / corrected mask", new))):
    composed = BASE.copy()
    composed.alpha_composite(tile, (X, Y))
    enlarged = composed.crop(crop).resize((panel_width, panel_height),
                                          Image.Resampling.NEAREST)
    left = margin + index * (panel_width + margin)
    sheet.paste(enlarged.convert("RGB"), (left, header))
    draw.text((left, 12), name, font=font, fill="white")
    draw.text((left, 31), "Fish site 8 / first repeat / frame 88",
              font=font, fill="#b1bfcc")

output = HERE / "fish-pillar-mask-comparison.png"
sheet.save(output, optimize=True)
print(f"Saved {output} ({sheet.width}x{sheet.height})")
