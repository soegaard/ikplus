#!/usr/bin/env python3
"""Editorial contracts for the R43 startup, interrupt and frame pass."""
from pathlib import Path
import json
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
GUIDE = (ROOT / "docs/startup-interrupts-and-frames.md").read_text()
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())

class StartupInterruptEditorialTests(unittest.TestCase):
    def test_current_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:500])

    def test_reader_chapter_exists(self):
        self.assertIn("# Startup, interrupts and frame publication", GUIDE)

    def test_three_execution_domains_are_separate(self):
        self.assertIn("foreground code draws", GUIDE)
        self.assertIn("VBlank writes", GUIDE)
        self.assertIn("Copper changes", GUIDE)

    def test_trap_startup_does_not_return(self):
        self.assertIn("does not return", GUIDE)
        self.assertIn("original trap frame", GUIDE)
        self.assertIn("ENTER SUPERVISOR STARTUP THROUGH TRAP #0", SOURCE)

    def test_warm_signature_is_explained(self):
        self.assertIn("signature `$01010202`", GUIDE)
        self.assertIn("skips that one-time block", GUIDE)

    def test_restart_is_not_machine_startup(self):
        self.assertIn("`RestartGame` is different", GUIDE)
        self.assertIn("RESTART WITH FRESH FIGHT STATE", SOURCE)

    def test_level3_priority_is_explicit(self):
        self.assertIn("tests the live Copper request before", GUIDE)
        self.assertIn("LEVEL 3 INTERRUPT DISPATCH", SOURCE)

    def test_vblank_order_is_explicit(self):
        for phrase in ("promote one pending sampled effect", "step the music voices",
                       "write the selected display bitplane pointers",
                       "poll keyboard and joystick hardware"):
            self.assertIn(phrase, GUIDE)

    def test_suppressed_path_skips_later_work(self):
        self.assertIn("SUPPRESSED-DISPLAY LIST AND BLACK PALETTE", SOURCE)
        self.assertIn("returns before keyboard commands", SOURCE)

    def test_freeze_edits_exception_frame(self):
        self.assertIn("replaces the frame PC with", GUIDE)
        self.assertIn("PARK FOREGROUND EXECUTION", SOURCE)

    def test_restart_builds_new_frame(self):
        self.assertIn("pushes PC `$0AD4` and SR `$2000`", GUIDE)
        self.assertIn("RESTART BY BUILDING A NEW EXCEPTION FRAME", SOURCE)

    def test_plane_layout_is_exact(self):
        for value in ("base +   0", "base +  40", "base +  80", "base + 120"):
            self.assertIn(value, GUIDE)

    def test_copper_patch_is_not_direct_full_palette(self):
        self.assertIn("does not write the complete hardware palette", GUIDE)
        self.assertIn("PATCH SIX VALUE WORDS IN THE SCENE COPPER LIST", SOURCE)

    def test_frame_publication_is_not_atomic(self):
        self.assertIn("not protected as one interrupt transaction", SOURCE)
        self.assertIn("ordered RAM stores", GUIDE)

    def test_pointer_pairs_are_seven_pairs(self):
        self.assertIn("seven pairs of absolute addresses", GUIDE)
        self.assertIn("POINTER PAIRS FOR DOUBLE-BUFFERED", SOURCE)

    def test_tick_zero_still_waits_once(self):
        self.assertIn("zero still waits for one observed change", GUIDE)

    def test_raster_range_is_inclusive(self):
        self.assertIn("The range is inclusive", GUIDE)
        self.assertIn("no timeout", GUIDE)

    def test_authority_and_history_registered(self):
        self.assertIn("disassembly/annotations/editorial-startup-interrupts.cnf",
                      PLAN["additional_authorities"])
        self.assertIn("docs/research-history/startup-interrupts-r42.json",
                      PLAN["additional_history"])

    def test_packager_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)

    def test_guide_has_no_release_chronology(self):
        self.assertNotRegex(GUIDE, r"\\bR[0-9]+[a-z]?\\b")

if __name__ == "__main__":
    unittest.main()
