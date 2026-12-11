#!/usr/bin/env python3
"""Validate the R62 naming and uncertainty audit.

This checker verifies the frozen 42-name mapping, exact addresses, maintained
annotation directives, source/upstream use, and the evidence limits encoded by
name classes. It does not infer gameplay meaning from adjacency or from broad
computed reads.
"""
from __future__ import annotations

import argparse
from collections import Counter
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from source_edition import configured_labels

OLD_AUTO = re.compile(r"\b(?:LAB_[0-9A-Fa-f]+|EXT_[0-9A-Fa-f]+)\b")
AUTO_DEFINITION = re.compile(
    r"^(?:LAB_[0-9A-Fa-f]+:|EXT_[0-9A-Fa-f]+\s+EQU\b)", re.MULTILINE)

EXPECTED = {
    "LAB_001A": ("UnresolvedStartupWord062C", 0x00062C, "LABEL"),
    "LAB_00F6": ("UnresolvedBonusByte08DA", 0x0008DA, "LABEL"),
    "LAB_010E": ("UnresolvedSessionByte0903", 0x000903, "LABEL"),
    "LAB_0828": ("UnresolvedSceneryByte1885A", 0x01885A, "LABEL"),
    "LAB_0829": ("UnresolvedSceneryByte1885B", 0x01885B, "LABEL"),
    "LAB_082A": ("UnresolvedSceneryByte1885C", 0x01885C, "LABEL"),
    "LAB_082B": ("SceneryGroupDefaultByte", 0x01885D, "LABEL"),
    "EXT_0009": ("PrimaryContactMaskBufferA", 0x066E20, "SYMBOL"),
    "EXT_000a": ("TitlePreviewCaptureMaskBase", 0x067FA0, "SYMBOL"),
    "EXT_000b": ("PrimaryContactMaskBufferB", 0x068E20, "SYMBOL"),
    "EXT_000c": ("SecondaryContactMaskBufferA", 0x06AE20, "SYMBOL"),
    "EXT_000d": ("SecondaryContactMaskBufferB", 0x06CE20, "SYMBOL"),
    "EXT_000e": ("FramebufferABaseMinus2", 0x06FFFE, "SYMBOL"),
    "EXT_000f": ("FramebufferA", 0x070000, "SYMBOL"),
    "EXT_0010": ("FramebufferAPlus2", 0x070002, "SYMBOL"),
    "EXT_0011": ("FramebufferAPlane3Base", 0x070078, "SYMBOL"),
    "EXT_0012": ("FramebufferAPlane0Row16", 0x070A00, "SYMBOL"),
    "EXT_0013": ("TitlePanelScreenBase", 0x07190A, "SYMBOL"),
    "EXT_0014": ("TitleCardPlane0Row61", 0x07262A, "SYMBOL"),
    "EXT_0015": ("TitleCardPlane1Row61", 0x072652, "SYMBOL"),
    "EXT_0016": ("TitleCardPlane2Row61", 0x07267A, "SYMBOL"),
    "EXT_0017": ("TitleCardPlane3Row61", 0x0726A2, "SYMBOL"),
    "EXT_0018": ("TitleCreditsScreenBase", 0x0726CA, "SYMBOL"),
    "EXT_0019": ("FramebufferALeftFoamBase", 0x0730C0, "SYMBOL"),
    "EXT_001a": ("FramebufferARightFoamBase", 0x0730D6, "SYMBOL"),
    "EXT_001b": ("FramebufferAPairedFoamBase", 0x0732BA, "SYMBOL"),
    "EXT_001c": ("FramebufferAPairedFoamMirrorBase", 0x073DED, "SYMBOL"),
    "EXT_001d": ("TitleCardPlane2Row99", 0x073E3A, "SYMBOL"),
    "EXT_001e": ("TitleCardPlane0Row100", 0x073E8A, "SYMBOL"),
    "EXT_001f": ("TitleCardPlane2Row100", 0x073EDA, "SYMBOL"),
    "EXT_0020": ("TitleLowerCreditsScreenBase", 0x073FCA, "SYMBOL"),
    "EXT_0021": ("TitleCardPlane0Row138", 0x07564A, "SYMBOL"),
    "EXT_0022": ("TitleCreditsLowerClearBase", 0x07582A, "SYMBOL"),
    "EXT_0023": ("FramebufferAEnd", 0x077D00, "SYMBOL"),
    "EXT_0024": ("FramebufferBBaseMinus2", 0x077FFE, "SYMBOL"),
    "EXT_0025": ("FramebufferB", 0x078000, "SYMBOL"),
    "EXT_0026": ("FramebufferBPlane0Row16", 0x078A00, "SYMBOL"),
    "EXT_0027": ("FramebufferBLeftFoamBase", 0x07B0C0, "SYMBOL"),
    "EXT_0028": ("FramebufferBRightFoamBase", 0x07B0D6, "SYMBOL"),
    "EXT_0029": ("FramebufferBPairedFoamBase", 0x07B2BA, "SYMBOL"),
    "EXT_002a": ("FramebufferBPairedFoamMirrorBase", 0x07BDED, "SYMBOL"),
    "EXT_0057": ("StartupDiskCheckFailedMinus2000", 0xFFFFFE4A, "SYMBOL"),
}

