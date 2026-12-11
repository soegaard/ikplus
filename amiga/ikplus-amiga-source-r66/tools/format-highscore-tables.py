#!/usr/bin/env python3
"""Format twelve audited high-score tables without changing a byte.

Run after format-text-scripts.py.  This reuses its strict DC/DS reader but
does not change its regions.  Source labels, exact data, bounds and hashes
must match before any write; formatting is idempotent.  Optional --original
also compares the complete manifest against a fresh retail-image analysis.
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[1]
TABLES_SHA256 = "04cb98520e1ae17b41319ec2b90b4b6e98188de8dd1743a838c526d3c0586e5e"
LAYOUT_SHA256 = "5f9a87ace9c81e528037edef41c8fbdb1752fd55fa353a08aafb20a643efb51a"


def load_tool(filename: str, module_name: str):
    spec = importlib.util.spec_from_file_location(module_name, PROJECT / "tools" / filename)
    if spec is None or spec.loader is None:
        raise ValueError(f"Cannot load {filename}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def validate(metadata: dict, original: Path | None, model) -> dict[str, int]:
    if metadata.get("schema_version") != 1 or metadata.get("provenance", {}).get("sha256") != model.IMAGE_SHA256:
        raise ValueError("Unexpected high-score manifest provenance")
    records = metadata["tables"]
    layout = [{key: record[key] for key in ("label", "runtime_address", "byte_count", "following_label", "display_style", "sha256")}
              for record in records]
    if hashlib.sha256(json.dumps(layout, sort_keys=True).encode()).hexdigest() != LAYOUT_SHA256:
        raise ValueError("High-score region layout differs from audited layout")
    symbols = {}
    combined = bytearray()
    for record in records:
        data = bytes(record["bytes"])
        address, count = record["runtime_address"], record["byte_count"]
        if len(data) != count or record["end_address_exclusive"] != address + count \
                or record["file_offset"] != address - model.ORIGIN \
                or hashlib.sha256(data).hexdigest() != record["sha256"]:
            raise ValueError(f"Invalid high-score table {record['label']}")
        for name, value in ((record["label"], address), (record["following_label"], address + count)):
            if name in symbols and symbols[name] != value:
                raise ValueError(f"Conflicting high-score symbol {name}")
            symbols[name] = value
        combined.extend(data)
    if hashlib.sha256(combined).hexdigest() != TABLES_SHA256 or metadata["tables_sha256"] != TABLES_SHA256:
        raise ValueError("High-score aggregate bytes differ from retail extraction")
    if original is not None and model.analyze(original.read_bytes()) != metadata:
        raise ValueError("High-score manifest differs from the retail-image analysis")
    return symbols


def format_region(record: dict, model, reader) -> str:
    data, address, style = bytes(record["bytes"]), record["runtime_address"], record["display_style"]
    lines = []
    if style in ("initials", "initials_tail"):
        for offset in range(0, len(data), 3):
            triple = data[offset:offset + 3]
            if style == "initials":
                row = offset // 3
                role = f"rank {row + 1}" if row < 50 else "insertion workspace"
                note = f"row {row}, {role}: {model.glyph_text(triple)!r}; {10000 - 100 * row} points"
            else:
                note = f"stored triple {51 + offset // 3}: {model.glyph_text(triple)!r}; outside 51-row initializer"
            lines.append(reader.dc(address + offset, triple, note, encoded_text=True))
    elif style == "initials_cells":
        for index in range(6):
            word = data[2 * index:2 * index + 2]
            value = int.from_bytes(word, "big")
            lines.append(reader.dc(address + 2 * index, word,
                                   f"visible line {index}: cell {value}, text row {value // 40}, column {value % 40}", 2))
    elif style == "belt_thresholds":
        for index in range(23):
            word = data[2 * index:2 * index + 2]
            points = model.decimal(int.from_bytes(word, "big")) * 100
            lines.append(reader.dc(address + 2 * index, word,
                                   f"rank {index} -> {index + 1} at {points} points; equality advances", 2))
    elif style.startswith("belt_colors_"):
        for rank in range(24):
            word = data[2 * rank:2 * rank + 2]
            value = int.from_bytes(word, "big")
            rgb = ",".join(f"{value >> shift & 15:X}" for shift in (8, 4, 0))
            lines.append(reader.dc(address + 2 * rank, word, f"rank {rank}; RGB nibbles {rgb}", 2))
    else:
        descriptions = {
            "pip_full_colors": "filled-pip color index",
            "pip_empty_colors": "empty-pip color index",
            "pip_columns": "pip cell origin",
            "score_columns": "score cell origin",
            "score_offsets": "three-byte total-score offset",
            "score_colors": "score color index",
        }
        if style not in descriptions or len(data) != 3:
            raise ValueError(f"Unknown high-score format style {style!r}")
        for slot, value in enumerate(data):
            note = f"fighter {slot}: {descriptions[style]} {value}"
            lines.append(reader.dc(address + slot, bytes([value]), note))
    return "".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--original", type=Path)
    args = parser.parse_args()
    model = load_tool("analyze-highscore-contracts.py", "highscore_contract_analysis")
    reader = load_tool("format-text-scripts.py", "highscore_data_reader")
    metadata = json.loads((PROJECT / "docs" / "highscore-contracts.json").read_text())
    symbols = validate(metadata, args.original, model)
    source = args.source.read_text()
    reader.verify_symbols(source, symbols)
    replacements = []
    for record in metadata["tables"]:
        actual, start, end = reader.read_region(source, record, symbols)
        if actual != bytes(record["bytes"]):
            raise ValueError(f"Source differs from retail high-score data: {record['label']}")
        replacements.append((start, end, format_region(record, model, reader)))
    formatted = source
    for start, end, replacement in sorted(replacements, reverse=True):
        formatted = formatted[:start] + replacement + formatted[end:]
    reader.verify_symbols(formatted, symbols)
    for record in metadata["tables"]:
        if reader.read_region(formatted, record, symbols)[0] != bytes(record["bytes"]):
            raise ValueError(f"Formatting changed high-score bytes: {record['label']}")
    args.source.write_text(formatted)
    print(f"PASS: {len(metadata['tables'])} high-score regions, "
          f"{sum(record['byte_count'] for record in metadata['tables'])} unchanged bytes")


if __name__ == "__main__":
    main()
