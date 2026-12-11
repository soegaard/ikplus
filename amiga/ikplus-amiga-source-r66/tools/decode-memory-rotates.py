#!/usr/bin/env python3
"""Recover audited memory ROXL/ROXR operations in shadows and title effects.

IRA 2.09 emits these known four-byte instructions as two DC.W lines.
Only the listed code intervals and the exact (d16,A0) encodings are handled.
Each replacement retains an address/opcode comment; reassembly is the final
authority. Already decoded input is accepted without modification.
"""

from __future__ import annotations

import argparse
import re
from pathlib import Path


REGIONS = [
    (0x5470, 0x54B4, 1, "title strip right"),
    (0x54B4, 0x5504, 1, "title strip left"),
    (0x562E, 0x56AA, 15, "title card separation"),
    (0xB00A, 0xB706, 333, "floor-shadow edge filter"),
]
PAIR = re.compile(
    r"^\tDC\.W\t\$(e[45]e8)\s*;([0-9a-f]{5,6})\n"
    r"\tDC\.W\t\$([0-9a-f]{4})\s*;([0-9a-f]{5,6})\n",
    re.MULTILINE | re.IGNORECASE,
)
DECODED = re.compile(
    r"^\tROX[LR]\.W\t\(-?\d+,A0\)\s*;([0-9a-f]{5,6}):\s*(e[45]e8[0-9a-f]{4})$",
    re.MULTILINE | re.IGNORECASE,
)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    args = parser.parse_args()
    original = args.source.read_text()
    replacements = 0

    def replace(match: re.Match[str]) -> str:
        nonlocal replacements
        opcode, address, displacement, following = match.groups()
        address_value = int(address, 16)
        region = next((r for r in REGIONS if r[0] <= address_value < r[1]), None)
        if region is None:
            return match.group(0)
        if int(following, 16) != address_value + 2 or address_value + 4 > region[1]:
            raise ValueError(f"Non-adjacent memory-rotate words at ${address_value:X}")
        value = int(displacement, 16)
        signed = value - 0x10000 if value & 0x8000 else value
        mnemonic = "ROXL" if int(opcode, 16) == 0xE5E8 else "ROXR"
        replacements += 1
        return (f"\t{mnemonic}.W\t({signed},A0)\t\t"
                f";{address_value:05x}: {opcode.lower()}{displacement.lower()}\n")

    updated = PAIR.sub(replace, original)
    total = 0
    for start, end, expected, name in REGIONS:
        count = sum(start <= int(m[1], 16) < end for m in DECODED.finditer(updated))
        if count != expected:
            raise ValueError(f"Expected {expected} memory rotates in {name}; found {count}")
        total += count
    if updated != original:
        args.source.write_text(updated)
    print(f"Memory rotates: {replacements} decoded; {total} verified instruction lines")


if __name__ == "__main__":
    main()
