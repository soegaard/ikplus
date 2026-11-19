#!/usr/bin/env python3
"""Extract the offline R66 reference for the embedded pause and scenery tables.

The game keeps its consumed tables beside their Racket callers. This manifest
preserves all extracted tables and provenance; the validation command compares
the evaluated Racket constants with their original arrays and slices.
"""

from common.paths import GAME_ROOT, TOOL_ROOT
import argparse
import hashlib
import json
import sys
from pathlib import Path

sys.dont_write_bytecode = True

ROOT = GAME_ROOT
R66 = ROOT.parent / "amiga" / "ikplus-amiga-source-r66"
IMAGE_SHA = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
LISTING_SHA = "0c5ffe2b9b9e9338105b836083e682f9dc2b8a12a07f75623a4ca1e574ef667f"
CONTRACTS = ("scenery-event-contracts", "bird-runtime-contracts",
             "creature-runtime-contracts", "leaf-visitor-contracts")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def extract(source, docs):
    if digest(source.read_bytes()) != LISTING_SHA:
        raise ValueError("unexpected R66 assembly listing")
    from common import listing as module
    read = module.listing_reader(source)
    tables = {}
    provenance = {}
    for name in CONTRACTS:
        manifest = json.loads((docs / (name + ".json")).read_text())
        rows = manifest["tables"]
        if isinstance(rows, dict):
            rows = (dict(row, name=key) for key, row in rows.items())
        for row in rows:
            if "values" not in row:
                continue
            start = row.get("address", row.get("start"))
            length = row.get("size", row.get("byte_count", row.get("end_exclusive", 0) - start))
            try:
                raw = read(start, length)
            except ValueError:
                # Some support tables in other contracts are drawn from
                # decoded instruction bytes rather than DC/DS rows.
                if row["name"] in ("SceneryHandlerPointers",):
                    continue
                raise
            if digest(raw) != row["sha256"]:
                raise ValueError(f"R66 table differs: {row['name']} at ${start:x}")
            if "bytes" in row and list(raw) != row["bytes"]:
                raise ValueError(f"R66 byte listing differs: {row['name']}")
            values = row["values"]
            previous = tables.get(row["name"])
            if previous is not None and previous != values:
                raise ValueError(f"conflicting overlapping table: {row['name']}")
            tables[row["name"]] = values
            provenance[row["name"]] = dict(address=start, bytes=length, sha256=digest(raw),
                                           contract=name)
    pause = read(0x5b30, 16)
    if pause[:3] != bytes((76, 56, 36)) or pause[3:16] != bytes.fromhex(
            "16 16 16 16 00 04 0c 17 04 00 22 0a 16"):
        raise ValueError("R66 pause script differs")
    tables["PauseStartPositions"] = list(pause[:3])
    tables["PauseMoveSequence"] = list(pause[3:16])
    provenance["PauseStartPositions"] = dict(address=0x5b30, bytes=3,
                                              sha256=digest(pause[:3]), contract="ikplus.asm")
    provenance["PauseMoveSequence"] = dict(address=0x5b33, bytes=13,
                                            sha256=digest(pause[3:16]), contract="ikplus.asm")
    return dict(schema="ikplus.retail-scenery.v1", reference_image_sha256=IMAGE_SHA,
                source_listing_sha256=LISTING_SHA,
                tables=tables, provenance=provenance)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=R66 / "source/ikplus.asm")
    parser.add_argument("--contracts", type=Path, default=R66 / "docs")
    parser.add_argument("--output", type=Path, default=ROOT / "assets/scenery/manifest.json")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    encoded = (json.dumps(extract(args.source, args.contracts), indent=2, sort_keys=True) + "\n").encode()
    if args.check:
        if args.output.read_bytes() != encoded:
            raise SystemExit("scenery bank differs from R66 source")
        print("Scenery bank matches R66 source")
    else:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_bytes(encoded)
        print(args.output)


if __name__ == "__main__":
    main()
