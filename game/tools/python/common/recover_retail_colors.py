#!/usr/bin/env python3
"""Restore the *retail Amiga* display colors to extracted IK+ artwork.

The original 320x200 bitmap stores four-bit color indices, not RGB colors.
Its Atari ST development palette was suitable for locating the artwork, but
the Amiga retail game programs a Copper list to change colors by raster row.

Run once with a decompressed retail IK+.Image to extract a standalone JSON
copy of those Copper palette changes and render the recolored PNG assets:

    python3 recover_retail_colors.py --retail-image /path/to/IK+.Image.unpacked

The resulting folder can later be regenerated without the binary by running
the script with no arguments. Only Pillow is required. The entire executable
is NOT distributed with this demonstration.
"""

from common.paths import GAME_ROOT, TOOL_ROOT
import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image


HERE = GAME_ROOT
ASSETS = HERE / "assets"
COLOR_EVENTS = ASSETS / "retail_copper_palette.json"
RETAIL_SHA1 = "87e53039e2330e6fc626e9938555745be88e71e6"
COPPER_OFFSET = 0x5F0
COPPER_END = 0x874
DISPLAY_START_Y = 0x34  # DIWSTRT = $3481 in the same retail Copper list.
SCENE_WIDTH = 320
SCENE_HEIGHT = 200


def extract_copper_events(image_bytes):
    """Return ordered (beam_y, color_register_number, RGB4_word) writes."""
    assert hashlib.sha1(image_bytes).hexdigest() == RETAIL_SHA1, (
        "Unpacked retail image does not match the known-good SHA-1"
    )
    events = []
    beam_y = None
    for offset in range(COPPER_OFFSET, COPPER_END, 4):
        op = int.from_bytes(image_bytes[offset:offset + 2], "big")
        value = int.from_bytes(image_bytes[offset + 2:offset + 4], "big")
        if op == 0xFFFF and value == 0xFFFE:
            break
        if op & 1:  # WAIT; all palette-change waits use vertical position.
            beam_y = (op >> 8) & 0xFF
        elif 0x180 <= op <= 0x19E and beam_y is not None:
            events.append([beam_y, (op - 0x180) // 2, value])
    assert len(events) == 101, f"Unexpected Copper color-event count: {len(events)}"
    assert [event[:2] for event in events[:2]] == [[0x21, 1], [0x21, 2]]
    assert events[-1] == [0xF4, 7, 0]
    return events


def rgb12(word):
    """Amiga $RGB nibble notation -> three eight-bit RGB values."""
    return ((word >> 8 & 15) * 17,
            (word >> 4 & 15) * 17,
            (word & 15) * 17)


def palettes_by_row(events):
    palette = [0] * 16
    result = []
    next_event = 0
    for y in range(SCENE_HEIGHT):
        beam_y = y + DISPLAY_START_Y
        while next_event < len(events) and events[next_event][0] <= beam_y:
            _, index, word = events[next_event]
            palette[index] = word
            next_event += 1
        result.append(tuple(palette))
    return result


def rewrite_background(indexed_path, output_path, palettes):
    image = Image.open(indexed_path)
    assert image.mode == "P" and image.size == (SCENE_WIDTH, SCENE_HEIGHT)
    output = Image.new("RGB", image.size)
    src = image.load()
    dst = output.load()
    for y in range(SCENE_HEIGHT):
        colors = tuple(map(rgb12, palettes[y]))
        for x in range(SCENE_WIDTH):
            dst[x, y] = colors[src[x, y]]
    output.save(output_path)


def rewrite_sprite_palette(path, retail_bottom_palette, *, fighter=False):
    """Change RGB palette entries without touching indexed pixels or alpha."""
    image = Image.open(path)
    assert image.mode == "P", (path, image.mode)
    palette = image.getpalette() or [0] * 768
    palette = (palette + [0] * 768)[:768]
    for local_index in range(8 if fighter else 16):
        if local_index == 0:
            continue  # index 0 is transparency, not opaque Amiga COLOR00.
        global_index = local_index * 2 if fighter else local_index
        r, g, b = rgb12(retail_bottom_palette[global_index])
        palette[3 * local_index:3 * local_index + 3] = [r, g, b]
    image.putpalette(palette)
    image.info["transparency"] = 0
    image.save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--retail-image", type=Path,
                        help="uncompressed, SHA-1 verified IK+.Image binary")
    args = parser.parse_args()

    if args.retail_image:
        events = extract_copper_events(args.retail_image.read_bytes())
        manifest = {
            "source": "IK+ Amiga retail executable, verified SHA-1",
            "image_sha1": RETAIL_SHA1,
            "unpacked_copper_offset": f"0x{COPPER_OFFSET:05x}",
            "unpacked_copper_end": f"0x{COPPER_END:05x}",
            "display_start_beam_y": DISPLAY_START_Y,
            "events_format": "[beam_y, color_register_0_to_15, amiga_rgb12_word]",
            "events": events,
        }
        COLOR_EVENTS.write_text(json.dumps(manifest, indent=2) + "\n")
    else:
        if not COLOR_EVENTS.is_file():
            parser.error("No palette manifest; supply --retail-image first")
        events = json.loads(COLOR_EVENTS.read_text())["events"]

    palettes = palettes_by_row(events)
    # Guards for the sunset ramp, sea, and fighter/foreground palette changes.
    assert palettes[65][7] == 0xFF0  # yellow sun, in the sunset band
    assert palettes[90][6] == 0x26F  # blue sea after the horizon
    assert palettes[120][2] == 0xC88  # pink skin tone
    assert palettes[120][4] == 0xCCC  # light fighter gi

    rewrite_background(ASSETS / "game_background_indexed.png",
                       ASSETS / "game_background.png", palettes)

    # The recovered balls are drawn at y=128..181; shield and fighter are
    # also in the lower game area. All use the steady post-$A7 palette.
    bottom = palettes[160]
    rewrite_sprite_palette(ASSETS / "balls_and_head_atlas.png", bottom)
    for path in sorted((ASSETS / "shields").glob("*.png")):
        rewrite_sprite_palette(path, bottom)
    for path in sorted((ASSETS / "fighters").glob("*.png")):
        # The three fighter source bitplanes encode local 0..7, corresponding
        # to the Amiga hardware indices 0,2,4,...,14.
        rewrite_sprite_palette(path, bottom, fighter=True)
    print("Restored Amiga retail palette for background, balls, shields, fighters")
    print(f"Copper color changes: {len(events)}, native screen: 320x200")


if __name__ == "__main__":
    main()
