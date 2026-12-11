#!/usr/bin/env python3
"""R35 independent original-table/source models; no gameplay is synthesized."""

from __future__ import annotations

import copy
import importlib.util
import itertools
import json
from pathlib import Path
import sys
import unittest


sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location(
    "r35_special_contact_model", ROOT / "tools/special_contact_model.py")
MODEL = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODEL)


class SpecialContactModelTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.extracted = json.loads((ROOT / "docs/fighter-contact-tables.json").read_text())
        cls.contracts = json.loads((ROOT / "docs/fighter-contact-contracts.json").read_text())
        cls.ai = json.loads((ROOT / "docs/ai-table-contracts.json").read_text())
        cls.tables = MODEL.load_tables(cls.extracted, cls.contracts, cls.ai)
        cls.source = (ROOT / "source/ikplus.asm").read_text()

    def test_original_image_identity(self):
        self.assertEqual(self.extracted["provenance"]["sha256"], MODEL.RETAIL_SHA256)
        self.assertEqual(self.extracted["provenance"]["load_address"], 0x600)

    def test_all_selected_tables_agree_independently(self):
        self.assertEqual(set(self.tables), set(MODEL.TABLE_PINS))
        self.assertEqual(len(self.tables["TargetPoseContactShapes"]), 73)

    def test_mutated_extracted_score_rejected(self):
        changed = copy.deepcopy(self.extracted)
        next(row for row in changed["tables"] if row["label"] ==
             "HitClass2ScoreHundredsBcd")["bytes"][4] ^= 1
        with self.assertRaises(ValueError):
            MODEL.load_tables(changed, self.contracts, self.ai)

    def test_mutated_geometry_flag_rejected(self):
        changed = copy.deepcopy(self.contracts)
        changed["tables"]["PairGeometrySinglePointFlags"]["bytes"][1] = 1
        with self.assertRaises(ValueError):
            MODEL.load_tables(self.extracted, changed, self.ai)

    def test_disagreeing_ai_audit_rejected(self):
        changed = copy.deepcopy(self.ai)
        changed["tables"]["PairGeometrySinglePointFlags"]["bytes"][6] = 1
        with self.assertRaises(ValueError):
            MODEL.load_tables(self.extracted, self.contracts, changed)

    def test_original_audit_address_change_rejected(self):
        changed = copy.deepcopy(self.contracts)
        changed["tables"]["HitClass1ScoreHundredsBcd"]["address"] += 1
        with self.assertRaises(ValueError):
            MODEL.load_tables(self.extracted, changed, self.ai)

    def test_original_identity_change_rejected(self):
        changed = copy.deepcopy(self.extracted)
        changed["provenance"]["sha256"] = "0" * 64
        with self.assertRaises(ValueError):
            MODEL.load_tables(changed, self.contracts, self.ai)

    def test_duplicate_extracted_table_rejected(self):
        changed = copy.deepcopy(self.extracted)
        changed["tables"].append(copy.deepcopy(changed["tables"][0]))
        with self.assertRaises(ValueError):
            MODEL.load_tables(changed, self.contracts, self.ai)

    def test_complete_source_ranges_and_order_anchors(self):
        report = MODEL.source_contract(self.source, self.contracts)
        self.assertEqual(report["status"], "PASS")
        self.assertEqual(len(report["ranges"]), 4)
        self.assertEqual(report["order_anchors"], 14)
        self.assertEqual(sum(r["end_exclusive"] - r["start"]
                             for r in report["ranges"]), 580)

    def test_changed_class_branch_rejected(self):
        changed = self.source.replace(";07aae: 67000044", ";07aae: 66000044", 1)
        self.assertNotEqual(changed, self.source)
        with self.assertRaises(ValueError):
            MODEL.source_contract(changed, self.contracts)

    def test_missing_clamp_instruction_rejected(self):
        changed = "\n".join(line for line in self.source.splitlines()
                            if ";07cfc:" not in line)
        with self.assertRaises(ValueError):
            MODEL.source_contract(changed, self.contracts)

    def test_changed_round_end_threshold_rejected(self):
        changed = self.source.replace(";06214: 0c38000607d2", ";06214: 0c38000707d2", 1)
        with self.assertRaises(ValueError):
            MODEL.source_contract(changed, self.contracts)

    def test_comment_changes_do_not_change_contract(self):
        changed = "; New explanatory comment, no instructions changed.\n" + self.source
        self.assertEqual(MODEL.source_contract(changed, self.contracts),
                         MODEL.source_contract(self.source, self.contracts))

    def test_duplicate_opcode_address_rejected(self):
        row = next(line for line in self.source.splitlines() if ";07aae:" in line)
        with self.assertRaises(ValueError):
            MODEL.source_contract(self.source + "\n" + row + "\n", self.contracts)

    def test_exact_eight_class_selections(self):
        self.assertEqual([MODEL.select_hit_class(g, self.tables) for g in range(8)],
                         [1, 2, 1, 1, 1, 1, 2, 1])

    def test_stored_tail_not_part_of_geometry_domain(self):
        for value in (-1, 8, 9, 15, 255):
            with self.subTest(value=value), self.assertRaises(ValueError):
                MODEL.select_hit_class(value, self.tables)

    def test_face_to_face_geometry_codes(self):
        self.assertEqual(MODEL.pair_geometry(40, 60, 0, 1), 1)
        self.assertEqual(MODEL.pair_geometry(60, 40, 1, 0), 6)

    def test_same_facing_uses_class_one(self):
        for ax, tx, facing in itertools.product((10, 40, 150, 245), repeat=3):
            facing &= 1
            g = MODEL.pair_geometry(ax, tx, facing, facing)
            self.assertEqual(MODEL.select_hit_class(g, self.tables), 1)

    def test_equal_references_use_nonnegative_geometry_bit(self):
        self.assertEqual(MODEL.pair_geometry(40, 40, 0, 0), 4)
        self.assertEqual(MODEL.pair_geometry(40, 40, 1, 1), 7)

    def test_wrapped_reference_delta_is_signed(self):
        # 0-200 wraps to +56; an unbounded x comparison gives the wrong bit.
        self.assertEqual(MODEL.pair_geometry(0, 200, 0, 0), 4)
        self.assertEqual(MODEL.pair_geometry(0, 128, 0, 0), 0)
        self.assertEqual(MODEL.pair_geometry(255, 0, 0, 0), 0)

    def test_full_binary_facing_geometry_domain(self):
        observed = set()
        for ax, tx, af, tf in itertools.product(range(256), range(256), range(2), range(2)):
            g = MODEL.pair_geometry(ax, tx, af, tf)
            # Independent signed interpretation via a one-byte buffer.
            diff = ((ax + 12 + 16 * af) - (tx + 12 + 16 * tf)) % 256
            sign = int.from_bytes(bytes([diff]), "big", signed=True)
            self.assertEqual(g, 4 * int(sign >= 0) + 2 * af + tf)
            observed.add(g)
        self.assertEqual(observed, set(range(8)))

    def test_nonbinary_facing_rejected(self):
        for value in (-1, 2, 255, True, 0.0):
            with self.subTest(value=value), self.assertRaises(ValueError):
                MODEL.pair_geometry(40, 60, value, 1)

    def test_shape13_only_clears_for_zero_or_seven(self):
        self.assertEqual([MODEL.select_target_shape(0x1A, 4, g, self.tables)
                          for g in range(8)], [0, 19, 19, 19, 19, 19, 19, 0])

    def test_shape13_clear_does_not_select_class_two(self):
        for g in range(8):
            shape = MODEL.select_target_shape(0x1A, 4, g, self.tables)
            if shape == 0:
                self.assertEqual(MODEL.select_hit_class(g, self.tables), 1)
            if MODEL.select_hit_class(g, self.tables) == 2:
                self.assertEqual(shape, 0x13)

    def test_shape13_rule_independent_of_attack_index(self):
        for attack in range(10):
            self.assertEqual(MODEL.select_target_shape(0x1A, attack, 7, self.tables), 0)
            self.assertEqual(MODEL.select_target_shape(0x1A, attack, 6, self.tables), 19)

    def test_shape23_substitution_is_separate(self):
        for g in range(8):
            self.assertEqual(MODEL.select_target_shape(0x20, 2, g, self.tables), 0x23)
            self.assertEqual(MODEL.select_target_shape(0x20, 4, g, self.tables), 0x17)

    def test_unmapped_pose_returns_no_shape(self):
        for pose, value in enumerate(self.tables["TargetPoseContactShapes"]):
            if value == 255:
                self.assertIsNone(MODEL.select_target_shape(pose, 0, 1, self.tables))

    def test_other_mapped_shapes_unchanged(self):
        for pose, original in enumerate(self.tables["TargetPoseContactShapes"]):
            if original not in (19, 23, 255):
                for g in range(8):
                    self.assertEqual(MODEL.select_target_shape(pose, 2, g, self.tables), original)

    def test_out_of_table_pose_and_attack_are_not_emulated(self):
        for pose, attack, g in ((73, 0, 1), (255, 0, 1), (0, 10, 1), (0, 0, 8)):
            with self.subTest(pose=pose, attack=attack, g=g), self.assertRaises(ValueError):
                MODEL.select_target_shape(pose, attack, g, self.tables)

    def test_all_ten_scores_for_both_classes(self):
        expected = {
            1: [100, 400, 200, 400, 200, 500, 200, 1000, 400, 1000],
            2: [200, 800, 400, 800, 400, 1000, 400, 1000, 800, 1000],
        }
        for hit_class in (1, 2):
            self.assertEqual([MODEL.bcd_hundreds_to_points(v) for v in
                              self.tables[f"HitClass{hit_class}ScoreHundredsBcd"]],
                             expected[hit_class])

    def test_class_two_is_not_universally_double_score(self):
        same = []
        for attack in range(10):
            a = MODEL.accepted_contact_award(attack, 0, 0, 1, [0, 0, 0], [1, 1, 0], self.tables)
            b = MODEL.accepted_contact_award(attack, 1, 0, 1, [0, 0, 0], [1, 1, 0], self.tables)
            self.assertEqual((a["pending_points"], b["pending_points"]), (1, 2))
            if a["score_points"] == b["score_points"]:
                same.append(attack)
            else:
                self.assertEqual(b["score_points"], 2 * a["score_points"])
        self.assertEqual(same, [7, 9])

    def test_bcd_ten_is_one_thousand_not_sixteen_hundred(self):
        self.assertEqual(MODEL.bcd_hundreds_to_points(0x10), 1000)
        self.assertEqual(MODEL.bcd_hundreds_to_points(0x99), 9900)

    def test_display_decoder_rejects_invalid_bcd(self):
        # This is decoder validation, NOT a claim that the original ABCD validates.
        for value in (0x0A, 0x1F, 0xA0, 0xFF):
            with self.assertRaises(ValueError):
                MODEL.bcd_hundreds_to_points(value)

    def test_human_and_ai_ownership_do_not_gate_an_accepted_hit(self):
        for geometry, attack, attacker, target in itertools.product(range(8), range(10), range(3), range(3)):
            if attacker == target:
                continue
            baseline = None
            for ownership in itertools.product((0, 1), repeat=3):
                result = MODEL.accepted_contact_award(attack, geometry, attacker, target,
                                                       [3, 4, 5], ownership, self.tables)
                self.assertEqual(result.pop("human_flags"), ownership)
                if baseline is None:
                    baseline = result
                self.assertEqual(result, baseline)

    def test_raw_nonzero_human_bytes_also_are_not_a_gate(self):
        a = MODEL.accepted_contact_award(4, 1, 0, 1, [5, 1, 2], [255, 128, 3], self.tables)
        self.assertEqual(a["round_points_after"], (7, 1, 2))
        self.assertEqual(a["human_flags"], (255, 128, 3))

    def test_only_attacker_points_change(self):
        for attacker, target in itertools.permutations(range(3), 2):
            result = MODEL.accepted_contact_award(4, 6, attacker, target,
                                                   [1, 2, 3], [1, 0, 0], self.tables)
            for slot in range(3):
                self.assertEqual(result["round_points_after"][slot],
                                 [1, 2, 3][slot] + (2 if slot == attacker else 0))

    def test_five_plus_two_three_instruction_boundaries(self):
        result = MODEL.point_addition(5, 2)
        self.assertEqual((result["old"], result["pending"], result["wrapped"], result["stored"]),
                         (5, 2, 7, 7))
        self.assertTrue(result["clamp_store_executes"])
        self.assertEqual(result["pips"], (True,) * 6)

    def test_five_plus_one_does_not_execute_seven_store(self):
        result = MODEL.point_addition(5, 1)
        self.assertEqual(result["stored"], 6)
        self.assertFalse(result["clamp_store_executes"])
        self.assertEqual(result["pips"], (True,) * 6)

    def test_clamp_store_can_be_idempotent(self):
        result = MODEL.point_addition(7, 0)
        self.assertTrue(result["clamp_store_executes"])
        self.assertEqual((result["old"], result["wrapped"], result["stored"]), (7, 7, 7))

    def test_unsigned_min_is_not_the_signed_byte_contract(self):
        result = MODEL.point_addition(127, 1)
        self.assertEqual(result["stored"], 128)
        self.assertFalse(result["clamp_store_executes"])
        self.assertEqual(result["pips"], (False,) * 6)

    def test_wrapping_occurs_before_comparison(self):
        for old, pending, stored in ((255, 1, 0), (255, 2, 1), (254, 2, 0), (128, 128, 0)):
            self.assertEqual(MODEL.point_addition(old, pending)["stored"], stored)

    def test_exhaustive_raw_byte_addition(self):
        # Independent signed decoding and reference comparison, all 65,536 pairs.
        for old in range(256):
            for pending in range(256):
                result = MODEL.point_addition(old, pending)
                wrapped = (old + pending) % 256
                signed = int.from_bytes(bytes([wrapped]), "big", signed=True)
                expected = min(signed, 7) if signed >= 0 else signed
                self.assertEqual(result["stored"], expected % 256)
                self.assertEqual(result["clamp_store_executes"], signed >= 7)

    def test_six_pips_all_possible_stored_bytes(self):
        for stored in range(256):
            filled = 0 if stored >= 128 else min(6, stored)
            self.assertEqual(MODEL.six_pips(stored), (True,) * filled + (False,) * (6 - filled))

    def test_pending_increment_retained(self):
        for pending in (0, 1, 2, 255):
            self.assertEqual(MODEL.point_addition(5, pending)["pending"], pending)

    def test_round_end_is_a_later_iteration_test(self):
        self.assertTrue(MODEL.fight_round_continues(0x20, 25, [5, 0, 2]))
        hit = MODEL.accepted_contact_award(4, 1, 0, 1, [5, 0, 2], [1, 0, 0], self.tables)
        self.assertEqual(hit["round_points_after"], (7, 0, 2))
        self.assertFalse(MODEL.fight_round_continues(0x20, 25, hit["round_points_after"]))

    def test_six_point_limit_applies_to_each_slot(self):
        for slot in range(3):
            for points in (6, 7, 127):
                values = [0, 0, 0]
                values[slot] = points
                self.assertFalse(MODEL.fight_round_continues(0x30, 25, values))

    def test_arbitrary_high_bit_points_do_not_end_round(self):
        self.assertTrue(MODEL.fight_round_continues(0x30, 25, [128, 200, 255]))

    def test_zero_clock_grace_is_signed(self):
        for divider in range(256):
            self.assertEqual(MODEL.fight_round_continues(0, divider, [0, 0, 0]),
                             20 <= divider < 128)

    def test_nonzero_clock_skips_divider_but_not_points(self):
        self.assertTrue(MODEL.fight_round_continues(0xFF, 0xFF, [0, 0, 0]))
        self.assertFalse(MODEL.fight_round_continues(0xFF, 0xFF, [0, 6, 0]))

    def test_byte_model_does_not_silently_accept_larger_integers(self):
        for value in (-1, 256, 65535, True, 2.0):
            with self.subTest(value=value), self.assertRaises(ValueError):
                MODEL.point_addition(value, 2)

    def test_invalid_slots_and_self_contact_rejected(self):
        for attacker, target in ((-1, 1), (3, 0), (0, 0), (1, 3)):
            with self.subTest(attacker=attacker, target=target), self.assertRaises(ValueError):
                MODEL.accepted_contact_award(4, 1, attacker, target,
                                               [0, 0, 0], [1, 1, 0], self.tables)

    def test_input_lists_remain_unchanged(self):
        points, flags = [5, 1, 2], [1, 1, 0]
        MODEL.accepted_contact_award(4, 1, 0, 1, points, flags, self.tables)
        self.assertEqual(points, [5, 1, 2])
        self.assertEqual(flags, [1, 1, 0])


if __name__ == "__main__":
    unittest.main()
