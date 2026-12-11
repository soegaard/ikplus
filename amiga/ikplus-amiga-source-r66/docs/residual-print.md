# Residual hexadecimal HUD writers (R6)

The 108 bytes at **`$C538..$C5A4`** form three coherent nested
subroutines that print fixed-width hexadecimal values through the existing
HUD glyph painter. They were still raw data directives in R5. Their
instruction boundaries and internal calls are now recovered, but **no
external entry into this block has been established** in the reference
image. The descriptive names therefore retain the `Residual` prefix.

The maintained addition is
[residual-print.cnf](../disassembly/annotations/residual-print.cnf).
The instructions are in [ikplus.asm](../source/ikplus.asm). As elsewhere,
addresses are runtime addresses and range ends are exclusive.

## Three entries, one glyph output path

| Entry | Range | Input | Output width | D1.W advance |
| --- | --- | --- | ---: | ---: |
| `ResidualDrawHudHex32` | `$C538..$C552` | D0.L | 8 digits | 8 |
| `ResidualDrawHudHex16` | `$C552..$C56C` | D0.W | 4 digits | 4 |
| `ResidualDrawHudHex8` | `$C56C..$C5A4` | D0.B | 2 digits | 2 |

`D1.W` is the character-cell cursor accepted by
`DrawHudGlyphBothBuffers` at `$7C32`. The glyph helper uses 40 character
cells per row and paints the 8×8 font into both fixed display buffers.
The current `HudTextColor` supplies its color selection. The residual
wrappers do not install a new palette, select a scene or change the game
mode.

All three entries save and restore **D0.L and D2.L**. `D1.W` intentionally
advances by the number of output characters; the other registers used by
the glyph painter are preserved by that helper. There is no specified
condition-code result. No sign, `$` prefix, `0x` prefix, separator or
leading-zero suppression is present.

For example, with `D0.L = $12AB34CD`, the three entry points select:

| Entry | Characters |
| --- | --- |
| `$C538` | `12AB34CD` |
| `$C552` | `34CD` |
| `$C56C` | `CD` |

With D0 zero, they produce eight, four or two zero digits respectively.
These are unsigned bit-pattern representations; a set sign bit is simply
another hexadecimal digit.

## How the nested calls preserve digit order

The 32-bit entry uses `SWAP D0`, calls the 16-bit entry, swaps back and
calls it again. Because the nested entry restores D0, the first call sees
the original high word and the second sees the original low word.

The 16-bit entry uses `ROR.W #8,D0`, calls the byte entry, repeats the
rotation and calls it again. This similarly draws the original high byte
before the low byte. Its rotations affect only D0.W, while its save/restore
preserves the entire original D0.L for its caller.

The byte entry copies D0.W to D2, shifts the working D0.W right by four,
and masks with `$000F` to select the high nibble of D0.B. It then restores
the working value from D2 and masks again to select the low nibble. Each
nibble is converted to a font index and passed to `$7C32`, followed by an
explicit `ADDQ.W #1,D1`.

The font's indices 0–9 are decimal digits. A nibble below ten goes to the
glyph painter unchanged; a nibble at least ten receives an addition of
seven, selecting indices **17–22**, the uppercase letters **A–F** in
`Font8x8Rows`. This establishes hexadecimal formatting from both the code
and the actual font layout. It is separate from the packed-BCD score
formatting used by the active game.

## Exact boundaries

The preceding shield pose map contains seven bytes at `$C530..$C537`,
followed by one zero padding byte at `$C537`. The first printer instruction
is the four-byte `MOVEM.L D0/D2,-(A7)` at `$C538`; there is no new `CODE`
classification for that padding byte.

The final printer instruction is `RTS` at `$C5A2`. The next eight bytes,
`$C5A4..$C5AC`, are the existing `BombSpawnIntervalsByRound` table:

```text
96 78 5A 32 32 32 32 19
```

`EnterBombBonusRound` begins at `$C5AC`. The printer range therefore ends
before the spawn table, with no fall-through into that table or the bonus
entry. Each of the three printing entries ends in its own `RTS`.

## Reachability audit

The newly decoded block contains four calls into itself:

| Call site | Target | Purpose |
| --- | --- | --- |
| `$C53E` | `$C552` | First word of the 32-bit value |
| `$C546` | `$C552` | Second word of the 32-bit value |
| `$C558` | `$C56C` | First byte of a 16-bit value |
| `$C560` | `$C56C` | Second byte of a 16-bit value |

Its two external calls go **outward**, to `DrawHudGlyphBothBuffers`, at
`$C582` and `$C598`. The conditional branches at `$C57C` and `$C592`
remain inside the byte writer.

An aligned raw-image scan for absolute calls/jumps, short and word
branches, `DBcc`, PC-relative calls/jumps and PC-relative `LEA`/`PEA`
found no external entry into `$C538..$C5A4`. Two additional byte patterns
looked like branches into its interior, but both lie in the verified
shield/fighter X tables:

| Raw candidate | Apparent target | Actual representation |
| --- | --- | --- |
| `$C518` | `$C582` | Two `$68` coordinate bytes in `ShieldCoarseXTable` |
| `$C51A` | `$C564` | The final `$68` shield coordinate followed by a `$48` fighter coordinate |

Those bytes are read as state-indexed coordinates by `SelectShieldPose`;
they are not established branch instructions. They must not be counted as
evidence that a shield state enters the printer.

The full 32-bit byte pattern for `$0000C538` does not occur anywhere in
the loaded reference. `$0000C552` occurs only at `$C540` and `$C548`,
the two internal `JSR` operands. `$0000C56C` occurs only at `$C55A` and
`$C562`, again internal call operands. No separate stored entry-pointer
table was found.

This supports decoding the block as three callable routines while keeping
its normal reachability unproved. An unidentified computed destination or
an external execution environment cannot be excluded solely by these
static scans. There is no evidence here for naming a debug hotkey, declaring
an active diagnostic screen or assigning the routines a gameplay role.

## Verification

IRA decoded the bounded region into 32 instructions. An isolated vasm
assembly of those instructions, with the existing glyph target fixed at
`$7C32`, reproduced all **108 bytes exactly**. The main source integration
and complete-image verification remain part of the parent R6 pass and are
recorded in [verification.txt](verification.txt).

No executable behavior was changed, no padding or neighboring tables were
classified as code, and no new runtime or emulator test is claimed. The
reachability qualification follows the same approach used for the other
[residual-code blocks](residual-code.md).
