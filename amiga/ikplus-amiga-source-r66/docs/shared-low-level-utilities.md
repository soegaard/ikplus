# Shared low-level utility routines

Several small routines are reused by startup, title presentation, fighting,
bonus objects and scenery. They are easy to misread because their contracts are
mostly expressed through register widths, `DBF`, the X flag and fixed planar
strides rather than through explicit argument records.

This chapter records those contracts without assigning new gameplay meaning to
their callers.

## Conventions used by these helpers

### Raw `DBF` counters

A body-first loop ending in `DBF Dn,label` executes
`unsigned16(Dn.W)+1` times. Common callers therefore pass rows minus one.
The special input `$FFFF` does **not** mean zero iterations: it runs 65,536
iterations before the counter returns to `$FFFF`.

This matters for:

- `PaintPlanarByteRows`;
- `ClearFortyByteRows`;
- `ResidualCopyMaskToFourPlanes`;
- `RestoreSceneryStrip`;
- the internal masked-background row loops.

The sprite wrappers instead accept a positive row count and subtract one before
their `DBF`. A zero row count is therefore outside those wrappers' contract.

### Word-sized saves

`MOVEM.W` restores data registers by sign-extending each saved word. It preserves
the low 16 bits, but not the old upper 16 bits. Two helpers rely on this ordinary
68000 behaviour:

- `ReverseWordBits` preserves `D1.W` and `D2.W`, then returns their full
  registers sign-extended;
- `PaintPlanarByteRows` does the same for `D0` through `D3`.

`MirrorFighterPacketOffset` has a different partial-save effect. It saves only
`D1.W`; its old upper word is replaced by the division quotient.

### Planar row geometry

The prepared picture layout is one 160-byte scanline:

```text
plane 0: 40 bytes
plane 1: 40 bytes
plane 2: 40 bytes
plane 3: 40 bytes
```

A one-bit contact image uses only the 40-byte row. Helpers that combine a display
address with a contact image therefore advance display pointers by 160 bytes and
contact pointers by 40 bytes per row.

## Timing helpers

### `WaitVBlankTicks` at `$773C`

Input `D1.W` is the requested number of observed changes in the low byte of
`MasterVBlankTick`.

- `GameMode=0` returns before waiting.
- A nonzero request waits for that many observed changes.
- A zero request still waits for one change.
- `D1.W` is consumed to zero for a nonzero request.
- `D0.B` and the condition codes are scratch.

The inner poll at `SampleWaitTickByte` does not test `GameMode`. After an
observed change, another outer iteration branches through `WaitVBlankTicks` and
performs the mode test again. There is no timeout. If the byte advances through
a complete wrap between two reads, it can appear unchanged.

### `WaitForRasterRange` at `$775C`

Inputs `D0.W` and `D1.W` are inclusive low and high raster lines. The routine
polls the nine-bit vertical position from `VPOSR` until:

```text
D0.W <= line <= D1.W
```

`D0` and `D1` are unchanged. `D3` and the condition codes are scratch. A
reversed range is not treated as a range that wraps through line zero, and there
is no timeout.

## Copies and clears

### Whole-background copy

`CopyBackgroundToBothScreens` copies 16,000 words, or 32,000 bytes, from
`BackgroundBitmap` to both fixed screen areas:

```text
source:       BackgroundBitmap ($2C5CA)
destination:  $78000
destination:  $70000
```

The returned pointers are:

```text
A0 = $342CA
A1 = $7FD00
A2 = $77D00
D0.W = $FFFF
```

The upper word of `D0` is retained. The routine does not publish either screen
through the drawing/display pointers and does not clear the one-bit contact
images.

### Forty-byte row clear

`ClearFortyByteRows` takes a destination in `A0` and a raw `DBF` counter in
`D7.W`. Each iteration writes ten zero longwords and advances `A0` by 40 bytes.
It returns `D1.L=0` and `D7.W=$FFFF`. No register set is saved and no bounds check
is performed.

### One-bit mask copied to four planes

`ResidualCopyMaskToFourPlanes` reads twenty words from each packed 40-byte mask
row and writes every word to plane offsets 0, 40, 80 and 120. For each row:

```text
A0 += 40
A1 += 160
```

`D7.W` is the raw row counter. `D0.W` and `D6.W` are scratch. The only
established callers are the two residual collision-mask display wrappers.

### Fighter restoration-list clear

`ClearFighterRestorationList` reads `RestoreListBasePtr`, moves to the end of a
360-byte area and performs ten predecrement `MOVEM.L` stores of nine zero
longwords. The area can hold sixty six-byte restoration records and their
terminators.

On return:

```text
A3 = RestoreListBasePtr
D0..D7 = 0
A0 = 0
```

`RestoreListCursor` is not changed. `A1`, `A2` and `A4` through `A6` are
untouched.

### Floor-shadow plane clear

