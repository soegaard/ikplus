#!/usr/bin/env python3
"""Editorial contracts for fighter contact, reactions and scoring."""
from pathlib import Path
import json
import re
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
GUIDE = (ROOT / "docs/fighter-contact-and-scoring.md").read_text()
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
HISTORY_PATH = ROOT / "docs/research-history/fighter-contact-scoring-r47.json"
AUTHORITY_PATH = ROOT / "disassembly/annotations/editorial-fighter-contact-scoring.cnf"
AUTHORITY = AUTHORITY_PATH.read_text()


class ContactScoringEditorialTests(unittest.TestCase):
    def test_current_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:500])

    def test_reader_chapter_exists(self):
        self.assertIn("# Fighter contact, hit reactions and scoring", GUIDE)

    def test_pipeline_is_stated(self):
        self.assertIn("published fighter poses", GUIDE)
        self.assertIn("test six directed attacker/target pairs", GUIDE)
        self.assertIn("later animation update draws the reaction", GUIDE)

    def test_pair_reference_points_are_exact(self):
        self.assertIn("facing 0: X + 12", GUIDE)
        self.assertIn("nonzero facing: X + 28", GUIDE)

    def test_geometry_code_is_separate_from_distance(self):
        self.assertIn("geometry code from 0 through 7", GUIDE)
        self.assertIn("magnitude divided by four", GUIDE)

    def test_ten_attack_pose_table_is_exact(self):
        self.assertRegex(
            SOURCE,
            r"AttackPoseIds:\n\s*DC\.B\s+\$0E,\$10,\$12,\$14,\$15,\$1B,\$20,\$43,\$45,\$44",
        )

    def test_attack_parallel_tables_are_exact(self):
        self.assertIn("DC.B\t 34, 32, 30, 23, 26, 21, 34, 33, 28,  0", SOURCE)
        self.assertIn("DC.B\t$30,$20,$30,$10,$0C,$20,$03,$20,$20,$20", SOURCE)
        self.assertIn("DC.B\t  7,  6,  6,  5,  5,  6,  4,  6,  6,  6", SOURCE)

    def test_move_and_frame_flag_are_not_hit_gates(self):
        self.assertIn("Move IDs and frame flags do not index this family.", SOURCE)
        self.assertIn("AttackPoseIds stores ten pose IDs", SOURCE)
        self.assertIn("does not ask whether the move has the `THREAT` flag", GUIDE)

    def test_six_directed_pair_order_is_exact(self):
        for pair in ("2 → 0", "2 → 1", "1 → 0", "1 → 2", "0 → 1", "0 → 2"):
            self.assertIn(pair, GUIDE)

    def test_hold_counters_are_snapshotted(self):
        self.assertRegex(GUIDE, r"copies all three pose-hold counters to a\s+snapshot")
        self.assertIn("SNAPSHOT HOLD COUNTERS FOR THIS CONTACT PASS", SOURCE)

    def test_normal_hold_values_zero_and_one_pass(self):
        self.assertRegex(GUIDE, r"only 0 and 1 pass in normal\s+state")
        self.assertIn("only 0 or 1", SOURCE)

    def test_target_hit_class_is_the_rejection_gate(self):
        self.assertIn("A nonzero target hit class", GUIDE)
        self.assertIn("attacker's own hit class is not", GUIDE)

    def test_invalid_target_shape_rejects(self):
        self.assertIn("`$FF` rejects the target pose", GUIDE)
        self.assertIn("Any negative mapped byte rejects", SOURCE)

    def test_contact_shapes_are_not_pixel_masks(self):
        self.assertIn("They are not sprite masks", GUIDE)
        self.assertIn("uses geometry, not pixel masks", SOURCE)

    def test_pose20_attack2_substitutes_shape23(self):
        self.assertIn("target pose `$20`", GUIDE)
        self.assertIn("attack index 2 substitutes", GUIDE)
        self.assertIn("shape `$23`", GUIDE)

    def test_pose1a_geometry0_or7_substitutes_shape0(self):
        self.assertIn("target pose `$1A`", GUIDE)
        self.assertIn("geometry 0 or 7 substitutes", GUIDE)
        self.assertIn("shape 0", GUIDE)

    def test_shape_selection_does_not_change_visible_pose(self):
        self.assertRegex(GUIDE, r"do not alter the\s+visible artwork")
        self.assertIn("never replaces the target pose", SOURCE)

    def test_lane_bit_order_is_exact(self):
        self.assertIn("lane:  0   1   2   3   4   5", GUIDE)
        self.assertIn("bit:  $20 $10 $08 $04 $02 $01", GUIDE)

    def test_anchor_mirroring_formula_is_documented(self):
        self.assertIn("facing 0: attack X + attack offset", GUIDE)
        self.assertIn("nonzero facing: attack X + 40 - attack offset", GUIDE)

    def test_reach_formulas_and_inclusive_endpoints(self):
        for expression in ("A - T + W", "A - T", "T - A", "T - A + W"):
            self.assertIn(expression, GUIDE)
        self.assertIn("Both endpoints are included", GUIDE)
        self.assertIn("inclusive distance from zero through width", SOURCE)

    def test_hit_class_two_uses_geometry_one_or_six(self):
        self.assertIn("geometry 1 or 6 → hit class 2", GUIDE)
        self.assertIn("geometry 1 or 6 selects hit class 2", SOURCE)

    def test_score_graphic_and_recovery_tables_are_independent(self):
        self.assertIn("separate tables", GUIDE)
        self.assertIn("Two round points do not require twice the numerical score", SOURCE)

    def test_commit_order_is_explicit(self):
        expected = [
            "store the target hit class",
            "store the pending round-point increment",
            "add the packed-BCD numerical score",
            "add the round points and redraw pips",
            "initialize the target reaction move",
        ]
        for phrase in expected:
            self.assertIn(phrase, GUIDE)

    def test_reaction_descriptor_split_is_explicit(self):
        self.assertIn("bit 7", GUIDE)
        self.assertIn("low 7 bits", GUIDE)
        self.assertIn("reaction move ID", GUIDE)

    def test_reaction_pose_is_loaded_later(self):
        self.assertRegex(GUIDE, r"first\s+pose of the reaction is loaded on a later animation update")
        self.assertIn("first reaction pose is loaded by a later animation update", SOURCE)

    def test_round_points_are_separate_from_numerical_score(self):
        self.assertIn("Round points are not the numerical score", GUIDE)
        self.assertIn("Round points are separate from the packed-BCD numerical score", SOURCE)

    def test_round_point_clamp_is_signed(self):
        self.assertIn("`$07..$7F` with 7", GUIDE)
        self.assertIn("High-bit values are not clamped", GUIDE)
        self.assertIn("signed comparison after byte wrapping", SOURCE)

    def test_six_pips_display_values_six_and_seven(self):
        self.assertIn("Stored values 6 and 7 both fill all six cells", GUIDE)
        self.assertIn("Draw exactly six pip cells", SOURCE)

    def test_score_awards_use_packed_bcd_hundreds(self):
        self.assertIn("`$02` means 200", GUIDE)
        self.assertIn("`$10` means 1000", GUIDE)
        self.assertIn("PendingScoreHundredsBcd stores", SOURCE)

    def test_score_latch_skips_arithmetic_and_drawing(self):
        self.assertRegex(GUIDE, r"A nonzero\s+`ScoreAwardLatch` skips both arithmetic and drawing")
        self.assertIn("A nonzero", SOURCE)
        self.assertIn("ScoreAwardLatch skips the routine", SOURCE)

    def test_score_display_blanks_leading_zeroes_but_draws_last_digit(self):
        self.assertIn("Leading zeroes are blanked", GUIDE)
        self.assertRegex(GUIDE, r"sixth digit is always drawn")
        self.assertIn("blanking leading zeros but always drawing the", SOURCE)
        self.assertIn("last digit. The", SOURCE)

    def test_history_record_exists(self):
        data = json.loads(HISTORY_PATH.read_text())
        self.assertEqual(data["baseline"], "R47 source edition")
        self.assertEqual(len(data["addresses"]), 52)

    def test_new_pass_is_registered(self):
        self.assertEqual(PLAN["schema"], "ikplus-r63-editorial-comment-plan-v1")
        self.assertEqual(PLAN["latest_pass"]["revision"], "R63")
        self.assertEqual(PLAN["latest_pass"]["anchors"], 1873)
        self.assertIn(AUTHORITY_PATH.relative_to(ROOT).as_posix(), PLAN["additional_authorities"])
        self.assertIn(HISTORY_PATH.relative_to(ROOT).as_posix(), PLAN["additional_history"])
        self.assertEqual(len(PLAN["anchors"]), 1873)

    def test_package_metadata_and_authority_style(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)
        self.assertIn('"test-contact-scoring-editorial.py"', PACKAGER)
        self.assertNotIn("WHAT THE PLAYER SEES", AUTHORITY)
        self.assertNotIn("HOW THE DATA IS REPRESENTED", AUTHORITY)
        self.assertNotRegex(GUIDE, r"\bR[0-9]+[a-z]?\b")


if __name__ == "__main__":
    unittest.main()
