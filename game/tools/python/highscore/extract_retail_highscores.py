#!/usr/bin/env python3
"""Package the additional artwork and tables used by Amiga high-score mode."""

from common.paths import GAME_ROOT, TOOL_ROOT
import argparse
import json
from pathlib import Path

ROOT = GAME_ROOT
from common.paths import SOURCE_ROOT as R66
from common.listing import (REFERENCE, indices, listing_reader, prepared_bitmap,
                            require, sha)


def decode_border(planar):
    """Read eight variants from a four-plane, 160-byte raster."""
    pixels = bytearray()
    for variant in range(8):
        for y in range(3):
            words = [int.from_bytes(planar[start:start + 2], "big")
                     for plane in range(4)
                     for start in [variant * 2 + y * 160 + plane * 40]]
            pixels.extend(indices(words))
    return bytes(pixels)


def extract(source, contracts):
    read = listing_reader(source)
    data = bytearray()
    sections = []

    def add(name, address, body):
        sections.append(dict(name=name, address=address, offset=len(data),
                             length=len(body), sha256=sha(body)))
        data.extend(body)

    tables = {table["label"]: table for table in contracts["tables"]}
    for name, label in (("seed", "DefaultHighScoreInitialsText"),
                        ("initials-cells", "InitialsRowCellOffsets")):
        table = tables[label]
        address = table["runtime_address"]
        body = read(address, table["byte_count"])
        require(body == bytes(table["bytes"]) and sha(body) == table["sha256"],
                f"high-score contract differs for {label}")
        add(name, address, body)
    headings = read(0xAB32, 28)
    require(sha(headings) == "da8969824318f87a8d73d6925bbb849288a3cd61b4338da2adeb9fecfd1bb197",
            "unexpected English heading bytes")
    add("headings", 0xAB32, headings)
    # Startup converts the sprite sheet at $1CA5C to scanline planes before
    # DrawHighScoreBorderPiece reads the artwork at $22A9C.
    sheet_address = 0x1CA5C
    border_address = 0x22A9C
    sheet = prepared_bitmap(read(sheet_address, 32000))
    start = border_address - sheet_address
    border = sheet[start:start + 456]
    require(sha(border) == "a90e766dc301cad5730e22c59e91eec0026299ff2feed38679cd919fca842486",
            "unexpected prepared planar border bytes")
    add("border", border_address, decode_border(border))
    manifest = dict(schema="ikplus.retail-highscores.v1", reference_image_sha256=REFERENCE,
                    blob_sha256=sha(data), border_planar_sha256=sha(border), sections=sections)
    return {"data.bin": bytes(data),
            "manifest.json": (json.dumps(manifest, indent=2) + "\n").encode("utf-8")}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=R66 / "source/ikplus.asm")
    parser.add_argument("--contracts", type=Path, default=R66 / "docs/highscore-contracts.json")
    parser.add_argument("--output", type=Path, default=ROOT / "assets/highscore")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    try:
        files = extract(args.source, json.loads(args.contracts.read_bytes()))
        if not args.check:
            args.output.mkdir(parents=True, exist_ok=True)
        for name, body in files.items():
            target = args.output / name
            if args.check:
                require(target.read_bytes() == body, f"{name} differs from R66")
            else:
                target.write_bytes(body)
        print("R66 Top 50 bank: 51 initials seeds, six cell offsets, headings and eight border variants")
    except (OSError, KeyError, ValueError) as error:
        parser.exit(1, f"High-score extraction: {error}\n")


if __name__ == "__main__":
    main()
