#!/usr/bin/env python3
"""Map actual CPU dispatch coverage onto the pinned reconstructed listing.

Coverage is dispatch-at-address coverage, not instruction completion, branch
outcome, call-edge, routine-extent or unchanged-operand coverage. The uploaded
disk's three startup NOPs are distinguished from the retail JSR they replace.
Isolated observer fixtures never contribute to gameplay coverage.

An optional evidence/plan.json supplies baseline_runs and run_order. Explicit
--baseline / --run-order override it. Without either, every gameplay run is in
the baseline and alphabetical order is presentation order only.
"""
from __future__ import annotations

import argparse
from bisect import bisect_right
from collections import Counter, defaultdict
import hashlib
import json
from pathlib import Path
import re
import sys


PROJECT = Path(__file__).resolve().parents[1]
ORIGIN = 0x600
END = 0x58E00
REFERENCE_SHA256 = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
LAYOUT_SHA256 = "f43ffc13fc9fe5bd78bcf85c274d5741519a617df9df56ac9be886fb3f6012d2"
RAW_SCHEMA = "ikplus-instruction-coverage-r21-v1"
REPORT_SCHEMA = "ikplus-instruction-coverage-analysis-r21-v1"
INSTRUCTION = re.compile(
    r"^\s+(?!(?:DC|DS)\.[BWL](?:\s|$))"
    r"([A-Za-z][A-Za-z0-9]*(?:\.[A-Za-z])?)\s*([^;]*?)"
    r"\s*;([0-9a-fA-F]{5,6}):\s*([0-9a-fA-F]+)\s*$"
)
VARIANT_NOPS = {0x180A, 0x180C, 0x180E}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def number(value):
    require(type(value) in (int, str), "Coverage integer must be an integer or numeric string")
    return int(value, 0) if isinstance(value, str) else int(value)


def hx(value, width=6):
    return f"0x{number(value):0{width}X}"


def sha(data):
    return hashlib.sha256(data).hexdigest()


def file_info(path):
    data = path.read_bytes()
    return {"bytes": len(data), "sha256": sha(data)}


def read_jsonl(path):
    result = []
    for index, line in enumerate(path.read_text().splitlines(), 1):
        require(bool(line.strip()), f"{path.name}:{index}: blank record")
        row = json.loads(line)
        require(isinstance(row, dict), f"{path.name}:{index}: non-object record")
        result.append(row)
    require(bool(result), f"Empty capture: {path}")
    return result


def direct_call_target(pc, raw):
    opcode = int.from_bytes(raw[:2], "big")
    if opcode == 0x4EB9 and len(raw) == 6:
        return int.from_bytes(raw[2:], "big")
    if opcode == 0x4EB8 and len(raw) == 4:
        return int.from_bytes(raw[2:], "big", signed=True) & 0xFFFFFFFF
    if opcode == 0x4EBA and len(raw) == 4:
        return pc + 2 + int.from_bytes(raw[2:], "big", signed=True)
    if opcode & 0xFF00 == 0x6100:
        if raw[1] == 0 and len(raw) == 4:
            displacement = int.from_bytes(raw[2:], "big", signed=True)
        elif raw[1] and len(raw) == 2:
            displacement = int.from_bytes(raw[1:2], "big", signed=True)
        else:
            raise ValueError("Unexpected 68000 BSR encoding")
        return pc + 2 + displacement
    return None