`ClearBackgroundShadowPlane` selects `BackgroundBitmap`.
`ClearDrawingShadowPlane` selects `DrawFramebufferPtr`. Both use
`ClearBitmapShadowPlane`, which clears plane 0 in screen rows 192 through 199:

```text
8 rows * 40 bytes = 320 bytes cleared
120 bytes skipped after each plane-0 row
```

Planes 1 through 3 are unchanged. With input bitmap base `B`, the shared body
returns:

```text
A0 = B + 32000
D0.L = 0
D1.W = $FFFF
```

The old upper word of `D1` is retained.

### Four-byte scenery restore

`RestoreSceneryStrip` takes a full destination address in `D1.L` and a raw
`DBF` counter in `D6.W`. Its source is:

```text
BackgroundBitmap + (D1.L & $7FFE)
```

Each iteration copies one longword in each of the four planes, then advances
source and destination by 160 bytes. `D0-D3`, `D6`, `A0` and `A1` are fully
preserved. The condition codes are not preserved. There is no clipping.

## Bit and offset transformations

### Prepared fighter-packet offsets

A prepared packet offset has the form:

```text
row * 160 + byte-column
```

`ConvertFighterPacketOffset` accepts the stored word offset, clears its upper
half and returns:

```text
row * 160 + floor(row-remainder / 4)
```

For the stored packet columns, this gives:

```text
stored:    0   8  16  24  32
prepared:  0   2   4   6   8
```

`D1-D4` are preserved as longwords.

`MirrorFighterPacketOffset` maps prepared column `c` to `8-c`. Its caller must
provide a zero-extended value in `D0.L`, because its `ANDI.W #$FFFF` does not
clear bits 16 through 31 before `DIVU`. It preserves `D1.W`, but not the old
upper half of `D1`.

### Sixteen-bit reversal

`ReverseWordBits` transfers sixteen bits from `D0.W` through X into a cleared
accumulator and returns the reversed value in `D0.W`. `D0`'s upper word is
unchanged. Because the accumulator starts at zero and all sixteen positions are
filled, the result is independent of the incoming X flag.

`ReverseTitleMaskWord` performs the same logical transformation with an
unrolled sequence. It returns the reversed low word in both `D0` and `D1`; their
upper words are retained. Its caller reverses the order of words as well, which
produces a complete horizontal row reflection.

### Title-mask decimation

`CompressTitleMaskWords` takes adjacent words in `D0.W` and `D1.W`. It selects
source bits 14, 12, ..., 0 from each word:

```text
D0 source samples -> result bits 15..8
D1 source samples -> result bits  7..0
```

This is point sampling. The contract result is only `D0.W`; the rest of `D0`,
`D1` and the condition codes are scratch.

`CaptureHalfSizeFighterMask` applies that rule to alternate rows of the fixed
320 by 80 fighter mask. It writes a normal 160 by 40 mask and a reflected copy,
800 bytes each. `CaptureQuarterSizeFighterMask` repeats the operation on the
normal half-size mask, producing 80 by 20 masks of 200 bytes. Both wrappers
preserve `D0-D7/A0-A6`.

## Address helpers

### Title-puzzle tile address

`GetTitlePuzzleTileAddress` takes a sheet base in `A0` and a tile index in
`D0.W`. For the legal range 0 through 59 it returns:

```text
A0 + 2*(index mod 10) + (160*13)*floor(index/10)
```

The sheet therefore has ten tiles per row; each tile is 16 pixels wide and 13
scanlines high. `D0-D2` are scratch. There is no range check. Word-sized
products and signed word-indexed `LEA` operations make out-of-domain values
unsafe.

### Message-panel column address

`GetMessagePanelColumnAddress` reads `SharedScratchByte1` as an unsigned byte
and returns:

```text
D0.L = column
A0 = DrawFramebufferPtr + $4920 + column
```

No clamp or wrap is applied. Other general registers are unchanged.

## Four-plane byte painter

`PaintPlanarByteRows` paints a one-byte mask into one or more rows. Inputs are:

```text
A0    plane-0 destination byte
D0.B  pixel mask
D4    plane-0 color mask
D5    plane-1 color mask
D6    plane-2 color mask
D7    plane-3 color mask
D3.W  raw DBF row counter
```

For every plane it computes:

```text
new = (old & ~mask) | (mask & colorMask)
```

`A0` advances 160 bytes per row. `D4-D7` are unchanged. `D0-D3` keep their low
words, but their returned full values are sign-extended by `MOVEM.W`.

## Split 8.8 bonus-object arithmetic

Bonus positions and velocities are stored in separate integer-byte and
fraction-byte arrays. The pair behaves as one signed 16-bit 8.8 value, but the
bytes are not adjacent in memory.

### Negation

