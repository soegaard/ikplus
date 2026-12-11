"""Source-edition invariants and the explicit historical-evidence boundary."""

from __future__ import annotations

import hashlib
import json
from bisect import bisect_right
from pathlib import Path
import re
import runpy
from equate_layout import format_equates, parse_equate
from comment_layout import comment_groups


ROOT = Path(__file__).resolve().parents[1]
NONCOMMENT_LINES = 39240
NONCOMMENT_SHA256 = "38c39291a032d07e3993230bdf9c1663217833e707a0c3d2e73e0b3126e260dc"
IMAGE_BYTES = 362496
IMAGE_SHA256 = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
LABEL_COUNT = 2685
UPSTREAM_LINES = 37570
UPSTREAM_SHA256 = "2a88a12a65ee257fbcd17e39f3bb453ac12a06507c11fb01085c90bd9806b095"
CONFIG_LINES = 3008
CONFIG_SHA256 = "7831c4ce018335fbd0aaa2897237f6002aab386b32187f50ae7d16ade56346bc"
BASELINE_VALUES = {
    "schema": "ikplus-r66-editorial-baseline-v1",
    "source_noncomment_lines": NONCOMMENT_LINES,
    "source_noncomment_sha256": NONCOMMENT_SHA256,
    "assembled_bytes": IMAGE_BYTES,
    "assembled_sha256": IMAGE_SHA256,
    "maintained_labels": LABEL_COUNT,
    "upstream_noncomment_lines": UPSTREAM_LINES,
    "upstream_noncomment_sha256": UPSTREAM_SHA256,
    "config_noncomment_lines": CONFIG_LINES,
    "config_noncomment_sha256": CONFIG_SHA256,
}
EVIDENCE_MANIFESTS = {
    "docs/special-contact-r34-file-manifest.json":
        "4684d919aed1e3e246048ef8c76c5fcd2e7e185f964ca5c072ec53939acee40b",
    "docs/special-contact-preservation.json":
        "03f819506915f06cb486109f3fe121c447c73a9c9d24980a94565656b71d2e3e",
}
DIRECTIVE = re.compile(r"^\s*(BANNER|COMMENT)\s+\$([0-9a-fA-F]+)\s+(.*?)\s*$")
ADDRESS = re.compile(r";\s*([0-9a-fA-F]{5,6})(?::|\s|$)")
LABEL_LINE = re.compile(r"^\s*[A-Za-z_][A-Za-z0-9_]*:\s*$")
HISTORY_MARKER = re.compile(r"\bR[0-9]+[a-z]?\b")
SEPARATOR = "-" * 78


def require(condition, message):
    if not condition:
        raise ValueError(message)


def noncomment_identity(text):
    lines = [line for line in text.splitlines()
             if line.strip() and not line.lstrip().startswith(";")]
    return {"lines": len(lines),
            "sha256": hashlib.sha256(("\n".join(lines) + "\n").encode()).hexdigest()}


def read_baseline(root):
    baseline = json.loads((root / "docs/editorial-baseline.json").read_text())
    for key, expected in BASELINE_VALUES.items():
        require(type(baseline.get(key)) is type(expected) and baseline[key] == expected,
                f"Editorial baseline mismatch: {key}")
    return baseline


def annotation_paths(root):
    directory = root / "disassembly/annotations"
    require(directory.is_dir(), "Missing maintained annotation directory")
    return [root / "disassembly/ikplus.cnf", *sorted(directory.glob("*.cnf"))]


def configured_labels(root):
    labels = {}
    for path in annotation_paths(root):
        for line in path.read_text().splitlines():
            fields = line.split()
            if fields and fields[0] in ("LABEL", "SYMBOL"):
                name, address = fields[1], int(fields[2].replace("$", "0x"), 0)
                require(name not in labels or labels[name] == address,
                        f"Conflicting label address: {name}")
                labels[name] = address
    return labels


def config_identity(root):
    paths = [root / "disassembly/ikplus-automatic.cnf", *annotation_paths(root)]
    lines = [line for path in paths for line in path.read_text().splitlines()
             if line.strip() and not line.lstrip().startswith(";")
             and line.split()[0].upper() not in ("BANNER", "COMMENT", "END")]
    return {"lines": len(lines),
            "sha256": hashlib.sha256(("\n".join(lines) + "\n").encode()).hexdigest()}


def configured_comment_groups(root):
    groups = {}
    for path in annotation_paths(root):
        for line in path.read_text().splitlines():
            match = DIRECTIVE.fullmatch(line)
            if match:
                kind, address, text = match.groups()
                group = groups.setdefault(int(address, 16), {"banner": [], "comments": []})
                group["banner" if kind == "BANNER" else "comments"].append(text.strip())
    return groups


