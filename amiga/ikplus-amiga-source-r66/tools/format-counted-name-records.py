#!/usr/bin/env python3
"""Extract and format 131 loaded counted-name DATA records without changing bytes.

Use SOURCE --original IMAGE to format a generated source, --check to verify
the reproducible manifest read-only, or --write-manifest to regenerate it.
With SOURCE, --check also requires the canonical listing. The final 12 bytes,
all labels and standalone comments/banners remain unchanged. No stored name
is promoted to a game routine symbol and no stored link/value is relocated.
"""

from __future__ import annotations

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re


PROJECT = Path(__file__).resolve().parents[1]
ORIGIN = 0x600
IMAGE_SIZE = 362496
IMAGE_SHA256 = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
START, END, IMAGE_END = 0x57E1A, 0x58DF4, 0x58E00
LINK_BIAS = 0x249AD0
START_LABEL, END_LABEL = "LoadedCountedNameRecords", "LoadedCountedNameTail"
MANIFEST = PROJECT / "docs" / "counted-name-records.json"
LABEL = re.compile(r"^[ \t]*([A-Za-z_][A-Za-z_0-9]*):[ \t]*(?:;[^\n]*)?$", re.MULTILINE)
DIRECTIVE = re.compile(r"(DC|DS)\.([BWL])[ \t]+(.+)", re.IGNORECASE)
ADDRESS = re.compile(r"\s*([0-9a-fA-F]{5,8})(?=:|[ \t]*$)")
LITERAL = re.compile(r"\$[0-9a-fA-F]+|-?[0-9]+")


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def display_bytes(data: bytes) -> str:
    return "".join(chr(value) if 32 <= value < 127 else f"\\x{value:02X}" for value in data)


