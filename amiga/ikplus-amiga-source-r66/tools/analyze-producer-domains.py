#!/usr/bin/env python3
"""R33: bounded original-byte producer domains for AI hold and bottom clipping.

This is a static audit. It does not execute an emulator, synthesize gameplay
captures, write game RAM, infer probabilities or relabel unvisited instructions.
The initialized-slot contracts and their limits are documented separately.
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ORIGIN = 0x600
IMAGE_SHA = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
R32_SHA = "22f7d9f0655c2832eca435d0017638a411e2d253ddf1bb1a75f81fe200671384"
R32_SOURCE_SHA = "7456928cb35b90a2c01b141794e200ceb11e474b553f8eafa220d04761352d27"

TARGETS = (0x7088, 0x1BCE8, 0x1BDFA)
AI_HOLD = 0x08
AI_THREAT = 0x40
FLAG_WINDOW_SIZE = 256
START_OFFSETS = 0x9E0A
END_OFFSETS = 0x9E0B
FLAG_STREAM = 0xA01C

# Exact instruction identities that support the claimed producer graph.
# An anchor must agree both with annotated source bytes and with the original
# retail executable. Static modeling cannot be rescued by a changed opcode.
ANCHORS = {
    0x104E: "4a380939",     # Same VBlank restart request
    0x6A06: "11c10609",     # Start-key ownership store
    0x6A0A: "11c2060a",
    0x6A0E: "11fc00010939",
    0x705C: "12380686",
    0x7064: "10301000",
    0x707C: "10301000",
    0x7080: "0c400004",
    0x7084: "6d000008",
    0x7088: "4ef900007160",
    0x983E: "11802000",   # Active move, including aliased IDs
    0x984A: "10301000",   # Start cursor from table/pose alias
    0x987C: "42302000",   # Reset hold on move init
    0x9A64: "16301000",   # End cursor from next table/pose alias
    0x9A34: "13b020002000",
    0x9AAE: "10321000",   # Fetch flag at cursor
    0x9ACE: "11802000",   # Refresh threat bit $40
    0x9B1E: "42302000",   # Release held pose
    0x9B74: "52301000",   # Increment hold when <120
    0xB766: "323c0004",   # Reset slots 0..4 in ball mode
    0xBFCC: "11801000",   # Ball floor $55 / 85
    0xBFF6: "13b020001000", # Ball spawn Y byte
    0xBD38: "b043",       # Compare zero-extended integer Y to floor
    0xBD50: "11801000",   # Store coarse reflected integer
    0xBE72: "42301000",   # Retire flags, retaining Y
    0xC2C8: "4242",       # Ball D2 low-word initialized once
    0xC2FA: "14333000",   # Subsequent ball D2.B overwrite
    0xC2FE: "06420060",
    0xC37C: "14333000",   # Collision D2.B overwrite
    0xC380: "06420060",
    0xC3A2: "4eb90001bca8", # Ball restoration
    0xC3C0: "4eb90001bdba", # Only established collision caller
    0xD0E6: "06420060",   # Bomb body Y+96
    0xD106: "04420008",   # Fuse Y body-8
    0xD190: "143470ba",   # Read parent Y for old image
    0xD194: "06420060",
    0xD246: "04420008",   # Old fuse restoration Y-8
    0xD272: "4eb90001bca8",
    0x1BCCE: "028200000fff", # Restore 12-bit Y
    0x1BCD4: "0c4200c8",
    0x1BCE0: "0c4300c9",
    0x1BCE8: "3c3c00c8",
    0x1BCEC: "9c42",
    0x1BDE0: "0282000000ff", # Collision 8-bit Y
    0x1BDE6: "0c4200c8",
    0x1BDF2: "0c4300c9",
    0x1BDFA: "3c3c00c8",
    0x1BDFE: "9c42",
}


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def require(condition: bool, message: str):
    if not condition:
        raise ValueError(message)


def image_byte(image: bytes, address: int) -> int:
    index = address - ORIGIN
    require(0 <= index < len(image), f"Outside retail image: {address:#x}")
    return image[index]


def check_anchors(image: bytes, source_text: str) -> list[dict]:
    spec = importlib.util.spec_from_file_location(
        "r33_instruction_decoder", ROOT / "tools/analyze-instruction-coverage.py"
    )
    decoder = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(decoder)
    source_rows = {}
    for line in source_text.splitlines():
        match = decoder.INSTRUCTION.fullmatch(line)
        if match:
            mnemonic, operands, address, raw = match.groups()
            pc = int(address, 16)
            require(pc not in source_rows, f"Duplicate source instruction {pc:#x}")
            source_rows[pc] = (mnemonic, operands.strip(), raw.lower())
    observed = []
    for pc, raw in sorted(ANCHORS.items()):
        require(pc in source_rows, f"Missing source instruction: {pc:#x}")
        mnemonic, operands, observed_raw = source_rows[pc]
        require(observed_raw == raw, f"Modified opcode in annotated source at {pc:#x}")
        require(image[pc - ORIGIN:pc - ORIGIN + len(raw)//2].hex() == raw,
                f"Modified retail image instruction at {pc:#x}")
        observed.append({"address": f"0x{pc:06X}", "mnemonic": mnemonic,
                         "operands": operands, "encoded_hex": raw})
    return observed


def move_span(image: bytes, move: int) -> tuple[int, int]:
    require(0 <= move <= 255, "Active-move lookup is a byte")
    return image_byte(image, START_OFFSETS + move), image_byte(image, END_OFFSETS + move)


def reachable_frame_cursors(image: bytes, move_ids: range | list[int]) -> set[int]:
    cursors = set()
    for move in move_ids:
        start, end = move_span(image, move)
        if start < end:  # $9A68/BLT gate before any frame load
            cursors.update(range(start, end))
    return cursors


def hold_to_later_threat(image: bytes, move: int) -> list[tuple[int, int]]:
    start, end = move_span(image, move)
    if start >= end:
        return []
    holds = [i for i in range(start, end)
             if image_byte(image, FLAG_STREAM+i) & AI_HOLD]
    threats = [i for i in range(start, end)
               if image_byte(image, FLAG_STREAM+i) & AI_THREAT]
    return [(i, j) for i in holds for j in threats if i < j]


def analyze_ai(image: bytes, ai_contract: dict, fighter_contract: dict) -> dict:
    spans = [move_span(image, move) for move in range(256)]
    nonempty = [(move, *span) for move, span in enumerate(spans) if span[0] < span[1]]
    cursors = reachable_frame_cursors(image, list(range(256)))
    nominal = reachable_frame_cursors(image, list(range(41)))
    flag_window = [image_byte(image, FLAG_STREAM+i) for i in range(FLAG_WINDOW_SIZE)]
    combo_in_raw = [i for i, f in enumerate(flag_window)
                    if f & (AI_THREAT | AI_HOLD) == AI_THREAT | AI_HOLD]
    combo_in_bound = sorted(cursors.intersection(combo_in_raw))

    # Cross-check every historical nominal offset and flag against raw bytes.
    moves = fighter_contract["moves"]
    require(len(moves) == 41, "Historical nominal move count changed")
    for move, entry in enumerate(moves):
        require((entry["start_offset"], entry["end_offset"]) == spans[move],
                f"Nominal move span changed at {move:#x}")
        require(entry["flags"] == flag_window[spans[move][0]:spans[move][1]],
                f"Nominal flag stream changed at {move:#x}")

    # The historical AI table closure intentionally overapproximates the
    # requested byte values. It does not prove an actual handoff in play.
    possible_ids = ai_contract["raw_interval_closure_overapproximation"]["fixed_point_move_ids"]
    require(len(possible_ids) == 54, "Pinned AI table closure cardinality changed")
    crossing = []
    for move in possible_ids:
        paths = hold_to_later_threat(image, move)
        if paths:
            start, end = spans[move]
            crossing.append({"move": f"0x{move:02X}", "start": start, "end_exclusive": end,
                             "first_hold_then_threat": list(paths[0]),
                             "within_span_pairs": len(paths)})
    require([item["move"] for item in crossing] == ["0x48", "0x54"],
            "AI aliased move producer hypotheses changed")
    require(len(nominal) == 243 and cursors == nominal,
            "Cursor bound changed: alias could extend flag index")
    require(combo_in_raw == [255] and not combo_in_bound,
            "Unexpected simultaneous threat/hold flag in admissible fetch")
    require(all(not hold_to_later_threat(image, m) for m in range(41)),
            "Nominal move could load threat after a held pose without move reset")

    return {
        "consumer": {
            "pc": "0x007088", "condition": "opponent threat!=0 AND u8(hold)>=4",
            "hold_comparison": "CLR.W D0; MOVE.B hold,D0; CMP.W #4; BLT; zero-extended",
            "source_anchors": ["0x00705C", "0x007064", "0x00707C",
                               "0x007080", "0x007084", "0x007088"]},
        "all_256_move_bytes": {
            "nonempty_spans": len(nonempty),
            "aliased_nonempty_spans": sum(move >= 41 for move, _, _ in nonempty),
            "union_cursor_count": len(cursors),
            "min_cursor": min(cursors), "max_cursor": max(cursors),
            "largest_exclusive_end": max(end for _, _, end in nonempty),
            "simultaneous_flag_indices_in_full_256_byte_window": combo_in_raw,
            "simultaneous_flag_values_in_full_window": [flag_window[i] for i in combo_in_raw],
            "simultaneous_flag_indices_admitted_by_any_byte_move": combo_in_bound,
            "nominal_move_count": 41,
            "nominal_frame_cursor_count": len(nominal),
            "nominal_hold_then_later_threat_within_same_move": False,
        },
        "ai_request_closure_overapproximation": {
            "candidate_move_ids": len(possible_ids),
            "aliased_with_hold_then_later_threat": crossing,
            "ownership_limitation": (
                "The retained AI-table upper approximation contains these alias "
                "IDs, but their selection in real gameplay is not established. "
                "AI animation cannot increment the human-only pose-hold counter; "
                "every move initializer clears hold. No normal source writer "
                "establishes a required AI->human->AI control handoff without "
                "reset at these cursors."
            ),
        },
        "writer_and_handoff_audit": {
            "threat": {
                "frame_load": "0x009ACE: frame flag AND $40, overwrite threat per slot",
                "clearing": "game state reset also clears $817+slot",
                "move_initializer": "0x00987C clears hold; does NOT clear threat",
            },
            "hold": {
                "initializer_clear": "0x00987C",
                "held_release_clear": "0x009B1E",
                "increment": "0x009B74, human frame $08, matching current request, cap 120",
                "invariant_at_increment": "same frame load $9ACE wrote threat zero before hold increments",
            },
            "owner_paths": {
                "start": "$6A06/$6A0A writes humans, $6A0E requests a restart, $104E handles request in that VBlank",
                "idle_result": "$5F66/$5FAC/$5FD0/$5FD4 clear human flags in results before a later round initialization",
                "highscore": "$A1B2/$A1B6 clear flags; $A30C..$A314 clear them again at title",
                "source_scope": "No established ordinary in-place AI->human->AI handoff with preserved hold/aliased move.",
            },
        },
        "assessment": "bounded_nominal_invariant_with_explicit_alias_ownership_gap",
        "limitation": (
            "This is not an unconditional proof of never reaching $7088: arbitrary "
            "RAM/PC changes, undocumented indexed writes, direct alternate entries, "
            "and unestablished in-place handoffs are outside the initialized "
            "ordinary-path model. The $48/$54 histories are *synthetic producer "
            "hypotheses*, not gameplay observations."
        ),
    }


def reflected_integer(y: int, floor: int) -> int:
    """Exact end-of-update Y.integer projection, regardless of velocity."""
    require(0 <= y <= 255 and 0 <= floor <= 255, "Byte projection only")
    return (2*floor - y) & 255 if y >= floor else y


def normalized_gate(y: int, height: int, mask: int) -> str:
    """Model original 16-bit sum / signed-BLT clipping for positive heights."""
    require(1 <= height <= 200, "The public positive-row-count domain")
    y &= mask
    if y >= 200:
        return "rejected"
    summed = (y + height) & 0xFFFF
    signed_sum = summed - 0x10000 if summed & 0x8000 else summed
    return "clipped" if signed_sum >= 201 else "ordinary"


def ball_restore_d2_step(previous_d2: int, slot_y: int) -> int:
    """MOVE.B slotY,D2 then ADDI.W #96; high byte is NOT cleared per slot."""
    require(0 <= previous_d2 <= 0xFFFF and 0 <= slot_y <= 255, "D2/Y width")
    return (((previous_d2 & 0xFF00) | slot_y) + 96) & 0xFFFF


