#!/usr/bin/env python3
"""R35 bounded models of special target shapes and accepted-contact awards.

Inputs come from the retained, independently extracted retail-table audits,
not from a gameplay capture or a hand-built emulator state.  These models
do not establish that arbitrary input combinations are reachable.  They
never write source, evidence, game memory, registers, or coverage counters.

The accepted-contact model begins AFTER the hold/target/lane gates.  Human
ownership is retained as input metadata but is not a class/award gate in
the verified $7AA2..$7BAC path.  It does not model interrupt interleaving,
HUD pixel writes, recovery timers, or the later target reaction setup.
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path
import re


ROOT = Path(__file__).resolve().parents[1]
RETAIL_SHA256 = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
TABLE_PINS = {
    "PairGeometrySinglePointFlags": (0x72C2, "0100010101010001"),
    "AttackPoseIds": (0x74B0, "0e101214151b20434544ff"),
    "HitClass2ScoreHundredsBcd": (0x74D9, "02080408041004100810"),
    "HitClass1ScoreHundredsBcd": (0x74E3, "01040204020502100410"),
    "TargetPoseContactShapes": (
        0x7544,
        "00010203ff040506ffffffff0708090a"
        "0b0c0d0e0f101111ff1213141516ffff"
        "1718ffffffffffffffffffffffffffff"
        "ffff1919ffffffffffff1a1b1c1d1eff"
        "191f202122ffffffff",
    ),
}
# These hashes are of contiguous original instruction bytes in the retained
# retail contact audit, not of source comments or newly authored models.
SOURCE_RANGES = (
    ("pair_geometry", 0x7402, 0x74B0,
     "c2fdb261d0ac50b5fe44484a2e181fdf03dffd5785e2dc5d0d623172b97b9c45"),
    ("shape13_branch", 0x7926, 0x7946,
     "b94407f06261d4c66ad371afca8bb7faa1bb1383733f46f0b8a2da3f473936d6"),
    ("class_selection_and_award_calls", 0x7AA2, 0x7BAC,
     "ece11e4bc3231e4b83615e600ede84829c8bc3d044035d5a02191ee98344699a"),
    ("point_addition_and_six_pips", 0x7CCC, 0x7D38,
     "f6150f0d6569fb809aac6d0554c3afcd7db573cd5d179de5d3adaddc3ca432a4"),
)
ORDER_ANCHORS = {
    0x1E4A: "4eb900006200",  # round limit is checked before this iteration
    0x1E50: "6600000a",    # nonzero result continues
    0x1E54: "11fc00030678",  # otherwise select result mode
    0x1E86: "4eb900007666",  # contact pass follows the published fight frame
    0x6200: "103807df",    # nonzero displayed clock skips its zero grace test
    0x6204: "6600000c",
    0x6208: "0c380014083f",
    0x620E: "6d000028",    # signed countdown <20 ends a zero-clock round
    0x6214: "0c38000607d2",
    0x621A: "6c00001c",
    0x621E: "0c38000607d3",
    0x6224: "6c000012",
    0x6228: "0c38000607d4",
    0x622E: "6c000008",
}
INSTRUCTION = re.compile(
    r"^\s+(?!(?:DC|DS)\.[BWL](?:\s|$))"
    r"([A-Za-z][A-Za-z0-9]*(?:\.[A-Za-z])?)\s*([^;]*?)"
    r"\s*;([0-9a-fA-F]{5,6}):\s*([0-9a-fA-F]+)\s*$"
)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def bounded_int(value: int, lower: int, upper: int, field: str) -> int:
    require(type(value) is int and lower <= value <= upper,
            f"{field} must be an integer in {lower}..{upper}")
    return value


def byte(value: int, field: str = "byte") -> int:
    return bounded_int(value, 0, 255, field)


def signed8(value: int) -> int:
    value = byte(value)
    return value if value < 128 else value - 256


def byte_triple(values, field: str) -> tuple[int, int, int]:
    require(isinstance(values, (tuple, list)) and len(values) == 3,
            f"{field} must contain three byte values")
    return tuple(byte(value, field) for value in values)


def load_tables(extracted=None, contracts=None, ai_contracts=None) -> dict:
    """Cross-check original table extraction against separate retail audits.

    Optional in-memory documents support negative tests without mutating any
    retained file.  Out-of-domain bytes are rejected here, not silently
    normalized into another interpretation of the original tables.
    """
    if extracted is None:
        extracted = json.loads((ROOT / "docs/fighter-contact-tables.json").read_text())
    if contracts is None:
        contracts = json.loads((ROOT / "docs/fighter-contact-contracts.json").read_text())
    if ai_contracts is None:
        ai_contracts = json.loads((ROOT / "docs/ai-table-contracts.json").read_text())
    require(extracted["provenance"]["sha256"] == RETAIL_SHA256,
            "Contact-table extraction does not name the original retail image")
    require(contracts["provenance"]["sha256"] == RETAIL_SHA256,
            "Contact audit does not name the original retail image")
    require(ai_contracts["provenance"]["image_sha256"] == RETAIL_SHA256,
            "AI audit does not name the original retail image")
    require(extracted["provenance"]["load_address"] == 0x600 and
            extracted["provenance"]["image_size_bytes"] == 362496,
            "Incorrect original image origin or size")
    indexed = {row["label"]: row for row in extracted["tables"]}
    require(len(indexed) == len(extracted["tables"]), "Duplicate extracted table")
    result = {}
    for label, (address, pinned_hex) in TABLE_PINS.items():
        audit = contracts["tables"][label]
        expected = bytes.fromhex(pinned_hex)
        audited = bytes(byte(item, label) for item in audit["bytes"])
        require(audit["address"] == address and
                audit["end_exclusive"] == address + len(expected),
                f"Incorrect audited table range: {label}")
        require(audited == expected and audit["bytes_hex"] == pinned_hex,
                f"Changed original audited bytes: {label}")
        if label == "PairGeometrySinglePointFlags":
            other = ai_contracts["tables"][label]
            raw = bytes(byte(item, label) for item in other["bytes"])
            require(other["address"] == address and len(raw) == 16 and
                    other["end_exclusive"] == address + 16 and raw[:8] == expected,
                    "The geometry flags disagree with the independent AI audit")
            # The remaining eight stored bytes are not ordinary 0..7 geometry.
        else:
            other = indexed[label]
            raw = bytes(byte(item, label) for item in other["bytes"])
            require(other["runtime_address"] == address and
                    other["file_offset"] == address - 0x600 and
                    other["byte_count"] == len(expected) and raw == expected,
                    f"Independent original extraction mismatch: {label}")
        result[label] = tuple(expected)
    return result


def source_contract(text: str | None = None, original_contract=None) -> dict:
    """Check complete interpretation-bearing paths, allowing comment edits.

    Exact code-range bytes are checked both against the original audit's
    instruction records and fixed range hashes.  This includes EVERY
    instruction from class selection through both award calls; an inserted
    ownership gate cannot pass as the same source contract.
    """
    if text is None:
        text = (ROOT / "source/ikplus.asm").read_text()
    if original_contract is None:
        original_contract = json.loads(
            (ROOT / "docs/fighter-contact-contracts.json").read_text())
    require(original_contract["provenance"]["sha256"] == RETAIL_SHA256,
            "Source contract is not based on the original retail image")
    rows = {}
    for line in text.splitlines():
        match = INSTRUCTION.fullmatch(line)
        if match:
            mnemonic, _, address, encoded = match.groups()
            pc = int(address, 16)
            require(pc not in rows, f"Duplicate source instruction ${pc:04X}")
            rows[pc] = (mnemonic.upper(), bytes.fromhex(encoded))
    original = {row["address"]: (row["mnemonic"].upper(),
                                bytes.fromhex(row["bytes_hex"]))
                for row in original_contract["opcode_evidence"]}
    require(len(original) == len(original_contract["opcode_evidence"]),
            "Duplicate original-audit instruction")
    result = []
    for name, start, end, pin in SOURCE_RANGES:
        pc, encoded, count = start, bytearray(), 0
        while pc < end:
            require(pc in rows and pc in original and rows[pc] == original[pc],
                    f"Changed or missing source instruction ${pc:04X}")
            data = rows[pc][1]
            require(data and len(data) % 2 == 0 and pc + len(data) <= end,
                    f"Incorrect instruction extent at ${pc:04X}")
            encoded.extend(data)
            count += 1
            pc += len(data)
        require(hashlib.sha256(encoded).hexdigest() == pin,
                f"Changed original instruction range: {name}")
        result.append({"name": name, "start": start, "end_exclusive": end,
                       "instructions": count, "sha256": pin})
    for pc, encoding in ORDER_ANCHORS.items():
        require(pc in rows and rows[pc][1].hex() == encoding,
                f"Changed fight-order instruction ${pc:04X}")
    return {"status": "PASS", "ranges": result,
            "order_anchors": len(ORDER_ANCHORS),
            "retail_sha256": RETAIL_SHA256,
            "scope": "Static original-code and table contract, not live gameplay"}


def pair_geometry(attacker_x: int, target_x: int,
                  attacker_facing: int, target_facing: int) -> int:
    """Original byte-wrapped body references; only binary facings modeled."""
    ax, tx = byte(attacker_x, "attacker X"), byte(target_x, "target X")
    af = bounded_int(attacker_facing, 0, 1, "attacker facing")
    tf = bounded_int(target_facing, 0, 1, "target facing")
    first = (ax + (28 if af else 12)) & 255
    second = (tx + (28 if tf else 12)) & 255
    ordering = int(signed8((first - second) & 255) >= 0)
    return (ordering << 2) | (af << 1) | tf


def select_hit_class(geometry: int, tables: dict) -> int:
    geometry = bounded_int(geometry, 0, 7, "pair geometry")
    return 1 if tables["PairGeometrySinglePointFlags"][geometry] else 2


def select_target_shape(target_pose: int, attack_index: int,
                        geometry: int, tables: dict) -> int | None:
    pose = bounded_int(target_pose, 0, 72, "target pose")
    attack = bounded_int(attack_index, 0, 9, "attack index")
    geometry = bounded_int(geometry, 0, 7, "pair geometry")
    shape = tables["TargetPoseContactShapes"][pose]
    if signed8(shape) < 0:
        return None
    if shape == 0x17 and attack == 2:
        shape = 0x23
    if shape == 0x13 and geometry in (0, 7):
        shape = 0
    return shape


def bcd_hundreds_to_points(value: int) -> int:
    """Decode a valid table byte for display, not emulate ABCD validation.

    The original ABCD path itself does not validate nibbles.  This helper's
    explicit rejection of invalid BCD is limited to displaying known tables.
    """
    value = byte(value, "BCD hundreds")
    high, low = value >> 4, value & 15
    require(high < 10 and low < 10, "Invalid packed-BCD table value")
    return 100 * (10 * high + low)


def six_pips(stored_points: int) -> tuple[bool, ...]:
    """Exactly six comparisons of index 0..5 with a signed stored byte."""
    points = signed8(byte(stored_points, "stored points"))
    return tuple(index < points for index in range(6))


def point_addition(old_points: int, pending: int) -> dict:
    """Raw byte model: wrap first, then apply the signed >=7 branch."""
    old = byte(old_points, "old points")
    increment = byte(pending, "pending points")
    wrapped = (old + increment) & 255
    clamp = signed8(wrapped) >= 7
    stored = 7 if clamp else wrapped
    return {"old": old, "pending": increment, "wrapped": wrapped,
            "stored": stored, "clamp_store_executes": clamp,
            "pips": six_pips(stored)}


def fight_round_continues(clock_bcd: int, second_countdown: int,
                          round_points) -> bool:
    """Literal $6200 test; this does not validate packed-BCD clock digits."""
    clock = byte(clock_bcd, "clock")
    countdown = byte(second_countdown, "countdown")
    points = byte_triple(round_points, "round points")
    if clock == 0 and signed8(countdown) < 20:
        return False
    return all(signed8(value) < 6 for value in points)


def accepted_contact_award(attack_index: int, geometry: int,
                           attacker_slot: int, target_slot: int,
                           round_points, human_flags, tables: dict) -> dict:
    """Model a hit whose preceding contact gates ALREADY accepted a lane.

    Ownership flags are copied, not tested for eligibility.  A human/AI
    change in this model cannot establish an in-game ownership transition.
    Recovery, rendering and the full machine-state commit remain outside
    the scope of this small arithmetic model.
    """
    attack = bounded_int(attack_index, 0, 9, "attack index")
    attacker = bounded_int(attacker_slot, 0, 2, "attacker slot")
    target = bounded_int(target_slot, 0, 2, "target slot")
    require(attacker != target, "Ordinary contact pairs use different slots")
    points = byte_triple(round_points, "round points")
    ownership = byte_triple(human_flags, "human flags")
    hit_class = select_hit_class(geometry, tables)
    score = tables[f"HitClass{hit_class}ScoreHundredsBcd"][attack]
    point_result = point_addition(points[attacker], hit_class)
    after = list(points)
    after[attacker] = point_result["stored"]
    return {"attack_index": attack, "geometry": geometry,
            "attacker_slot": attacker, "target_slot": target,
            "hit_class": hit_class, "pending_points": hit_class,
            "score_hundreds_bcd": score,
            "score_points": bcd_hundreds_to_points(score),
            "round_points_before": points, "round_points_after": tuple(after),
            "human_flags": ownership, "point_addition": point_result}


if __name__ == "__main__":
    load_tables()
    print(json.dumps(source_contract(), indent=2))
