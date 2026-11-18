#!/usr/bin/env python3
"""Extract original per-byte water/foam displacement tables at $18E04.

The runtime $18F44..$1918E writes eight animated bytes (twelve mirrored
sites) into bitplane zero.  These data files let Racket reproduce its
color-index changes without a GPU shader or texture uploads per frame.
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
JSON = ASSETS / "retail_foam_tables.json"
PALETTE_LUT = ASSETS / "retail_foam_palette.png"
INDEX_BYTES = ASSETS / "retail_foam_background_indices.bin"
RETAIL_SHA1 = "87e53039e2330e6fc626e9938555745be88e71e6"
BASES = ((0x32BA, 0x3DED), (0x30D6,), (0x30C0,))


def runtime_words(image, runtime, count):
    return [int.from_bytes(image[runtime - 0x600 + i * 2:
                                 runtime - 0x600 + i * 2 + 2], "big")
            for i in range(count)]


def extract(image):
    assert hashlib.sha1(image).hexdigest() == RETAIL_SHA1
    return {
        "source": "retail Amiga $18F44..$1918E; data tables at $18E04/$18E84/$18EC4",
        "image_sha1": RETAIL_SHA1,
        "sites": [list(bases) for bases in BASES],
        "offset_table_64_top": runtime_words(image, 0x18E04, 64),
        "offset_table_32_middle": runtime_words(image, 0x18E84, 32),
        "offset_table_64_bottom": runtime_words(image, 0x18EC4, 64),
        "mask_indices": [[19, 41], [17, 39], [38, 40], [6, 32],
                         [15, 16], [16, 17], [16, 37], [17, 40]],
        "mask_special_operations": {"1": "xor-0xC3", "6": "and-0xDF"},
        "bitplane_overwritten": 0,
        "original_entropy_and_phase_seeds_reproduced": False,
        "renderer_texture_regeneration_per_frame": False,
    }


def validate_tables(tables):
    assert tables["sites"] == [list(bases) for bases in BASES]
    assert len(tables["offset_table_64_top"]) == 64
    assert len(tables["offset_table_32_middle"]) == 32
    assert len(tables["offset_table_64_bottom"]) == 64
    assert tables["offset_table_64_top"][:6] == [0, 1, 320, 321, 480, 481]
    assert tables["offset_table_32_middle"][:4] == [2566, 2567, 2886, 2887]
    assert tables["offset_table_64_bottom"][:4] == [2080, 2081, 2080, 2081]
    # All stored displacements select byte 0 (the lowest) of a 40-byte
    # bitplane row, not another bitplane or data outside the 320x200 scene.
    for offsets, bases in ((tables["offset_table_64_top"], BASES[0]),
                           (tables["offset_table_32_middle"], BASES[1]),
                           (tables["offset_table_64_bottom"], BASES[2])):
        for displacement in offsets:
            for base in bases:
                address = base + (displacement if base != 0x3DED else -displacement)
                row, byte_x = divmod(address, 160)
                assert 0 <= row < 200 and 0 <= byte_x < 40, (base, displacement)
                # The separate foam byte routines never overwrite the main
                # 64-pixel sun reflection atlas interval x128..191.
                assert byte_x < 16 or byte_x >= 24


def rebuild(tables):
    validate_tables(tables)
    indexed = Image.open(ASSETS / "game_background_indexed.png")
    assert indexed.mode == "P" and indexed.size == (320, 200)
    INDEX_BYTES.write_bytes(indexed.tobytes())
    palette = palettes_by_row(json.loads(
        (ASSETS / "retail_copper_palette.json").read_text())["events"])
    image = Image.new("RGB", (16, 200))
    for y in range(200):
        for i in range(16):
            image.putpixel((i, y), rgb12(palette[y][i]))
    image.save(PALETTE_LUT)
    return image


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--retail-image", type=Path)
    args = parser.parse_args()
    if args.retail_image:
        data = extract(args.retail_image.read_bytes())
        JSON.write_text(json.dumps(data, indent=2) + "\n")
    else:
        data = json.loads(JSON.read_text())
    rebuild(data)
    print(f"Wrote {PALETTE_LUT} and {INDEX_BYTES}, original 64/32/64 foam offsets")
