#!/usr/bin/env python3
"""Format six verified keyboard/presentation tables without changing bytes."""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import re
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[1]
ORIGIN = 0x600
IMAGE_SIZE = 362496
IMAGE_SHA256 = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
TABLES = (
    ("SceneAccentColorChoices", 0xEBC, 8, "RefreshSceneCopperColors", "colors"),
    ("KeyboardCodeTranslation", 0x1ADE, 128, "ReadJoystickPorts", "translation"),
    ("GameSpeedKeyCodes", 0x6674, 6, "ServiceKeyboardCommands", "speed"),
    ("AuxiliaryMessageKeySignatures", 0x6A68, 80,
     "AuxiliaryMessageSignatureSentinel", "signatures"),
    ("AuxiliaryMessageSignatureSentinel", 0x6AB8, 4,
     "AuxiliaryMessageResetWeights", "sentinel"),
    ("AuxiliaryMessageResetWeights", 0x6ABC, 28, "DrawRoundStatusHud", "weights"),
)


def reader():
    spec = importlib.util.spec_from_file_location(
        "numeric_table_reader", PROJECT / "tools" / "format-contact-tables.py")
    if spec is None or spec.loader is None:
        raise ValueError("Cannot load numeric table reader")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def validate(metadata: dict, original: Path | None) -> dict[str, bytes]:
    source = metadata.get("provenance", {})
    if (metadata.get("schema_version") != 1 or source.get("sha256") != IMAGE_SHA256
            or source.get("image_size_bytes") != IMAGE_SIZE
            or source.get("load_address") != ORIGIN):
        raise ValueError("Unexpected keyboard manifest schema/provenance")
    records = metadata.get("tables", [])
    if len(records) != len(TABLES):
        raise ValueError("Unexpected keyboard table count")
    raw = original.read_bytes() if original else None
    if raw is not None and (len(raw) != IMAGE_SIZE
                            or hashlib.sha256(raw).hexdigest() != IMAGE_SHA256):
        raise ValueError("Original image does not match the reference")
    expected = {}
    for (label, address, count, following, style), record in zip(TABLES, records):
        values = record.get("bytes", [])
        if (record.get("label") != label or record.get("runtime_address") != address
                or record.get("byte_count") != count
                or record.get("following_label") != following
                or record.get("display_style") != style
                or len(values) != count
                or any(type(v) is not int or not 0 <= v <= 255 for v in values)):
            raise ValueError(f"Invalid keyboard table record: {label}")
        data = bytes(values)
        if hashlib.sha256(data).hexdigest() != record.get("sha256"):
            raise ValueError(f"Keyboard table checksum mismatch: {label}")
        if raw is not None and data != raw[address-ORIGIN:address-ORIGIN+count]:
            raise ValueError(f"Keyboard manifest differs from original: {label}")
        expected[label] = data
    if hashlib.sha256(b"".join(expected.values())).hexdigest() != metadata.get("tables_sha256"):
        raise ValueError("Keyboard table aggregate checksum mismatch")
    return expected


def dc(address: int, data: bytes, width: int, comment: str) -> str:
    if len(data) % width:
        raise ValueError("Unaligned output data row")
    operands = ",".join(f"${int.from_bytes(data[i:i+width], 'big'):0{width*2}X}"
                        for i in range(0, len(data), width))
    size = {1: "B", 2: "W", 4: "L"}[width]
    return f"\tDC.{size}\t{operands}\t;{address:05x}: {comment}\n"


def format_table(address: int, data: bytes, style: str, metadata: dict) -> str:
    if style == "colors":
        return dc(address, data, 2, "accent selector byte offsets 0,2,4,6")
    if style == "translation":
        return "".join(dc(address+i, data[i:i+8], 1,
                          f"raw key positions ${i:02X}..${i+7:02X}; $FF unmapped")
                       for i in range(0, 128, 8))
    if style == "speed":
        return (dc(address, data[:5], 1, "F6..F10 map to speed indices 0..4")
                + dc(address+5, data[5:], 1, "padding; not a sixth key"))
    if style == "signatures":
        records = metadata["auxiliary_signatures"]
        if len(records) != 20:
            raise ValueError("Expected twenty auxiliary signatures")
        rows = []
        for i, record in enumerate(records):
            value = int.from_bytes(data[4*i:4*i+4], "big")
            if record["packed_value"] != value or record["message_id"] != i+4:
                raise ValueError("Auxiliary signature annotation does not match bytes")
            # The manifest records the independently verified positional names.
            event_text = ",".join(e["qwerty_key"]+"-"+e["transition"]
                                  for e in record["events"])
            rows.append(dc(address+4*i, data[4*i:4*i+4], 4,
                           f"message {i+4}; QWERTY {event_text}"))
        return "".join(rows)
    if style == "sentinel":
        return dc(address, data, 4, "outside the twenty-entry counted scan")
    if style == "weights":
        return "".join(dc(address+i, data[i:i+8], 1,
                          f"message IDs {i}..{min(i+7,len(data)-1)}; reset weights")
                       for i in range(0, len(data), 8))
    raise ValueError(f"Unknown keyboard table style {style}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--original", type=Path)
    args = parser.parse_args()
    metadata = json.loads((PROJECT / "docs" / "keyboard-commands.json").read_text())
    expected = validate(metadata, args.original)
    numeric = reader()
    read_table = numeric.read_table
    source = args.source.read_text()
    # IRA recognizes this one exact six-byte key table as an ASCII literal.
    # Normalize only the known literal within its bounded table before using
    # the strict numeric reader. No general string/expression evaluator is used.
    _, speed_start = numeric.label_bounds(source, "GameSpeedKeyCodes")
    speed_end, _ = numeric.label_bounds(source, "ServiceKeyboardCommands")
    speed = source[speed_start:speed_end]
    speed = re.sub(r'(?m)^([ \t]*)DC\.B[ \t]+"@ABCD",0[ \t]*$',
                   r'\1DC.B\t$40,$41,$42,$43,$44,$00', speed)
    source = source[:speed_start]+speed+source[speed_end:]
    replacements = []
    for label, address, count, following, style in TABLES:
        actual, start, end = read_table(source, label, following, count)
        if actual != expected[label]:
            raise ValueError(f"Source differs from keyboard manifest: {label}")
        replacements.append((start, end, format_table(address, actual, style, metadata)))
    formatted = source
    for start, end, replacement in sorted(replacements, reverse=True):
        formatted = formatted[:start]+replacement+formatted[end:]
    for label, _, count, following, _ in TABLES:
        if read_table(formatted, label, following, count)[0] != expected[label]:
            raise ValueError(f"Formatting changed keyboard bytes: {label}")
    args.source.write_text(formatted)
    print(f"PASS: {len(TABLES)} keyboard/presentation tables, "
          f"{sum(s[2] for s in TABLES)} unchanged bytes")


if __name__ == "__main__":
    main()