def static_listing(source_path, index_path, boundary_path):
    rows = {}
    for line in source_path.read_text().splitlines():
        match = INSTRUCTION.fullmatch(line)
        if not match:
            continue
        mnemonic, operands, address, encoded = match.groups()
        pc, raw = int(address, 16), bytes.fromhex(encoded)
        require(pc not in rows and pc % 2 == 0 and len(raw) >= 2 and len(raw) % 2 == 0,
                f"Invalid/duplicate source instruction at {hx(pc)}")
        require(ORIGIN <= pc < pc + len(raw) <= END, "Instruction outside reference image")
        rows[pc] = {"mnemonic": mnemonic.upper(), "operands": operands.strip(),
                    "bytes": raw.hex(), "length": len(raw), "opcode": int.from_bytes(raw[:2], "big")}
    layout = [[pc, row["mnemonic"], row["bytes"]] for pc, row in sorted(rows.items())]
    digest = sha(json.dumps(layout, separators=(",", ":")).encode())
    require(digest == LAYOUT_SHA256, "Source instruction layout differs from the pinned reconstruction")
    require(len(rows) == 10020 and sum(row["length"] for row in rows.values()) == 40378,
            "Source instruction count/byte extent differs")

    index = json.loads(index_path.read_text())
    boundary = json.loads(boundary_path.read_text())
    require(boundary["provenance"]["instruction_layout_sha256"] == digest,
            "Boundary manifest layout differs")
    require(boundary["provenance"]["image_sha256"] == REFERENCE_SHA256,
            "Boundary manifest reference differs")
    require(index["summary"]["instruction_lines"] == len(rows), "Source index population differs")
    labels = {item["address"]: item for item in index["symbols"] if item["instruction"]}
    for pc in labels:
        require(pc in rows, "Named instruction is absent from the listing")
    calls = defaultdict(list)
    call_addresses = set()
    for call in index["calls"]:
        pc = call["address"]
        require(pc in rows and rows[pc]["bytes"] == call["bytes"], "Call index encoding differs")
        require(pc not in call_addresses, "Duplicate indexed call instruction")
        call_addresses.add(pc)
        require(call["target"] == direct_call_target(pc, bytes.fromhex(rows[pc]["bytes"])),
                "Indexed call target differs from the encoded instruction")
        if call["target"] is not None:
            require(call["target"] in rows and call["target"] in labels,
                    "Direct call target lacks a decoded named entry")
            calls[call["target"]].append(pc)
    require(call_addresses == {pc for pc, row in rows.items() if row["mnemonic"].split(".")[0] in ("JSR", "BSR")},
            "Call index does not cover the exact decoded call population")
    require(len(calls) == 229 and sum(map(len, calls.values())) == 634,
            "Direct call target population differs")
    require(rows[0x180A]["bytes"] == "4eb90002475c", "Retail startup call differs")
    for target in (0x180C, 0x180E):
        require(target not in rows, "Uploaded NOP interior unexpectedly became a retail instruction")
    for site in index["computed_dispatches"]:
        require(site["runtime_address"] in rows and
                bytes(site["instruction_bytes"]) == bytes.fromhex(rows[site["runtime_address"]]["bytes"]),
                "Computed dispatch site encoding differs")
        require(len(site["target_addresses"]) == len(site["target_labels"]), "Computed target/label populations differ")
        for pc, name in zip(site["target_addresses"], site["target_labels"]):
            require(pc in rows and pc in labels and labels[pc]["name"] == name,
                    "Computed candidate does not match a named decoded entry")

    spans = []
    for pc, row in sorted(rows.items()):
        if spans and spans[-1]["end"] == pc:
            spans[-1]["end"] = pc + row["length"]
            spans[-1]["addresses"].append(pc)
        else:
            spans.append({"start": pc, "end": pc + row["length"], "addresses": [pc]})
    require(len(spans) == 98, "Decoded contiguous-span count differs")
    require([(s["start"], s["end"], len(s["addresses"])) for s in spans] ==
            [(s["start"], s["end"], s["instruction_count"]) for s in boundary["code_spans"]],
            "Decoded spans differ from boundary manifest")
    symbol_layout = [[pc, item["name"], item["annotation_file"]] for pc, item in sorted(labels.items())]
    return {"instructions": rows, "labels": labels, "calls": dict(calls), "spans": spans,
            "computed": index["computed_dispatches"], "layout_sha256": digest,
            "instruction_symbols_sha256": sha(json.dumps(symbol_layout, separators=(",", ":")).encode())}


def name_at(static, pc):
    item = static["labels"].get(pc)
    return item["name"] if item else None


def navigation_anchor(static, pc):
    # This is navigation context, never an inferred enclosing function.
    addresses = sorted(static["labels"])
    index = bisect_right(addresses, pc) - 1
    if index < 0:
        return None
    address = addresses[index]
    return {"address": hx(address), "label": name_at(static, address),
            "distance_bytes": pc - address,
            "meaning": "Nearest preceding named instruction; no routine ownership inferred"}


