#!/usr/bin/env python3
"""Editorial contracts for the static-table and stored-asset catalog pass."""
from pathlib import Path
import json
import re
import runpy
import sys
import unittest

from editorial_test_text import reflow_aware
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from comment_layout import comment_groups

SOURCE = reflow_aware((ROOT / "source/ikplus.asm").read_text())
UPSTREAM = reflow_aware((ROOT / "disassembly/ikplus-annotated").read_text())
GUIDE = (ROOT / "docs/static-tables-and-assets.md").read_text()
CATALOG = json.loads((ROOT / "docs/static-table-catalog.json").read_text())
PLAN = json.loads((ROOT / "docs/editorial-comment-plan.json").read_text())
AUTH_PATH = ROOT / "disassembly/annotations/editorial-static-tables.cnf"
AUTH = AUTH_PATH.read_text()
HISTORY = json.loads((ROOT / "docs/research-history/static-tables-r60.json").read_text())
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
CHECKER = (ROOT / "tools/check-source.py").read_text()
INTRO = (ROOT / "tools/finish-source.py").read_text()
SG = comment_groups(SOURCE)
UG = comment_groups(UPSTREAM)
ADDRESSES = {int(m.group(1), 16) for m in re.finditer(
    r"^(?:BANNER|COMMENT) \$([0-9A-Fa-f]+) ", AUTH, re.M)}
ENTRIES = {entry["id"]: entry for entry in CATALOG["entries"]}


