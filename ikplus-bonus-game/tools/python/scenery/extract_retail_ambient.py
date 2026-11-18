#!/usr/bin/env python3
"""Pixel-exact source extraction for retail IK+ scenery animations.

These are the 68000 scenery types 2, 3 and 4, respectively:

* Type 1, $193E6..$19694: a five-row, four-variant flying bird;
* Type 2, $196A2..$19818: a seven-row, two-pose raster spider;
* Type 3, $1992C..$199CA: twelve 16x5 crawler poses at $1DDBC;
* Type 4, $19A04..$19B68: twenty 16x15 fish poses in two directions.
* Type 6, $19ED8..$1A00A: 8-row, 10-frame Pac-Man, four travel passes.

Source cells are colored with the destination scanline's Copper palette.
Bird/fish/crawler cells also apply $1A324's location-dependent stencil.
All of these masks are computed offline; there is no per-frame GPU upload.
"""

from common.paths import GAME_ROOT, TOOL_ROOT
import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image

from common.recover_retail_colors import palettes_by_row, rgb12


HERE = GAME_ROOT
ASSETS = HERE / "assets"
SOURCE = ASSETS / "retail_effects_indexed.png"
MASK_SOURCE = ASSETS / "retail_periscope_mask.bin"
ATLAS = ASSETS / "retail_ambient_atlas.png"
MANIFEST = ASSETS / "retail_ambient_manifest.json"
RETAIL_BASE = 0x600
RETAIL_SHA1 = "87e53039e2330e6fc626e9938555745be88e71e6"
WIDTH = 320
FISH_COLUMNS, FISH_HEIGHT = 20, 15
FISH_POSES, FISH_CYCLES, FISH_DIRECTIONS = 20, 4, 2
FISH_LOCATIONS = 16
FISH_TOP = 0
FISH_SLOTS = FISH_LOCATIONS * FISH_DIRECTIONS * FISH_CYCLES * FISH_POSES
CRAWLER_COLUMNS, CRAWLER_HEIGHT, CRAWLER_POSES = 20, 5, 12
CRAWLER_TOP = FISH_TOP + ((FISH_SLOTS + FISH_COLUMNS - 1) // FISH_COLUMNS) * FISH_HEIGHT
SPIDER_COLUMNS, SPIDER_HEIGHT, SPIDER_FRAMES = 20, 7, 40
BIRD_COLUMNS, BIRD_HEIGHT, BIRD_VARIANTS = 20, 5, 4
BIRD_LOCATIONS, BIRD_X_COUNT = 8, 179
PACMAN_FRAMES, PACMAN_HEIGHT = 10, 8

# $199D4, $199E4, $199F4: 16 water starting sites and optional repeats.
FISH_X = (20, 20, 32, 36, 48, 64, 84, 112,
          122, 132, 144, 164, 70, 104, 128, 36)
FISH_Y = (74, 85, 78, 90, 84, 80, 81, 79,
          80, 85, 76, 78, 82, 82, 88, 91)
FISH_REPEATS = (0, 0, 1, 1, 1, 2, 1, 2,
                1, 2, 1, 0, 3, 2, 2, 1)

# $19376/$19396 [16:24], termination table $199CC.
CRAWLER_X = (16, 76, 96, 115, 164, 79, 115, 164)
CRAWLER_Y = (108, 50, 50, 108, 100, 108, 108, 98)
CRAWLER_END_X = (75, 92, 112, 160, 174, 112, 155, 174)

# $19376/$19396/$193B6 [8:16], $1936E.
SPIDER_X = (60, 132, 149, 162, 114, 90, 98, 80)
SPIDER_Y = (42, 42, 67, 62, 58, 58, 57, 43)
SPIDER_COLOR_BIT = (0, 1, 1, 1, 0, 0, 0, 0)
SPIDER_MAX_FRAME = (35, 39, 19, 29, 19, 19, 19, 19)
# $1981A: two contiguous 16-word pose masks, $1985A: 40 Y offsets,
# $198AC: leading source-row offsets for the initial "unfurl" frames.
SPIDER_MASKS = (
    0x1000, 0x3800, 0x5400, 0x5400, 0x2800,
    *([0] * 11),
    0x1000, 0x5400, 0x3800, 0x5400, 0x1000,
    *([0] * 11),
)
SPIDER_Y_OFFSETS = tuple(max(0, frame - 6) for frame in range(SPIDER_FRAMES))
SPIDER_ROW_OFFSETS = tuple(max(0, 12 - frame * 2)
                           for frame in range(SPIDER_FRAMES))

# Type 1, $19376/$19396/$193B6 [0:8]: starts at alternating screen edges.
# $193D6 chooses X increment/decrement, $193DE the terminal counter.
BIRD_X = (0, 174, 174, 0, 0, 0, 174, 174)
BIRD_Y = (20, 18, 69, 32, 37, 68, 61, 47)
BIRD_COLOR_BIT = (0, 1, 0, 1, 1, 1, 1, 0)
BIRD_LEFT = (0, 1, 1, 0, 0, 0, 1, 1)
BIRD_END_X = (178, 4, 4, 178, 178, 178, 4, 4)

# $1944A: four five-row wing silhouettes, each in four X-modulo-4 phases.
# $195F8 indexes (X & 3)*10 + $18865; $18865 is 0/40/80/120.
BIRD_MASKS = (
    ((0xCC00, 0x3000, 0, 0, 0),
     (0, 0xFC00, 0, 0, 0),
     (0, 0x3000, 0xCC00, 0, 0),
     (0, 0xFC00, 0, 0, 0)),
    ((0xCC00, 0x3000, 0, 0x003F, 0),
     (0, 0xFC00, 0x0033, 0x000C, 0),
     (0, 0x3000, 0xCC00, 0x003F, 0),
     (0, 0xFC00, 0, 0x000C, 0x0033)),
    ((0xCC00, 0x3000, 0x03F0, 0x00C0, 0),
     (0, 0xFC00, 0, 0x03F0, 0),
     (0, 0x3000, 0xCC00, 0x00C0, 0x0330),
     (0, 0xFC00, 0, 0x03F0, 0)),
    ((0, 0x000C, 0xCC33, 0x3000, 0),
     (0, 0x003F, 0, 0xFC00, 0),
     (0x0033, 0x000C, 0, 0x3000, 0xCC00),
     (0, 0x003F, 0, 0xFC00, 0)),
)

# Type 6's $19E68 direction table and $19E88/$19EB0 frame-pointer tables.
# The full-size X input to $1BAFE is offset by 32 only at the final blit.
# Right-going frames use $19EB0, left-going frames use $19E88.
PACMAN_DX = (1, -1, -1, 1)
PACMAN_X = (16, 96, 352, 306)
PACMAN_END_X = (96, 16, 322, 352)
PACMAN_Y = (108, 108, 100, 100)
PACMAN_LEFT_POINTERS = (
    0x2247C, 0x2247C, 0x2247E, 0x22480, 0x22482,
    0x22E80, 0x22E80, 0x22482, 0x22480, 0x2247E)
PACMAN_RIGHT_POINTERS = (
    0x22982, 0x22982, 0x22980, 0x2297E, 0x2297C,
    0x22E82, 0x22E82, 0x2297C, 0x2297E, 0x22980)
SHEET_MEMORY_BASE = 0x1CA5C


def crawler_cycles(location):
    return (CRAWLER_END_X[location] - CRAWLER_X[location] + 2) // 3


CRAWLER_COUNTS = tuple(crawler_cycles(i) * CRAWLER_POSES for i in range(8))
CRAWLER_PREFIXES = tuple(sum(CRAWLER_COUNTS[:i]) for i in range(8))
CRAWLER_SLOTS = sum(CRAWLER_COUNTS)
SPIDER_TOP = CRAWLER_TOP + ((CRAWLER_SLOTS + CRAWLER_COLUMNS - 1) // CRAWLER_COLUMNS) * CRAWLER_HEIGHT
SPIDER_SLOTS = 8 * SPIDER_FRAMES
BIRD_TOP = SPIDER_TOP + ((SPIDER_SLOTS + SPIDER_COLUMNS - 1) // SPIDER_COLUMNS) * SPIDER_HEIGHT
BIRD_SLOTS = BIRD_LOCATIONS * BIRD_VARIANTS * BIRD_X_COUNT
ATLAS_HEIGHT = BIRD_TOP + ((BIRD_SLOTS + BIRD_COLUMNS - 1) // BIRD_COLUMNS) * BIRD_HEIGHT
PACMAN_TOP = ATLAS_HEIGHT
PACMAN_COUNTS = tuple(abs(stop - start) + 1 for start, stop
                      in zip(PACMAN_X, PACMAN_END_X))
PACMAN_PREFIXES = tuple(sum(PACMAN_COUNTS[:phase]) * PACMAN_FRAMES
                        for phase in range(4))
PACMAN_SLOTS = sum(PACMAN_COUNTS) * PACMAN_FRAMES
ATLAS_HEIGHT = PACMAN_TOP + ((PACMAN_SLOTS + 19) // 20) * PACMAN_HEIGHT


def fish_slot(location, direction, cycle, pose):
    return (((location * 2 + direction) * FISH_CYCLES + cycle)
            * FISH_POSES + pose)


def fish_rect(location, direction, cycle, pose):
    slot = fish_slot(location, direction, cycle, pose)
    return (16 * (slot % FISH_COLUMNS),
            FISH_TOP + FISH_HEIGHT * (slot // FISH_COLUMNS), 16, FISH_HEIGHT)


def fish_half_x(location, direction, cycle, pose):
    # $19AFE: 4 internal units at pose six; $19AC0: another 8
    # units after each twenty-pose loop. Both increments mutate
    # $18852 and accumulate. The sign is flipped by $18858.
    # Stage 23 mistakenly counted only 8 units per completed loop,
    # pre-masking repeated jumps at X positions 8/16/24 pixels away
    # from their actual on-screen positions.
    delta = 12 * cycle + (4 if pose >= 6 else 0)
    return FISH_X[location] + (delta if direction else -delta)


def crawler_slot(location, cycle, pose):
    return CRAWLER_PREFIXES[location] + cycle * CRAWLER_POSES + pose


def crawler_rect(location, cycle, pose):
    slot = crawler_slot(location, cycle, pose)
    return (16 * (slot % CRAWLER_COLUMNS),
            CRAWLER_TOP + CRAWLER_HEIGHT * (slot // CRAWLER_COLUMNS),
            16, CRAWLER_HEIGHT)


def spider_rect(location, frame):
    slot = location * SPIDER_FRAMES + frame
    return (16 * (slot % SPIDER_COLUMNS),
            SPIDER_TOP + SPIDER_HEIGHT * (slot // SPIDER_COLUMNS),
            16, SPIDER_HEIGHT)


def bird_slot(location, variant, half_x):
    return (location * BIRD_VARIANTS + variant) * BIRD_X_COUNT + half_x


def bird_rect(location, variant, half_x):
    slot = bird_slot(location, variant, half_x)
    return (16 * (slot % BIRD_COLUMNS),
            BIRD_TOP + BIRD_HEIGHT * (slot // BIRD_COLUMNS),
            16, BIRD_HEIGHT)


def pacman_position(phase, step):
    return PACMAN_X[phase] + PACMAN_DX[phase] * step


def pacman_rect(phase, step, frame):
    slot = PACMAN_PREFIXES[phase] + step * PACMAN_FRAMES + frame
    return (16 * (slot % 20), PACMAN_TOP + PACMAN_HEIGHT * (slot // 20),
            16, PACMAN_HEIGHT)


def pacman_source_xy(phase, frame):
    pointers = (PACMAN_LEFT_POINTERS if PACMAN_DX[phase] < 0
                else PACMAN_RIGHT_POINTERS)
    offset = pointers[frame] - SHEET_MEMORY_BASE
    row, byte = divmod(offset, 160)
    assert byte < 40
    return byte * 8, row


def stencil(mask_bytes, nominal_x, nominal_y):
    """$1BBA0+ periscope-compatible linear bit access (including row wrap)."""
    position = 320 * nominal_y + nominal_x
    if not (0 <= position < len(mask_bytes) * 8):
        return False
    return bool(mask_bytes[position // 8] & (0x80 >> (position & 7)))


def build_atlas(indexed, events, mask_bytes):
    assert indexed.mode == "P" and indexed.size == (320, 200)
    assert len(mask_bytes) == 40 * 100
    palette = palettes_by_row(events)
    output = Image.new("RGBA", (WIDTH, ATLAS_HEIGHT), (0, 0, 0, 0))
    src, dst = indexed.load(), output.load()

    for loc in range(FISH_LOCATIONS):
        y = FISH_Y[loc]
        for direction in range(FISH_DIRECTIONS):
            source_y = 14 if direction else 0  # $19B48 adds $08C0 bytes.
            for cycle in range(FISH_CYCLES):
                for pose in range(FISH_POSES):
                    half_x = fish_half_x(loc, direction, cycle, pose)
                    sx, sy = 16 * pose, source_y
                    dx, dy, _, _ = fish_rect(loc, direction, cycle, pose)
                    for row in range(FISH_HEIGHT):
                        for col in range(16):
                            index = src[sx + col, sy + row]
                            if index and stencil(mask_bytes, 2 * half_x + col,
                                                 y - 16 + row):
                                dst[dx + col, dy + row] = (*rgb12(palette[y + row][index]), 255)

    for loc in range(8):
        y = CRAWLER_Y[loc]
        for cycle in range(crawler_cycles(loc)):
            half_x = CRAWLER_X[loc] + 3 * cycle
            for pose in range(CRAWLER_POSES):
                dx, dy, _, _ = crawler_rect(loc, cycle, pose)
                for row in range(CRAWLER_HEIGHT):
                    for col in range(16):
                        index = src[16 * pose + col, 31 + row]
                        if index and stencil(mask_bytes, 2 * half_x + col,
                                             y - 16 + row):
                            dst[dx + col, dy + row] = (*rgb12(palette[y + row][index]), 255)

    for loc in range(8):
        x = SPIDER_X[loc]
        for frame in range(SPIDER_FRAMES):
            draw_y = SPIDER_Y[loc] + SPIDER_Y_OFFSETS[frame]
            dx, dy, _, _ = spider_rect(loc, frame)
            # $1972A..$1973C chooses alternate 16-row mask variants,
            # advancing the source start by 12/10/.../0 bytes initially.
            word_index = (16 if frame % 2 == 0 else 0) + SPIDER_ROW_OFFSETS[frame] // 2
            shift = 2 * (x & 7)
            for row in range(SPIDER_HEIGHT):
                mask = SPIDER_MASKS[word_index + row]
                for col in range(16):
                    if mask & (0x8000 >> col) and col + shift < 16:
                        index = SPIDER_COLOR_BIT[loc]
                        dst[dx + col, dy + row] = (*rgb12(palette[draw_y + row][index]), 255)

    # $1954E restores the previous five rows, then rotates each 16-bit
    # silhouette right by 2*(half_x & 7), ANDs both words against $1A324,
    # and overwrites the color planes with either index 0 or index 1.
    # Rotation is equivalent to anchoring the original 16-bit word at
    # 2*half_x-32. Pre-mask at the *actual* counter, as for the fish.
    for loc in range(BIRD_LOCATIONS):
        y = BIRD_Y[loc]
        color_bit = BIRD_COLOR_BIT[loc]
        for variant in range(BIRD_VARIANTS):
            for half_x in range(BIRD_X_COUNT):
                dx, dy, _, _ = bird_rect(loc, variant, half_x)
                if half_x < 8 or half_x >= 176:
                    continue  # $195D4/$195E6 horizontal edge guards
                pose = BIRD_MASKS[variant][half_x & 3]
                for row in range(BIRD_HEIGHT):
                    for col in range(16):
                        if ((pose[row] & (0x8000 >> col)) and
                            stencil(mask_bytes, 2 * half_x + col, y - 16 + row)):
                            dst[dx + col, dy + row] = (*rgb12(palette[y + row][color_bit]), 255)

    # Type 6 calls $1BAFE with eight scanlines of original artwork.
    # $19FDA enables the 40-byte-stride original scenery stencil only for
    # 34 <= X < 340; elsewhere the shared blitter uses its edge masks.
    for phase in range(4):
        y = PACMAN_Y[phase]
        for step in range(PACMAN_COUNTS[phase]):
            x = pacman_position(phase, step)
            for frame in range(PACMAN_FRAMES):
                src_x, src_y = pacman_source_xy(phase, frame)
                dx, dy, _, _ = pacman_rect(phase, step, frame)
                for row in range(PACMAN_HEIGHT):
                    for col in range(16):
                        index = src[src_x + col, src_y + row]
                        if (index and
                            (not (34 <= x < 340) or
                             stencil(mask_bytes, x + col, y - 16 + row))):
                            dst[dx + col, dy + row] = (*rgb12(palette[y + row][index]), 255)
    return output


def verify_binary(binary):
    assert hashlib.sha1(binary).hexdigest() == RETAIL_SHA1
    def block(address, size):
        return binary[address - RETAIL_BASE:address - RETAIL_BASE + size]

    def words(address, count):
        return tuple(int.from_bytes(block(address + i * 2, 2), "big")
                     for i in range(count))

    assert tuple(block(0x199D4, 16)) == FISH_X
    assert tuple(block(0x199E4, 16)) == FISH_Y
    assert tuple(block(0x199F4, 16)) == FISH_REPEATS
    assert tuple(block(0x19376 + 16, 8)) == CRAWLER_X
    assert tuple(block(0x19396 + 16, 8)) == CRAWLER_Y
    assert tuple(block(0x199CC, 8)) == CRAWLER_END_X
    assert tuple(block(0x19376 + 8, 8)) == SPIDER_X
    assert tuple(block(0x19396 + 8, 8)) == SPIDER_Y
    assert tuple(block(0x193B6 + 8, 8)) == SPIDER_COLOR_BIT
    assert tuple(block(0x1936E, 8)) == SPIDER_MAX_FRAME
    assert words(0x1981A, 32) == SPIDER_MASKS
    assert words(0x1985A, 40) == tuple(v * 160 for v in SPIDER_Y_OFFSETS)
    assert words(0x198AC, 40) == SPIDER_ROW_OFFSETS
    assert tuple(block(0x19376, 8)) == BIRD_X
    assert tuple(block(0x19396, 8)) == BIRD_Y
    assert tuple(block(0x193B6, 8)) == BIRD_COLOR_BIT
    assert tuple(block(0x193D6, 8)) == BIRD_LEFT
    assert tuple(block(0x193DE, 8)) == BIRD_END_X
    assert words(0x1944A, 80) == tuple(
        word for variant in BIRD_MASKS for pose in variant for word in pose)
    assert words(0x19E68, 4) == tuple(dx & 0xffff for dx in PACMAN_DX)
    assert words(0x19E70, 4) == PACMAN_X
    assert words(0x19E78, 4) == PACMAN_END_X
    assert words(0x19E80, 4) == PACMAN_Y
    assert tuple(int.from_bytes(block(0x19E88 + 4 * i, 4), "big")
                 for i in range(10)) == PACMAN_LEFT_POINTERS
    assert tuple(int.from_bytes(block(0x19EB0 + 4 * i, 4), "big")
                 for i in range(10)) == PACMAN_RIGHT_POINTERS
    # Sprites $1CA5C and $1DDBC fall on the original 320x200 source sheet.
    assert (0x1CA5C - RETAIL_BASE) - 0x1C45C == 0
    assert (0x1DDBC - RETAIL_BASE) - 0x1C45C == 31 * 160


def generate(retail_image=None):
    if retail_image is not None:
        verify_binary(Path(retail_image).read_bytes())
    events = json.loads((ASSETS / "retail_copper_palette.json").read_text())["events"]
    indexed = Image.open(SOURCE)
    mask_bytes = MASK_SOURCE.read_bytes()
    result = build_atlas(indexed, events, mask_bytes)
    result.save(ATLAS, optimize=True)
    manifest = {
        "source": "Original unpacked Amiga IK+ 68000 routines $193E6, $196A2, $1992C, $19A04, $19ED8",
        "retail_sha1": RETAIL_SHA1,
        "retail_indexed_sha256": hashlib.sha256(SOURCE.read_bytes()).hexdigest(),
        "stencil_sha256": hashlib.sha256(mask_bytes).hexdigest(),
        "output_dimensions": list(result.size),
        "fish_positions_x": FISH_X,
        "fish_positions_y": FISH_Y,
        "fish_repeat_flags": FISH_REPEATS,
        "fish_half_x_per_completed_jump": 12,
        "fish_half_x_pose_six_increment": 4,
        "fish_frames_per_direction": FISH_POSES,
        "fish_source_y_by_direction": [0, 14],
        "fish_atlas_top": FISH_TOP,
        "fish_cells": FISH_SLOTS,
        "fish_tile_height": FISH_HEIGHT,
        "crawler_positions_x": CRAWLER_X,
        "crawler_positions_y": CRAWLER_Y,
        "crawler_terminus_x": CRAWLER_END_X,
        "crawler_prefixes": CRAWLER_PREFIXES,
        "crawler_cycles_per_position": tuple(crawler_cycles(i) for i in range(8)),
        "crawler_atlas_top": CRAWLER_TOP,
        "crawler_cells": CRAWLER_SLOTS,
        "crawler_tile_height": CRAWLER_HEIGHT,
        "spider_positions_x": SPIDER_X,
        "spider_positions_y": SPIDER_Y,
        "spider_color_bit": SPIDER_COLOR_BIT,
        "spider_max_frames": SPIDER_MAX_FRAME,
        "spider_atlas_top": SPIDER_TOP,
        "spider_frames": SPIDER_FRAMES,
        "spider_cells": SPIDER_SLOTS,
        "spider_tile_height": SPIDER_HEIGHT,
        "spider_source_masks": SPIDER_MASKS,
        "spider_y_displacements": SPIDER_Y_OFFSETS,
        "spider_initial_source_row_offsets": SPIDER_ROW_OFFSETS,
        "bird_positions_x": BIRD_X,
        "bird_positions_y": BIRD_Y,
        "bird_color_bit": BIRD_COLOR_BIT,
        "bird_left": BIRD_LEFT,
        "bird_end_x": BIRD_END_X,
        "bird_masks": BIRD_MASKS,
        "bird_variants": BIRD_VARIANTS,
        "bird_positions_per_site": BIRD_X_COUNT,
        "bird_atlas_top": BIRD_TOP,
        "bird_cells": BIRD_SLOTS,
        "bird_tile_height": BIRD_HEIGHT,
        "pacman_dx": PACMAN_DX,
        "pacman_start_x": PACMAN_X,
        "pacman_end_x": PACMAN_END_X,
        "pacman_y": PACMAN_Y,
        "pacman_left_source_pointers": PACMAN_LEFT_POINTERS,
        "pacman_right_source_pointers": PACMAN_RIGHT_POINTERS,
        "pacman_frames": PACMAN_FRAMES,
        "pacman_tile_height": PACMAN_HEIGHT,
        "pacman_pass_steps": PACMAN_COUNTS,
        "pacman_prefixes": PACMAN_PREFIXES,
        "pacman_atlas_top": PACMAN_TOP,
        "pacman_cells": PACMAN_SLOTS,
        "palette": "Retail bitplane indices converted with destination raster Copper colors",
        "fish_and_crawler_stencil": "$1A324 40x100 linear bits, lookup Y-16",
        "verified_motion_tables": True,
        "simplified_event_scheduler": True,
        "spider_game_state_interruptions_approximated": True,
        "foam_implemented": False,
    }
    MANIFEST.write_text(json.dumps(manifest, indent=2) + "\n")
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--retail-image", type=Path,
                        help="Optional original unpacked IK+.Image for table verification")
    args = parser.parse_args()
    atlas = generate(args.retail_image)
    print(f"Wrote {ATLAS} ({atlas.width}x{atlas.height}): "
          f"{FISH_SLOTS} fish, {CRAWLER_SLOTS} crawler, "
          f"{SPIDER_SLOTS} spider, {BIRD_SLOTS} bird, "
          f"{PACMAN_SLOTS} Pac-Man sprites")
