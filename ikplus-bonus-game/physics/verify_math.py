#!/usr/bin/env python3
"""Independent verification of IK+ 68000 byte arithmetic and binary tables.

This does not execute Racket; it checks the model's underlying mathematics
against equivalent explicit byte-by-byte operations and original image bytes.
"""

from __future__ import annotations

import argparse
import json
import random
from pathlib import Path


def u16(n: int) -> int:
    return n & 0xFFFF


def s16(n: int) -> int:
    return ((n + 0x8000) & 0xFFFF) - 0x8000


def byte_add16(lo: int, hi: int, add_lo: int, add_hi: int) -> int:
    """Implement ADD.B low + ADDX.B high as the retail game does."""
    low_sum = lo + add_lo
    low = low_sum & 0xFF
    high = (hi + add_hi + (low_sum >> 8)) & 0xFF
    return (high << 8) | low


def byte_neg16(value: int) -> int:
    """Original EORI.B #$FF; ADDQ.B #1; EORI.B #$FF; ADDX.B."""
    low_neg = ((~(value & 0xFF)) & 0xFF) + 1
    high_neg = (((~(value >> 8)) & 0xFF) + (low_neg >> 8)) & 0xFF
    return (high_neg << 8) | (low_neg & 0xFF)


def byte_halve16(value: int) -> int:
    """ASR.B upper; ROXR.B lower, with signed extension across 16 bits."""
    signed_hi = (value >> 8) & 0xFF
    if signed_hi >= 128:
        signed_hi -= 256
    new_hi = (signed_hi >> 1) & 0xFF
    new_lo = ((signed_hi & 1) << 7) | ((value & 0xFF) >> 1)
    return (new_hi << 8) | new_lo


def screen_x(raw_x: int) -> int:
    return 2 * ((raw_x >> 8) & 255) + ((raw_x >> 7) & 1)


def check_racket_delimiters(path: Path) -> None:
    """Quick lexical delimiter check; not a replacement for Racket parsing."""
    source = path.read_text(encoding="utf-8")
    stack: list[tuple[str, int]] = []
    in_string = False
    escape = False
    in_comment = False
    pairs = {")": "(", "]": "[", "}": "{"}
    for line_no, line in enumerate(source.splitlines(), 1):
        in_comment = False
        for char in line:
            if in_comment:
                continue
            if in_string:
                if escape:
                    escape = False
                elif char == "\\":
                    escape = True
                elif char == '"':
                    in_string = False
                continue
            if char == ";":
                in_comment = True
            elif char == '"':
                in_string = True
            elif char in "([{":
                stack.append((char, line_no))
            elif char in ")]}":
                if not stack or stack[-1][0] != pairs[char]:
                    raise AssertionError(
                        f"{path}:{line_no}: unexpected closing {char}"
                    )
                stack.pop()
    if stack or in_string:
        raise AssertionError(f"{path}: unclosed delimiters {stack[-3:]}")


def test_arithmetic() -> None:
    rng = random.Random(1988)
    for _ in range(20_000):
        old = rng.randrange(65536)
        speed = rng.randrange(65536)
        assert byte_add16(old & 255, old >> 8,
                          speed & 255, speed >> 8) == u16(old + speed)
        assert byte_neg16(old) == u16(-old)
        assert s16(byte_halve16(old)) == (s16(old) >> 1)

    # The video's 4 / 4.5 / 5 screen-pixel steps per 25fps frame arise
    # from exactly two PAL-50 physics updates at these 8.8 velocities.
    for velocity, expected_distance in (
        (0x0100, 4), (0x0120, 4.5), (0x0140, 5)
    ):
        pos = 4 << 8
        positions = [screen_x(pos)]
        for _ in range(16):
            pos = u16(pos + velocity)
            positions.append(screen_x(pos))
        two_tick_steps = [positions[i + 2] - positions[i]
                          for i in range(0, 16, 2)]
        assert sum(two_tick_steps) / len(two_tick_steps) == expected_distance
        if velocity == 0x0120:
            assert set(two_tick_steps) == {4, 5}

    # A collision at y=85 preserves the lower fractional position byte.
    y = (86 << 8) | 0xAE
    reflected = (((2 * 85 - (y >> 8)) & 255) << 8) | (y & 255)
    assert reflected == (84 << 8) | 0xAE


def test_original_tables(path: Path) -> None:
    data = path.read_bytes()
    import hashlib
    assert hashlib.sha1(data).hexdigest() == (
        "87e53039e2330e6fc626e9938555745be88e71e6")
    tables = (
        (0xC124, [32, 48, 64, 32, 48, 64, 32, 32]),
        (0xC12C, [4, 3, 3, 4, 2, 1, 0, 1]),
        (0xC134, [64, 96, 128, 160, 192, 224, 224, 0]),
        (0xBCD4, [1, 0, 2, 3, 4, 5, 6, 7]),
    )
    for address, expected in tables:
        actual = list(data[address - 0x600: address - 0x600 + len(expected)])
        assert actual == expected, (hex(address), actual, expected)

    # Independently implement the $786A 68000 random routine using its
    # incrementing words and TWO reads from the original loaded image.
    # This is deliberately separate from the Racket implementation.
    expected_rng = (183, 190, 135, 0, 230, 200, 128, 112,
                    88, 198, 56, 64, 241, 36, 81, 192)
    counter = word_a = word_b = word_c = 0
    for frame, expected_byte in enumerate(expected_rng, start=1):
        counter = (counter + 1) & 65535
        word_a = (word_a + 433) & 65535
        word_b = (word_b + 571) & 65535
        word_c = (word_c + 691) & 65535
        first = data[0x785c - 0x600 + counter]
        low = (first + frame) & 255
        second = data[0x785c - 0x600 + 100 + low + (counter & 0xFF00)]
        mixed = (counter & 0xFF00) | ((low ^ second ^ 0) - (counter & 255)) & 255
        calculated = (((mixed * word_a + word_b) & 65535) ^ word_c) & 255
        assert calculated == expected_byte, (frame, calculated, expected_byte)

    from extract_ball_masks import masks_from_retail
    extracted = masks_from_retail(data)
    manifest = json.loads(
        (Path(__file__).parent / "retail-ball-masks.json").read_text())
    assert manifest["masks"] == extracted
    assert len(extracted) == 8
    assert all(len(variant) == 9 for variant in extracted)
    assert all(len(frame) == 12 for design in extracted for frame in design)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", nargs="?", type=Path,
                        help="decompressed retail IK+.Image (optional)")
    args = parser.parse_args()
    test_arithmetic()
    for file in ("ikplus-ball-core.rkt", "ikplus-retail-entropy.rkt",
                 "ikplus-ball-masks.rkt", "ikplus-ball-tests.rkt", "demo.rkt"):
        check_racket_delimiters(Path(__file__).parent / file)
    if args.image:
        test_original_tables(args.image)
    print("Pass: 20,000 68000 fixed-point cases, speed tiers, Racket delimiters"
          + (", retail random vectors and 72 sprite-mask frames"
             if args.image else ""))


if __name__ == "__main__":
    main()
