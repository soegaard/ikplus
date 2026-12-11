#!/usr/bin/env python3
"""Validate the R66 native build, audio-reference boundary and release records.

This validator is source-package safe: it checks retained identities and
reports but does not require the external assembler, include checkout or the
separate WAV/listening package. A fresh native run remains available through
tools/check-source.py.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from source_edition import config_identity, noncomment_identity  # noqa: E402

EXPECTED_IMAGE = {
    "bytes": 362496,
    "sha256": "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d",
}
EXPECTED_SOURCE_NONCOMMENT = {
    "lines": 39240,
    "sha256": "38c39291a032d07e3993230bdf9c1663217833e707a0c3d2e73e0b3126e260dc",
}
EXPECTED_UPSTREAM_NONCOMMENT = {
    "lines": 37570,
    "sha256": "2a88a12a65ee257fbcd17e39f3bb453ac12a06507c11fb01085c90bd9806b095",
}
EXPECTED_CONFIG = {
    "lines": 3008,
    "sha256": "7831c4ce018335fbd0aaa2897237f6002aab386b32187f50ae7d16ade56346bc",
}
EXPECTED_AUDIO_ARTIFACT = {
    "filename": "ikplus-ball-shield-audio-analysis.zip",
    "bytes": 1191064,
    "sha256": "c507a655d75e615a7e607b0abf48d6d601925bdf3ee63d7bf4c53afb20446ee7",
    "members": 27,
    "zip_crc_readback": "PASS",
}
EXPECTED_EFFECT_IDS = ["$03", "$0B", "$0D", "$0E", "$0F", "$11"]
REQUIRED_HISTORY = {
    "editorial-preservation.json",
    "editorial-source-check.json",
    "editorial-verification.json",
    "source-edition-files.json",
    "native-build-verification.json",
    "native-toolchain.json",
}


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def identity(path: Path) -> dict[str, int | str]:
    data = path.read_bytes()
    return {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}


def validate(root: Path = ROOT) -> dict[str, object]:
    root = root.resolve()
    docs = root / "docs"
    baseline = json.loads((docs / "editorial-baseline.json").read_text())
    toolchain = json.loads((docs / "native-toolchain.json").read_text())
    native = json.loads((docs / "native-build-verification.json").read_text())
    preservation = json.loads((docs / "editorial-preservation.json").read_text())
    audio = json.loads((docs / "ball-shield-audio-evidence.json").read_text())

    require(baseline.get("schema") == "ikplus-r66-editorial-baseline-v1",
            "Unexpected R66 baseline schema")
    require(baseline.get("revision") == "R66", "Unexpected baseline revision")
    require(baseline.get("editorial_scope") == "Ball/shield human-audio interpretation",
            "Unexpected R66 editorial scope")
    require({"bytes": baseline["assembled_bytes"],
             "sha256": baseline["assembled_sha256"]} == EXPECTED_IMAGE,
            "Baseline image identity differs")
    require(baseline.get("ball_shield_audio_evidence") == {
        "filename": EXPECTED_AUDIO_ARTIFACT["filename"],
        "bytes": EXPECTED_AUDIO_ARTIFACT["bytes"],
        "members": EXPECTED_AUDIO_ARTIFACT["members"],
        "sha256": EXPECTED_AUDIO_ARTIFACT["sha256"],
        "bundled_audio_files": 0,
    }, "Baseline audio-evidence identity differs")

    require(toolchain.get("schema") == "ikplus-r66-native-toolchain-v1",
            "Unexpected native-toolchain schema")
    require(toolchain.get("status") == "PINNED", "Native toolchain is not pinned")
    require(toolchain["assembler"]["binary"] == {
        "bytes": native["assembler"]["bytes"],
        "sha256": native["assembler"]["sha256"],
        "format": toolchain["assembler"]["binary"]["format"],
    }, "Assembler identity differs between provenance and build report")
    require(toolchain["redistribution"] == {
        "assembler_binary_in_source_archive": False,
        "include_checkout_in_source_archive": False,
        "recorded_metadata_only": True,
    }, "External-tool redistribution boundary differs")

    require(native.get("schema") == "ikplus-r66-native-build-v1",
            "Unexpected native-build schema")
    require(native.get("status") == "PASS", "Native build did not pass")
    require(native.get("output") == EXPECTED_IMAGE, "Assembled image identity differs")
    require(native.get("exact_reference_identity_match") is True,
            "Exact reference identity was not established")
    require(native["assembly_invocation"]["status"] == "PASS",
            "Assembly invocation did not pass")
    require(native["listing"]["maintained_labels"] == 2685,
            "Maintained-label verification count differs")
    require(native["listing"]["source_constants"] == 39,
            "Source-constant verification count differs")
    require(native["listing"]["selected_include_constants"] == 10,
            "Include-constant verification count differs")
    require(native["source"] == identity(root / "source/ikplus.asm"),
            "Native report source identity differs from packaged source")

    include_files = toolchain["includes"]["files"]
    require(set(include_files) == set(native["include_files"]),
            "Native include-file inventory differs")
    for name, metadata in include_files.items():
        require({"bytes": metadata["bytes"], "sha256": metadata["sha256"]}
                == native["include_files"][name],
                f"Native include identity differs: {name}")

    source = (root / "source/ikplus.asm").read_text()
    upstream = (root / "disassembly/ikplus-annotated").read_text()
    require(noncomment_identity(source) == EXPECTED_SOURCE_NONCOMMENT,
            "Maintained source non-comment identity changed")
    require(noncomment_identity(upstream) == EXPECTED_UPSTREAM_NONCOMMENT,
            "Upstream non-comment identity changed")
    require(config_identity(root) == EXPECTED_CONFIG,
            "Configuration non-comment identity changed")
    require("Source/reference edition R66" in source[:800],
            "Source front matter does not identify R66")

    require(audio.get("schema") == "ikplus-r66-ball-shield-audio-evidence-v1",
            "Unexpected ball/shield audio-evidence schema")
    require(audio.get("status") == "REFERENCED_SEPARATELY",
            "Audio evidence is not marked as separately retained")
    require(audio.get("artifact") == EXPECTED_AUDIO_ARTIFACT,
            "External audio-analysis package identity differs")
    require(audio.get("effect_ids") == EXPECTED_EFFECT_IDS,
            "Ball/shield effect-ID inventory differs")
    require(audio.get("source_archive_boundary") == {
        "audio_files_bundled": 0,
        "interactive_listener_bundled": False,
        "analysis_markdown_rewritten_into_maintained_docs": True,
        "recorded_metadata_only": True,
    }, "Audio source-archive boundary differs")
    chapter = (docs / "ball-shield-sound-design.md").read_text()
    require(chapter.startswith("# Ball/shield bonus sound design\n"),
            "Ball/shield sound-design chapter is missing")
    require(all(effect_id in chapter for effect_id in EXPECTED_EFFECT_IDS),
            "Sound-design chapter omits a required effect ID")
    require("Perceptual interpretation" in chapter,
            "Perceptual evidence class is not stated")
    flat_chapter = " ".join(chapter.split())
    require("first landing always occurs" in flat_chapter,
            "Silent first shield landing is not documented")
    require("Neither is a queue" in chapter,
            "Request-latch limitation is not documented")

    history = docs / "research-history"
    release = history / "r65-release"
    require(release.is_dir(), "R65 release history is missing")
    require({path.name for path in release.iterdir() if path.is_file()} == REQUIRED_HISTORY,
            "R65 release-history inventory differs")
    require((history / "source-front-matter-r65.txt").is_file(),
            "R65 source front matter is not preserved")
    require((history / "navigation-reference-r65.json").is_file(),
            "R65 navigation authority is not preserved")

    require(preservation.get("schema") == "ikplus-r66-editorial-preservation-v1",
            "Unexpected R66 preservation schema")
    require(preservation.get("status") == "PASS", "R66 preservation did not pass")
    require(preservation.get("missing_files") == [], "R65 package files are missing")
    require(preservation.get("noncomment_equivalence") == "PASS",
            "R65/R66 non-comment equivalence did not pass")

    forbidden_names = {"vasmm68k_mot", "custom.i", "cia.i", "intbits.i", "dmabits.i"}
    bundled_external = [
        path.relative_to(root).as_posix()
        for path in root.rglob("*")
        if path.is_file() and path.name in forbidden_names
    ]
    require(not bundled_external,
            "External assembler/include file was bundled: " + ", ".join(bundled_external))
    bundled_audio = [
        path.relative_to(root).as_posix()
        for path in root.rglob("*")
        if path.is_file() and path.suffix.lower() in {".wav", ".aiff", ".aif", ".mp3", ".flac"}
    ]
    require(not bundled_audio,
            "Audio file was bundled in source archive: " + ", ".join(bundled_audio))

    packager = (root / "tools/package-source-edition.py").read_text()
    checker = (root / "tools/check-source.py").read_text()
    require('ARCHIVE_ROOT = "ikplus-amiga-source-r66"' in packager,
            "Packager archive root is not R66")
    require('("test-final-release-validation.py", 48)' in checker,
            "Final-release test suite is not registered")
    require('("test-human-audio-editorial.py", 42)' in checker,
            "Human-audio test suite is not registered")

    return {
        "status": "PASS",
        "source": identity(root / "source/ikplus.asm"),
        "assembled_image": native["output"],
        "assembler": native["assembler"],
        "include_files": len(native["include_files"]),
        "maintained_labels": native["listing"]["maintained_labels"],
        "source_constants": native["listing"]["source_constants"],
        "selected_include_constants": native["listing"]["selected_include_constants"],
        "listing_style": native["listing"]["listing_style"],
        "r65_release_files_preserved": len(REQUIRED_HISTORY),
        "ball_shield_audio_evidence": EXPECTED_AUDIO_ARTIFACT,
        "audio_files_bundled": 0,
        "external_tool_files_bundled": 0,
        "raw_machine_snapshots": 0,
        "new_gameplay_captures": 0,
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