def listing_comment_groups(text, with_labels=False):
    """Group prose at its actual code/data row, including standalone addresses."""
    return {address: ({"comments": entry["comments"], "label_offsets": entry["label_offsets"]}
                      if with_labels else entry["comments"])
            for address, entry in comment_groups(text).items()}


def check_comment_plan(root, plan=None):
    if plan is None:
        plan = json.loads((root / "docs/editorial-comment-plan.json").read_text())
    require(plan.get("schema") == "ikplus-r63-editorial-comment-plan-v1",
            "Unsupported editorial comment plan")
    ranges, anchors = plan["address_ranges"], plan["anchors"]
    require(bool(ranges) and bool(anchors), "Empty editorial scope")
    require(all(len(pair) == 2 and all(type(n) is int for n in pair) and
                pair[0] < pair[1] for pair in ranges), "Invalid editorial address ranges")
    # R63 plans every configured anchor separately. A linear any(...) scan for
    # every listing address becomes quadratic at this scale, so merge the
    # ranges once and use binary search without changing scope semantics.
    merged_ranges = []
    for start, end in sorted(ranges):
        if merged_ranges and start <= merged_ranges[-1][1]:
            merged_ranges[-1][1] = max(merged_ranges[-1][1], end)
        else:
            merged_ranges.append([start, end])
    range_starts = [start for start, _ in merged_ranges]

    def in_scope(address):
        index = bisect_right(range_starts, address) - 1
        return index >= 0 and address < merged_ranges[index][1]
    expected = {}
    for anchor in anchors:
        address = anchor["address"]
        require(type(address) is int and in_scope(address) and address not in expected,
                "Duplicate or out-of-scope editorial anchor")
        banner, comments = anchor["banner"], anchor["comments"]
        generated = anchor.get("generated_comments", [])
        require(isinstance(banner, list) and isinstance(comments, list) and
                isinstance(generated, list) and
                all(isinstance(line, str) and line == line.strip()
                    for line in banner + comments + generated),
                "Invalid editorial comment text")
        require(not any(HISTORY_MARKER.search(line)
                        for line in banner + comments + generated),
                f"Round chronology remains in current explanation at ${address:06X}")
        expected[address] = {"banner": banner, "comments": comments,
                             "generated_comments": generated}
    configured = configured_comment_groups(root)
    require({a for a in configured if in_scope(a)} <= set(expected),
            "Configured pilot comment address omitted from editorial plan")
    empty = {"banner": [], "comments": []}
    for address, group in expected.items():
        configured_group = {"banner": group["banner"], "comments": group["comments"]}
        require(configured.get(address, empty) == configured_group,
                f"Maintained annotation/plan mismatch at ${address:06X}")
    for name in ("source/ikplus.asm", "disassembly/ikplus-annotated"):
        actual = listing_comment_groups((root / name).read_text(), with_labels=True)
        require({a for a, entry in actual.items() if in_scope(a) and entry["comments"]} <= set(expected),
                f"Unplanned full-line comment in the pilot: {name}")
        for address, group in expected.items():
            generated = (group["generated_comments"]
                         if name == "source/ikplus.asm" else [])
            rendered = (([SEPARATOR, *group["banner"], SEPARATOR]
                         if group["banner"] else []) + group["comments"] + generated)
            require(address in actual, f"Missing editorial address ${address:06X}: {name}")
            prefix_length = 0
            if name == "source/ikplus.asm" and address == 0x000600:
                prefix_length = len(actual[address]["comments"]) - len(rendered)
                require(prefix_length >= 0 and
                        actual[address]["comments"][prefix_length:] == rendered,
                        f"Listing/maintained comment mismatch at ${address:06X}: {name}")
            else:
                require(actual[address]["comments"] == rendered,
                        f"Listing/maintained comment mismatch at ${address:06X}: {name}")
            banner_length = len(group["banner"]) + 2 if group["banner"] else 0
            expected_offset = (prefix_length
                               if name == "source/ikplus.asm" and address == 0x000600
                               else prefix_length + banner_length)
            require(all(offset == expected_offset
                        for offset in actual[address]["label_offsets"]),
                    f"BANNER/label/COMMENT placement mismatch at ${address:06X}: {name}")
    return {"status": "PASS", "anchors": len(expected), "listings": 2,
            "scope": ranges, "full_ira_regeneration_performed": False}


