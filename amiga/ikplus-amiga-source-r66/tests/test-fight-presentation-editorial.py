#!/usr/bin/env python3
"""Editorial contracts for fight HUD, feedback, belts and floor shadows."""
from pathlib import Path
import json
import re
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
GUIDE = (ROOT / "docs/fight-hud-feedback-and-shadows.md").read_text()
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
AUTHORITY_PATH = ROOT / "disassembly/annotations/editorial-fight-presentation.cnf"
AUTHORITY = AUTHORITY_PATH.read_text()
HISTORY_PATH = ROOT / "docs/research-history/fight-presentation-r50.json"


class FightPresentationEditorialTests(unittest.TestCase):
    def test_current_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:500])

    def test_reader_chapter_exists(self):
        self.assertIn("# Fight HUD, feedback, belts and floor shadows", GUIDE)

    def test_presentation_is_separate_from_contact(self):
        self.assertIn("They do not decide", GUIDE)
        self.assertIn("These marks do not decide contact", SOURCE)
        self.assertIn("It does not change hit or score state", SOURCE)

    def test_round_and_time_are_bcd(self):
        self.assertIn("Round and time are packed BCD bytes", SOURCE)
        self.assertIn("leading zero is not suppressed", SOURCE)

    def test_status_labels_are_exact(self):
        for text in ("TIME=", "DEMO", "PAUSE"):
            self.assertIn(text, SOURCE)

    def test_pause_and_time_flash_use_different_clocks(self):
        self.assertIn("MasterVBlankTick bit 4", SOURCE)
        self.assertIn("RenderFrameCounter >> 2", SOURCE)
        self.assertIn("different clock", GUIDE)

    def test_low_time_boundary_is_stated(self):
        self.assertIn("below $06", SOURCE)
        self.assertIn("mode 1", SOURCE)

    def test_speed_table_has_five_choices(self):
        self.assertIn("Five longword pointers", SOURCE)
        self.assertIn("no local bounds check", SOURCE)

    def test_marker_order_and_decrement_are_stated(self):
        self.assertIn("Visit slots 1 then 0", SOURCE)
        self.assertIn("decrement first", SOURCE)

    def test_reaction_pose_set_is_exact(self):
        for pose in ("$27", "$2B", "$2F"):
            self.assertIn(pose, SOURCE)
        self.assertIn("five-step mark phase", SOURCE)

    def test_award_images_are_visual_only(self):
        self.assertIn("100, 200, 400, 500", SOURCE)
        self.assertIn("800 or 1000", SOURCE)
        self.assertIn("numerical score was updated earlier", SOURCE)

    def test_burst_pose_range_is_exact(self):
        self.assertIn("visible poses $28..$2A", SOURCE)
        self.assertIn("fixed Y=131", SOURCE)

    def test_belt_name_rows_are_fixed_width(self):
        self.assertIn("fixed eight-byte row", SOURCE)
        self.assertIn("no terminator", SOURCE)

    def test_belt_rank_ignores_low_score_byte(self):
        self.assertIn("tens/units byte is not part of belt ranking", SOURCE)

    def test_belt_threshold_equality_advances(self):
        self.assertIn("Equality advances", SOURCE)

    def test_signed_belt_boundary_is_retained(self):
        self.assertIn("$8000..$9999", SOURCE)
        self.assertIn("leave rank 0", SOURCE)

    def test_belt_colors_are_copper_data(self):
        self.assertIn("later used by the Copper", SOURCE)
        self.assertIn("no color register is written here", SOURCE)

    def test_floor_shadow_is_not_contact_mask(self):
        self.assertIn("They are not collision masks", GUIDE)
        self.assertIn("no clipping, restore record or contact capture", SOURCE)

    def test_shadow_clear_span_is_exact(self):
        self.assertIn("rows 192..199", SOURCE)
        self.assertIn("Clear ten longwords (40 bytes)", SOURCE)

    def test_shadow_slot_size_is_exact(self):
        self.assertIn("80-byte slot", SOURCE)
        self.assertIn("96 slots", SOURCE)

    def test_shadow_phase_domain_is_stated(self):
        self.assertIn("phases 0,2,..14", SOURCE)

    def test_shadow_footprint_is_exact(self):
        self.assertIn("80-BIT SHADOW ROW", SOURCE)
        self.assertIn("96-BIT FOOTPRINT", SOURCE)
        self.assertIn("destination words 1..5", SOURCE)

    def test_shadow_filter_rows_and_displacements(self):
        self.assertIn("Leave row 192 unchanged", SOURCE)
        self.assertIn("1,3,5,6,7,8,9 pixels", SOURCE)

    def test_filter_can_compound(self):
        self.assertIn("Repeated calls compound", SOURCE)

    def test_draw_pointer_is_reloaded(self):
        self.assertIn("reads DrawFramebufferPtr again", SOURCE)
        self.assertIn("does not enforce", SOURCE)

    def test_history_record_exists(self):
        data = json.loads(HISTORY_PATH.read_text())
        self.assertEqual(data["schema"], "ikplus-r51-fight-presentation-history-v1")
        self.assertEqual(data["baseline"], "R50 source edition")
        self.assertEqual(len(data["addresses"]), 62)

    def test_new_pass_is_registered(self):
        self.assertEqual(PLAN["schema"], "ikplus-r63-editorial-comment-plan-v1")
        self.assertEqual(PLAN["latest_pass"]["revision"], "R63")
        self.assertEqual(PLAN["latest_pass"]["anchors"], 1873)
        self.assertIn(AUTHORITY_PATH.relative_to(ROOT).as_posix(), PLAN["additional_authorities"])
        self.assertIn(HISTORY_PATH.relative_to(ROOT).as_posix(), PLAN["additional_history"])
        self.assertEqual(len(PLAN["anchors"]), 1873)

    def test_line_reduction_is_recorded(self):
        self.assertEqual(PLAN["r51_fight_presentation_old_source_comment_lines"], 253)
        self.assertEqual(PLAN["r51_fight_presentation_new_source_comment_lines"], 188)

    def test_package_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)
        self.assertIn('"test-fight-presentation-editorial.py"', PACKAGER)

    def test_authority_uses_current_language(self):
        self.assertNotIn("WHAT THE PLAYER SEES", AUTHORITY)
        self.assertNotIn("HOW THE DATA IS REPRESENTED", AUTHORITY)
        self.assertNotRegex(GUIDE, r"\bR[0-9]+[a-z]?\b")

    def test_no_contact_claim_for_threat_or_overlay(self):
        self.assertNotIn("threat means hit", GUIDE.lower())
        self.assertIn("display state that was decided elsewhere", GUIDE)

    def test_source_keeps_exact_shadow_instructions(self):
        self.assertRegex(SOURCE, r"MULU\s+#\$0050,D0")
        self.assertRegex(SOURCE, r"MOVE\.W\s+#\$0007,D6")


if __name__ == "__main__":
    unittest.main()