def analyze(raw: bytes) -> dict:
    require(len(raw) == IMAGE_SIZE and hashlib.sha256(raw).hexdigest() == IMAGE_SHA256,
            "Image is not the pinned origin-$600 retail reconstruction")

    def block(address: int, size: int) -> bytes:
        require(ORIGIN <= address <= address + size <= IMAGE_END, "Read outside image")
        return raw[address - ORIGIN:address - ORIGIN + size]

    records, address = [], START
    while address < END:
        require(address + 23 <= END, "Incomplete counted-name header")
        header = block(address, 23)
        length = header[22]
        size = (23 + length + 1) & ~1
        require(length > 0 and address + size <= END, "Invalid counted-name extent")
        data = block(address, size)
        name, padding = data[23:23 + length], data[23 + length:]
        records.append({
            "index": len(records), "runtime_address": address, "file_offset": address - ORIGIN,
            "end_address_exclusive": address + size, "byte_count": size,
            "bytes_hex": data.hex(), "sha256": hashlib.sha256(data).hexdigest(),
            "link_values": [int.from_bytes(header[i:i + 4], "big") for i in (0, 4)],
            "stored_value": int.from_bytes(header[8:12], "big"),
            "metadata_bytes_hex": header[12:22].hex(), "tag_bytes_hex": header[12:15].hex(),
            "uninterpreted_metadata_byte_at_15": header[15],
            "six_bytes_at_16_hex": header[16:22].hex(),
            "counted_name_length": length, "name_bytes_hex": name.hex(),
            "name_display": display_bytes(name),
            "name_nul_offsets": [i for i, value in enumerate(name) if value == 0],
            "alignment_bytes_hex": padding.hex(),
        })
        address += size
    require(address == END and len(records) == 131, "Unexpected record count or endpoint")
    require(all(r["six_bytes_at_16_hex"] == "000000000000" for r in records),
            "Observed six-byte zero field differs")
    require(records[0]["counted_name_length"] == 15
            and bytes.fromhex(records[0]["name_bytes_hex"]) == b"ENCODESECTOR_ST",
            "First counted payload differs; do not infer a string terminator")

    by_address = {r["runtime_address"]: r for r in records}
    nonzero_links = [v for r in records for v in r["link_values"] if v]
    candidates = Counter(v - a for v in nonzero_links for a in by_address)
    ranked_candidates = candidates.most_common()
    require(ranked_candidates[0] == (LINK_BIAS, 104)
            and ranked_candidates[1][1] < 104, "Record/link bias is not uniquely supported")
    internal, outside, order_checks = [], [], 0

    def key(record: dict) -> tuple:
        return record["counted_name_length"], bytes.fromhex(record["name_bytes_hex"])

    for record in records:
        interpretations = []
        for side, value in enumerate(record["link_values"]):
            item = {"field_index": side, "stored_longword": value}
            if not value:
                item["classification"] = "zero"
            else:
                local = value - LINK_BIAS
                item["candidate_loaded_address"] = local
                if local in by_address:
                    target = by_address[local]
                    require(key(target) < key(record) if side == 0 else key(target) > key(record),
                            "A mapped link violates counted-name ordering")
                    item.update(classification="included_record", target_record_index=target["index"],
                                target_name_bytes_hex=target["name_bytes_hex"])
                    internal.append((record["runtime_address"], local, side))
                else:
                    require(local >= END, "Unresolved link unexpectedly falls inside/before the record region")
                    item["classification"] = "after_included_records"
                    outside.append(value)
            interpretations.append(item)
        record["link_interpretations"] = interpretations
    require(len(nonzero_links) == len(set(nonzero_links)) == 157,
            "Unexpected nonzero link count/uniqueness")
    require(len(internal) == 104 and len(outside) == 53, "Unexpected link partition")

    # Every locally reachable descendant must satisfy its ancestor's bound,
    # not just the adjacent parent/child comparison. Missing links terminate
    # this local inspection; no unseen node or producer format is invented.
    for root in records:
        for side, link in enumerate(root["link_values"]):
            stack = [(link - LINK_BIAS, (root["runtime_address"],))] if link else []
            while stack:
                current, path = stack.pop()
                if current not in by_address:
                    continue
                require(current not in path, "Cycle in the included link graph")
                target = by_address[current]
                require(key(target) < key(root) if side == 0 else key(target) > key(root),
                        "A descendant violates an ancestor's counted-name bound")
                order_checks += 1
                stack.extend((v - LINK_BIAS, path + (current,)) for v in target["link_values"] if v)

    tag_counts = Counter(r["tag_bytes_hex"] for r in records)
    ordinary = [r for r in records if r["tag_bytes_hex"] == "4001ff"]
    different = [r for r in records if r["tag_bytes_hex"] != "4001ff"]
    require(tag_counts == {"4001ff": 130, "4002ff": 1}, "Unexpected observed tags")
    require(len(different) == 1 and different[0]["name_bytes_hex"] == b"SYSBASE".hex()
            and different[0]["stored_value"] == 4, "Different-tag record changed")
    require(all(a["stored_value"] <= b["stored_value"] for a, b in zip(ordinary, ordinary[1:])),
            "The $4001FF values are no longer nondecreasing")
    values = Counter(r["stored_value"] for r in ordinary)
    require(ordinary[0]["stored_value"] == 0x5B0 and ordinary[-1]["stored_value"] == 0x146C,
            "Observed stored-value endpoints differ")
    duplicates = [{"stored_value": value,
                   "record_indices": [r["index"] for r in ordinary if r["stored_value"] == value],
                   "names": [r["name_display"] for r in ordinary if r["stored_value"] == value]}
                  for value, count in sorted(values.items()) if count > 1]

    def occurrences_outside_records(needle: bytes) -> list[int]:
        hits, cursor = [], 0
        while True:
            position = raw.find(needle, cursor)
            if position < 0:
                return hits
            at = ORIGIN + position
            if not START <= at < END:
                hits.append(at)
            cursor = position + 1

    name_external = [{"record_index": r["index"], "addresses": found}
                     for r in records
                     if (found := occurrences_outside_records(bytes.fromhex(r["name_bytes_hex"]))) ]
    link_external = [{"stored_longword": value, "addresses": found}
                     for value in sorted(set(nonzero_links))
                     if (found := occurrences_outside_records(value.to_bytes(4, "big"))) ]
    require(not name_external and not link_external, "Additional name/link occurrences need review")
    record_bytes, tail = block(START, END - START), block(END, IMAGE_END - END)
    require(tail.hex() == "000000000846434f4c4e4f33", "Final uninterpreted bytes differ")
    require(block(0xF9E, 6).hex() == "4279000015d8"
            and block(0x11F6, 6).hex() == "11fc0032083f", "Address counterexample bytes differ")

    return {
        "schema_version": 1,
        "provenance": {"sha256": IMAGE_SHA256, "image_size_bytes": IMAGE_SIZE,
                       "load_address": ORIGIN,
                       "input_note": "Pinned saved R2 reconstruction; no new disk extraction or author-source recovery"},
        "scope": "Loaded DATA presentation and bounded record/link evidence; no new CODE or game routine naming",
        "record_region": {"label": START_LABEL, "runtime_address": START,
                          "end_address_exclusive": END, "following_label": END_LABEL,
                          "file_offset": START - ORIGIN, "byte_count": END - START,
                          "bytes_hex": record_bytes.hex(), "sha256": hashlib.sha256(record_bytes).hexdigest(),
                          "nonzero_byte_count": sum(value != 0 for value in record_bytes)},
        "trailing_region": {"label": END_LABEL, "runtime_address": END,
                            "end_address_exclusive": IMAGE_END, "byte_count": len(tail),
                            "bytes_hex": tail.hex(), "sha256": hashlib.sha256(tail).hexdigest(),
                            "interpretation": "Twelve unparsed loaded bytes; excluded from record formatting"},
        "observed_layout": {"link_longword_offsets": [0, 4], "value_longword_offset": 8,
                            "opaque_metadata_offset": 12, "opaque_metadata_byte_count": 10,
                            "count_byte_offset": 22, "counted_payload_offset": 23,
                            "record_size": "round_up_to_even(23 + count_byte)",
                            "string_terminator_assumed": False,
                            "alignment_byte_values_normalized": False},
        "records": records,
        "structure_evidence": {
            "candidate_link_bias": LINK_BIAS,
            "bias_applies_to": "Link-like fields versus loaded record starts, never to stored-value fields",
            "best_bias_record_start_matches": 104, "runner_up_match_count": ranked_candidates[1][1],
            "nonzero_links": 157, "distinct_nonzero_links": 157,
            "included_record_links": 104, "links_after_included_region": 53,
            "outside_stored_link_range": [min(outside), max(outside)],
            "ordering": "first link lower, second link higher, comparing (counted byte length, counted bytes)",
            "direct_edge_checks": len(internal), "ancestor_descendant_order_checks": order_checks,
            "local_cycles": 0, "unseen_link_targets_inspected": False,
            "tag_counts": dict(sorted(tag_counts.items())),
            "tag_4001ff_values_nondecreasing": True,
            "tag_4001ff_value_range": [ordinary[0]["stored_value"], ordinary[-1]["stored_value"]],
            "duplicate_tag_4001ff_values": duplicates,
            "different_tag_record_index": different[0]["index"],
            "names_outside_record_region": name_external,
            "link_longwords_outside_record_region": link_external,
        },
        "address_mapping_counterexamples": [
            {"stored_name": "SCANKEY", "stored_value": 0xF9E,
             "known_image_instruction": "CLR.W CopperAudioPhase", "instruction_bytes_hex": block(0xF9E, 6).hex()},
            {"stored_name": "CLEARSCREEN", "stored_value": 0x11F6,
             "known_image_instruction": "MOVE.B #$32,FightSecondCountdown.W", "instruction_bytes_hex": block(0x11F6, 6).hex()},
        ],
        "interpretation_limits": [
            "Counted-name records with tree-like links are supported by the byte/layout evidence",
            "Producer, exact original record format, metadata meanings and provenance are unproven",
            "The link bias is not a proven relocation for stored symbol values",
            "These names are not assigned to IK+ routines or asserted to be recovered author symbols",
            "The record bytes lie in startup's mirrored-shadow destination; the loaded bytes are not initialized shadow pixels",
        ],
        "validation": {"record_count": len(records), "record_bytes": END - START,
                       "untouched_trailing_bytes": len(tail),
                       "counted_payload_bytes": sum(r["counted_name_length"] for r in records),
                       "counted_nul_bytes": sum(len(r["name_nul_offsets"]) for r in records),
                       "alignment_bytes": sum(len(bytes.fromhex(r["alignment_bytes_hex"])) for r in records),
                       "nonzero_alignment_bytes": sum(v != 0 for r in records for v in bytes.fromhex(r["alignment_bytes_hex"])),
                       "name_length_range": [min(r["counted_name_length"] for r in records),
                                             max(r["counted_name_length"] for r in records)],
                       "first_counted_payload_length": 15,
                       "first_counted_payload_bytes_hex": records[0]["name_bytes_hex"],
                       "local_descendant_order_checks": order_checks},
    }


