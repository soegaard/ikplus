# Residual and diagnostic code

Some byte ranges form complete 68000 routines even though the reconstructed
program has no known normal route into them. The source keeps those instructions
and gives their labels a `Residual` prefix.

**Residual does not mean proved dead.** It means that the routine is coherent,
but no ordinary caller, branch, command or stored entry pointer has been
established. An unknown computed transfer or an external environment cannot be
excluded by a static search alone.

This chapter describes the remaining residual and diagnostic blocks. The
separate sample-mixed value generator at `$2E9C` is covered in
[randomness and unresolved state](randomness-and-unresolved-state.md).
The original startup disk check remains deferred and is not part of this
editorial pass.

## Summary

| Entry | Range | Established effect | Known external entry |
| --- | --- | --- | --- |
| `ResidualDrawTitleHistoryStrip` | `$286A..$2890` | Draw a narrow strip from title history | None |
| `ResidualKeyboardTickGate` | `$66E4..$66F2` | Conditionally reach the no-human start check | None |
| `ResidualDisplayFighterMask` | `$973E..$9764` | Show the fighter contact image | None |
| `ResidualDisplaySecondMask` | `$9764..$978A` | Show the second contact image | None |
| `ResidualDrawHudHex32/16/8` | `$C538..$C5A4` | Draw fixed-width hexadecimal digits | Internal calls only |
| `ResidualPatchPoseDataAndRestart` | `$1C18E..$1C1C8` | Patch data, erase its prefix and jump to cold entry | None |

The internal calls inside one residual block do not establish that ordinary
play enters the block.

## Title-history strip

`ResidualDrawTitleHistoryStrip` selects:

```text
history = (TitlePreviewFrame + 3) AND 15
source  = TitleLargeHistoryPointers[history]
destination = $70002
D4 = 39
```

It then calls the shared title-replica painter.

The ordinary large-history path uses `D4=40` and copies twenty bytes per row.
This residual caller passes 39. The shared painter therefore takes its other
path and copies ten bytes per row for 39 rows. The result would be an
80-pixel-wide strip in one display plane, with 160 destination bytes between
rows.

The preceding title routine ends with `RTS`, so execution does not fall through
into this entry. No direct caller has been found.

## Keyboard tick gate

The instruction immediately before `ResidualKeyboardTickGate` jumps to the
normal command return. No maintained branch enters the residual block.

If entered, it performs a signed byte comparison:

```text
if MasterVBlankTick.B < 25:
    return
else:
    continue to CheckJoystickStartWhenNoHumans
```

Because the comparison is signed, the continuing byte values are 25 through
127. Values `$80..$FF` are negative and return, as do 0 through 24.

This block is preserved as code, but it is not described as an active timing
gate in the normal keyboard path.

## Collision-mask display

The game normally uses one-bit contact images for collision work. Two residual
entries can copy parts of those images into fixed four-plane screen buffers.

| Entry | Source pointer | Enable word | Destination |
| --- | --- | --- | --- |
| `ResidualDisplayFighterMask` | `FighterCollisionBufferPtr` | `FighterMaskCaptureEnabled` | `$78A00` |
| `ResidualDisplaySecondMask` | `ShieldCollisionBufferPtr` | `SecondaryMaskCaptureEnabled` | `$70A00` |

The second image is used for a shield in the ball bonus and for the kick strip
in the bomb bonus. Its meaning is therefore mode-dependent.

Both wrappers:

1. return when the corresponding enable word is zero;
2. skip 4,480 bytes, reaching source row 112;
3. copy 80 rows;
4. write to fixed screen rows 16 through 95.

`ResidualCopyMaskToFourPlanes` reads twenty words from each 40-byte source row.
Every word is written at destination offsets 0, 40, 80 and 120. One source bit
therefore becomes the same bit in all four planes, giving palette index 0 or
15.

The wrappers do not select or publish a display buffer. A visible result would
also depend on which fixed buffer is currently displayed and on the active
palette. No normal command or external caller has been established.

## Fixed-width hexadecimal writers

The residual HUD writer block has three nested entries:

| Entry | Input | Digits | D1.W advance |
| --- | --- | ---: | ---: |
| `ResidualDrawHudHex32` | D0.L | 8 | 8 |
| `ResidualDrawHudHex16` | D0.W | 4 | 4 |
| `ResidualDrawHudHex8` | D0.B | 2 | 2 |

The routines draw through `DrawHudGlyphBothBuffers`, so they use the normal HUD
font and current HUD color. They preserve D0 and D2. D1.W is the character-cell
cursor and advances after each digit.

Digits are always fixed width. There is no sign, `$` prefix, `0x` prefix or
leading-zero suppression. Nibbles 0 through 9 use digit glyphs directly.
Nibbles 10 through 15 add seven and select uppercase A through F.

For example, D0.L=`$12AB34CD` produces:

```text
32-bit entry: 12AB34CD
16-bit entry: 34CD
 8-bit entry: CD
```

The 32-bit entry calls the 16-bit entry twice. The 16-bit entry calls the
8-bit entry twice. Those internal calls establish the block's structure, but
no caller from normal game code is known.

## Data patch and cold-entry transfer

`ResidualPatchPoseDataAndRestart` is a non-returning sequence. No external
entry has been established.

For each `i=0..95`, it subtracts `$20` from three words:

```text
$48220 + 4*i       high word of one pose-offset longword
$48222 + 4*i       low word of the same longword
$4C224 + 4*i       separate fighter-data word
```

The first two operations are independent `SUB.W` instructions. A borrow from
the low word is not carried into the high word, so this is not equivalent to
subtracting `$20` from a 32-bit address.

After the loop, the routine:

1. replaces A7 with `$528`;
2. loads `$1234` into A2;
3. points A3 at its own entry;
4. clears ten longwords at `$1C18E..$1C1B5`;
5. jumps to `RetailImageEntry` at `$600`.

The clear loop and final jump lie after the erased range, so execution can
finish. The jump enters cold startup; it is not a 68000 `RESET` instruction.
The following zero-filled bytes at `$1C1C8` are data.

The visible purpose of this operation is unknown. The source preserves the
exact instructions without naming it as a normal restart, protection response
or supported command.

## Editorial rule for residual code

A residual routine should be documented in three parts:

1. what the instructions would do if entered;
2. the exact register and memory contract;
3. the narrow reachability limit: which incoming references are known, and
   which are not.

The listing should not turn absence of a known caller into a proof of
impossibility. It should also not present internal helper calls as evidence of
an ordinary game feature.
