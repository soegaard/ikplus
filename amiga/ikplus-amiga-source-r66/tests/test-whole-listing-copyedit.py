#!/usr/bin/env python3
"""Release contracts for the R63 whole-listing technical copyedit."""

from __future__ import annotations

import hashlib
import json
from pathlib import Path
import re
import runpy
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from comment_layout import comment_groups
from source_edition import configured_comment_groups, config_identity, noncomment_identity

PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
STYLE = json.loads((ROOT / "docs/editorial-style.json").read_text())
HISTORY = json.loads(
    (ROOT / "docs/research-history/whole-listing-copyedit-r62.json").read_text()
)
BASELINE = json.loads((ROOT / "docs/editorial-baseline.json").read_text())
SOURCE = (ROOT / "source/ikplus.asm").read_text()
UPSTREAM = (ROOT / "disassembly/ikplus-annotated").read_text()
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
CHECKER = (ROOT / "tools/check-source.py").read_text()
GUIDE = (ROOT / "docs/whole-listing-technical-copyedit.md").read_text()
OLD_FRONT = (ROOT / "docs/research-history/source-front-matter-r62.txt").read_text()
VALIDATOR = runpy.run_path(str(ROOT / "tools/validate-editorial-style.py"))
RESULT = VALIDATOR["validate"](ROOT)
CONFIGURED = configured_comment_groups(ROOT)
TEXTS = [
    text
    for group in CONFIGURED.values()
    for text in group["banner"] + group["comments"]
]


