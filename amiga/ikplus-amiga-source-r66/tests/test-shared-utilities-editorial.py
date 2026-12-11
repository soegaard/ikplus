#!/usr/bin/env python3
"""Editorial contracts for the shared low-level utility pass."""
from pathlib import Path
import json, re, unittest, sys

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from comment_layout import comment_groups

SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
UPSTREAM = reflow_aware((ROOT / "disassembly/ikplus-annotated").read_text())
GUIDE = (ROOT / "docs/shared-low-level-utilities.md").read_text()
FLAT = " ".join(GUIDE.split())
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
AUTH = (ROOT / "disassembly/annotations/editorial-shared-utilities.cnf").read_text()
HISTORY = json.loads((ROOT / "docs/research-history/shared-utilities-r59.json").read_text())
EVIDENCE = json.loads((ROOT / "docs/evidence-baseline.json").read_text())
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
CHECKER = (ROOT / "tools/check-source.py").read_text()
SG = comment_groups(SOURCE)
UG = comment_groups(UPSTREAM)
ADDRESSES = {int(m.group(1), 16) for m in re.finditer(
    r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+) ", AUTH, re.M)}
NAMING_AUTH = (ROOT / "disassembly/annotations/editorial-naming-uncertainty.cnf").read_text()
NAMING_ADDRESSES = {int(m.group(1), 16) for m in re.finditer(
    r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+) ", NAMING_AUTH, re.M)}

class Tests(unittest.TestCase):
    def test_01_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:800])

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
        self.assertEqual(len(ADDRESSES), 33)
        self.assertEqual(PLAN["r60_shared_utilities_anchors"], 34)

    def test_06_history_schema(self):
        self.assertEqual(HISTORY["schema"], "ikplus-r60-shared-utilities-history-v1")
        self.assertEqual(HISTORY["source_revision"], "R59")
        self.assertEqual(HISTORY["new_revision"], "R60")

    def test_07_history_covers_addresses(self):
        self.assertEqual(set(HISTORY["addresses"]), ADDRESSES | {0x001CD6})
        self.assertIn(0x001CD6, NAMING_ADDRESSES)

    def test_08_no_round_chronology_in_authority(self):
        body = "\n".join(x for x in AUTH.splitlines()
                         if x.startswith(("BANNER", "COMMENT")))
        self.assertIsNone(re.search(r"\bR[0-9]+[a-z]?\b", body))

    def test_09_addresses_in_both_listings(self):
        self.assertTrue(ADDRESSES <= set(SG))
        self.assertTrue(ADDRESSES <= set(UG))

    def test_10_comments_are_synchronized(self):
        for address in ADDRESSES:
            self.assertEqual(SG[address]["comments"], UG[address]["comments"])

    def test_11_raw_dbf_rule(self):
        self.assertIn("unsigned16(Dn.W)+1", GUIDE)
        self.assertIn("65,536", GUIDE)
        self.assertIn("zero row count is therefore outside", FLAT)

    def test_12_movem_word_rule(self):
        self.assertIn("restores data registers by sign-extending", GUIDE)
        self.assertIn("PaintPlanarByteRows", GUIDE)

    def test_13_planar_geometry(self):
        for phrase in ("plane 0: 40 bytes", "plane 3: 40 bytes",
                       "display pointers by 160 bytes", "contact pointers by 40 bytes"):
            self.assertIn(phrase, GUIDE)

    def test_14_wait_zero_still_waits(self):
        self.assertIn("A zero request still waits for one change", GUIDE)
        self.assertIn("inner poll", GUIDE)

    def test_15_raster_contract(self):
        self.assertIn("D0.W <= line <= D1.W", GUIDE)
        self.assertIn("reversed range", GUIDE)

    def test_16_background_copy_size_and_outputs(self):
        for phrase in ("16,000 words", "32,000 bytes", "A0 = $342CA",
                       "A1 = $7FD00", "A2 = $77D00"):
            self.assertIn(phrase, GUIDE)

    def test_17_background_copy_side_effect_boundary(self):
        self.assertIn("does not publish either screen", GUIDE)
        self.assertIn("does not clear the one-bit contact images", FLAT)

    def test_18_clear_rows_contract(self):
        self.assertIn("ten zero longwords", GUIDE)
        self.assertIn("D1.L=0", GUIDE)

    def test_19_residual_mask_copy(self):
        self.assertIn("plane offsets 0, 40, 80 and 120", GUIDE)
        self.assertIn("two residual collision-mask display wrappers", GUIDE)

    def test_20_restoration_list_clear(self):
        self.assertIn("360-byte area", GUIDE)
        self.assertIn("sixty six-byte restoration records", FLAT)
        self.assertIn("`RestoreListCursor` is not changed", FLAT)

    def test_21_shadow_clear(self):
        self.assertIn("screen rows 192 through 199", GUIDE)
        self.assertIn("Planes 1 through 3 are unchanged", GUIDE)

    def test_22_scenery_restore(self):
        self.assertIn("BackgroundBitmap + (D1.L & $7FFE)", GUIDE)
        self.assertIn("There is no clipping", GUIDE)

    def test_23_packet_conversion_formula(self):
        self.assertIn("row * 160 + floor(row-remainder / 4)", GUIDE)
        self.assertIn("prepared:  0   2   4   6   8", GUIDE)

    def test_24_packet_mirror_precondition(self):
        self.assertIn("zero-extended value in `D0.L`", GUIDE)
        self.assertIn("does not clear bits 16 through 31", FLAT)

    def test_25_word_reversal(self):
        self.assertIn("independent of the incoming X flag", GUIDE)
        self.assertIn("returns the reversed low word in both `D0` and `D1`", GUIDE)

    def test_26_mask_decimation(self):
        self.assertIn("source bits 14, 12, ..., 0", GUIDE)
        self.assertIn("D0 source samples -> result bits 15..8", GUIDE)
        self.assertIn("This is point sampling", GUIDE)

    def test_27_mask_dimensions(self):
        self.assertIn("160 by 40 mask", GUIDE)
        self.assertIn("800 bytes each", GUIDE)
        self.assertIn("80 by 20 masks of 200 bytes", GUIDE)

    def test_28_tile_address_formula(self):
        self.assertIn("A0 + 2*(index mod 10) + (160*13)*floor(index/10)", GUIDE)
        self.assertIn("legal range 0 through 59", GUIDE)

    def test_29_message_column_address(self):
        self.assertIn("A0 = DrawFramebufferPtr + $4920 + column", GUIDE)
        self.assertIn("No clamp or wrap", GUIDE)

    def test_30_planar_painter_formula(self):
        self.assertIn("new = (old & ~mask) | (mask & colorMask)", GUIDE)
        self.assertIn("D0-D3", GUIDE)

    def test_31_split_88_representation(self):
        self.assertIn("separate integer-byte and fraction-byte arrays", FLAT)
        self.assertIn("one signed 16-bit 8.8 value", GUIDE)

    def test_32_velocity_negation(self):
        self.assertIn("two-complement negation", FLAT)
        self.assertIn("and use `ADDX` to carry", FLAT)

    def test_33_velocity_halving(self):
        self.assertIn("one arithmetic right shift", GUIDE)
        self.assertIn("Negative odd values round downward", GUIDE)

    def test_34_integrator_order(self):
        for phrase in ("Y velocity += gravity", "Y position += Y velocity",
                       "X position += X velocity"):
            self.assertIn(phrase, GUIDE)
        self.assertIn("floor test occurs before", GUIDE)

    def test_35_integrator_x_domain(self):
        self.assertIn("integer X < 3 or integer X >= 183", GUIDE)

    def test_36_masked_restore_formula(self):
        self.assertIn("new = (old & ~M) | (background & M)", GUIDE)
        self.assertIn("preserve `D0-D7/A0-A6` completely", GUIDE)

    def test_37_contact_bitsets(self):
        self.assertIn("D0 result: fighter-image overlap bits", GUIDE)
        self.assertIn("results are OR accumulators, not pixel counts", GUIDE)

    def test_38_alternate_contact_entry_unreached(self):
        self.assertIn("no caller to that alternate entry is established", FLAT)

    def test_39_silhouette_clear_is_not_restore(self):
        self.assertIn("clears the selected pixels to palette index zero", FLAT)
        self.assertIn("does not restore background", GUIDE)

    def test_40_or_only_formula(self):
        self.assertIn("old | (BackgroundBitmap & alignedMask)", GUIDE)
        self.assertIn("not equivalent to the full masked-background restore", FLAT)

    def test_41_contact_or_outputs(self):
        self.assertIn("returns those overlap accumulators in `D3` and `D4`", GUIDE)
        self.assertIn("`D2` contains the combined result only after", GUIDE)

    def test_42_evidence_boundary(self):
        self.assertIn("does not add emulator captures", GUIDE)
        self.assertEqual(EVIDENCE["archive"]["filename"],
                         "ikplus-amiga-source-r35.zip")
        self.assertEqual(EVIDENCE["archive"]["members"], 3198)

    def test_43_authority_registered(self):
        self.assertIn("disassembly/annotations/editorial-shared-utilities.cnf",
                      PLAN["additional_authorities"])
        self.assertIn("docs/research-history/shared-utilities-r59.json",
                      PLAN["additional_history"])

    def test_44_packager_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)
        self.assertIn('"test-shared-utilities-editorial.py"', PACKAGER)

    def test_45_checker_suite(self):
        self.assertIn('(\"test-shared-utilities-editorial.py\", 46)', CHECKER)

    def test_46_chapter_has_no_release_chronology(self):
        self.assertNotRegex(GUIDE, r"\bR[0-9]+[a-z]?\b")

if __name__ == "__main__":
    unittest.main()
