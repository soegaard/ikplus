#!/usr/bin/env python3
"""Editorial contracts for the R41 music and sampled-sound pass."""

from pathlib import Path
import json
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
GUIDE = (ROOT / "docs/music-and-sound.md").read_text()
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())


class MusicAudioEditorialTests(unittest.TestCase):
    def test_current_revision_is_r42(self):
        self.assertIn("Source/reference edition R66", SOURCE[:500])

    def test_reader_chapter_exists(self):
        self.assertIn("# Music and sampled sound", GUIDE)

    def test_two_audio_systems_are_separate(self):
        self.assertIn("two related audio systems", GUIDE)
        self.assertIn("Sampled sound effects", GUIDE)
        self.assertIn("Background music", GUIDE)

    def test_vblank_order_is_explicit(self):
        self.assertIn("Promote one pending sampled effect, step music", SOURCE)
        self.assertIn("promote one pending effect", GUIDE)

    def test_delayed_pair_is_single_shared_state(self):
        self.assertIn("one mutable pair", SOURCE)
        self.assertIn("one shared pair", GUIDE)

    def test_request_latches_are_not_queues(self):
        self.assertIn("neither latch is a queue", SOURCE)
        self.assertIn("not a FIFO queue", GUIDE)

    def test_foreground_priority_is_stated(self):
        self.assertIn("The foreground latch has priority.", SOURCE)

    def test_copper_has_three_stages(self):
        self.assertIn("CopperAudioPhase selects the stop, start and finish stages.", SOURCE)
        self.assertIn("three times", GUIDE)

    def test_effect_ownership_ends_in_audio_interrupt(self):
        self.assertIn("The audio interrupt later", SOURCE)
        self.assertIn("releases ownership of channel 3.", SOURCE)

    def test_completion_count_rule_is_exact(self):
        self.assertIn("Only 2 becoming 1 keeps the effect active.", SOURCE)
        self.assertIn("Only an incoming value of 2 becomes 1", GUIDE)

    def test_music_gate_precedes_enable(self):
        self.assertIn("The optional timing gate runs before the playback-enable test.", SOURCE)

    def test_music_enable_does_not_reset_voices(self):
        self.assertIn("Enabling music does not reset voices.", SOURCE)

    def test_pose_sound_order_is_explicit(self):
        self.assertIn("The last nonnegative immediate ID wins.", SOURCE)
        self.assertIn("slots 2, 1 and 0", GUIDE)

    def test_pose_mask_is_not_contact(self):
        self.assertIn("Mask $4D means any of priority, reversible, hold or threat is enough.", SOURCE)
        self.assertIn("not a contact test", GUIDE)

    def test_effect_id_range_is_explicit(self):
        self.assertIn("IDs 0..17", SOURCE)
        self.assertIn("IDs 18 through 31 are rejected", GUIDE)

    def test_numeric_effect_names_are_not_invented(self):
        self.assertIn("The numeric effect ID is not an audible name.", SOURCE)

    def test_four_voice_bases_are_documented(self):
        for address in ("$D5D4", "$D612", "$D650", "$D68E"):
            self.assertIn(address, GUIDE)

    def test_voice_stride_is_62(self):
        self.assertIn("Records start at $D5D4,$D612,$D650,$D68E with stride $3E, not $40.", SOURCE)
        self.assertIn("62 bytes (`$3E`), not 64 bytes", GUIDE)

    def test_voice3_dummy_route_is_clear(self):
        self.assertIn("voice 3 still advances in software", SOURCE)
        self.assertIn("dummy RAM at `$FAF4`", GUIDE)

    def test_voice_duration_order_is_clear(self):
        self.assertIn("Duration 0 decodes the next event.", SOURCE)
        self.assertIn("Duration 1 finishes the note", SOURCE)

    def test_slide_equality_difference_is_retained(self):
        self.assertIn("For subtraction, equality clamps and stops", SOURCE)
        self.assertIn("For addition, equality continues", SOURCE)

    def test_modulation_order_is_clear(self):
        self.assertIn("APPLY PITCH MODULATION AFTER THE SLIDE", SOURCE)

    def test_envelope_hold_marker_is_clear(self):
        self.assertIn("$00FF is a hold marker: the cursor keeps the preceding value.", SOURCE)
        self.assertIn("`$00FF` holds the previous value", GUIDE)

    def test_note_and_rest_copy_is_not_overinterpreted(self):
        self.assertIn("No reader of +60 is identified.", SOURCE)
        self.assertIn("does not establish an audible purpose", GUIDE)

    def test_command_offsets_are_not_command_numbers(self):
        self.assertIn("they are not command numbers", SOURCE)
        self.assertIn("byte offsets, not command numbers", GUIDE)

    def test_zero_pattern_pointer_is_not_command_zero(self):
        self.assertIn("not command word $0000", SOURCE)
        self.assertIn("not command word `$0000`", GUIDE)

    def test_unresolved_words_remain_unresolved(self):
        self.assertIn("No decoded instruction reads either word", SOURCE)
        self.assertIn("MusicVoiceUnresolved58", GUIDE)
        self.assertIn("MusicVoiceUnresolved60", GUIDE)

    def test_history_and_authority_are_registered(self):
        self.assertIn("disassembly/annotations/editorial-music-audio.cnf",
                      PLAN["additional_authorities"])
        self.assertIn("docs/research-history/music-audio-r40.json",
                      PLAN["additional_history"])

    def test_history_file_exists(self):
        history = ROOT / "docs/research-history/music-audio-r40.json"
        self.assertTrue(history.is_file())
        self.assertEqual(json.loads(history.read_text())["baseline"], "R40")

    def test_packager_uses_current_release_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)

    def test_guide_has_no_release_chronology(self):
        self.assertNotRegex(GUIDE, r"\bR(?:6|9|16|17|18|22|40|41)\b")


if __name__ == "__main__":
    unittest.main()