def model_ball_restore_loop(allowed_y: set[int]) -> dict:
    """DP through four slots; includes arbitrary order and inactive old slots."""
    states = {0}  # CLR.W D2 only once at $C2C8
    widths = []
    admissible = set()
    clipped = set()
    for _ in range(4):
        new = set()
        for high in states:
            for y in allowed_y:
                d2 = ball_restore_d2_step(high, y)
                normalized = d2 & 0x0FFF
                outcome = normalized_gate(d2, 11, 0x0FFF)
                if outcome != "rejected":
                    admissible.add(normalized)
                if outcome == "clipped":
                    clipped.add((y, normalized))
                new.add(d2 & 0xFF00)
        states = new
        widths.append({"slot_ordinal": len(widths), "possible_d2_high_words": len(states),
                       "high_byte_values": sorted(n >> 8 for n in states)})
    return {"slot_count": 4, "inter_slot_register_high_bytes": widths,
            "accepted_y_min": min(admissible), "accepted_y_max": max(admissible),
            "accepted_normalized_y_count": len(admissible),
            "clipped_y_count": len(clipped),
            "clipped_pairs": sorted([list(x) for x in clipped])}


def closure(floor: int) -> dict:
    output = {reflected_integer(y, floor) for y in range(256)}
    intervals = []
    active_start = old = None
    for value in sorted(output):
        if active_start is None:
            active_start = old = value
        elif value == old + 1:
            old = value
        else:
            intervals.append([active_start, old])
            active_start = old = value
    if active_start is not None:
        intervals.append([active_start, old])
    return {"floor": floor, "preintegrated_input_count": 256,
            "postupdate_y_count": len(output), "intervals_inclusive": intervals}


