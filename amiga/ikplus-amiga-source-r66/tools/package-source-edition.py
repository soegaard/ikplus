#!/usr/bin/env python3
"""Stage and package the R66 source/reference edition without raw evidence.

First use --stage NEW_DIRECTORY, run the source checks in that isolated tree,
then add the completion report and use --pack-stage DIRECTORY --output NEW_ZIP.
Existing directories, archives and integrity receipts are never overwritten.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import shutil
import stat
import sys
import zipfile


ROOT = Path(__file__).resolve().parents[1]
ARCHIVE_ROOT = "ikplus-amiga-source-r66"
RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)
LARGE_COVERAGE = {
    "instruction-coverage.json", "targeted-coverage.json", "bonus-coverage.json",
    "late-bomb-coverage.json", "ball-completion-coverage.json", "phase1-coverage.json",
    "rounds-coverage.json", "highscore-coverage.json", "placement-coverage.json",
    "contact-coverage.json", "progression-coverage.json", "fighting-coverage.json",
    "special-contact-coverage.json",
}
SOURCE_TOOLS = {
    "check-source.py", "source_edition.py", "verify.py", "build-source-index.py",
    "finish-source.py", "merge-ira-config.py", "regenerate.py",
    "decode-memory-rotates.py", "special_contact_model.py",
    "analyze-producer-domains.py", "analyze-instruction-coverage.py",
    "analyze-text-scripts.py", "analyze-highscore-contracts.py",
    "analyze-effect-samples.py", "analyze-music-layout.py",
    "analyze-water-layout.py", "render-font-atlas.py",
    "analyze-music-fields.py", "analyze-particle-fields.py",
    "analyze-planar-operands.py", "analyze-effect-operands.py",
    "analyze-unresolved-scenery-state.py",
    "package-source-edition.py", "equate_layout.py", "comment_layout.py",
    "apply-editorial-comments.py", "validate-static-table-catalog.py",
    "validate-naming-audit.py", "validate-editorial-style.py",
    "build-navigation-reference.py", "validate-navigation-reference.py",
    "validate-final-release.py",
}
SOURCE_TESTS = {
    "test-special-contact-model.py", "test-producer-domains.py", "test-source-edition.py",
    "test-equate-layout.py", "test-generated-description-prefixes.py",
    "test-comment-layout.py", "test-fighter-editorial.py",
    "test-ai-editorial.py",
    "test-round-highscore-editorial.py",
    "test-music-audio-editorial.py",
    "test-title-scenery-bonus-editorial.py",
    "test-startup-interrupts-editorial.py",
    "test-graphics-text-editorial.py",
    "test-keyboard-pause-editorial.py",
    "test-game-flow-editorial.py",
    "test-messages-localization-editorial.py",
    "test-contact-scoring-editorial.py",
    "test-random-state-editorial.py",
    "test-residual-reachability-editorial.py",
    "test-fight-presentation-editorial.py",
    "test-runtime-state-editorial.py",
    "test-fighter-rendering-editorial.py",
    "test-copper-display-editorial.py",
    "test-title-presentation-editorial.py",
    "test-ball-shield-bonus-editorial.py",
    "test-bomb-bonus-editorial.py",
    "test-water-scenery-editorial.py",
    "test-cold-startup-editorial.py",
    "test-shared-utilities-editorial.py",
    "test-static-tables-editorial.py",
    "test-naming-uncertainty-editorial.py",
    "test-whole-listing-copyedit.py",
    "test-navigation-reference.py",
    "test-final-release-validation.py",
    "test-human-audio-editorial.py",
    "editorial_test_text.py",
}
RAW_SUFFIXES = {".vasnap", ".vamiga", ".adf", ".bin", ".jsonl", ".ppm"}


def identity(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        while block := stream.read(1024 * 1024):
            digest.update(block)
    return {"bytes": path.stat().st_size, "sha256": digest.hexdigest()}


def safe_file(path, root):
    relative = path.relative_to(root)
    return (not path.is_symlink() and path.is_file() and
            not any(p in {"build", "__pycache__", "vendor"} or p.startswith(".")
                    for p in relative.parts))


def source_member(relative):
    parts = relative.parts
    name = relative.name
    if relative.as_posix() == "docs/source-edition-files.json":
        return False  # A fresh self-excluding manifest is generated while packing.
    if len(parts) == 1:
        return name in {"README.md", "README-SOURCE-BUNDLE.txt", "README-RESEARCH-HISTORY-R35.md"}
    if parts[0] in {"source", "disassembly"}:
        return relative.suffix.lower() not in RAW_SUFFIXES
    if parts[0] == "tools":
        return len(parts) == 2 and (name in SOURCE_TOOLS or
                                   name.startswith(("format-", "normalize-")))
    if parts[0] == "tests":
        return len(parts) == 2 and name in SOURCE_TESTS
    if parts[0] == "docs":
        if name in LARGE_COVERAGE:
            return False
        if len(parts) == 2:
            return relative.suffix.lower() in {".md", ".json", ".tsv", ".txt", ".svg", ".png"}
        return parts[1] in {"research-history", "editorial-verification"}
    if parts[0] == "runtime":
        if relative.suffix.lower() == ".png" or name == "README.md":
            return True
        # Compact protocols and replay summaries are reading material, not
        # substitute fixtures. Capture-level RAM/counter files stay external.
        return (len(parts) == 3 and relative.suffix.lower() == ".json" and
                (not parts[1].endswith("-evidence") or name == "plan.json"))
    return False


def members(root):
    files = sorted(p for p in root.rglob("*") if safe_file(p, root) and
                   source_member(p.relative_to(root)))
    required = {"source/ikplus.asm", "disassembly/ikplus-annotated", "README.md",
                "docs/editorial-baseline.json", "docs/evidence-baseline.json",
                "docs/editorial-comment-plan.json", "tools/check-source.py",
                "tools/source_edition.py", "tests/test-source-edition.py"}
    names = {p.relative_to(root).as_posix() for p in files}
    if not required.issubset(names):
        raise ValueError("Missing required source files: " + ", ".join(sorted(required - names)))
    if any(p.suffix.lower() in RAW_SUFFIXES for p in files):
        raise ValueError("Raw game/capture file selected for source package")
    return files


def stage(destination):
    if destination.exists():
        raise ValueError("Refusing to overwrite a staging directory")
    if destination == ROOT or destination in ROOT.parents:
        raise ValueError("Invalid staging directory")
    files = members(ROOT)
    destination.mkdir(parents=True, exist_ok=False)
    for path in files:
        target = destination / path.relative_to(ROOT)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(path, target)
    result = {"status": "STAGED", "directory": str(destination), "files": len(files),
              "source": identity(destination / "source/ikplus.asm"),
              "raw_machine_snapshots": 0, "new_gameplay_captures": 0}
    print(json.dumps(result, indent=2))


def pack(stage_root, destination):
    receipt = destination.with_suffix(".integrity.json")
    if destination.exists() or receipt.exists():
        raise ValueError("Existing source archive or integrity receipt; nothing overwritten")
    if destination == stage_root or stage_root in destination.parents:
        raise ValueError("Output archive must be outside its staged source tree")
    report_path = stage_root / "docs/editorial-verification.json"
    report = json.loads(report_path.read_text())
    source = identity(stage_root / "source/ikplus.asm")
    if report.get("status") != "PASS" or report.get("source") != source:
        raise ValueError("Completed source-edition report is missing or source identity differs")
    if report.get("clean_source_package", {}).get("status") != "PASS":
        raise ValueError("The isolated source package has not passed verification")
    assembly = report.get("assembly", {})
    if (assembly.get("status") != "PASS" or
            assembly.get("output") != {"bytes": 362496,
                                       "sha256": "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"} or
            assembly.get("exact_reference_identity_match") is not True):
        raise ValueError("The isolated source package lacks a passing exact native build")
    files = members(stage_root)
    inventory = {p.relative_to(stage_root).as_posix(): identity(p) for p in files}
    manifest = {"schema": "ikplus-r66-source-package-files-v1", "source": source,
                "evidence_baseline": "docs/evidence-baseline.json", "files": inventory,
                "manifest_self_entry_excluded": True, "raw_machine_snapshots": 0}
    manifest_bytes = (json.dumps(manifest, indent=2, sort_keys=True) + "\n").encode()
    destination.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(destination, "x", compression=zipfile.ZIP_DEFLATED,
                         compresslevel=6, allowZip64=True) as archive:
        for path in files:
            relative = path.relative_to(stage_root).as_posix()
            data = path.read_bytes()
            if {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()} != inventory[relative]:
                raise ValueError("File changed while packaging: " + relative)
            info = zipfile.ZipInfo(ARCHIVE_ROOT + "/" + relative, RELEASE_TIMESTAMP)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = (stat.S_IFREG | 0o644) << 16
            archive.writestr(info, data)
        info = zipfile.ZipInfo(ARCHIVE_ROOT + "/docs/source-edition-files.json", RELEASE_TIMESTAMP)
        info.compress_type = zipfile.ZIP_DEFLATED
        info.external_attr = (stat.S_IFREG | 0o644) << 16
        archive.writestr(info, manifest_bytes)
    with zipfile.ZipFile(destination) as archive:
        if archive.testzip() is not None or len(archive.infolist()) != len(files) + 1:
            raise ValueError("Archive CRC or member-count verification failed")
        for relative, expected in inventory.items():
            data = archive.read(ARCHIVE_ROOT + "/" + relative)
            if {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()} != expected:
                raise ValueError("Archive byte readback differs: " + relative)
    result = {"schema": "ikplus-r66-source-archive-integrity-v1", "status": "PASS",
              "path": str(destination), **identity(destination), "members": len(files) + 1,
              "all_member_hashes_verified": True, "crc_readback_passed": True,
              "source": source, "raw_machine_snapshots": 0}
    with receipt.open("x") as stream:
        stream.write(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--stage", type=Path)
    mode.add_argument("--pack-stage", type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    try:
        if args.stage:
            if args.output:
                parser.error("--output belongs to --pack-stage")
            stage(args.stage.resolve())
        else:
            if not args.output:
                parser.error("--pack-stage requires --output")
            pack(args.pack_stage.resolve(), args.output.resolve())
        return 0
    except (ValueError, OSError, KeyError, zipfile.BadZipFile) as error:
        print("FAIL:", error, file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
