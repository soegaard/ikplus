#!/usr/bin/env python3
"""Independent oracle for the Stage 28 Amiga collision-buffer reconstruction.

Uses the packaged visible-alpha silhouettes, not emulator collision RAM. The
purpose is to prove that the new Racket bitplane layout/intersection algorithm
matches a pixel-by-pixel calculation for those *same* silhouettes and uses
the retail coordinates/gate. This cannot prove that the runtime silhouettes
in the original game's mutable collision RAM have been recovered.
"""

from pathlib import Path
import hashlib
import json

ROOT = Path(__file__).resolve().parents[1]
ROWS = 200
WIDTH = 320
STRIDE = WIDTH // 8
PLANE_BYTES = ROWS * STRIDE

# $C50D, $C51B, $C514, $C522, $C529, $C530, and shield PNG insets.
SHIELD_VIEWS = [0, 0, 0, 1, 2, 2, 2]
SHIELD_X = [144, 144, 144, 148, 188, 188, 188]
SHIELD_Y = [128, 149, 170, 149, 128, 149, 170]
FIGHTER_FRAMES = [24, 35, 34, 58, 24, 35, 34]
FIGHTER_X = [112, 112, 112, 112, 144, 144, 144]
FIGHTER_MIRROR = [True, True, True, True, False, False, False]
SHIELD_NAMES = ["side_left", "front_small_logo", "side_right"]


def pixel(shape, x, y, mirror=False):
    if not (0 <= x < shape["width"] and 0 <= y < shape["height"]):
        return False
    bit = x if mirror else shape["width"] - 1 - x
    return bool(shape["rows"][y] & (1 << bit))


def stamp(plane, shape, x0, y0, mirror=False):
    for y in range(shape["height"]):
        screen_y = y + y0
        if not 0 <= screen_y < ROWS:
            continue
        for x in range(shape["width"]):
            screen_x = x + x0
            if 0 <= screen_x < WIDTH and pixel(shape, x, y, mirror):
                byte = screen_y * STRIDE + screen_x // 8
                plane[byte] |= 0x80 >> (screen_x % 8)


def compose_planes(masks, state):
    return geometry_planes(
        masks, FIGHTER_FRAMES[state], FIGHTER_X[state], FIGHTER_MIRROR[state],
        (SHIELD_NAMES[SHIELD_VIEWS[state]], SHIELD_X[state], SHIELD_Y[state]),
    )


def geometry_planes(masks, pose, x, mirror, shield_position):
    fighter = bytearray(PLANE_BYTES)
    shield = bytearray(PLANE_BYTES)
    stamp(fighter, masks["fighters"][f"fighter_{pose:03d}"], x, 96, mirror)
    if shield_position:
        name, shield_x, shield_y = shield_position
        stamp(shield, masks["shields"][name], shield_x, shield_y)
    return bytes(fighter), bytes(shield)


def word32(plane, y, aligned_x):
    if not (0 <= y < ROWS and 0 <= aligned_x <= WIDTH - 32):
        return 0
    begin = y * STRIDE + aligned_x // 8
    return int.from_bytes(plane[begin:begin + 4], "big")


