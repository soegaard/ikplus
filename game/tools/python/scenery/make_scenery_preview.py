#!/usr/bin/env python3
"""Stage 21: preview moving water and correctly masked retail periscope."""

from common.paths import GAME_ROOT, TOOL_ROOT
import json
from PIL import Image


HERE = GAME_ROOT
original = Image.open(HERE / "assets/game_background.png").convert("RGBA")
atlas = Image.open(HERE / "assets/background_effects.png").convert("RGBA")
water_atlas = Image.open(HERE / "assets/retail_water_atlas.png").convert("RGBA")
tables = json.loads((HERE / "assets/retail_water_tables.json").read_text())


def sprite(target, x, y, source_rectangle):
    sx, sy, width, height = source_rectangle
    tile = atlas.crop((sx, sy, sx + width, sy + height))
    target.alpha_composite(tile, (x, y))


def masked_rectangle(location, slot, height):
    index = location * 30 + slot
    return (16 * (index % 20), 200 + 9 * (index // 20), 16, height)


def paint_water(target, ticks):
    phases = tables["initial_phases"].copy()
    frames = [0] * 21
    clock = 0
    era = 0
    for tick in range(1, ticks + 1):
        if tick & 1:
            continue
        clock = (clock + 1) & 255
        for row in range(21):
            phases[row] = (phases[row] + 31) & 31
            level = tables["phase_level"][phases[row]]
            frames[row] = tables["row_variants"][row][level]
        if clock == 0:
            era = (era + 1) & 255
            shift = era >> 4
            for row in range(21):
                phases[row] = (phases[row] +
                               tables["reseed_deltas"][(row & 3) + shift & 15]) & 31
    for point, offset in enumerate(tables["shore_offsets"]):
        row = tables["shore_mask_sources"][point] % 21
        variant = frames[row]
        tile = water_atlas.crop((variant * 8, 21 + point,
                                 variant * 8 + 8, 22 + point))
        target.alpha_composite(tile, ((offset % 160) * 8, offset // 160))
    for row, variant in enumerate(frames):
        tile = water_atlas.crop((variant * 64, row, variant * 64 + 64, row + 1))
        target.alpha_composite(tile, (128, 78 + row))


def main():
    background = original.copy()
    paint_water(background, 176)


    # One *illustrative* tick, with one moving leaf and three saved landed leaves.
    # The original setup X values need the retail $1BB5C subtract-four-byte
    # blitter correction before reaching the display.
    for x, y in ((292, 65), (282, 109), (304, 110), (315, 108)):
        sprite(background, x - 32, y, (128, 162, 16, 2))

    # The precise trouble spot in the submitted screenshot: location 5, pose 16,
    # wake 4. Both images are pre-masked with the original $1A324 stencil.
    scope_x, scope_y = 256, 90
    sprite(background, scope_x - 32, scope_y, masked_rectangle(5, 16, 9))
    sprite(background, scope_x - 32, scope_y + 7, masked_rectangle(5, 23 + 4, 4))

    background.convert("RGB").resize((960, 600), Image.Resampling.NEAREST).save(
        HERE / "docs/reference/previews/scenery-preview-3x.png")

    # Direct comparison at the same source pixel scale: LEFT Stage 16-style
    # unmasked retail sprites (but with corrected row heights); RIGHT the original
    # retail periscope stencil applied before scene composition.
    unmasked = original.copy()
    paint_water(unmasked, 176)
    sprite(unmasked, scope_x - 32, scope_y, (144 + 16 * 5, 76, 16, 9))
    sprite(unmasked, scope_x - 32, scope_y + 7, (144 + 16 * 4, 86, 16, 4))
    masked = original.copy()
    paint_water(masked, 176)
    sprite(masked, scope_x - 32, scope_y, masked_rectangle(5, 16, 9))
    sprite(masked, scope_x - 32, scope_y + 7, masked_rectangle(5, 23 + 4, 4))
    region = (195, 75, 288, 142)
    left = unmasked.crop(region).convert("RGB").resize((372, 268), Image.Resampling.NEAREST)
    right = masked.crop(region).convert("RGB").resize((372, 268), Image.Resampling.NEAREST)
    comparison = Image.new("RGB", (752, 268), "#202020")
    comparison.paste(left, (0, 0))
    comparison.paste(right, (380, 0))
    comparison.save(HERE / "docs/reference/previews/periscope-mask-comparison.png")
    print("Saved Stage 21 preview and periscope mask comparison")


if __name__ == "__main__":
    main()
