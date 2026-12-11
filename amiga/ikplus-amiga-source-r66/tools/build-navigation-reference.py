#!/usr/bin/env python3
"""Build the R66 navigation and final-reference documents.

The machine-readable authority is docs/navigation-reference.json.  This tool
resolves maintained labels against docs/source-index.json, records exact source
line numbers, incorporates the R61 static-table catalog and writes the reader
indexes without changing the assembly program.
"""
from __future__ import annotations

import argparse
from collections import OrderedDict
import csv
import io
import json
from pathlib import Path
import re
import sys
from typing import Iterable

ROOT = Path(__file__).resolve().parents[1]
SCHEMA = "ikplus-r66-navigation-reference-v1"
GENERATED = (
    "reference-guide.md",
    "glossary.md",
    "subsystem-map.md",
    "data-layout-index.md",
    "reading-routes.md",
    "landmark-index.tsv",
)
LABEL = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*):\s*$")
EQUATE = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)\s+EQU\s+[^;]+", re.I)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def address(value: int) -> str:
    return f"${value:06X}" if value <= 0xFFFFFF else f"${value:08X}"


def markdown_link(document: str) -> str:
    if document == "README.md" or document == "README-SOURCE-BUNDLE.txt":
        return "../" + document
    if document.startswith("docs/"):
        return document[5:]
    if document.startswith(("source/", "tools/", "tests/", "disassembly/")):
        return "../" + document
    return document


def document_path(root: Path, document: str) -> Path:
    if document == "README.md" or document == "README-SOURCE-BUNDLE.txt":
        return root / document
    if document.startswith("docs/"):
        return root / document
    if document.startswith(("source/", "tools/", "tests/", "disassembly/")):
        return root / document
    return root / "docs" / document


def source_lines(source: str) -> dict[str, int]:
    result: dict[str, int] = {}
    for number, line in enumerate(source.splitlines(), 1):
        match = LABEL.fullmatch(line) or EQUATE.match(line)
        if match:
            name = match[1]
            require(name not in result, f"Duplicate source definition for {name}")
            result[name] = number
    return result


def ordered_groups(items: Iterable[dict], key: str) -> OrderedDict[str, list[dict]]:
    groups: OrderedDict[str, list[dict]] = OrderedDict()
    for item in items:
        groups.setdefault(item[key], []).append(item)
    return groups