def label_bounds(text: str, name: str) -> tuple[int, int]:
    matches = [match for match in LABEL.finditer(text) if match[1] == name]
    require(len(matches) == 1, f"Expected exactly one {name} label; regenerate with counted-name-records.cnf")
    match = matches[0]
    return match.start(), match.end() + (text[match.end():match.end() + 1] == "\n")


def split_comment(line: str) -> tuple[str, str]:
    quoted = False
    for index, character in enumerate(line):
        if character == '"':
            quoted = not quoted
        elif character == ";" and not quoted:
            return line[:index], line[index + 1:]
    require(not quoted, "Unclosed quoted operand")
    return line, ""


def number(token: str) -> int:
    require(bool(LITERAL.fullmatch(token)), f"Unsupported numeric expression {token!r}")
    return int(token[1:], 16) if token.startswith("$") else int(token)


def operand_bytes(operands: str, width: int) -> bytes:
    out, cursor = bytearray(), 0
    while cursor < len(operands):
        while cursor < len(operands) and operands[cursor].isspace():
            cursor += 1
        require(cursor < len(operands), "Empty data operand")
        if operands[cursor] == '"':
            end = operands.find('"', cursor + 1)
            require(end >= 0 and width == 1, "Quoted operands require complete DC.B literals")
            value = operands[cursor + 1:end]
            require("\\" not in value, "Assembler string escapes are outside this strict reader")
            out.extend(value.encode("ascii"))
            cursor = end + 1
        else:
            end = operands.find(",", cursor)
            if end < 0:
                end = len(operands)
            value = number(operands[cursor:end].strip())
            require(-(1 << (8 * width - 1)) <= value < (1 << (8 * width)), "Data literal out of range")
            out.extend((value & ((1 << (8 * width)) - 1)).to_bytes(width, "big"))
            cursor = end
        while cursor < len(operands) and operands[cursor].isspace():
            cursor += 1
        if cursor < len(operands):
            require(operands[cursor] == ",", "Unexpected characters after operand")
            cursor += 1
            require(bool(operands[cursor:].strip()), "Trailing empty data operand")
    require(bool(out), "Empty data directive")
    return bytes(out)


