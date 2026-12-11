#!/usr/bin/env python3
"""Format audited text pointers/streams and related fixed data, preserving bytes.

Exact region layouts and bytes are pinned to the retail extraction.  Approved
symbols can appear only as complete DC.L pointer operands.  Quoted DC.B runs
are literal bytes, not translated text: only unchanged digits/letters are
quoted in the output; font punctuation and controls stay hexadecimal.
All checks precede the single write.  A second run is byte-for-byte idempotent.
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import re
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[1]
TABLES_SHA256 = "6c2a0b69a88fb879aeb1f4b90762d32d722bdf1b93ca41636f66bf5a3f54a3d0"
LAYOUT_SHA256 = "7b1f4cb1f748b78d7508592ee677eb252fe9ffe9c41d52ab4709049e09d4363f"
LABEL = re.compile(r"^[ \t]*([A-Za-z_][A-Za-z_0-9]*):[ \t]*(?:;[^\n]*)?$", re.MULTILINE)
DIRECTIVE = re.compile(r"(DC|DS)\.([BWL])[ \t]+(.+)")
ADDRESS = re.compile(r";\s*([0-9a-fA-F]{5,8})(?=:|[ \t]*$)")
LITERAL = re.compile(r"\$[0-9a-fA-F]+|-?[0-9]+")
OPERAND = re.compile(r'"[^"\r\n]*"|[^,]+')


def analyzer():
    spec = importlib.util.spec_from_file_location("text_script_analysis", PROJECT / "tools" / "analyze-text-scripts.py")
    if spec is None or spec.loader is None:
        raise ValueError("Cannot load text-script analyzer")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def literal(token: str) -> int:
    if not LITERAL.fullmatch(token):
        raise ValueError(f"Unsupported numeric expression {token!r}")
    return int(token[1:], 16) if token.startswith("$") else int(token)


def validate(metadata: dict, original: Path | None, model) -> dict[str, int]:
    if metadata.get("schema_version") != 1 or metadata.get("provenance", {}).get("sha256") != model.IMAGE_SHA256:
        raise ValueError("Unexpected text-script manifest provenance")
    records = metadata["tables"]
    layout = [{k: r[k] for k in ("label", "runtime_address", "byte_count", "following_label", "display_style", "sha256")}
              for r in records]
    if hashlib.sha256(json.dumps(layout, sort_keys=True).encode()).hexdigest() != LAYOUT_SHA256:
        raise ValueError("Text-script region layout differs from audited layout")
    symbols = {}
    combined = bytearray()
    for record in records:
        data = bytes(record["bytes"])
        address, count = record["runtime_address"], record["byte_count"]
        if len(data) != count or record["end_address_exclusive"] != address+count \
                or record["file_offset"] != address-model.ORIGIN \
                or hashlib.sha256(data).hexdigest() != record["sha256"]:
            raise ValueError(f"Invalid text-script bytes for {record['label']}")
        for name, value in ((record["label"], address), (record["following_label"], address+count)):
            if name in symbols and symbols[name] != value:
                raise ValueError(f"Conflicting symbol {name}")
            symbols[name] = value
        combined.extend(data)
    if hashlib.sha256(combined).hexdigest() != TABLES_SHA256 or metadata["tables_sha256"] != TABLES_SHA256:
        raise ValueError("Text-script aggregate bytes differ from retail extraction")
    for stream in metadata["streams"]:
        data = bytes(stream["bytes"])
        tokens = model.lex(data, stream["grammar"], stream["runtime_address"])
        if tokens != stream["tokens"] or model.program(tokens) != stream["program"]:
            raise ValueError(f"Text-script tokens differ for {stream['label']}")
    for table in metadata["pointer_tables"]:
        record = next(t for t in records if t["label"] == table["label"])
        for index, entry in enumerate(table["entries"]):
            target = int.from_bytes(bytes(record["bytes"][4*index:4*index+4]), "big")
            if (entry["id"] != index or entry["slot_address"] != record["runtime_address"]+4*index
                    or entry["target_address"] != target
                    or (target and symbols.get(entry["target_label"]) != target)):
                raise ValueError(f"Invalid pointer row in {table['label']}")
    if original is not None:
        # Compare the entire deterministic manifest, including semantic metadata.
        if model.analyze(original.read_bytes()) != metadata:
            raise ValueError("Manifest differs from current retail-image analysis")
    return symbols


def label_bounds(source: str, label: str) -> tuple[int, int]:
    matches = [m for m in LABEL.finditer(source) if m[1] == label]
    if len(matches) != 1:
        raise ValueError(f"Expected one {label} label, found {len(matches)}")
    found = matches[0]
    end = found.end() + (source[found.end():found.end()+1] == "\n")
    return found.start(), end


def verify_symbols(source: str, symbols: dict[str, int]) -> None:
    for label, expected in symbols.items():
        _, start = label_bounds(source, label)
        for line in source[start:].splitlines():
            match = ADDRESS.search(line)
            if match:
                if int(match[1], 16) != expected:
                    raise ValueError(f"{label} has wrong source address")
                break
            body = line.split(";", 1)[0].strip()
            if body and not LABEL.fullmatch(line):
                raise ValueError(f"No address comment for {label}")
        else:
            raise ValueError(f"Missing source body for {label}")


def operands(data: bytes) -> str:
    parts, run = [], bytearray()
    for value in data:
        if 0x30 <= value <= 0x39 or 0x41 <= value <= 0x5A:
            run.append(value)
            continue
        if run:
            parts.append('"'+run.decode("ascii")+'"')
            run.clear()
        parts.append(f"${value:02X}")
    if run:
        parts.append('"'+run.decode("ascii")+'"')
    return ",".join(parts)


def read_region(source: str, record: dict, symbols: dict[str, int]) -> tuple[bytes, int, int]:
    _, start = label_bounds(source, record["label"])
    end, _ = label_bounds(source, record["following_label"])
    if end <= start:
        raise ValueError(f"Invalid source region order for {record['label']}")
    out, spans, comments, raw_dump_comments = bytearray(), [], [], []
    offset = 0
    for line in source[start:end].splitlines(keepends=True):
        body = line.split(";", 1)[0].strip()
        if not body:
            if line.lstrip().startswith(";"):
                comments.append(offset)
                if re.fullmatch(r"\s*;\s*(?:[0-9a-fA-F]{5,8}|DC\.[BWL]\s+[^\n]+)\s*", line):
                    raw_dump_comments.append(offset)
            offset += len(line)
            continue
        match = DIRECTIVE.fullmatch(body)
        if match is None:
            raise ValueError(f"Unexpected content inside {record['label']}: {body!r}")
        address = ADDRESS.search(line.rstrip("\n"))
        if address and int(address[1], 16) != record["runtime_address"]+len(out):
            raise ValueError(f"Wrong directive address in {record['label']}")
        operation, size, values = match.groups()
        width = {"B": 1, "W": 2, "L": 4}[size]
        if operation == "DS":
            count = literal(values.strip())
            if count < 0 or count*width > record["byte_count"]-len(out):
                raise ValueError("Invalid reserved data count")
            out.extend(bytes(count*width))
        else:
            parts = [m[0].strip() for m in OPERAND.finditer(values)]
            # Reject empty operands and unmatched quoting instead of repairing syntax.
            if ",".join(parts) != re.sub(r"\s*,\s*", ",", values.strip()):
                raise ValueError(f"Unsupported operand syntax in {record['label']}")
            for part in parts:
                if part.startswith('"') and part.endswith('"') and width == 1:
                    out.extend(part[1:-1].encode("ascii"))
                    continue
                if width == 4 and part in symbols:
                    value = symbols[part]
                else:
                    value = literal(part)
                if not -(1 << (width*8-1)) <= value < 1 << (width*8):
                    raise ValueError("Data literal is out of range")
                out.extend((value & ((1 << (width*8))-1)).to_bytes(width, "big"))
        if len(out) > record["byte_count"]:
            raise ValueError(f"Excess bytes in {record['label']}")
        spans.append((offset, offset+len(line)))
        offset += len(line)
    if not spans or len(out) != record["byte_count"]:
        raise ValueError(f"Wrong source length for {record['label']}")
    first, last = spans[0][0], spans[-1][1]
    if any(first < pos < last for pos in comments):
        raise ValueError(f"Unexpected interior standalone comment in {record['label']}")
    # IRA's obsolete numeric echo of a quoted string is redundant after formatting.
    prefix = [pos for pos in raw_dump_comments if pos < first]
    if prefix:
        first = min(prefix)
    return bytes(out), start+first, start+last


def dc(address: int, data: bytes, comment: str, width: int = 1,
       symbolic: str | None = None, encoded_text: bool = False) -> str:
    if symbolic is not None:
        values = symbolic
    elif width == 1 and encoded_text:
        values = operands(data)
    else:
        values = ",".join(f"${int.from_bytes(data[i:i+width], 'big'):0{width*2}X}"
                          for i in range(0, len(data), width))
    size = {1: "B", 2: "W", 4: "L"}[width]
    return f"\tDC.{size}\t{values}\t;{address:05x}: {comment}\n"


def format_region(record: dict, metadata: dict, model) -> str:
    data, address, style = bytes(record["bytes"]), record["runtime_address"], record["display_style"]
    if style.startswith("pointers_"):
        table = next(t for t in metadata["pointer_tables"] if t["label"] == record["label"])
        rows = []
        for entry in table["entries"]:
            ident = entry["id"]
            note = f"ID ${ident:02X} ({ident}); "
            if not entry["target_address"]:
                note += "null pointer" if ident < 32 else "zero reserve beyond five-bit selector"
            elif style.startswith("pointers_scene") and ident >= 40:
                note += "stored alias of $1F; rejected by scene ID gate"
            else:
                note += entry["selection_status"].replace("_", " ")
            rows.append(dc(address+4*ident, data[4*ident:4*ident+4], note, 4,
                           entry["target_label"] or "$00000000"))
        return "".join(rows)
    if style == "stream":
        stream = next(s for s in metadata["streams"] if s["label"] == record["label"])
        rows, position = [], 0
        while position < len(data):
            end = min(position+24, len(data))
            # A row/line/end token closes the source row. Repeated auxiliary row
            # commands stay together to make bottom-screen placement readable.
            for cursor in range(position, end):
                if data[cursor] in (0x9B, 0x9C) and not (data[cursor] == 0x9C
                        and cursor+1 < len(data) and data[cursor+1] == 0x9C):
                    end = cursor+1
                    break
            chunk = data[position:end]
            tokens = model.lex(chunk, stream["grammar"], address+position)
            rows.append(dc(address+position, chunk, model.program(tokens), encoded_text=True))
            position = end
        return "".join(rows)
    if style == "font":
        return "".join(dc(address+5*i, data[5*i:5*i+5],
                          f"font index ${i:02X}, encoded ${i+0x30:02X}: {model.GLYPHS[i+0x30]!r}" )
                       for i in range(48))
    if style in ("belts", "names"):
        lengths = [8]*24 if style == "belts" else [6, 4, 5]
        rows, position = [], 0
        for i, length in enumerate(lengths):
            chunk = data[position:position+length]
            rows.append(dc(address+position, chunk,
                           f"{'rank' if style == 'belts' else 'slot'} {i}: {model.glyph_text(chunk)!r}",
                           encoded_text=True))
            position += length
        return "".join(rows)
    if style == "fixed_text":
        return dc(address, data, "fixed glyph bytes: "+repr(model.glyph_text(data)), encoded_text=True)
    if style == "hud_fixed_text":
        return dc(address, data, "five HUD-font codes plus unused zero; separate eight-row font", encoded_text=True)
    if style == "line_offsets":
        return "".join(dc(address+4*i, data[4*i:4*i+4],
                          f"line {i}: scanline {int.from_bytes(data[4*i:4*i+4], 'big')//160}", 4)
                       for i in range(4))
    active = 40 if style == "widths" else 32 if style == "aux_colors" else len(data)
    rows = []
    for start in range(0, active, 8):
        chunk = data[start:min(start+8, active)]
        note = f"indices {start}..{start+len(chunk)-1}"
        if style == "scene_values" and start >= 40:
            note += "; beyond accepted scene IDs"
        rows.append(dc(address+start, chunk, note))
    if active < len(data):
        rows.append(dc(address+active, data[active:], "padding beyond active selector entries"))
    return "".join(rows)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--original", type=Path)
    args = parser.parse_args()
    model = analyzer()
    metadata = json.loads((PROJECT / "docs" / "text-scripts.json").read_text())
    symbols = validate(metadata, args.original, model)
    source = args.source.read_text()
    verify_symbols(source, symbols)
    replacements = []
    for record in metadata["tables"]:
        actual, start, end = read_region(source, record, symbols)
        if actual != bytes(record["bytes"]):
            raise ValueError(f"Source differs from retail text data: {record['label']}")
        replacements.append((start, end, format_region(record, metadata, model)))
    formatted = source
    for start, end, replacement in sorted(replacements, reverse=True):
        formatted = formatted[:start]+replacement+formatted[end:]
    verify_symbols(formatted, symbols)
    for record in metadata["tables"]:
        if read_region(formatted, record, symbols)[0] != bytes(record["bytes"]):
            raise ValueError(f"Formatting changed bytes: {record['label']}")
    args.source.write_text(formatted)
    print(f"PASS: {len(metadata['tables'])} text data regions, "
          f"{sum(r['byte_count'] for r in metadata['tables'])} unchanged bytes")


if __name__ == "__main__":
    main()
