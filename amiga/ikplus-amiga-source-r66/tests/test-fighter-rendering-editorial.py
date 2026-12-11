#!/usr/bin/env python3
"""Editorial contracts for fighter body drawing, contact masks and restoration."""
from pathlib import Path
import json
import re
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
UPSTREAM = reflow_aware((ROOT / "disassembly/ikplus-annotated").read_text())
GUIDE = (ROOT / "docs/fighter-drawing-and-restoration.md").read_text()
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
CHECKER = (ROOT / "tools/check-source.py").read_text()
AUTHORITY_PATH = ROOT / "disassembly/annotations/editorial-fighter-rendering.cnf"
AUTHORITY = AUTHORITY_PATH.read_text()
HISTORY_PATH = ROOT / "docs/research-history/fighter-rendering-r52.json"
SHARED_AUTHORITY = (ROOT / "disassembly/annotations/editorial-shared-utilities.cnf").read_text()
SHARED_ADDRESSES = {int(m.group(1), 16) for m in re.finditer(
    r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+) ", SHARED_AUTHORITY, re.M)}
NAMING_AUTHORITY = (ROOT / "disassembly/annotations/editorial-naming-uncertainty.cnf").read_text()
NAMING_ADDRESSES = {int(m.group(1), 16) for m in re.finditer(
    r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+) ", NAMING_AUTHORITY, re.M)}


class FighterRenderingEditorialTests(unittest.TestCase):
    def test_current_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:500])

    def test_reader_chapter_exists(self):
        self.assertIn("# Fighter body drawing, contact masks and restoration", GUIDE)

    def test_draw_order_starts_with_fighter_two(self):
        self.assertIn("Fighter 2 is drawn first", SOURCE)
        self.assertIn("fighter 2\none of fighters 0 and 1", GUIDE)

    def test_foreground_selector_uses_bit_zero(self):
        self.assertRegex(GUIDE, r"ForegroundFighterSelector` is reduced\s+to bit 0")
        self.assertIn("selector is masked to bit 0", SOURCE)

    def test_fixed_painter_dispatch_has_four_entries(self):
        self.assertIn("Four absolute pointers", SOURCE)
        self.assertRegex(GUIDE, r"entry 3 repeats the slot-2\s+entry")

    def test_fighter_painter_is_distinct_from_shared_object_painter(self):
        self.assertIn("fighter-specific path", GUIDE)
        self.assertRegex(GUIDE, r"separate from the shared masked-object\s+painter")

    def test_packet_header_fields_are_documented(self):
        for text in ("signed destination offset.W", "row count/control.W", "P0.W  P1.W  P2.W"):
            self.assertIn(text, GUIDE)

    def test_zero_whole_count_terminates_packet_list(self):
        self.assertIn("zero **whole** count word ends", GUIDE)
        self.assertIn("zero whole count word", SOURCE)

    def test_known_packet_height_domain(self):
        self.assertRegex(GUIDE, r"heights\s+from 1 through 74")
        self.assertIn("heights 1..74", SOURCE)

    def test_subword_phase_formula(self):
        self.assertIn("subword phase = 2 * (X AND 7)", GUIDE)
        self.assertIn("even rotations 0..14", SOURCE)

    def test_screen_base_formula(self):
        self.assertIn("DrawFramebufferPtr + $3BFC + ((X AND $F8) >> 2)", GUIDE)
        self.assertIn("screen row 96 minus four bytes", SOURCE)

    def test_local_clipping_limit_is_stated(self):
        self.assertIn("no horizontal clipping", SOURCE)
        self.assertIn("horizontal or vertical clipping", GUIDE)

    def test_opacity_is_or_of_three_source_planes(self):
        self.assertIn("M = P0 OR P1 OR P2", GUIDE)
        self.assertIn("Their OR is opacity M", SOURCE)

    def test_composition_formula(self):
        self.assertIn("new = (old AND NOT M) OR mapped_source", GUIDE)
        self.assertIn("(old AND NOT M) OR mapped-source", SOURCE)

    def test_fighter_zero_plane_map(self):
        self.assertIn("0, P0, P1, P2", GUIDE)
        self.assertIn("screen indexes 2,4,6,8,10,12,14", SOURCE)

    def test_fighter_one_plane_map(self):
        self.assertIn("P1, P0, P1, P2", GUIDE)
        self.assertIn("screen indexes 2,5,7,8,10,13,15", SOURCE)

    def test_fighter_two_plane_map(self):
        self.assertIn("P1, P0, 0, P2", GUIDE)
        self.assertIn("screen indexes 2,1,3,8,10,9,11", SOURCE)

    def test_screen_indexes_are_not_rgb(self):
        self.assertIn("planar palette indexes, not RGB", GUIDE)
        self.assertIn("planar color indexes", SOURCE)

    def test_restoration_record_is_six_bytes(self):
        self.assertIn("six-byte", GUIDE)
        self.assertRegex(GUIDE, r"destination\.L\s+original count/control\.W")

    def test_painter_has_no_restore_list_capacity_check(self):
        self.assertIn("does not check whether the list is full", GUIDE)
        self.assertIn("No local list-capacity check exists", SOURCE)

    def test_restore_row_count_difference(self):
        self.assertIn("restored rows = (stored count AND $7F) + 1", GUIDE)
        self.assertIn("restore loop copies `H+1` rows", GUIDE)

    def test_restore_storage_capacity(self):
        self.assertIn("360 bytes", GUIDE)
        self.assertIn("sixty six-byte records", GUIDE)

    def test_restore_reader_maximum(self):
        self.assertIn("at most 59 records", GUIDE)
        self.assertIn("at most 59", SOURCE)

    def test_zero_restore_record_terminators(self):
        self.assertRegex(GUIDE, r"zero destination or a\s+zero whole count word ends")

    def test_restore_copies_all_four_planes(self):
        self.assertIn("one longword is copied", GUIDE)
        self.assertIn("each of the four screen planes", GUIDE)

    def test_restore_can_clear_both_contact_images(self):
        self.assertIn("corresponding capture flags", GUIDE)
        self.assertIn("writable one-bit contact images", GUIDE)

    def test_contact_image_dimensions(self):
        self.assertIn("320×200 pixels", GUIDE)
        self.assertIn("forty bytes", GUIDE)

    def test_contact_read_and_write_pointers_are_distinct(self):
        self.assertIn("read by the contact tests", GUIDE)
        self.assertIn("work images being built", GUIDE)
        self.assertRegex(SOURCE, r"separately\s*;?\s*published read mask")

    def test_contact_address_formula(self):
        self.assertIn("40*quotient + remainder", GUIDE)
        self.assertIn("not reduced modulo 40", GUIDE)

    def test_lower_scene_restore_range(self):
        self.assertIn("rows 117 through 199", GUIDE)
        self.assertIn("rows 117..199", SOURCE)

    def test_null_pointer_and_empty_list_differ(self):
        self.assertRegex(GUIDE, r"zero pose pointer returns")
        self.assertRegex(GUIDE, r"nonzero\s+pointer can name an empty packet list")

    def test_dispatch_index_three_limit_is_explicit(self):
        self.assertRegex(GUIDE, r"entry 3 repeats the slot-2\s+entry")
        self.assertIn("does not behave like a normal fourth fighter slot", SOURCE)

    def test_direct_painter_register_limit_is_stated(self):
        self.assertIn("preserves A6 only", SOURCE)
        self.assertIn("other registers are scratch", SOURCE)

    def test_authority_has_exact_anchor_population(self):
        directives = [line for line in AUTHORITY.splitlines()
                      if line.startswith(("BANNER ", "COMMENT "))]
        addresses = {int(line.split()[1].replace("$", "0x"), 0) for line in directives}
        history = json.loads(HISTORY_PATH.read_text())
        historical = {int(a.replace("$", "0x"), 0) if isinstance(a, str) else a
                      for a in history["addresses"]}
        moved = historical - addresses
        self.assertEqual(len(addresses), 45)
        self.assertEqual(len(historical), 48)
        self.assertEqual(moved, {0x0096E0, 0x009722, 0x00AF00})
        self.assertTrue({0x009722, 0x00AF00} <= SHARED_ADDRESSES)
        self.assertIn(0x0096E0, NAMING_ADDRESSES)

    def test_authority_uses_current_not_historical_language(self):
        self.assertNotRegex(AUTHORITY, r"\bR(?:[0-9]+|[0-9]+[a-z])\b")
        self.assertNotIn("WHAT THE PLAYER SEES", AUTHORITY)
        self.assertNotIn("HOW THE DATA IS REPRESENTED", AUTHORITY)

    def test_history_preserves_replaced_r52_text(self):
        history = json.loads(HISTORY_PATH.read_text())
        self.assertEqual(history["schema"], "ikplus-r53-fighter-rendering-history-v1")
        self.assertEqual(history["source_revision"], "R52")
        self.assertEqual(history["new_revision"], "R53")
        self.assertEqual(len(history["addresses"]), 48)

    def test_plan_registers_r53_pass(self):
        self.assertEqual(PLAN["schema"], "ikplus-r63-editorial-comment-plan-v1")
        self.assertEqual(PLAN["latest_pass"]["revision"], "R63")
        self.assertEqual(PLAN["latest_pass"]["anchors"], 1873)
        self.assertEqual(PLAN["latest_pass"]["topic"],
                         "Whole-listing technical copyedit")
        self.assertEqual(len(PLAN["anchors"]), 1873)
        self.assertEqual(PLAN["r53_fighter_rendering_old_source_comment_lines"], 260)
        self.assertEqual(PLAN["r53_fighter_rendering_new_source_comment_lines"], 201)
        self.assertEqual(PLAN["r53_removed_directives"], 218)

    def test_packager_and_checker_include_r53_suite(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('"test-fighter-rendering-editorial.py"', PACKAGER)
        self.assertIn('("test-fighter-rendering-editorial.py", 38)', CHECKER)
        self.assertIn("(2026, 11, 10, 22, 19, 0)", PACKAGER)


if __name__ == "__main__":
    unittest.main()
