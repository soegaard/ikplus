#!/usr/bin/env python3
"""Editorial contracts for the cold-start and one-time data-preparation pass."""
from pathlib import Path
import json, re, unittest, sys

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from comment_layout import comment_groups

SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
UPSTREAM = reflow_aware((ROOT / "disassembly/ikplus-annotated").read_text())
GUIDE = (ROOT / "docs/cold-startup-and-data-preparation.md").read_text()
FLAT = " ".join(GUIDE.split())
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
AUTH = (ROOT / "disassembly/annotations/editorial-cold-startup.cnf").read_text()
HISTORY = json.loads((ROOT / "docs/research-history/cold-startup-r58.json").read_text())
SHARED_AUTHORITY = (ROOT / "disassembly/annotations/editorial-shared-utilities.cnf").read_text()
SHARED_ADDRESSES = {int(m.group(1), 16) for m in re.finditer(
    r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+) ", SHARED_AUTHORITY, re.M)}
NAMING_AUTHORITY = (ROOT / "disassembly/annotations/editorial-naming-uncertainty.cnf").read_text()
NAMING_ADDRESSES = {int(m.group(1), 16) for m in re.finditer(
    r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+) ", NAMING_AUTHORITY, re.M)}
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
CHECKER = (ROOT / "tools/check-source.py").read_text()
SG = comment_groups(SOURCE)
UG = comment_groups(UPSTREAM)
ADDRESSES = {int(m.group(1), 16) for m in re.finditer(
    r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+) ", AUTH, re.M)}

class Tests(unittest.TestCase):
    def test_01_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:700])

    def test_02_plan_schema(self):
        self.assertEqual(PLAN["schema"], "ikplus-r63-editorial-comment-plan-v1")

    def test_03_latest_pass(self):
        self.assertEqual(PLAN["latest_pass"]["revision"], "R63")
        self.assertEqual(PLAN["latest_pass"]["topic"],
                         "Whole-listing technical copyedit")

    def test_04_authority_and_history(self):
        self.assertEqual(PLAN["new_authority"],
                         
                         "all maintained annotation files")
        self.assertEqual(PLAN["history"],
                         
                         "docs/research-history/whole-listing-copyedit-r62.json")

    def test_05_anchor_population(self):
        historical = set(HISTORY["addresses"])
        moved = historical - ADDRESSES
        self.assertEqual(len(ADDRESSES), 26)
        self.assertEqual(PLAN["r59_cold_startup_anchors"], 30)
        self.assertEqual(moved, {0x001CD6, 0x001DF4, 0x001E10, 0x001E2A})
        self.assertTrue({0x001DF4, 0x001E10, 0x001E2A} <= SHARED_ADDRESSES)
        self.assertIn(0x001CD6, NAMING_ADDRESSES)

    def test_06_history_schema(self):
        self.assertEqual(HISTORY["schema"], "ikplus-r59-cold-startup-history-v1")
        self.assertEqual(HISTORY["source_revision"], "R58")
        self.assertEqual(HISTORY["new_revision"], "R59")

    def test_07_history_covers_addresses(self):
        self.assertTrue(ADDRESSES <= set(HISTORY["addresses"]))

    def test_08_no_round_chronology(self):
        body = "\n".join(x for x in AUTH.splitlines()
                         if x.startswith(("BANNER", "COMMENT")))
        self.assertIsNone(re.search(r"\bR[0-9]+[a-z]?\b", body))

    def test_09_addresses_in_both_listings(self):
        self.assertTrue(ADDRESSES <= set(SG))
        self.assertTrue(ADDRESSES <= set(UG))

    def test_10_comments_are_synchronized(self):
        for address in ADDRESSES:
            self.assertEqual(SG[address]["comments"], UG[address]["comments"])

    def test_11_cold_and_warm_paths(self):
        self.assertIn("`StartupInitializedSignature` against `$01010202`", FLAT)
        self.assertIn("skips the cold-only block", GUIDE)
        self.assertIn("MACHINE STARTUP: COMMON AND COLD-ONLY WORK", SOURCE)

    def test_12_signature_is_not_completion_proof(self):
        self.assertIn("written **before** the cold-only calls", GUIDE)
        self.assertIn("rather than proof that all three banks completed", SOURCE)

    def test_13_cold_order(self):
        for phrase in ("build mirrored fighter data", "reorder three stored art banks",
                       "copy the background to both fixed screens",
                       "build the default high-score arrays"):
            self.assertIn(phrase, GUIDE)

    def test_14_high_score_rows(self):
        self.assertIn("51 records of three bytes", GUIDE)
        self.assertIn("visible rows:     0..49", GUIDE)
        self.assertIn("workspace row:       50", GUIDE)

    def test_15_initials_conversion(self):
        self.assertIn("subtracts `$30`", GUIDE)
        self.assertIn("Byte `$3C` becomes font glyph `$0C`", GUIDE)

    def test_16_default_score_sequence(self):
        self.assertIn("00, 99, 98, 97, ... , 50", GUIDE)
        self.assertIn("10000 points", GUIDE)

    def test_17_initials_tail(self):
        self.assertIn("Seven further `ADM` records", GUIDE)
        self.assertIn("does not read them", FLAT)

    def test_18_three_art_banks(self):
        for phrase in ("Background", "Sprite bank", "Title sheet"):
            self.assertIn(phrase, GUIDE)
        self.assertEqual(GUIDE.count("32,000 bytes"), 3)

    def test_19_bank_dimensions(self):
        self.assertIn("200 rows of 160 bytes", GUIDE)

    def test_20_row_layout(self):
        self.assertIn("P0 P1 P2 P3", GUIDE)
        self.assertIn("20 P0 words", GUIDE)
        self.assertIn("20 P3 words", GUIDE)

    def test_21_scratch_row(self):
        self.assertIn("160-byte scratch row", GUIDE)
        self.assertIn("ART ROW SCRATCH BUFFER", SOURCE)

    def test_22_not_decompression(self):
        self.assertIn("does not decompress or recolour", FLAT)
        self.assertIn("not decompression or recoloring", SOURCE)

    def test_23_background_copy(self):
        for value in ("$78000", "$70000", "32,000-byte background"):
            self.assertIn(value, GUIDE)

    def test_24_mirror_pointer_count(self):
        self.assertIn("96 pose-table entries", GUIDE)
        self.assertIn("receives `$F600`", FLAT)

    def test_25_shadow_count(self):
        self.assertIn("768 rows in total", GUIDE)
        self.assertIn("five words, or 80 pixels", GUIDE)

    def test_26_packet_lists(self):
        self.assertIn("For every packet header", GUIDE)
        self.assertIn("zero/zero mirrored terminator", GUIDE)

    def test_27_generated_data_outside_image(self):
        self.assertIn("extends beyond the loaded executable image", GUIDE)
        self.assertIn("runtime output in RAM", GUIDE)

    def test_28_offset_formula(self):
        self.assertIn("row * 160 + floor(remainder / 4)", GUIDE)
        self.assertIn("0, 2, 4, 6, 8", GUIDE)

    def test_29_mirror_formula(self):
        self.assertIn("maps column `c` to `8-c`", FLAT)

    def test_30_bit_reversal(self):
        self.assertIn("sixteen `ROXR.W`/`ROXL.W` steps", FLAT)
        self.assertIn("does not depend on the incoming X flag", FLAT)

    def test_31_simple_current_language(self):
        self.assertNotIn("WHAT THE PLAYER SEES", AUTH)
        self.assertNotIn("HOW THE DATA IS REPRESENTED", AUTH)

    def test_32_authority_registered(self):
        self.assertIn("disassembly/annotations/editorial-cold-startup.cnf",
                      PLAN["additional_authorities"])
        self.assertIn("docs/research-history/cold-startup-r58.json",
                      PLAN["additional_history"])

    def test_33_packager_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)
        self.assertIn('"test-cold-startup-editorial.py"', PACKAGER)

    def test_34_checker_suite(self):
        self.assertIn('(\"test-cold-startup-editorial.py\", 35)', CHECKER)

    def test_35_chapter_has_no_release_chronology(self):
        self.assertNotRegex(GUIDE, r"\bR[0-9]+[a-z]?\b")

if __name__ == "__main__":
    unittest.main()