def raw_coverage(folder):
    path = folder / "coverage.json"
    data = json.loads(path.read_text())
    require(data.get("schema") == RAW_SCHEMA, f"{folder.name}: unexpected coverage schema")
    require(data.get("complete") is True, f"{folder.name}: incomplete coverage")
    require(isinstance(data.get("fixture"), bool), f"{folder.name}: missing fixture distinction")
    require(number(data["image_begin"]) == ORIGIN and number(data["image_end"]) == END,
            f"{folder.name}: coverage interval differs")
    require(number(data["cpu_address_mask"]) == 0xFFFFFF,
            f"{folder.name}: unexpected CPU address mask")
    counter_names = ("total_dispatches", "in_image_dispatches", "out_of_image_dispatches",
                     "odd_pc_dispatches", "upper_alias_dispatches", "unique_image_pcs")
    for key in counter_names:
        require(type(data[key]) is int and 0 <= data[key] <= 0xFFFFFFFFFFFFFFFF,
                f"{folder.name}: invalid counter {key}")
    require(data["total_dispatches"] == data["in_image_dispatches"] + data["out_of_image_dispatches"] + data["odd_pc_dispatches"],
            f"{folder.name}: total dispatch partition differs")
    require(data["upper_alias_dispatches"] <= data["total_dispatches"],
            f"{folder.name}: alias counter exceeds dispatches")
    require(type(data["initial_frame"]) is int and data["initial_frame"] >= 0 and
            type(data["final_frame"]) is int and data["final_frame"] >= 0 and
            type(data["frames_executed"]) is int and data["frames_executed"] >= 0 and
            data["final_frame"] == data["initial_frame"] + data["frames_executed"],
            f"{folder.name}: frame interval differs")
    entries, previous = {}, -1
    for entry in data["entries"]:
        pc, count = number(entry["pc"]), entry["count"]
        require(ORIGIN <= pc < END and pc % 2 == 0 and pc > previous,
                f"{folder.name}: entries must be unique ordered even image PCs")
        require(type(count) is int and 0 < count <= 0xFFFFFFFFFFFFFFFF,
                f"{folder.name}: invalid count at {hx(pc)}")
        first, last = number(entry["first_opcode"]), number(entry["last_opcode"])
        require(0 <= first <= 0xFFFF and 0 <= last <= 0xFFFF,
                f"{folder.name}: invalid opcode word")
        varied = entry["opcode_varied"]
        require(type(varied) is bool and (varied or first == last),
                f"{folder.name}: inconsistent opcode variation flag")
        require(not varied or count > 1, f"{folder.name}: one dispatch cannot vary its opcode")
        alias = entry["upper_alias_dispatches"]
        require(type(alias) is int and 0 <= alias <= count,
                f"{folder.name}: invalid per-PC alias count")
        entries[pc] = {"pc": hx(pc), "count": count, "upper_alias_dispatches": alias,
                       "first_opcode": hx(first, 4), "last_opcode": hx(last, 4), "opcode_varied": varied}
        previous = pc
    require(sum(e["count"] for e in entries.values()) == data["in_image_dispatches"],
            f"{folder.name}: in-image entry count differs")
    require(len(entries) == data["unique_image_pcs"], f"{folder.name}: unique-PC count differs")
    require(sum(e["upper_alias_dispatches"] for e in entries.values()) <= data["upper_alias_dispatches"],
            f"{folder.name}: in-image alias count exceeds total")

    trace_path = folder / "trace.jsonl"
    require(trace_path.is_file(), f"{folder.name}: missing normal capture")
    trace = read_jsonl(trace_path)
    require(trace[0].get("event") == "start" and trace[0]["frame"] == data["initial_frame"],
            f"{folder.name}: initial coverage/trace frame differs")
    require(trace[0].get("dispatch_logging") is True, f"{folder.name}: dispatch logging not enabled")
    files = {"coverage.json": file_info(path), "trace.jsonl": file_info(trace_path)}
    summary = None
    if data["fixture"]:
        require(trace[-1].get("event") == "fixture_complete" and trace[-1].get("game_continuation") is False,
                f"{folder.name}: fixture completion missing")
        require(set(entries) == {0x20000} and entries[0x20000]["count"] == 6 and
                entries[0x20000]["first_opcode"] == "0x1010" and
                entries[0x20000]["last_opcode"] == "0x5210" and entries[0x20000]["opcode_varied"] and
                data["total_dispatches"] == 6 and data["out_of_image_dispatches"] == 0 and data["odd_pc_dispatches"] == 0,
                f"{folder.name}: isolated dispatch control differs from six known instructions")
    else:
        summary_path = folder / "summary.json"
        require(summary_path.is_file(), f"{folder.name}: missing run summary")
        summary = json.loads(summary_path.read_text())
        require(trace[-1] == summary and summary.get("event") == "summary",
                f"{folder.name}: incomplete normal capture")
        require(summary["frames_executed"] == data["frames_executed"],
                f"{folder.name}: coverage/run frame count differs")
        require(summary["finish_reason"] in ("frame_limit", "breakpoint"),
                f"{folder.name}: run ended at a safety limit")
        files["summary.json"] = file_info(summary_path)
    return {"data": data, "entries": entries, "files": files, "summary": summary}