def validate(root: Path) -> dict:
    docs = root / "docs"
    manifest = json.loads((docs / "navigation-reference.json").read_text())
    require(manifest.get("schema") == SCHEMA, "Unexpected navigation schema")
    require(manifest.get("revision") == "R66", "Unexpected navigation revision")
    require(tuple(manifest.get("generated_files", [])) == GENERATED,
            "Generated-file inventory differs")

    index = json.loads((docs / "source-index.json").read_text())
    symbols = {entry["name"]: entry for entry in index["symbols"]}
    lines = source_lines((root / "source/ikplus.asm").read_text())
    static_catalog = json.loads((docs / "static-table-catalog.json").read_text())

    systems = manifest["subsystems"]
    require(len(systems) == manifest["summary"]["subsystems"],
            "Subsystem count differs")
    system_ids = [item["id"] for item in systems]
    require(len(system_ids) == len(set(system_ids)), "Duplicate subsystem ID")
    landmark_rows = []
    landmark_labels = set()
    for system in systems:
        require(re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", system["id"]) is not None,
                f"Invalid subsystem ID {system['id']}")
        require(system["title"] and system["summary"] and system["visible"],
                f"Incomplete subsystem {system['id']}")
        require(system["guides"], f"Subsystem has no guide: {system['id']}")
        for guide in system["guides"]:
            require((docs / guide).is_file(), f"Missing subsystem guide {guide}")
        roles = set()
        for item in system["landmarks"]:
            role, label = item["role"], item["label"]
            require(role not in roles, f"Duplicate role in {system['id']}: {role}")
            roles.add(role)
            require(label in symbols, f"Unknown landmark label {label}")
            require(label in lines, f"Landmark has no source definition line: {label}")
            landmark_labels.add(label)
            symbol = symbols[label]
            landmark_rows.append({
                "subsystem_id": system["id"],
                "subsystem_title": system["title"],
                "role": role,
                "label": label,
                "address": symbol["address"],
                "source_line": lines[label],
                "listing_kind": "instruction" if symbol["instruction"] else "data/address",
                "primary_guide": system["guides"][0],
            })

    glossary = manifest["glossary"]
    require(len(glossary) == manifest["summary"]["glossary_terms"],
            "Glossary count differs")
    terms = [item["term"].casefold() for item in glossary]
    require(len(terms) == len(set(terms)), "Duplicate glossary term")
    for entry in glossary:
        require(all(isinstance(entry[field], str) and entry[field].strip()
                    for field in ("group", "term", "definition", "contrast")),
                f"Incomplete glossary entry {entry.get('term')}")

    layouts = manifest["curated_layouts"]
    require(len(layouts) == manifest["summary"]["curated_layouts"],
            "Curated layout count differs")
    layout_ids = [item["id"] for item in layouts]
    require(len(layout_ids) == len(set(layout_ids)), "Duplicate layout ID")
    for item in layouts:
        start, end = item["start"], item["end_exclusive"]
        require(type(start) is int and type(end) is int and start < end,
                f"Invalid layout range {item['id']}")
        if item.get("label"):
            require(item["label"] in symbols, f"Unknown layout label {item['label']}")
            require(symbols[item["label"]]["address"] == start,
                    f"Layout label address differs: {item['label']}")
        for guide in item["guides"]:
            require(document_path(root, guide).is_file(), f"Missing layout guide {guide}")
    image = next(item for item in layouts if item["id"] == "unpacked-image")
    baseline = json.loads((docs / "editorial-baseline.json").read_text())
    require(image["start"] == 0x600 and
            image["end_exclusive"] - image["start"] == baseline["assembled_bytes"],
            "Image-container range differs from baseline")

    representations = manifest["representations"]
    require(len(representations) == manifest["summary"]["representations"],
            "Representation count differs")
    rep_names = [item["name"].casefold() for item in representations]
    require(len(rep_names) == len(set(rep_names)), "Duplicate representation")
    for item in representations:
        require((docs / item["guide"]).is_file(),
                f"Missing representation guide {item['guide']}")

    routes = manifest["routes"]
    require(len(routes) == manifest["summary"]["reading_routes"],
            "Reading-route count differs")
    route_ids = [item["id"] for item in routes]
    require(len(route_ids) == len(set(route_ids)), "Duplicate reading-route ID")
    generated = set(GENERATED)
    for route in routes:
        require(route["steps"], f"Route has no steps: {route['id']}")
        for step in route["steps"]:
            path = document_path(root, step["document"])
            require(path.is_file() or step["document"] in generated,
                    f"Missing route document {step['document']}")
        for label in route["landmarks"]:
            require(label in symbols and label in lines,
                    f"Unknown route landmark {label}")

    require(static_catalog.get("schema") == "ikplus-static-table-catalog-v1",
            "Unexpected static-table catalog schema")
    require(len(static_catalog["entries"]) == 31,
            "Static-table catalog population changed")
    for item in static_catalog["entries"]:
        require(item["label"] in symbols, f"Unknown static-table label {item['label']}")
        require(symbols[item["label"]]["address"] == item["address"],
                f"Static-table label address differs: {item['label']}")
        require(item["end_exclusive"] - item["address"] == item["byte_count"],
                f"Static-table byte count differs: {item['id']}")
        require(document_path(root, item["details"]).is_file(),
                f"Missing static-table detail file {item['details']}")

    summary = {
        "status": "PASS",
        "schema": SCHEMA,
        "subsystems": len(systems),
        "landmark_rows": len(landmark_rows),
        "distinct_landmarks": len(landmark_labels),
        "glossary_terms": len(glossary),
        "curated_layouts": len(layouts),
        "static_table_layouts": len(static_catalog["entries"]),
        "physical_layout_rows": len(layouts) + len(static_catalog["entries"]),
        "representations": len(representations),
        "reading_routes": len(routes),
        "source_symbols": index["summary"]["semantic_labels"],
        "direct_call_targets": index["summary"]["direct_call_targets"],
        "computed_transfers": index["summary"]["audited_computed_transfers"],
    }
    return {
        "manifest": manifest,
        "index": index,
        "symbols": symbols,
        "source_lines": lines,
        "static_catalog": static_catalog,
        "landmark_rows": landmark_rows,
        "summary": summary,
    }


