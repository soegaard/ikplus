#!/usr/bin/env python3
"""Editorial contracts for residual and diagnostic code."""
from pathlib import Path
import json
import re
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
GUIDE = (ROOT / "docs/residual-and-diagnostic-code.md").read_text()
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
AUTHORITY_PATH = ROOT / "disassembly/annotations/editorial-residual-reachability.cnf"
AUTHORITY = AUTHORITY_PATH.read_text()
HISTORY_PATH = ROOT / "docs/research-history/residual-reachability-r49.json"


class ResidualReachabilityEditorialTests(unittest.TestCase):
    def test_current_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:500])

    def test_reader_chapter_exists(self):
        self.assertIn("# Residual and diagnostic code", GUIDE)

    def test_residual_term_is_defined(self):
        self.assertIn("Residual does not mean proved dead", GUIDE)

    def test_absence_of_caller_is_not_impossibility(self):
        self.assertRegex(GUIDE, r"cannot be\s+excluded by a static search alone")

    def test_disk_check_is_outside_this_pass(self):
        self.assertIn("startup disk check remains deferred", GUIDE)

    def test_summary_lists_the_main_entries(self):
        for name in ("ResidualDrawTitleHistoryStrip", "ResidualKeyboardTickGate",
                     "ResidualDisplayFighterMask", "ResidualDisplaySecondMask",
                     "ResidualDrawHudHex32", "ResidualPatchPoseDataAndRestart"):
            self.assertIn(f"`{name}`", GUIDE)

    def test_title_strip_has_no_known_direct_caller(self):
        self.assertIn("No direct caller is known", SOURCE)

    def test_title_strip_passes_39(self):
        self.assertIn("Pass 39 rows", SOURCE)
        self.assertRegex(SOURCE, r"MOVE\.W\s+#\$0027,D4")

    def test_title_strip_dimensions_are_stated(self):
        self.assertIn("80-pixel-wide strip", GUIDE)
        self.assertIn("ten bytes per row for 39 rows", GUIDE)

    def test_keyboard_gate_signed_range_is_exact(self):
        self.assertIn("Only values 25..127", SOURCE)
        self.assertIn("Values `$80..$FF` are negative", GUIDE)

    def test_keyboard_gate_is_not_normal_path(self):
        self.assertIn("not part of the normal keyboard-command path", SOURCE)

    def test_mask_display_fixed_destinations_are_documented(self):
        self.assertIn("`$78A00`", GUIDE)
        self.assertIn("`$70A00`", GUIDE)

    def test_mask_display_rows_are_exact(self):
        self.assertIn("source row 112", GUIDE)
        self.assertIn("screen rows 16 through 95", GUIDE)

    def test_mask_display_palette_indices_are_exact(self):
        self.assertIn("producing palette index", SOURCE)
        self.assertIn("0 or 15. The routines do not publish", SOURCE)

    def test_mask_display_does_not_publish_a_buffer(self):
        self.assertIn("do not publish a new display buffer", SOURCE)

    def test_mask_copy_helper_contract_is_stated(self):
        self.assertIn("Inputs A0 packed 40-byte source rows", SOURCE)
        self.assertIn("A1 interleaved four-plane destination", SOURCE)
        self.assertIn("processes 80 rows", SOURCE)

    def test_second_mask_is_mode_dependent(self):
        self.assertIn("shield in ball mode", SOURCE)
        self.assertIn("kick strip in bomb mode", SOURCE)

    def test_hex_writer_widths_are_exact(self):
        for text in ("eight, four or two digits", "8 | 8", "4 | 4", "2 | 2"):
            self.assertIn(text, GUIDE if "|" in text else SOURCE)

    def test_hex_writer_keeps_leading_zeroes(self):
        self.assertIn("Leading zeros are kept", SOURCE)
        self.assertIn("leading-zero suppression", GUIDE)

    def test_hex_writer_maps_a_through_f(self):
        self.assertIn("indices 17..22 for A..F", SOURCE)

    def test_hex_writer_register_contract_is_stated(self):
        self.assertIn("D0 and D2 are preserved", SOURCE)
        self.assertIn("D1 advances", SOURCE)

    def test_hex_writer_has_no_known_external_caller(self):
        self.assertIn("No external caller is known", SOURCE)

    def test_patch_loop_has_96_entries(self):
        self.assertIn("For 96 entries", SOURCE)
        self.assertRegex(SOURCE, r"MOVE\.W\s+#\$005f,D7")

    def test_patch_uses_independent_word_subtractions(self):
        self.assertIn("Borrow is not carried", SOURCE)
        self.assertIn("not equivalent to", GUIDE)

    def test_patch_third_range_is_exact(self):
        self.assertIn("$4C224+4*i through $4C3A0", SOURCE)

    def test_patch_replaces_stack_and_erases_prefix(self):
        self.assertIn("Replace A7 with $528", SOURCE)
        self.assertIn("Ten CLR.L stores erase 40 bytes", SOURCE)

    def test_patch_jump_is_not_reset(self):
        self.assertIn("not a 68000 `RESET` instruction", GUIDE)

    def test_history_record_exists(self):
        data = json.loads(HISTORY_PATH.read_text())
        self.assertEqual(data["baseline"], "R49 source edition")
        self.assertEqual(len(data["addresses"]), 21)
        self.assertEqual(data["schema"], "ikplus-r50-residual-reachability-history-v1")

    def test_new_pass_is_registered(self):
        self.assertEqual(PLAN["schema"], "ikplus-r63-editorial-comment-plan-v1")
        self.assertEqual(PLAN["latest_pass"]["revision"], "R63")
        self.assertEqual(PLAN["latest_pass"]["anchors"], 1873)
        self.assertIn(AUTHORITY_PATH.relative_to(ROOT).as_posix(), PLAN["additional_authorities"])
        self.assertIn(HISTORY_PATH.relative_to(ROOT).as_posix(), PLAN["additional_history"])
        self.assertEqual(len(PLAN["anchors"]), 1873)

    def test_package_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)
        self.assertIn('"test-residual-reachability-editorial.py"', PACKAGER)

    def test_authority_and_guide_use_current_language(self):
        self.assertNotIn("WHAT THE PLAYER SEES", AUTHORITY)
        self.assertNotIn("HOW THE DATA IS REPRESENTED", AUTHORITY)
        self.assertNotRegex(GUIDE, r"\bR[0-9]+[a-z]?\b")


if __name__ == "__main__":
    unittest.main()