class Tests(unittest.TestCase):
    def test_01_source_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:800])

    def test_02_plan_schema(self):
        self.assertEqual(PLAN["schema"], "ikplus-r63-editorial-comment-plan-v1")

    def test_03_style_schema(self):
        self.assertEqual(STYLE["schema"], "ikplus-r63-editorial-style-v1")

    def test_04_history_schema(self):
        self.assertEqual(HISTORY["schema"],
                         "ikplus-r63-whole-listing-copyedit-history-v1")

    def test_05_baseline_schema(self):
        self.assertEqual(BASELINE["schema"], "ikplus-r66-editorial-baseline-v1")

    def test_06_latest_revision(self):
        self.assertEqual(PLAN["latest_pass"]["revision"], "R63")

    def test_07_latest_topic(self):
        self.assertEqual(PLAN["latest_pass"]["topic"],
                         "Whole-listing technical copyedit")

    def test_08_latest_authority(self):
        self.assertEqual(PLAN["new_authority"], "all maintained annotation files")

    def test_09_latest_history(self):
        self.assertEqual(PLAN["history"],
                         "docs/research-history/whole-listing-copyedit-r62.json")

    def test_10_configured_anchor_count(self):
        self.assertEqual(len(CONFIGURED), 1873)

    def test_11_planned_anchor_count(self):
        self.assertEqual(len(PLAN["anchors"]), 1873)

    def test_12_range_count(self):
        self.assertEqual(len(PLAN["address_ranges"]), 1873)

    def test_13_ranges_are_unit_ranges(self):
        self.assertTrue(all(end == start + 1
                            for start, end in PLAN["address_ranges"]))

    def test_14_plan_matches_configuration(self):
        self.assertEqual({entry["address"] for entry in PLAN["anchors"]},
                         set(CONFIGURED))

    def test_15_previous_plan_count(self):
        self.assertEqual(STYLE["coverage"]["previous_plan_anchors"], 1376)

    def test_16_newly_planned_count(self):
        self.assertEqual(STYLE["coverage"]["newly_planned_configured_anchors"],
                         518)

    def test_17_previous_plan_only_count(self):
        self.assertEqual(STYLE["coverage"]["previous_plan_only_anchors_removed"],
                         21)

    def test_18_net_growth(self):
        self.assertEqual(STYLE["coverage"]["net_anchor_growth"], 497)

    def test_19_coverage_arithmetic(self):
        coverage = STYLE["coverage"]
        self.assertEqual(coverage["previous_plan_anchors"]
                         + coverage["newly_planned_configured_anchors"]
                         - coverage["previous_plan_only_anchors_removed"], 1873)

    def test_20_old_directive_line_count(self):
        self.assertEqual(STYLE["before"]["directive_lines"], 4729)

    def test_21_new_directive_line_count(self):
        self.assertEqual(STYLE["after"]["directive_lines"], 5182)

    def test_22_old_maximum_width(self):
        self.assertEqual(STYLE["before"]["maximum_line_length"], 168)

    def test_23_new_maximum_width(self):
        self.assertEqual(max(map(len, TEXTS)), 76)

    def test_24_old_overlong_line_count(self):
        self.assertEqual(STYLE["before"]["lines_over_76"], 836)

    def test_25_no_new_overlong_lines(self):
        self.assertFalse([text for text in TEXTS if len(text) > 76])

    def test_26_changed_anchor_count(self):
        self.assertEqual(STYLE["after"]["changed_anchors"], 1117)

    def test_27_headings_are_uppercase(self):
        self.assertTrue(all(not group["banner"] or
                            group["banner"][0] == group["banner"][0].upper()
                            for group in CONFIGURED.values()))

    def test_28_headings_have_no_terminal_punctuation(self):
        self.assertTrue(all(not group["banner"] or
                            not group["banner"][0].endswith((".", ":", ";"))
                            for group in CONFIGURED.values()))

    def test_29_no_old_meta_headings(self):
        text = "\n".join(TEXTS)
        self.assertNotIn("WHAT THE PLAYER SEES", text)
        self.assertNotIn("HOW THE DATA IS REPRESENTED", text)

    def test_30_terminology_framebuffer(self):
        self.assertNotRegex("\n".join(TEXTS), r"(?i)\b(?:frame|screen) buffers?\b")

    def test_31_terminology_drawing_buffer(self):
        self.assertNotRegex("\n".join(TEXTS), r"(?i)\bdraw buffers?\b")

    def test_32_terminology_bitplane(self):
        self.assertNotRegex("\n".join(TEXTS), r"(?i)\bbit planes?\b")

    def test_33_terminology_longword(self):
        self.assertNotRegex("\n".join(TEXTS), r"(?i)\blong words?\b")

    def test_34_dimensions_are_not_compact(self):
        self.assertNotRegex("\n".join(TEXTS), r"\b\d+[xX]\d+\b")

    def test_35_no_duplicate_explanations(self):
        self.assertEqual(RESULT["duplicate_explanations"], 0)

    def test_36_no_banned_terms(self):
        self.assertEqual(RESULT["banned_terms"], 0)

    def test_37_validator_passes(self):
        self.assertEqual(RESULT["status"], "PASS")

    def test_38_source_and_upstream_comments_are_synchronized(self):
        self.assertEqual(RESULT["anchors"], 1873)
        self.assertIn(0x600, comment_groups(SOURCE))
        self.assertIn(0x600, comment_groups(UPSTREAM))

    def test_39_source_noncomment_identity(self):
        self.assertEqual(noncomment_identity(SOURCE), {
            "lines": 39240,
            "sha256": "38c39291a032d07e3993230bdf9c1663217833e707a0c3d2e73e0b3126e260dc",
        })

    def test_40_upstream_noncomment_identity(self):
        self.assertEqual(noncomment_identity(UPSTREAM), {
            "lines": 37570,
            "sha256": "2a88a12a65ee257fbcd17e39f3bb453ac12a06507c11fb01085c90bd9806b095",
        })

    def test_41_configuration_identity(self):
        self.assertEqual(config_identity(ROOT), {
            "lines": 3008,
            "sha256": "7831c4ce018335fbd0aaa2897237f6002aab386b32187f50ae7d16ade56346bc",
        })

    def test_42_generated_equate_markers_survive(self):
        for marker in ("BEGIN MUSIC VOICE FIELD EQUATES",
                       "END MUSIC VOICE FIELD EQUATES",
                       "BEGIN TITLE PARTICLE EQUATES",
                       "END TITLE PARTICLE EQUATES",
                       "BEGIN PLANAR GEOMETRY EQUATES",
                       "END PLANAR GEOMETRY EQUATES"):
            self.assertIn(marker, SOURCE)

    def test_43_old_front_matter_is_preserved(self):
        self.assertIn("Source/reference edition R62", OLD_FRONT)
        self.assertEqual(hashlib.sha256(OLD_FRONT.encode()).hexdigest(),
                         "356e8465380631b61b8e64f4281bef5b2436d665ab7328e47780856b0b18b537")

    def test_44_current_front_matter_width(self):
        self.assertEqual(RESULT["front_matter_lines"], 70)
        self.assertIn("limited to 76 characters", SOURCE[:12000])

    def test_45_guide_records_scope_and_limits(self):
        self.assertIn("1,873 configured comment anchors", GUIDE)
        self.assertIn("It adds no emulator", GUIDE)
        self.assertIn("not a new gameplay investigation", GUIDE)

    def test_46_packager_includes_r63_tools_and_test(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('"validate-editorial-style.py"', PACKAGER)
        self.assertIn('"test-whole-listing-copyedit.py"', PACKAGER)

    def test_47_checker_registers_the_suite(self):
        self.assertIn('(\"test-whole-listing-copyedit.py\", 48)', CHECKER)

    def test_48_no_emulator_evidence_was_added(self):
        evidence = json.loads((ROOT / "docs/evidence-baseline.json").read_text())
        self.assertEqual(evidence["new_emulator_captures"], 0)
        self.assertEqual(BASELINE["assembled_sha256"],
                         "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d")


if __name__ == "__main__":
    unittest.main()