def render_reference(data: dict) -> str:
    m, s = data["manifest"], data["summary"]
    out = [
        "# Final reference and navigation guide", "",
        "This page is the main lookup point for the annotated source edition. It",
        "connects the logical subsystem guides to exact source labels, physical data",
        "ranges and the separate evidence boundary. The assembly remains in original",
        "address order; these indexes do not move or reinterpret its bytes.", "",
        "## Choose the kind of lookup", "",
        "| Need | Use |",
        "| --- | --- |",
        "| A term or a distinction | [Glossary](glossary.md) |",
        "| A program subsystem | [Subsystem map](subsystem-map.md) |",
        "| A memory range or representation | [Data-layout index](data-layout-index.md) |",
        "| A guided path through several chapters | [Reading routes](reading-routes.md) |",
        "| Exact labels, addresses and source lines | [Landmark index](landmark-index.tsv) |",
        "| Every maintained runtime-address name | [Symbol index](symbol-index.tsv) |",
        "| Calls, jumps and computed dispatch | [Control-flow index](control-flow-index.md) |",
        "| Stored table counts and marker rules | [Static table catalog](static-tables-and-assets.md) |",
        "", "## Evidence legend", "",
        "The documentation uses five different strengths of statement:", "",
        "1. **Exact storage:** bytes, addresses, instruction encodings, table sizes and",
        "   symbol values reproduced by the source edition.",
        "2. **Code-established behavior:** reads, writes, selector arithmetic and control",
        "   flow demonstrated by the maintained listing.",
        "3. **Perceptual interpretation:** a listening-based description of extracted",
        "   audio, explicitly not an original filename or code-established identity.",
        "4. **Observed runtime behavior:** effects recorded by retained emulator",
        "   experiments in the separate R35 evidence baseline.",
        "5. **Unresolved:** an address, access width or producer is known, but a narrower",
        "   gameplay purpose is not established.", "",
        "A reconstructed label is a navigation aid. It is not proof of the original",
        "author's name or intent, and a labelled instruction is not automatically an",
        "independent callable routine.", "",
        "## Reference size", "",
        f"- {s['subsystems']} subsystem entries",
        f"- {s['landmark_rows']} subsystem landmark rows covering {s['distinct_landmarks']} distinct labels",
        f"- {s['glossary_terms']} glossary terms",
        f"- {s['physical_layout_rows']} physical layout rows, including {s['static_table_layouts']} static-table entries",
        f"- {s['representations']} representation summaries",
        f"- {s['reading_routes']} recommended reading routes",
        f"- {s['source_symbols']} maintained runtime-address names in the full symbol index",
        "", "## Subsystem summary", "",
        "| Subsystem | Player-visible result | Primary guide | First landmark |",
        "| --- | --- | --- | --- |",
    ]
    symbols = data["symbols"]
    for system in m["subsystems"]:
        first = system["landmarks"][0]["label"]
        out.append(
            f"| [{system['title']}](subsystem-map.md#{system['id']}) | {system['visible']} | "
            f"[{system['guides'][0]}]({system['guides'][0]}) | "
            f"`{first}` at `{address(symbols[first]['address'])}` |"
        )
    out.extend([
        "", "## Machine-readable companions", "",
        "[navigation-reference.json](navigation-reference.json) is the maintained",
        "authority for the glossary, subsystem landmarks, curated layouts and reading",
        "routes. [source-index.json](source-index.json) remains the full symbol and",
        "control-transfer inventory. [static-table-catalog.json](static-table-catalog.json)",
        "remains the authority for the 31 cataloged static table groups.", "",
        "The generated documents are checked against those files, the source listing and",
        "the exact line at which each landmark is defined.", "",
    ])
    return "\n".join(out)


