#!/usr/bin/env python3
"""Release contracts for the R66 navigation and final reference pass."""

from __future__ import annotations

import csv
import importlib.util
import io
import json
from pathlib import Path
import runpy
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from source_edition import config_identity, noncomment_identity

MANIFEST = json.loads((ROOT / "docs/navigation-reference.json").read_text())
STATIC = json.loads((ROOT / "docs/static-table-catalog.json").read_text())
BASELINE = json.loads((ROOT / "docs/editorial-baseline.json").read_text())
SOURCE = (ROOT / "source/ikplus.asm").read_text()
UPSTREAM = (ROOT / "disassembly/ikplus-annotated").read_text()
REFERENCE = (ROOT / "docs/reference-guide.md").read_text()
GLOSSARY = (ROOT / "docs/glossary.md").read_text()
LAYOUTS = (ROOT / "docs/data-layout-index.md").read_text()
ROUTES = (ROOT / "docs/reading-routes.md").read_text()
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
CHECKER = (ROOT / "tools/check-source.py").read_text()
ROWS = list(csv.DictReader(io.StringIO(
    (ROOT / "docs/landmark-index.tsv").read_text()), delimiter="\t"))

_spec = importlib.util.spec_from_file_location(
    "build_navigation_reference", ROOT / "tools/build-navigation-reference.py")
if _spec is None or _spec.loader is None:
    raise ImportError("Cannot load navigation-reference builder")
BUILDER = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(BUILDER)
VALIDATOR = runpy.run_path(str(ROOT / "tools/validate-navigation-reference.py"))
RESULT = VALIDATOR["validate"](ROOT)


def layout(identifier: str) -> dict:
    return next(item for item in MANIFEST["curated_layouts"]
                if item["id"] == identifier)


def row(label: str) -> dict:
    return next(item for item in ROWS if item["label"] == label)


