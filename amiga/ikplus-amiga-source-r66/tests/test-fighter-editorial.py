#!/usr/bin/env python3
"""Editorial contracts retained in the R40 source edition."""

from __future__ import annotations

import ast
from pathlib import Path
import re
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
GUIDE = (ROOT / "docs/fighter-input-and-animation.md").read_text()
FORMATTER = (ROOT / "tools/format-fighter-tables.py").read_text()
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()

STANDARD = {
    0x01: "Jump up",
    0x02: "Face punch",
    0x03: "Walk forward",
    0x04: "Shin kick",
    0x05: "Footsweep",
    0x06: "Stomach punch",
    0x07: "Walk backward",
    0x08: "Reverse punch",
    0x09: "Flying kick",
    0x0A: "Head butt",
    0x0B: "Stomach kick",
    0x0C: "Face kick",
    0x0D: "Reverse footsweep",
    0x0E: "Reverse back kick",
    0x0F: "Back flip",
    0x10: "Double head-kick",
}


def formatter_names():
    tree = ast.parse(FORMATTER)
    for node in tree.body:
        if isinstance(node, ast.Assign):
            for target in node.targets:
                if isinstance(target, ast.Name) and target.id == "MOVE_NAMES":
                    return ast.literal_eval(node.value)
    raise AssertionError("MOVE_NAMES not found")


class FighterEditorialTests(unittest.TestCase):
    def test_current_revision_is_r42(self):
        self.assertIn("Source/reference edition R66", SOURCE[:500])

    def test_standard_move_names_are_maintained(self):
        names = formatter_names()
        self.assertEqual({key: names[key] for key in STANDARD}, STANDARD)

    def test_context_move_name_is_explicitly_descriptive(self):
        self.assertEqual(formatter_names()[0x14],
                         "Context move (original name unknown)")

    def test_named_rows_appear_in_all_three_streams(self):
        for move, name in STANDARD.items():
            heading = f"; Move ${move:02X} - {name}:"
            self.assertEqual(SOURCE.count(heading), 3, heading)

    def test_context_row_appears_in_all_three_streams(self):
        heading = "; Move $14 - Context move (original name unknown):"
        self.assertEqual(SOURCE.count(heading), 3)

    def test_flying_kick_pose_row_is_exact(self):
        self.assertRegex(
            SOURCE,
            r"; Move \$09 - Flying kick: 7 entries, stream offsets 41\.\.47\n"
            r"\s*DC\.B\s+5,22,69,69,23,5,0\s*;09e5d",
        )

    def test_flying_kick_flag_row_is_exact(self):
        self.assertRegex(
            SOURCE,
            r"; Move \$09 - Flying kick: 7 entries, stream offsets 41\.\.47\n"
            r"\s*DC\.B\s+\$45,\$40,\$40,\$41,\$01,\$00,\$10\s*;0a045",
        )

    def test_flag_comments_separate_rendering_and_contact(self):
        self.assertIn("$01 is drawing priority, not attack", SOURCE)
        self.assertIn("$40 does not mean", SOURCE)
        self.assertIn("that the current pose can hit.", SOURCE)

    def test_contact_comments_name_pose_as_attack_gate(self):
        self.assertIn("ATTACK CONTACT TABLE FAMILY: TEN ATTACK ROWS", SOURCE)
        self.assertIn("AttackPoseIds stores ten pose IDs", SOURCE)
        self.assertIn("Move IDs and frame flags do not index this family.", SOURCE)

    def test_guide_lists_all_standard_moves(self):
        for move, name in STANDARD.items():
            self.assertIn(f"`$%02X` | {name}" % move, GUIDE)

    def test_guide_explains_context_substitutions(self):
        self.assertIn("Up + Back | move `$14` | move `$14`", GUIDE)
        self.assertIn("Back | move `$14` | move `$14`", GUIDE)
        self.assertIn("Down + Back | move `$06` | move `$06`", GUIDE)

    def test_guide_separates_threat_from_hit_permission(self):
        self.assertIn("This is not hit permission.", GUIDE)
        self.assertIn("`$40` means the move is in a threat phase", GUIDE)

    def test_guide_records_ten_attack_poses(self):
        self.assertIn("$0E, $10, $12, $14, $15, $1B, $20, $43, $45, $44", GUIDE)

    def test_packager_uses_current_release_metadata(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertNotIn("(2026, 10, 29, 12, 0, 0)", PACKAGER)


if __name__ == "__main__":
    unittest.main()
