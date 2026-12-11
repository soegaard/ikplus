#!/usr/bin/env python3
"""Editorial contracts for packed artwork, text and shared CPU graphics."""
from pathlib import Path
import json
import re
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
GUIDE = (ROOT / "docs/graphics-text-and-packed-art.md").read_text()
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
HISTORY = ROOT / "docs/research-history/graphics-text-r43.json"
AUTHORITY = (ROOT / "disassembly/annotations/editorial-graphics-text.cnf").read_text()


class GraphicsTextEditorialTests(unittest.TestCase):
    def test_current_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:500])

    def test_reader_chapter_exists(self):
        self.assertIn("# Packed artwork, text and shared drawing services", GUIDE)

    def test_four_plane_row_layout(self):
        for value in ("row +   0", "row +  40", "row +  80", "row + 120",
                      "row + 160"):
            self.assertIn(value, GUIDE)

    def test_cpu_painter_is_not_hardware_blitter(self):
        self.assertIn("ordinary 68000 code", GUIDE)
        self.assertIn("do not program the Amiga hardware Blitter", GUIDE)
        self.assertIn("This is CPU drawing", SOURCE)

    def test_art_conversion_is_not_decompression(self):
        self.assertIn("word permutation, not decompression", GUIDE)
        self.assertIn("it is not decompression", SOURCE)

    def test_three_art_banks_are_named(self):
        for phrase in ("the background", "sprite sheet", "title graphics sheet"):
            self.assertIn(phrase, GUIDE)

    def test_mirror_pointer_rule_is_explicit(self):
        self.assertIn("keeping zero entries zero", GUIDE)
        self.assertIn("add $F600", SOURCE)

    def test_three_text_paths_are_distinct(self):
        for heading in ("### HUD glyphs", "### Scene-message glyphs",
                        "### Small glyphs"):
            self.assertIn(heading, GUIDE)

    def test_hud_replaces_whole_cell(self):
        self.assertIn("replaces the complete eight-pixel cell", GUIDE)
        self.assertIn("DRAW ONE 8-BY-8 HUD GLYPH", SOURCE)

    def test_scene_text_preserves_backing(self):
        self.assertIn("preserves pixels outside the font shape", GUIDE)
        self.assertIn("zero font bits leave the existing picture unchanged", SOURCE)

    def test_small_font_has_two_buffer_policies(self):
        self.assertIn("both fixed buffers or only to the current buffer", GUIDE)
        self.assertIn("DRAW ONE SMALL GLYPH IN BOTH FIXED BUFFERS", SOURCE)
        self.assertIn("DRAW ONE SMALL GLYPH IN THE CURRENT BUFFER", SOURCE)

    def test_color_masks_are_not_rgb(self):
        self.assertIn("They are not RGB colors", GUIDE)
        self.assertIn("not RGB color values", SOURCE)

    def test_pixel_and_coarse_entries_are_documented(self):
        self.assertIn("pixel-X entry", GUIDE)
        self.assertIn("coarse-X entry", GUIDE)
        self.assertIn("DRAW A MASKED OBJECT: PIXEL-X ENTRY", SOURCE)
        self.assertIn("DRAW A MASKED OBJECT: COARSE-X ENTRY", SOURCE)

    def test_transparency_formula_is_present(self):
        self.assertIn("(old AND NOT M) OR sourcePlane", GUIDE)
        self.assertIn("Source color zero is transparent", GUIDE)

    def test_restore_and_capture_are_independent(self):
        self.assertIn("two independent side effects", GUIDE)
        self.assertIn("selected independently", SOURCE)

    def test_vblank_disables_recording_and_capture(self):
        self.assertIn("Drawing during VBlank disables both features", GUIDE)
        self.assertIn("VBlank drawing", SOURCE)

    def test_background_restore_formula_is_present(self):
        self.assertIn("(old AND NOT M) OR (background AND M)", GUIDE)
        self.assertIn("RESTORE PREPARED MASKED BACKGROUND ROWS", SOURCE)

    def test_contact_results_are_bits_not_counts(self):
        self.assertIn("accumulated overlap bits", GUIDE)
        self.assertIn("not pixel counts", SOURCE)

    def test_planar_text_tables_are_named(self):
        self.assertIn("PlanarTextColorMasks", GUIDE)
        self.assertIn("Font8x8Rows", SOURCE)
        self.assertIn("Font8x5Rows", SOURCE)

    def test_artwork_banners_are_present(self):
        self.assertIn("PREPARE THE THREE STORED ART BANKS ONCE", SOURCE)
        self.assertIn("BUILD THE OPPOSITE-FACING FIGHTER ART", SOURCE)

    def test_shared_compositor_banner_is_present(self):
        self.assertIn("COMPOSE MASKED FOUR-PLANE PIXELS WITH THE CPU", SOURCE)
        self.assertIn("LOCATE THE TWO ONE-PLANE CONTACT BUFFERS", SOURCE)

    def test_history_record_exists(self):
        data = json.loads(HISTORY.read_text())
        self.assertEqual(data["baseline"], "R43 source edition")
        self.assertEqual(len(data["addresses"]), 72)

    def test_r44_pass_remains_registered(self):
        self.assertEqual(PLAN["r44_graphics_text_anchors"], 72)
        self.assertIn("disassembly/annotations/editorial-graphics-text.cnf",
                      PLAN["additional_authorities"])
        self.assertIn("docs/research-history/graphics-text-r43.json",
                      PLAN["additional_history"])

    def test_plan_population_includes_later_passes(self):
        self.assertGreaterEqual(len(PLAN["anchors"]), 739)
        self.assertEqual(PLAN["r44_graphics_text_anchors"], 72)

    def test_packager_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)

    def test_source_package_includes_this_suite(self):
        self.assertIn('"test-graphics-text-editorial.py"', PACKAGER)

    def test_guide_has_no_release_chronology(self):
        self.assertNotRegex(GUIDE, r"\bR[0-9]+[a-z]?\b")

    def test_source_uses_simple_current_terms(self):
        self.assertNotIn("VERIFIED:", AUTHORITY)
        self.assertIn("stored artwork order versus prepared runtime plane order", GUIDE)


if __name__ == "__main__":
    unittest.main()