def render_glossary(data: dict) -> str:
    out = [
        "# Glossary", "",
        "These terms describe this reconstructed Amiga program. Several ordinary words",
        "have narrower meanings here, so the contrast line is part of each definition.", "",
    ]
    for group, entries in ordered_groups(data["manifest"]["glossary"], "group").items():
        out.extend([f"## {group}", ""])
        for entry in entries:
            out.extend([
                f"### {entry['term']}", "",
                entry["definition"], "",
                f"**Keep separate from:** {entry['contrast']}", "",
            ])
    return "\n".join(out)


def render_subsystems(data: dict) -> str:
    m, symbols, lines = data["manifest"], data["symbols"], data["source_lines"]
    out = [
        "# Subsystem map", "",
        "The source is stored in address order, but the game is easier to read as a set",
        "of cooperating foreground, interrupt, drawing and data services. Each entry",
        "below gives a small set of verified landmarks rather than claiming that every",
        "nearby label is a separate subroutine.", "",
        "## Overview", "",
        "| Subsystem | Main responsibility | Primary guide |",
        "| --- | --- | --- |",
    ]
    for system in m["subsystems"]:
        out.append(f"| [{system['title']}](#{system['id']}) | {system['summary']} | "
                   f"[{system['guides'][0]}]({system['guides'][0]}) |")
    out.append("")
    for system in m["subsystems"]:
        out.extend([
            f"<a id=\"{system['id']}\"></a>",
            f"## {system['title']}", "",
            system["summary"], "",
            f"**What the player sees:** {system['visible']}", "",
            "**Guides:** " + ", ".join(
                f"[{guide}]({guide})" for guide in system["guides"]
            ) + ".", "",
            "| Role | Label | Address | Source line |",
            "| --- | --- | ---: | ---: |",
        ])
        for item in system["landmarks"]:
            label = item["label"]
            out.append(f"| {item['role']} | `{label}` | `{address(symbols[label]['address'])}` | "
                       f"{lines[label]} |")
        out.append("")
    return "\n".join(out)


def render_layouts(data: dict) -> str:
    m, catalog = data["manifest"], data["static_catalog"]
    out = [
        "# Data-layout index", "",
        "All ranges use runtime addresses and an exclusive end. The byte count is",
        "therefore `end - start`. The complete image begins at `$000600`; its file",
        "offset is `address - $000600`. External contact images and framebuffers lie",
        "outside the 362,496-byte image and are work memory, not extra stored program",
        "bytes.", "",
        "Container ranges can overlap the smaller entries they contain. A physical",
        "allocation name states where the memory is, not whether it is currently the",
        "display, drawing, read or write side.", "",
        "## Mutable, image and external allocations", "",
    ]
    for category, entries in ordered_groups(m["curated_layouts"], "category").items():
        out.extend([
            f"### {category.title()}", "",
            "| Range | Bytes | Label | Stored shape | Meaning |",
            "| --- | ---: | --- | --- | --- |",
        ])
        for item in entries:
            label = f"`{item['label']}`" if item.get("label") else "—"
            out.append(
                f"| `{address(item['start'])}..{address(item['end_exclusive'])}` | "
                f"{item['end_exclusive'] - item['start']:,} | {label} | "
                f"{item['stored_shape']} | {item['meaning']} |"
            )
        out.append("")

    out.extend([
        "## Static tables and stored assets", "",
        "The following rows are generated from the R61",
        "[static-table catalog](static-table-catalog.json). Stored shape and logical",
        "shape are shown separately because a physical slot, pad or trailer is not",
        "automatically a selectable entry.", "",
    ])
    categories = {item["id"]: item["title"] for item in catalog["categories"]}
    for category, entries in ordered_groups(catalog["entries"], "category").items():
        out.extend([
            f"### {categories[category]}", "",
            "| Range | Bytes | Label | Stored / logical shape | Marker or boundary |",
            "| --- | ---: | --- | --- | --- |",
        ])
        for item in entries:
            detail = Path(item["details"]).name
            shape = f"{item['stored_shape']} / {item['logical_shape']}"
            out.append(
                f"| `{address(item['address'])}..{address(item['end_exclusive'])}` | "
                f"{item['byte_count']:,} | [`{item['label']}`]({detail}) | {shape} | "
                f"{item['marker_or_boundary']} |"
            )
        out.append("")

    out.extend([
        "## Representation index", "",
        "| Representation | Physical shape | Main guide |",
        "| --- | --- | --- |",
    ])
    for item in m["representations"]:
        out.append(f"| {item['name']} | {item['shape']} | "
                   f"[{item['guide']}]({item['guide']}) |")
    out.extend([
        "", "For exact runtime-address names use [symbol-index.tsv](symbol-index.tsv).",
        "For source field offsets and strides use",
        "[assembly-constants.md](assembly-constants.md).", "",
    ])
    return "\n".join(out)


