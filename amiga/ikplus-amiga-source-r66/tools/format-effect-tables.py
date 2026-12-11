#!/usr/bin/env python3
"""Format the verified effect offsets and parallel pose/sound byte tables.

Both offset arrays retain all 32 original slots. Values are relative offsets,
not absolute handler pointers. Every one of the eight pose arrays retains its
17 bytes. Sample payloads and all instruction bytes are left untouched.
All validation and reparsing completes before the single optional source write.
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
TABLES_SHA256 = "c49df2d52d501cc7eec547c1f2b2a53f9ad7a474a5bd98d9683ae08519e92a61"


def load_module(name: str, filename: str):
    spec = importlib.util.spec_from_file_location(name, PROJECT / "tools" / filename)
    if spec is None or spec.loader is None:
        raise ValueError(f"Cannot load {filename}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


ANALYSIS = load_module("effect_analysis", "analyze-effect-samples.py")
READER = load_module("effect_numeric_reader", "format-contact-tables.py")
TABLES = ANALYSIS.TABLES


def validate_manifest(metadata: dict, original: Path | None = None) -> dict[str, bytes]:
    provenance = metadata.get("provenance", {})
    if (metadata.get("schema_version") != 1
            or provenance.get("sha256") != IMAGE_SHA256
            or provenance.get("image_size_bytes") != IMAGE_SIZE
            or provenance.get("load_address") != ORIGIN
            or metadata.get("tables_sha256") != TABLES_SHA256):
        raise ValueError("Effect manifest has unexpected provenance/schema")
    records = metadata.get("tables", [])
    if len(records) != len(TABLES):
        raise ValueError("Effect manifest has an unexpected table count")
    raw = original.read_bytes() if original else None
    if raw is not None and (len(raw) != IMAGE_SIZE
                            or hashlib.sha256(raw).hexdigest() != IMAGE_SHA256):
        raise ValueError("Original is not the expected unpacked image")
    expected = {}
    for (label, address, count, following, style), record in zip(TABLES, records):
        values = record.get("bytes", [])
        if (record.get("label") != label
                or record.get("runtime_address") != address
                or record.get("file_offset") != address-ORIGIN
                or record.get("byte_count") != count
                or record.get("following_label") != following
                or record.get("display_style") != style
                or len(values) != count
                or any(type(v) is not int or not 0 <= v <= 255 for v in values)):
            raise ValueError(f"Invalid manifest record for {label}")
        data = bytes(values)
        if hashlib.sha256(data).hexdigest() != record.get("sha256"):
            raise ValueError(f"Manifest checksum mismatch for {label}")
        if raw is not None and data != raw[address-ORIGIN:address-ORIGIN+count]:
            raise ValueError(f"Manifest differs from original at {label}")
        expected[label] = data
    if hashlib.sha256(b"".join(expected.values())).hexdigest() != TABLES_SHA256:
        raise ValueError("Effect table aggregate differs from pinned original bytes")
    return expected


def format_table(label: str, address: int, data: bytes, style: str,
                 expected: dict[str, bytes]) -> str:
    lines = []
    if style in {"starts", "ends"}:
        starts = expected["EffectSampleStartOffsets"]
        ends = expected["EffectSampleEndOffsets"]
        for i in range(32):
            value = int.from_bytes(data[4*i:4*i+4], "big")
            if i >= 18:
                detail = f"ID ${i:02X} rejected; reserved zero slot"
            elif style == "starts":
                detail = (f"ID ${i:02X}; {ANALYSIS.sample_label(i)} "
                          f"at ${ANALYSIS.BANK + value:05X}")
            else:
                start = int.from_bytes(starts[4*i:4*i+4], "big")
                end = int.from_bytes(ends[4*i:4*i+4], "big")
                length = end-start
                programmed = 2 * (((length & 0xFFFF) >> 1) & 0x7FFE)
                detail = (f"ID ${i:02X}; exclusive end ${ANALYSIS.BANK + end:05X}; "
                          f"{length} stored / {programmed} programmed bytes")
            lines.append(f"\tDC.L\t${value:08X}\t;{address + 4*i:05x}: {detail}\n")
    else:
        poses = expected["SoundTriggerPoseIds"]
        for i, value in enumerate(data):
            detail = f"row ${i:02X}; pose ${poses[i]:02X}"
            if style == "delays":
                detail += (f"; {value} eligible delayed services" if 0 < value < 128
                           else "; leaves shared delay unchanged")
            elif style == "immediate_ids":
                detail += (f"; effect ${value:02X}" if value < 128
                           else "; no immediate selection")
            elif style == "delayed_ids":
                detail += (f"; effect ${value:02X} when delay is positive" if value < 128
                           else "; unused with this row's disabled delay")
            elif style != "poses":
                raise ValueError(f"Unexpected effect table style for {label}")
            lines.append(f"\tDC.B\t${value:02X}\t;{address + i:05x}: {detail}\n")
    return "".join(lines)


def format_source(source: str, metadata: dict, original: Path | None = None) -> str:
    expected = validate_manifest(metadata, original)
    replacements = []
    for label, address, count, following, style in TABLES:
        data, first, last = READER.read_table(source, label, following, count)
        if data != expected[label]:
            raise ValueError(f"Source table differs from original: {label}")
        replacements.append((first, last, format_table(label, address, data, style, expected)))
    result = source
    for first, last, text in sorted(replacements, reverse=True):
        result = result[:first] + text + result[last:]
    if READER.LABEL.findall(result) != READER.LABEL.findall(source):
        raise ValueError("Effect formatting changed labels")
    for label, _, count, following, _ in TABLES:
        if READER.read_table(result, label, following, count)[0] != expected[label]:
            raise ValueError(f"Effect formatting changed bytes in {label}")
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--original", type=Path)
    args = parser.parse_args()
    metadata = json.loads((PROJECT / "docs" / "effect-samples.json").read_text())
    source = args.source.read_text()
    result = format_source(source, metadata, args.original)
    if result != source:
        args.source.write_text(result)
    print("PASS: 10 effect/pose arrays, 392 unchanged DATA bytes, "
          "18 accepted + 14 rejected slots per offset table")


if __name__ == "__main__":
    main()
