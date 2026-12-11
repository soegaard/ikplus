#!/usr/bin/env python3
"""Editorial contracts for Copper display programs and palette patches."""
from pathlib import Path
import json
import re
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
UPSTREAM = reflow_aware((ROOT / "disassembly/ikplus-annotated").read_text())
GUIDE = (ROOT / "docs/copper-display-and-palettes.md").read_text()
MODEL = json.loads((ROOT / "docs/display-copper.json").read_text())
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
CHECKER = (ROOT / "tools/check-source.py").read_text()
AUTHORITY_PATH = ROOT / "disassembly/annotations/editorial-copper-display.cnf"
AUTHORITY = AUTHORITY_PATH.read_text()
HISTORY_PATH = ROOT / "docs/research-history/copper-display-r53.json"


def list_by_label(label):
    return next(item for item in MODEL["lists"] if item["label"] == label)


class CopperDisplayEditorialTests(unittest.TestCase):
    def test_01_current_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:600])

    def test_02_reader_chapter_exists(self):
        self.assertIn("# Copper display programs and palette changes", GUIDE)

    def test_03_three_programs_are_named(self):
        for label in ("SceneCopperList", "PlainDisplayCopperList", "TitleWipeCopperList"):
            self.assertIn(label, GUIDE)
        self.assertEqual(MODEL["summary"]["list_count"], 3)

    def test_04_program_ranges_are_exact(self):
        expected = {
            "SceneCopperList": (0x0BF0, 0x0E74),
            "PlainDisplayCopperList": (0x0E74, 0x0EBC),
            "TitleWipeCopperList": (0x2D3C, 0x2E90),
        }
        for label, bounds in expected.items():
            item = list_by_label(label)
            self.assertEqual((item["runtime_address"], item["end_address_exclusive"]), bounds)

    def test_05_per_program_record_counts(self):
        expected = {
            "SceneCopperList": (644, 115, 45, 1),
            "PlainDisplayCopperList": (72, 14, 3, 1),
            "TitleWipeCopperList": (340, 75, 9, 1),
        }
        for label, values in expected.items():
            item = list_by_label(label)
            counts = item["instruction_counts"]
            self.assertEqual((item["byte_count"], counts["move"], counts["wait"],
                              counts["end_wait"]), values)

    def test_06_total_record_summary(self):
        summary = MODEL["summary"]
        self.assertEqual(summary["copper_instruction_pairs"], 264)
        self.assertEqual(summary["data_bytes"], 1056)
        self.assertEqual(summary["moves"], 204)
        self.assertEqual(summary["ordinary_waits"], 57)
        self.assertEqual(summary["end_waits"], 3)

    def test_07_wait_encoding_is_explained(self):
        self.assertIn("$yy01,$FF00", GUIDE)
        self.assertRegex(GUIDE, r"mask ignores the\s+horizontal position")
        self.assertIn("does not wait for the Blitter", GUIDE)

    def test_08_end_wait_is_explained(self):
        self.assertIn("$FFFF,$FFFE", GUIDE)
        self.assertIn("Copper end wait", SOURCE)

    def test_09_scene_initial_plane_base(self):
        scene = list_by_label("SceneCopperList")
        ptr_values = [i["value"] for i in scene["instructions"][:8]]
        self.assertEqual(ptr_values, [7, 0x8000, 7, 0x8028, 7, 0x8050, 7, 0x8078])
        self.assertIn("initial $78000 scene buffer", SOURCE)

    def test_10_plain_and_title_initial_plane_base(self):
        for label in ("PlainDisplayCopperList", "TitleWipeCopperList"):
            item = list_by_label(label)
            ptr_values = [i["value"] for i in item["instructions"][:8]]
            self.assertEqual(ptr_values, [7, 0x0000, 7, 0x0028, 7, 0x0050, 7, 0x0078])
        self.assertIn("base `$70000`", GUIDE)

    def test_11_plane_spacing_and_modulo(self):
        for text in ("plane 0 = base +   0", "plane 1 = base +  40",
                     "plane 2 = base +  80", "plane 3 = base + 120"):
            self.assertIn(text, GUIDE)
        self.assertIn("BPL1MOD` and `BPL2MOD` are both 120", GUIDE)

    def test_12_live_cpu_pointer_override(self):
        self.assertIn("WriteDisplayBitplanePointers", GUIDE)
        self.assertRegex(GUIDE, r"replace the\s+literal pointers")
        self.assertIn("WRITE THE LIVE DISPLAY BITPLANE POINTERS", SOURCE)

    def test_13_scene_palette_regions(self):
        for line in ("line `$21`", "line `$43`", "line `$A7`", "line `$F4`"):
            self.assertIn(line, GUIDE)

    def test_14_top_groups_leave_color_zero_alone(self):
        self.assertIn("`COLOR00` is not written by the first two", GUIDE)
        self.assertIn("COLOR00 is not changed", SOURCE)

    def test_15_scene_has_three_audio_requests(self):
        scene = list_by_label("SceneCopperList")
        requests = [i for i in scene["instructions"] if i.get("register_name") == "INTREQ"]
        self.assertEqual([i["after_wait_line"] for i in requests], [0x43, 0x57, 0x6B])

    def test_16_plain_has_three_audio_requests(self):
        plain = list_by_label("PlainDisplayCopperList")
        requests = [i for i in plain["instructions"] if i.get("register_name") == "INTREQ"]
        self.assertEqual([i["after_wait_line"] for i in requests], [0x43, 0x57, 0x6B])

    def test_17_title_wipe_has_no_audio_requests(self):
        title = list_by_label("TitleWipeCopperList")
        self.assertFalse(any(i.get("register_name") == "INTREQ" for i in title["instructions"]))
        self.assertIn("contains no audio interrupt requests", SOURCE)

    def test_18_six_mutable_scene_words(self):
        self.assertEqual(MODEL["summary"]["palette_word_patches"], 6)
        self.assertEqual(len(MODEL["palette_word_patches"]), 6)

    def test_19_mutable_word_labels_are_exact(self):
        expected = {
            "SceneCopperAccentColorWord",
            "SceneCopperFighter0BeltColorWord",
            "SceneCopperFighter1BeltColorWord",
            "SceneCopperLowerColor09Word",
            "SceneCopperLowerColor01Word",
            "SceneCopperLateColor15Word",
        }
        self.assertEqual({p["target_label"] for p in MODEL["palette_word_patches"]}, expected)

    def test_20_accent_offsets_are_unchecked_words(self):
        self.assertIn("offset 0 → $0C68", GUIDE)
        self.assertIn("offset 6 → $04AE", GUIDE)
        self.assertIn("does not mask or check", GUIDE)

    def test_21_plain_list_has_no_palette_moves(self):
        plain = list_by_label("PlainDisplayCopperList")
        self.assertFalse(any(i.get("color_index") is not None for i in plain["instructions"]))
        self.assertIn("contains no palette writes", GUIDE)

    def test_22_black_palette_is_cpu_work(self):
        self.assertIn("plain list is not a black-screen command", GUIDE.lower())
        self.assertIn("TitleBlackPalette", GUIDE)
        self.assertIn("write the black", SOURCE)

    def test_23_six_cpu_selection_sites(self):
        self.assertEqual(MODEL["summary"]["cpu_list_selection_sites"], 6)
        self.assertEqual(len(MODEL["list_selection_sites"]), 6)

    def test_24_five_selection_sites_strobe_immediately(self):
        sites = MODEL["list_selection_sites"]
        self.assertEqual(sum(site["strobe_address"] is not None for site in sites), 5)

    def test_25_active_vblank_has_no_immediate_strobe(self):
        site = next(s for s in MODEL["list_selection_sites"] if "non-title" in s["path"])
        self.assertEqual(site["list_label"], "SceneCopperList")
        self.assertIsNone(site["strobe_address"])
        self.assertIn("without an immediate COPJMP1", SOURCE)

    def test_26_title_wait_write_and_target_counts(self):
        summary = MODEL["summary"]
        self.assertEqual(summary["title_wait_store_instructions"], 10)
        self.assertEqual(summary["distinct_title_wait_targets"], 9)

    def test_27_first_title_wait_is_written_twice(self):
        writes = MODEL["title_wait_patch_writes"]
        self.assertEqual(writes[0]["target_address"], writes[1]["target_address"])
        self.assertTrue(writes[0]["overwritten_by_next_store"])
        self.assertFalse(writes[1]["overwritten_by_next_store"])

    def test_28_final_title_wait_addends(self):
        self.assertEqual(MODEL["title_normal_offset_contract"]["final_wait_addends"],
                         list(range(0x35, 0x3E)))
        self.assertIn("offset+$35, offset+$36, ... , offset+$3D", GUIDE)

    def test_29_title_patch_uses_word_arithmetic(self):
        self.assertIn("16-bit word arithmetic", GUIDE)
        self.assertIn("using 16-bit arithmetic", SOURCE)

    def test_30_authority_has_exact_anchor_population(self):
        directives = [line for line in AUTHORITY.splitlines()
                      if line.startswith(("BANNER ", "COMMENT "))]
        addresses = {int(line.split()[1].replace("$", "0x"), 0) for line in directives}
        self.assertEqual(len(addresses), 43)

    def test_31_authority_uses_current_language(self):
        self.assertNotRegex(AUTHORITY, r"\bR(?:[0-9]+|[0-9]+[a-z])\b")
        self.assertNotIn("WHAT THE PLAYER SEES", AUTHORITY)
        self.assertNotIn("HOW THE DATA IS REPRESENTED", AUTHORITY)

    def test_32_history_preserves_replaced_r53_text(self):
        history = json.loads(HISTORY_PATH.read_text())
        self.assertEqual(history["schema"], "ikplus-r54-copper-display-history-v1")
        self.assertEqual(history["source_revision"], "R53")
        self.assertEqual(history["new_revision"], "R54")
        self.assertEqual(len(history["addresses"]), 43)

    def test_33_plan_registers_r54_pass(self):
        self.assertEqual(PLAN["schema"], "ikplus-r63-editorial-comment-plan-v1")
        self.assertEqual(PLAN["latest_pass"]["revision"], "R63")
        self.assertEqual(PLAN["latest_pass"]["anchors"], 1873)
        self.assertEqual(PLAN["latest_pass"]["topic"],
                         "Whole-listing technical copyedit")
        self.assertEqual(len(PLAN["anchors"]), 1873)
        self.assertEqual(PLAN["r54_copper_display_old_source_comment_lines"], 79)
        self.assertEqual(PLAN["r54_copper_display_new_source_comment_lines"], 126)
        self.assertEqual(PLAN["r54_removed_directives"], 57)

    def test_34_packager_and_checker_include_r54_suite(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)
        self.assertIn('"test-copper-display-editorial.py"', PACKAGER)
        self.assertIn('(\"test-copper-display-editorial.py\", 36)', CHECKER)

    def test_35_both_listings_receive_the_headings(self):
        for heading in ("MAIN SCENE COPPER PROGRAM", "PLAIN DISPLAY COPPER PROGRAM",
                        "TITLE-WIPE COPPER PROGRAM"):
            self.assertIn(heading, SOURCE)
            self.assertIn(heading, UPSTREAM)

    def test_36_limits_do_not_claim_cycle_exact_timing(self):
        self.assertIn("does not model cycle-exact CPU/Copper races", GUIDE)
        self.assertIn("data for the Amiga Copper, not 68000 code", SOURCE)
        self.assertIn("no timing emulation", MODEL["provenance"]["method"])


if __name__ == "__main__":
    unittest.main()
