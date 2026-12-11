#!/usr/bin/env python3
"""Format verified round-result, pause and starting-position byte tables.

The original instruction stream is untouched. Every source table must contain
exactly the bytes recorded in the independently extracted retail manifest.
Numeric DC.B/W/L and zero DS.B/W/L are accepted; expressions, interior labels,
and unexpected content are rejected before writing. Formatting is idempotent.
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[1]
ORIGIN = 0x600
IMAGE_SIZE = 362496
IMAGE_SHA256 = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
TABLES = (
    ("PauseStartPositions", 0x5B30, 3, "PauseMoveSequence", "positions"),
    ("PauseMoveSequence", 0x5B33, 13, "PauseSequencePadding", "moves"),
    ("RoundStandingCompareLeftIndices", 0x5CCA, 3,
     "RoundStandingCompareRightIndices", "compare_left"),
    ("RoundStandingCompareRightIndices", 0x5CCD, 3,
     "RoundOutcomeCodes", "compare_right"),
    ("RoundOutcomeCodes", 0x5CD0, 28, "DemoRoundMessageChoices", "outcomes"),
    ("DemoRoundMessageChoices", 0x5CEC, 32,
     "RoundResultHoldTicksByDifficulty", "messages"),
    ("RoundResultHoldTicksByDifficulty", 0x5D0C, 6,
     "ResolveFightRound", "holds"),
    ("FighterStartPositions", 0x63AE, 3, "FighterStartFacingsSolo", "positions"),
    ("FighterStartFacingsSolo", 0x63B1, 3,
     "FighterStartFacingsTwoPlayer", "facings"),
    ("FighterStartFacingsTwoPlayer", 0x63B4, 3,
     "FighterStartTablePadding", "facings"),
    ("RoundTimeWarningColors", 0x6BB8, 2, "DrawRoundTime", "colors"),
)


def load_reader():
    spec = importlib.util.spec_from_file_location(
        "contact_table_reader", PROJECT / "tools" / "format-contact-tables.py")
    if spec is None or spec.loader is None:
        raise ValueError("Cannot load the strict numeric table reader")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.read_table


def validate_manifest(metadata: dict, original: Path | None) -> dict[str, bytes]:
    provenance = metadata.get("provenance", {})
    if (metadata.get("schema_version") != 1
            or provenance.get("sha256") != IMAGE_SHA256
            or provenance.get("image_size_bytes") != IMAGE_SIZE
            or provenance.get("load_address") != ORIGIN):
        raise ValueError("Round-table manifest has unexpected provenance/schema")
    records = metadata.get("tables", [])
    if len(records) != len(TABLES):
        raise ValueError("Round-table manifest has an unexpected table count")
    raw = original.read_bytes() if original else None
    if raw is not None and (len(raw) != IMAGE_SIZE
                            or hashlib.sha256(raw).hexdigest() != IMAGE_SHA256):
        raise ValueError("Original is not the expected retail image")
    expected = {}
    for (label, address, length, following, style), record in zip(TABLES, records):
        values = record.get("bytes", [])
        if (record.get("label") != label
                or record.get("runtime_address") != address
                or record.get("file_offset") != address - ORIGIN
                or record.get("byte_count") != length
                or record.get("following_label") != following
                or record.get("display_style") != style
                or len(values) != length
                or any(type(v) is not int or not 0 <= v <= 255 for v in values)):
            raise ValueError(f"Invalid manifest record for {label}")
        data = bytes(values)
        if hashlib.sha256(data).hexdigest() != record.get("sha256"):
            raise ValueError(f"Manifest checksum mismatch for {label}")
        if raw is not None and data != raw[address - ORIGIN:address - ORIGIN + length]:
            raise ValueError(f"Manifest differs from retail image at {label}")
        expected[label] = data
    if hashlib.sha256(b"".join(expected.values())).hexdigest() != metadata.get("tables_sha256"):
        raise ValueError("Round-table aggregate checksum mismatch")
    return expected


def row(address: int, values: bytes, comment: str, decimal: bool = False) -> str:
    operands = ",".join(str(v) if decimal else f"${v:02X}" for v in values)
    return f"\tDC.B\t{operands}\t;{address:05x}: {comment}\n"


def format_table(address: int, data: bytes, style: str) -> str:
    if style == "outcomes":
        ties = ("strict order", "second/third tied", "first/second tied", "all tied")
        return "".join(row(address + 7*i, data[7*i:7*i+7],
                           f"{ties[i]}; ranked-human masks 0..6") for i in range(4))
    if style == "messages":
        return "".join(row(address+i, data[i:i+8],
                           f"random selector {i:02d}..{i+7:02d}; message IDs", True)
                       for i in range(0, len(data), 8))
    comments = {
        "positions": "coarse X anchors, fighter slots 0,1,2",
        "facings": "facing flags, fighter slots 0,1,2",
        "moves": "thirteen requested move IDs; cursor wraps after index 12",
        "compare_left": "left rank indices; visited in reverse array order",
        "compare_right": "right rank indices; visited in reverse array order",
        "holds": "result hold in service ticks, difficulty indices 0..5",
        "colors": "palette indices, selected by (RenderFrameCounter >> 2) AND 1",
    }
    return row(address, data, comments[style], style != "moves")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--original", type=Path)
    args = parser.parse_args()
    metadata = json.loads((PROJECT / "docs" / "round-result-tables.json").read_text())
    expected = validate_manifest(metadata, args.original)
    read_table = load_reader()
    source = args.source.read_text()
    replacements = []
    for label, address, length, following, style in TABLES:
        data, start, end = read_table(source, label, following, length)
        if data != expected[label]:
            raise ValueError(f"Source table differs from manifest: {label}")
        replacements.append((start, end, format_table(address, data, style)))
    formatted = source
    for start, end, text in sorted(replacements, reverse=True):
        formatted = formatted[:start] + text + formatted[end:]
    for label, _, length, following, _ in TABLES:
        if read_table(formatted, label, following, length)[0] != expected[label]:
            raise ValueError(f"Formatting changed table bytes: {label}")
    args.source.write_text(formatted)
    print(f"PASS: {len(TABLES)} round/pause/HUD tables, "
          f"{sum(spec[2] for spec in TABLES)} unchanged bytes")


if __name__ == "__main__":
    main()