class Tests(unittest.TestCase):
    def test_01_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:800])

    def test_02_plan_schema(self):
        self.assertEqual(PLAN["schema"], "ikplus-r63-editorial-comment-plan-v1")

    def test_03_latest_pass(self):
        self.assertEqual(PLAN["latest_pass"]["revision"], "R63")
        self.assertEqual(PLAN["latest_pass"]["topic"], "Whole-listing technical copyedit")
        self.assertEqual(PLAN["latest_pass"]["anchors"], 1873)

    def test_04_authority_and_history(self):
        self.assertEqual(PLAN["new_authority"],
                         "all maintained annotation files")
        self.assertEqual(PLAN["history"],
                         "docs/research-history/whole-listing-copyedit-r62.json")

    def test_05_anchor_population(self):
        self.assertEqual(len(ADDRESSES), 31)
        self.assertEqual(PLAN["r61_static_table_anchors"], 31)

    def test_06_total_anchor_population(self):
        self.assertEqual(len(PLAN["anchors"]), 1873)
        self.assertEqual(len(PLAN["address_ranges"]), 1873)

    def test_07_history_schema(self):
        self.assertEqual(HISTORY["schema"], "ikplus-r61-static-tables-history-v1")

    def test_08_history_revisions(self):
        self.assertEqual(HISTORY["source_revision"], "R60")
        self.assertEqual(HISTORY["new_revision"], "R61")

    def test_09_history_covers_anchors(self):
        self.assertEqual(set(HISTORY["addresses"]), ADDRESSES)
        self.assertEqual(len(HISTORY["old_listing_comments"]), 31)
        self.assertEqual(len(HISTORY["old_upstream_comments"]), 31)

    def test_10_history_preserves_removed_directives(self):
        self.assertEqual(len(HISTORY["removed_annotation_directives"]), 198)
        self.assertGreater(HISTORY["old_rendered_comment_lines"],
                           HISTORY["new_rendered_comment_lines"])

    def test_11_catalog_schema(self):
        self.assertEqual(CATALOG["schema"], "ikplus-static-table-catalog-v1")

    def test_12_catalog_summary(self):
        self.assertEqual(CATALOG["summary"],
                         {"annotation_anchors": 31, "categories": 7, "entries": 31})

    def test_13_category_population(self):
        self.assertEqual([c["entry_count"] for c in CATALOG["categories"]],
                         [5, 3, 4, 3, 4, 4, 8])

    def test_14_catalog_ids_and_addresses_are_unique(self):
        entries = CATALOG["entries"]
        self.assertEqual(len({e["id"] for e in entries}), 31)
        self.assertEqual(len({e["address"] for e in entries}), 31)

    def test_15_catalog_addresses_match_authority(self):
        self.assertEqual({e["address"] for e in CATALOG["entries"]}, ADDRESSES)

    def test_16_catalog_extents_are_exclusive(self):
        for entry in CATALOG["entries"]:
            self.assertEqual(entry["byte_count"],
                             entry["end_exclusive"] - entry["address"])
            self.assertGreater(entry["byte_count"], 0)

    def test_17_catalog_validator(self):
        result = runpy.run_path(str(ROOT / "tools/validate-static-table-catalog.py"))
        self.assertEqual(result["validate"]()["status"], "PASS")

    def test_18_reader_chapter_and_no_chronology(self):
        self.assertIn("# Static tables and stored assets", GUIDE)
        self.assertNotRegex(GUIDE, r"\bR[0-9]+[a-z]?\b")

    def test_19_reader_defines_storage_vocabulary(self):
        for phrase in ("Stored shape", "Logical shape", "Selector", "Unit",
                       "Marker or boundary", "exclusive end"):
            self.assertIn(phrase, GUIDE)

    def test_20_comments_are_synchronized(self):
        self.assertTrue(ADDRESSES <= set(SG))
        self.assertTrue(ADDRESSES <= set(UG))
        plan_by_address = {entry["address"]: entry for entry in PLAN["anchors"]}
        for address in ADDRESSES:
            expected = list(UG[address]["comments"])
            expected.extend(plan_by_address[address].get("generated_comments", []))
            self.assertEqual(SG[address]["comments"], expected)

    def test_21_new_authority_owns_selected_addresses(self):
        for path in (ROOT / "disassembly/annotations").glob("*.cnf"):
            if path == AUTH_PATH:
                continue
            text = path.read_text()
            for address in ADDRESSES:
                self.assertNotRegex(text,
                    rf"^(?:BANNER|COMMENT) \${address:06X}\b")

    def test_22_move_boundaries(self):
        e = ENTRIES["move-boundaries"]
        self.assertEqual((e["byte_count"], e["logical_shape"]),
                         (42, "41 moves plus final exclusive boundary"))
        self.assertIn("final value 243 is a boundary, not terminator", e["marker_or_boundary"])

    def test_23_parallel_animation_streams(self):
        for key in ("pose-stream", "x-delta-stream", "frame-flag-stream"):
            self.assertEqual(ENTRIES[key]["byte_count"], 244)
            self.assertIn("243 used entries + 1 pad", ENTRIES[key]["logical_shape"])
        self.assertIn("Entry 243 is stored padding outside every move", SOURCE)

    def test_24_pose_spans_and_thresholds(self):
        e = ENTRIES["pose-spans-recovery"]
        self.assertEqual(e["byte_count"], 86)
        self.assertIn("125,100,75,50,25,0", SOURCE)

    def test_25_pose_offset_slots(self):
        e = ENTRIES["pose-offsets"]
        self.assertEqual(e["byte_count"], 384)
        self.assertIn("85 drawable + 3 empty + 8 absent", e["logical_shape"])
        self.assertIn("Zero means absent; it is not a terminator", SOURCE)

    def test_26_pose_packet_terminator(self):
        e = ENTRIES["pose-packets"]
        self.assertEqual((e["address"], e["end_exclusive"]), (0x4A1A0, 0x57810))
        self.assertIn("zero offset/count ends each list", e["marker_or_boundary"])

    def test_27_mirrored_table_is_runtime_workspace(self):
        self.assertEqual(ENTRIES["mirrored-pose-offsets"]["storage_kind"],
                         "runtime-generated workspace")
        self.assertIn("workspace, not initialized static pointers", SOURCE)

    def test_28_attack_family_shape(self):
        e = ENTRIES["attack-contact-family"]
        self.assertEqual(e["byte_count"], 108)
        self.assertIn("10 attack rows", e["logical_shape"])
        self.assertIn("$FF ends pose-ID lookup", e["marker_or_boundary"])

    def test_29_reaction_table_shape(self):
        e = ENTRIES["hit-reactions"]
        self.assertEqual(e["byte_count"], 40)
        self.assertEqual(e["logical_shape"], "10 rows by 4 facing pairs")

    def test_30_target_shape_reject_is_not_terminator(self):
        e = ENTRIES["target-pose-shapes"]
        self.assertEqual(e["byte_count"], 73)
        self.assertIn("$FF is reject value, not terminator", e["marker_or_boundary"])

    def test_31_contact_anchor_padding(self):
        e = ENTRIES["target-shape-anchors"]
        self.assertEqual(e["byte_count"], 217)
        self.assertIn("36 shapes by 6 lanes + 1 pad", e["logical_shape"])
        self.assertIn("final zero byte after 216 row bytes is padding", SOURCE)

    def test_32_planar_text_masks(self):
        e = ENTRIES["text-color-masks"]
        self.assertEqual(e["byte_count"], 128)
        self.assertEqual(e["stored_shape"], "16 records by 4 words")

    def test_33_hud_font_shape(self):
        e = ENTRIES["font-8x8"]
        self.assertEqual(e["byte_count"], 512)
        self.assertEqual(e["stored_shape"], "64 records by 8 bytes")

    def test_34_small_font_shape(self):
        e = ENTRIES["font-8x5"]
        self.assertEqual(e["byte_count"], 240)
        self.assertEqual(e["stored_shape"], "48 records by 5 bytes")

    def test_35_english_auxiliary_pointer_domains(self):
        e = ENTRIES["aux-en-pointers"]
        self.assertEqual(e["stored_shape"], "41 longwords")
        self.assertIn("25 nonzero + 16 null", e["logical_shape"])
        self.assertIn("25..31 select null", SOURCE)

    def test_36_scene_pointer_storage_and_gate(self):
        for key in ("scene-en-pointers", "scene-de-pointers"):
            self.assertEqual(ENTRIES[key]["stored_shape"], "42 longwords")
            self.assertIn("40 accepted", ENTRIES[key]["logical_shape"])

    def test_37_german_auxiliary_overread(self):
        e = ENTRIES["aux-de-pointers"]
        self.assertEqual(e["stored_shape"], "24 longwords")
        self.assertIn("IDs 24..31 overread following data", e["marker_or_boundary"])
        self.assertIn("reads following data outside this table", SOURCE)

    def test_38_message_stream_marker(self):
        for key in ("aux-en-pointers", "scene-en-pointers", "scene-de-pointers"):
            self.assertIn("streams end $9B", ENTRIES[key]["marker_or_boundary"])
        self.assertIn("105 physical streams", GUIDE)

    def test_39_pose_sound_family(self):
        e = ENTRIES["pose-sound-family"]
        self.assertEqual(e["byte_count"], 138)
        self.assertIn("8 arrays by 17 bytes + 2 pad bytes", e["stored_shape"])
        self.assertIn("$FF in result arrays means no selection", SOURCE)

    def test_40_effect_offset_arrays(self):
        for key in ("effect-starts", "effect-ends"):
            self.assertEqual(ENTRIES[key]["byte_count"], 128)
            self.assertIn("18 accepted IDs + 14 unused", ENTRIES[key]["logical_shape"])
        self.assertIn("Zero is a valid offset for ID 0", SOURCE)

    def test_41_effect_sample_bank(self):
        e = ENTRIES["effect-bank"]
        self.assertEqual(e["byte_count"], 81454)
        self.assertIn("81,454 bytes", GUIDE)
        self.assertIn("81,444 bytes", GUIDE)
        self.assertIn("not padding", SOURCE)

    def test_42_music_state_shape(self):
        e = ENTRIES["music-state"]
        self.assertEqual(e["byte_count"], 258)
        self.assertEqual(e["stored_shape"], "4 records by 62 bytes + 10 bytes")
        self.assertIn("fixed offsets; it has no record sentinel", SOURCE)

    def test_43_music_pattern_lists(self):
        expected = {"music-list-1": 237, "music-list-0": 245,
                    "music-list-2": 163, "music-list-3": 403}
        for key, count in expected.items():
            self.assertIn(f"{count} pointers", ENTRIES[key]["stored_shape"])
            self.assertIn("zero longword terminates/restarts list",
                          ENTRIES[key]["marker_or_boundary"])
        self.assertIn("trailer data, not consumed", SOURCE)

    def test_44_music_event_bank(self):
        e = ENTRIES["music-events"]
        self.assertEqual(e["byte_count"], 4400)
        self.assertEqual(e["logical_shape"], "1,054 parsed records")
        self.assertIn(
            "It ends one pattern view. It does not terminate the physical bank.",
            " ".join(GUIDE.split()))

    def test_45_music_descriptors(self):
        e = ENTRIES["music-descriptors"]
        self.assertEqual(e["byte_count"], 222)
        self.assertIn("18 records; 15 referenced", e["logical_shape"])
        self.assertIn("mode defines 8/14-byte size", e["marker_or_boundary"])

    def test_46_music_envelopes(self):
        e = ENTRIES["music-envelopes"]
        self.assertEqual(e["byte_count"], 238)
        self.assertIn("26 streams; 18 referenced", e["logical_shape"])
        self.assertIn("ends one stream", e["marker_or_boundary"])

    def test_47_package_metadata_and_members(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('RELEASE_TIMESTAMP = (2026, 11, 10, 22, 19, 0)', PACKAGER)
        self.assertIn('"validate-static-table-catalog.py"', PACKAGER)
        self.assertIn('"test-static-tables-editorial.py"', PACKAGER)

    def test_48_checker_and_introduction(self):
        self.assertIn('( "test-static-tables-editorial.py", 48)', CHECKER.replace('("', '( "'))
        self.assertIn("docs/static-tables-and-assets.md catalogs table counts", INTRO)
        self.assertIn("docs/static-tables-and-assets.md", SOURCE[:8000])


if __name__ == "__main__":
    unittest.main()