def classify_entries(static, entries):
    instructions = static["instructions"]
    addresses = sorted(instructions)
    visited, stable, endpoint = set(), set(), set()
    variants, changed, unexpected = [], [], []
    categories = Counter()
    for pc, entry in entries.items():
        first, last = number(entry["first_opcode"]), number(entry["last_opcode"])
        is_variant = pc in VARIANT_NOPS and first == last == 0x4E71 and not entry["opcode_varied"]
        if pc in instructions:
            visited.add(pc)
            reference = instructions[pc]["opcode"]
            if first == reference or last == reference:
                endpoint.add(pc)
            if first == last == reference and not entry["opcode_varied"]:
                stable.add(pc)
                categories["stable_reference_first_opcode"] += 1
            elif is_variant:
                categories["known_uploaded_variant_at_listing_start"] += 1
                variants.append({**entry, "reference_instruction_start": hx(0x180A),
                                 "reference_bytes": "4eb90002475c", "role": "First NOP replaces the retail JSR"})
            else:
                categories["changed_or_mixed_first_opcode_at_listing_start"] += 1
                changed.append({**entry, "reference_opcode": hx(reference, 4),
                                "reference_bytes": instructions[pc]["bytes"], "label": name_at(static, pc),
                                "reference_opcode_seen_at_recorded_endpoint": pc in endpoint})
        elif is_variant:
            categories["known_uploaded_variant_only_start"] += 1
            variants.append({**entry, "reference_instruction_start": hx(0x180A),
                             "reference_bytes": "4eb90002475c", "role": "NOP begins inside the replaced retail JSR"})
        else:
            categories["unexpected_in_image_start"] += 1
            at = bisect_right(addresses, pc) - 1
            containing = addresses[at] if at >= 0 else None
            inside = containing is not None and pc < containing + instructions[containing]["length"]
            unexpected.append({**entry, "location_kind": "inside_reference_instruction" if inside else "outside_decoded_instruction_bytes",
                               "containing_reference_instruction": hx(containing) if inside else None,
                               "navigation_anchor": navigation_anchor(static, pc)})
    return {"visited": visited, "stable": stable, "endpoint": endpoint,
            "variants": variants, "changed": changed, "unexpected": unexpected,
            "categories": dict(sorted(categories.items()))}


def unvisited_ranges(static, visited):
    ranges = []
    for pc, row in sorted(static["instructions"].items()):
        if pc in visited:
            continue
        if ranges and ranges[-1]["end"] == pc:
            ranges[-1]["end"] = pc + row["length"]
            ranges[-1]["instruction_count"] += 1
            ranges[-1]["last_instruction"] = pc
        else:
            ranges.append({"start": pc, "end": pc + row["length"],
                           "last_instruction": pc, "instruction_count": 1})
    for item in ranges:
        start, end, last = item["start"], item["end"], item["last_instruction"]
        item.update(start=hx(start), end=hx(end), last_instruction=hx(last), byte_length=end-start,
                    first_label=name_at(static, start), navigation_anchor=navigation_anchor(static, start))
    return ranges


