#!/usr/bin/env python3
"""Validate the R63 whole-listing prose and comment-layout contract."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from comment_layout import comment_groups
from source_edition import configured_comment_groups

WIDTH = 76
PLAN_SCHEMA = "ikplus-r63-editorial-comment-plan-v1"
STYLE_SCHEMA = "ikplus-r63-editorial-style-v1"
HISTORY_SCHEMA = "ikplus-r63-whole-listing-copyedit-history-v1"
BANNED = {
    "british_color": re.compile(r"\bcolou(?:r|rs|red|ring)\b", re.I),
    "british_center": re.compile(r"\bcentres?\b", re.I),
    "british_zero": re.compile(r"\bzeroes\b", re.I),
    "british_neighbor": re.compile(r"\bneighbour\w*\b", re.I),
    "british_catalog": re.compile(r"\bcatalogued\b", re.I),
    "compact_dimension": re.compile(r"\b\d+[xX]\d+\b"),
    "split_framebuffer": re.compile(r"\b(?:frame|screen) buffers?\b", re.I),
    "draw_buffer": re.compile(r"\bdraw buffers?\b", re.I),
    "bit_plane": re.compile(r"\bbit planes?\b", re.I),
    "long_word": re.compile(r"\blong words?\b", re.I),
    "old_meta_heading": re.compile(
        r"WHAT THE PLAYER SEES(?::| AND HEARS:)|HOW THE DATA IS REPRESENTED:", re.I
    ),
}
TERMINAL = set(".!?)]}'\"")


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def plan_groups(plan: dict) -> dict[int, dict[str, list[str]]]:
    result = {}
    for entry in plan["anchors"]:
        address = entry["address"]
        require(address not in result, f"Duplicate plan address ${address:06X}")
        result[address] = {
            "banner": entry["banner"],
            "comments": entry["comments"],
            "generated_comments": entry.get("generated_comments", []),
        }
    return result


def explanatory_text(groups: dict[int, dict[str, list[str]]]) -> str:
    return "\n".join(
        text
        for entry in groups.values()
        for text in entry["banner"] + entry["comments"]
    )


def intro_lines(root: Path) -> list[str]:
    source = (root / "source/ikplus.asm").read_text()
    marker = '\tINCLUDE\t"hardware/custom.i"'
    require(marker in source, "Missing front-matter/include boundary")
    result = []
    for line in source[: source.index(marker)].splitlines():
        if line.startswith("; "):
            result.append(line[2:])
        elif line == ";":
            result.append("")
    return result


def validate(root: Path) -> dict:
    plan = json.loads((root / "docs/editorial-comment-plan.json").read_text())
    style = json.loads((root / "docs/editorial-style.json").read_text())
    history = json.loads(
        (root / "docs/research-history/whole-listing-copyedit-r62.json").read_text()
    )
    require(plan.get("schema") == PLAN_SCHEMA, "Unexpected comment-plan schema")
    require(style.get("schema") == STYLE_SCHEMA, "Unexpected style schema")
    require(history.get("schema") == HISTORY_SCHEMA, "Unexpected history schema")

    configured = configured_comment_groups(root)
    planned = plan_groups(plan)
    require(set(configured) == set(planned), "Plan does not cover every configured anchor")
    for address, group in configured.items():
        require(group["banner"] == planned[address]["banner"],
                f"Banner mismatch at ${address:06X}")
        require(group["comments"] == planned[address]["comments"],
                f"Comment mismatch at ${address:06X}")

    texts = [
        text
        for entry in configured.values()
        for text in entry["banner"] + entry["comments"]
    ]
    require(texts, "No maintained editorial text")
    over = [(address, text) for address, entry in configured.items()
            for text in entry["banner"] + entry["comments"] if len(text) > WIDTH]
    if over:
        raise ValueError(f"Comment text exceeds {WIDTH} characters: ${over[0][0]:06X}")

    for address, entry in configured.items():
        if entry["banner"]:
            heading = entry["banner"][0]
            require(heading == heading.upper(), f"Banner heading is not uppercase: ${address:06X}")
            require(not heading.endswith((".", ":", ";")),
                    f"Banner heading has terminal punctuation: ${address:06X}")
            require(len(heading) <= WIDTH, f"Banner heading is too long: ${address:06X}")
            body = " ".join(entry["banner"][1:]).rstrip()
            require(body and body[-1] in TERMINAL,
                    f"Banner explanation lacks final punctuation: ${address:06X}")
        if entry["comments"]:
            body = " ".join(entry["comments"]).rstrip()
            require(body[-1] in TERMINAL,
                    f"Local explanation lacks final punctuation: ${address:06X}")

    flat = explanatory_text(configured)
    for name, pattern in BANNED.items():
        match = pattern.search(flat)
        require(match is None, f"Banned style {name}: {match.group(0) if match else ''}")

    # Prose uses VBlank; uppercase VBLANK is reserved for uppercase headings.
    for address, entry in configured.items():
        body = entry["banner"][1:] + entry["comments"]
        require(not any("VBLANK" in line for line in body),
                f"Uppercase VBLANK remains in prose at ${address:06X}")

    # The copyedit removed identical explanatory paragraphs rather than making
    # readers compare duplicate local comments.
    paragraphs: dict[str, int] = {}
    for address, entry in configured.items():
        for lines in (entry["banner"][1:], entry["comments"]):
            if lines:
                paragraph = " ".join(lines)
                if paragraph in paragraphs:
                    raise ValueError(
                        f"Duplicate explanation at ${paragraphs[paragraph]:06X} "
                        f"and ${address:06X}"
                    )
                paragraphs[paragraph] = address

    source_groups = comment_groups((root / "source/ikplus.asm").read_text())
    upstream_groups = comment_groups((root / "disassembly/ikplus-annotated").read_text())
    separator = "-" * 78
    for address, entry in planned.items():
        expected = ([separator, *entry["banner"], separator]
                    if entry["banner"] else []) + entry["comments"]
        require(upstream_groups[address]["comments"] == expected,
                f"Upstream listing differs at ${address:06X}")
        source_expected = expected + entry["generated_comments"]
        if address == 0x000600:
            require(source_groups[address]["comments"][-len(source_expected):] == source_expected,
                    f"Source listing differs at ${address:06X}")
        else:
            require(source_groups[address]["comments"] == source_expected,
                    f"Source listing differs at ${address:06X}")

    front = intro_lines(root)
    require(front and max(map(len, front)) <= WIDTH,
            "Generated source front matter exceeds the maintained width")
    require("Source/reference edition R66" in front,
            "Generated source front matter has the wrong revision")

    after = style["after"]
    require(after["configured_anchors"] == len(configured), "Style anchor count differs")
    require(after["planned_anchors"] == len(planned), "Style plan count differs")
    require(after["directive_lines"] == len(texts), "Style directive count differs")
    require(after["maximum_line_length"] == max(map(len, texts)),
            "Style maximum length differs")
    require(after["lines_over_76"] == 0, "Style report records overlong lines")
    require(history["configured_anchors"] == len(configured), "History anchor count differs")
    require(history["previously_planned_anchors"] == 1376,
            "Unexpected R62 planned-anchor baseline")
    require(history["newly_planned_anchors"] == 518,
            "Unexpected newly planned configured-anchor count")
    require(history["previous_plan_only_anchors_removed"] == 21,
            "Unexpected previous plan-only anchor count")
    require(history["net_anchor_growth"] == 497,
            "Unexpected net anchor growth")
    coverage = style["coverage"]
    require(coverage["newly_planned_configured_anchors"] == 518,
            "Style coverage added-anchor count differs")
    require(coverage["previous_plan_only_anchors_removed"] == 21,
            "Style coverage removed-anchor count differs")
    require(coverage["net_anchor_growth"] == 497,
            "Style coverage net growth differs")

    return {
        "status": "PASS",
        "anchors": len(configured),
        "directive_lines": len(texts),
        "maximum_line_length": max(map(len, texts)),
        "front_matter_lines": len(front),
        "newly_planned_configured_anchors": history["newly_planned_anchors"],
        "previous_plan_only_anchors_removed": history["previous_plan_only_anchors_removed"],
        "net_anchor_growth": history["net_anchor_growth"],
        "duplicate_explanations": 0,
        "banned_terms": 0,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT)
    args = parser.parse_args()
    try:
        print(json.dumps(validate(args.root.resolve()), indent=2))
        return 0
    except (ValueError, OSError, KeyError, TypeError, json.JSONDecodeError) as error:
        print("FAIL:", error, file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
