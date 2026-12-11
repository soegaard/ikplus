#!/usr/bin/env python3
"""Editorial contracts retained for the R39 computer-fighter pass."""

from pathlib import Path
import json
import re
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
GUIDE = (ROOT / "docs/fighter-ai.md").read_text()
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())


class AiEditorialTests(unittest.TestCase):
    def test_current_revision_is_current(self):
        self.assertIn("Source/reference edition R66", SOURCE[:500])

    def test_decision_entry_uses_simple_flow(self):
        self.assertIn("COMPUTER-FIGHTER DECISION ENTRY", SOURCE)
        self.assertIn("Then try a threat response or choose a proactive move.", SOURCE)

    def test_move_and_pose_are_separate(self):
        self.assertIn("Every selected table value is a move ID, not a pose ID.", SOURCE)

    def test_target_selection_is_not_nearest(self):
        self.assertIn("This is table selection, not a nearest-fighter search.", SOURCE)
        self.assertIn("It is not a nearest-fighter search.", GUIDE)

    def test_target_fallback_is_one_pass(self):
        self.assertIn("Do not test again.", SOURCE)
        self.assertIn("The replacement is not checked again.", GUIDE)

    def test_threat_is_not_hit_permission(self):
        self.assertIn("Threat bit $40 is an animation hint, not a hit result.", SOURCE)
        self.assertIn("It is **not** proof of contact", GUIDE)

    def test_threat_distance_and_hold_are_explicit(self):
        self.assertIn("target hold below 4 and q below 9", SOURCE)

    def test_restricted_moves_are_exact(self):
        self.assertIn("Moves $02, $05 and $06 first try a four-choice response.", SOURCE)
        self.assertIn("Moves `$02`, `$05` and `$06`", GUIDE)

    def test_response_and_initiative_random_order_is_separate(self):
        self.assertIn("A negative selector skips the threshold but still consumes the draw.", SOURCE)
        self.assertIn("A negative initiative selector returns without a random draw.", SOURCE)

    def test_idle_shortcut_is_explicit(self):
        self.assertIn("Idle count 48 or more bypasses the initiative random test.", SOURCE)

    def test_proactive_distance_ranges_are_explicit(self):
        self.assertIn("Facing away: q<8 close list, 8..11 move $0E, q>=12 far list.", SOURCE)
        self.assertIn("Facing toward: q>=10 far list; q<10 uses a distance row.", SOURCE)

    def test_close_row_counts_are_exact(self):
        self.assertIn("12,10,8,8,6,6", SOURCE)
        self.assertIn("12, 10, 8, 8, 6 or 6", GUIDE)

    def test_random_helper_preserves_two_stage_mask(self):
        self.assertIn("Draw one byte and try sample AND 31. If rejected, try the same sample", SOURCE)
        self.assertIn("AND 15. Draw another byte only when both candidates reach the bound.", SOURCE)
        self.assertIn("only after a second rejection draws again", GUIDE)

    def test_selected_move_does_not_draw_immediately(self):
        self.assertIn("No pose is loaded or drawn until the later animation update.", SOURCE)

    def test_move_28_overlap_is_kept(self):
        self.assertIn("OVERLAPPING RESPONSE-CLASS AND MOVE-LIST BYTES", SOURCE)
        self.assertIn("Move `$28` can have threat bit `$40`", GUIDE)

    def test_ai_history_is_preserved(self):
        history = ROOT / "docs/research-history/fighter-ai-r38.json"
        self.assertTrue(history.is_file())
        self.assertEqual(json.loads(history.read_text())["baseline"], "R38")

    def test_ai_authority_is_retained_in_plan(self):
        self.assertIn("disassembly/annotations/editorial-fighter-ai.cnf",
                      PLAN["additional_authorities"])
        self.assertIn("docs/research-history/fighter-ai-r38.json",
                      PLAN["additional_history"])

    def test_packager_uses_current_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)

    def test_guide_has_no_release_chronology(self):
        self.assertNotRegex(GUIDE, r"\bR(?:3|6|11|38|39)\b")


if __name__ == "__main__":
    unittest.main()
