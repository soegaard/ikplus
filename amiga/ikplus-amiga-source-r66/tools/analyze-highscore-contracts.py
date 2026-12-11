#!/usr/bin/env python3
"""Extract and check IK+ high-score, initials, belt and packed-BCD contracts.

This is a bounded static analysis of the pinned retail image.  The small models
below reproduce the audited arithmetic and branch decisions; they do not run
the game, emulate interrupt interleavings, or establish unusual inputs as
reachable.  Only docs/highscore-contracts.json is written.  --check is read-only.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[1]
ORIGIN = 0x600
IMAGE_SIZE = 362496
IMAGE_SHA256 = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
GLYPHS = dict(zip(range(0x30, 0x60),
                  "0123456789,!.+©█ ABCDEFGHIJKLMNOPQRSTUVWXYZ=-'/Ü"))
assert len(GLYPHS) == 48 and GLYPHS[0x3C] == "." and GLYPHS[0x40] == " "

ARRAYS = (
    ("HighScoreHighBcd", 0x98E, "high two digits of score in hundreds"),
    ("HighScoreLowBcd", 0x9C1, "low two digits of score in hundreds"),
    ("HighScoreCandidateFlags", 0x9F4, "candidate identity carried by sorting"),
    ("HighScoreInitial1", 0xA27, "first five-row-font index"),
    ("HighScoreInitial2", 0xA5A, "second five-row-font index"),
    ("HighScoreInitial3", 0xA8D, "third five-row-font index"),
)

# Formatter regions are deliberately disjoint from R7's text-script regions.
# Every interior split has a label in highscore-contracts.cnf.
FORMAT_TABLES = (
    ("DefaultHighScoreInitialsText", 0x16F2, 153, "HighScoreInitialsSeedTail", "initials"),
    ("HighScoreInitialsSeedTail", 0x178B, 21, "EnterSupervisorStartup", "initials_tail"),
    ("RoundPipColors", 0x7CC6, 3, "RoundPipEmptyColors", "pip_full_colors"),
    ("RoundPipEmptyColors", 0x7CC9, 3, "AddRoundPointsAndDrawPips", "pip_empty_colors"),
    ("FighterHudColumns", 0x7D38, 3, "FighterScoreHudColumns", "pip_columns"),
    ("FighterScoreHudColumns", 0x7D3B, 3, "FighterScoreOffsetsAndColors", "score_columns"),
    ("FighterScoreOffsetsAndColors", 0x7D3E, 3, "FighterScoreHudColors", "score_offsets"),
    ("FighterScoreHudColors", 0x7D41, 3, "AwardScoreAndDrawDigits", "score_colors"),
    ("InitialsRowCellOffsets", 0xA6DE, 12, "EnterHighScoreInitials", "initials_cells"),
    ("BeltScoreThresholdsBcd", 0xA9E4, 46, "EnglishBeltNames", "belt_thresholds"),
    ("Fighter0BeltColors", 0xAAD2, 48, "Fighter1BeltColors", "belt_colors_0"),
    ("Fighter1BeltColors", 0xAB02, 48, "EnglishHighScoreHeadings", "belt_colors_1"),
)

# Exact original instructions, not a search for number patterns in artwork.
# Longer records include a neighboring branch or operation where it matters.
EVIDENCE = (
    (0x17EA, "0cb801010202064c670000ce", "matching startup signature skips cold initialization"),
    (0x184A, "4238065241f816f243f80a27", "zero score seed; source text and first initials array"),
    (0x1856, "103010000400003013802000", "first initial: encoded byte minus $30"),
    (0x1862, "103010010400003013802033", "second initial at destination stride 51"),
    (0x186E, "103010020400003013802066", "third initial at destination stride 102; SUBI clears X for these bytes"),
    (0x187A, "45f809f44232200045f8098e42322000", "clear candidate flag and high score byte for every row"),
    (0x188A, "45f809c115b806522000", "copy current BCD score seed to low score array"),
    (0x1894, "10380652363c0001810311c00652", "decrement packed-BCD seed using SBCD"),
    (0x18A2, "560152020c0200336daa", "advance three source bytes and one row; exactly 51 rows"),
    (0x18AC, "423809c111fc0001098e", "replace first score with $0100 hundreds"),
    (0x77C6, "303c033b41f806504230000051c8fffa", "session clear covers $650..$98B, before high-score arrays"),
    (0x24840, "41f809c6317c0000fc54", "$9C6 is only an address base here: minus 940 reaches disk status $61A"),
    (0xB8E, "4eb90000a110", "mode-dispatch caller of high-score processing"),
    (0x619E, "11f80697085a", "match-over preparation selects the controller from third-place slot"),
    (0xA118, "1038085a6a000014", "negative initials controller takes sort-and-browse path"),
    (0xA120, "4eb90000ad164eb90000a32c", "common browse path sorts all rows before browsing"),
    (0xA142, "41f809f41180200052020c0200326df4", "clear markers in visible rows 0 through 49"),
    (0xA152, "1438069767000006343c0003", "score source: third-place slot zero selects offset 0, any nonzero selects 3"),
    (0xA15E, "11fc00010a26", "mark candidate workspace row 50"),
    (0xA164, "41f807d611f0200109f311f0200009c0", "copy only the first two bytes of the three-byte total score"),
    (0xA174, "10302000d030200167000034", "byte sum, not OR, controls the zero-score branch"),
    (0xA180, "103c000c11c00a5911c00a8c11c00abf", "initialize candidate dots only after passing the byte-sum test"),
    (0xA190, "323c0031343c00324eb90000ad546d00003e", "candidate must compare greater than visible row 49"),
    (0xA1D8, "4ef90000a120", "failure/zero-sum tail joins the sorting browse path"),
    (0xA1DE, "4eb90000ad16", "qualifying path sorts before locating the marker"),
    (0xA1E6, "41f809f442401030200066000010", "find nonzero marker after sorting"),
    (0xA1F4, "52020c0200326dea4ef90000a1a2", "marker search stops before workspace row 50"),
    (0xA202, "11c2085b424110020c0000066d00001c", "first six candidate positions use first visible row zero"),
    (0xA218, "0c02002d6d00000e1038085b0400002d323c002d", "bottom candidate window begins at row 45"),
    (0xA28A, "4eb90000a6ea", "only reviewed direct initials-entry call"),
    (0xA384, "303c003111c008fa", "browser begins with absolute row 49"),
    (0xA3C4, "4a3808fa6700006c", "automatic browser descent ends when first row is zero"),
    (0xA3CC, "0c3800480986670000620c380050098667000058", "either translated Up/Down key leaves automatic descent"),
    (0xA3E0, "533808fa0c38000408626dce", "automatic descent decrements first row, then tests signed wrap count below four"),
    (0xA408, "0c38004809866600000e4a3808fa6700001e533808fa", "Up decreases the manual first-row index when nonzero"),
    (0xA41E, "0c3800500986660000100c38003108fa6c000006523808fa", "Down increases the manual first-row index below 49"),
    (0xA436, "0c38000508626dc060ac", "manual browse phase continues while signed wrap count is below five"),
    (0xA450, "11fc000108f8423808620238000f0608", "high-score display enables outside-fight update and restarts its clock"),
    (0xA6F0, "423808624238085c42380861", "initials entry resets wrap, repeat and character index bytes"),
    (0xA6FC, "11fc000c093611fc000c093711fc000c0938", "all three unaccepted initials start as dot glyphs"),
    (0xA70E, "4eb90000a8bc11f8085e085f11fc0011085d", "sample initial fire state; selected glyph starts at A"),
    (0xA720, "103808f9e340340041f90000a6de31f020000658", "visible-row byte indexes six word cell offsets"),
    (0xA734, "103808620c00000a6c000142", "signed wrap-count timeout is tested before reading the joystick"),
    (0xA740, "4eb90000a8bc1038085e66000010", "released fire enters the repeat/direction branch"),
    (0xA74E, "1038085f660000d24ef90000a7ec", "only newly pressed fire accepts; held fire goes straight to blink"),
    (0xA75C, "11fc0001085f1038085c0c0000056d000080", "released state arms edge; signed repeat must reach five"),
    (0xA76E, "4238085c103808600240000466000034", "clear repeat even at neutral; bit 2 clear selects decrement"),
    (0xA794, "5338085d42401038085d0c4000106c000044303c002a", "decrement wraps below blank to Z"),
    (0xA7B0, "103808600240000866000032", "bit 3 clear selects increment only when bit 2 was set"),
    (0xA7D2, "5238085d42401038085d0c40002b6d000006103c0010", "increment wraps beyond Z to blank"),
    (0xA7EC, "123c0004103806080240001f0c4000186d000006123c0008", "blink colors 4/8 use master tick phases 0..23 / 24..31"),
    (0xA818, "323c00014eb8773c4ef90000a734", "blink requests one tick through the shared wait helper"),
    (0xA826, "11fc000409354238085f", "accept paints color 4 and disarms the held fire button"),
    (0xA83E, "42421438086141f8093611b8085d2000", "copy accepted selection into the current buffer byte"),
    (0xA84E, "11fc0011085d4238085c", "reset selection to A and clear repeat before the finish decision"),
    (0xA858, "103806080240000711c00608", "each acceptance masks the master tick to three bits"),
    (0xA864, "103808610c0000026c000012", "third acceptance enters finish before increment/masking wrap count"),
    (0xA870, "523808610238000308624ef90000a7ec", "first two acceptances advance the index and mask wraps to two bits"),
    (0xA880, "11fc00090935143808611038085d4eb90000a5d6", "shared finish paints current selected glyph in color 9"),
    (0xA894, "1238085b41f80936424243f80a2713901000", "store buffered first initial at the sorted candidate row"),
    (0xA8A6, "43f80a5a13a80001100043f80a8d13a8000210004e75", "store buffered second/third initials, then return"),
    (0xA8BC, "41f8085042421438085a10302000", "controller byte indexes joystick codes without clamping"),
    (0xA8CA, "36000243000f11c30860e848024000010a40000111c0085e", "low nibble is directions; bit 4 is inverted into released=1"),
    (0xFAA, "523806086600000652380862", "master byte increments every serviced VBlank; overflow increments UI wrap byte"),
    (0x10CA, "4a7806186600012e", "screen suppression bypasses the later repeat increment"),
    (0x10DE, "4a78094c6600011a", "main-freeze gate bypasses the later repeat increment"),
    (0x10FA, "5238085c", "repeat counter increments on the active non-title VBlank path"),
    (0x1BBA, "02470080e64f80470a40001f", "joystick normalizer combines fire then inverts five bits"),
    (0xA8FA, "4eb90000a9bcc2fc0008383c0007", "belt rank indexes eight glyph bytes"),
    (0xA908, "41f90000aa124a7806326700000841f90001ba3e", "English/German belt name bases"),
    (0xA91C, "10301000040000304eb90000a5e8", "belt name subtracts $30 and uses the small painter"),
    (0xA938, "31fc0cc006220c380006067866000012", "belt-color service sets lower color 9 and tests pause mode six"),
    (0xA948, "31fc0c00061e31fc0e6e062060000064", "pause-mode colors bypass score lookup"),
    (0xA958, "4a3806096600000c31fc0c00061e", "fighter zero nonhuman color default"),
    (0xA96C, "1e3807d6e14f1e3807d74eb90000a9bc", "fighter-zero belt reads first two total-score bytes"),
    (0xA97C, "e34941f90000aad231f01000061e", "fighter-zero rank selects word in first color table"),
    (0xA98A, "4a38060a6600000c31fc0e6e0620", "fighter one nonhuman color default"),
    (0xA99C, "1e3807d9e14f1e3807da4eb90000a9bc", "fighter-one belt reads first two total-score bytes"),
    (0xA9AC, "e34941f90000ab0231f010000620", "fighter-one rank selects word in second color table"),
    (0xA9BC, "48e780804240424141f90000a9e4", "belt finder preserves D0/A0 and clears its word index"),
    (0xA9CA, "30301000be406d00000a", "signed word comparison against each threshold"),
    (0xA9D4, "54410c41002e6deee2494cdf01014e75", "23 thresholds; return rank by halving byte index"),
    (0xAB8A, "52020c02001b6dce", "heading draws 27 of 28 stored glyph bytes; final ADDQ clears X"),
    (0xABC4, "143808fa67000010363c0001c10353024ef90000abc8", "first visible row is converted to BCD using repeated increments"),
    (0xABE2, "363c0001c103343c0001323c001011c10652", "display rank is one-based and begins with a blank leading glyph"),
    (0xAC30, "424741f8098e1e301000e14f1e301033", "displayed belt joins same-row high/low score bytes"),
    (0xAC72, "42404eb90000acba5302303c00004eb90000a5e8", "append two zero digits, then force the last digit to zero"),
    (0xAC88, "0678002806585238067c52380655", "next display row advances 40 cells and both row counters"),
    (0xAC9A, "363c0001c10311c006540c0000506c00000e", "stop display when BCD position reaches 50"),
    (0xACAC, "1238067c0c0100066d00ff28", "otherwise display at most six rows"),
    (0xACBA, "11c00653024000f06600000c10380652", "small BCD printer saves input and substitutes shared leading-glyph state"),
    (0xACD0, "11fc0000065210380653024000f0e808", "nonzero high digit switches later leading replacements to zero"),
    (0xACE6, "5202103806530240000f", "small BCD painter increments D2.B and extracts low digit"),
    (0xACFE, "11fc00000652103806530240000f", "nonzero low digit switches later leading replacements to zero"),
    (0xAD12, "52024e75", "small BCD printer advances D2.B twice in total"),
    (0xAD16, "11fc0032065642414242", "51-row bubble sort starts with 50 adjacent comparisons"),
    (0xAD26, "1238067c340152424eb90000ad54", "compare adjacent indices in increasing order"),
    (0xAD34, "6c0000084eb90000ad7e", "equal scores are not swapped"),
    (0xAD3E, "5238067c1038067cb03806566dda5338065666ce", "fixed shrinking passes; no early sorted exit"),
    (0xAD54, "41f8098e424042431030100016302000b043", "compare high bytes after zero extension to words"),
    (0xAD66, "6d0000146600001041f809c11030100016302000b0434e75", "only equal high bytes lead to the low-byte comparison; return flags"),
    (0xAD7E, "48e7f0f011fc00060652", "swap preserves D0-D3/A0-A3 and uses six fields"),
    (0xAD88, "41f8098e1630100011b02000100011832000", "exchange one parallel-array field"),
    (0xAD9A, "06420033064100335338065266e04cdf0f0f4e75", "stride 51, six swaps, shared counter ends zero"),
    (0x7CF0, "d13020000c30000720006d0611bc00072000", "ordinary point-byte addition, then signed clamp at seven"),
    (0x7D12, "103c000c11c4092db4036d00000611c5092d", "six HUD pip glyphs choose filled/empty colors by signed byte comparison"),
    (0x7D28, "52015202b43c00066de0", "draw exactly six pips"),
    (0x7D46, "4a3807d5660000ca48e7f8e0", "nonzero award latch returns immediately; D5 is outside MOVEM save set"),
    (0x7D52, "11f8083c07d5", "copy pending BCD award into duplicate latch"),
    (0x7D60, "44fc0000", "start round-score BCD chain with X=0"),
    (0x7D64, "41f808461438067a163020001838083cc70411832000", "add pending hundreds to selected round low BCD byte"),
    (0x7D7A, "4244163020fdc704118320fd", "CLR leaves X intact for carry into round high byte"),
    (0x7D86, "41f87d3e1230200043f807d6", "map selected fighter to its three-byte total"),
    (0x7D92, "44fc0000", "reset X before independent total-score chain"),
    (0x7D96, "163110011838083cc70413831001", "add pending hundreds to total middle byte"),
    (0x7DA4, "424416311000c70413831000", "carry into total high byte; no overflow saturation"),
    (0x7DB0, "123020fd11f02003092d14302000", "neighbor tables supply score column, color and score-byte offset"),
    (0x7DBE, "424476023a3c0006", "leading-digit flag, three bytes and six glyphs"),
    (0x7DC6, "10312000e8486700000608c40001", "first nonzero high nibble enables subsequent zeros"),
    (0x7DD4, "53454a4466000006303c000a", "leading high digit uses HUD blank glyph $0A"),
    (0x7DE6, "103120000240000f6700000608c40001", "first nonzero low nibble enables subsequent zeros"),
    (0x7DF6, "53456700000c4a4466000006303c000a", "last of six glyphs is never replaced by blank"),
    (0x7E0A, "5241524251cbffb64cdf071f4e75", "three-byte drawing loop; restore excludes D5, whose low word is zero"),
    (0x7E18, "1f38083c1f3807d5423807d54eb87d4411df07d511df083c4e75", "wrapper forces an award then restores pending and latch bytes"),
    (0x7C66, "45f900008e9e", "HUD painter uses the separate eight-row font"),
    (0x7CC0, "4cdf0fff4e75", "HUD painter restores all data registers and A0-A3"),
    (0x607C, "4eb900007d44", "remaining-time score-award call"),
    (0x6286, "4eb900007d44", "next-round zero-award redraw call"),
    (0x7BA0, "4eb900007d44", "fighter-contact score-award call"),
    (0xB81E, "4eb87d44", "ball-bonus survival score-award call"),
    (0xBB40, "4eb87e18", "ball-bonus shield-contact forced award"),
    (0xC6D8, "4eb87d44", "bomb-bonus survival score-award call"),
    (0xD22A, "4eb87e18", "bomb-bonus contact forced award"),
)


def glyph_text(data: bytes) -> str:
    return "".join(GLYPHS.get(value, f"<${value:02X}>") for value in data)


def font_indices_text(data: list[int]) -> str:
    return glyph_text(bytes(value + 0x30 for value in data))


def signed(value: int, bits: int) -> int:
    value &= (1 << bits) - 1
    return value - (1 << bits) if value & (1 << (bits - 1)) else value


def bcd(value: int, digits: int = 4) -> int:
    if not 0 <= value < 10**digits:
        raise ValueError("Decimal value outside requested BCD width")
    return int(f"{value:0{digits}d}", 16)


def decimal(value: int, digits: int = 4) -> int:
    if not 0 <= value < 16**digits:
        raise ValueError("BCD value outside requested width")
    text = f"{value:0{digits}X}"
    if any(char not in "0123456789" for char in text):
        raise ValueError("Not a valid packed-BCD value")
    return int(text)


def abcd_byte(destination: int, source: int, extend: int = 0) -> tuple[int, int]:
    """68000 decimal-adjust result and X for valid BCD operands only."""
    total = destination + source + extend
    if (destination & 15) + (source & 15) + extend > 9:
        total += 6
    carry = int(total > 0x99)
    if carry:
        total += 0x60
    return total & 255, carry


def sbcd_byte(destination: int, source: int, extend: int = 0) -> tuple[int, int]:
    total = destination - source - extend
    borrow = int(total < 0)
    if (destination & 15) - (source & 15) - extend < 0:
        total -= 6
    if borrow:
        total -= 0x60
    return total & 255, borrow


def add_hundreds(score_word: int, award: int) -> tuple[int, int]:
    low, carry = abcd_byte(score_word & 255, award, 0)
    high, overflow = abcd_byte(score_word >> 8, 0, carry)
    return high << 8 | low, overflow


def belt_rank(score_word: int, thresholds: list[int]) -> int:
    rank = 0
    while rank < len(thresholds) and signed(score_word, 16) >= signed(thresholds[rank], 16):
        rank += 1
    return rank


def stable_rows(rows: list[list[int]]) -> tuple[list[list[int]], int, int]:
    """Six fields per row; same 50 shrinking adjacent passes as $AD16."""
    if len(rows) != 51 or any(len(row) != 6 for row in rows):
        raise ValueError("The audited sorter requires 51 rows with six bytes")
    result = [row[:] for row in rows]
    comparisons = swaps = 0
    for count in range(50, 0, -1):
        for left in range(count):
            comparisons += 1
            if tuple(result[left][:2]) < tuple(result[left + 1][:2]):
                result[left], result[left + 1] = result[left + 1], result[left]
                swaps += 1
    return result, comparisons, swaps


def viewport(row: int) -> tuple[int, int]:
    if not 0 <= row < 50:
        raise ValueError("Only located visible candidates have a viewport")
    if row < 6:
        return 0, row
    if row < 45:
        return row, 0
    return 45, row - 45


def qualification_case(default_rows: list[list[int]], score_hundreds: int) -> dict:
    rows = [row[:] for row in default_rows]
    for row in rows[:50]:
        row[2] = 0
    word = bcd(score_hundreds)
    rows[50][:3] = [word >> 8, word & 255, 1]
    byte_sum = sum(rows[50][:2]) & 255
    if byte_sum:
        rows[50][3:] = [0x0C] * 3
    eligible = bool(byte_sum and tuple(rows[49][:2]) < tuple(rows[50][:2]))
    sorted_rows, comparisons, _ = stable_rows(rows)
    index = next(i for i, row in enumerate(sorted_rows) if row[2])
    result = dict(score_hundreds=score_hundreds, points=score_hundreds * 100,
                  score_bytes=rows[50][:2], byte_sum=byte_sum,
                  initials_entry_branch=eligible, sorted_candidate_row=index,
                  visible_after_common_sort=index < 50,
                  candidate_initials_before_entry=font_indices_text(sorted_rows[index][3:]),
                  sort_comparisons=comparisons)
    if eligible:
        first, selected = viewport(index)
        result.update(first_visible_row=first, selected_visible_row=selected,
                      displayed_rows=list(range(first, min(first + 6, 50))))
    return result


def hud_glyphs(score_bytes: list[int]) -> list[int]:
    """Six HUD indices, using blank $0A before the first nonzero digit."""
    digits = [nibble for value in score_bytes for nibble in (value >> 4, value & 15)]
    nonzero = False
    output = []
    for index, digit in enumerate(digits):
        nonzero |= bool(digit)
        output.append(digit if nonzero or index == 5 else 0x0A)
    return output


def initials_poll(*, glyph: int = 0x11, buffer: list[int] | None = None,
                  index: int = 0, previous_released: int = 1, code: int = 15,
                  repeat: int = 5, wraps: int = 0, tick: int = 0) -> dict:
    """One stable-snapshot control-flow model, excluding asynchronous IRQ writes."""
    saved = [0x0C] * 3 if buffer is None else buffer[:]
    accepted = None
    direction = "none"
    current_released = None
    if signed(wraps, 8) >= 10:
        path = "timeout_finish"
    else:
        current_released = 1 - ((code >> 4) & 1)
        if current_released == 0 and previous_released:
            previous_released = 0
            accepted = index
            saved[index] = glyph
            glyph = 0x11
            repeat = 0
            tick &= 7
            if signed(index, 8) >= 2:
                path = "third_accept_finish"
            else:
                index += 1
                wraps &= 3
                path = "accepted_then_blink"
        else:
            path = "blink"
            if current_released:
                previous_released = 1
                if signed(repeat, 8) >= 5:
                    repeat = 0
                    if code & 4 == 0:
                        direction = "decrement"
                        glyph = 0x2A if glyph == 0x10 else glyph - 1
                    elif code & 8 == 0:
                        direction = "increment"
                        glyph = 0x10 if glyph == 0x2A else glyph + 1
    finish = path.endswith("finish")
    return dict(path=path, accepted_index=accepted, saved_buffer=saved,
                stored_text=font_indices_text(saved), selected_glyph=glyph,
                character_index=index, previous_fire_released=previous_released,
                sampled_fire_released=current_released, repeat_ticks=repeat,
                wrap_count=wraps, master_tick=tick, direction=direction,
                final_paint_glyph=glyph,
                final_paint_color=9 if finish else 4 if tick & 31 < 24 else 8,
                writes_arrays=finish)


def check_models(thresholds: list[int]) -> dict:
    """Exhaust finite primitive domains; report checks without implying emulation."""
    primitive_checks = 0
    for left in range(100):
        for right in range(100):
            for extend in (0, 1):
                added, carry = abcd_byte(bcd(left, 2), bcd(right, 2), extend)
                subtracted, borrow = sbcd_byte(bcd(left, 2), bcd(right, 2), extend)
                assert decimal(added, 2) == (left + right + extend) % 100
                assert carry == int(left + right + extend >= 100)
                assert decimal(subtracted, 2) == (left - right - extend) % 100
                assert borrow == int(left - right - extend < 0)
                primitive_checks += 2
    award_checks = 0
    for number in range(10000):
        for award in (0, 1, 50, 99):
            result, overflow = add_hundreds(bcd(number), bcd(award, 2))
            assert decimal(result) == (number + award) % 10000
            assert overflow == int(number + award >= 10000)
            award_checks += 1
    direction_checks = 0
    for glyph in range(0x10, 0x2B):
        for direction in range(16):
            result = initials_poll(glyph=glyph, code=direction)
            expected_step = -1 if direction & 4 == 0 else 1 if direction & 8 == 0 else 0
            assert result["selected_glyph"] == 0x10 + (glyph - 0x10 + expected_step) % 27
            direction_checks += 1
    belt_disagreements = [number for number in range(10000)
                          if belt_rank(bcd(number), thresholds)
                          != sum(bcd(number) >= value for value in thresholds)]
    assert belt_disagreements == list(range(8000, 10000))
    assert all(viewport(row)[0] + viewport(row)[1] == row for row in range(50))
    assert all(0 <= viewport(row)[1] < len(range(viewport(row)[0], min(viewport(row)[0] + 6, 50)))
               for row in range(50))
    return dict(valid_bcd_primitive_cases=primitive_checks,
                two_byte_award_cases=award_checks, glyph_direction_cases=direction_checks,
                belt_score_cases=10000, signed_belt_disagreements=len(belt_disagreements),
                viewport_cases=50)


def analyze(image: bytes) -> dict:
    digest = hashlib.sha256(image).hexdigest()
    if len(image) != IMAGE_SIZE or digest != IMAGE_SHA256:
        raise ValueError("Unexpected retail image; refusing to derive contracts from unreviewed bytes")

    def read(address: int, count: int) -> bytes:
        if not ORIGIN <= address <= address + count <= ORIGIN + len(image):
            raise ValueError("Read outside loaded image")
        return image[address - ORIGIN:address - ORIGIN + count]

    proofs = []
    for address, opcode, purpose in EVIDENCE:
        if read(address, len(opcode) // 2) != bytes.fromhex(opcode):
            raise ValueError(f"Opcode evidence differs at ${address:X}: {purpose}")
        proofs.append(dict(runtime_address=address, opcode_hex=opcode, meaning=purpose))

    tables = []
    for label, address, count, following, style in FORMAT_TABLES:
        data = read(address, count)
        tables.append(dict(label=label, runtime_address=address, file_offset=address - ORIGIN,
                           byte_count=count, end_address_exclusive=address + count,
                           following_label=following, display_style=style,
                           bytes=list(data), sha256=hashlib.sha256(data).hexdigest()))

    seed = read(0x16F2, 174)
    loaded_arrays = [list(read(address, 51)) for _, address, _ in ARRAYS]
    assert not any(value for values in loaded_arrays for value in values)
    initial_arrays = [[0] * 51 for _ in ARRAYS]
    seed_score = 0
    default_rows = []
    defaults = []
    for index in range(51):
        triple = seed[3 * index:3 * index + 3]
        assert all(0x30 <= value <= 0x5F for value in triple)
        # The final SUBI #$30 has no borrow for these source bytes: X=0.
        row = [0, seed_score, 0] + [value - 0x30 for value in triple]
        seed_score, _ = sbcd_byte(seed_score, 1, 0)
        if index == 0:  # explicit post-loop replacement at $18AC/$18B0
            row[:2] = [1, 0]
        default_rows.append(row)
        for field, value in enumerate(row):
            initial_arrays[field][index] = value
        score = decimal(row[0] << 8 | row[1]) * 100
        assert score == 10000 - 100 * index
        defaults.append(dict(row=index, displayed_rank=index + 1 if index < 50 else None,
                             role="visible" if index < 50 else "insertion_workspace",
                             source_address=0x16F2 + 3 * index, source_bytes=list(triple),
                             field_addresses=[address + index for _, address, _ in ARRAYS],
                             field_bytes=row, score_points=score,
                             initials=font_indices_text(row[3:])))
    arrays = [dict(label=label, runtime_address=address, byte_count=51,
                   end_address_exclusive=address + 51, role=role,
                   loaded_bytes=loaded, cold_initialized_bytes=initialized,
                   candidate_address=address + 50)
              for (label, address, role), loaded, initialized in zip(ARRAYS, loaded_arrays, initial_arrays)]

    thresholds = [int.from_bytes(read(0xA9E4 + 2 * index, 2), "big") for index in range(23)]
    assert thresholds == sorted(thresholds) and all(value < 0x8000 for value in thresholds)
    belts = []
    for rank in range(24):
        english = read(0xAA12 + 8 * rank, 8)
        german = read(0x1BA3E + 8 * rank, 8)
        colors = [int.from_bytes(read(address + 2 * rank, 2), "big") for address in (0xAAD2, 0xAB02)]
        belts.append(dict(rank=rank, minimum_points=decimal(thresholds[rank - 1]) * 100 if rank else 0,
                          maximum_points_exclusive=decimal(thresholds[rank]) * 100 if rank < 23 else 800000,
                          additional_rank_zero_range=[800000, 1000000] if rank == 0 else None,
                          english_address=0xAA12 + 8 * rank, english_bytes=list(english), english=glyph_text(english),
                          german_address=0x1BA3E + 8 * rank, german_bytes=list(german), german=glyph_text(german),
                          color_addresses=[0xAAD2 + 2 * rank, 0xAB02 + 2 * rank],
                          color_words=colors,
                          rgb_nibbles=[[(value >> shift) & 15 for shift in (8, 4, 0)] for value in colors]))
    zero_sum_cases = []
    for number in range(10000):
        word = bcd(number)
        if ((word >> 8) + (word & 255)) & 255 == 0:
            zero_sum_cases.append(dict(score_word=word, score_bytes=[word >> 8, word & 255],
                                       points=number * 100))
    assert len(zero_sum_cases) == 16

    # All-equal rows keep six independent identity fields in their original order.
    equal_rows = [[0x12, 0x34, index, 50 - index, index ^ 0x55, index ^ 0xAA] for index in range(51)]
    assert stable_rows(equal_rows) == (equal_rows, 1275, 0)
    increasing = [[0, bcd(index, 2), index, index + 1, index + 2, index + 3] for index in range(51)]
    sorted_increasing, comparisons, swaps = stable_rows(increasing)
    assert sorted_increasing == increasing[::-1] and comparisons == swaps == 1275
    qualification_examples = [qualification_case(default_rows, value) for value in (0, 50, 51, 52, 100, 6799)]
    assert [case["initials_entry_branch"] for case in qualification_examples] == [False, False, False, True, True, False]
    assert qualification_examples[-1]["sorted_candidate_row"] == 0
    assert qualification_examples[-1]["candidate_initials_before_entry"] == "ADM"

    initials_examples = [
        dict(name="held fire sampled on entry", inputs=dict(previous_released=0, code=31, repeat=20)),
        dict(name="blank decrements to Z", inputs=dict(glyph=0x10, code=11)),
        dict(name="Z increments to blank", inputs=dict(glyph=0x2A, code=7)),
        dict(name="both horizontal bits clear prefer decrement", inputs=dict(glyph=0x11, code=3)),
        dict(name="neutral still consumes repeat opportunity", inputs=dict(glyph=0x11, code=15, repeat=5)),
        dict(name="high-bit repeat byte is signed negative", inputs=dict(glyph=0x11, code=7, repeat=128)),
        dict(name="first accept resets selection and masks clocks", inputs=dict(glyph=0x2A, code=31, wraps=9, tick=255)),
        dict(name="third accept stores Z then finish paints reset A", inputs=dict(glyph=0x2A, buffer=[0x11, 0x12, 0x0C], index=2, code=31, wraps=9, tick=255)),
        dict(name="timeout paints selection but retains unaccepted dots", inputs=dict(glyph=0x2A, buffer=[0x11, 0x0C, 0x0C], index=1, code=31, wraps=10)),
        dict(name="high-bit wrap byte does not pass signed timeout", inputs=dict(glyph=0x11, code=15, wraps=128)),
    ]
    for example in initials_examples:
        example["result"] = initials_poll(**example["inputs"])
    assert initials_examples[7]["result"]["stored_text"] == "ABZ"
    assert initials_examples[7]["result"]["final_paint_glyph"] == 0x11
    assert initials_examples[8]["result"]["stored_text"] == "A.."
    assert initials_examples[8]["result"]["accepted_index"] is None

    award_examples = []
    for round_score, total_score, units, award, latch in ((0, 0, 0, 1, 0), (99, 99, 0, 1, 0),
                                                        (9950, 9950, 0, 50, 0), (9999, 9999, 42, 1, 0),
                                                        (0, 1234, 0, 0, 0), (0, 1234, 0, 50, 1)):
        active = latch == 0
        new_round, carry_round = add_hundreds(bcd(round_score), bcd(award, 2)) if active else (bcd(round_score), None)
        new_total, carry_total = add_hundreds(bcd(total_score), bcd(award, 2)) if active else (bcd(total_score), None)
        digits = hud_glyphs([new_total >> 8, new_total & 255, bcd(units, 2)]) if active else None
        award_examples.append(dict(input_round_hundreds=round_score, input_total_hundreds=total_score,
                                   unchanged_total_units=units, award_hundreds=award, latch_before=latch,
                                   routine_active=active, round_after_hundreds=decimal(new_round),
                                   total_after_hundreds=decimal(new_total), discarded_round_carry=carry_round,
                                   discarded_total_carry=carry_total, latch_after=bcd(award, 2) if active else latch,
                                   hud_glyph_indices=digits,
                                   hud_text="".join(" " if value == 0x0A else str(value) for value in digits) if digits else None))
    assert read(0x8E9E + 0x0A * 8, 8) == bytes(8)
    assert read(0x909E + 0x10 * 5, 5) == bytes(5)
    assert read(0x1ADE + 0x4C, 2) == bytes([0x48, 0x50])
    font_crosscheck = PROJECT / "docs" / "text-scripts.json"
    if font_crosscheck.is_file():
        previous = json.loads(font_crosscheck.read_text())
        for table_name, address, count in (("EnglishBeltNames", 0xAA12, 192), ("GermanBeltNames", 0x1BA3E, 192)):
            record = next(table for table in previous["tables"] if table["label"] == table_name)
            assert record["bytes"] == list(read(address, count))

    models = check_models(thresholds)
    models.update(stable_equal_rows=51, reverse_order_six_field_rows=51,
                  sort_comparisons_per_call=1275, qualification_examples=len(qualification_examples),
                  initials_snapshot_examples=len(initials_examples), score_award_examples=len(award_examples))
    return dict(
        schema_version=1,
        provenance=dict(image="unpacked retail image", origin=ORIGIN, byte_count=len(image), sha256=digest,
                        scope="Static bounded extraction and instruction-backed arithmetic/control models; no runtime emulation or unusual-state reachability proof"),
        tables=tables,
        tables_sha256=hashlib.sha256(b"".join(bytes(table["bytes"]) for table in tables)).hexdigest(),
        opcode_evidence=proofs,
        high_scores=dict(array_count=6, rows_per_array=51, visible_row_count=50, arrays=arrays,
                         loaded_byte_count=306, loaded_all_zero=True,
                         defaults=defaults, initialized_field_order=[name for name, _, _ in ARRAYS],
                         seed=dict(runtime_address=0x16F2, byte_count=len(seed), bytes=list(seed),
                                   font_text=glyph_text(seed), consumed_bytes=153, consumed_end_exclusive=0x178B,
                                   tail_address=0x178B, tail_bytes=list(seed[153:]), tail_font_text=glyph_text(seed[153:]),
                                   suffix_scope="Seven stored ADM triples outside the reviewed 51-iteration initializer"),
                         initialization=dict(entry_address=0x1844, end_address_exclusive=0x18B6,
                                             marker_bytes=0, high_byte_default=0, low_byte_sequence="00,99,98,...,50 before row-zero replacement",
                                             row_zero_override=[1, 0], final_shared_bcd_seed=seed_score,
                                             signature_address=0x64C, signature_value=0x01010202,
                                             session_clear_start=0x650, session_clear_end_exclusive=0x98C,
                                             unrelated_base_reference=dict(instruction_address=0x24840, nominal_base=0x9C6,
                                                                           displacement=-940, actual_target=0x61A))),
        qualification=dict(entry_address=0xA110, score_source_selector_address=0x697, controller_address=0x85A,
                           source_offset_rule="selector zero -> total offset 0; every nonzero selector -> total offset 3",
                           source_controller_link_address=0x619E, zero_test="((high_byte + low_byte) & 255) == 0",
                           zero_sum_valid_bcd_cases=zero_sum_cases,
                           required_comparison="row49 < candidate_row50; equality rejects the initials-entry branch",
                           failure_tail="All failure routes join $A120 and sort 51 rows before browsing",
                           zero_sum_initials="The zero-sum branch precedes dot initialization and retains the workspace initials",
                           marker_scan_rows=list(range(50)), examples_from_cold_defaults=qualification_examples,
                           viewports=[dict(candidate_row=row, first_visible_row=viewport(row)[0],
                                           selected_visible_row=viewport(row)[1],
                                           displayed_rows=list(range(viewport(row)[0], min(viewport(row)[0] + 6, 50))))
                                      for row in range(50)]),
        sorting=dict(entry_address=0xAD16, compare_address=0xAD54, swap_address=0xAD7E,
                     keys=["zero-extended high byte", "zero-extended low byte"], order="descending lexicographic",
                     valid_bcd_order="same as decimal order", invalid_bcd_handling="no validation or decimal conversion",
                     stable=True, comparisons=1275, passes=50, early_exit=False, field_stride=51, swapped_fields=6,
                     compare_returns="last CMP.W condition codes; no Boolean result",
                     compare_clobbers=["D0.W", "D3.W", "A0", "NZVC"],
                     compare_preserves_indices=["D1", "D2"],
                     swap_saved_registers=["D0-D3", "A0-A3"], swap_shared_scratch_final=0),
        belts=dict(finder_address=0xA9BC, threshold_address=0xA9E4, threshold_words=thresholds,
                   threshold_points=[decimal(value) * 100 for value in thresholds], threshold_count=23, rank_count=24,
                   comparison="signed word; equality advances", rank_return="D1.W; D1 upper word is not cleared",
                   preserved_registers=["D0.L", "A0.L", "D7.L"], records=belts,
                   signed_edge=dict(first_valid_bcd_word=0x8000, last_valid_bcd_word=0x9999,
                                    points_from=800000, points_to_inclusive=999900, returned_rank=0, valid_bcd_cases=2000),
                   colors=dict(format="$0RGB, four bits per component; RAM selected values feed Copper later",
                               state_addresses=[0x61E, 0x620], copper_registers=["COLOR12", "COLOR13"],
                               nonhuman_defaults=[0xC00, 0xE6E], pause_mode=6, pause_defaults=[0xC00, 0xE6E],
                               lower_color_9_state_address=0x622, lower_color_9_value=0xCC0,
                               caveat="These table words are not a full-frame palette or a screenshot color guarantee")),
        initials=dict(entry_address=0xA6EA, end_address_exclusive=0xA8BC,
                      reader_address=0xA8BC, reader_end_exclusive=0xA8E4,
                      state_addresses=dict(controller=0x85A, absolute_row=0x85B, repeat=0x85C, selection=0x85D,
                                           released=0x85E, previous_released=0x85F, directions=0x860, character_index=0x861,
                                           wrap_counter=0x862, buffer=0x936),
                      alphabet=[dict(font_index=index, glyph=GLYPHS[index + 0x30],
                                     decrement=0x10 + (index - 0x10 - 1) % 27,
                                     increment=0x10 + (index - 0x10 + 1) % 27) for index in range(0x10, 0x2B)],
                      initial_selection=0x11, initial_buffer=[0x0C] * 3,
                      row_cell_offsets=[int.from_bytes(read(0xA6DE + 2 * row, 2), "big") for row in range(6)],
                      repeat_gate=dict(signed=True, ready_unsigned_values=[5, 127], not_ready_unsigned_ranges=[[0, 4], [128, 255]],
                                       cleared_before_direction_test=True, held_fire_bypasses_direction=True),
                      direction_rules=[dict(bit2=0, bit3="either", action="decrement"),
                                       dict(bit2=1, bit3=0, action="increment"),
                                       dict(bit2=1, bit3=1, action="unchanged")],
                      fire_edge=dict(normalized_pressed_bit=4, released_inversion=True,
                                     accepted_previous_released=1, accepted_current_released=0,
                                     entry_samples_previous=True),
                      blink=dict(master_tick_mask=31, first_phase_inclusive=[0, 23], first_color=4,
                                 second_phase_inclusive=[24, 31], second_color=8),
                      timeout=dict(gate_address=0xA734, signed=True, terminal_unsigned_values=[10, 127],
                                   nonterminal_unsigned_ranges=[[0, 9], [128, 255]], tested_before_fire=True,
                                   units="overflow of the byte MasterVBlankTick, not seconds",
                                   entry_resets_wraps=True, entry_does_not_reset_low_tick=True,
                                   accepted_low_tick_mask=7, first_two_acceptances_wrap_mask=3,
                                   interrupt_note="Master and wrap ticks precede display/title/freeze gates; repeat increments only on the later active non-title path. Reads/writes in the main code are not atomic as a group."),
                      finish=dict(color=9, glyph_source="InitialsSelectedGlyph", array_source="three-byte InitialsGlyphBuffer",
                                  third_acceptance_paints=0x11, third_acceptance_keeps_actual_buffered_glyph=True,
                                  timeout_accepts_selection=False),
                      snapshots=initials_examples),
        score_arithmetic=dict(entry_address=0x7D44, end_address_exclusive=0x7E18,
                              wrapper_address=0x7E18, wrapper_end_address_exclusive=0x7E32,
                              selected_slot_address=0x67A, pending_bcd_address=0x83C, latch_address=0x7D5,
                              round_high_address=0x843, round_low_address=0x846,
                              total_address=0x7D6, total_bytes_per_slot=3, slot_offsets=list(read(0x7D3E, 3)),
                              slot_records=[dict(slot=slot, total_byte_addresses=list(range(0x7D6 + 3 * slot, 0x7D9 + 3 * slot)),
                                                 round_high_address=0x843 + slot, round_low_address=0x846 + slot,
                                                 score_cell_index=read(0x7D3B + slot, 1)[0], hud_color_index=read(0x7D41 + slot, 1)[0])
                                            for slot in range(3)],
                              amount_rule="valid packed BCD byte represents hundreds of points",
                              accumulation="Independent two-byte ABCD chains; each starts with X=0; terminal carry is not retained",
                              unchanged_byte="third (units/tens) byte of each total",
                              latch_rule="nonzero skips arithmetic and drawing; active call copies pending byte to latch, including zero",
                              preserved_registers=["D0-D4", "A0-A2"], active_path_d5_low_word=0,
                              wrapper_rule="save pending/latch bytes, clear latch, call $7D44, restore bytes; accumulated scores remain changed",
                              hud_blank_glyph=0x0A, small_font_blank_glyph=0x10,
                              last_hud_digit_forced_numeric=True, examples=award_examples,
                              direct_award_callers=[0x607C, 0x6286, 0x7BA0, 0x7E24, 0xB81E, 0xC6D8],
                              direct_wrapper_callers=[0xBB40, 0xD22A],
                              callers_scope="Direct decoded callers reviewed in the supplied listing; raw matching artwork bytes are not callers"),
        round_pips=dict(entry_address=0x7CCC, binary_count=True, stored_normal_maximum=7, visible_cells=6,
                        increment_address=0x842, count_address=0x7D2,
                        filled_colors=list(read(0x7CC6, 3)), empty_colors=list(read(0x7CC9, 3)),
                        columns=list(read(0x7D38, 3)), glyph_index=0x0C,
                        qualification="Maximum seven describes normal small nonnegative counts/increments; the literal clamp uses signed byte comparison"),
        browser=dict(entry_address=0xA32C, initial_first_row=49, automatic_stop_keys=[0x48, 0x50],
                     translated_key_meanings={"72": "Up: decrease first row", "80": "Down: increase first row"},
                     raw_key_positions=[0x4C, 0x4D], translation_entry_addresses=[0x1B2A, 0x1B2B],
                     key_state_address=0x986, manual_first_row_minimum=0, manual_first_row_maximum=49,
                     automatic_gate_signed_wraps_below=4, manual_gate_signed_wraps_below=5,
                     key_history_cleared_here=False,
                     display_rule="up to six rows, stopping after absolute row 49; last window may contain one to five rows"),
        validation=models,
        summary=dict(opcode_evidence_count=len(proofs), formatter_region_count=len(tables),
                     formatter_byte_count=sum(table["byte_count"] for table in tables),
                     default_rows=51, default_initialized_bytes=306, initial_seed_bytes=153, stored_seed_tail_bytes=21,
                     belt_ranks=24, nonzero_bcd_zero_sum_cases=len(zero_sum_cases) - 1,
                     signed_belt_edge_cases=2000, selectable_initials=27))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--image", required=True, type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    metadata = analyze(args.image.read_bytes())
    target = PROJECT / "docs" / "highscore-contracts.json"
    encoded = json.dumps(metadata, indent=2, ensure_ascii=False) + "\n"
    if args.check:
        if not target.is_file() or target.read_text() != encoded:
            raise SystemExit("FAIL: highscore-contracts.json differs from the deterministic extraction")
    else:
        target.write_text(encoded)
    counts = metadata["summary"]
    print(f"PASS: {counts['default_rows']} initialized rows, {counts['belt_ranks']} belt ranks, "
          f"{counts['selectable_initials']} initials, {counts['opcode_evidence_count']} opcode checks; "
          + ("saved manifest matches" if args.check else "manifest written"))


if __name__ == "__main__":
    main()
