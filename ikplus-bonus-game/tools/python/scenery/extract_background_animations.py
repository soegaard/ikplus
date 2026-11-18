#!/usr/bin/env python3
"""Extract retail leaf/periscope pixels and apply the original blit stencil.

The source pixel masks and tile locations follow the decoded 68000 drawing
routines (leaf $19CE4..$19E66; periscope $1A182..$1A2FE). Periscope pixels
are ANDed with the original one-bit screen mask, exactly as in $1BBA0/$1BC44,
before being packed into location-specific sprites for efficient GPU drawing.
Periscope color indices are copied unchanged, just as in $1BC26; the leaves
alone retain a provisional color-role translation.
"""

from common.paths import GAME_ROOT, TOOL_ROOT
import hashlib
import json

from PIL import Image

from common.recover_retail_colors import palettes_by_row, rgb12


HERE = GAME_ROOT
SOURCE = HERE / "assets/retail_effects_indexed.png"
TARGET = HERE / "assets/background_effects.png"
MANIFEST = HERE / "assets/background_effects_manifest.json"
MASK_SOURCE = HERE / "assets/retail_periscope_mask.bin"
MASK_BYTES_PER_ROW = 40
MASK_ROWS = 100
MASK_SHA256 = "192235f720a9e9f1380b93dc608f8d4026f459911b35eb484e0abbeade944e8c"

# Source positions are read from the 68000 blitter arguments. Stage 15's
# supposed 14 leaf frames (at the top left) actually depict jumping fish.
# The original blitter's D6 is the number of rows: leaf=2, scope body=9,
# wake=4, and #xFE probe=1. Stage 16 mistakenly drew one extra row in each.
LEAF_FRAMES = [[128, 162, 16, 2]]
PERISCOPE_BODY_FRAMES = ([[144 + 16 * i, 67, 16, 9] for i in range(11)]
                         + [[144 + 16 * i, 76, 16, 9] for i in range(11)])
PERISCOPE_WAKE_FRAMES = [[144 + 16 * i, 86, 16, 4] for i in range(7)]

# Retail $1A162 positions: display X uses $1BB12's doubled-horizontal
# convention, unlike the leaf's $1BAFE renderer.
PERISCOPE_POSITIONS = [(64, 88), (32, 84), (128, 88), (160, 90),
                       (240, 82), (256, 90), (272, 86), (330, 84)]

# Packed pre-masked sprites occupy the lower portion of the same atlas.
# 8 positions * (22 normal poses + 1 #xFE pose + 7 wake poses) = 240 cells.
MASKED_ATLAS_TOP = 200
MASKED_COLUMNS = 20
MASKED_TILE_HEIGHT = 9
MASKED_POSES_PER_POSITION = 30
MASKED_PROBE_POSE = 22
MASKED_WAKE_OFFSET = 23


