#!/usr/bin/env python3
"""Editorial contracts for the mutable runtime-state declaration block."""
from pathlib import Path
import json
import re
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
UPSTREAM = reflow_aware((ROOT / "disassembly/ikplus-annotated").read_text())
GUIDE = (ROOT / "docs/runtime-state-layout.md").read_text()
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
AUTHORITY_PATH = ROOT / "disassembly/annotations/editorial-runtime-state.cnf"
AUTHORITY = AUTHORITY_PATH.read_text()
NAMING_AUTHORITY = (ROOT / "disassembly/annotations/editorial-naming-uncertainty.cnf").read_text()
HISTORY_PATH = ROOT / "docs/research-history/runtime-state-r51.json"


class RuntimeStateEditorialTests(unittest.TestCase):
    def test_current_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:500])

    def test_reader_chapter_exists(self):
        self.assertIn("# Runtime state layout", GUIDE)

    def test_three_persistence_regions_are_exact(self):
        for text in ("`$0608..$064F`", "`$0650..$098B`", "`$098E..$0ABF`"):
            self.assertIn(text, GUIDE)

    def test_session_clear_size_and_end_are_exact(self):
        self.assertIn("first byte of the 828-byte range", SOURCE)
        self.assertIn("$650 through $98B inclusive", SOURCE)

    def test_high_score_arrays_are_outside_session_clear(self):
        self.assertIn("high-score arrays begin", SOURCE)
        self.assertIn("$98E", SOURCE)
        self.assertIn("not part of that clear", SOURCE)

    def test_gap_before_high_scores_is_not_named_as_a_field(self):
        self.assertIn("`$098C..$098D` are not named", GUIDE)

    def test_reservation_directive_does_not_define_field_width(self):
        self.assertIn("uses `DS.W` or `DS.L` only to reserve", GUIDE)
        self.assertRegex(GUIDE, r"does not\s+by itself prove")

    def test_global_state_survives_the_session_clear(self):
        self.assertIn("survive the ordinary new-session clear", GUIDE)
        self.assertIn("outside the ordinary session clear", SOURCE)

    def test_timing_adjustment_name_is_conservative(self):
        self.assertIn("No dedicated nonzero writer is known", SOURCE)
        self.assertIn("do not name it as a video standard", SOURCE)
        self.assertNotIn("PAL/NTSC selector", SOURCE)

    def test_framebuffer_pointers_are_not_merged(self):
        self.assertIn("Do not treat them as one interchangeable screen pointer", SOURCE)

    def test_shared_scratch_has_no_single_persistent_meaning(self):
        self.assertIn("reused by unrelated services", SOURCE)
        self.assertIn("no single persistent meaning", SOURCE)

    def test_game_mode_and_slot_selectors_are_separate(self):
        for name in ("GameMode", "SequenceFighterSlot", "CurrentFighterSlot",
                     "ActingFighterSlot", "SharedScanIndex"):
            self.assertIn(name, GUIDE)

    def test_fighter_state_is_parallel_arrays(self):
        self.assertIn("parallel arrays, not records", SOURCE)
        self.assertIn("not three large fighter records", GUIDE)

    def test_fighter_x_unit_is_stated(self):
        self.assertIn("two-pixel units", SOURCE)

    def test_move_pose_flag_domains_are_separate(self):
        self.assertIn("A move ID is not", SOURCE)
        self.assertIn("a threat flag is not a collision result", SOURCE)

    def test_pair_geometry_and_contact_work_are_separate(self):
        self.assertIn("temporary state for one fighter-pair classification", GUIDE)
        self.assertIn("temporary state for one contact calculation", GUIDE)

    def test_round_points_and_scores_are_separate(self):
        self.assertIn("Round points, total score and award graphics are", SOURCE)
        self.assertIn("different systems", SOURCE)

    def test_score_layout_is_three_packed_bcd_bytes_per_fighter(self):
        self.assertIn("three-byte packed-BCD totals", SOURCE)
        self.assertIn("hundred-thousands / ten-thousands", GUIDE)
        self.assertIn("tens / units", GUIDE)

    def test_bonus_motion_is_split_8_8(self):
        self.assertIn("split 8.8 components", SOURCE)
        self.assertIn("They are not adjacent 16-bit fields", GUIDE)

    def test_bonus_object_slot_count_is_exact(self):
        self.assertIn("Each array has ten bytes", SOURCE)
        self.assertIn("object slot 0..9", SOURCE)

    def test_bomb_slots_and_fragments_are_exact(self):
        self.assertIn("Bombs use slots 0 and 1", SOURCE)
        self.assertIn("slots 2..5 and 6..9", SOURCE)

    def test_pointer_arrays_are_not_byte_fields(self):
        self.assertIn("Two arrays of ten longwords", SOURCE)
        self.assertIn("pointer arrays", SOURCE)

    def test_message_state_is_split_across_groups(self):
        self.assertIn("Scene-message state is split into several groups", GUIDE)
        self.assertIn("40-byte occupancy map", SOURCE)

    def test_title_and_keyboard_state_are_inside_session_clear(self):
        self.assertIn("All of these lie inside the ordinary session clear", GUIDE)

    def test_keyboard_history_widths_are_exact(self):
        self.assertIn("four-byte command signature", GUIDE)
        self.assertIn("five-byte history", GUIDE)

    def test_high_score_layout_is_six_parallel_arrays(self):
        self.assertIn("six parallel 51-byte arrays", GUIDE)
        self.assertIn("Row 50 is insertion workspace", GUIDE)

    def test_high_score_rows_move_together(self):
        self.assertIn("Sorting must move the same row in all six arrays", GUIDE)

    def test_active_vblank_counter_is_only_one_known_byte(self):
        self.assertIn("Known code increments only the byte at $7E0", SOURCE)
        self.assertIn("no three-longword counter structure is established", SOURCE)

    def test_authority_has_expected_anchor_count(self):
        addresses = re.findall(r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+)", AUTHORITY,
                               re.MULTILINE)
        self.assertEqual(len(set(addresses)), 45)
        self.assertRegex(NAMING_AUTHORITY,
                         r"(?m)^(?:BANNER|COMMENT) \$000903 ")

    def test_authority_uses_current_language(self):
        self.assertNotIn("WHAT THE PLAYER SEES", AUTHORITY)
        self.assertNotIn("HOW THE DATA IS REPRESENTED", AUTHORITY)
        self.assertNotRegex(GUIDE, r"\bR[0-9]+[a-z]?\b")

    def test_history_record_exists(self):
        data = json.loads(HISTORY_PATH.read_text())
        self.assertEqual(data["schema"], "ikplus-r52-runtime-state-history-v1")
        self.assertEqual(data["source_revision"], "R51")
        self.assertEqual(data["new_revision"], "R52")
        self.assertEqual(len(data["addresses"]), 46)

    def test_new_pass_is_registered(self):
        self.assertEqual(PLAN["schema"], "ikplus-r63-editorial-comment-plan-v1")
        self.assertEqual(PLAN["latest_pass"]["revision"], "R63")
        self.assertEqual(PLAN["latest_pass"]["anchors"], 1873)
        self.assertEqual(PLAN["latest_pass"]["topic"],
                         "Whole-listing technical copyedit")
        self.assertIn(AUTHORITY_PATH.relative_to(ROOT).as_posix(),
                      PLAN["additional_authorities"])
        self.assertIn(HISTORY_PATH.relative_to(ROOT).as_posix(),
                      PLAN["additional_history"])
        self.assertEqual(len(PLAN["anchors"]), 1873)

    def test_line_change_is_recorded(self):
        self.assertEqual(PLAN["r52_runtime_state_old_source_comment_lines"], 121)
        self.assertEqual(PLAN["r52_runtime_state_new_source_comment_lines"], 277)
        self.assertEqual(PLAN["r52_removed_directives"], 97)

    def test_package_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)
        self.assertIn('"test-runtime-state-editorial.py"', PACKAGER)

    def test_source_and_maintained_listing_both_have_state_heading(self):
        heading = "SESSION STATE CLEAR RANGE"
        self.assertIn(heading, SOURCE)
        self.assertIn(heading, UPSTREAM)


if __name__ == "__main__":
    unittest.main()