def analyze_geometry() -> dict:
    ball = {reflected_integer(y, 85) for y in range(256)}
    bomb = {reflected_integer(y, 86) for y in range(256)}
    require(ball == set(range(86)) | set(range(171, 256)), "Ball Y closure")
    require(bomb == set(range(87)) | set(range(173, 256)), "Bomb Y closure")
    require(not ball.intersection(range(94, 104)), "Ball clipping preimage unexpectedly reachable")
    require(not bomb.intersection(range(100, 112)), "Bomb clipping preimage unexpectedly reachable")

    ball_loop = model_ball_restore_loop(ball)
    require(ball_loop["clipped_y_count"] == 0, "Ball restore could clip")
    collision_accepted = sorted({(y + 96) & 255 for y in ball
                                 if normalized_gate(y + 96, 11, 0xFF) != "rejected"})
    collision_clipped = [(y, (y+96)&255) for y in ball
                         if normalized_gate(y+96, 11, 0xFF) == "clipped"]
    require(not collision_clipped, "Ball collision could clip")

    bomb_accepted = sorted({y+88 for y in bomb
                            if normalized_gate(y+88, 13, 0xFFF) != "rejected"})
    bomb_clipped = [(y, y+88) for y in bomb
                    if normalized_gate(y+88, 13, 0xFFF) == "clipped"]
    require(not bomb_clipped, "Bomb fuse restoration could clip")

    message = [normalized_gate(138, 7, 0xFFF)]
    border = [normalized_gate(y, 3, 0xFFF) for y in range(120, 185)]
    require(message == ["ordinary"] and set(border) == {"ordinary"},
            "Fixed message/border geometry could clip")

    return {
        "source_call_families": [
            {"name": "scene_pointer", "entry": "0x007F06/0x007F10",
             "normalized_y": 138, "height": 7, "bottom_test_sum": 145,
             "outcome": "ordinary"},
            {"name": "highscore_border", "entry": "0x00A5CC via A6=0x01BCA8",
             "normalized_y_range_inclusive": [120,184], "height": 3,
             "largest_bottom_test_sum": 187, "outcome": "ordinary"},
            {"name": "ball_masked_restoration", "entry": "0x00C3A2",
             "normalized_y_range_inclusive_if_admitted": [
                 ball_loop["accepted_y_min"], ball_loop["accepted_y_max"]],
             "height": 11, "largest_bottom_test_sum": ball_loop["accepted_y_max"]+11,
             "preimage_to_clip": [94,103], "outcome": "ordinary_or_rejected",
             "register_iteration": ball_loop},
            {"name": "bomb_fuse_restoration", "entry": "0x00D272",
             "normalized_y_range_inclusive_if_admitted": [min(bomb_accepted), max(bomb_accepted)],
             "height": 13, "largest_bottom_test_sum": max(bomb_accepted)+13,
             "preimage_to_clip": [100,111], "outcome": "ordinary_or_rejected"},
        ],
        "ball": {
            "initialized_turn": "$B766 D1=4 -> $BA02 clears slot0..4 Y integer; "
                                "$BFF6/$C11C spawns Y=32,48,64 or32,48",
            "floor_assignment": "$BFCC writes $55 (85) per spawn; slot4 shield floor is separate",
            "physics": "$BD38/$BD50: postY=y if y<85 else (170-y)&255",
            "postupdate_closure": closure(85),
            "retirement": "$BE72 clears flags/X, leaves Y; all four draw/contact loops visit flag-zero slots",
            "collision": {
                "caller": "$C3C0, height11; D2 & $FF; Y=(u8(ballY+96))",
                "clip_preimage": [94,103],
                "admitted_normalized_y_min": min(collision_accepted),
                "admitted_normalized_y_max": max(collision_accepted),
                "admitted_normalized_y_count": len(collision_accepted),
                "clipped_pairs": collision_clipped,
                "saved_framebuffer_precondition": "Nonzero $77A+4*slot; no flags test at $C364",
                "horizontal_precondition": "Before hit: 119<=pixelX<270; after hit skipped",
            },
            "masked_restore": {
                "caller": "$C3A2, height11; D2 & $FFF; byte writes in a four-slot loop",
                "same_frame_as_collision": True,
                "register_model": ball_loop,
                "clipped_pairs": [],
            },
        },
        "bomb": {
            "initialized_turn": "$C634 D1=9 -> $BA02 clears all ten Y integers; "
                                "parent spawn slots0/1 receive Y=86 and floor=86",
            "floor_assignment": "Parent floor 86 remains through $D1E4 kick; "
                                "fragments slots2..9 get floor116 and do NOT call $D272",
            "physics": "$BD38/$BD50: postY=y if y<86 else (172-y)&255",
            "postupdate_closure": closure(86),
            "fuse": {
                "caller": "$D272, height13, Y=parentY+96-8; D2 word",
                "clip_preimage": [100,111],
                "admitted_normalized_y_min": min(bomb_accepted),
                "admitted_normalized_y_max": max(bomb_accepted),
                "admitted_normalized_y_count": len(bomb_accepted),
                "clipped_pairs": bomb_clipped,
            },
        },
        "reviewed_targets": {
            "restore": {"pc": "0x01BCE8", "new_dispatches": 0,
                        "assessment": "excluded_under_initialized_caller_domains",
                        "unmodeled_cases": ["arbitrary external Y/floor RAM writes",
                                            "unestablished callback/alternate caller"]},
            "collision": {"pc": "0x01BDFA", "new_dispatches": 0,
                          "assessment": "excluded_under_initialized_ball_slots",
                          "unmodeled_cases": ["arbitrary external Y/floor RAM writes",
                                              "unestablished alternate helper entry"]},
        },
        "explicit_limit": (
            "This is a closed byte arithmetic domain for the four established "
            "initialized call families. It is NOT a global proof against "
            "unmodeled RAM aliases, patched callers, direct mid-routine entry, "
            "zero/malformed height or a new caller. Arbitrary synthetic helper "
            "Y=190 is not evidence of a sprite at that row."
        ),
    }