def coverage_counts(static, seen, stable, endpoint):
    instructions, calls = static["instructions"], static["calls"]
    return {"visited_listing_start_addresses": len(seen), "unvisited_listing_start_addresses": len(instructions)-len(seen),
            "address_coverage_percent": round(100 * len(seen) / len(instructions), 6),
            "reference_instruction_bytes_at_visited_starts": sum(instructions[p]["length"] for p in seen),
            "stable_reference_first_opcode_addresses": len(stable),
            "reference_first_opcode_seen_at_recorded_endpoint_addresses": len(endpoint),
            "visited_direct_call_target_addresses": len(set(calls) & seen),
            "unvisited_direct_call_target_addresses": len(set(calls)-seen)}


def analyze(evidence, source, index, boundaries, baseline_arg=None, order_arg=None):
    static = static_listing(source, index, boundaries)
    require(evidence.is_dir(), f"Missing evidence directory: {evidence}")
    raw_runs, ignored = {}, []
    for folder in sorted(evidence.iterdir()):
        if not folder.is_dir():
            continue
        if not (folder / "coverage.json").is_file():
            ignored.append(folder.name)
            continue
        raw_runs[folder.name] = raw_coverage(folder)
    require(bool(raw_runs), "No complete coverage captures found")
    gameplay = {n: r for n, r in raw_runs.items() if not r["data"]["fixture"]}
    plan_path = evidence / "plan.json"
    plan = json.loads(plan_path.read_text()) if plan_path.is_file() else {}
    baseline = baseline_arg if baseline_arg is not None else plan.get("baseline_runs", sorted(gameplay))
    order = order_arg if order_arg is not None else plan.get("run_order", sorted(gameplay))
    require(isinstance(baseline, list) and all(isinstance(n, str) for n in baseline), "baseline_runs must be a name list")
    require(isinstance(order, list) and all(isinstance(n, str) for n in order), "run_order must be a name list")
    require(len(set(baseline)) == len(baseline) and set(baseline) <= set(gameplay), "Unknown, duplicate or fixture baseline run")
    require(len(set(order)) == len(order) and set(gameplay) <= set(order) <= set(raw_runs),
            "run_order must include every gameplay run exactly once; fixture names are optional")
    order = [name for name in order if name in gameplay]
    classes = {name: classify_entries(static, run["entries"]) for name, run in gameplay.items()}
    base_seen = set().union(*(classes[n]["visited"] for n in baseline)) if baseline else set()
    base_stable = set().union(*(classes[n]["stable"] for n in baseline)) if baseline else set()
    base_endpoint = set().union(*(classes[n]["endpoint"] for n in baseline)) if baseline else set()
    seen = set().union(*(c["visited"] for c in classes.values())) if classes else set()
    stable = set().union(*(c["stable"] for c in classes.values())) if classes else set()
    endpoint = set().union(*(c["endpoint"] for c in classes.values())) if classes else set()
    prefix, per_run = set(), []
    for name in order:
        raw, category = gameplay[name], classes[name]
        data = raw["data"]
        new = category["visited"] - prefix
        baseline_new = category["visited"] - base_seen
        prefix |= category["visited"]
        per_run.append({"run": name, "group": "baseline" if name in baseline else "targeted",
                        "files": raw["files"], "fixture": False,
                        "frames_executed": data["frames_executed"],
                        "dispatch_counts": {k: data[k] for k in ("total_dispatches", "in_image_dispatches", "out_of_image_dispatches", "odd_pc_dispatches", "upper_alias_dispatches", "unique_image_pcs")},
                        "coverage": coverage_counts(static, category["visited"], category["stable"], category["endpoint"]),
                        "address_categories": category["categories"],
                        "new_listing_starts_in_declared_order": [hx(p) for p in sorted(new)],
                        "additional_listing_starts_beyond_baseline": [hx(p) for p in sorted(baseline_new)],
                        "known_uploaded_variant_records": category["variants"],
                        "changed_or_mixed_opcode_records": category["changed"],
                        "unexpected_in_image_start_records": category["unexpected"],
                        "validation": {"passed": True}})
    all_counts = Counter()
    entry_runs = defaultdict(list)
    stable_runs = defaultdict(list)
    endpoint_runs = defaultdict(list)
    for name in order:
        for pc in classes[name]["visited"]:
            all_counts[pc] += gameplay[name]["entries"][pc]["count"]
            entry_runs[pc].append(name)
        for pc in classes[name]["stable"]:
            stable_runs[pc].append(name)
        for pc in classes[name]["endpoint"]:
            endpoint_runs[pc].append(name)
    listing = []
    for pc, ins in sorted(static["instructions"].items()):
        listing.append({"address": hx(pc), "label": name_at(static, pc), "mnemonic": ins["mnemonic"],
                        "reference_opcode": hx(ins["opcode"], 4), "reference_byte_length": ins["length"],
                        "dispatch_count_at_address": all_counts[pc], "visited_in_runs": entry_runs[pc],
                        "stable_reference_first_opcode_runs": stable_runs[pc],
                        "reference_first_opcode_endpoint_runs": endpoint_runs[pc]})
    targets = []
    annotation_groups = defaultdict(lambda: {"static_targets": 0, "visited_targets": 0, "unvisited_targets": []})
    for pc, call_sites in sorted(static["calls"].items()):
        label = static["labels"][pc]
        record = {"address": hx(pc), "label": label["name"], "annotation_file": label["annotation_file"],
                  "static_call_sites": [hx(p) for p in call_sites], "dispatch_count_at_entry": all_counts[pc],
                  "visited_in_runs": entry_runs[pc], "stable_reference_first_opcode_runs": stable_runs[pc]}
        targets.append(record)
        group = annotation_groups[label["annotation_file"]]
        group["static_targets"] += 1
        group["visited_targets"] += int(pc in seen)
        if pc not in seen:
            group["unvisited_targets"].append({"address": hx(pc), "label": label["name"]})
    spans = [{"start": hx(s["start"]), "end": hx(s["end"]), "instruction_count": len(s["addresses"]),
              "visited_start_addresses": len(set(s["addresses"]) & seen),
              "stable_reference_first_opcode_addresses": len(set(s["addresses"]) & stable)} for s in static["spans"]]
    computed = []
    for site in static["computed"]:
        pc = site["runtime_address"]
        computed.append({"site": hx(pc), "instruction": site["instruction"], "table": site["table_label"],
                         "site_dispatch_count": all_counts[pc],
                         "candidate_entry_observations": [{"address": hx(t), "label": name,
                                                           "dispatch_count_at_entry": all_counts[t], "visited_in_runs": entry_runs[t]}
                                                          for t, name in zip(site["target_addresses"], site["target_labels"])],
                         "limit": "Entry visits do not prove an edge from this computed site"})
    fixtures = [{"run": name, "files": raw["files"], "fixture": True, "gameplay_evidence": False,
                 "total_dispatches": raw["data"]["total_dispatches"],
                 "unique_image_pcs": raw["data"]["unique_image_pcs"],
                 "entries": list(raw["entries"].values()), "validation": {"passed": True, "known_instruction_dispatches": 6}}
                for name, raw in sorted(raw_runs.items()) if raw["data"]["fixture"]]
    totals = {k: sum(raw["data"][k] for raw in gameplay.values()) for k in
              ("total_dispatches", "in_image_dispatches", "out_of_image_dispatches", "odd_pc_dispatches", "upper_alias_dispatches", "frames_executed")}
    totals.update(coverage_counts(static, seen, stable, endpoint))
    totals.update(gameplay_runs=len(gameplay), unique_runtime_image_pcs=len(set().union(*(set(r["entries"]) for r in gameplay.values()))) if gameplay else 0,
                  unique_unexpected_in_image_starts=len({e["pc"] for c in classes.values() for e in c["unexpected"]}),
                  unique_changed_or_mixed_listing_starts=len({e["pc"] for c in classes.values() for e in c["changed"]}))
    return {
        "schema": REPORT_SCHEMA,
        "scope": "Actual instruction dispatch addresses in the reconstructed image; finite measured runs, not branch or whole-program proof",
        "reference": {"image_begin": hx(ORIGIN), "image_end": hx(END), "image_bytes": END-ORIGIN,
                      "image_sha256": REFERENCE_SHA256, "instruction_layout_sha256": static["layout_sha256"],
                      "named_instruction_symbols_sha256": static["instruction_symbols_sha256"],
                      "decoded_instruction_starts": len(static["instructions"]), "instruction_bytes": 40378,
                      "direct_call_target_addresses": len(static["calls"]), "contiguous_code_spans": len(spans)},
        "uploaded_variant": {"start": hx(0x180A), "end": hx(0x1810), "reference_bytes": "4eb90002475c",
                             "uploaded_bytes": "4e714e714e71", "meaning": "Three NOPs replace JSR CheckStartupDiskSignature",
                             "limit": "A dispatch at180A under the NOP variant does not execute the retail JSR"},
        "analysis_configuration": {"baseline_runs": baseline, "run_order": order,
                                   "order_meaning": "Declared report accumulation order; checkpoint branches are not a single execution",
                                   "plan_file": file_info(plan_path) if plan_path.is_file() else None},
        "totals": totals,
        "baseline": {**coverage_counts(static, base_seen, base_stable, base_endpoint),
                     "run_count": len(baseline)},
        "targeted_gain": {"additional_listing_start_addresses": len(seen-base_seen),
                          "additional_stable_reference_first_opcode_addresses": len(stable-base_stable),
                          "additional_direct_call_target_addresses": len((seen-base_seen) & set(static["calls"])),
                          "listing_start_addresses": [hx(p) for p in sorted(seen-base_seen)]},
        "runs": per_run, "isolated_fixtures": fixtures, "directories_without_coverage": ignored,
        "direct_call_targets": targets,
        "unvisited_direct_call_targets": [item for item in targets if not item["visited_in_runs"]],
        "direct_call_target_annotation_groups": dict(sorted(annotation_groups.items())),
        "unvisited_contiguous_instruction_runs": unvisited_ranges(static, seen),
        "contiguous_code_span_coverage": spans, "computed_site_and_candidate_entry_coverage": computed,
        "listing_address_coverage": listing,
        "limitations": [
            "A counter records an instruction beginning dispatch, including instructions that fault; it does not prove successful completion.",
            "Only the executed first opcode word is retained. Extension-word changes, effective operands, and branch outcomes are not established.",
            "First/last opcode and a variation flag do not preserve every intermediate opcode or per-opcode counts.",
            "Listing-address coverage includes a location reached under changed code; stable/reference opcode observations are reported separately.",
            "A visited direct-call target address may be reached by another transfer. No dynamic call edge or routine extent is inferred.",
            "Computed candidate entry visits do not identify which indirect site selected the target.",
            "Unvisited code in finite checkpoint-based replays is not proof of dead or unreachable code.",
            "Opcode-looking bytes outside the static listing are not promoted to recovered routines solely from a dispatch count.",
            "Synthetic fixture dispatches are excluded from every gameplay union and gain.",
            "Outside-image and odd-PC dispatches are counters, not per-address coverage inventories.",
        ],
        "validation": {"passed": True},
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--evidence-dir", type=Path, default=PROJECT / "runtime/coverage-evidence")
    parser.add_argument("--source", type=Path, default=PROJECT / "source/ikplus.asm")
    parser.add_argument("--index", type=Path, default=PROJECT / "docs/source-index.json")
    parser.add_argument("--boundaries", type=Path, default=PROJECT / "docs/code-boundaries.json")
    parser.add_argument("--output", type=Path, default=PROJECT / "docs/instruction-coverage.json")
    parser.add_argument("--baseline", nargs="+", help="Gameplay run names forming the comparison baseline")
    parser.add_argument("--run-order", nargs="+", help="Explicit accumulation order of all gameplay runs")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args(argv)
    try:
        result = analyze(args.evidence_dir, args.source, args.index, args.boundaries, args.baseline, args.run_order)
        output = json.dumps(result, indent=2, sort_keys=True) + "\n"
        if args.check:
            require(args.output.is_file() and args.output.read_text() == output,
                    "Stored coverage report differs from recomputed evidence")
        else:
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_text(output)
        totals = result["totals"]
        print(f"{'Checked' if args.check else 'Wrote'} {args.output}: {totals['gameplay_runs']} gameplay runs; "
              f"{totals['visited_listing_start_addresses']}/10020 listing start addresses; "
              f"{totals['visited_direct_call_target_addresses']}/229 direct-call target entries")
    except (ValueError, KeyError, OSError, TypeError) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
