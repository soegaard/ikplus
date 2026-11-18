#!/usr/bin/env python3
"""Recover the IK+ Amiga sea/sunset effect from its original 68000 tables.

The game synthesizes the reflected sun and eighteen shoreline pixels every
frame by writing individual bitplane bytes.  A fixed Skia sprite atlas with
nine variants of each row/shore point reproduces those writes without a
per-frame GPU readback or a custom shader.

With ``--retail-image``, verify and extract the *data tables*, not game code:

    python3 extract-retail-water.py --retail-image /path/to/unpacked.bin

Subsequent atlas rebuilds require only the bundled JSON data, palette changes,
and indexed background:

    python3 extract-retail-water.py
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
MANIFEST = ASSETS / "retail_water_tables.json"
ATLAS = ASSETS / "retail_water_atlas.png"
RETAIL_SHA1 = "87e53039e2330e6fc626e9938555745be88e71e6"
LOAD_OFFSET = 0x600  # Runtime addresses = offsets in the unpacked image + $600.
SUN_X, SUN_Y, SUN_WIDTH, SUN_ROWS = 128, 78, 64, 21
SHORE_COUNT = 18
VARIANT_COUNT = 9


def extract_from_binary(binary):
    assert hashlib.sha1(binary).hexdigest() == RETAIL_SHA1, "Wrong retail binary"

    def block(address, count):
        offset = address - LOAD_OFFSET
        return binary[offset:offset + count]

    def words(address, count, width):
        return [int.from_bytes(block(address + width * i, width), "big")
                for i in range(count)]

    # $18A04 initial phases; $18A60 wave height and per-byte masks;
    # $18AAA 21 by 12 row-specific choices from the nine tile patterns.
    tables = {
        "source": "Verified IK+ Amiga retail data tables; no executable code",
        "image_sha1": RETAIL_SHA1,
        "runtime_load_offset": LOAD_OFFSET,
        "initial_phases": list(block(0x18A04, SUN_ROWS)),
        "phase_delta": [31] * SUN_ROWS,  # $18A40 initializes to $1F.
        "phase_level": list(block(0x18A60, 32)),
        "mask_low": list(block(0x18A80, VARIANT_COUNT)),
        "mask_high": list(block(0x18A89, VARIANT_COUNT)),
        "row_variants": [list(block(0x18AAA + row * 12, 12))
                         for row in range(SUN_ROWS)],
        "patterns": [list(block(0x18BB2 + variant * 16, 16))
                     for variant in range(VARIANT_COUNT)],
        "shore_offsets": words(0x18D56, SHORE_COUNT, 4),
        "shore_mask_sources": words(0x18D9E, SHORE_COUNT, 2),
        "reseed_deltas": list(block(0x19190, 16)),
        "display": {
            "sun_rect": [SUN_X, SUN_Y, SUN_WIDTH, SUN_ROWS],
            "shore_count": SHORE_COUNT,
            "bitplane_bytes_per_screen_row": 160,
            "pattern_atlas_rect": [0, 0, 576, 21],
            "shore_atlas_rect": [0, 21, 72, 18],
        },
    }
    assert max(max(row) for row in tables["row_variants"]) == 8
    assert max(tables["phase_level"]) == 11
    assert tables["shore_mask_sources"] == [
        20, 19, 18, 16, 14, 13, 11, 10, 8, 5,
        23, 24, 27, 30, 33, 35, 36, 38]
    return tables


def unpack_pattern(pattern):
    """$18CE2: longwords 0/1 -> plane2, longwords 2/3 -> plane3.

    Plane0 is zero, plane1 is all ones.  Amiga palette index for each pixel is
    2 + (4 if plane2 set) + (8 if plane3 set).
    """
    assert len(pattern) == 16
    p2 = int.from_bytes(bytes(pattern[:8]), "big")
    p3 = int.from_bytes(bytes(pattern[8:]), "big")
    return [2 + (4 if p2 & (1 << (63 - i)) else 0)
            + (8 if p3 & (1 << (63 - i)) else 0) for i in range(64)]


def validate_tables(tables):
    assert len(tables["initial_phases"]) == SUN_ROWS
    assert len(tables["phase_delta"]) == SUN_ROWS
    assert len(tables["phase_level"]) == 32
    assert len(tables["mask_low"]) == len(tables["mask_high"]) == VARIANT_COUNT
    assert len(tables["row_variants"]) == SUN_ROWS
    assert all(len(row) == 12 and all(0 <= f < 9 for f in row)
               for row in tables["row_variants"])
    assert len(tables["patterns"]) == VARIANT_COUNT
    assert all(len(pattern) == 16 for pattern in tables["patterns"])
    assert len(tables["shore_offsets"]) == SHORE_COUNT
    assert len(tables["shore_mask_sources"]) == SHORE_COUNT
    assert len(tables["reseed_deltas"]) == 16
    assert tables["phase_level"][:5] == [6, 7, 8, 9, 10]
    assert tables["mask_low"] == [0, 1, 3, 7, 15, 31, 63, 127, 255]
    assert tables["mask_high"] == [0, 128, 192, 224, 240, 248, 252, 254, 255]


def build_atlas(tables, *, save=True):
    validate_tables(tables)
    copper = json.loads((ASSETS / "retail_copper_palette.json").read_text())
    palette = palettes_by_row(copper["events"])
    indexed = Image.open(ASSETS / "game_background_indexed.png")
    assert indexed.mode == "P" and indexed.size == (320, 200)
    base = indexed.load()
    out = Image.new("RGB", (576, 21 + SHORE_COUNT))
    pixels = out.load()

    # The sun's reflection overwrites x128..191 at y78..98.  It changes
    # 21 independent 64-pixel scanlines, not a single global frame index.
    for row in range(SUN_ROWS):
        y = SUN_Y + row
        colors = [rgb12(word) for word in palette[y]]
        for variant, pattern in enumerate(tables["patterns"]):
            indices = unpack_pattern(pattern)
            for dx, color in enumerate(indices):
                # Retail $18D40 masks all four bitplanes of a 32-pixel area
                # on the *bottom* reflection row to expose the pier outline.
                if row == SUN_ROWS - 1 and 16 <= dx < 48:
                    maskbit = (0xC00FFFC3 >> (47 - dx)) & 1
                    if not maskbit:
                        color = 0
                pixels[variant * 64 + dx, row] = colors[color]

    # $18DC2 adjusts a single bitplane byte at each shoreline location. It
    # preserves static backdrop planes 0 and 3, but sets planes 1 and 2 to
    # the moving masks from $18893 (low and high mask arrays).
    for point, offset in enumerate(tables["shore_offsets"]):
        x = (offset % 160) * 8
        y = offset // 160
        assert 0 <= x <= 312 and 0 <= y < 200
        colors = [rgb12(word) for word in palette[y]]
        source = tables["shore_mask_sources"][point]
        assert 0 <= source < 42
        for variant in range(VARIANT_COUNT):
            mask = tables["mask_low" if source < 21 else "mask_high"][variant]
            for dx in range(8):
                masked = bool(mask & (1 << (7 - dx)))
                color = (base[x + dx, y] & 9) | (6 if masked else 0)
                pixels[variant * 8 + dx, 21 + point] = colors[color]

    if save:
        out.save(ATLAS, optimize=True)
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--retail-image", type=Path,
                        help="Verified decompressed IK+.Image; optional after extraction")
    args = parser.parse_args()
    if args.retail_image:
        tables = extract_from_binary(args.retail_image.read_bytes())
        MANIFEST.write_text(json.dumps(tables, indent=2) + "\n")
    else:
        tables = json.loads(MANIFEST.read_text())
    image = build_atlas(tables)
    print(f"Wrote {ATLAS} ({image.width}x{image.height}), "
          "21 sun scanlines and 18 shoreline points, 9 variants each")


if __name__ == "__main__":
    main()
