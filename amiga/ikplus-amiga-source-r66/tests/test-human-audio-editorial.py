#!/usr/bin/env python3
"""Release contracts for the R66 ball/shield human-audio pass."""

from __future__ import annotations

import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "source/ikplus.asm").read_text()
CHAPTER = (ROOT / "docs/ball-shield-sound-design.md").read_text()
FLAT_CHAPTER = " ".join(CHAPTER.split())
EVIDENCE = json.loads((ROOT / "docs/ball-shield-audio-evidence.json").read_text())
BALL = (ROOT / "docs/ball-and-shield-bonus.md").read_text()
MUSIC = (ROOT / "docs/music-and-sound.md").read_text()
SAMPLES = (ROOT / "docs/effect-samples.md").read_text()
NAV = json.loads((ROOT / "docs/navigation-reference.json").read_text())
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
CHECKER = (ROOT / "tools/check-source.py").read_text()


class Tests(unittest.TestCase):
    def test_01_source_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:800])

    def test_02_chapter_title(self):
        self.assertTrue(CHAPTER.startswith("# Ball/shield bonus sound design\n"))

    def test_03_evidence_classes_are_explicit(self):
        for phrase in ("Code-established behavior", "Perceptual interpretation",
                       "Listening simulations"):
            self.assertIn(phrase, CHAPTER)

    def test_04_six_effect_ids_are_present(self):
        for effect_id in ("$03", "$0B", "$0D", "$0E", "$0F", "$11"):
            self.assertIn(effect_id, CHAPTER)

    def test_05_shield_control_is_silent(self):
        self.assertIn("Entry and shield control are quiet", CHAPTER)
        self.assertIn("moving the shield up or down", CHAPTER)

    def test_06_ordinary_deflection_uses_0f(self):
        self.assertIn("Ordinary deflection: `$0F`", CHAPTER)

    def test_07_kind7_deflection_uses_0b(self):
        self.assertIn("Graphic kind 7: `$0B`", CHAPTER)

    def test_08_floor_bounce_uses_03(self):
        self.assertIn("Floor bounces are selectively narrated", CHAPTER)
        self.assertIn("Effect `$03`", CHAPTER)

    def test_09_first_body_hit_uses_11(self):
        self.assertIn("first body contact immediately requests `$11`", CHAPTER)

    def test_10_pose_2e_maps_to_0d(self):
        self.assertIn("pose $2E queues effect $0D", CHAPTER)

    def test_11_pose_2a_maps_to_0e(self):
        self.assertIn("pose $2A queues effect $0E", CHAPTER)

    def test_12_shield_contact_priority_is_recorded(self):
        self.assertIn("tests shield overlap before fighter-body overlap", CHAPTER)

    def test_13_bounce_cooldown_is_ten(self):
        self.assertIn("impact cooldown becomes 10", CHAPTER)

    def test_14_deflection_cooldown_is_thirty(self):
        self.assertIn("deflection cooldown to 30", CHAPTER)

    def test_15_first_hit_cooldowns_are_fifty(self):
        self.assertIn("both cooldowns to 50", CHAPTER)

    def test_16_falling_shield_crossing_counts(self):
        for row in ("| 32 | 38–39 updates |", "| 53 | 34 updates |",
                    "| 74 | 29 updates |"):
            self.assertIn(row, CHAPTER)

    def test_17_first_shield_landing_is_silent(self):
        self.assertIn("first landing always occurs", FLAT_CHAPTER)
        self.assertIn("main thwack-and-cry performance", FLAT_CHAPTER)

    def test_18_later_body_contacts_use_03(self):
        self.assertIn("Later body contacts become comic bonks", CHAPTER)
        self.assertIn("later body contacts: $03", FLAT_CHAPTER)

    def test_19_mode5_period_formula(self):
        self.assertIn("420 - 2*BonusSpawnCount + (MasterVBlankTick & 7)", CHAPTER)

    def test_20_early_period_range(self):
        self.assertIn("period is 418 through 425", CHAPTER)

    def test_21_late_period_range(self):
        self.assertIn("period is 292 through 299", CHAPTER)

    def test_22_pitch_rise_range(self):
        self.assertIn("5.8–6.5 semitones", CHAPTER)

    def test_23_fixed_volume(self):
        self.assertIn("All effects use volume 64", CHAPTER)

    def test_24_no_position_panning(self):
        self.assertIn("no position-based stereo panning", FLAT_CHAPTER)

    def test_25_aud3_thins_music_voice_three(self):
        self.assertIn("Effects also thin the music", CHAPTER)
        self.assertIn("music voice 3", CHAPTER)

    def test_26_request_slots_are_not_queues(self):
        self.assertIn("Neither is a queue", CHAPTER)

    def test_27_success_has_no_dedicated_effect(self):
        self.assertIn("makes no dedicated sampled-effect request", FLAT_CHAPTER)

    def test_28_evidence_schema(self):
        self.assertEqual(EVIDENCE["schema"],
                         "ikplus-r66-ball-shield-audio-evidence-v1")

    def test_29_evidence_status(self):
        self.assertEqual(EVIDENCE["status"], "REFERENCED_SEPARATELY")

    def test_30_external_artifact_hash(self):
        self.assertEqual(EVIDENCE["artifact"]["sha256"],
                         "c507a655d75e615a7e607b0abf48d6d601925bdf3ee63d7bf4c53afb20446ee7")

    def test_31_external_artifact_size_and_members(self):
        self.assertEqual(EVIDENCE["artifact"]["bytes"], 1191064)
        self.assertEqual(EVIDENCE["artifact"]["members"], 27)

    def test_32_evidence_effect_id_inventory(self):
        self.assertEqual(EVIDENCE["effect_ids"],
                         ["$03", "$0B", "$0D", "$0E", "$0F", "$11"])

    def test_33_audio_files_are_external(self):
        self.assertEqual(EVIDENCE["source_archive_boundary"]["audio_files_bundled"], 0)

    def test_34_listener_is_external(self):
        self.assertIs(EVIDENCE["source_archive_boundary"]["interactive_listener_bundled"],
                      False)

    def test_35_simulations_are_not_captures(self):
        self.assertTrue(any("simulations" in item.lower()
                            for item in EVIDENCE["limits"]))

    def test_36_ball_chapter_links_sound_design(self):
        self.assertIn("[ball/shield bonus sound design](ball-shield-sound-design.md)", BALL)

    def test_37_music_chapter_links_sound_design(self):
        self.assertIn("[ball/shield bonus sound design](ball-shield-sound-design.md)", MUSIC)

    def test_38_sample_catalog_links_evidence(self):
        self.assertIn("[evidence record](ball-shield-audio-evidence.json)", SAMPLES)

    def test_39_navigation_links_both_subsystems(self):
        systems = {entry["id"]: entry for entry in NAV["subsystems"]}
        self.assertIn("ball-shield-sound-design.md", systems["ball-shield"]["guides"])
        self.assertIn("ball-shield-sound-design.md", systems["audio"]["guides"])

    def test_40_navigation_has_sound_route(self):
        routes = {entry["id"]: entry for entry in NAV["routes"]}
        self.assertIn("sound-design", routes)
        self.assertEqual(routes["sound-design"]["landmarks"],
                         ["RequestSoundEffect", "ProgramAudio3Sample",
                          "DispatchBonusBall", "QueueBonusReactionSound"])

    def test_41_source_tree_contains_no_wav(self):
        self.assertEqual(list(ROOT.rglob("*.wav")), [])

    def test_42_release_registration_and_root(self):
        self.assertIn('("test-human-audio-editorial.py", 42)', CHECKER)
        self.assertIn('"test-human-audio-editorial.py"', PACKAGER)
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)


if __name__ == "__main__":
    unittest.main()
