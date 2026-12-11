#!/usr/bin/env python3
"""Make verified fighter animation tables readable without changing a byte.

Each of the 41 moves is displayed as a DC.B row in three parallel streams.
The script checks IRA's decoded numeric data against an independent extraction
before formatting it; it refuses unexpected labels, expressions or values.
"""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[1]
DIRECTIVE = re.compile(r"^\s*(DC|DS)\.([BWL])\s+([^;]+)", re.MULTILINE)
LABEL = re.compile(r"^[A-Za-z_][A-Za-z_0-9]*:\s*$", re.MULTILINE)

MOVE_NAMES = {
    0x00: "Idle",
    0x01: "Jump up",
    0x02: "Face punch",
    0x03: "Walk forward",
    0x04: "Shin kick",
    0x05: "Footsweep",
    0x06: "Stomach punch",
    0x07: "Walk backward",
    0x08: "Reverse punch",
    0x09: "Flying kick",
    0x0A: "Head butt",
    0x0B: "Stomach kick",
    0x0C: "Face kick",
    0x0D: "Reverse footsweep",
    0x0E: "Reverse back kick",
    0x0F: "Back flip",
    0x10: "Double head-kick",
    0x14: "Context move (original name unknown)",
}


def move_heading(move_id: int) -> str:
    name = MOVE_NAMES.get(move_id)
    return f"Move ${move_id:02X}" + (f" - {name}" if name else "")


def number(value: str) -> int:
    value = value.strip()
    if re.fullmatch(r"\$[0-9a-fA-F]+", value):
        return int(value[1:], 16)
    if re.fullmatch(r"-?[0-9]+", value):
        return int(value)
    raise ValueError(f"Unsupported data expression: {value!r}")


def numeric_bytes(segment: str) -> tuple[bytes, list[re.Match[str]]]:
    matches = list(DIRECTIVE.finditer(segment))
    out = bytearray()
    for match in matches:
        operation, size, operands = match.groups()
        width = {"B": 1, "W": 2, "L": 4}[size]
        if operation == "DS":
            out.extend(bytes(number(operands) * width))
        else:
            for operand in operands.split(","):
                value = number(operand) & ((1 << (width * 8)) - 1)
                out.extend(value.to_bytes(width, "big"))
    if not matches:
        raise ValueError("Expected numeric directives")
    return bytes(out), matches


def end_of_line(text: str, offset: int) -> int:
    newline = text.find("\n", offset)
    return len(text) if newline < 0 else newline + 1


def after_label(text: str, name: str) -> int:
    match = re.search(rf"^{re.escape(name)}:\s*\n", text, re.MULTILINE)
    if match is None:
        raise ValueError(f"Missing expected label {name}")
    return match.end()


def table_segment(text: str, name: str) -> tuple[int, str]:
    start = after_label(text, name)
    following = LABEL.search(text, start)
    if following is None:
        raise ValueError(f"No ending label after {name}")
    return start, text[start:following.start()]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--tables", type=Path,
                        default=PROJECT / "docs" / "fighter-animation-tables.json")
    args = parser.parse_args()
    metadata = json.loads(args.tables.read_text())
    text = args.source.read_text()
    replacements: list[tuple[int, int, str]] = []

    begin = after_label(text, "FighterMoveStartOffsets")
    end = after_label(text, "FighterPoseStream")
    part = text[begin:end]
    data, directives = numeric_bytes(part)
    offsets = metadata["move_offsets"]
    if data != bytes(offsets):
        raise ValueError("Move-offset table differs from the independent extraction")
    alias_labels = LABEL.findall(part)
    if [s.strip() for s in alias_labels] != ["FighterMoveEndOffsets:", "FighterPoseStream:"]:
        raise ValueError(f"Unexpected labels inside move-offset span: {alias_labels}")
    lines = ["\tDC.B\t0\t\t;09e0a: move $00 begins at stream entry 0",
             "FighterMoveEndOffsets:"]
    for pos in range(1, len(offsets), 12):
        values = offsets[pos:pos+12]
        lines.append("\tDC.B\t" + ",".join(map(str, values)) +
                     f"\t;{0x9E0A+pos:05x}: starts/end boundaries {pos}..{pos+len(values)-1}")
    replacements.append((begin, begin + end_of_line(part, directives[-1].end()),
                         "\n".join(lines) + "\n"))

    specs = [
        ("FighterPoseStream", "pose_ids", "pose_ids", 0x9E34, False),
        ("FighterXDeltaStream", "x_delta_bytes", "signed_x_deltas", 0x9F28, False),
        ("FighterFrameFlagStream", "flags", "flags", 0xA01C, True),
    ]
    for label, byte_key, display_key, address, hexadecimal in specs:
        start, part = table_segment(text, label)
        data, directives = numeric_bytes(part)
        expected = bytes(v for move in metadata["moves"] for v in move[byte_key]) + b"\0"
        if len(data) != 244 or data != expected:
            raise ValueError(f"{label} differs from the independent extraction")
        lines = []
        for move in metadata["moves"]:
            values = move[display_key]
            values_text = ",".join(f"${v:02X}" if hexadecimal else str(v) for v in values)
            unit = "entry" if move['entry_count'] == 1 else "entries"
            lines.append(f"; {move_heading(move['move_id'])}: {move['entry_count']} {unit}, "
                         f"stream offsets {move['start_offset']}..{move['end_offset']-1}")
            lines.append(f"\tDC.B\t{values_text}\t;{address+move['start_offset']:05x}")
        lines.append(f"\tDC.B\t0\t;{address+243:05x}: alignment padding")
        first = directives[0].start()
        # A second run must also replace its already-generated first header.
        # Leave unrelated introductory comments outside the replacement span.
        prefix = part[:first]
        header = re.search(r"^; Move \$00(?: - [^:]+)?: \d+ entries, "
                           r"stream offsets 0\.\.\d+\n",
                           prefix, re.MULTILINE)
        if header is not None and not prefix[header.end():].strip():
            first = header.start()
        last = end_of_line(part, directives[-1].end())
        replacements.append((start+first, start+last, "\n".join(lines)+"\n"))

    for start, end, replacement in sorted(replacements, reverse=True):
        text = text[:start] + replacement + text[end:]
    args.source.write_text(text)
    print("Formatted 41 move rows in each of three parallel streams; bytes verified")


if __name__ == "__main__":
    main()
