#!/usr/bin/env python3
"""Editorial contracts for the R56 ball-and-shield bonus pass."""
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
GUIDE = (ROOT / "docs/ball-and-shield-bonus.md").read_text()
GUIDE_FLAT = " ".join(GUIDE.split())
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
AUTHORITY = (ROOT / "disassembly/annotations/editorial-ball-shield-bonus.cnf").read_text()
HISTORY = json.loads((ROOT / "docs/research-history/ball-shield-bonus-r55.json").read_text())
SHARED_AUTHORITY = (ROOT / "disassembly/annotations/editorial-shared-utilities.cnf").read_text()
SHARED_ADDRESSES = {int(m.group(1), 16) for m in re.finditer(
    r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+) ", SHARED_AUTHORITY, re.M)}
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
CHECKER = (ROOT / "tools/check-source.py").read_text()
SOURCE_GROUPS = comment_groups(SOURCE)
UPSTREAM_GROUPS = comment_groups(UPSTREAM)

ADDRESSES = {
    int(match.group(1), 16)
    for match in re.finditer(r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+) ", AUTHORITY, re.MULTILINE)
}


class BallShieldBonusEditorialTests(unittest.TestCase):
    def test_01_source_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:700])

    def test_02_plan_schema(self):
        self.assertEqual(PLAN["schema"], "ikplus-r63-editorial-comment-plan-v1")

    def test_03_latest_revision(self):
        self.assertEqual(PLAN["latest_pass"]["revision"], "R63")

    def test_04_latest_topic(self):
        self.assertEqual(PLAN["latest_pass"]["topic"], "Whole-listing technical copyedit")

    def test_05_authority_registered(self):
        self.assertEqual(PLAN["new_authority"],
                         
                         "all maintained annotation files")

    def test_06_history_registered(self):
        self.assertEqual(PLAN["history"],
                         
                         "docs/research-history/whole-listing-copyedit-r62.json")

    def test_07_anchor_population(self):
        historical = set(HISTORY["addresses"])
        moved = historical - ADDRESSES
        self.assertEqual(len(ADDRESSES), 60)
        self.assertEqual(PLAN["r56_ball_shield_bonus_anchors"], 64)
        self.assertEqual(moved, {0x00BCDC, 0x00BEB2, 0x00BF02, 0x00BF20})
        self.assertTrue(moved <= SHARED_ADDRESSES)

    def test_08_history_schema(self):
        self.assertEqual(HISTORY["schema"], "ikplus-r56-ball-shield-bonus-history-v1")

    def test_09_history_revisions(self):
        self.assertEqual(HISTORY["source_revision"], "R55")
        self.assertEqual(HISTORY["new_revision"], "R56")

    def test_10_history_addresses(self):
        historical = set(HISTORY["addresses"])
        self.assertEqual(len(historical), 64)
        self.assertEqual(historical, ADDRESSES | (historical & SHARED_ADDRESSES))

    def test_11_old_comments_preserved(self):
        historical = set(HISTORY["addresses"])
        self.assertEqual(set(HISTORY["old_listing_comments"]),
                         {f"${address:06X}" for address in historical})

    def test_12_authority_has_no_round_chronology(self):
        body = "\n".join(line for line in AUTHORITY.splitlines()
                         if line.startswith(("BANNER", "COMMENT")))
        self.assertIsNone(re.search(r"\bR[0-9]+[a-z]?\b", body))

    def test_13_all_authority_addresses_in_source(self):
        self.assertTrue(ADDRESSES <= set(SOURCE_GROUPS))

    def test_14_all_authority_addresses_in_upstream(self):
        self.assertTrue(ADDRESSES <= set(UPSTREAM_GROUPS))

    def test_15_comments_synchronized(self):
        for address in ADDRESSES:
            self.assertEqual(SOURCE_GROUPS[address]["comments"],
                             UPSTREAM_GROUPS[address]["comments"])

    def test_16_guide_foreground_vblank_split(self):
        self.assertIn("foreground service", GUIDE)
        self.assertIn("VBlank service", GUIDE)
        self.assertIn("A foreground service call is not one physics step", GUIDE)

    def test_17_two_human_slot_order(self):
        self.assertIn("human slot 1 and then human slot 0", GUIDE_FLAT)

    def test_18_five_slots_four_balls(self):
        self.assertIn("Slots 0 through 3 are balls. Slot 4 is the shield object.", GUIDE)

    def test_19_slot_four_not_counted(self):
        self.assertIn("is not included in `BonusActiveObjectCount`", GUIDE_FLAT)

    def test_20_success_contract(self):
        self.assertIn("BonusPlayerHit == 0", GUIDE)
        self.assertIn("BonusSpawningComplete != 0", GUIDE)
        self.assertIn("BonusActiveObjectCount == 0", GUIDE)

    def test_21_completion_award(self):
        self.assertIn("5,000 points", GUIDE)
        self.assertIn("packed-BCD $50 hundreds", " ".join(SOURCE_GROUPS[0xB80E]["comments"]))

    def test_22_contact_order(self):
        self.assertIn("shield contact before body contact", GUIDE)
        self.assertIn("Shield contact has priority", " ".join(SOURCE_GROUPS[0xBAF6]["comments"]))

    def test_23_contact_suppression(self):
        self.assertIn("bit `$02`", GUIDE)
        self.assertIn("cannot contact again", " ".join(SOURCE_GROUPS[0xBAF6]["comments"]))

    def test_24_first_hit_launches_shield(self):
        text = " ".join(SOURCE_GROUPS[0xBB8C]["comments"])
        self.assertIn("falling shield", text)
        self.assertIn("next VBlank ball scan", text)

    def test_25_reaction_move_choices(self):
        text = " ".join(SOURCE_GROUPS[0xBC5E]["comments"])
        self.assertIn("$11,$12", text)
        self.assertIn("+0.25 and -0.25", text)

    def test_26_split_fixed_point_order(self):
        text = " ".join(SOURCE_GROUPS[0xBCDC]["comments"])
        self.assertIn("Fractional byte additions carry", text)
        self.assertIn("3..182", text)

    def test_27_coarse_floor_reflection(self):
        text = " ".join(SOURCE_GROUPS[0xBD3E]["comments"])
        self.assertIn("(2*floor-Yinteger)", text)
        self.assertIn("fraction is left unchanged", GUIDE_FLAT)

    def test_28_bounce_flag_table(self):
        for mask in ("`$08`", "`$20`", "`$10`", "`$04`"):
            self.assertIn(mask, GUIDE)

    def test_29_velocity_negation(self):
        self.assertIn("two-complement negation", " ".join(SOURCE_GROUPS[0xBEB2]["comments"]))

    def test_30_velocity_halving(self):
        text = " ".join(SOURCE_GROUPS[0xBF02]["comments"])
        self.assertIn("arithmetic right shift", text)
        self.assertIn("negative odd values", text)

    def test_31_spawn_threshold(self):
        text = " ".join(SOURCE_GROUPS[0xBF3E]["comments"])
        self.assertIn("integer distance 44", text)
        self.assertIn("count 64", text)

    def test_32_spawn_order_and_reused_fields(self):
        text = " ".join(SOURCE_GROUPS[0xBFAE]["comments"])
        self.assertIn("keeps its old X fraction and bounce count", text)

    def test_33_difficulty_tables(self):
        text = " ".join(SOURCE_GROUPS[0xC124]["comments"])
        self.assertIn("32,48,64,32,48,64,32,32", text)
        self.assertIn("$40,$60,$80,$A0,$C0,$E0,$E0,$00", text)

    def test_34_sprite_phase_toggle(self):
        text = " ".join(SOURCE_GROUPS[0xBCD4]["comments"])
        self.assertIn("1,0,2,3,4,5,6,7", text)

    def test_35_ball_draw_does_not_test_flags(self):
        text = " ".join(SOURCE_GROUPS[0xC2C6]["comments"])
        self.assertIn("does not test the flags byte", text)

    def test_36_two_contact_images(self):
        text = " ".join(SOURCE_GROUPS[0xC32C]["comments"])
        self.assertIn("fighter-contact and shield-contact", text)
        self.assertIn("separate Boolean bytes", text)

    def test_37_pre_hit_x_window(self):
        self.assertIn("[119,270)", " ".join(SOURCE_GROUPS[0xC3A8]["comments"]))

    def test_38_shield_state_machine(self):
        text = " ".join(SOURCE_GROUPS[0xC3EC]["comments"])
        self.assertIn("7 by 9 state table", text)
        self.assertIn("direct pose writes", text)

    def test_39_neutral_is_not_centre(self):
        text = " ".join(SOURCE_GROUPS[0xC406]["comments"])
        self.assertIn("not the same thing as center state 3", text)

    def test_40_early_slot_ff_limit(self):
        text = " ".join(SOURCE_GROUPS[0xC3FA]["comments"])
        self.assertIn("SLOT $FF", text)
        self.assertIn("No visible effect is claimed", text)

    def test_41_packager_revision_and_timestamp(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)
        self.assertIn('"test-ball-shield-bonus-editorial.py"', PACKAGER)

    def test_42_checker_runs_this_suite(self):
        self.assertIn('(\"test-ball-shield-bonus-editorial.py\", 42)', CHECKER)


if __name__ == "__main__":
    unittest.main()
