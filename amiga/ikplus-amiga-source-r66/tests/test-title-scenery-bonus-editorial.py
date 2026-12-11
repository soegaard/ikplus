#!/usr/bin/env python3
"""Editorial contracts for the R42 title, scenery and bonus-game pass."""

from pathlib import Path
import json
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
GUIDE = (ROOT / "docs/title-scenery-and-bonus.md").read_text()
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
FLAT = " ".join(GUIDE.split())


class TitleSceneryBonusEditorialTests(unittest.TestCase):
    def test_current_revision_is_r42(self):
        self.assertIn("Source/reference edition R66", SOURCE[:500])

    def test_reader_chapter_exists(self):
        self.assertIn("# Title, scenery and bonus games", GUIDE)

    def test_title_has_two_cooperating_paths(self):
        self.assertIn("The title sequence uses two cooperating paths.", GUIDE)
        self.assertIn("RunTitlePresentation", GUIDE)
        self.assertIn("ServiceTitleVBlank", GUIDE)

    def test_title_counters_are_separate(self):
        self.assertIn("TitlePreviewFrame", GUIDE)
        self.assertIn("TitleStageTicks", GUIDE)

    def test_title_stage_table_domain_is_explicit(self):
        self.assertIn("slots 0 through 31", GUIDE)
        self.assertIn("Reaching index 32 marks the script finished", GUIDE)

    def test_title_move_and_pose_are_separate(self):
        self.assertIn("Active move and visible pose remain separate fields.", FLAT)

    def test_replica_buffer_sizes_are_exact(self):
        self.assertIn("160×40 one-bit pixels, 800 bytes", GUIDE)
        self.assertIn("80×20 one-bit pixels, 200 bytes", GUIDE)

    def test_title_particles_use_six_fraction_bits(self):
        self.assertIn("X and Y have six fraction bits", GUIDE)
        self.assertIn("different from the bonus objects'", GUIDE)

    def test_puzzle_is_ten_by_six(self):
        self.assertIn("10×6 grid of 60 tiles", GUIDE)

    def test_puzzle_strides_cover_all_tiles(self):
        self.assertIn("stride 7, 37, 13 or 17", GUIDE)
        self.assertIn("visits every destination exactly once", GUIDE)

    def test_palette_completion_requires_later_pass(self):
        self.assertIn("a later admitted pass with no differences", FLAT)

    def test_scenery_service_order_is_explicit(self):
        self.assertIn("restore old fish mark", GUIDE)
        self.assertIn("dispatch the current scenery event", GUIDE)

    def test_water_has_twenty_one_rows(self):
        self.assertIn("There are 21 water rows.", GUIDE)

    def test_event_zero_is_selector(self):
        self.assertIn("ID 0 is the event selector", GUIDE)

    def test_request_priority_is_explicit(self):
        self.assertIn("visitor → periscope → fish → birds", GUIDE)

    def test_bird_endpoint_rule_is_explicit(self):
        self.assertIn("without drawing at the endpoint", GUIDE)

    def test_crawler_draw_restore_counts_are_distinct(self):
        self.assertIn("draws four rows and restores five", GUIDE)

    def test_fish_pose_count_is_explicit(self):
        self.assertIn("20-pose jump", GUIDE)

    def test_leaf_history_ring_size_is_explicit(self):
        self.assertIn("16-address history ring", FLAT)

    def test_periscope_scripts_and_wake_are_separate(self):
        self.assertIn("one of eight scripts", GUIDE)
        self.assertIn("seven-frame wake", GUIDE)

    def test_stencil_alias_is_preserved(self):
        self.assertIn("intentionally defined at `$1A324`", GUIDE)
        self.assertIn("Preserve that alias exactly.", GUIDE)

    def test_ball_bonus_has_foreground_and_vblank_paths(self):
        self.assertIn("The ball bonus also has two paths.", GUIDE)
        self.assertIn("The VBlank path updates four ball slots", GUIDE)

    def test_ball_contact_order_is_explicit(self):
        self.assertIn("shield contact is handled before fighter-body contact", GUIDE)

    def test_ball_objects_use_split_eight_eight(self):
        self.assertIn("split 8.8 X/Y position and velocity", GUIDE)

    def test_ball_success_award_is_explicit(self):
        self.assertIn("awards 5,000 points", GUIDE)

    def test_bomb_bonus_has_ten_slots(self):
        self.assertIn("ten object slots", FLAT)

    def test_bomb_states_are_named_as_states(self):
        for name in ("Initial fuse wait", "Early fuse animation",
                     "Central explosion", "Moving fragment"):
            self.assertIn(name, GUIDE)

    def test_bomb_kick_uses_second_mask(self):
        self.assertIn("second collision bitmap", FLAT)

    def test_bomb_fragment_uses_first_mask(self):
        self.assertIn("first collision bitmap", FLAT)

    def test_kick_does_not_reset_fuse(self):
        self.assertIn("does not reset the fuse", GUIDE)

    def test_current_authority_and_history_are_registered(self):
        self.assertIn("disassembly/annotations/editorial-title-scenery-bonus.cnf",
                      PLAN["additional_authorities"])
        self.assertIn("docs/research-history/title-scenery-bonus-r41.json",
                      PLAN["additional_history"])

    def test_packager_uses_r42_release_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)


if __name__ == "__main__":
    unittest.main()
