#!/usr/bin/env python3
"""Editorial contracts for shared randomness and unresolved state."""
from pathlib import Path
import json
import re
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
GUIDE = (ROOT / "docs/randomness-and-unresolved-state.md").read_text()
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
HISTORY_PATH = ROOT / "docs/research-history/random-state-r48.json"
AUTHORITY_PATH = ROOT / "disassembly/annotations/editorial-random-unresolved-state.cnf"
AUTHORITY = AUTHORITY_PATH.read_text()


class RandomStateEditorialTests(unittest.TestCase):
    def test_current_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:500])

    def test_reader_chapter_exists(self):
        self.assertIn("# Shared randomness and unresolved state", GUIDE)

    def test_three_live_entry_points_are_separate(self):
        for name in ("RetailRandomByte", "AdvanceRetailRandomWord", "TitleRandomWord"):
            self.assertIn(f"`{name}`", GUIDE)

    def test_byte_wrapper_masks_the_complete_longword(self):
        self.assertIn("ANDI.L #$FF,D0", GUIDE)
        self.assertIn("every bit above bit 7 is cleared", GUIDE)
        self.assertIn("Mask the complete longword", SOURCE)

    def test_state_words_and_updates_are_exact(self):
        for value in ("$01B1", "$023B", "$02B3"):
            self.assertIn(value, GUIDE)
        self.assertRegex(SOURCE, r"ADDI\.W\s+#\$01b1,RandomStateA")
        self.assertRegex(SOURCE, r"ADDI\.W\s+#\$023b,RandomStateB")
        self.assertRegex(SOURCE, r"ADDI\.W\s+#\$02b3,RandomStateC")

    def test_session_reset_is_asymmetric(self):
        self.assertIn("resets the cursor", GUIDE)
        self.assertIn("does **not** restore the complete initial random state", GUIDE)
        self.assertIn("Starting a new session therefore resets the cursor", SOURCE)

    def test_exact_cursor_address_is_documented(self):
        self.assertIn("`$092E`", GUIDE)
        self.assertIn("RandomLookupCursor at $92E", SOURCE)

    def test_first_lookup_formula_is_documented(self):
        self.assertIn("$785C + s16(cursor)", GUIDE)
        self.assertIn("$785C+s16(cursor)", SOURCE)

    def test_second_lookup_uses_decimal_100(self):
        self.assertIn("$785C + 100 + s16", GUIDE)
        self.assertIn("decimal displacement 100 ($64)", SOURCE)

    def test_byte_operations_retain_the_high_byte(self):
        self.assertRegex(GUIDE, r"The high\s+byte of the cursor remains in D0\.W")
        self.assertIn("retain bits 8..15", SOURCE)

    def test_cursor_high_byte_is_subtracted(self):
        self.assertIn("(k >> 8)", GUIDE)
        self.assertIn("high byte of RandomLookupCursor", SOURCE)

    def test_signed_indexes_are_not_a_small_table(self):
        self.assertRegex(GUIDE, r"not restricted to a\s+256-byte table")
        self.assertIn("they are not a 256-byte table", SOURCE)

    def test_live_memory_is_read_after_state_updates(self):
        self.assertRegex(GUIDE, r"The state-word\s+stores happen before the reads")
        self.assertIn("both reads see current mutable memory", SOURCE)

    def test_interrupt_limit_is_stated(self):
        self.assertIn("no local interrupt exclusion", GUIDE)
        self.assertIn("no local interrupt exclusion", SOURCE)

    def test_bounded_choice_uses_two_masks(self):
        self.assertIn("sample AND 31", GUIDE)
        self.assertIn("sample AND 15", GUIDE)
        self.assertIn("same sample with a four-bit mask", SOURCE)

    def test_bounded_choice_is_not_remainder(self):
        self.assertIn("Replacing this routine with division or remainder", GUIDE)
        self.assertIn("This is not remainder", SOURCE)

    def test_zero_bound_cannot_finish(self):
        self.assertIn("A zero bound cannot produce an accepted value", GUIDE)
        self.assertIn("A zero bound cannot finish", SOURCE)

    def test_bounded_choice_return_flags_are_not_the_index(self):
        self.assertIn("condition codes describe the restored D0", GUIDE)
        self.assertIn("returned flags do not describe D1", SOURCE)

    def test_unresolved_low_state_fields_are_listed(self):
        for address in ("$062C..$062D", "$08DA", "$0903"):
            self.assertIn(address, GUIDE)

    def test_unresolved_scenery_fields_are_listed(self):
        for address in ("$1885A", "$1885B", "$1885C", "$1885D"):
            self.assertIn(address, GUIDE)

    def test_generic_random_read_does_not_assign_a_field_role(self):
        self.assertIn("does not establish that those bytes are owned", GUIDE)
        self.assertIn("does not establish a dedicated field consumer", SOURCE)

    def test_0903_is_not_named_as_map_minus_one(self):
        self.assertIn("is not evidence that", GUIDE)
        self.assertIn("this byte part of that map", SOURCE)

    def test_scenery_defaults_are_zero_but_remain_unresolved(self):
        self.assertIn("copies a loaded zero default", GUIDE)
        self.assertIn("all four loaded entries are zero", SOURCE)

    def test_residual_generator_is_separate(self):
        self.assertIn("title wrapper returns at `$2E9A`", GUIDE)
        self.assertIn("separate from the live title path", SOURCE)

    def test_residual_private_words_are_exact(self):
        self.assertIn("`$2E90`", GUIDE)
        self.assertIn("`$2E92`", GUIDE)
        self.assertIn("Private counter used only", SOURCE)
        self.assertIn("Private accumulator used only", SOURCE)

    def test_residual_reads_use_signed_indexes(self):
        self.assertIn("signed word indexes relative to `EffectSampleData`", GUIDE)
        self.assertIn("Signed D0.W can select bytes", SOURCE)
        self.assertIn("Signed D3.W independently selects", SOURCE)

    def test_residual_high_word_is_retained(self):
        self.assertIn("multiplication high word retained", GUIDE)
        self.assertIn("multiplication high word remains", SOURCE)

    def test_history_record_exists(self):
        data = json.loads(HISTORY_PATH.read_text())
        self.assertEqual(data["baseline"], "R48 source edition")
        self.assertEqual(len(data["addresses"]), 43)

    def test_new_pass_is_registered(self):
        self.assertEqual(PLAN["schema"], "ikplus-r63-editorial-comment-plan-v1")
        self.assertEqual(PLAN["latest_pass"]["revision"], "R63")
        self.assertEqual(PLAN["latest_pass"]["anchors"], 1873)
        self.assertIn(AUTHORITY_PATH.relative_to(ROOT).as_posix(),
                      PLAN["additional_authorities"])
        self.assertIn(HISTORY_PATH.relative_to(ROOT).as_posix(),
                      PLAN["additional_history"])
        self.assertEqual(len(PLAN["anchors"]), 1873)

    def test_package_metadata_and_authority_style(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)
        self.assertIn('"test-random-state-editorial.py"', PACKAGER)
        self.assertNotIn("WHAT THE PLAYER SEES", AUTHORITY)
        self.assertNotIn("HOW THE DATA IS REPRESENTED", AUTHORITY)
        self.assertNotRegex(GUIDE, r"\bR[0-9]+[a-z]?\b")


if __name__ == "__main__":
    unittest.main()
