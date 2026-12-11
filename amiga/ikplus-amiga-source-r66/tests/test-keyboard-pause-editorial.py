#!/usr/bin/env python3
"""Editorial contracts for physical input, global commands and pause."""
from pathlib import Path
import json
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
GUIDE = (ROOT / "docs/keyboard-input-and-pause.md").read_text()
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
HISTORY = ROOT / "docs/research-history/keyboard-pause-r44.json"
AUTHORITY = (ROOT / "disassembly/annotations/editorial-keyboard-pause.cnf").read_text()


class KeyboardPauseEditorialTests(unittest.TestCase):
    def test_current_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:500])

    def test_reader_chapter_exists(self):
        self.assertIn("# Keyboard input, global commands and pause", GUIDE)

    def test_input_layers_are_separate(self):
        self.assertIn("physical keyboard or joystick state", GUIDE)
        self.assertIn("translated game codes", GUIDE)
        self.assertIn("global command service or fighter-input service", GUIDE)

    def test_keyboard_codes_are_not_ascii(self):
        self.assertIn("not ASCII", GUIDE)
        self.assertIn("not ASCII", SOURCE)

    def test_release_bit_is_documented(self):
        self.assertIn("Bit 7 means release", GUIDE)
        self.assertIn("Bit 7 then marks", SOURCE)

    def test_five_byte_history_and_four_byte_pack(self):
        self.assertIn("five translated bytes", GUIDE)
        self.assertIn("bytes 3,2,1,0", GUIDE)
        self.assertIn("History byte 4 is retained but is not part", GUIDE)

    def test_keyboard_tail_always_polls_joysticks(self):
        self.assertIn("All paths through `PollKeyboardAndJoysticks`", GUIDE)
        self.assertIn("Every path through PollKeyboardAndJoysticks arrives here", SOURCE)

    def test_cia_control_byte_is_not_restored(self):
        self.assertIn("not saved or restored", GUIDE)
        self.assertIn("old CRA value", SOURCE)

    def test_controller_slot_order_is_explicit(self):
        self.assertIn("JOY0DAT", GUIDE)
        self.assertIn("player slot 1", GUIDE)
        self.assertIn("JOY1DAT", GUIDE)
        self.assertIn("player slot 0", GUIDE)

    def test_command_service_order_is_present(self):
        for phrase in ("bonus-mode parity gate", "pack recent key history",
                       "repeat-delay gate", "game-start requests"):
            self.assertIn(phrase, GUIDE)

    def test_freeze_is_not_pause(self):
        self.assertIn("Freeze is not pause", GUIDE)
        self.assertIn("separate from game mode 6", GUIDE)

    def test_speed_key_population(self):
        self.assertIn("F6..F10", GUIDE)
        self.assertIn("speed indices 0..4", GUIDE)
        self.assertIn("not a sixth key", SOURCE)

    def test_scenery_commands_are_requests(self):
        self.assertIn("does not draw the event immediately", GUIDE)
        self.assertIn("do not draw an event immediately", SOURCE)

    def test_extra_music_is_not_persistent_speed(self):
        self.assertIn("does not set a permanent music-speed option", GUIDE)
        self.assertIn("sets no persistent speed option", SOURCE)

    def test_auxiliary_signature_count(self):
        self.assertIn("twenty", GUIDE)
        self.assertIn("packed key signatures", GUIDE)
        self.assertIn("twenty longwords", SOURCE)

    def test_auxiliary_sentinel_is_outside_scan(self):
        self.assertIn("not part of the counted scan", GUIDE)
        self.assertIn("counted scan never reads it", SOURCE)

    def test_only_two_reset_weights_are_one(self):
        self.assertIn("Only message IDs 5 and 6", GUIDE)
        self.assertIn("Only IDs 5 and 6", SOURCE)

    def test_music_and_effect_toggles_are_separate(self):
        self.assertIn("F3 toggles music playback", GUIDE)
        self.assertIn("F4 toggles sampled sound effects", GUIDE)
        self.assertIn("independently of the music-enable byte", GUIDE)

    def test_restart_is_deferred_to_vblank(self):
        self.assertIn("not restart the foreground immediately", GUIDE)
        self.assertIn("VBlank later builds an exception", GUIDE)
        self.assertIn("VBlank later builds an exception", SOURCE)

    def test_pause_return_contract_uses_z(self):
        self.assertIn("returns acceptance in the Z flag", GUIDE)
        self.assertIn("Z=1 accepted, Z=0 rejected", SOURCE)

    def test_pause_does_not_restore_full_state(self):
        self.assertIn("does not preserve a complete frozen fight state", GUIDE)
        self.assertIn("old animation cursors", SOURCE)

    def test_residual_tick_gate_is_not_normal_flow(self):
        self.assertIn("has no known", GUIDE)
        self.assertIn("incoming edge", GUIDE)
        self.assertIn("It is not part of the normal keyboard-command path", SOURCE)

    def test_history_record_exists(self):
        data = json.loads(HISTORY.read_text())
        self.assertEqual(data["baseline"], "R44 source edition")
        self.assertEqual(len(data["addresses"]), 61)

    def test_keyboard_pause_pass_is_retained(self):
        self.assertIn("disassembly/annotations/editorial-keyboard-pause.cnf",
                      PLAN["additional_authorities"])
        self.assertIn("docs/research-history/keyboard-pause-r44.json",
                      PLAN["additional_history"])

    def test_keyboard_pause_population_is_retained(self):
        self.assertEqual(PLAN["r45_keyboard_pause_anchors"], 61)

    def test_packager_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)

    def test_source_package_includes_this_suite(self):
        self.assertIn('"test-keyboard-pause-editorial.py"', PACKAGER)

    def test_guide_has_no_release_chronology(self):
        self.assertNotRegex(GUIDE, r"\bR[0-9]+[a-z]?\b")

    def test_authority_uses_current_language(self):
        self.assertNotIn("WHAT THE PLAYER SEES", AUTHORITY)
        self.assertNotIn("HOW THE DATA IS REPRESENTED", AUTHORITY)
        self.assertIn("SERVICE GLOBAL KEYBOARD COMMANDS", AUTHORITY)


if __name__ == "__main__":
    unittest.main()
