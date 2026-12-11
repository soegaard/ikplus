#!/usr/bin/env python3
"""Editorial contracts for the R40 round-result and high-score pass."""

from pathlib import Path
import json
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
GUIDE = (ROOT / "docs/round-results-and-highscores.md").read_text()
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())


class RoundHighScoreEditorialTests(unittest.TestCase):
    def test_revision_is_r40(self):
        self.assertIn("Source/reference edition R66", SOURCE[:500])

    def test_round_flow_is_named(self):
        self.assertIn("RESOLVE ONE FIGHT ROUND", SOURCE)
        self.assertIn("rank -> outcome -> continuation", GUIDE)

    def test_standings_are_slot_numbers(self):
        self.assertIn("Standings hold fighter slot numbers", SOURCE)
        self.assertIn("rank position as a fighter slot", GUIDE)

    def test_standings_key_is_exact(self):
        self.assertIn("round points, then two round-score BCD bytes", SOURCE)
        self.assertIn("round points;", GUIDE)
        self.assertIn("high round-score BCD byte", GUIDE)

    def test_standings_sort_is_stable(self):
        self.assertIn("Equal keys keep the earlier slot order.", SOURCE)
        self.assertIn("so the sort is stable", GUIDE)

    def test_ranked_human_mask_is_explained(self):
        self.assertIn("Pack them as bits 2, 1 and 0 of RankedHumanMask.", SOURCE)
        self.assertIn("bit 2 = first place is human", GUIDE)

    def test_outcome_byte_has_two_roles(self):
        self.assertIn("The high nibble selects the result message.", SOURCE)
        self.assertIn("The low three bits say which ranked human players continue.", SOURCE)

    def test_no_human_demo_message_is_explicit(self):
        self.assertIn("With no humans, replace the message with random AND 31", SOURCE)
        self.assertIn("random", GUIDE)
        self.assertIn("demonstration message", GUIDE)

    def test_tie_offsets_are_exact(self):
        for value in (0, 7, 14, 21):
            self.assertIn(str(value), GUIDE)
        self.assertIn("Use offsets 7, 14 and 21", SOURCE)

    def test_result_recovery_is_bounded(self):
        self.assertIn("Update and draw fighters for 100 service ticks", SOURCE)
        self.assertIn("does not promise that every recovery has", GUIDE)
        self.assertIn("finished.", GUIDE)

    def test_inactivity_uses_last_nonzero_move(self):
        self.assertIn("Inactivity uses the last nonzero translated move.", SOURCE)
        self.assertIn("not the joystick's current sampled value", GUIDE)

    def test_time_bonus_uses_first_place_slot(self):
        self.assertIn("Always award the score to FighterStandings[0].", SOURCE)
        self.assertIn("That is the first-place fighter slot", GUIDE)

    def test_continuation_mask_is_in_rank_order(self):
        self.assertIn("APPLY THE ROUND CONTINUATION MASK", SOURCE)
        self.assertIn("resolves each rank back to its fighter slot", GUIDE)

    def test_match_over_saves_initials_controller(self):
        self.assertIn("Copy the third-place fighter slot to InitialsPlayerSlot.", SOURCE)
        self.assertIn("uses that saved slot to choose the initials", GUIDE)
        self.assertIn("controller.", GUIDE)

    def test_highscore_rows_have_workspace(self):
        self.assertIn("Rows 0..49 are visible; row 50 is the insertion workspace.", SOURCE)
        self.assertIn("Row 50 is a temporary insertion workspace", GUIDE)

    def test_qualification_is_strict(self):
        self.assertIn("Qualify only when the candidate is strictly larger", SOURCE)
        self.assertIn("Equal score is rejected.", GUIDE)

    def test_zero_sum_bypass_is_not_or(self):
        self.assertIn("This is not an OR test", SOURCE)
        self.assertIn("some nonzero byte pairs can wrap to zero", GUIDE)

    def test_highscore_sort_is_stable_and_51_rows(self):
        self.assertIn("STABLE SORT OF 51 HIGH-SCORE ROWS", SOURCE)
        self.assertIn("for 1275 comparisons", GUIDE)

    def test_candidate_marker_travels_with_row(self):
        self.assertIn("A marker travels with the candidate through the stable sort.", SOURCE)
        self.assertIn("candidate marker", GUIDE)

    def test_initials_viewport_rules_are_complete(self):
        self.assertIn("Rows 0..5 start at row 0", SOURCE)
        self.assertIn("Rows 6..44 start at the candidate", SOURCE)
        self.assertIn("Rows 45..49 start at row 45", SOURCE)

    def test_initials_poses_are_direct(self):
        self.assertIn("These are direct pose writes; no animation move is selected.", SOURCE)
        self.assertIn("direct pose IDs", GUIDE)

    def test_browser_hides_workspace_row(self):
        self.assertIn("Workspace row 50 is never shown.", SOURCE)
        self.assertIn("displays only rows 0..49", GUIDE)

    def test_initials_use_fire_edge_and_dot_placeholder(self):
        self.assertIn("A fresh fire press accepts one glyph. Holding fire does not repeat.", SOURCE)
        self.assertIn("dot `$0C`", GUIDE)

    def test_r39_history_and_r40_authority_are_retained(self):
        self.assertTrue((ROOT / "docs/research-history/round-highscore-r39.json").is_file())
        self.assertIn("disassembly/annotations/editorial-round-highscore.cnf",
                      PLAN["additional_authorities"])
        self.assertIn("docs/research-history/round-highscore-r39.json",
                      PLAN["additional_history"])

    def test_packager_uses_current_release_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)


if __name__ == "__main__":
    unittest.main()
