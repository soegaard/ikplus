#!/usr/bin/env python3
"""Extract the retail ball sprite's opaque pixel masks, for collision research.

Original $C384-$C3A2 computes bitmap address
    $1E2BC + design*$6E0 + phase*2
and passes the resulting bitmap to $1BCA8/$1BDBA.  Those helpers combine
four 16-bit bitplane words at 0,$28,$50,$78 on each of 12 successive
$A0-byte rows.  A union of the four planes is the object's collision mask.

The decompressed retail image is needed as input but never copied verbatim
into the generated output.  These are derived gameplay collision silhouettes.
"""

import argparse
import hashlib
import json
from pathlib import Path

IMAGE_SHA1 = "87e53039e2330e6fc626e9938555745be88e71e6"
BASE = 0x1E2BC - 0x600
VARIANT_STRIDE = 0x6E0
ROW_STRIDE = 0xA0


def masks_from_retail(image):
    if hashlib.sha1(image).hexdigest() != IMAGE_SHA1:
        raise ValueError("unexpected retail image SHA1")
    masks = []
    for variant in range(8):
        frames = []
        for phase in range(9):
            rows = []
            for y in range(12):
                offset = BASE + VARIANT_STRIDE * variant + 2 * phase + y * ROW_STRIDE
                opaque = 0
                for bitplane_offset in (0x00, 0x28, 0x50, 0x78):
                    opaque |= int.from_bytes(
                        image[offset + bitplane_offset:offset + bitplane_offset + 2],
                        "big",
                    )
                rows.append(f"{opaque:04x}")
            frames.append(rows)
        masks.append(frames)
    return masks


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("retail_image", type=Path)
    parser.add_argument("--json", type=Path, required=True)
    parser.add_argument("--png", type=Path, help="optional contact sheet")
    args = parser.parse_args()
    masks = masks_from_retail(args.retail_image.read_bytes())
    args.json.write_text(json.dumps({
        "provenance_sha1": IMAGE_SHA1,
        "coordinate_note": "Each hexadecimal row is a 16-bit MSB-first opaque mask",
        "width": 16, "height": 12, "variants": 8, "phases": 9,
        "masks": masks,
    }, indent=1) + "\n")
    print("Wrote 8 x 9 opaque masks:", args.json)
    if args.png:
        try:
            from PIL import Image, ImageDraw
        except ImportError as exc:
            raise SystemExit("PNG preview needs Pillow") from exc
        zoom, pad, label = 5, 4, 14
        cw, ch = 16 * zoom + pad * 2, 12 * zoom + pad * 2 + label
        sheet = Image.new("RGB", (9 * cw, 8 * ch), (27, 30, 42))
        painter = ImageDraw.Draw(sheet)
        for design, frames in enumerate(masks):
            for phase, rows in enumerate(frames):
                px, py = phase * cw + pad, design * ch + pad + label
                painter.text((px, py - label), f"{design}:{phase}", fill="white")
                for y, word in enumerate(rows):
                    bitmap = int(word, 16)
                    for x in range(16):
                        if bitmap & (0x8000 >> x):
                            painter.rectangle((px + zoom * x, py + zoom * y,
                                               px + zoom * (x + 1) - 1,
                                               py + zoom * (y + 1) - 1), fill=(224, 225, 232))
        sheet.save(args.png)
        print("Wrote contact sheet:", args.png)


if __name__ == "__main__":
    main()