class Tests(unittest.TestCase):
    def test_01_manifest_schema(self):
        self.assertEqual(MANIFEST["schema"], "ikplus-r66-navigation-reference-v1")

    def test_02_manifest_revision(self):
        self.assertEqual(MANIFEST["revision"], "R66")
        self.assertIn("Source/reference edition R66", SOURCE[:800])

    def test_03_subsystem_count(self):
        self.assertEqual(len(MANIFEST["subsystems"]), 17)

    def test_04_landmark_row_count(self):
        self.assertEqual(len(ROWS), 92)

    def test_05_distinct_landmark_count(self):
        self.assertEqual(len({item["label"] for item in ROWS}), 92)

    def test_06_glossary_term_count(self):
        self.assertEqual(len(MANIFEST["glossary"]), 51)

    def test_07_curated_layout_count(self):
        self.assertEqual(len(MANIFEST["curated_layouts"]), 12)

    def test_08_static_table_count(self):
        self.assertEqual(len(STATIC["entries"]), 31)

    def test_09_physical_layout_row_count(self):
        self.assertEqual(RESULT["physical_layout_rows"], 43)

    def test_10_representation_count(self):
        self.assertEqual(len(MANIFEST["representations"]), 8)

    def test_11_reading_route_count(self):
        self.assertEqual(len(MANIFEST["routes"]), 8)

    def test_12_generated_file_count(self):
        self.assertEqual(len(MANIFEST["generated_files"]), 6)

    def test_13_builder_check_passes(self):
        data, outputs = BUILDER.build_outputs(ROOT)
        self.assertEqual(data["summary"]["status"], "PASS")
        self.assertEqual(len(outputs), 6)

    def test_14_validator_passes(self):
        self.assertEqual(RESULT["status"], "PASS")
        self.assertEqual(RESULT["checked_local_links"], 194)

    def test_15_reference_guide_exists(self):
        self.assertTrue((ROOT / "docs/reference-guide.md").is_file())

    def test_16_glossary_exists(self):
        self.assertTrue((ROOT / "docs/glossary.md").is_file())

    def test_17_subsystem_map_exists(self):
        self.assertTrue((ROOT / "docs/subsystem-map.md").is_file())

    def test_18_data_layout_index_exists(self):
        self.assertTrue((ROOT / "docs/data-layout-index.md").is_file())

    def test_19_reading_routes_exists(self):
        self.assertTrue((ROOT / "docs/reading-routes.md").is_file())

    def test_20_landmark_tsv_exists(self):
        self.assertTrue((ROOT / "docs/landmark-index.tsv").is_file())

    def test_21_generated_outputs_are_exact(self):
        _, outputs = BUILDER.build_outputs(ROOT)
        for name, expected in outputs.items():
            self.assertEqual((ROOT / "docs" / name).read_text(), expected)

    def test_22_all_generated_local_links_are_valid(self):
        self.assertEqual(RESULT["checked_local_links"], 194)

    def test_23_no_automatic_lab_names_in_reference_prose(self):
        self.assertNotIn("LAB_", REFERENCE + GLOSSARY + LAYOUTS + ROUTES)

    def test_24_no_automatic_ext_names_in_reference_prose(self):
        self.assertNotIn("EXT_", REFERENCE + GLOSSARY + LAYOUTS + ROUTES)

    def test_25_evidence_legend_has_exact_storage(self):
        self.assertIn("Exact storage", REFERENCE)

    def test_26_evidence_legend_has_code_established_behavior(self):
        self.assertIn("Code-established behavior", REFERENCE)

    def test_27_evidence_legend_has_observed_runtime_behavior(self):
        self.assertIn("Observed runtime behavior", REFERENCE)

    def test_28_evidence_legend_has_perceptual_and_unresolved_categories(self):
        self.assertIn("Perceptual interpretation", REFERENCE)
        self.assertIn("Unresolved", REFERENCE)

    def test_29_glossary_keeps_concepts_separate(self):
        self.assertIn("Keep separate from", GLOSSARY)

    def test_30_data_ranges_use_exclusive_ends(self):
        self.assertIn("exclusive end", LAYOUTS)

    def test_31_image_size(self):
        item = layout("unpacked-image")
        self.assertEqual(item["end_exclusive"] - item["start"], 362496)

    def test_32_global_state_size(self):
        item = layout("global-state")
        self.assertEqual(item["end_exclusive"] - item["start"], 72)

    def test_33_session_state_size(self):
        item = layout("session-state")
        self.assertEqual(item["end_exclusive"] - item["start"], 828)

    def test_34_high_score_array_size(self):
        item = layout("high-score-arrays")
        self.assertEqual(item["end_exclusive"] - item["start"], 306)

    def test_35_framebuffer_a_size(self):
        item = layout("framebuffer-a")
        self.assertEqual(item["end_exclusive"] - item["start"], 32000)

    def test_36_framebuffer_b_size(self):
        item = layout("framebuffer-b")
        self.assertEqual(item["end_exclusive"] - item["start"], 32000)

    def test_37_each_contact_mask_size(self):
        for identifier in ("primary-mask-a", "primary-mask-b",
                           "secondary-mask-a", "secondary-mask-b"):
            item = layout(identifier)
            self.assertEqual(item["end_exclusive"] - item["start"], 8000)

    def test_38_orientation_route(self):
        self.assertIn("orientation", {item["id"] for item in MANIFEST["routes"]})

    def test_39_fight_update_route(self):
        self.assertIn("fight-update", {item["id"] for item in MANIFEST["routes"]})

    def test_40_verification_and_sound_routes(self):
        route_ids = {item["id"] for item in MANIFEST["routes"]}
        self.assertIn("verification", route_ids)
        self.assertIn("sound-design", route_ids)

    def test_41_dispatch_landmark(self):
        self.assertEqual(row("DispatchGameMode")["address"], "$000B38")

    def test_42_vblank_landmark(self):
        self.assertEqual(row("GameVBlankInterrupt")["address"], "$000F8E")

    def test_43_ball_bonus_landmark(self):
        self.assertEqual(row("EnterBonusRound")["address"], "$00B706")

    def test_44_bomb_bonus_landmark(self):
        self.assertEqual(row("EnterBombBonusRound")["address"], "$00C5AC")

    def test_45_landmark_source_lines_are_positive(self):
        self.assertTrue(all(int(item["source_line"]) > 0 for item in ROWS))

    def test_46_source_noncomment_identity(self):
        self.assertEqual(noncomment_identity(SOURCE), {
            "lines": 39240,
            "sha256": "38c39291a032d07e3993230bdf9c1663217833e707a0c3d2e73e0b3126e260dc",
        })

    def test_47_upstream_noncomment_identity(self):
        self.assertEqual(noncomment_identity(UPSTREAM), {
            "lines": 37570,
            "sha256": "2a88a12a65ee257fbcd17e39f3bb453ac12a06507c11fb01085c90bd9806b095",
        })

    def test_48_configuration_identity(self):
        self.assertEqual(config_identity(ROOT), {
            "lines": 3008,
            "sha256": "7831c4ce018335fbd0aaa2897237f6002aab386b32187f50ae7d16ade56346bc",
        })

    def test_49_r63_navigation_and_release_are_preserved(self):
        history = ROOT / "docs/research-history"
        self.assertTrue((history / "source-front-matter-r63.txt").is_file())
        self.assertTrue((history / "navigation-reference-r63.json").is_file())
        self.assertEqual(len(list((history / "r63-release").glob("*"))), 4)

    def test_50_release_boundary_and_packaging(self):
        evidence = json.loads((ROOT / "docs/evidence-baseline.json").read_text())
        self.assertEqual(evidence["new_emulator_captures"], 0)
        self.assertEqual(BASELINE["schema"], "ikplus-r66-editorial-baseline-v1")
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('("test-navigation-reference.py", 50)', CHECKER)


if __name__ == "__main__":
    unittest.main()