def analyze(image: bytes, source_text: str, ai_contract: dict,
            fighter_contract: dict, coverage: dict) -> dict:
    require(len(image) == 362496 and sha(image) == IMAGE_SHA, "Wrong retail reference image")
    anchors = check_anchors(image, source_text)
    totals = coverage["totals"]
    require(totals["gameplay_runs"] == 191 and totals["frames_executed"] == 277610,
            "Cumulative R32 baseline changed")
    require(totals["visited_listing_start_addresses"] == 9653
            and totals["unvisited_listing_start_addresses"] == 367,
            "R32 instruction coverage changed")
    target_counts = {}
    for row in coverage["listing_address_coverage"]:
        address = int(row["address"], 16)
        if address in TARGETS:
            target_counts[f"0x{address:06X}"] = row["dispatch_count_at_address"]
    require(set(target_counts) == {f"0x{t:06X}" for t in TARGETS}
            and set(target_counts.values()) == {0},
            "Historical cumulative coverage unexpectedly visited target")
    return {
        "schema": "ikplus-r33-producer-domain-audit-v1",
        "date": "2026-10-28",
        "status": "PASS",
        "scope": "R26 follow-up group9, static_followup only; no new emulator runs or changes to historical evidence",
        "baseline": {
            "archive": "ikplus-amiga-source-r32.zip",
            "archive_bytes": 374630579, "archive_sha256": R32_SHA,
            "source_sha256_r32": R32_SOURCE_SHA,
            "retail_image_sha256": IMAGE_SHA,
        },
        "source": {"bytes": len(source_text.encode()), "sha256": sha(source_text.encode()),
                   "original_instruction_encodings_checked": len(anchors),
                   "instruction_anchors": anchors},
        "ai": analyze_ai(image, ai_contract, fighter_contract),
        "geometry": analyze_geometry(),
        "coverage": {
            "canonical_runs": totals["gameplay_runs"],
            "canonical_frames": totals["frames_executed"],
            "canonical_dispatches": totals["in_image_dispatches"],
            "visited_instruction_starts": totals["visited_listing_start_addresses"],
            "total_instruction_starts": coverage["reference"]["decoded_instruction_starts"],
            "unvisited_instruction_starts": totals["unvisited_listing_start_addresses"],
            "direct_call_targets_seen": totals["visited_direct_call_target_addresses"],
            "R33_new_captures": 0, "R33_new_frames": 0, "R33_new_dispatches": 0,
            "R33_new_visited_starts": 0,
            "target_dispatch_counters": target_counts,
            "not_branch_or_gameplay_completion_coverage": True,
        },
        "classification": {
            "0x007088": "nominally_excluded_but_alias_control_handoff_unproved",
            "0x01BCE8": "closed_under_initialized_four_caller_contracts",
            "0x01BDFA": "closed_under_initialized_ball_collision_caller",
            "partition_changed": False,
            "next_roadmap_group": 10,
        },
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--image", type=Path, default=ROOT / "build/reconstructed.bin")
    parser.add_argument("--output", type=Path, default=ROOT / "docs/producer-domains.json")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    raw = args.image.read_bytes()
    source = (ROOT / "source/ikplus.asm").read_text()
    ai = json.loads((ROOT / "docs/ai-table-contracts.json").read_text())
    fighter = json.loads((ROOT / "docs/fighter-animation-tables.json").read_text())
    coverage = json.loads((ROOT / "docs/progression-coverage.json").read_text())
    result = analyze(raw, source, ai, fighter, coverage)
    content = json.dumps(result, indent=2) + "\n"
    if args.check:
        require(args.output.read_text() == content, f"Stale {args.output}; rerun without --check")
    else:
        args.output.write_text(content)
    print("PASS: R33 static producer domains, nominal AI and aliased ownership gap, "
          "four initialized restoration callers and collision; no added gameplay")


if __name__ == "__main__":
    main()
