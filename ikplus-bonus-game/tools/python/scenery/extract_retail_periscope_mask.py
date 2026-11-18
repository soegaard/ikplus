#!/usr/bin/env python3
"""Reproduce the retail Amiga IK+ periscope blit mask from an unpacked binary.

The 68000 renderer at $1BBA0 computes A4 from $1A324, using 40 mask bytes
per scanline. The periscope only reads mask rows 67..91, so 100 rows suffice.
The source executable is *not* shipped with the demo; the extracted 4000-byte
mask is included instead to keep scene extraction completely reproducible.

Usage: python3 extract-retail-periscope-mask.py path/to/retail_ikplus_unpacked.bin
"""

from common.paths import GAME_ROOT, TOOL_ROOT
import argparse
import hashlib
from pathlib import Path


HERE = GAME_ROOT
DEST = HERE / "assets/retail_periscope_mask.bin"
EXPECTED_SOURCE_SHA1 = "87e53039e2330e6fc626e9938555745be88e71e6"
RUNTIME_LOAD_BASE = 0x600
MASK_RUNTIME_ADDRESS = 0x1A324
MASK_BYTES_PER_ROW = 40
MASK_ROWS = 100
EXPECTED_MASK_SHA256 = (
    "192235f720a9e9f1380b93dc608f8d4026f459911b35eb484e0abbeade944e8c"
)


def extract(source):
    binary = Path(source).read_bytes()
    actual_sha1 = hashlib.sha1(binary).hexdigest()
    if actual_sha1 != EXPECTED_SOURCE_SHA1:
        raise ValueError(f"unexpected unpacked IK+ image SHA1: {actual_sha1}")
    start = MASK_RUNTIME_ADDRESS - RUNTIME_LOAD_BASE
    mask = binary[start:start + MASK_BYTES_PER_ROW * MASK_ROWS]
    if hashlib.sha256(mask).hexdigest() != EXPECTED_MASK_SHA256:
        raise ValueError("periscope mask bytes do not match the verified retail data")
    return mask


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("unpacked_binary", type=Path)
    args = parser.parse_args()
    mask = extract(args.unpacked_binary)
    DEST.write_bytes(mask)
    print(f"Wrote {len(mask)} original mask bytes to {DEST.name}")


if __name__ == "__main__":
    main()
