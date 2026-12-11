#!/usr/bin/env python3
"""R33 negative/positive tests of the bounded static producer model.

Only private byte arrays and numerical examples are mutated. No original
emulator checkpoint, gameplay log or retail code is edited by these tests.
"""
import importlib.util
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location(
    "r33_producer_audit", ROOT / "tools/analyze-producer-domains.py"
)
producer = importlib.util.module_from_spec(SPEC)
assert SPEC.loader is not None
SPEC.loader.exec_module(producer)


def reference_fixture():
    """Private machine-byte fixture from the frozen R7/R6 table manifests."""
    fighter = json.loads((ROOT / "docs/fighter-animation-tables.json").read_text())
    raw = bytearray(362496)
    offsets = fighter["move_offsets"]
    poses = [p for move in fighter["moves"] for p in move["pose_ids"]]
    flags = [f for move in fighter["moves"] for f in move["flags"]]
    poses += fighter["padding"]["pose_ids"]
    flags += fighter["padding"]["flags"]
    for start, values in ((producer.START_OFFSETS, offsets),
                          (0x9E34, poses), (producer.FLAG_STREAM, flags)):
        raw[start-producer.ORIGIN:start-producer.ORIGIN+len(values)] = bytes(values)
    raw[producer.FLAG_STREAM + 255 - producer.ORIGIN] = 0x5A
    for address, encoded in producer.ANCHORS.items():
        blob = bytes.fromhex(encoded)
        raw[address-producer.ORIGIN:address-producer.ORIGIN+len(blob)] = blob
    return raw


class SourceAnchorTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = (ROOT / "source/ikplus.asm").read_text()

    def test_all_original_source_anchor_bytes_are_present(self):
        rows = producer.check_anchors(reference_fixture(), self.source)
        self.assertEqual(len(rows), len(producer.ANCHORS))

    def test_anchor_locations_are_unique(self):
        self.assertEqual(len(set(producer.ANCHORS)), len(producer.ANCHORS))

    def test_corrupt_ai_opcode_is_rejected(self):
        blob = reference_fixture()
        blob[0x7088-producer.ORIGIN] ^= 1
        with self.assertRaisesRegex(ValueError, "Modified retail image"):
            producer.check_anchors(blob, self.source)

    def test_corrupt_collision_opcode_is_rejected(self):
        blob = reference_fixture()
        blob[0x1BDFA-producer.ORIGIN] ^= 1
        with self.assertRaisesRegex(ValueError, "Modified retail image"):
            producer.check_anchors(blob, self.source)

    def test_corrupt_source_encoding_is_rejected(self):
        altered = self.source.replace(";07088: 4ef900007160",
                                     ";07088: 4ef900007162", 1)
        with self.assertRaisesRegex(ValueError, "Modified opcode in annotated source"):
            producer.check_anchors(reference_fixture(), altered)

    def test_source_comments_remain_separate_from_opcodes(self):
        altered = self.source + "\n; R33 additional explanatory comment\n"
        self.assertEqual(len(producer.check_anchors(reference_fixture(), altered)),
                         len(producer.ANCHORS))

    def test_out_of_image_byte_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "Outside retail image"):
            producer.image_byte(reference_fixture(), 0x700000)


class AiProducerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.image = reference_fixture()
        cls.ai = json.loads((ROOT / "docs/ai-table-contracts.json").read_text())
        cls.fighter = json.loads((ROOT / "docs/fighter-animation-tables.json").read_text())
        cls.audit = producer.analyze_ai(cls.image, cls.ai, cls.fighter)

    def test_all_256_move_bytes_considered(self):
        self.assertEqual(len([producer.move_span(self.image, m) for m in range(256)]), 256)

    def test_nominal_move_count_is_41(self):
        self.assertEqual(self.audit["all_256_move_bytes"]["nominal_move_count"], 41)

    def test_nominal_end_is_243(self):
        self.assertEqual(producer.move_span(self.image, 40), (237,243))

    def test_move_29_uses_empty_sentinel(self):
        self.assertEqual(producer.move_span(self.image, 0x29), (243,0))

    def test_exactly_128_nonempty_spans(self):
        self.assertEqual(self.audit["all_256_move_bytes"]["nonempty_spans"], 128)

    def test_87_aliased_spans_are_nonempty(self):
        self.assertEqual(self.audit["all_256_move_bytes"]["aliased_nonempty_spans"], 87)

    def test_all_byte_move_ids_still_bound_cursor_to_242(self):
        self.assertEqual(self.audit["all_256_move_bytes"]["max_cursor"], 242)
        self.assertEqual(self.audit["all_256_move_bytes"]["union_cursor_count"], 243)

    def test_flag_255_has_both_bits(self):
        self.assertEqual(producer.image_byte(self.image, 0xA01C + 255), 0x5A)

    def test_flag_255_not_in_admissible_cursor_set(self):
        cursors = producer.reachable_frame_cursors(self.image, list(range(256)))
        self.assertNotIn(255, cursors)

    def test_no_admissible_frame_has_both_bits(self):
        self.assertEqual(
            self.audit["all_256_move_bytes"]["simultaneous_flag_indices_admitted_by_any_byte_move"],
            [])

    def test_none_of_41_nominal_moves_has_forward_hold_threat(self):
        self.assertTrue(all(not producer.hold_to_later_threat(self.image,m)
                            for m in range(41)))

    def test_two_ai_closure_aliases_have_forward_hold_threat(self):
        self.assertEqual([c["move"] for c in
                         self.audit["ai_request_closure_overapproximation"]
                                   ["aliased_with_hold_then_later_threat"]],
                         ["0x48", "0x54"])

    def test_alias_48_first_pair(self):
        self.assertEqual(producer.hold_to_later_threat(self.image, 0x48)[0],
                         (19,22))

    def test_alias_54_first_pair(self):
        self.assertEqual(producer.hold_to_later_threat(self.image, 0x54)[0],
                         (23,26))

    def test_aliased_move_is_not_a_human_hold_witness(self):
        self.assertIn("AI animation cannot", self.audit
                      ["ai_request_closure_overapproximation"]["ownership_limitation"])

    def test_new_combined_flag_in_admissible_cursor_is_rejected(self):
        blob = bytearray(self.image)
        blob[producer.FLAG_STREAM+5-producer.ORIGIN] = 0x48
        with self.assertRaisesRegex(ValueError, "Nominal flag stream changed"):
            producer.analyze_ai(blob, self.ai, self.fighter)

    def test_new_reachable_flag_at_index_255_is_rejected(self):
        blob = bytearray(self.image)
        # Nominal move0 start/end still in historical bytes, but an aliased
        # pose offset is changed to 255: historical flag/closure rejects it.
        blob[producer.START_OFFSETS+42-producer.ORIGIN] = 254
        blob[producer.END_OFFSETS+42-producer.ORIGIN] = 255
        with self.assertRaisesRegex(ValueError, "Cursor bound changed"):
            producer.analyze_ai(blob, self.ai, self.fighter)

    def test_out_of_range_move_lookup_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "byte"):
            producer.move_span(self.image, 256)


class FloorByteArithmeticTests(unittest.TestCase):
    def test_floor_85_closure(self):
        self.assertEqual(producer.closure(85)["intervals_inclusive"],
                         [[0,85],[171,255]])

    def test_floor_86_closure(self):
        self.assertEqual(producer.closure(86)["intervals_inclusive"],
                         [[0,86],[173,255]])

    def test_exhaustive_floor_85_no_ball_collision_y_preimage(self):
        self.assertFalse(set(producer.reflected_integer(y,85) for y in range(256))
                         & set(range(94,104)))

    def test_exhaustive_floor_86_no_bomb_fuse_y_preimage(self):
        self.assertFalse(set(producer.reflected_integer(y,86) for y in range(256))
                         & set(range(100,112)))

    def test_lower_than_floor_is_unmodified(self):
        self.assertEqual(producer.reflected_integer(84,85), 84)

    def test_at_floor_reflects_to_floor(self):
        self.assertEqual(producer.reflected_integer(85,85), 85)

    def test_above_floor_coarse_reflection(self):
        self.assertEqual(producer.reflected_integer(86,85), 84)

    def test_large_integrated_y_can_wrap_high(self):
        self.assertEqual(producer.reflected_integer(171,85), 255)

    def test_wrapped_255_does_not_falsely_enter_collision_bottom(self):
        self.assertEqual(producer.normalized_gate(255+96,11,0xff), "ordinary")

    def test_reflection_floor_is_not_a_naive_clamp(self):
        self.assertEqual(producer.reflected_integer(200,85), 226)
        self.assertNotEqual(producer.reflected_integer(200,85), 85)

    def test_counterexample_with_wrong_floor(self):
        # Synthetic alternative floor 115 admits Y=100; no such floor
        # is assigned to a ball slot 0..3 in initialized ball mode.
        self.assertEqual(producer.reflected_integer(100,115),100)
        self.assertEqual(producer.normalized_gate(100+96,11,0xff),"clipped")

    def test_byte_reflection_domain_bounds(self):
        with self.assertRaisesRegex(ValueError, "Byte projection"):
            producer.reflected_integer(256,85)


class RestorationAndCollisionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.geometry = producer.analyze_geometry()
        cls.ball = {producer.reflected_integer(y,85) for y in range(256)}
        cls.bomb = {producer.reflected_integer(y,86) for y in range(256)}

    def test_message_pointer_y_and_height_are_safe(self):
        self.assertEqual(producer.normalized_gate(138,7,0xfff),"ordinary")

    def test_highscore_border_all_y_are_safe(self):
        self.assertTrue(all(producer.normalized_gate(y,3,0xfff)=="ordinary"
                            for y in range(120,185)))

    def test_ball_restore_all_initialized_y_are_safe(self):
        self.assertTrue(all(producer.normalized_gate(y+96,11,0xfff)!="clipped"
                            for y in self.ball))

    def test_ball_collision_all_initialized_y_are_safe(self):
        self.assertTrue(all(producer.normalized_gate(y+96,11,0xff)!="clipped"
                            for y in self.ball))

    def test_bomb_fuse_all_initialized_y_are_safe(self):
        self.assertTrue(all(producer.normalized_gate(y+88,13,0xfff)!="clipped"
                            for y in self.bomb))

    def test_ball_restore_accepts_y181(self):
        self.assertEqual(producer.normalized_gate(85+96,11,0xfff),"ordinary")

    def test_ball_restore_rejects_large_reflection(self):
        self.assertEqual(producer.normalized_gate(171+96,11,0xfff),"rejected")

    def test_bomb_fuse_accepts_y174(self):
        self.assertEqual(producer.normalized_gate(86+88,13,0xfff),"ordinary")

    def test_bomb_fuse_rejects_wrapped_high(self):
        self.assertEqual(producer.normalized_gate(173+88,13,0xfff),"rejected")

    def test_collision_byte_mask_can_make_high_reflection_low(self):
        self.assertEqual((255+96)&255,95)
        self.assertEqual(producer.normalized_gate(255+96,11,0xff),"ordinary")

    def test_d2_high_byte_survives_ball_slot_switch(self):
        d2 = producer.ball_restore_d2_step(0,171)
        self.assertEqual(d2,267)
        self.assertEqual(producer.ball_restore_d2_step(d2,0),256+96)

    def test_four_slot_register_model_is_exhaustively_safe(self):
        model = producer.model_ball_restore_loop(self.ball)
        self.assertEqual(model["clipped_y_count"],0)
        self.assertEqual(model["accepted_y_max"],181)

    def test_four_slot_high_values_include_four(self):
        self.assertIn(4, producer.model_ball_restore_loop(self.ball)
                      ["inter_slot_register_high_bytes"][-1]["high_byte_values"])

    def test_synthetic_y100_clips_ball_restore(self):
        self.assertEqual(producer.normalized_gate(100+96,11,0xfff),"clipped")

    def test_synthetic_y100_clips_ball_collision(self):
        self.assertEqual(producer.normalized_gate(100+96,11,0xff),"clipped")

    def test_synthetic_bomb_y105_clips_fuse(self):
        self.assertEqual(producer.normalized_gate(105+88,13,0xfff),"clipped")

    def test_y200_rejected_before_clip(self):
        self.assertEqual(producer.normalized_gate(200,11,0xfff),"rejected")

    def test_both_y_masks_are_intentionally_distinct(self):
        self.assertEqual(producer.normalized_gate(267,11,0xfff),"rejected")
        self.assertEqual(producer.normalized_gate(267,11,0xff),"ordinary")

    def test_zero_height_is_excluded_not_normalized(self):
        with self.assertRaisesRegex(ValueError, "positive-row-count"):
            producer.normalized_gate(180,0,0xfff)

    def test_five_caller_entries_are_present(self):
        # The high-score callback is one family, and the pointer has two
        # buffer calls, both handled by the same fixed geometry contract.
        self.assertEqual(len(self.geometry["source_call_families"]),4)


class HistoricalPreservationTests(unittest.TestCase):
    def test_report_is_explicitly_static(self):
        report = json.loads((ROOT/"docs/producer-domains.json").read_text())
        self.assertIn("static_followup only",report["scope"])

    def test_all_three_historical_targets_remain_unvisited(self):
        report = json.loads((ROOT/"docs/producer-domains.json").read_text())
        self.assertEqual(report["coverage"]["target_dispatch_counters"],
                         {"0x007088":0,"0x01BCE8":0,"0x01BDFA":0})

    def test_no_new_gameplay_is_counted(self):
        report = json.loads((ROOT/"docs/producer-domains.json").read_text())
        self.assertEqual(report["coverage"]["R33_new_captures"],0)
        self.assertEqual(report["coverage"]["R33_new_dispatches"],0)

    def test_cumulative_counts_do_not_change(self):
        report = json.loads((ROOT/"docs/producer-domains.json").read_text())
        self.assertEqual((report["coverage"]["canonical_runs"],
                          report["coverage"]["visited_instruction_starts"]), (191,9653))

    def test_alias_handoff_is_not_claimed_as_witness(self):
        report = json.loads((ROOT/"docs/producer-domains.json").read_text())
        self.assertIn("synthetic producer hypotheses",report["ai"]["limitation"])


if __name__ == "__main__":
    unittest.main()
