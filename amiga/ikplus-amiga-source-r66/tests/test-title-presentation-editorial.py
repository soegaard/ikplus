#!/usr/bin/env python3
"""Editorial contracts for the R55 title-presentation detail pass."""
from pathlib import Path
import json
import re
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
UPSTREAM = reflow_aware((ROOT / "disassembly/ikplus-annotated").read_text())
GUIDE = (ROOT / "docs/title-animation-and-panels.md").read_text()
GUIDE_FLAT = " ".join(GUIDE.split())
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
AUTHORITY = (ROOT / "disassembly/annotations/editorial-title-presentation.cnf").read_text()
HISTORY = json.loads((ROOT / "docs/research-history/title-presentation-r54.json").read_text())
SHARED_AUTHORITY = (ROOT / "disassembly/annotations/editorial-shared-utilities.cnf").read_text()
SHARED_ADDRESSES = {int(m.group(1), 16) for m in re.finditer(
    r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+) ", SHARED_AUTHORITY, re.M)}
NAMING_AUTHORITY = (ROOT / "disassembly/annotations/editorial-naming-uncertainty.cnf").read_text()
NAMING_ADDRESSES = {int(m.group(1), 16) for m in re.finditer(
    r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+) ", NAMING_AUTHORITY, re.M)}
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
CHECKER = (ROOT / "tools/check-source.py").read_text()

class TitlePresentationEditorialTests(unittest.TestCase):
    def test_01_current_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:600])

    def test_02_reader_chapter_exists(self):
        self.assertIn("# Title preview, particles, puzzle and panels", GUIDE)

    def test_03_authority_has_43_addresses(self):
        directives = [l for l in AUTHORITY.splitlines() if l.startswith(("BANNER ", "COMMENT "))]
        addresses = {int(l.split()[1].replace("$", "0x"), 0) for l in directives}
        historical = set(HISTORY["addresses"])
        moved = historical - addresses
        self.assertEqual(len(addresses), 40)
        self.assertEqual(len(historical), 43)
        self.assertEqual(moved, {0x00255E, 0x00294A, 0x00299C})
        self.assertTrue({0x00294A, 0x00299C} <= SHARED_ADDRESSES)
        self.assertIn(0x00255E, NAMING_ADDRESSES)

    def test_04_authority_uses_current_language(self):
        self.assertNotIn("WHAT THE PLAYER SEES", AUTHORITY)
        self.assertNotIn("HOW THE DATA IS REPRESENTED", AUTHORITY)
        self.assertNotRegex(AUTHORITY, r"\bR[0-9]+[a-z]?\b")

    def test_05_history_preserves_r54_text(self):
        self.assertEqual(HISTORY["schema"], "ikplus-r55-title-presentation-history-v1")
        self.assertEqual(HISTORY["source_revision"], "R54")
        self.assertEqual(HISTORY["new_revision"], "R55")
        self.assertEqual(len(HISTORY["addresses"]), 43)

    def test_06_plan_registers_r55(self):
        self.assertEqual(PLAN["schema"], "ikplus-r63-editorial-comment-plan-v1")
        self.assertEqual(PLAN["latest_pass"]["revision"], "R63")
        self.assertEqual(PLAN["latest_pass"]["anchors"], 1873)
        self.assertEqual(len(PLAN["anchors"]), 1873)

    def test_07_preview_history_sizes(self):
        self.assertIn("160×40", GUIDE)
        self.assertIn("800", GUIDE)
        self.assertIn("80×20", GUIDE)
        self.assertIn("200", GUIDE)

    def test_08_history_clear_includes_extra_longword(self):
        self.assertIn("4001 longwords", GUIDE)
        self.assertIn("$6CCA0", GUIDE)

    def test_09_capture_slot_schedule(self):
        for value in ("frame word 0", "slot 1 at 16", "slot 2 at 32"):
            self.assertIn(value, GUIDE)

    def test_10_drain_visit_count(self):
        self.assertIn("18 drain visits", GUIDE)
        self.assertIn("exits on visit 19", SOURCE)

    def test_11_replica_entry_count(self):
        self.assertIn("Twenty-two entries", GUIDE)
        self.assertIn("eleven normal and eleven reflected", GUIDE)

    def test_12_replica_ring_formula(self):
        self.assertIn("(TitlePreviewFrame + phase) AND 15", GUIDE)

    def test_13_replica_row_widths(self):
        self.assertIn("20 bytes per source row", GUIDE)
        self.assertIn("10 bytes per row", GUIDE)

    def test_14_decimator_is_point_sampling(self):
        self.assertIn("point sampling, not averaging", GUIDE_FLAT)
        self.assertIn("DECIMATE TWO MASK WORDS TO ONE", SOURCE)

    def test_15_reflection_reverses_bits_and_words(self):
        self.assertIn("reverses all sixteen bits", GUIDE)
        self.assertIn("reverses word order", GUIDE_FLAT)

    def test_16_particle_record_layout(self):
        self.assertIn("X, Y, dX, dY, previous pixel mask, previous byte offset", GUIDE)
        self.assertIn("300 six-word records", GUIDE)

    def test_17_particles_use_six_fraction_bits(self):
        self.assertIn("six fractional bits", GUIDE)

    def test_18_particle_velocity_range(self):
        self.assertIn("-256..255", GUIDE)
        self.assertIn("-128..127", GUIDE)

    def test_19_particle_tick_domains(self):
        for value in ("0..299", "300..389", "390..32767"):
            self.assertIn(value, GUIDE)

    def test_20_particle_bounds(self):
        self.assertIn("X = $1540..$397F", GUIDE_FLAT)
        self.assertIn("Y = $0B40..$257F", GUIDE_FLAT)

    def test_21_palette_publication_order(self):
        self.assertIn("stage handler runs afterward", GUIDE)
        self.assertIn("PUBLISH THE CURRENT TITLE PALETTE", SOURCE)

    def test_22_stage_domain(self):
        self.assertIn("indices 0..31", GUIDE)
        self.assertIn("Index 32 marks completion", GUIDE)

    def test_23_puzzle_shape(self):
        self.assertIn("10×6 grid of 60 tiles", GUIDE)
        self.assertIn("16 pixels wide", GUIDE)
        self.assertIn("13 rows high", GUIDE)

    def test_24_puzzle_strides(self):
        self.assertIn("7, 37, 13 or 17", GUIDE_FLAT)
        self.assertIn("coprime to 60", GUIDE)

    def test_25_direction_order(self):
        self.assertIn("right, down, left, up", GUIDE)

    def test_26_schedule_has_final_visit(self):
        self.assertIn("one final dispatch visit", GUIDE_FLAT)

    def test_27_tile_step_counts(self):
        self.assertIn("sixteen calls", GUIDE)
        self.assertIn("thirteen calls", GUIDE)

    def test_28_split_has_two_eighty_call_passes(self):
        self.assertIn("two 80-call passes", GUIDE)

    def test_29_palette_rotation_domain(self):
        self.assertIn("entries 9..15", GUIDE)
        self.assertIn("Seven admitted calls", GUIDE_FLAT)

    def test_30_help_stream_bounds(self):
        self.assertIn("consumes 154 words", GUIDE)
        self.assertIn("eight stored zero words", GUIDE)

    def test_31_help_commands(self):
        self.assertIn("14 cycles", GUIDE)
        self.assertIn("4 cycles", GUIDE)
        self.assertIn("3 cycles", GUIDE_FLAT)

    def test_32_logo_copy_height(self):
        self.assertIn("121 rows", GUIDE)
        self.assertIn("Y40..160", GUIDE)

    def test_33_masked_credit_boundary(self):
        self.assertIn("share one boundary row", GUIDE)
        self.assertIn("screen Y102", GUIDE)

    def test_34_full_credit_result(self):
        self.assertIn("81 opaque rows", GUIDE)
        self.assertIn("leaving 79 copied rows", GUIDE)

    def test_35_help_panel_height(self):
        self.assertIn("opaque 120-row", GUIDE)
        self.assertIn("X160..319", GUIDE)

    def test_36_both_listings_receive_headings(self):
        for heading in ("CLEAR TITLE HISTORY IN A REUSED MASK BUFFER", "INITIALIZE THE TITLE TILE PUZZLE", "COPY THE TITLE HELP PANEL"):
            self.assertIn(heading, SOURCE)
            self.assertIn(heading, UPSTREAM)

    def test_37_packager_and_checker_include_suite(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)
        self.assertIn('"test-title-presentation-editorial.py"', PACKAGER)
        self.assertIn('(\"test-title-presentation-editorial.py\", 37)', CHECKER)

if __name__ == "__main__":
    unittest.main()
