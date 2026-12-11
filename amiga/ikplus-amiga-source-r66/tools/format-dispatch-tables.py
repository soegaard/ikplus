#!/usr/bin/env python3
"""Format six verified handler-pointer tables without changing their bytes.

Each stored pointer becomes one symbolic DC.L row with its slot and address.
The extra title pointer and all repeated destinations remain explicit. The
high-score border's two immediate A6 assignments are documented in the manifest
but are not a stored table, so this formatter does not rewrite that callback.

Only numeric DC.B/DC.W/DC.L, zero-filled DS directives, and exact approved
handler symbols in DC.L are accepted. Table bytes are checked against hashes
pinned to the known retail image. Target labels and transfer sites must appear
at their audited source addresses. All validation precedes the single write;
unexpected expressions, interior labels or interior standalone comments fail.
Running the formatter again leaves the source unchanged.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[1]
ORIGINAL_SHA256 = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
IMAGE_SIZE = 362496
LOAD_ADDRESS = 0x600
LABEL = re.compile(r"^[ \t]*([A-Za-z_][A-Za-z_0-9]*):[ \t]*(?:;[^\n]*)?$", re.MULTILINE)
IDENTIFIER = re.compile(r"[A-Za-z_][A-Za-z_0-9]*")
DIRECTIVE = re.compile(r"(DC|DS)\.([BWL])[ \t]+(.+)")
ADDRESS_COMMENT = re.compile(r";([0-9a-fA-F]{5,8})(?=:|[ \t]*$)")
INSTRUCTION = re.compile(
    r"^[ \t]*([A-Z][A-Z0-9.]*)[ \t]*(.*?)"
    r"[ \t]+;([0-9a-fA-F]{5,8}):[ \t]*([0-9a-fA-F]+)[ \t]*$",
    re.MULTILINE)

# label, runtime address, stored entry count, following label, retail byte hash
TABLES = (
    ("TitleStageHandlers", 0x2B02, 33, "TitleStageIdle",
     "4563913a21f5edb310f05949676a20d4a4ba7a1f48879301360b397904621413"),
    ("TitlePuzzleShiftHandlers", 0x53BA, 4, "TitleStageSlidePuzzleStrips",
     "ff0587ceffce5267b53c6d3faf49915d8a1a5da967f5288fb9eeae8158b6f352"),
    ("FighterPainterDispatchTable", 0x9366, 4, "DrawSelectedFighter",
     "0fab222ba35817333b0f9dc159565d59d45cdb957478e26849dd4d25686fbdb5"),
    ("BombObjectStateHandlers", 0xC90E, 8, "BombObjectNoOp",
     "db1ceeac32467b717c6f7d3b435d7c46936e78cfab4ed67bae582c144a973c19"),
    ("MusicCommandJumpTable", 0xD4EE, 11, "MusicCommandReturn",
     "1f62a2a1cbb7863307cfd5779b0309d4ef44b5d1e02b5a9d12c7bfd6694a94fa"),
    ("SceneryHandlerPointers", 0x191F4, 8, "DispatchCurrentSceneryHandler",
     "d3c203fd55846ae5651a6cf5bd007892ca6d0355b7923910d902b086fddfc06a"),
)

# address, instruction, address register, table (None means immediate callbacks)
TRANSFER_SITES = (
    (0x2AFE, "JSR", "A0", "TitleStageHandlers"),
    (0x5458, "JSR", "A0", "TitlePuzzleShiftHandlers"),
    (0x938E, "JSR", "A0", "FighterPainterDispatchTable"),
    (0xA5CC, "JSR", "A6", None),
    (0xC974, "JSR", "A0", "BombObjectStateHandlers"),
    (0xD4EC, "JMP", "A4", "MusicCommandJumpTable"),
    (0x1922A, "JMP", "A0", "SceneryHandlerPointers"),
)
CALLBACK_BINDINGS = (
    (0xA4F2, 0x1BCA8, "RestoreSpriteBackgroundAtPixelX"),
    (0xA51C, 0x1BAFE, "DrawBonusSpriteAndShield"),
)


def literal(token: str) -> int:
    token = token.strip()
    if re.fullmatch(r"\$[0-9a-fA-F]+", token):
        return int(token[1:], 16)
    if re.fullmatch(r"-?[0-9]+", token):
        return int(token)
    raise ValueError(f"Unsupported data expression: {token!r}")


def ordered_unique(values: list[int]) -> list[int]:
    return list(dict.fromkeys(values))


def bytes_field(record: dict, key: str, length: int) -> bytes:
    values = record.get(key, [])
    if (not isinstance(values, list) or len(values) != length
            or any(type(value) is not int or not 0 <= value <= 255 for value in values)):
        raise ValueError(f"Invalid {key} byte array")
    return bytes(values)


def validate_manifest(metadata: dict) -> tuple[dict[str, bytes], dict[str, int]]:
    if metadata.get("schema_version") != 1:
        raise ValueError("Unsupported dispatch manifest schema")
    provenance = metadata.get("provenance", {})
    if (provenance.get("sha256") != ORIGINAL_SHA256
            or provenance.get("image_size_bytes") != IMAGE_SIZE
            or provenance.get("load_address") != LOAD_ADDRESS):
        raise ValueError("Dispatch manifest is not for the expected retail image")
    records = metadata.get("tables", [])
    if [record.get("label") for record in records] != [spec[0] for spec in TABLES]:
        raise ValueError("Dispatch manifest has unexpected tables or order")
    expected: dict[str, bytes] = {}
    symbols: dict[str, int] = {}
    targets_by_table: dict[str, list[int]] = {}

    def add_symbol(name: str, address: int) -> None:
        if not isinstance(name, str) or IDENTIFIER.fullmatch(name) is None:
            raise ValueError(f"Invalid handler symbol: {name!r}")
        if name in symbols and symbols[name] != address:
            raise ValueError(f"Conflicting addresses for {name}")
        symbols[name] = address

    for spec, record in zip(TABLES, records):
        label, address, count, following, digest = spec
        length = 4 * count
        if (record.get("runtime_address") != address
                or record.get("file_offset") != address - LOAD_ADDRESS
                or record.get("byte_count") != length
                or record.get("entry_count") != count
                or record.get("entry_width_bytes") != 4
                or record.get("byte_order") != "big"
                or record.get("end_address_exclusive") != address + length
                or record.get("following_label") != following):
            raise ValueError(f"Invalid table layout for {label}")
        data = bytes_field(record, "bytes", length)
        if (hashlib.sha256(data).hexdigest() != digest
                or record.get("sha256") != digest):
            raise ValueError(f"{label} manifest bytes differ from the pinned retail extraction")
        entries = record.get("entries", [])
        if len(entries) != count:
            raise ValueError(f"Wrong entry count for {label}")
        targets = [int.from_bytes(data[i:i + 4], "big") for i in range(0, length, 4)]
        if (any(target == 0 for target in targets)
                or record.get("unique_target_count") != len(set(targets))
                or record.get("unique_target_addresses") != ordered_unique(targets)):
            raise ValueError(f"Invalid target summary for {label}")
        for index, (entry, target) in enumerate(zip(entries, targets)):
            if (entry.get("index") != index
                    or entry.get("slot_address") != address + 4 * index
                    or entry.get("target_address") != target
                    or entry.get("selector_value") != (4 * index if label == "MusicCommandJumpTable" else index)):
                raise ValueError(f"Invalid pointer entry {label}[{index}]")
            add_symbol(entry.get("target_label"), target)
        add_symbol(label, address)
        add_symbol(following, address + length)
        expected[label] = data
        targets_by_table[label] = ordered_unique(targets)

    sites = metadata.get("dispatch_sites", [])
    if len(sites) != len(TRANSFER_SITES):
        raise ValueError("Expected all seven computed-transfer sites")
    for spec, site in zip(TRANSFER_SITES, sites):
        address, instruction, register, table = spec
        if (site.get("runtime_address") != address
                or site.get("instruction") != instruction
                or site.get("register") != register
                or site.get("table_label") != table):
            raise ValueError(f"Unexpected computed-transfer record at ${address:05X}")
        opcode = (0x4E90 if instruction == "JSR" else 0x4ED0) + int(register[1])
        if bytes_field(site, "instruction_bytes", 2) != opcode.to_bytes(2, "big"):
            raise ValueError(f"Unexpected manifest instruction bytes at ${address:05X}")
        if table is None:
            bindings = site.get("callback_bindings", [])
            if len(bindings) != len(CALLBACK_BINDINGS):
                raise ValueError("Expected two immediate high-score callback assignments")
            for binding, (load_address, target, name) in zip(bindings, CALLBACK_BINDINGS):
                if (binding.get("load_address") != load_address
                        or binding.get("target_address") != target
                        or binding.get("target_label") != name
                        or bytes_field(binding, "load_bytes", 6)
                        != b"\x4d\xf9" + target.to_bytes(4, "big")):
                    raise ValueError("Unexpected high-score callback assignment")
                add_symbol(name, target)
            targets = [target for _load, target, _name in CALLBACK_BINDINGS]
            target_names = [name for _load, _target, name in CALLBACK_BINDINGS]
            stored_count = 0
        else:
            targets = targets_by_table[table]
            record = next(item for item in records if item["label"] == table)
            target_names = list(dict.fromkeys(entry["target_label"] for entry in record["entries"]))
            stored_count = record["entry_count"]
        if (site.get("target_addresses") != targets
                or site.get("target_labels") != target_names
                or site.get("unique_target_count") != len(targets)
                or site.get("stored_table_entry_count") != stored_count):
            raise ValueError(f"Target list disagrees with the table at ${address:05X}")
    all_table_targets = {target for values in targets_by_table.values() for target in values}
    all_targets = all_table_targets | {target for _load, target, _name in CALLBACK_BINDINGS}
    summary = {
        "computed_transfer_site_count": 7,
        "indirect_jsr_count": 5,
        "indirect_jmp_count": 2,
        "static_table_count": len(TABLES),
        "stored_pointer_count": sum(spec[2] for spec in TABLES),
        "stored_pointer_bytes": sum(4 * spec[2] for spec in TABLES),
        "distinct_table_target_count": len(all_table_targets),
        "immediate_callback_target_count": len(CALLBACK_BINDINGS),
        "distinct_resolved_target_count": len(all_targets),
        "null_pointer_count": 0,
    }
    if metadata.get("summary") != summary:
        raise ValueError("Dispatch manifest summary disagrees with its checked tables and sites")
    return expected, symbols


def label_bounds(text: str, name: str) -> tuple[int, int]:
    matches = [match for match in LABEL.finditer(text) if match.group(1) == name]
    if len(matches) != 1:
        raise ValueError(f"Expected one {name} label, found {len(matches)}")
    match = matches[0]
    end = match.end()
    if end < len(text) and text[end] == "\n":
        end += 1
    return match.start(), end


def verify_source_symbols(text: str, symbols: dict[str, int]) -> None:
    for name, expected in symbols.items():
        _first, start = label_bounds(text, name)
        for line in text[start:].splitlines():
            body = line.split(";", 1)[0].strip()
            if not body or LABEL.fullmatch(line) is not None:
                continue
            address = ADDRESS_COMMENT.search(line)
            if address is None or int(address[1], 16) != expected:
                raise ValueError(f"{name} does not mark its expected source address ${expected:05X}")
            break
        else:
            raise ValueError(f"No addressed source statement follows {name}")


def verify_source_transfers(text: str) -> None:
    instructions: dict[int, tuple[str, str, bytes]] = {}
    computed = []
    for match in INSTRUCTION.finditer(text):
        instruction, operand, address_text, hex_bytes = match.groups()
        address = int(address_text, 16)
        if address in instructions:
            raise ValueError(f"Duplicate instruction address ${address:05X}")
        if len(hex_bytes) % 2:
            raise ValueError(f"Odd-length instruction bytes at ${address:05X}")
        instructions[address] = (instruction, operand.strip(), bytes.fromhex(hex_bytes))
        if instruction in {"JSR", "JMP"} and operand.strip().startswith("("):
            if re.fullmatch(r"\(A[0-7]\)", operand.strip()) is None:
                raise ValueError(f"Unaudited computed-transfer form at ${address:05X}")
            computed.append((address, instruction, operand.strip()[1:3]))
    if computed != [(address, op, register) for address, op, register, _table in TRANSFER_SITES]:
        raise ValueError("Register-indirect JSR/JMP inventory differs from the seven audited sites")
    for address, instruction, register, _table in TRANSFER_SITES:
        opcode = (0x4E90 if instruction == "JSR" else 0x4ED0) + int(register[1])
        if instructions[address][2] != opcode.to_bytes(2, "big"):
            raise ValueError(f"Unexpected transfer bytes at ${address:05X}")
    for address, target, name in CALLBACK_BINDINGS:
        expected = b"\x4d\xf9" + target.to_bytes(4, "big")
        item = instructions.get(address)
        if (item is None or item[0] != "LEA" or item[1] != f"{name},A6"
                or item[2] != expected):
            raise ValueError(f"Expected immediate A6 callback assignment at ${address:05X}")


def read_table(text: str, label: str, following: str, address: int,
               expected_length: int, symbols: dict[str, int]) -> tuple[bytes, int, int]:
    """Read a strict data span, preserving surrounding labels and banners."""
    _label_start, start = label_bounds(text, label)
    end, _after_end = label_bounds(text, following)
    if end <= start:
        raise ValueError(f"Invalid table order: {label}, {following}")
    out = bytearray()
    spans: list[tuple[int, int]] = []
    standalone_comments: list[int] = []
    offset = 0
    for line in text[start:end].splitlines(keepends=True):
        body = line.split(";", 1)[0].strip()
        if not body:
            if line.lstrip().startswith(";"):
                standalone_comments.append(offset)
            offset += len(line)
            continue
        match = DIRECTIVE.fullmatch(body)
        if match is None:
            raise ValueError(f"Unexpected content inside {label}: {body!r}")
        comment = ADDRESS_COMMENT.search(line.rstrip("\n"))
        if comment is None or int(comment[1], 16) != address + len(out):
            raise ValueError(f"Unexpected directive address inside {label}")
        operation, size, operands = match.groups()
        width = {"B": 1, "W": 2, "L": 4}[size]
        if operation == "DS":
            count = literal(operands)
            if count < 0 or count * width > expected_length - len(out):
                raise ValueError(f"Invalid DS size inside {label}")
            out.extend(bytes(count * width))
        else:
            for operand in operands.split(","):
                operand = operand.strip()
                if operand in symbols:
                    if size != "L":
                        raise ValueError(f"Handler symbol used outside DC.L in {label}")
                    value = symbols[operand]
                else:
                    value = literal(operand)
                bits = width * 8
                if not -(1 << (bits - 1)) <= value < (1 << bits):
                    raise ValueError(f"Out-of-range DC.{size} value in {label}")
                out.extend((value & ((1 << bits) - 1)).to_bytes(width, "big"))
                if len(out) > expected_length:
                    raise ValueError(f"Too many data bytes inside {label}")
        spans.append((offset, offset + len(line)))
        offset += len(line)
    if not spans or len(out) != expected_length:
        raise ValueError(f"{label} has {len(out)} bytes; expected {expected_length}")
    first, last = spans[0][0], spans[-1][1]
    if any(first < position < last for position in standalone_comments):
        raise ValueError(f"Unexpected standalone comment between pointers in {label}")
    return bytes(out), start + first, start + last


def format_table(record: dict) -> str:
    lines = []
    seen: dict[int, int] = {}
    for entry in record["entries"]:
        index = entry["index"]
        target = entry["target_address"]
        comment = f"slot ${index:02X}"
        if record["label"] == "MusicCommandJumpTable":
            comment += f", command ${4 * index:02X}"
        comment += f" -> ${target:05X}"
        if record["label"] == "TitleStageHandlers" and index == 32:
            comment += "; extra pointer, outside normal stage bound"
        elif target in seen:
            comment += f"; same target as slot ${seen[target]:02X}"
        seen.setdefault(target, index)
        lines.append(f"\tDC.L\t{entry['target_label']}\t;{entry['slot_address']:05x}: {comment}\n")
    return "".join(lines)


def format_source(text: str, metadata: dict) -> str:
    expected, symbols = validate_manifest(metadata)
    verify_source_symbols(text, symbols)
    verify_source_transfers(text)
    replacements = []
    for spec, record in zip(TABLES, metadata["tables"]):
        label, address, count, following, _digest = spec
        actual, first, last = read_table(text, label, following, address, 4 * count, symbols)
        if actual != expected[label]:
            raise ValueError(f"{label} differs from the independent retail extraction")
        replacements.append((first, last, format_table(record)))
    result = text
    for first, last, replacement in sorted(replacements, reverse=True):
        result = result[:first] + replacement + result[last:]
    if LABEL.findall(result) != LABEL.findall(text):
        raise ValueError("Formatting unexpectedly changed source labels")
    for label, address, count, following, _digest in TABLES:
        actual, _first, _last = read_table(result, label, following, address, 4 * count, symbols)
        if actual != expected[label]:
            raise ValueError(f"Formatted bytes changed in {label}")
    return result


def verify_original(path: Path, metadata: dict) -> None:
    image = path.read_bytes()
    if len(image) != IMAGE_SIZE or hashlib.sha256(image).hexdigest() != ORIGINAL_SHA256:
        raise ValueError("--original is not the exact known unpacked retail image")
    for record in metadata["tables"]:
        offset = record["file_offset"]
        length = record["byte_count"]
        if image[offset:offset + length] != bytes(record["bytes"]):
            raise ValueError(f"Original bytes disagree with {record['label']}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--tables", type=Path,
                        default=PROJECT / "docs" / "dispatch-tables.json")
    parser.add_argument("--original", type=Path,
                        help="optionally verify against the full known retail image as well")
    args = parser.parse_args()
    try:
        metadata = json.loads(args.tables.read_text(encoding="utf-8"))
        text = args.source.read_text(encoding="utf-8")
        result = format_source(text, metadata)
        if args.original is not None:
            verify_original(args.original, metadata)
    except (ValueError, KeyError, TypeError, OSError) as error:
        parser.exit(1, f"Dispatch table formatting refused: {error}\n")
    if result != text:
        args.source.write_text(result, encoding="utf-8")
        print("Formatted six dispatch tables: 68 symbolic pointers, 272 verified bytes")
    else:
        print("Dispatch tables already formatted; all 68 pointers / 272 bytes verified")


if __name__ == "__main__":
    main()