def read_segment(segment: str, start: int, end: int) -> tuple[bytes, list[tuple[int, str]]]:
    """Parse only literal DC/DS data; retain every non-data line at its address."""
    data, markers, first = bytearray(), [], True
    for line in segment.splitlines(keepends=True):
        body, comment = split_comment(line.rstrip("\n"))
        body = body.strip()
        address = start + len(data)
        if not body or LABEL.fullmatch(line.rstrip("\n")):
            markers.append((address, line))
            continue
        match = DIRECTIVE.fullmatch(body)
        require(match is not None, f"Unexpected content at ${address:05X}: {body!r}")
        annotated = ADDRESS.match(comment)
        require(not first or annotated is not None, "Initial data row needs its exact source address")
        if annotated:
            require(int(annotated[1], 16) == address, f"Incorrect data-row address at ${address:05X}")
        first = False
        operation, size, values = match.groups()
        width = {"B": 1, "W": 2, "L": 4}[size.upper()]
        if operation.upper() == "DS":
            count = number(values.strip())
            require(0 <= count * width <= end - address, "Reserved data span exceeds audited boundary")
            emitted = bytes(count * width)
        else:
            emitted = operand_bytes(values, width)
        require(address + len(emitted) <= end, "Data crosses audited endpoint")
        data.extend(emitted)
    require(not first and len(data) == end - start, "Audited data span has the wrong byte count")
    return bytes(data), markers


def quoted_operands(data: bytes) -> str:
    """Quote only plain letters/digits/underscore; preserve other bytes numerically."""
    parts, run = [], bytearray()
    for value in data:
        if 48 <= value <= 57 or 65 <= value <= 90 or 97 <= value <= 122 or value == 95:
            run.append(value)
        else:
            if run:
                parts.append('"' + run.decode("ascii") + '"')
                run.clear()
            parts.append(f"${value:02X}")
    if run:
        parts.append('"' + run.decode("ascii") + '"')
    return ",".join(parts)


