#!/usr/bin/env python3
"""Editorial contracts for the R62 naming and uncertainty audit."""
from pathlib import Path
import json
import re
import runpy
import sys
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from source_edition import configured_labels
_AUDIT = runpy.run_path(str(ROOT / "tools/validate-naming-audit.py"))
validate = _AUDIT["validate"]
EXPECTED = _AUDIT["EXPECTED"]
TITLE_COORDINATES = _AUDIT["TITLE_COORDINATES"]

SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
UPSTREAM = reflow_aware((ROOT / "disassembly/ikplus-annotated").read_text())
GUIDE = (ROOT / "docs/naming-and-uncertainty.md").read_text()
CATALOG = json.loads((ROOT / "docs/naming-audit.json").read_text())
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
HISTORY = json.loads((ROOT / "docs/research-history/naming-uncertainty-r61.json").read_text())
AUTH = (ROOT / "disassembly/annotations/editorial-naming-uncertainty.cnf").read_text()
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
ENTRIES = CATALOG["entries"]
BY_NAME = {entry["new_name"]: entry for entry in ENTRIES}


class Tests(unittest.TestCase):
    def test_01_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:800])

    def test_02_plan_schema(self):
        self.assertEqual(PLAN["schema"], "ikplus-r63-editorial-comment-plan-v1")

    def test_03_latest_revision(self):
        self.assertEqual(PLAN["latest_pass"]["revision"], "R63")

    def test_04_latest_topic(self):
        self.assertEqual(PLAN["latest_pass"]["topic"], "Whole-listing technical copyedit")

    def test_05_latest_anchor_count(self):
        self.assertEqual(PLAN["latest_pass"]["anchors"], 1873)

    def test_06_latest_authority(self):
        self.assertEqual(PLAN["new_authority"],
                         "all maintained annotation files")

    def test_07_latest_history(self):
        self.assertEqual(PLAN["history"],
                         "docs/research-history/whole-listing-copyedit-r62.json")

    def test_08_total_anchor_population(self):
        self.assertEqual(len(PLAN["anchors"]), 1873)
        self.assertEqual(len(PLAN["address_ranges"]), 1873)

    def test_09_authority_label_population(self):
        self.assertEqual(len(re.findall(r"^LABEL ", AUTH, re.M)), 7)

    def test_10_authority_symbol_population(self):
        self.assertEqual(len(re.findall(r"^SYMBOL ", AUTH, re.M)), 35)

    def test_11_catalog_schema(self):
        self.assertEqual(CATALOG["schema"], "ikplus-naming-audit-v1")

    def test_12_catalog_population(self):
        self.assertEqual(len(ENTRIES), 42)

    def test_13_catalog_automatic_summary(self):
        self.assertEqual(CATALOG["summary"]["automatic_names_before"], 42)
        self.assertEqual(CATALOG["summary"]["automatic_names_after"], 0)

    def test_14_catalog_directive_summary(self):
        self.assertEqual(CATALOG["summary"]["runtime_labels"], 7)
        self.assertEqual(CATALOG["summary"]["external_symbols"], 35)

    def test_15_catalog_unresolved_summary(self):
        self.assertEqual(CATALOG["summary"]["deliberately_unresolved"], 6)

    def test_16_old_names_unique(self):
        self.assertEqual(len({entry["old_name"] for entry in ENTRIES}), 42)

    def test_17_new_names_unique(self):
        self.assertEqual(len({entry["new_name"] for entry in ENTRIES}), 42)

    def test_18_addresses_unique(self):
        self.assertEqual(len({entry["address"] for entry in ENTRIES}), 42)

    def test_19_audited_old_names_absent_from_source(self):
        for old in EXPECTED:
            self.assertNotRegex(SOURCE, rf"\b{re.escape(old)}\b")

    def test_20_audited_old_names_absent_from_upstream(self):
        for old in EXPECTED:
            self.assertNotRegex(UPSTREAM, rf"\b{re.escape(old)}\b")

    def test_21_source_has_no_automatic_definitions(self):
        self.assertNotRegex(SOURCE, r"(?m)^(?:LAB_[0-9A-Fa-f]+:|EXT_[0-9A-Fa-f]+\s+EQU\b)")

    def test_22_unresolved_names_are_explicit(self):
        names = {entry["new_name"] for entry in ENTRIES
                 if entry["confidence"] == "deliberately-unresolved"}
        self.assertEqual(names, {
            "UnresolvedStartupWord062C", "UnresolvedBonusByte08DA",
            "UnresolvedSessionByte0903", "UnresolvedSceneryByte1885A",
            "UnresolvedSceneryByte1885B", "UnresolvedSceneryByte1885C"})

    def test_23_scenery_default_name_is_producer_based(self):
        entry = BY_NAME["SceneryGroupDefaultByte"]
        self.assertEqual(entry["category"], "producer-based-storage")
        self.assertNotIn("resolved purpose", entry["limitation"])

    def test_24_contact_buffer_addresses(self):
        self.assertEqual([BY_NAME[name]["address"] for name in (
            "PrimaryContactMaskBufferA", "PrimaryContactMaskBufferB",
            "SecondaryContactMaskBufferA", "SecondaryContactMaskBufferB")],
            [0x66E20, 0x68E20, 0x6AE20, 0x6CE20])

    def test_25_title_capture_address(self):
        self.assertEqual(BY_NAME["TitlePreviewCaptureMaskBase"]["address"], 0x67FA0)

    def test_26_framebuffer_bases(self):
        self.assertEqual(BY_NAME["FramebufferA"]["address"], 0x70000)
        self.assertEqual(BY_NAME["FramebufferB"]["address"], 0x78000)

    def test_27_framebuffer_a_exclusive_end(self):
        self.assertEqual(BY_NAME["FramebufferAEnd"]["address"] -
                         BY_NAME["FramebufferA"]["address"], 32000)

    def test_28_minus_two_aliases(self):
        self.assertEqual(BY_NAME["FramebufferABaseMinus2"]["address"], 0x70000 - 2)
        self.assertEqual(BY_NAME["FramebufferBBaseMinus2"]["address"], 0x78000 - 2)

    def test_29_plus_two_alias(self):
        self.assertEqual(BY_NAME["FramebufferAPlus2"]["address"], 0x70000 + 2)

    def test_30_plane_three_base(self):
        self.assertEqual(BY_NAME["FramebufferAPlane3Base"]["address"], 0x70000 + 120)

    def test_31_row_sixteen_aliases(self):
        self.assertEqual(BY_NAME["FramebufferAPlane0Row16"]["address"],
                         0x70000 + 16 * 160)
        self.assertEqual(BY_NAME["FramebufferBPlane0Row16"]["address"],
                         0x78000 + 16 * 160)

    def test_32_title_coordinate_population(self):
        self.assertEqual(len(TITLE_COORDINATES), 12)

    def test_33_title_coordinate_formula(self):
        for name, (plane, row, x) in TITLE_COORDINATES.items():
            self.assertEqual(BY_NAME[name]["address"],
                             0x70000 + row * 160 + plane * 40 + x // 8)

    def test_34_foam_aliases_are_paired_across_screens(self):
        for a, b in (("FramebufferALeftFoamBase", "FramebufferBLeftFoamBase"),
                     ("FramebufferARightFoamBase", "FramebufferBRightFoamBase"),
                     ("FramebufferAPairedFoamBase", "FramebufferBPairedFoamBase"),
                     ("FramebufferAPairedFoamMirrorBase",
                      "FramebufferBPairedFoamMirrorBase")):
            self.assertEqual(BY_NAME[b]["address"] - BY_NAME[a]["address"], 0x8000)

    def test_35_signed_disk_expression(self):
        self.assertEqual((BY_NAME["StartupDiskCheckFailedMinus2000"]["address"] + 2000)
                         & 0xFFFFFFFF, 0x61A)

    def test_36_guide_disclaims_author_symbols(self):
        self.assertRegex(GUIDE, r"not recovered author\s+symbols")

    def test_37_guide_limits_a_b_ownership(self):
        self.assertRegex(GUIDE, r"A/B suffix identifies\s+physical storage only")

    def test_38_guide_explains_historical_names(self):
        self.assertIn("frozen provenance records", GUIDE)

    def test_39_history_schema_and_revisions(self):
        self.assertEqual(HISTORY["schema"], "ikplus-r62-naming-uncertainty-history-v1")
        self.assertEqual((HISTORY["source_revision"], HISTORY["new_revision"]),
                         ("R61", "R62"))

    def test_40_history_populations(self):
        self.assertEqual(HISTORY["old_rendered_comment_lines"], 64)
        self.assertEqual(HISTORY["new_rendered_comment_lines"], 76)
        self.assertEqual(len(HISTORY["removed_annotation_directives"]), 52)
        self.assertEqual(len(HISTORY["renames"]), 42)

    def test_41_validator(self):
        result = validate(ROOT)
        self.assertEqual(result["status"], "PASS")
        self.assertEqual(result["entries"], 42)

    def test_42_release_metadata_and_packaging(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)
        self.assertIn('"validate-naming-audit.py"', PACKAGER)
        self.assertIn('"test-naming-uncertainty-editorial.py"', PACKAGER)


if __name__ == "__main__":
    unittest.main()