def check_source_state(root=ROOT):
    baseline = read_baseline(root)
    source = (root / "source/ikplus.asm").read_text()
    identity = noncomment_identity(source)
    require(identity == {"lines": NONCOMMENT_LINES, "sha256": NONCOMMENT_SHA256},
            "Noncomment assembly changed; this is not the pinned editorial edition")
    upstream = noncomment_identity((root / "disassembly/ikplus-annotated").read_text())
    require(upstream == {"lines": UPSTREAM_LINES, "sha256": UPSTREAM_SHA256},
            "Noncomment upstream disassembly changed")
    config = config_identity(root)
    require(config == {"lines": CONFIG_LINES, "sha256": CONFIG_SHA256},
            "Configured labels, code/data boundaries or other noncomment directives changed")
    intro = runpy.run_path(str(root / "tools/finish-source.py"))["INTRODUCTION"]
    require(source.startswith(intro), "Source introduction differs from its maintained generator")
    body = source.split("\tORG\t$600\n", 1)
    require(len(body) == 2, "Missing original image origin")
    require(not any(HISTORY_MARKER.search(line) for line in body[1].splitlines()
                    if line.lstrip().startswith(";")),
            "Research-round chronology remains in a body comment")
    require(format_equates(source) == source, "EQU columns differ from the maintained layout")
    equates = sum(parse_equate(line) is not None for line in source.splitlines())
    require(equates == 130, "EQU definition population changed")
    for topic in ("music-fields", "particle-fields", "planar-operands"):
        analyzer = runpy.run_path(str(root / "tools" / ("analyze-" + topic + ".py")))
        _, bounds, _ = analyzer["equate_block"](source)
        require(bounds is not None, f"Missing generated equate block: {topic}")
        lines = source.splitlines(keepends=True)
        require("".join(lines[bounds[0]:bounds[1] + 1]) == analyzer["canonical_block"]("\n"),
                f"Generated equate block differs from its maintained generator: {topic}")
    require(not re.search(r";[0-9a-fA-F]{5,6}: R(?:13 ambient|14 title|16 music|17 water|17 font):", source),
            "Research-round prefix remains in a generated data description")
    labels = configured_labels(root)
    require(len(labels) == LABEL_COUNT, "Maintained label population changed")
    namespace = runpy.run_path(str(root / "tools/build-source-index.py"))
    inventory = namespace["source_constant_inventory"](source, root / "docs")
    require(len(inventory["source"]) == 39 and len(inventory["includes"]) == 10,
            "Maintained constant population changed")
    comments = check_comment_plan(root)
    return {"status": "PASS", "noncomment": identity,
            "upstream_noncomment": upstream, "config_noncomment": config,
            "source_sha256": hashlib.sha256(source.encode()).hexdigest(),
            "maintained_labels": len(labels), "source_constants": 39,
            "selected_include_constants": 10, "introduction_matches": True,
            "equate_layout": {"status": "PASS", "definitions": equates,
                              "canonical_generated_blocks": 3},
            "comment_sync": comments, "baseline_schema": baseline["schema"]}


def evidence_requirements(root):
    """Read fixed inventories, not raw captures; this is availability only."""
    values = []
    for name, digest in EVIDENCE_MANIFESTS.items():
        path = root / name
        require(path.is_file(),
                "Full evidence validation is not available in this source package: "
                f"missing {name}. See docs/evidence-baseline.json.")
        raw = path.read_bytes()
        require(hashlib.sha256(raw).hexdigest() == digest,
                f"Historical evidence inventory changed: {name}")
        values.append(json.loads(raw))
    names = set(values[0]["files"]) | set(values[1]["new_r35_files"])
    required = []
    for name in names:
        path = Path(name)
        require(not path.is_absolute() and ".." not in path.parts,
                "Unsafe path in historical evidence inventory")
        if path.parts and path.parts[0] in ("runtime", "tests", "docs", "tools"):
            if not any(part.startswith(".") for part in path.parts):
                required.append(name)
    require(len(required) >= 2000, "Incomplete historical evidence inventory")
    return sorted(required)


def preflight_evidence(root=ROOT):
    required = evidence_requirements(root)
    missing = [name for name in required if not (root / name).is_file()]
    require(not missing,
            "Full evidence validation is not available in this source package "
            f"({len(missing)} required files absent; first: {', '.join(missing[:5])}). "
            "Use the separate complete R35 research baseline and its dependencies; "
            "see docs/evidence-baseline.json. No regeneration was started.")
    return {"status": "AVAILABLE", "required_files": len(required),
            "content_verified": False}
