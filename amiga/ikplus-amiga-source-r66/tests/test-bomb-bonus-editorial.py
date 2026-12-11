#!/usr/bin/env python3
"""Editorial contracts for the R57 bomb-bonus pass."""
from pathlib import Path
import json
import re
import unittest
import sys

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from comment_layout import comment_groups

SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
UPSTREAM = reflow_aware((ROOT / "disassembly/ikplus-annotated").read_text())
GUIDE = (ROOT / "docs/bomb-bonus.md").read_text()
GUIDE_FLAT = " ".join(GUIDE.split())
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
AUTHORITY = (ROOT / "disassembly/annotations/editorial-bomb-bonus.cnf").read_text()
HISTORY = json.loads((ROOT / "docs/research-history/bomb-bonus-r56.json").read_text())
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
CHECKER = (ROOT / "tools/check-source.py").read_text()
SOURCE_GROUPS = comment_groups(SOURCE)
UPSTREAM_GROUPS = comment_groups(UPSTREAM)
ADDRESSES = {int(m.group(1),16) for m in re.finditer(
    r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+) ", AUTHORITY, re.MULTILINE)}

class BombBonusEditorialTests(unittest.TestCase):
    def test_01_source_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:700])
    def test_02_plan_schema(self):
        self.assertEqual(PLAN["schema"], "ikplus-r63-editorial-comment-plan-v1")
    def test_03_latest_pass(self):
        self.assertEqual(PLAN["latest_pass"]["revision"], "R63")
        self.assertEqual(PLAN["latest_pass"]["topic"], "Whole-listing technical copyedit")
    def test_04_authority_registered(self):
        self.assertEqual(PLAN["new_authority"],
                         
                         "all maintained annotation files")
    def test_05_history_registered(self):
        self.assertEqual(PLAN["history"],
                         
                         "docs/research-history/whole-listing-copyedit-r62.json")
    def test_06_anchor_population(self):
        self.assertEqual(len(ADDRESSES), PLAN["r57_bomb_bonus_anchors"])
        self.assertGreaterEqual(len(ADDRESSES), 80)
    def test_07_history_schema(self):
        self.assertEqual(HISTORY["schema"], "ikplus-r57-bomb-bonus-history-v1")
    def test_08_history_revisions(self):
        self.assertEqual(HISTORY["source_revision"], "R56")
        self.assertEqual(HISTORY["new_revision"], "R57")
    def test_09_history_covers_all_rewritten_addresses(self):
        self.assertTrue(ADDRESSES <= set(HISTORY["addresses"]))
    def test_10_old_chapter_preserved(self):
        self.assertTrue((ROOT / "docs/research-history/bomb-bonus-r56.md").is_file())
    def test_11_no_round_chronology_in_authority(self):
        body = "\n".join(line for line in AUTHORITY.splitlines()
                         if line.startswith(("BANNER", "COMMENT")))
        self.assertIsNone(re.search(r"\bR[0-9]+[a-z]?\b", body))
    def test_12_addresses_exist_in_both_listings(self):
        self.assertTrue(ADDRESSES <= set(SOURCE_GROUPS))
        self.assertTrue(ADDRESSES <= set(UPSTREAM_GROUPS))
    def test_13_comments_synchronized(self):
        for address in ADDRESSES:
            self.assertEqual(SOURCE_GROUPS[address]["comments"],
                             UPSTREAM_GROUPS[address]["comments"])
    def test_14_two_update_clocks(self):
        self.assertIn("foreground service", GUIDE)
        self.assertIn("VBlank service", GUIDE)
        self.assertIn("not one bomb-physics step", GUIDE)
    def test_15_two_reserved_groups(self):
        self.assertIn("parent 0: bomb slot 0, fragment slots 2,3,4,5", GUIDE)
        self.assertIn("parent 1: bomb slot 1, fragment slots 6,7,8,9", GUIDE)
    def test_16_count_before_dispatch(self):
        self.assertIn("counts an active slot before", GUIDE_FLAT)
        self.assertIn("Count it before the state handler", " ".join(SOURCE_GROUPS[0xC94A]["comments"]))
    def test_17_same_scan_fragments(self):
        self.assertIn("fragments created in later slots can run during the same scan", GUIDE_FLAT)
    def test_18_state_table(self):
        for state in ("Initial fuse wait", "Early fuse", "Middle fuse wait",
                      "Late fuse", "Central explosion", "Fragment"):
            self.assertIn(state, GUIDE)
    def test_19_spawn_intervals(self):
        self.assertIn("150, 120, 90, 50, 50, 50, 50, 25", GUIDE)
    def test_20_spawn_interval_reduction(self):
        self.assertIn("max(old interval, 16) - 8", GUIDE)
    def test_21_reserved_group_flags(self):
        self.assertIn("{0,2,3,4,5}", " ".join(SOURCE_GROUPS[0xC9E0]["comments"]))
        self.assertIn("{1,6,7,8,9}", " ".join(SOURCE_GROUPS[0xCA06]["comments"]))
    def test_22_scripted_columns(self):
        self.assertIn("8, 7, 6, 12, 13, 14", GUIDE)
        self.assertIn("column*8 + 16", GUIDE)
    def test_23_spawn_completion(self):
        self.assertIn("32 successful births", GUIDE)
    def test_24_wait_base_reduction(self):
        text = " ".join(SOURCE_GROUPS[0xCAFC]["comments"])
        self.assertIn("spawn count reaches 27", text)
        self.assertIn("clear the global base", text)
    def test_25_kick_does_not_reset_fuse(self):
        self.assertIn("does not restart or delay the fuse", GUIDE)
        self.assertIn("Do not reset fuse state", " ".join(SOURCE_GROUPS[0xD1C6]["comments"]))
    def test_26_fuse_phases(self):
        self.assertIn("signed phase 26", GUIDE)
        self.assertIn("signed phase above 35", GUIDE)
    def test_27_fuse_pointer_clamp(self):
        self.assertIn("min(fusePhase AND 63, 35)", GUIDE)
    def test_28_kick_uses_secondary_image(self):
        self.assertIn("secondary one-bit contact image", GUIDE)
        self.assertIn("D4 is overlap", " ".join(SOURCE_GROUPS[0xD1B0]["comments"]))
    def test_29_kick_velocity(self):
        for value in ("VY      = -$0300", "VX      = +$0100", "-$0100"):
            self.assertIn(value, GUIDE)
    def test_30_kick_award(self):
        self.assertIn("awards 100 points", GUIDE)
    def test_31_fragment_count(self):
        self.assertIn("four pieces when the other parent is inactive", GUIDE)
        self.assertIn("three pieces when the other parent's flags byte is nonzero", GUIDE)
    def test_32_fragment_init_is_partial(self):
        self.assertIn("retains old position fractions", GUIDE)
        self.assertIn("not a full packed-record initialization", " ".join(SOURCE_GROUPS[0xD00C]["comments"]))
    def test_33_fragment_velocity_no_carry(self):
        self.assertIn("with no carry from fraction to integer", GUIDE_FLAT)
        self.assertIn("omits ADDX carry", " ".join(SOURCE_GROUPS[0xD082]["comments"]))
    def test_34_parent_state_five(self):
        self.assertIn("parent enters state 5", GUIDE_FLAT)
        self.assertIn("foreground code draws the central blast", GUIDE_FLAT)
        self.assertIn("retires the parent", GUIDE_FLAT)
    def test_35_explosion_pose_table(self):
        self.assertIn("nine pose IDs `$49..$51` followed by `$FF`", GUIDE)
    def test_36_fragment_contact_image(self):
        self.assertIn("published fighter-body image, not the secondary kick image", GUIDE_FLAT)
    def test_37_first_fragment_hit(self):
        self.assertIn("impact cooldown 50", GUIDE)
        self.assertIn("reaction move `$11` or `$12`", GUIDE)
    def test_38_fragment_spin(self):
        self.assertIn("4×4 signed-step table", GUIDE)
        self.assertIn("Phase wraps to 0..7", GUIDE)
    def test_39_odd_clear_is_documented(self):
        text = " ".join(SOURCE_GROUPS[0xC73E]["comments"])
        self.assertIn("BallBonusEnabled", text)
        self.assertIn("BombBonusEnabled", text)
    def test_40_success_contract(self):
        for expression in ("BonusPlayerHit == 0", "BonusSpawningComplete != 0",
                           "BonusActiveObjectCount == 0"):
            self.assertIn(expression, GUIDE)
    def test_41_packager_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)
        self.assertIn('"test-bomb-bonus-editorial.py"', PACKAGER)
    def test_42_checker_runs_suite(self):
        self.assertIn('(\"test-bomb-bonus-editorial.py\", 43)', CHECKER)
    def test_43_chapter_has_no_release_chronology(self):
        self.assertNotRegex(GUIDE, r"\bR(?:4|11|23|42|56|57)\b")

if __name__ == "__main__":
    unittest.main()