def render_routes(data: dict) -> str:
    m, symbols, lines = data["manifest"], data["symbols"], data["source_lines"]
    out = [
        "# Recommended reading routes", "",
        "Each route has a concrete goal and keeps the number of documents small. The",
        "landmarks at the end of a route are exact labels in `source/ikplus.asm`; source",
        "line numbers refer to this release and can change after later editorial work.", "",
    ]
    for route in m["routes"]:
        out.extend([f"## {route['title']}", "", route["goal"], ""])
        for number, step in enumerate(route["steps"], 1):
            out.append(f"{number}. [{step['document']}]({markdown_link(step['document'])}) — "
                       f"{step['reason']}")
        out.extend(["", "**Assembly landmarks**", "", "| Label | Address | Source line |",
                    "| --- | ---: | ---: |"])
        for label in route["landmarks"]:
            out.append(f"| `{label}` | `{address(symbols[label]['address'])}` | {lines[label]} |")
        out.append("")
    return "\n".join(out)


def render_landmark_tsv(data: dict) -> str:
    output = io.StringIO(newline="")
    writer = csv.writer(output, delimiter="\t", lineterminator="\n")
    writer.writerow(["subsystem_id", "subsystem_title", "role", "label", "address",
                     "source_line", "listing_kind", "primary_guide"])
    for item in data["landmark_rows"]:
        writer.writerow([
            item["subsystem_id"], item["subsystem_title"], item["role"], item["label"],
            address(item["address"]), item["source_line"], item["listing_kind"],
            item["primary_guide"],
        ])
    return output.getvalue()


def build_outputs(root: Path) -> tuple[dict, dict[str, str]]:
    data = validate(root)
    outputs = {
        "reference-guide.md": render_reference(data),
        "glossary.md": render_glossary(data),
        "subsystem-map.md": render_subsystems(data),
        "data-layout-index.md": render_layouts(data),
        "reading-routes.md": render_routes(data),
        "landmark-index.tsv": render_landmark_tsv(data).rstrip("\n"),
    }
    return data, {name: text.rstrip() + "\n" for name, text in outputs.items()}


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT)
    parser.add_argument("--check", action="store_true",
                        help="compare generated text with the checked-in files")
    args = parser.parse_args(argv)
    try:
        root = args.root.resolve()
        data, outputs = build_outputs(root)
        for name, text in outputs.items():
            path = root / "docs" / name
            if args.check:
                require(path.is_file(), f"Missing generated file {name}")
                require(path.read_text() == text, f"Generated file differs: {name}")
            else:
                path.write_text(text)
        result = {**data["summary"], "generated_files": len(outputs),
                  "mode": "check" if args.check else "write"}
        print(json.dumps(result, indent=2))
        return 0
    except (ValueError, OSError, KeyError, TypeError, json.JSONDecodeError) as error:
        print("FAIL:", error, file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
