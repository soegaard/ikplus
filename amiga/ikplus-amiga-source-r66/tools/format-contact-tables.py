#!/usr/bin/env python3
"""Format independently verified fighter contact tables without changing bytes.

Ten-entry attack arrays become single DC.B rows; reaction descriptors have one
row per attack; the target-pose map has 16 entries per row; contact anchors have
one six-byte row per shape. Sentinels and alignment bytes remain explicit.

Only plain numeric DC.B/DC.W/DC.L and zero-filled DS.B/DS.W/DS.L are accepted.
Unexpected interior labels, expressions, instructions or standalone comments
cause an error before the source is written. Existing surrounding banners and
all labels are preserved. A second run leaves the formatted source unchanged.
"""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[1]
ORIGINAL_SHA256 = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
LABEL = re.compile(r"^[ \t]*([A-Za-z_][A-Za-z_0-9]*):[ \t]*(?:;[^\n]*)?$", re.MULTILINE)
DIRECTIVE = re.compile(r"(DC|DS)\.([BWL])[ \t]+(.+)")

# label, runtime address, byte count including trailing bytes, display style
TABLES = (
    ("AttackPoseIds", 0x74B0, 11, "attack_poses"),
    ("AttackContactXOffsets", 0x74BB, 10, "decimal_array"),
    ("AttackContactLaneMasks", 0x74C5, 10, "hex_array"),
    ("AttackContactWidths", 0x74CF, 10, "decimal_array"),
    ("HitClass2ScoreHundredsBcd", 0x74D9, 10, "bcd_array"),
    ("HitClass1ScoreHundredsBcd", 0x74E3, 10, "bcd_array"),
    ("HitClass2AwardGraphicIds", 0x74ED, 10, "decimal_array"),
    ("HitClass1AwardGraphicIds", 0x74F7, 10, "decimal_array"),
    ("HitClass2RecoveryTicks", 0x7501, 10, "decimal_array"),
    ("HitClass1RecoveryTicks", 0x750B, 10, "decimal_array"),
    ("ContactLaneBits", 0x7515, 7, "lane_bits"),
    ("HitReactionMoveDescriptors", 0x751C, 40, "reactions"),
    ("TargetPoseContactShapes", 0x7544, 73, "pose_map"),
    ("TargetShapeContactXOffsets", 0x758D, 217, "contact_shapes"),
)
ENDING_LABEL = "CheckAllFighterContacts"


def number(token: str) -> int:
    """Read a literal, never an assembler expression or symbol."""
    token = token.strip()
    if re.fullmatch(r"\$[0-9a-fA-F]+", token):
        return int(token[1:], 16)
    if re.fullmatch(r"-?[0-9]+", token):
        return int(token)
    raise ValueError(f"Unsupported data expression: {token!r}")


def label_bounds(text: str, name: str) -> tuple[int, int]:
    matches = [match for match in LABEL.finditer(text) if match.group(1) == name]
    if len(matches) != 1:
        raise ValueError(f"Expected one {name} label, found {len(matches)}")
    match = matches[0]
    end = match.end()
    if end < len(text) and text[end] == "\n":
        end += 1
    return match.start(), end


def read_table(text: str, label: str, next_label: str,
               expected_length: int) -> tuple[bytes, int, int]:
    """Return numeric bytes and the exact directive span, excluding banners."""
    _, start = label_bounds(text, label)
    end, _ = label_bounds(text, next_label)
    if end <= start:
        raise ValueError(f"Invalid table order: {label} then {next_label}")
    segment = text[start:end]
    out = bytearray()
    directive_spans: list[tuple[int, int]] = []
    standalone_comments: list[int] = []
    offset = 0
    for line in segment.splitlines(keepends=True):
        body = line.split(";", 1)[0].strip()
        if not body:
            if line.lstrip().startswith(";"):
                standalone_comments.append(offset)
            offset += len(line)
            continue
        match = DIRECTIVE.fullmatch(body)
        if match is None:
            raise ValueError(f"Unexpected content inside {label}: {body!r}")
        operation, size, operands = match.groups()
        width = {"B": 1, "W": 2, "L": 4}[size]
        if operation == "DS":
            count = number(operands)
            if count < 0 or count * width > expected_length - len(out):
                raise ValueError(f"Invalid DS size in {label}: {operands!r}")
            out.extend(bytes(count * width))
        else:
            for operand in operands.split(","):
                value = number(operand)
                bits = width * 8
                if not -(1 << (bits - 1)) <= value < (1 << bits):
                    raise ValueError(f"Out-of-range DC.{size} literal in {label}: {operand!r}")
                out.extend((value & ((1 << bits) - 1)).to_bytes(width, "big"))
                if len(out) > expected_length:
                    raise ValueError(f"Too many data bytes in {label}")
        directive_spans.append((offset, offset + len(line)))
        offset += len(line)
    if not directive_spans:
        raise ValueError(f"No numeric directives in {label}")
    first, last = directive_spans[0][0], directive_spans[-1][1]
    if any(first < pos < last for pos in standalone_comments):
        raise ValueError(f"Unexpected standalone comment between directives in {label}")
    if len(out) != expected_length:
        raise ValueError(f"{label} has {len(out)} bytes; expected {expected_length}")
    return bytes(out), start + first, start + last


