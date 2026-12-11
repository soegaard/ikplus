#!/usr/bin/env python3
"""Editorial contracts for game modes, fight passes and round/session flow."""
from pathlib import Path
import json
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
GUIDE = (ROOT / "docs/game-modes-and-round-flow.md").read_text()
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
HISTORY = ROOT / "docs/research-history/game-flow-r45.json"
AUTHORITY = (ROOT / "disassembly/annotations/editorial-game-flow.cnf").read_text()


class GameFlowEditorialTests(unittest.TestCase):
    def test_current_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:500])

    def test_reader_chapter_exists(self):
        self.assertIn("# Game modes, fight passes and round flow", GUIDE)

    def test_mode_table_lists_all_handled_values(self):
        for value in (1, 3, 4, 5, 6, 7, 8):
            self.assertIn(f"| {value} |", GUIDE)

    def test_unhandled_modes_are_explicit(self):
        self.assertIn("Values 0, 2 and other bytes", GUIDE)
        self.assertIn("Values 0, 2 and other bytes have no service here", SOURCE)

    def test_dispatch_clears_contact_capture(self):
        self.assertIn("Clear both contact-mask capture switches", SOURCE)

    def test_fight_pass_order_is_explained(self):
        for phrase in ("Call `FightRoundContinues`", "update fighter slots 0, 1 and 2",
                       "Test fighter contacts", "Check for a pause request"):
            self.assertIn(phrase, GUIDE)

    def test_frame_is_published_before_contact(self):
        self.assertIn("published before contact is resolved", GUIDE)
        self.assertIn("publish the frame before contact", SOURCE)

    def test_finished_fight_selects_mode_three(self):
        self.assertIn("finished round selects mode 3", SOURCE)

    def test_pause_contract_uses_z(self):
        self.assertIn("Z=1 accepts, Z=0 keeps fighting", SOURCE)

    def test_round_continue_return_contract(self):
        self.assertIn("D0.W=1 with Z clear", SOURCE)
        self.assertIn("zero with Z set", SOURCE)

    def test_zero_clock_signed_gate(self):
        self.assertIn("0..19 and `$80..$FF`", GUIDE)
        self.assertIn("0..19 and $80..$FF", SOURCE)

    def test_six_and_seven_end_the_round(self):
        self.assertIn("ordinary stored values 6 and 7", SOURCE)
        self.assertIn("Stored value 7 is a", GUIDE)

    def test_round_cycle_is_not_ranking(self):
        self.assertIn("It does not rank the fighters", GUIDE)

    def test_round_cycle_clears_per_slot_state(self):
        for phrase in ("round score", "round points", "remembered nonzero move request"):
            self.assertIn(phrase, GUIDE)

    def test_pending_awards_are_shared(self):
        self.assertIn("pending-award bytes are shared", SOURCE)

    def test_no_human_test_uses_two_slots(self):
        self.assertIn("Only slots 0 and 1 count as human presence", SOURCE)

    def test_no_human_clears_nine_score_bytes(self):
        self.assertIn("all nine packed-BCD total-score bytes", GUIDE)
        self.assertIn("all nine bytes", SOURCE)

    def test_no_human_difficulty_rule(self):
        self.assertIn("signed result below 4", GUIDE)
        self.assertIn("replaced with 2", GUIDE)

    def test_round_clock_initial_and_reload_values(self):
        self.assertIn("divider 25", GUIDE)
        self.assertIn("reloads divider 50", GUIDE)
        self.assertIn("displayed time `$30`", GUIDE)

    def test_round_abcd_x_is_not_hidden(self):
        self.assertIn("incoming X flag", GUIDE)
        self.assertIn("does not clear X locally", SOURCE)

    def test_ai_configuration_precedes_bonus_counter(self):
        self.assertIn("before advancing the bonus counter", SOURCE)

    def test_bonus_requires_exact_three(self):
        self.assertIn("Only the exact value 3", SOURCE)

    def test_bonus_modes_are_five_and_seven(self):
        self.assertIn("mode 5 (ball)", SOURCE)
        self.assertIn("mode 7 (bomb)", SOURCE)

    def test_bonus_flag_is_normalized_and_toggled(self):
        self.assertIn("Keep only bit 0", SOURCE)
        self.assertIn("flip it for the following bonus", SOURCE)

    def test_bonus_difficulty_cap(self):
        self.assertIn("maximum difficulty 5", SOURCE)

    def test_start_tables_are_exact(self):
        self.assertIn("36, 80 and 120", GUIDE)
        self.assertIn("0,1,1", GUIDE)
        self.assertIn("0,0,1", GUIDE)

    def test_human_count_and_mask_are_distinct(self):
        self.assertIn("any nonzero byte increments", GUIDE)
        self.assertIn("only bit 0", GUIDE)

    def test_round_start_move_is_1c(self):
        self.assertIn("requested move `$1C`", GUIDE)
        self.assertIn("It does not draw", GUIDE)
        self.assertIn("pose. At the end", GUIDE)

    def test_session_start_order(self):
        for phrase in ("store mode 0", "reset sampled effects", "store fight mode 1",
                       "publish the prepared fight frame"):
            self.assertIn(phrase, GUIDE)

    def test_session_clear_span_is_exact(self):
        self.assertIn("exactly 828 bytes", GUIDE)
        self.assertIn("addresses `$0650`", GUIDE)
        self.assertIn("through `$098B` inclusive", GUIDE)

    def test_random_and_music_are_outside_session_clear(self):
        self.assertIn("shared random words", GUIDE)
        self.assertIn("music state", GUIDE)
        self.assertIn("outside the clear", GUIDE)

    def test_history_record_exists(self):
        data = json.loads(HISTORY.read_text())
        self.assertEqual(data["baseline"], "R45 source edition")
        self.assertEqual(len(data["addresses"]), 66)

    def test_game_flow_pass_remains_registered(self):
        self.assertIn("disassembly/annotations/editorial-game-flow.cnf",
                      PLAN["additional_authorities"])
        self.assertIn("docs/research-history/game-flow-r45.json",
                      PLAN["additional_history"])
        self.assertEqual(PLAN["r46_game_flow_anchors"], 66)

    def test_plan_population_grew(self):
        self.assertGreaterEqual(len(PLAN["anchors"]), 851)
        self.assertEqual(PLAN["r46_game_flow_anchors"], 66)

    def test_packager_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)

    def test_source_package_includes_this_suite(self):
        self.assertIn('"test-game-flow-editorial.py"', PACKAGER)

    def test_guide_has_no_release_chronology(self):
        self.assertNotRegex(GUIDE, r"\bR[0-9]+[a-z]?\b")

    def test_authority_uses_current_language(self):
        self.assertNotIn("WHAT THE PLAYER SEES", AUTHORITY)
        self.assertNotIn("HOW THE DATA IS REPRESENTED", AUTHORITY)
        self.assertIn("GAME MODE DISPATCH", AUTHORITY)
        self.assertIn("START A NEW FIGHT SESSION", AUTHORITY)


if __name__ == "__main__":
    unittest.main()
