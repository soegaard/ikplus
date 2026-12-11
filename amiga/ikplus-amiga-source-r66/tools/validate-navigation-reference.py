#!/usr/bin/env python3
"""Validate the R66 navigation manifest and all generated reference files."""
from __future__ import annotations

import argparse
import csv
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from source_edition import config_identity, noncomment_identity

_builder_path = ROOT / "tools/build-navigation-reference.py"
_spec = importlib.util.spec_from_file_location("build_navigation_reference", _builder_path)
if _spec is None or _spec.loader is None:
    raise ImportError(f"Cannot load navigation builder: {_builder_path}")
builder = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(builder)

LINK = re.compile(r"\[[^\]]+\]\(([^)]+)\)")
GENERATED_MARKDOWN = (
    "reference-guide.md", "glossary.md", "subsystem-map.md",
    "data-layout-index.md", "reading-routes.md",
)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def local_target(root: Path, source: Path, target: str) -> Path | None:
    target = target.split("#", 1)[0]
    if not target or target.startswith(("http://", "https://", "mailto:")):
        return None
    return (source.parent / target).resolve()


def identity(path: Path) -> dict[str, object]:
    raw = path.read_bytes()
    return {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()}


def validate(root: Path = ROOT) -> dict:
    root = root.resolve()
    data, outputs = builder.build_outputs(root)
    docs = root / "docs"
    for name, expected in outputs.items():
        path = docs / name
        require(path.is_file(), f"Missing generated navigation file {name}")
        require(path.read_text() == expected, f"Generated navigation file differs: {name}")

    checked_links = 0
    for name in GENERATED_MARKDOWN:
        path = docs / name
        for target in LINK.findall(path.read_text()):
            resolved = local_target(root, path, target)
            if resolved is not None:
                require(root in (resolved, *resolved.parents),
                        f"Navigation link escapes package: {target}")
                require(resolved.is_file(), f"Broken navigation link in {name}: {target}")
                checked_links += 1

    rows = list(csv.DictReader(io.StringIO((docs / "landmark-index.tsv").read_text()),
                               delimiter="\t"))
    require(len(rows) == data["summary"]["landmark_rows"],
            "Landmark TSV row count differs")
    require(len({row["label"] for row in rows}) == data["summary"]["distinct_landmarks"],
            "Landmark TSV distinct-label count differs")
    require(all(re.fullmatch(r"\$[0-9A-F]{6,8}", row["address"])
                for row in rows), "Invalid landmark address spelling")
    require(all(row["source_line"].isdigit() and int(row["source_line"]) > 0
                for row in rows), "Invalid landmark source line")
    require(all(row["listing_kind"] in {"instruction", "data/address"}
                for row in rows), "Invalid landmark listing kind")

    combined = "\n".join((docs / name).read_text() for name in GENERATED_MARKDOWN)
    require("LAB_" not in combined and "EXT_" not in combined,
            "Automatic-name spelling remains in generated reference prose")
    reference_text = (docs / "reference-guide.md").read_text()
    require("Observed runtime behavior" in reference_text,
            "Evidence legend is incomplete")
    require("Perceptual interpretation" in reference_text,
            "Perceptual evidence category is missing")
    require("Keep separate from" in (docs / "glossary.md").read_text(),
            "Glossary contrast lines are missing")
    require("exclusive end" in (docs / "data-layout-index.md").read_text(),
            "Data-layout range convention is missing")

    history = docs / "research-history"
    require((history / "source-front-matter-r63.txt").is_file(),
            "R63 source front matter is not preserved")
    require((history / "navigation-reference-r63.json").is_file(),
            "R63 navigation files are not preserved")
    release = history / "r63-release"
    required_release = {
        "editorial-preservation.json", "editorial-source-check.json",
        "editorial-verification.json", "source-edition-files.json",
    }
    require(required_release == {path.name for path in release.iterdir() if path.is_file()},
            "R63 release-history inventory differs")

    source = (root / "source/ikplus.asm").read_text()
    upstream = (root / "disassembly/ikplus-annotated").read_text()
    noncomment = noncomment_identity(source)
    upstream_noncomment = noncomment_identity(upstream)
    config = config_identity(root)
    require(noncomment == {
        "lines": 39240,
        "sha256": "38c39291a032d07e3993230bdf9c1663217833e707a0c3d2e73e0b3126e260dc",
    }, "Maintained source non-comment identity changed")
    require(upstream_noncomment == {
        "lines": 37570,
        "sha256": "2a88a12a65ee257fbcd17e39f3bb453ac12a06507c11fb01085c90bd9806b095",
    }, "Upstream listing non-comment identity changed")
    require(config == {
        "lines": 3008,
        "sha256": "7831c4ce018335fbd0aaa2897237f6002aab386b32187f50ae7d16ade56346bc",
    }, "Configured program structure changed")

    return {
        **data["summary"],
        "generated_files": len(outputs),
        "checked_local_links": checked_links,
        "landmark_tsv_rows": len(rows),
        "source_noncomment": noncomment,
        "upstream_noncomment": upstream_noncomment,
        "config_noncomment": config,
        "history_files": 6,
        "generated_identities": {
            name: identity(docs / name) for name in outputs
        },
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT)
    args = parser.parse_args()
    try:
        print(json.dumps(validate(args.root), indent=2))
        return 0
    except (ValueError, OSError, KeyError, TypeError, json.JSONDecodeError) as error:
        print("FAIL:", error, file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
