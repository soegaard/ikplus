#!/usr/bin/env python3
"""Editorial contracts for the R58 water and ambient-scenery pass."""
from pathlib import Path
import json, re, unittest, sys

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from comment_layout import comment_groups

SOURCE= reflow_aware((ROOT/"source/ikplus.asm").read_text())
UPSTREAM= reflow_aware((ROOT/"disassembly/ikplus-annotated").read_text())
GUIDE=(ROOT/"docs/water-and-ambient-scenery.md").read_text()
FLAT=" ".join(GUIDE.split())
PLAN=json.loads((ROOT/"docs/editorial-comment-plan.json").read_text())
AUTH=(ROOT/"disassembly/annotations/editorial-water-scenery.cnf").read_text()
HISTORY=json.loads((ROOT/"docs/research-history/water-scenery-r57.json").read_text())
SHARED_AUTHORITY = (ROOT / "disassembly/annotations/editorial-shared-utilities.cnf").read_text()
SHARED_ADDRESSES = {int(m.group(1), 16) for m in re.finditer(
    r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+) ", SHARED_AUTHORITY, re.M)}
NAMING_AUTHORITY = (ROOT / "disassembly/annotations/editorial-naming-uncertainty.cnf").read_text()
NAMING_ADDRESSES = {int(m.group(1), 16) for m in re.finditer(
    r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+) ", NAMING_AUTHORITY, re.M)}
PACKAGER=(ROOT/"tools/package-source-edition.py").read_text()
CHECKER=(ROOT/"tools/check-source.py").read_text()
SG=comment_groups(SOURCE); UG=comment_groups(UPSTREAM)
ADDRESSES={int(m.group(1),16) for m in re.finditer(r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+) ",AUTH,re.M)}

class Tests(unittest.TestCase):
    def test_01_revision(self): self.assertIn("Source/reference edition R66",SOURCE[:700])
    def test_02_plan_schema(self): self.assertEqual(PLAN["schema"],"ikplus-r63-editorial-comment-plan-v1")
    def test_03_latest_pass(self):
        self.assertEqual(PLAN["latest_pass"]["revision"],"R63")
        self.assertEqual(PLAN["latest_pass"]["topic"],"Whole-listing technical copyedit")
    def test_04_authority(self): self.assertEqual(PLAN["new_authority"],
                         "all maintained annotation files")
    def test_05_history(self): self.assertEqual(PLAN["history"],
                         "docs/research-history/whole-listing-copyedit-r62.json")
    def test_06_anchor_population(self):
        historical = set(HISTORY["addresses"])
        moved = historical - ADDRESSES
        self.assertEqual(len(ADDRESSES), 79)
        self.assertEqual(PLAN["r58_water_scenery_anchors"], 81)
        self.assertEqual(moved, {0x018F44, 0x019B92})
        self.assertIn(0x019B92, SHARED_ADDRESSES)
        self.assertIn(0x018F44, NAMING_ADDRESSES)
    def test_07_history_schema(self): self.assertEqual(HISTORY["schema"],"ikplus-r58-water-scenery-history-v1")
    def test_08_history_revisions(self):
        self.assertEqual(HISTORY["source_revision"],"R57"); self.assertEqual(HISTORY["new_revision"],"R58")
    def test_09_history_covers(self): self.assertTrue(ADDRESSES <= set(HISTORY["addresses"]))
    def test_10_no_round_chronology(self):
        body="\n".join(x for x in AUTH.splitlines() if x.startswith(("BANNER","COMMENT")))
        self.assertIsNone(re.search(r"\bR[0-9]+[a-z]?\b",body))
    def test_11_addresses_in_both(self): self.assertTrue(ADDRESSES<=set(SG) and ADDRESSES<=set(UG))
    def test_12_comments_sync(self):
        for a in ADDRESSES: self.assertEqual(SG[a]["comments"],UG[a]["comments"])
    def test_13_service_order(self):
        for s in ("restore previous fish mark","paint shoreline","dispatch the current ambient event"): self.assertIn(s,GUIDE)
    def test_14_twenty_one_rows(self): self.assertIn("Twenty-one water rows",GUIDE)
    def test_15_masks_not_cleared(self): self.assertIn("does not clear the two mask arrays",GUIDE)
    def test_16_drift_after_rebuild(self): self.assertIn("affects the next water rebuild",FLAT)
    def test_17_reflection_rows(self): self.assertIn("writes 21 fixed rows",GUIDE)
    def test_18_shoreline_formula(self):
        for s in ("plane 0 &= NOT mask","plane 1  = mask","plane 2  = mask"): self.assertIn(s,GUIDE)
    def test_19_foam_sites(self): self.assertIn("writes 24 one-byte sites",GUIDE)
    def test_20_event_table(self):
        for s in ("Birds","Hanging spider","Tiny crawler","Jumping fish","Falling leaf","Periscope"): self.assertIn(s,GUIDE)
    def test_21_request_priority(self): self.assertIn("visitor → periscope → fish → birds",GUIDE)
    def test_22_random_before_gate(self): self.assertIn("one random byte is consumed before",GUIDE)
    def test_23_bird_endpoint(self): self.assertIn("endpoint itself is not drawn",GUIDE)
    def test_24_bird_saved_before_reject(self): self.assertIn("written before horizontal rejection",GUIDE)
    def test_25_spider_rows(self): self.assertIn("rebuilds seven rows",GUIDE)
    def test_26_crawler_counts(self): self.assertIn("draws four rows but its cleanup restores five",GUIDE)
    def test_27_fish_random_samples(self): self.assertIn("Fish initialization uses two random samples",GUIDE)
    def test_28_fish_rows(self): self.assertIn("draws fourteen rows",GUIDE); self.assertIn("restores fifteen rows",GUIDE)
    def test_29_leaf_ring(self): self.assertIn("sixteen-address ring",GUIDE)
    def test_30_visitor_two_clocks(self): self.assertIn("two separate reads",GUIDE)
    def test_31_periscope_two_randoms(self): self.assertIn("two separate random samples",GUIDE)
    def test_32_periscope_tokens(self):
        for s in ("end the event with `$FF`","load a hold count","select a body frame"): self.assertIn(s,GUIDE)
    def test_33_stencil_alias(self): self.assertIn("address `$1A324`",GUIDE); self.assertIn("$1A320",GUIDE)
    def test_34_simple_language(self):
        self.assertNotIn("WHAT THE PLAYER SEES",AUTH); self.assertNotIn("HOW THE DATA IS REPRESENTED",AUTH)
    def test_35_packager_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"',PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)',PACKAGER)
        self.assertIn('"test-water-scenery-editorial.py"',PACKAGER)
    def test_36_checker_suite(self): self.assertIn('(\"test-water-scenery-editorial.py\", 39)',CHECKER)
    def test_37_chapter_no_release_history(self): self.assertNotRegex(GUIDE,r"\bR(?:12|13|17|42|57|58)\b")
    def test_38_authority_registered(self): self.assertIn("disassembly/annotations/editorial-water-scenery.cnf",PLAN["additional_authorities"])
    def test_39_history_registered(self): self.assertIn("docs/research-history/water-scenery-r57.json",PLAN["additional_history"])

if __name__ == '__main__': unittest.main()
