#!/usr/bin/env python3
"""Editorial contracts for scene messages, auxiliary text and localization."""
from pathlib import Path
import json
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
GUIDE = (ROOT / "docs/messages-and-localization.md").read_text()
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
HISTORY = ROOT / "docs/research-history/messages-localization-r46.json"
AUTHORITY = (ROOT / "disassembly/annotations/editorial-messages-localization.cnf").read_text()
STATIC_AUTHORITY = (ROOT / "disassembly/annotations/editorial-static-tables.cnf").read_text()


class MessagesLocalizationEditorialTests(unittest.TestCase):
    def test_current_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:500])

    def test_reader_chapter_exists(self):
        self.assertIn("# Scene messages, auxiliary text and language tables", GUIDE)

    def test_two_message_systems_are_separate(self):
        self.assertIn("two different message systems", GUIDE)
        self.assertIn("Do not decode one system with the other system's rules", GUIDE)

    def test_scene_message_negative_id_suppresses(self):
        self.assertIn("A negative value means", GUIDE)
        self.assertIn("message should be shown", GUIDE)
        self.assertIn("negative requested ID suppresses the message", SOURCE)

    def test_unchanged_scene_id_keeps_placement(self):
        self.assertIn("without choosing a new position", GUIDE)
        self.assertIn("keeps the existing placement", SOURCE)

    def test_scene_id_gate_is_zero_through_39(self):
        self.assertIn("For IDs 0..39", GUIDE)
        self.assertIn("IDs 40 and above restore/suppress", SOURCE)

    def test_message_width_includes_panel_borders(self):
        self.assertIn("add two border cells", GUIDE)
        self.assertIn("Width includes both panel-border cells", SOURCE)

    def test_panel_text_pointer_and_speaker_are_separate(self):
        self.assertIn("separate drawing", GUIDE)
        self.assertIn("operations", GUIDE)
        self.assertIn("Drawing the panel, text and speaker", SOURCE)

    def test_placement_uses_40_columns(self):
        self.assertIn("40-column grid", GUIDE)
        self.assertIn("40-byte occupancy map", SOURCE)

    def test_placement_uses_half_open_fighter_intervals(self):
        self.assertIn("half-open interval", GUIDE)
        self.assertIn("exclusive end", SOURCE)

    def test_first_longest_run_is_left_biased(self):
        self.assertIn("longest zero run", GUIDE)
        self.assertIn("left-biased", GUIDE)
        self.assertIn("first longest free run", SOURCE)

    def test_normal_speaker_footprint_is_six_columns(self):
        self.assertIn("six-column speaker footprint", GUIDE)
        self.assertIn("at least six cells uses normal centering", SOURCE)

    def test_mode_six_uses_fixed_speaker_column(self):
        self.assertIn("speaker column 34", GUIDE)
        self.assertIn("fixed column 34", SOURCE)

    def test_narrow_run_limit_is_explicit(self):
        self.assertIn("ordinary-play execution", GUIDE)

    def test_speaker_borrows_only_visible_slot_zero_fields(self):
        self.assertIn("borrowing fighter slot 0's visible pose", GUIDE)
        self.assertIn("does not select a fighter move", GUIDE)

    def test_speaker_phase_sequence_is_exact(self):
        self.assertIn("$46, $47, $48, $47", GUIDE)

    def test_decoration_budget_is_not_a_timer(self):
        self.assertIn("not a frame timer", GUIDE)
        self.assertIn("allocation budget counts new marks", SOURCE)

    def test_scene_ranked_name_tokens_are_documented(self):
        for token in ("`$0A`", "`$0B`", "`$0C`"):
            self.assertIn(token, GUIDE)
        self.assertIn("ranked fighter", GUIDE)

    def test_scene_bytecode_limit_is_80_bytes(self):
        self.assertIn("byte offset reaches `$80`", GUIDE)
        self.assertIn("Stop if the byte offset reaches $80", SOURCE)

    def test_scene_height_controls_are_separate(self):
        self.assertIn("`$9A`", GUIDE)
        self.assertIn("`$9E`", GUIDE)
        self.assertIn("double-height", GUIDE)

    def test_scene_umlaut_byte_is_skipped(self):
        self.assertIn("Encoded byte `$5F` is therefore skipped", GUIDE)
        self.assertIn("$5F is skipped", SOURCE)

    def test_ranked_names_use_standings_then_slot(self):
        self.assertIn("first read `FighterStandings`", GUIDE)
        self.assertIn("actual fighter", GUIDE)

    def test_auxiliary_id_is_masked_to_five_bits(self):
        self.assertIn("masks the message ID to five bits", GUIDE)
        self.assertIn("five-bit mask permits IDs 0..31", SOURCE)

    def test_auxiliary_0a_is_not_ranked_name(self):
        self.assertIn("auxiliary `$0A` advances ten cells", GUIDE)
        self.assertIn("not the ranked-name token", GUIDE)

    def test_auxiliary_row_step_is_40_cells(self):
        self.assertIn("Add 40 cells to the row base", GUIDE)
        self.assertIn("next 40-cell row", SOURCE)

    def test_auxiliary_belt_tokens_are_documented(self):
        self.assertIn("`$9F`", GUIDE)
        self.assertIn("player slot 0", GUIDE)
        self.assertIn("`$A0`", GUIDE)
        self.assertIn("player slot 1", GUIDE)

    def test_english_auxiliary_table_range_is_explicit(self):
        self.assertIn("25 nonzero pointers", GUIDE)
        self.assertIn("IDs 25..31", GUIDE)
        self.assertIn("32..40 are stored", SOURCE)

    def test_special_id_24_is_not_claimed_as_normal_text(self):
        self.assertIn("writes through the loaded image", GUIDE)
        self.assertIn("normal text effect", GUIDE)
        self.assertIn("PRESERVE THE ORIGINAL CODE", AUTHORITY)

    def test_unreferenced_must_be_typed_string_is_separate(self):
        self.assertIn("MUST BE TYPED 4 TIMES", GUIDE)
        self.assertIn("No pointer", GUIDE)

    def test_language_word_is_zero_english_nonzero_german(self):
        self.assertIn("Zero selects English", GUIDE)
        self.assertIn("nonzero value selects German", GUIDE)
        self.assertIn("Zero selects the English tables", SOURCE)

    def test_scene_tables_store_42_but_gate_accepts_40(self):
        self.assertIn("both languages store 42 pointers", GUIDE)
        self.assertIn("accepts IDs 0..39", GUIDE)

    def test_german_auxiliary_table_has_only_24_pointers(self):
        self.assertIn("only IDs 0..3 have separate German streams", GUIDE)
        self.assertIn("table ends after 24", GUIDE)
        self.assertIn("pointers, but the five-bit selector", GUIDE)
        self.assertIn("The table has no null padding or terminator.", SOURCE)

    def test_german_belt_umlaut_uses_small_font(self):
        self.assertIn("German belt names use 24 fixed records", GUIDE)
        self.assertIn("encoded `$5F` does draw the umlaut", GUIDE)

    def test_history_record_exists(self):
        data = json.loads(HISTORY.read_text())
        self.assertEqual(data["baseline"], "R46 source edition")
        self.assertEqual(len(data["addresses"]), 80)

    def test_new_pass_is_registered(self):
        self.assertIn("disassembly/annotations/editorial-messages-localization.cnf",
                      PLAN["additional_authorities"])
        self.assertIn("docs/research-history/messages-localization-r46.json",
                      PLAN["additional_history"])
        self.assertEqual(PLAN["latest_pass"]["revision"], "R63")
        self.assertEqual(PLAN["latest_pass"]["anchors"], 1873)

    def test_plan_population(self):
        self.assertEqual(len(PLAN["anchors"]), 1873)
        self.assertEqual(PLAN["r47_messages_localization_anchors"], 80)

    def test_packager_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)

    def test_source_package_includes_this_suite(self):
        self.assertIn('"test-messages-localization-editorial.py"', PACKAGER)

    def test_guide_has_no_release_chronology(self):
        self.assertNotRegex(GUIDE, r"\bR[0-9]+[a-z]?\b")

    def test_authority_uses_current_language(self):
        self.assertNotIn("WHAT THE PLAYER SEES", AUTHORITY)
        self.assertNotIn("HOW THE DATA IS REPRESENTED", AUTHORITY)
        self.assertIn("UPDATE AND DRAW THE CURRENT SCENE MESSAGE", AUTHORITY)
        self.assertIn("INTERPRET ONE AUXILIARY MESSAGE", AUTHORITY)
        self.assertIn("GERMAN AUXILIARY MESSAGE POINTERS: 24 LONGWORDS", STATIC_AUTHORITY)


if __name__ == "__main__":
    unittest.main()
