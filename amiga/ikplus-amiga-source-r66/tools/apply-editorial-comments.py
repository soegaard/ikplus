#!/usr/bin/env python3
"""Apply maintained editorial prose without changing assembly/data lines.

The configured annotations own banners and local comments. The editorial plan
also records a few source-only table headings generated for the readable
listing. Move names are applied only to existing source comment rows.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import runpy
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from comment_layout import rewrite_comments

MOVE_HEADER = re.compile(r"^; Move \$([0-9A-Fa-f]{2})(?: - [^:]+)?:", re.MULTILINE)


def move_names() -> dict[int, str]:
    return runpy.run_path(str(ROOT / "tools/format-fighter-tables.py"))["MOVE_NAMES"]


def update_move_headers(text: str) -> str:
    names = move_names()
    seen = []

    def replace(match: re.Match[str]) -> str:
        move = int(match.group(1), 16)
        seen.append(move)
        name = names.get(move)
        return f"; Move ${move:02X}" + (f" - {name}" if name else "") + ":"

    result = MOVE_HEADER.sub(replace, text)
    if len(seen) != 123 or set(seen) != set(range(0x29)):
        raise ValueError(f"Unexpected readable move-header population: {len(seen)}")
    for move, name in names.items():
        if result.count(f"; Move ${move:02X} - {name}:") != 3:
            raise ValueError(f"Named move header population changed: ${move:02X}")
    return result


def update_source_introduction(text: str) -> str:
    introduction = runpy.run_path(str(ROOT / "tools/finish-source.py"))["INTRODUCTION"]
    marker = '\tINCLUDE\t"hardware/custom.i"'
    if marker not in introduction or marker not in text:
        raise ValueError("Missing maintained source introduction marker")
    prose = introduction.split(marker, 1)[0]
    return prose + text[text.index(marker):]


def update_first_image_banner(text: str, replacement: dict) -> str:
    """Replace the $600 banner without consuming generated pre-ORG comments."""
    lines = text.splitlines(keepends=True)
    newline = "\r\n" if "\r\n" in text else "\n"
    label = next((i for i, line in enumerate(lines)
                  if line.rstrip("\r\n") == "RetailImageEntry:"), None)
    if label is None:
        raise ValueError("Missing RetailImageEntry label")
    row = next((i for i in range(label + 1, len(lines)) if ";00600:" in lines[i]), None)
    if row is None:
        raise ValueError("Missing $600 listing row")
    kept = [line for line in lines[label + 1:row]
            if not line.lstrip().startswith(";") and line.strip()]
    if kept:
        raise ValueError("Unexpected statements between RetailImageEntry and $600 row")
    rendered = (["-" * 78, *replacement["banner"], "-" * 78]
                if replacement["banner"] else []) + replacement["comments"]
    inserted = ["; " + line + newline for line in rendered]
    return "".join(lines[:label + 1] + inserted + lines[row:])


def apply(path: Path, source_listing: bool, plan: dict) -> None:
    replacements = {}
    for entry in plan["anchors"]:
        comments = list(entry["comments"])
        if source_listing:
            comments.extend(entry.get("generated_comments", []))
        replacements[entry["address"]] = {
            "banner": list(entry["banner"]),
            "comments": comments,
        }
    text = path.read_text()
    first_image = replacements.pop(0x000600, None) if source_listing else None
    text = rewrite_comments(text, replacements)
    if source_listing:
        text = update_move_headers(update_source_introduction(text))
        if first_image is not None:
            text = update_first_image_banner(text, first_image)
    path.write_text(text)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT)
    args = parser.parse_args()
    root = args.root.resolve()
    plan = json.loads((root / "docs/editorial-comment-plan.json").read_text())
    if plan.get("schema") != "ikplus-r63-editorial-comment-plan-v1":
        raise ValueError("Unsupported editorial comment plan")
    apply(root / "disassembly/ikplus-annotated", False, plan)
    apply(root / "source/ikplus.asm", True, plan)
    print(f"Applied {len(plan['anchors'])} editorial anchors to both listings")


if __name__ == "__main__":
    main()