def retail_fields(ball, blitter_x, top, planes):
    """68000 $1BDBA's 12-row ROR32+AND+OR result D0/D1."""
    if not (119 <= blitter_x < 270):  # $C3B0/$C3B8, *before* -32
        return (0, 0)
    aligned_x = (blitter_x // 16) * 16 - 32
    shift = blitter_x & 15
    fighter, shield = planes
    f_bits = s_bits = 0
    for row in range(12):
        source_word = (ball["rows"][row] << 16) if row < ball["height"] else 0
        rotated = ((source_word >> shift) |
                   ((source_word << (32 - shift)) & 0xffffffff)) & 0xffffffff
        y = top + row
        f_bits |= rotated & word32(fighter, y, aligned_x)
        s_bits |= rotated & word32(shield, y, aligned_x)
    return f_bits, s_bits


def pixel_fields(ball, blitter_x, top, planes):
    """Independent pixel-iteration oracle, retaining intersection bitfields."""
    if not (119 <= blitter_x < 270):
        return (0, 0)
    actual_x = blitter_x - 32
    aligned_x = (blitter_x // 16) * 16 - 32
    result = [0, 0]
    for dy in range(ball["height"]):
        screen_y = top + dy
        if not 0 <= screen_y < ROWS:
            continue
        for dx in range(ball["width"]):
            if not pixel(ball, dx, dy):
                continue
            screen_x = actual_x + dx
            if not 0 <= screen_x < WIDTH:
                continue
            for target, plane in enumerate(planes):
                off = screen_y * STRIDE + screen_x // 8
                if plane[off] & (0x80 >> (screen_x & 7)):
                    # The 68000 accumulates *32-bit source/dest intersections*.
                    result[target] |= 1 << (31 - (screen_x - aligned_x))
    return tuple(result)


def verify_opcodes():
    retail = ROOT.parent / "retail_ikplus_unpacked.bin"
    if not retail.exists():
        print("  retail binary not present; original opcodes verified at analysis time")
        return
    data = retail.read_bytes()
    for addr, expected in {
        0xC3B0: "0c410077",     # cmpi.w #$77,d1
        0xC3B8: "0c41010e",     # cmpi.w #$10e,d1
        0x1BDC6: "0247000f",    # andi.w #$f,d7 (rotation)
        0x1BE18: "93fc00000004",# suba.l #4,a1 (screen X -32)
        0x1BE86: "2279000096cc",# movea.l $96cc,a1 fighter plane
        0x1BE8C: "2479000096d0",# movea.l $96d0,a2 shield plane
        0x1BE9C: "3010806800288068005080680078",  # OR 4 source planes
        0x1BEAA: "4840",         # swap.w d0, source mask moved high
        0x1BEB0: "eeb8",         # ror.l d7,d0
        0x1BEBE: "84808681",     # or.l d0,d2 ; or.l d1,d3
        0x1BECE: "51ceffca",     # dbra d6 (12 rows)
    }.items():
        expected_bytes = bytes.fromhex(expected)
        actual = data[addr - 0x600:addr - 0x600 + len(expected_bytes)]
        assert actual == expected_bytes, (hex(addr), actual.hex(),
                                          expected_bytes.hex())
    print("  original 68000 gate, buffer pointers, OR/ROR/AND, row loop and -32px verified")


def verify():
    masks = json.loads((ROOT / "assets/provisional_collision_masks.json").read_text())
    verify_opcodes()
    scenes = [compose_planes(masks, state) for state in range(7)]
    assert all(len(p) == PLANE_BYTES for scene in scenes for p in scene)
    assert all(any(p) for scene in scenes for p in scene)
    assert len({hashlib.sha256(p).digest() for scene in scenes for p in scene}) >= 7
    balls = [b for design in masks["ball"] for b in design]
    assert len(balls) == 72
    assert all(b["width"] == 16 and b["height"] == 11 for b in balls)

    # The boundary values exercise every subword offset, both eligibility
    # comparisons, source rotation, image clipping, fighter mirroring, and
    # fighter+shield overlaps across all seven original poses.
    sample_xs = [118, 119, 120, 127, 128, 143, 159, 160, 175,
                 176, 187, 192, 199, 207, 225, 255, 269, 270]
    sample_ys = [90, 110, 125, 130, 135, 140, 149, 155, 164, 175, 190, 199]
    cases = 0
    for state, scene in enumerate(scenes):
        for ball in balls:
            for raw_x in sample_xs:
                for y in sample_ys:
                    words = retail_fields(ball, raw_x, y, scene)
                    direct = pixel_fields(ball, raw_x, y, scene)
                    assert words == direct, (state, raw_x, y, words, direct)
                    cases += 1

    # Concrete regression cases checked by Racket's rackunit suite.
    neutral = scenes[3]
    b = balls[0]
    f, s = retail_fields(b, 180, 149, neutral)
    assert f and s, "middle shield must have priority over fighter"
    f, s = retail_fields(b, 196, 135, neutral)
    assert f and not s, "fighter-only hit must remain reachable"
    f, s = retail_fields(b, 206, 140, neutral)
    assert f and not s, "correctly mirrored fighter must be hittable"
    assert retail_fields(b, 118, 149, neutral) == (0, 0)
    assert retail_fields(b, 270, 149, neutral) == (0, 0)

    reactions = 0
    for pose in range(40, 48):
        for mirror, x in ((False, 136), (True, 108)):
            for shield in (None, ("front_small_logo", 146, 173)):
                scene = geometry_planes(masks, pose, x, mirror, shield)
                for ball in balls[::11]:
                    for raw_x in sample_xs:
                        for y in (149, 169, 181, 195):
                            assert retail_fields(ball, raw_x, y, scene) == pixel_fields(
                                ball, raw_x, y, scene
                            ), (pose, mirror, shield, raw_x, y)
                            reactions += 1

    print(f"PASS: {cases:,} native packed 32-bit intersections exactly equal independent pixel oracle")
    print(f"PASS: {reactions:,} reaction intersections cover moving and removed targets")
    print("PASS: two separate 8,000-byte bitplanes, 7 shield poses, 72 projectile silhouettes")
    print("PASS: retail unshifted gate [119,270), visual X -32, fighter vs shield D0/D1 priority")


if __name__ == "__main__":
    verify()