def masked_slot_rectangle(location, slot):
    index = location * MASKED_POSES_PER_POSITION + slot
    return (16 * (index % MASKED_COLUMNS),
            MASKED_ATLAS_TOP + MASKED_TILE_HEIGHT * (index // MASKED_COLUMNS),
            16, 1 if slot == MASKED_PROBE_POSE else
            4 if slot >= MASKED_WAKE_OFFSET else 9)


def original_mask_bit(mask_bytes, pixel_x, mask_y):
    """Return the $1BC44 mask bit using its original linear memory address.

    In the last periscope slot, nominal X=330 reads bytes from the *next*
    stencil row. The 68000 does not clip the X address at the row boundary.
    """
    linear_bit = mask_y * 320 + pixel_x
    if not (0 <= linear_bit < len(mask_bytes) * 8):
        return 0
    value = mask_bytes[linear_bit // 8]
    return (value >> (7 - linear_bit % 8)) & 1


def apply_periscope_masks(atlas, mask_bytes, indexed, colors_by_row):
    assert len(mask_bytes) == MASK_BYTES_PER_ROW * MASK_ROWS
    assert hashlib.sha256(mask_bytes).hexdigest() == MASK_SHA256
    for location, (dest_x, dest_y) in enumerate(PERISCOPE_POSITIONS):
        for slot in range(MASKED_POSES_PER_POSITION):
            if slot < 22:
                sx, sy, width, height = PERISCOPE_BODY_FRAMES[slot]
                draw_y = dest_y
            elif slot == MASKED_PROBE_POSE:
                sx, sy, width, _ = PERISCOPE_BODY_FRAMES[0]
                height = 1
                draw_y = dest_y
            else:
                sx, sy, width, height = PERISCOPE_WAKE_FRAMES[
                    slot - MASKED_WAKE_OFFSET]
                draw_y = dest_y + 7
            dst_x, dst_y, _, _ = masked_slot_rectangle(location, slot)

            # $1BB32 computes D3 = D2 + D6 ONLY to check for bottom
            # clipping. Crucially, $1BB46 then RESETS D3 to D2 (the
            # starting Y), before $1BBA0 subtracts 16. The earlier code
            # accidentally retained +D6 here, looking 9/4/1 rows too far
            # down the retail stencil and suppressing waterborne bodies.
            # $1BC9A advances the stencil by 40 bytes on each drawn row.
            for row in range(height):
                mask_row = draw_y - 16 + row
                for col in range(width):
                    # $1BC2E..$1BC98 copies the four source bitplanes
                    # unchanged. Previous releases remapped source index 1
                    # to index 6 (sea blue), hiding the periscope's stalk.
                    source_index = indexed.getpixel((sx + col, sy + row))
                    if source_index and original_mask_bit(
                            mask_bytes, dest_x + col, mask_row):
                        color = rgb12(colors_by_row[draw_y + row][source_index])
                        atlas.putpixel((dst_x + col, dst_y + row), (*color, 255))
    return atlas


def extract(source: Image.Image, events, mask_bytes):
    assert source.mode == "P" and source.size == (320, 200)
    colors_by_row = palettes_by_row(events)
    out = Image.new("RGBA", (320, 320), (0, 0, 0, 0))

    # Indexed pixel shapes are retail-exact. The original periscope blitter
    # preserves all four source bitplanes, hence their color indices. The
    # top-half periscope tiles use a reference palette; location-specific
    # masked cells below are colored for the actual destination raster row.
    # Only the leaf continues to use a provisional color-role substitution.
    groups = (
        (LEAF_FRAMES, 60, {11: 5, 12: 7, 1: 6}),
        (PERISCOPE_BODY_FRAMES, 90, {}),
        (PERISCOPE_WAKE_FRAMES, 90, {}),
    )
    for rectangles, destination_y, replacements in groups:
        palette = colors_by_row[destination_y]
        for x, y, width, height in rectangles:
            for py in range(y, y + height):
                for px in range(x, x + width):
                    index = source.getpixel((px, py))
                    if index != 0:
                        screen_index = replacements.get(index, index)
                        out.putpixel((px, py), (*rgb12(palette[screen_index]), 255))
    return apply_periscope_masks(out, mask_bytes, source, colors_by_row)


def main():
    events = json.loads((HERE / "assets/retail_copper_palette.json").read_text())["events"]
    image = Image.open(SOURCE)
    mask_bytes = MASK_SOURCE.read_bytes()
    result = extract(image, events, mask_bytes)
    result.save(TARGET)
    sha = hashlib.sha256(SOURCE.read_bytes()).hexdigest()
    info = {
        "source": "retail Amiga unpacked IK+.Image, bonus_and_ui_sheet at 0x1C45C",
        "source_indexed_sha256": sha,
        "source_dimensions": [320, 200],
        "output_dimensions": list(result.size),
        "transparency": "Original top 200 lines preserve source masks; lower masked sprites AND with retail $1A324 bits",
        "palette": "Provisional leaf colors; original periscope color indices interpreted with the Copper palette at each destination scanline",
        "periscope_color_indices_preserved": True,
        "periscope_mask_linear_row_wrap": True,
        "periscope_mask_start_row_delta": -16,
        "leaf_frames_xywh": LEAF_FRAMES,
        "periscope_body_frames_xywh": PERISCOPE_BODY_FRAMES,
        "periscope_wake_frames_xywh": PERISCOPE_WAKE_FRAMES,
        "periscope_blit_mask_runtime_address": "0x1A324",
        "periscope_blit_mask_sha256": MASK_SHA256,
        "periscope_blit_mask_bytes_per_row": MASK_BYTES_PER_ROW,
        "periscope_blit_mask_rows": MASK_ROWS,
        "periscope_blit_mask_applied": True,
        "periscope_masked_positions_xy": PERISCOPE_POSITIONS,
        "periscope_masked_atlas_top": MASKED_ATLAS_TOP,
        "periscope_masked_atlas_columns": MASKED_COLUMNS,
        "periscope_masked_atlas_tile_height": MASKED_TILE_HEIGHT,
        "periscope_masked_atlas_poses_per_position": MASKED_POSES_PER_POSITION,
        "periscope_masked_probe_pose": MASKED_PROBE_POSE,
        "periscope_masked_wake_offset": MASKED_WAKE_OFFSET,
        "periscope_raw_body_height": 9,
        "periscope_raw_wake_height": 4,
        "periscope_raw_probe_height": 1,
        "source_sprites_authentic": True,
        "display_colors_exactly_verified": False,
        "original_source_rectangles_and_position_tables_established": True,
        "runtime_randomness_and_event_scheduling_established": False,
    }
    MANIFEST.write_text(json.dumps(info, indent=2) + "\n")
    print("Extracted leaf, 22 retail body poses, seven wake frames, and 240 location-masked cells")


if __name__ == "__main__":
    main()
