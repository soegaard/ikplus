#!/usr/bin/env python3
"""Extract the bomb bonus's prepared artwork and tables from the R66 listing."""

import argparse
import hashlib
import importlib.util
import json
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT.parent / "amiga/ikplus-amiga-source-r66/source/ikplus.asm"
DOCS = ROOT.parent / "amiga/ikplus-amiga-source-r66/docs"
EXPECTED_IMAGE = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"

spec = importlib.util.spec_from_file_location("retail_fight_extractor", ROOT / "extract-retail-fight.py")
fight = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fight)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def extract(read, listing_hash):
    contract_data = (DOCS / "bomb-runtime-contracts.json").read_bytes()
    contract = json.loads(contract_data)
    art = json.loads((DOCS / "artwork-preparation.json").read_text())
    source_bank = next(b for b in art["bank_conversion"]["banks"] if b["name"] == "FishLeftSpriteStrip")
    original = read(0x1CA5C, 32000)
    assert digest(original) == source_bank["stored_sha256"]
    sheet = fight.prepared_bitmap(original)
    assert digest(sheet) == source_bank["prepared_sha256"]
    blob = bytearray()
    segments = []

    def add(name, address, data, width=0, height=0):
        segments.append(dict(name=name, address=address, offset=len(blob), length=len(data),
                             width=width, height=height, sha256=digest(data)))
        blob.extend(data)

    def one_plane(address, height):
        offset = address - 0x1CA5C
        return b"".join(
            bytes((word >> (15 - bit)) & 1 for bit in range(16))
            for y in range(height)
            for word in (struct.unpack_from(">H", sheet, offset + 160 * y)[0],))

    def four_planes(address, height):
        offset = address - 0x1CA5C
        return b"".join(
            fight.indices(tuple(struct.unpack_from(">H", sheet, offset + 160*y + 40*p)[0]
                                for p in range(4))) for y in range(height))

    def table(name, address, size):
        data = read(address, size)
        row = contract["tables"].get(name)
        if row:
            assert data.hex() == row["bytes_hex"], name
        add(name, address, data)

    table("BombSpawnIntervalsByRound", 0xC5A4, 8)
    table("BombInitialSpawnColumns", 0xC994, 10)
    table("BombFuseSpritePointers", 0xCB60, 39*4)
    table("BombFragmentSpinSteps", 0xCE36, 16)
    table("BombFragmentXOffsets", 0xCF84, 4)
    table("BombFragmentYOffsets", 0xCF88, 4)
    table("BombFragmentVelocityXAdjustments", 0xCF8C, 32)
    table("BombFragmentInitialVelocityY", 0xCFAC, 32)
    table("BonusHitReactionMoveChoices", 0xBC5E, 2)
    add("body", 0x22E7C, one_plane(0x22E7C, 10), 16, 10)
    add("kick-strip", 0x22DBC, one_plane(0x22DBC, 1), 16, 1)
    pointers = struct.unpack(">39I", read(0xCB60, 156))
    for i, address in enumerate(pointers):
        add(f"fuse-{i}", address, four_planes(address, 13), 16, 13)
    for kind in range(4):
        for phase in range(8):
            address = 0x1DC94 + 0x640*kind + 2*phase
            add(f"fragment-{kind}-{phase}", address, one_plane(address, 9), 16, 9)
    manifest = dict(schema="ikplus.retail-bomb.v1", reference_image_sha256=EXPECTED_IMAGE,
                    listing_sha256=listing_hash, contract_sha256=digest(contract_data),
                    prepared_sheet_sha256=digest(sheet), blob_sha256=digest(blob), segments=segments)
    return {"data.bin": bytes(blob),
            "manifest.json": (json.dumps(manifest, indent=2, sort_keys=True) + "\n").encode()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=SOURCE)
    parser.add_argument("--output", type=Path, default=ROOT / "assets/bomb")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    files = extract(fight.listing_reader(args.source), digest(args.source.read_bytes()))
    if args.check:
        for name, data in files.items():
            assert (args.output / name).read_bytes() == data, name
    else:
        args.output.mkdir(parents=True, exist_ok=True)
        for name, data in files.items():
            (args.output / name).write_bytes(data)


if __name__ == "__main__":
    main()