TITLE_COORDINATES = {
    "TitlePanelScreenBase": (0, 40, 80),
    "TitleCardPlane0Row61": (0, 61, 80),
    "TitleCardPlane1Row61": (1, 61, 80),
    "TitleCardPlane2Row61": (2, 61, 80),
    "TitleCardPlane3Row61": (3, 61, 80),
    "TitleCreditsScreenBase": (0, 62, 80),
    "TitleCardPlane2Row99": (2, 99, 80),
    "TitleCardPlane0Row100": (0, 100, 80),
    "TitleCardPlane2Row100": (2, 100, 80),
    "TitleLowerCreditsScreenBase": (0, 102, 80),
    "TitleCardPlane0Row138": (0, 138, 80),
    "TitleCreditsLowerClearBase": (0, 141, 80),
}


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def validate(root: Path = ROOT) -> dict:
    catalog = json.loads((root / "docs/naming-audit.json").read_text())
    source = (root / "source/ikplus.asm").read_text()
    upstream = (root / "disassembly/ikplus-annotated").read_text()
    authority = (root / "disassembly/annotations/editorial-naming-uncertainty.cnf").read_text()

    require(catalog.get("schema") == "ikplus-naming-audit-v1",
            "Unsupported naming-audit schema")
    entries = catalog.get("entries")
    require(isinstance(entries, list) and len(entries) == 42,
            "Naming audit must contain exactly 42 entries")

    old_names = [entry.get("old_name") for entry in entries]
    new_names = [entry.get("new_name") for entry in entries]
    addresses = [entry.get("address") for entry in entries]
    require(len(set(old_names)) == len(old_names), "Duplicate old name")
    require(len(set(new_names)) == len(new_names), "Duplicate new name")
    require(len(set(addresses)) == len(addresses), "Duplicate audited address")
    require(set(old_names) == set(EXPECTED), "Audited old-name inventory changed")

    labels = configured_labels(root)
    by_name = {entry["new_name"]: entry for entry in entries}
    directive_counts = Counter(entry.get("directive") for entry in entries)
    require(directive_counts == {"LABEL": 7, "SYMBOL": 35},
            "Expected seven labels and thirty-five symbols")

    for entry in entries:
        old = entry["old_name"]
        new, address, directive = EXPECTED[old]
        require((entry["new_name"], entry["address"], entry["directive"]) ==
                (new, address, directive), f"Mapping changed for {old}")
        require(entry.get("address_hex") == f"${address:08X}",
                f"Address text changed for {old}")
        require(labels.get(new) == address,
                f"Maintained annotation address mismatch for {new}")
        require(f"{directive} {new} ${address:08X}" in authority,
                f"Missing authority directive for {new}")
        require(re.search(rf"\b{re.escape(new)}\b", source),
                f"New name absent from source: {new}")
        require(re.search(rf"\b{re.escape(new)}\b", upstream),
                f"New name absent from upstream listing: {new}")
        require(not re.search(rf"\b{re.escape(old)}\b", source),
                f"Old automatic name remains in source: {old}")
        require(not re.search(rf"\b{re.escape(old)}\b", upstream),
                f"Old automatic name remains in upstream listing: {old}")
        if directive == "SYMBOL":
            match = re.search(rf"^{re.escape(new)}\s+EQU\s+\$([0-9A-Fa-f]+)\s*$",
                              source, re.MULTILINE)
            require(match is not None and int(match.group(1), 16) == address,
                    f"Source EQU mismatch for {new}")
        else:
            require(re.search(rf"^{re.escape(new)}:\s*$", source, re.MULTILINE),
                    f"Source label definition missing: {new}")

    require(AUTO_DEFINITION.search(source) is None,
            "Automatic LAB_/EXT_ definition remains in source")
    upstream_automatic = set(re.findall(
        r"^(LAB_[0-9A-Fa-f]+):|^(EXT_[0-9A-Fa-f]+)\s+EQU\b",
        upstream, re.MULTILINE))
    upstream_names = {left or right for left, right in upstream_automatic}
    require(upstream_names == {"LAB_0154", "LAB_02B8", "LAB_09E8", "LAB_0A5D"},
            "Unexpected pre-normalization automatic names in upstream listing")

    summary = catalog.get("summary", {})
    require(summary.get("automatic_names_before") == 42 and
            summary.get("automatic_names_after") == 0 and
            summary.get("renamed_symbols") == 42,
            "Catalog summary population changed")
    require(summary.get("runtime_labels") == 7 and
            summary.get("external_symbols") == 35 and
            summary.get("deliberately_unresolved") == 6,
            "Catalog summary classes changed")

    unresolved = [entry for entry in entries
                  if entry.get("confidence") == "deliberately-unresolved"]
    require(len(unresolved) == 6 and
            all(entry["new_name"].startswith("Unresolved") for entry in unresolved),
            "Unresolved-name policy changed")
    require(by_name["SceneryGroupDefaultByte"]["confidence"] ==
            "established-address-role",
            "Producer-based scenery byte must not claim a resolved purpose")

    framebuffer_a = EXPECTED["EXT_000f"][1]
    framebuffer_b = EXPECTED["EXT_0025"][1]
    require(framebuffer_b - framebuffer_a == 0x8000,
            "Framebuffer allocations are not 32 KiB apart")
    require(EXPECTED["EXT_0023"][1] - framebuffer_a == 32000,
            "FramebufferAEnd is not the exclusive 32,000-byte end")
    require(EXPECTED["EXT_000e"][1] == framebuffer_a - 2 and
            EXPECTED["EXT_0024"][1] == framebuffer_b - 2,
            "Minus-two framebuffer aliases changed")
    require(EXPECTED["EXT_0010"][1] == framebuffer_a + 2,
            "FramebufferAPlus2 changed")
    require(EXPECTED["EXT_0011"][1] == framebuffer_a + 120,
            "Framebuffer A plane-3 base changed")
    require(EXPECTED["EXT_0012"][1] == framebuffer_a + 16 * 160 and
            EXPECTED["EXT_0026"][1] == framebuffer_b + 16 * 160,
            "Row-16 aliases changed")

    for name, (plane, row, x) in TITLE_COORDINATES.items():
        expected_address = framebuffer_a + row * 160 + plane * 40 + x // 8
        require(by_name[name]["address"] == expected_address,
                f"Title coordinate formula mismatch: {name}")

    require((0xFFFFFE4A + 2000) & 0xFFFFFFFF == 0x0000061A,
            "Signed disk-check address expression changed")
    require("A/B identify fixed allocations" in
            catalog["policy"]["physical_suffixes"],
            "Physical A/B ownership limit missing")
    require("not recovered author symbols" in
            catalog["policy"]["descriptive_names"],
            "Reconstructed-name disclaimer missing")

    return {
        "status": "PASS",
        "entries": len(entries),
        "runtime_labels": directive_counts["LABEL"],
        "external_symbols": directive_counts["SYMBOL"],
        "automatic_definitions_remaining": 0,
        "upstream_pre_normalization_artifacts": 4,
        "deliberately_unresolved": len(unresolved),
        "title_coordinate_aliases_checked": len(TITLE_COORDINATES),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT)
    args = parser.parse_args()
    try:
        print(json.dumps(validate(args.root.resolve()), indent=2))
        return 0
    except (ValueError, KeyError, TypeError, OSError, json.JSONDecodeError) as error:
        print("FAIL:", error, file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
