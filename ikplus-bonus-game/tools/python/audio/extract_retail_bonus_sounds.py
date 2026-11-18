#!/usr/bin/env python3
"""Export the programmed Paula sample ranges from the R66 source or image."""

from common.paths import GAME_ROOT, TOOL_ROOT
import argparse
import hashlib
import json
from pathlib import Path

from common.retail_data import RetailData

ROOT = GAME_ROOT
R66 = ROOT.parent / "amiga" / "ikplus-amiga-source-r66"
PCM = ROOT / "assets" / "sounds" / "pcm"
FIGHT_PCM = ROOT / "assets" / "sounds" / "fight-pcm"
IMAGE_SHA256 = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
ORIGIN = 0x600
IDS = (0x03, 0x0B, 0x0D, 0x0E, 0x0F, 0x11)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def extract(read, catalog, ids=IDS):
    effects = []
    for effect in ids:
        row = next(r for r in catalog["samples"] if r["id"] == effect)
        size = ((row["stored_bytes"] & 0xFFFF) >> 1 & 0x7FFE) * 2
        stored = read(row["stored_start"], row["stored_bytes"])
        played = read(row["programmed_start"], size)
        if (size != row["programmed_bytes"] or
                sha(stored) != row["stored_sha256"] or
                sha(played) != row["programmed_sha256"]):
            raise ValueError(f"Effect 0x{effect:02X} does not match the R66 catalog")
        record = {key: row[key] for key in (
            "id", "stored_start", "stored_end_exclusive", "stored_bytes",
            "stored_sha256", "programmed_start", "programmed_end_exclusive",
            "programmed_bytes", "programmed_sha256")}
        record["file"] = f"{effect:02x}.pcm"
        effects.append((record, played))
    return effects


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    inputs = parser.add_mutually_exclusive_group()
    inputs.add_argument("--source", type=Path, default=R66 / "source" / "ikplus.asm")
    inputs.add_argument("--image", type=Path)
    parser.add_argument("--catalog", type=Path, default=R66 / "docs" / "effect-samples.json")
    parser.add_argument("--fight-bank", action="store_true",
                        help="export the remaining 12 effects used by the fight bank")
    parser.add_argument("--check", action="store_true", help="verify the packaged bytes")
    args = parser.parse_args()

    if args.image:
        binary = args.image.read_bytes()
        if len(binary) != 362496 or sha(binary) != IMAGE_SHA256:
            parser.error("image must match the unpacked retail R66 reference")

        def read(start, length):
            return binary[start - ORIGIN : start - ORIGIN + length]
    else:
        read = RetailData(args.source).read

    ids = tuple(i for i in range(18) if i not in IDS) if args.fight_bank else IDS
    effects = extract(read, json.loads(args.catalog.read_text()), ids)
    directory = FIGHT_PCM if args.fight_bank else PCM
    manifest = {
        "schema_version": 1,
        "encoding": "signed 8-bit mono PCM",
        "source": "IK+ Amiga R66 effect-samples catalog",
        "reference_image_sha256": IMAGE_SHA256,
        "runtime_address_bias": ORIGIN,
        "pal_clock_hz": 3546895,
        "effects": [record for record, _ in effects],
    }
    files = [(record["file"], data) for record, data in effects]
    files.append(("manifest.json", (json.dumps(manifest, indent=2) + "\n").encode()))
    if args.check:
        for name, data in files:
            if (directory / name).read_bytes() != data:
                parser.error(f"{directory.name}/{name} differs from the R66 sample bank")
    else:
        directory.mkdir(parents=True, exist_ok=True)
        for name, data in files:
            (directory / name).write_bytes(data)
    print(f"Verified {len(effects)} effects ({sum(len(d) for _, d in effects)} bytes)")


if __name__ == "__main__":
    main()