def validate_manifest(metadata: dict) -> dict[str, bytes]:
    if metadata.get("schema_version") != 1:
        raise ValueError("Unsupported fighter-contact manifest schema")
    provenance = metadata.get("provenance", {})
    if (provenance.get("sha256") != ORIGINAL_SHA256
            or provenance.get("image_size_bytes") != 362496
            or provenance.get("load_address") != 0x600):
        raise ValueError("Contact manifest is not for the expected retail image")
    records = metadata.get("tables", [])
    if [record.get("label") for record in records] != [spec[0] for spec in TABLES]:
        raise ValueError("Contact manifest has unexpected tables or order")
    expected: dict[str, bytes] = {}
    for spec, record in zip(TABLES, records):
        label, address, length, style = spec
        values = record.get("bytes", [])
        if (record.get("runtime_address") != address
                or record.get("file_offset") != address - 0x600
                or record.get("byte_count") != length
                or record.get("display_style") != style
                or len(values) != length
                or any(type(value) is not int or not 0 <= value <= 255 for value in values)):
            raise ValueError(f"Invalid manifest record for {label}")
        expected[label] = bytes(values)
    return expected


def row(address: int, values: bytes, comment: str, style: str = "hex") -> str:
    if style == "decimal":
        operands = ",".join(f"{value:3d}" for value in values)
    elif style == "anchors":
        operands = ",".join("$80" if value == 0x80 else f"{value:3d}" for value in values)
    else:
        operands = ",".join(f"${value:02X}" for value in values)
    return f"\tDC.B\t{operands}\t;{address:05x}: {comment}\n"


def format_table(address: int, values: bytes, style: str, poses: bytes) -> str:
    if style == "attack_poses":
        return (row(address, values[:10], "attack indices $00..$09")
                + row(address + 10, values[10:], "trailing $FF; not an attack entry"))
    if style in {"decimal_array", "hex_array", "bcd_array"}:
        comment = "attack indices $00..$09"
        if style == "bcd_array":
            comment += "; packed BCD hundreds"
        return row(address, values, comment, "decimal" if style == "decimal_array" else "hex")
    if style == "lane_bits":
        return (row(address, values[:6], "lane indices 0..5")
                + row(address + 6, values[6:], "alignment padding"))
    if style == "reactions":
        return "".join(
            row(address + 4 * index, values[4 * index:4 * index + 4],
                f"attack ${index:02X}, pose ${poses[index]:02X}; facing pairs 0,1,2,3")
            for index in range(10))
    if style == "pose_map":
        return "".join(
            row(address + index, values[index:index + 16],
                f"pose IDs ${index:02X}..${min(index + 15, len(values) - 1):02X}; $FF = no shape")
            for index in range(0, len(values), 16))
    if style == "contact_shapes":
        return ("".join(
            row(address + 6 * index, values[6 * index:6 * index + 6],
                f"shape ${index:02X}; lanes 0..5, $80 = absent", "anchors")
            for index in range(36))
            + row(address + 216, values[216:], "alignment padding"))
    raise ValueError(f"Unsupported table style: {style}")


def format_source(text: str, metadata: dict) -> str:
    expected = validate_manifest(metadata)
    poses = expected["AttackPoseIds"][:10]
    replacements: list[tuple[int, int, str]] = []
    for index, (label, address, length, style) in enumerate(TABLES):
        next_label = TABLES[index + 1][0] if index + 1 < len(TABLES) else ENDING_LABEL
        actual, first, last = read_table(text, label, next_label, length)
        if actual != expected[label]:
            raise ValueError(f"{label} differs from the independent retail extraction")
        replacements.append((first, last, format_table(address, actual, style, poses)))
    result = text
    for first, last, replacement in sorted(replacements, reverse=True):
        result = result[:first] + replacement + result[last:]
    # Reparse emitted directives before writing; neither byte values nor labels
    # may change even if the presentation code is edited later.
    if LABEL.findall(result) != LABEL.findall(text):
        raise ValueError("Formatting unexpectedly changed source labels")
    for index, (label, _address, length, _style) in enumerate(TABLES):
        next_label = TABLES[index + 1][0] if index + 1 < len(TABLES) else ENDING_LABEL
        actual, _first, _last = read_table(result, label, next_label, length)
        if actual != expected[label]:
            raise ValueError(f"Formatted bytes changed in {label}")
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--tables", type=Path,
                        default=PROJECT / "docs" / "fighter-contact-tables.json")
    args = parser.parse_args()
    try:
        metadata = json.loads(args.tables.read_text(encoding="utf-8"))
        text = args.source.read_text(encoding="utf-8")
        result = format_source(text, metadata)
    except (ValueError, KeyError, TypeError) as error:
        parser.exit(1, f"Contact table formatting refused: {error}\n")
    if result != text:
        args.source.write_text(result, encoding="utf-8")
        print("Formatted 14 contact tables (438 verified bytes): 10 attacks, 36 target shapes")
    else:
        print("Contact tables already formatted; all 438 bytes verified")


if __name__ == "__main__":
    main()