def render_records(metadata: dict, markers: list[tuple[int, str]]) -> str:
    retained = {}
    for address, text in markers:
        retained.setdefault(address, []).append(text)
    cuts = sorted(retained)
    output = []

    def emit_markers(address: int) -> None:
        output.extend(retained.pop(address, []))

    for record in metadata["records"]:
        base, data, index = record["runtime_address"], bytes.fromhex(record["bytes_hex"]), record["index"]
        length = record["counted_name_length"]
        fields = [(0, 8, 4, False, "stored links 0/1; counted name " + record["name_display"]),
                  (8, 12, 4, False, "stored value; game-address mapping unproven"),
                  (12, 22, 1, False, "opaque metadata bytes"),
                  (22, 23, 1, False, f"counted payload length {length}"),
                  (23, 23 + length, 1, True, "counted payload bytes")]
        if 23 + length < len(data):
            fields.append((23 + length, len(data), 1, False, "original alignment byte; preserved verbatim"))
        for first, last, width, quote, description in fields:
            cursor, stop = base + first, base + last
            while cursor < stop:
                emit_markers(cursor)
                following = min((cut for cut in cuts if cursor < cut < stop), default=stop)
                chunk = data[cursor - base:following - base]
                actual_width = width if (cursor - base - first) % width == 0 and len(chunk) % width == 0 else 1
                if actual_width == 1 and quote:
                    operands = quoted_operands(chunk)
                else:
                    operands = ",".join(f"${int.from_bytes(chunk[i:i + actual_width], 'big'):0{actual_width * 2}X}"
                                        for i in range(0, len(chunk), actual_width))
                size = {1: "B", 2: "W", 4: "L"}[actual_width]
                output.append(f"\tDC.{size}\t{operands}\t;{cursor:05x}: record {index:03d} {description}\n")
                cursor = following
    emit_markers(END)
    require(not retained, "A preserved label/comment could not be placed at its original address")
    return "".join(output)


def format_source(source: str, metadata: dict) -> str:
    _, start = label_bounds(source, START_LABEL)
    end, tail_start = label_bounds(source, END_LABEL)
    require(start < end, "Counted-name boundary labels are out of order")
    expected = bytes.fromhex(metadata["record_region"]["bytes_hex"])
    actual, markers = read_segment(source[start:end], START, END)
    require(actual == expected, "Source counted-name bytes differ from the pinned image")
    terminator = re.search(r"^[ \t]*END[ \t]*(?:;[^\n]*)?$", source[tail_start:], re.MULTILINE | re.IGNORECASE)
    require(terminator is not None, "Missing END after the loaded tail")
    tail, _ = read_segment(source[tail_start:tail_start + terminator.start()], END, IMAGE_END)
    require(tail == bytes.fromhex(metadata["trailing_region"]["bytes_hex"]),
            "Final twelve source bytes differ from the pinned image")
    replacement = render_records(metadata, markers)
    emitted, after_markers = read_segment(replacement, START, END)
    require(emitted == expected, "Rendered directives changed original record bytes")
    require(after_markers == markers, "Formatting changed a preserved label/banner or its address")
    result = source[:start] + replacement + source[end:]
    require(LABEL.findall(result) == LABEL.findall(source), "Formatting changed source labels")
    require(result[:start] == source[:start] and result[start + len(replacement):] == source[end:],
            "Formatting changed text outside the record data span")
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, nargs="?", help="generated assembly to format, or check read-only")
    parser.add_argument("--original", "--image", dest="image", type=Path, required=True)
    parser.add_argument("--manifest", type=Path, default=MANIFEST)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="read-only manifest/evidence check; also canonical source when supplied")
    mode.add_argument("--write-manifest", action="store_true", help="regenerate only the deterministic JSON from the pinned image")
    args = parser.parse_args()
    if args.write_manifest and args.source is not None:
        parser.error("--write-manifest writes only the manifest; omit the source argument")
    if not args.check and not args.write_manifest and args.source is None:
        parser.error("supply SOURCE, --check, or --write-manifest")
    try:
        metadata = analyze(args.image.read_bytes())
        serialized = json.dumps(metadata, indent=2) + "\n"
        if args.write_manifest:
            args.manifest.write_text(serialized)
            print("PASS: wrote 131 counted-name records / 4,058 record bytes / 12 separate tail bytes")
            return
        require(args.manifest.read_text() == serialized, "Counted-name manifest differs from reproducible image analysis")
        if args.source is not None:
            text = args.source.read_text()
            formatted = format_source(text, metadata)
            # Verify idempotence in memory before the sole possible source write.
            require(format_source(formatted, metadata) == formatted, "Formatter is not idempotent")
            if args.check:
                require(formatted == text, "Source bytes are valid but the counted-name layout needs formatting")
            elif formatted != text:
                args.source.write_text(formatted)
    except (OSError, ValueError, KeyError, TypeError, UnicodeError) as error:
        parser.exit(1, f"Counted-name formatting refused: {error}\n")
    if args.source is not None:
        print("PASS: 131 DATA records / 4,058 unchanged bytes; 104 internal + 53 outside links; "
              "12 tail bytes and all labels/banners preserved")
    else:
        print("PASS: image/manifest evidence for 131 DATA records / 4,058 bytes; "
              "104 internal + 53 outside links; 12 separate tail bytes")


if __name__ == "__main__":
    main()