`NegateBonusVelocityY` and `NegateBonusVelocityX` accept a slot index in
`D1.W`. They complement both bytes, add one to the fractional byte, and use
`ADDX` to carry into the integer byte. This is ordinary two-complement
negation of the combined 16-bit value.

`D1` is unchanged. `D0`, `D3`, `A0` and the condition codes are scratch.

### Halving

`HalveBonusVelocityY` and `HalveBonusVelocityX` first arithmetic-shift the
signed integer byte, then rotate the fraction right through X. The two
instructions together are one arithmetic right shift of the combined 8.8
value. Negative odd values round downward.

`D1` is unchanged. `D0`, `A0` and the condition codes are scratch.

### Full object step

`AdvanceBallFixedPoint` uses `CurrentBonusObjectSlot` to select the parallel
arrays. Its order is:

```text
Y velocity += gravity
Y position += Y velocity
if Y reaches the object's floor:
    reflect integer Y only
    negate/damp velocities according to flags
else if unreflected integer Y >= 104:
    retire the object
X position += X velocity
if integer X < 3 or integer X >= 183:
    retire the object
```

Fractional additions use X to carry into integer bytes. Floor reflection
replaces only the integer Y byte with `2*floor-Y`; the Y fraction is retained.
The floor test occurs before the unreflected Y-retirement test.

The routine may also update bounce counts, sound cooldown/request state and
object flags. `D0-D3`, `A0-A4` and the condition codes are scratch.

## Masked sprite background and contact helpers

### Full masked-background restore

`RestoreSpriteBackgroundAtPixelX` takes pixel X in `D1`.
`RestoreSpriteBackgroundAtCoarseX` takes an unsigned eight-bit X in two-pixel
units. Both wrappers also take:

```text
A0  four-plane artwork used to derive opacity
A1  destination bitmap base
D2  Y coordinate
D6  positive row count
```

The pixel entry uses shift `X&15`. The coarse entry uses `2*(X&7)`. The common
path clips at row 199 and selects fixed left, interior or right edge masks.
Clean pixels come from `BackgroundBitmap` at the same flat display offset.
Pixels outside the artwork opacity remain unchanged.

Both wrappers preserve `D0-D7/A0-A6` completely. A zero row count is outside
the contract because the common body subtracts one before `DBF`.

`RestoreMaskedBackgroundRows` is the internal body. It ORs all four artwork
planes to form opacity `M`, aligns and clips it, and applies to each plane:

```text
new = (old & ~M) | (background & M)
```

`A0`, `A1` and `A2` advance by 160 bytes per row. The public wrappers provide
the register preservation; the internal body does not.

### Two one-bit contact images

`IntersectCollisionBitplanes` derives one opacity mask from four artwork
planes and intersects the aligned bits with two published 320 by 200 one-bit
images:

```text
D0 result: fighter-image overlap bits
D1 result: secondary-image overlap bits
```

The results are OR accumulators, not pixel counts. Zero means no tested overlap.
The normal entry accepts nine-bit pixel X. The alternate coarse-X entry accepts
an unsigned eight-bit coordinate in two-pixel units; no caller to that alternate
entry is established.

Inputs include `A0` artwork, `A1` display address, `D2` eight-bit Y and a
positive row count in `D6`. `A5=0` selects fixed edge masks. A nonzero `A5`
selects the scenery stencil and also supplies its per-row increment. `D2-D7`
and `A0-A6` are preserved; `D0`, `D1` and the condition codes are outputs or
scratch.

### One-word silhouette clear

`ClearSpriteSilhouette` reads one source word per 160-byte artwork row, aligns
and clips it, then ANDs the inverse mask into all four display planes. It clears
the selected pixels to palette index zero. It does not restore background and
does not update contact images.

Inputs are `A0` source rows, `A1` destination base, pixel X in `D1`, 12-bit Y in
`D2` and a positive row count in `D6`. `D0-D7/A0-A2` are scratch; `A3-A6` are
unchanged.

### OR-only background helpers

`OrBackgroundThroughSpriteMask` uses the same one-word mask layout but reduces Y
to eight bits. For every plane it performs:

```text
old | (BackgroundBitmap & alignedMask)
```

It does not clear destination bits and is therefore not equivalent to the full
masked-background restore. No direct caller to this standalone entry is
established.

`OrBackgroundAndTestSpriteContacts` duplicates that OR operation while also
intersecting the aligned word with the fighter and secondary one-bit images.
It returns those overlap accumulators in `D3` and `D4`. Full rejection clears
both. `D2` contains the combined result only after a completed loop, not on
every exit path.

Both OR-only entries leave `A5` and `A6` unchanged; their lower register sets
are scratch as documented at the source entries.

## Evidence boundary

These contracts come from static instruction, caller and data-layout analysis.
This pass does not add emulator captures or reinterpret the preserved runtime
experiments. The source edition identifies the separate full evidence archive
in `docs/evidence-baseline.json`.
