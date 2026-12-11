#!/usr/bin/env python3
"""Format eight verified periscope byte scripts without changing their bytes.

Usage: SOURCE --original IMAGE [--check]. Read the existing scenery-event
manifest, never execute its analyzer. Require the eight script labels from
that manifest and the following PeriscopeScriptPointers label. Only numeric
DC.B/W/L and zero-filled DS.B/W/L data are accepted inside the 194-byte span.
Unexpected instructions, expressions, labels, addresses or bytes fail before
the single source write. Labels and standalone comments/banners stay at their
original byte positions. Existing inline comments are retained verbatim as
standalone comments; this formatter's own reproducible row notes are rebuilt.
An idempotent rerun writes nothing. --check is entirely read-only and also
requires the source to have the canonical token rows.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re


PROJECT = Path(__file__).resolve().parents[1]
MANIFEST = PROJECT / "docs/scenery-event-contracts.json"
ORIGIN = 0x600
IMAGE_SIZE = 362496
IMAGE_SHA256 = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
START, END = 0x1A080, 0x1A142
REGION_SHA256 = "12f681b6986fb0c4e619e68ffe5d364baacb58f1c82c82eeae7e3b0bff5dab9d"
SCRIPT_STARTS = (0x1A080, 0x1A0A4, 0x1A0BB, 0x1A0DB,
                 0x1A0EE, 0x1A107, 0x1A110, 0x1A121)
FOLLOWING_LABEL = "PeriscopeScriptPointers"
LABEL = re.compile(r"[ \t]*([A-Za-z_][A-Za-z_0-9]*):[ \t]*(?:;[^\r\n]*)?")
DIRECTIVE = re.compile(r"(DC|DS)\.([BWL])[ \t]+(.+)", re.IGNORECASE)
ADDRESS = re.compile(r"\s*([0-9a-fA-F]{5,8})(?=:|\s|$)")
LITERAL = re.compile(r"\$[0-9a-fA-F]+|-?[0-9]+")


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def number(token: str) -> int:
    token = token.strip()
    require(LITERAL.fullmatch(token) is not None,
            f"Unsupported data expression {token!r}")
    return int(token[1:], 16) if token.startswith("$") else int(token)


def validate_manifest(metadata: dict, image: bytes) -> list[dict]:
    require(len(image) == IMAGE_SIZE and sha(image) == IMAGE_SHA256,
            "Original image is not the pinned origin-$600 reconstruction")
    provenance = metadata.get("provenance", {})
    require(metadata.get("schema_version") == 1 and metadata.get("revision") == "R12"
            and provenance.get("origin") == ORIGIN
            and provenance.get("bytes") == IMAGE_SIZE
            and provenance.get("sha256") == IMAGE_SHA256,
            "Scenery-event manifest has unexpected schema/provenance")
    expected_region = image[START-ORIGIN:END-ORIGIN]
    require(sha(expected_region) == REGION_SHA256, "Periscope script-region hash differs")
    scripts = metadata.get("scripts", [])
    require(isinstance(scripts, list) and len(scripts) == 8,
            "Expected eight periscope script records")
    declared = metadata.get("new_labels", [])
    result = []
    for index, (record, start) in enumerate(zip(scripts, SCRIPT_STARTS)):
        end = SCRIPT_STARTS[index+1] if index < 7 else END
        name = f"PeriscopeScript{index:02d}"
        require(record.get("index") == index and record.get("start") == start
                and record.get("end_exclusive") == end,
                f"Manifest bounds differ for {name}")
        values = record.get("bytes", [])
        require(isinstance(values, list) and len(values) == end-start
                and all(type(v) is int and 0 <= v <= 255 for v in values),
                f"Invalid byte array for {name}")
        data = bytes(values)
        require(data == image[start-ORIGIN:end-ORIGIN]
                and record.get("sha256") == sha(data),
                f"Manifest/image bytes differ for {name}")
        require(data[0] == 0xFE and data[-2:] == b"\xfe\xff"
                and 0xFF not in data[:-1], f"Unexpected script markers in {name}")
        matches = [d for d in declared if d.get("name") == name]
        require(len(matches) == 1 and matches[0].get("address") == start,
                f"Manifest must declare {name} at ${start:05X}")
        result.append({"name": name, "start": start, "end": end, "bytes": data})
    require(b"".join(s["bytes"] for s in result) == expected_region,
            "Script records do not cover the complete pinned region")
    pointer_rows = [r for r in metadata.get("tables", []) if r.get("name") == FOLLOWING_LABEL]
    require(len(pointer_rows) == 1, "Missing script-pointer table record")
    table = pointer_rows[0]
    pointers = b"".join(address.to_bytes(4, "big") for address in SCRIPT_STARTS)
    require(table.get("address") == END and table.get("size") == 32
            and table.get("element_bytes") == 4
            and table.get("values") == list(SCRIPT_STARTS)
            and table.get("sha256") == sha(pointers)
            and image[END-ORIGIN:END-ORIGIN+32] == pointers,
            "Following script-pointer table does not support these boundaries")
    return result


def labels_in(text: str) -> list[tuple[str, int, int]]:
    found, position = [], 0
    for line in text.splitlines(keepends=True):
        match = LABEL.fullmatch(line.rstrip("\r\n"))
        if match:
            found.append((match[1], position, position+len(line)))
        position += len(line)
    return found


def source_bounds(text: str, scripts: list[dict]) -> tuple[int, int]:
    labels = labels_in(text)
    positions = []
    for name in [s["name"] for s in scripts]+[FOLLOWING_LABEL]:
        matches = [r for r in labels if r[0] == name]
        require(len(matches) == 1,
                f"Expected exactly one {name}; regenerate with scenery-event-contracts.cnf first")
        positions.append(matches[0])
    require(all(a[1] < b[1] for a, b in zip(positions, positions[1:])),
            "Periscope script labels are out of order")
    # The endpoint itself and every following byte are outside the rewrite.
    # Check its address annotation instead of assuming a nearby label is enough.
    following_end = positions[-1][2]
    for line in text[following_end:].splitlines():
        body, separator, comment = line.partition(";")
        if not body.strip() or LABEL.fullmatch(line):
            continue
        address = ADDRESS.match(comment) if separator else None
        require(address is not None and int(address[1], 16) == END,
                f"{FOLLOWING_LABEL} must mark ${END:05X}")
        require(DIRECTIVE.fullmatch(body.strip()) is not None,
                "Expected data immediately after the script-pointer label")
        break
    else:
        raise ValueError("No addressed data follows PeriscopeScriptPointers")
    return positions[0][1], positions[-1][1]


def token_kind(value: int) -> str:
    return "FE" if value == 254 else "FF" if value == 255 else "hold" if value & 128 else "frame"


def row_note(address: int, data: bytes, script: dict) -> str | None:
    """Recognize only exact notes generated here, never arbitrary user prose."""
    kinds = {token_kind(v) for v in data}
    if not data or len(data) > 8 or len(kinds) != 1:
        return None
    kind = kinds.pop()
    if kind in {"FE", "FF"} and len(data) != 1:
        return None
    first = address-script["start"]
    last = first+len(data)-1
    extent = f"token ${first:02X}" if first == last else f"tokens ${first:02X}..${last:02X}"
    meaning = {"FE": "FE: hold=10; frame zero, one body row",
               "FF": "FF: end before wake/draw",
               "hold": "hold=10 on decode; frame=token AND $1F",
               "frame": "body-frame tokens"}[kind]
    return f"{address:05x}: {extent}; {meaning}"


def read_segment(segment: str, scripts: list[dict], newline: str) -> tuple[bytes, list[tuple[int, str]]]:
    """Strict byte reader plus address-bound preservation of all annotations."""
    expected_labels = {s["name"]: s["start"] for s in scripts}
    data, markers, seen = bytearray(), [], []
    for line in segment.splitlines(keepends=True):
        address = START+len(data)
        plain = line.rstrip("\r\n")
        label = LABEL.fullmatch(plain)
        if label:
            require(label[1] in expected_labels, f"Unexpected embedded label {label[1]}")
            require(expected_labels[label[1]] == address, f"Misplaced script label {label[1]}")
            seen.append(label[1])
            markers.append((address, line))
            continue
        body, separator, comment = plain.partition(";")
        if not body.strip():
            markers.append((address, line))
            continue
        match = DIRECTIVE.fullmatch(body.strip())
        require(match is not None, f"Unexpected script content at ${address:05X}: {body.strip()!r}")
        annotated = ADDRESS.match(comment) if separator else None
        require(annotated is not None and int(annotated[1], 16) == address,
                f"Missing or incorrect data-row address at ${address:05X}")
        operation, size, operands = match.groups()
        width = {"B": 1, "W": 2, "L": 4}[size.upper()]
        if operation.upper() == "DS":
            count = number(operands)
            require(0 < count*width <= END-address, "DS span exceeds remaining script bytes")
            emitted = bytes(count*width)
        else:
            emitted_array = bytearray()
            for token in operands.split(","):
                value = number(token)
                require(-(1 << (8*width-1)) <= value < (1 << (8*width)),
                        f"Out-of-range DC.{size.upper()} literal")
                emitted_array.extend((value & ((1 << (8*width))-1)).to_bytes(width, "big"))
                require(address+len(emitted_array) <= END, "DC row crosses script-region end")
            emitted = bytes(emitted_array)
        script = next((s for s in scripts if s["start"] <= address < s["end"]), None)
        require(script is not None and address+len(emitted) <= script["end"],
                f"Data row crosses an individual script boundary at ${address:05X}")
        offset = address-script["start"]
        require(emitted == script["bytes"][offset:offset+len(emitted)],
                f"Source script bytes differ from the pinned image at ${address:05X}")
        # Numeric address comments are retained too. This is intentionally more
        # conservative than discarding an original inline comment as metadata.
        if comment != row_note(address, emitted, script):
            indent = re.match(r"[ \t]*", plain)[0]
            markers.append((address, indent+";"+comment+newline))
        data.extend(emitted)
    require(bytes(data) == b"".join(s["bytes"] for s in scripts), "Incomplete script-data span")
    require(seen == [s["name"] for s in scripts], "Unexpected script label population/order")
    return bytes(data), markers


def render(scripts: list[dict], markers: list[tuple[int, str]], newline: str) -> str:
    retained = {}
    for address, line in markers:
        retained.setdefault(address, []).append(line)
    cuts = sorted(retained)
    output = []
    for script in scripts:
        address = script["start"]
        while address < script["end"]:
            output.extend(retained.pop(address, []))
            offset = address-script["start"]
            kind = token_kind(script["bytes"][offset])
            stop = min(script["end"], address+(1 if kind in {"FE", "FF"} else 8))
            stop = min((cut for cut in cuts if address < cut < stop), default=stop)
            for next_address in range(address+1, stop):
                if token_kind(script["bytes"][next_address-script["start"]]) != kind:
                    stop = next_address
                    break
            chunk = script["bytes"][offset:offset+stop-address]
            note = row_note(address, chunk, script)
            require(note is not None, "Invalid canonical token row")
            operands = ",".join(f"${value:02X}" for value in chunk)
            output.append(f"\tDC.B\t{operands}\t;{note}{newline}")
            address = stop
    output.extend(retained.pop(END, []))
    require(not retained, "A preserved annotation is outside the script boundaries")
    return "".join(output)


def format_source(source: str, scripts: list[dict]) -> str:
    if "\r" in source:
        rest = source.replace("\r\n", "")
        require("\r" not in rest and "\n" not in rest, "Mixed/unsupported source line endings")
        newline = "\r\n"
    else:
        newline = "\n"
    start, end = source_bounds(source, scripts)
    data, markers = read_segment(source[start:end], scripts, newline)
    replacement = render(scripts, markers, newline)
    after_data, after_markers = read_segment(replacement, scripts, newline)
    require(after_data == data and after_markers == markers,
            "Formatting changed bytes or a preserved annotation's address")
    require(render(scripts, after_markers, newline) == replacement,
            "Canonical token formatting is not idempotent")
    result = source[:start]+replacement+source[end:]
    require([n for n, _, _ in labels_in(result)] == [n for n, _, _ in labels_in(source)],
            "Formatting changed source labels")
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="generated assembly with the eight audited script labels")
    parser.add_argument("--original", type=Path, required=True, help="pinned unpacked image at origin $600")
    parser.add_argument("--check", action="store_true", help="read-only byte and canonical-format check")
    args = parser.parse_args()
    scripts = validate_manifest(json.loads(MANIFEST.read_text()), args.original.read_bytes())
    source = args.source.read_bytes().decode("utf-8")
    formatted = format_source(source, scripts)
    if args.check:
        require(formatted == source, "Periscope scripts are not in canonical DC.B token format")
    elif formatted != source:
        args.source.write_bytes(formatted.encode("utf-8"))
    print(json.dumps({"status": "verified" if args.check else "unchanged" if formatted == source else "formatted",
                      "scripts": len(scripts), "script_bytes": END-START,
                      "script_region_sha256": REGION_SHA256,
                      "following_label_preserved": FOLLOWING_LABEL}))


if __name__ == "__main__":
    main()
