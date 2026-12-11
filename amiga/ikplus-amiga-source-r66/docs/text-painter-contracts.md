# HUD glyphs, scene text, panel fill and restoration (R10)

R17's [font layout and atlas](font-layout.md) displays all 112 stored glyphs
and formats the 640-byte HUD font/color-mask span at its actual record widths.
It preserves the painter contracts below and keeps diagnostic colors separate
from the live palette.

The HUD and scene-message paths share a four-plane color-mask table, but they
have different pixel operations. **The HUD painter replaces every pixel of an
8 × 8 cell in both fixed framebuffers. The scene painter changes only set font
bits in the current drawing buffer.** A blank HUD glyph clears its cell to
palette index zero; a blank scene glyph leaves the picture intact and advances
the text position. The panel beneath scene text is a separately filled,
21-scanline shape. Its cleanup copies a fixed, full-width background band.

This guide checks seven complete code entries, **648 bytes**, against the
saved retail image at load origin `$0600`, length 362,496 bytes, SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.
Addresses below are runtime addresses; ranges end exclusively. Opcode blocks,
exact table/font bytes, call sites and finite-model results are in
[text-painter-contracts.json](text-painter-contracts.json). The additional
internal labels and banners are in
[text-painter-contracts.cnf](../disassembly/annotations/text-painter-contracts.cnf).
They add no `CODE` ranges and do not change the executable bytes.

The [R7 text catalog](text-scripts.md) remains the authority for scripts,
language selection, literal character meanings, substitutions and the
48-glyph five-row font. [R8 high-score contracts](highscore-contracts.md)
describe numeric formatting and initials; [R8 sprite contracts](sprite-contracts.md)
describe the separate masked sprite used for the panel's tapered pointer.
This chapter focuses on the address, register-width, pixel and restoration
contracts underneath those consumers. It reports static derivations, with no
game execution, live display capture or live RGB identification.

## Entry boundaries and work performed

| Entry | Code range | Bytes | Operation |
| --- | --- | ---: | --- |
| `DrawHudGlyphBothBuffers` | `$7C32..$7CC6` | 148 | Eight font rows, whole-byte replacement in each of two buffers |
| `DrawSceneMessageCharacter` | `$8C2A..$8CA8` | 126 | Five source rows, optional row duplication, current-buffer masked paint |
| `DrawSceneMessagePanel` | `$8CA8..$8D5E` | 182 | Fill backing columns, then call the pointer-sprite painter |
| `GetMessagePanelColumnAddress` | `$8D5E..$8D72` | 20 | Compute one panel column's top address |
| `PaintPlanarByteRows` | `$8D72..$8DC8` | 86 | Masked four-plane byte composition for a counted run of rows |
| `RestoreCurrentSceneMessageBand` | `$8DC8..$8DD0` | 8 | Call the background-copy entry, then return |
| `RestoreSceneMessageBackground` | `$8DD0..$8E1E` | 78 | Copy 3,360 prepared-background bytes into one buffer |

The six bytes `$7CC6..$7CCC` are filled/empty pip colors, **not part of the
HUD routine**. The 128 bytes beginning at `$8E1E` are the shared color-mask
table, followed immediately by the eight-row font. The checker verifies
contiguous opcode coverage up to each listed boundary.

## Shared representation: byte columns and color bits

Within a normal display scanline, one plane occupies 40 bytes. The four
plane-byte addresses for a particular horizontal byte column are `A0+0`,
`A0+40`, `A0+80` and `A0+120`; the next scanline begins 160 bytes later.
Each font row is one byte, with bit 7 representing its leftmost pixel.
Consequently the ordinary text paths position eight-pixel cells on byte
boundaries. There is no horizontal pixel shifter in these routines.

`PlanarTextColorMasks` occupies `$8E1E..$8E9E`. Each of its 16 records
contains four big-endian words, eight bytes total. For palette index `c`,
word `p` is `$FFFF` when bit `p` of `c` is set, and `$0000` otherwise.
For example:

| Palette index | Plane 0 | Plane 1 | Plane 2 | Plane 3 |
| ---: | --- | --- | --- | --- |
| 0 | `$0000` | `$0000` | `$0000` | `$0000` |
| 1 | `$FFFF` | `$0000` | `$0000` | `$0000` |
| 4 | `$0000` | `$0000` | `$FFFF` | `$0000` |
| 5 | `$FFFF` | `$0000` | `$FFFF` | `$0000` |
| 15 | `$FFFF` | `$FFFF` | `$FFFF` | `$FFFF` |

The consumers mask their color byte to four bits and multiply by eight.
`MOVEM.W` loads the selected words into D4–D7 as full longwords: zero or
`$FFFFFFFF`. The mask table chooses **palette indices**; it does not encode
RGB values. Live colors are selected by the palette/Copper state elsewhere.
All sixteen table records are checked against the four index bits, rather
than inferred from a handful of representative colors.

## HUD painter: replacement, fixed buffers and ten-bit cells

### Inputs and address arithmetic

`DrawHudGlyphBothBuffers` accepts a glyph number in D0.W, a cell number in
D1.W and a color byte in `HudTextColor` at `$92D`. It normalizes the first
two with `$3F` and `$3FF`, respectively. For normalized cell `c`:

```text
character_row = c // 40
byte_column   = c % 40
start_offset  = character_row * 1280 + byte_column
```

Eight display scanlines make one character row: `8 * 160 = 1280` bytes.
The implementation clears D2.L, divides the cell by 40, extracts the
remainder using `SWAP`, and multiplies the quotient by `$500`. It adds the
result using `ADDA.W`, which sign-extends a word. For this particular masked
domain the start offsets are only 0–32,023, so none is negative.

The destinations are always `$78000+start_offset` and
`$70000+start_offset`. The routine does not read `DrawFramebufferPtr` or
`DisplayFramebufferPtr`. It writes both fixed allocations directly.

| D1.W supplied | Masked cell | First scanline | Byte column | Start offset |
| --- | ---: | ---: | ---: | --- |
| `$0000` | 0 | 0 | 0 | `$0000` |
| `$0027` | 39 | 0 | 39 | `$0027` |
| `$0028` | 40 | 8 | 0 | `$0500` |
| `$03E7` | 999 | 192 | 39 | `$7827` |
| `$03E8` | 1000 | 200 | 0 | `$7D00` |
| `$03FF` | 1023 | 200 | 23 | `$7D17` |
| `$0400` | 0 | 0 | 0 | `$0000` |

The ten-bit mask is not a 200-scanline clipping rule. Cells 1000–1023
still paint all eight rows, nominally scanlines 200–207. Across all 1,024
normalized cells, the addressed plane bytes have offsets from 0 through
33,263. This is the helper's local arithmetic, not evidence that an ordinary
HUD caller selects those final 24 cells.

### Font and write operation

`Font8x8Rows` contains exactly 512 bytes at `$8E9E..$909E`: 64 records
of eight consecutive row bytes. The source address is
`$8E9E + 8*(D0.W & $3F)`. All possible masked indices fit that allocation.
The new manifest records the row address and eight bytes of every numeric
ID; it does not assign speculative names to unused symbols.

For each source row and each plane, the routine writes:

```text
new_plane_byte = source_row & selected_plane_mask
```

It does not read the old destination. A source one bit becomes the requested
palette index; a source zero bit becomes index zero in both buffers. Thus a
blank glyph is an eraser for this entire cell, and two previously different
buffer cells become identical. Every glyph causes 32 byte stores per buffer:
eight rows times four planes, or 64 stores across both buffers. No
restoration-list record or collision-mask write is made.

R8 already identifies `$0A` as the HUD formatter's chosen blank. Its eight
stored rows are zero. Other all-zero numeric records exist; the checker
lists them without assuming that every such slot is a separately intended
space character.

The entry saves and restores D0–D7/A0–A3 as longwords. A4–A6 are untouched,
so all fifteen ordinary data/address registers survive. In particular, D1
does **not** advance. A wrapper that prints another character must advance
the cell itself, as the residual hexadecimal-formatting helpers do.
Condition codes are not a preserved result contract.

## Scene glyph painter: masked pixels and precise input widths

### The byte subtraction is not a complete index normalization

At `$8C2A`, the routine subtracts `$30` from **D0.B** and stores that
result in `SceneMessageGlyph` at `$887`. Only then does it save D0–D2.L.
The subsequent `MULU #5,D0` consumes the entire low word, and the final
indexed `LEA` uses the signed low word of the product. In exact notation:

```text
glyph_word = (entry_D0.W & $FF00) | ((entry_D0.B - $30) & $FF)
font_displacement = signed16((5 * glyph_word) & $FFFF)
source = Font8x5Rows + font_displacement
```

For the intended encoded range with D0 bits 8–15 clear, this selects five
bytes at a time from the R7 font. There is no local `$3F` mask and no check
against its 48-record length. With input D0.W=`$0141`, for example, the
displacement is `$0555`, not the `$0055` expected for an ordinary `$41`.
That example demonstrates the width dependency; it is not a claimed game
execution path.

The line lookup has a corresponding dependency. `MOVE.B SceneMessageLine,D1`
and `ASL.B #2,D1` alter only the low byte. The address uses signed D1.W:

```text
line_displacement = signed16((entry_D1.W & $FF00)
                            | ((SceneMessageLine << 2) & $FF))
line_base = long[SceneMessageLineOffsets + line_displacement]
destination = DrawFramebufferPtr + line_base + (SceneMessageColumn & $3F)
```

The interpreter clears D0.W and D1.W at entry, clears D0.W again before
ordinary script-byte reads, and maintains byte-sized loop values. Those
callers establish the expected clear bits 8–15. The painter itself does not
establish them. The high half of either longword is not an input to these
word indexes.

`SceneMessageLineOffsets` has four longwords:

| Line | Byte offset | First scanline | Five output rows | Ten output rows |
| ---: | --- | ---: | --- | --- |
| 0 | `$4A60` | 119 | 119–123 | 119–128 |
| 1 | `$4E20` | 125 | 125–129 | 125–134 |
| 2 | `$51E0` | 131 | 131–135 | 131–140 |
| 3 | `$4CE0` | 123 | 123–127 | 123–132 |

The routine checks neither the line number nor the resulting table address.
With a clear index high byte, a line byte of 64 wraps the byte shift to zero;
it is not rejected. The destination column is explicitly zero-extended and
masked to six bits, giving 0–63. That mask also does not clip to the
40-byte plane span: columns 40–63 are still flat offsets into the
interleaved display storage.

These facts also limit restoration claims. For example, the hypothetical
combination line 2 plus a stable double-height flag reaches row 140,
beyond the fixed restore band's last row 137. The R7 leading-height-token
path selects line 3, whose doubled range fits the band. This guide does not
infer that every locally calculable line/height combination occurs.

### Row duplication and transparency

The color is sampled once per glyph from `SceneMessageTextColor` at `$92C`.
The source-row index is then cleared. For each of five source bytes, the
routine calls `PaintPlanarByteRows` with D3=0, so one output row is painted.
After that call it reads `SceneMessageDoubleHeight` at `$884`. A nonzero
byte causes a second call with the same source byte and the already
advanced destination.

A stable zero flag yields five rows; a stable nonzero flag yields ten.
The flag is read separately five times, so the exact local count is five
plus the number of nonzero samples. The finite model checks all 32 possible
sample patterns without claiming that a particular asynchronous change
occurs in the game.

The row helper preserves pixels outside the source byte. A five-row blank
therefore performs byte reads/writes and advances A0, but does not erase
existing pixels. After all five source bytes, `SceneMessageColumn`
increments once as a byte, including for a blank; `$FF` wraps to zero.

The scene interpreter's `$30..$5E` literal gate is a separate rule. The
font's final `$5F` record exists, as cataloged in R7, but that particular
stream gate excludes it. Nothing in this painter adds a second such gate.

### Register results

| Register/state | Result of `DrawSceneMessageCharacter` |
| --- | --- |
| D0.L | Original longword with only its low byte changed by the wrapped `$30` subtraction |
| D1.L, D2.L | Restored exactly |
| D3.L | Zero |
| D4–D7.L | Four selected color words, sign-extended to zero or `$FFFFFFFF` |
| A0 | Destination immediately after the last output row |
| A1 | Start of the selected five-byte font record; row reads are indexed |
| A2 | `PlanarTextColorMasks`, `$8E1E` |
| A3–A6.L | Untouched |
| `$887` | Subtracted glyph byte |
| `$886` | Original column plus one, modulo 256 |

The original short banner's phrase that other address registers are
scratch is too broad: A3–A6 are not touched by this path. The D0 return is
also the saved **post-subtraction** value, not the originally encoded byte.

## The planar row helper and its word-sized return

`PaintPlanarByteRows` takes A0 as the first plane-zero byte, D0.B as an
opacity byte and D4–D7 as the four plane selectors. For each plane its
mixed word/byte operations reduce exactly to:

```text
result = (old_byte & (~opacity & $FF)) | (opacity & plane_mask_byte)
```

Only the final low byte is stored. High bits temporarily present in the
word operations do not enter adjacent pixels. With the stored zero/all-one
plane selectors, opaque pixels become the selected palette index and
unselected pixels retain their previous four-plane value. D0.B=0 still
performs the memory accesses and advances A0; it does not take an early
return. The helper applies no X/Y clipping and records no restoration
entry.

The loop executes its body before `DBF`. Its count is the **unsigned**
incoming D3.W plus one:

| D3.W | Rows | A0 advancement |
| --- | ---: | ---: |
| `$0000` | 1 | 160 bytes |
| `$0004` | 5 | 800 bytes |
| `$0012` | 19 | 3,040 bytes |
| `$0014` | 21 | 3,360 bytes |
| `$7FFF` | 32,768 | 5,242,880 bytes |
| `$FFFF` | 65,536 | 10,485,760 bytes |

These large counts describe the local loop; the reviewed scene/panel
callers supply only 0, 18 or 20.

The entry/exit pair is `MOVEM.W D0-D3,-(A7)` and
`MOVEM.W (A7)+,D0-D3`. **Only the original low words are preserved.**
On restoration each word is sign-extended into the whole destination
register. The Motorola [M68000 Family Programmer's Reference Manual](https://www.nxp.com/docs/en/reference-manual/M68000PRM.pdf),
MOVEM, printed page 4-128, specifies this behavior for both data and
address registers.

| Incoming longword | Word saved | Returned longword |
| --- | --- | --- |
| `$12340001` | `$0001` | `$00000001` |
| `$ABCD7FFF` | `$7FFF` | `$00007FFF` |
| `$56788000` | `$8000` | `$FFFF8000` |
| `$1234FFFF` | `$FFFF` | `$FFFFFFFF` |

D4–D7 and A1–A6 remain untouched; A0 advances by `160 * rows`, with
normal 32-bit address arithmetic. The larger scene-glyph wrapper separately
saves D0–D2 as **longwords**, so its external contract restores those full
values despite this nested helper's narrower save.

## Panel fill: side masks, byte wrapping and the pointer tail

### Width gate and geometry

The panel entry reads `SceneMessageWidth`, subtracts two as a byte, then
returns if the result is zero or negative as a signed byte. The accepted
original width bytes are therefore **3–129 inclusive**. Testing the
original width for signed positivity would give a different result.

R7's 40 active width entries in each language contain values 13–19. The
caller at `$7E90` adds two, giving ordinary table-derived panel widths
15–21. The broader local accepted range does not imply that widths as
large as 129 are used by those tables.

For an accepted width, `$652` holds `width-2` and `$653` starts at
`SceneMessageLeftColumn`. Each column begins at display scanline 117.

| Column role | First row mask | Middle 19 rows | Last row mask | Height |
| --- | --- | --- | --- | ---: |
| Left edge | `$01` | `$03` | `$01` | 21 |
| Each of `width-2` interior columns | `$FF` | `$FF` | `$FF` | 21 |
| Right edge | `$80` | `$C0` | `$80` | 21 |

This paints a solid interior, not just an outline. The left edge occupies
the last one or two bits of its byte; the right edge occupies the first
one or two bits. The other edge-byte bits retain the earlier image.
For a nonwrapping column placement, the top/bottom rows span
`8*(width-2)+2` contiguous pixels; the middle rows span two more pixels.
All occupy scanlines 117–137.

`UpdateSceneMessage` sets the panel color to palette index 4 before calling
it, then calls the text interpreter, which selects message/name colors.
The backing therefore establishes the color behind zero glyph bits while
the later glyph pass replaces only their set bits.

### Address helper and shared scratch bytes

`GetMessagePanelColumnAddress` clears D0.L before loading `$653`, so its
exact results are:

```text
D0.L = zeroextend8(byte[$653])
A0   = DrawFramebufferPtr + $4920 + D0.L
```

Every other ordinary register is untouched. Unlike the scene glyph's
column calculation, this helper has no `$3F` mask. It does not clamp to
0–39 either. It rereads `DrawFramebufferPtr` on every call, so each panel
column samples the pointer separately. The scene-glyph entry samples it
once for the glyph; the restoration body samples it once for the band.
The panel increments `$653` as a byte before each interior
column and before the right edge. For example, accepted width 3 and left
byte `$FF` produce the byte-column sequence `255, 0, 1`. The checker
tests all 65,536 width/left-byte combinations, including rejected widths,
without interpreting out-of-plane addresses as clipped screen positions.

At the end of an accepted fill, `$652` is zero and `$653` is
`(initial_left+width-1)&$FF`. For a rejected width neither scratch byte is
changed. They are shared scratch storage, not newly inferred persistent
panel fields.

### The pointer call changes the accepted-path register results

After the right edge, `$8D58` calls `DrawSceneMessagePointer` at `$7F18`.
That helper draws the separate seven-row graphic at `$22E7E`, starting
at scanline 138 and coarse X `4*MessageSpeakerColumn+19`. Its
`BlitMaskedObject` wrapper preserves the registers **as supplied to it**;
the pointer helper itself has already replaced several of them. Its
restoration-record behavior remains governed by the shared sprite
contract, independently of these byte-paint loops.

The two panel return paths consequently have different register contracts:

| Return path | Register behavior |
| --- | --- |
| Rejected width | Only D0.B changes to `(width-2)&$FF`; other ordinary registers are retained |
| Accepted width, full path | A2/A3/A4/A6 are untouched; D0.L=1, D3.L=0, A0=`$22E7E`, A1 is the drawing pointer sampled by the pointer tail, A5.L=0 |
| Accepted D1/D2 | Upper words are the sign extensions produced from their entry low words; D1.W=`4*speaker_column+19`, D2.W=`$008A` |
| Accepted D4/D5/D7 | Sign-extended panel color words for planes 0, 1 and 3 |
| Accepted D6 | Upper word from the sign-extended plane-2 color mask; low word replaced with 7 |

These results follow the complete pointer helper plus its register-preserving
sprite wrapper. There is no single returned Boolean or condition-code
meaning shared by the panel's rejected and accepted paths.

## Fixed-band restoration and prepared artwork

`RestoreSceneMessageBackground` ignores panel width, text columns and
glyph opacity. It copies the complete 21-row band:

| Quantity | Exact value |
| --- | --- |
| First/last scanlines | 117 / 137 |
| Destination | `DrawFramebufferPtr + $4920` |
| Destination end, exclusive | `DrawFramebufferPtr + $5640` |
| Source | `BackgroundBitmap + $4920 = $30EEA` |
| Source end, exclusive | `$31C0A` |
| Total copied bytes | `21 * 160 = 3,360` |
| Transfer structure | Four 40-byte blocks per row, 84 blocks total |

Each source load uses D0–D6/A0–A2: ten longwords, exactly 40 bytes. Four
loads/stores fill plane spans 0, 40, 80 and 120. A5 advances through the
source by postincrement; A6 advances by 160 after each output row. The
loop starts with D7.W=20, so the body-first `DBF` executes 21 times.

The source allocation is **prepared in place at startup**. The stored
background has twenty groups of four words per scanline; the converter
at `$1BF8` distributes each group's four words into the four 40-byte
plane spans. Reading the raw reference slice as if it were already in
runtime plane order would be incorrect. The new analyzer derives this
conversion for the 21 relevant rows, then models the 84 block copies and
compares the entire result with the prepared band. It records separate
SHA-256 values for stored and prepared source bytes. The real routine
reads current RAM at those source addresses; this static derivation does
not claim to capture a running machine's memory.

The body preserves D0–D7/A0–A6 as full longwords. It does not preserve all
condition codes: `MOVE.W #20,D7` clears N/Z/V/C, and the remaining
MOVEM/LEA/DBF instructions leave them so; X is retained. The `$8DC8`
call/return wrapper has the same ordinary-register and flag contract.

The separate wrapper at `$82FA` saves `DrawFramebufferPtr`, substitutes
`$78000` and copies the band, substitutes `$70000` and copies again,
then restores the original pointer. It finally calls the masked restoration
helper for the tapered pointer below the band. Its pointer helper has
additional argument-register effects; the body's all-register preservation
must not be applied indiscriminately to that larger wrapper.

No six-byte strip-restoration entries are consumed by the fixed band copy,
and it does not reset `RestoreListCursor`. That mechanism is distinct
from the restoration records audited in R8.

## Reproducible checks and limits

Run the extractor with the verified unpacked image:

```sh
python tools/analyze-text-painter-contracts.py --image /path/to/reference.bin
python tools/analyze-text-painter-contracts.py --image /path/to/reference.bin --check
```

The first command writes only `docs/text-painter-contracts.json`.
`--check` recomputes the complete manifest and compares it without writing.
The input size and full-image hash are required before any address reads.
Twenty-seven exact opcode blocks cover all seven entries and the limited
supporting callers/preparation paths. Thirty-five decoded direct JSR sites
are checked against their original instruction bytes; this inventory makes
no claim about possible references inside opaque data.

The bounded models check:

- All 131,072 old-byte/opacity/zero-or-one-selector combinations against
  an independent per-pixel compositor.
- Every stored HUD row in all 16 colors: 8,192 row/color cases; every
  R7 scene-font row in all colors over nonuniform prior plane bytes:
  3,840 row/color cases.
- All 65,536 input cell words and all 32,768 distinct plane-byte addresses
  reached by the 1,024 normalized HUD cells in one buffer.
- All 65,536 D0.W values for the scene font displacement and all 65,536
  index-high-byte/line-byte combinations for the byte-shift line address.
- All 32 five-sample height-flag patterns, all 65,536 panel width/left-byte
  combinations and each of the 21 raster rows for every accepted width.
- Boundary `DBF` counts, examples exposing word-save sign extension,
  the 3,360-byte prepared-background copy and unchanged sentinels on
  both sides of its destination.

These models verify the described arithmetic and memory operations. They
do not run the original instructions, simulate interrupts, establish
invalid caller states as reachable, or attach RGB colors to palette indices.
The most consequential distinctions are preserved in the source comments:
HUD replacement versus scene masking; byte normalization versus actual
display clipping; source rows versus output rows; and word preservation
versus preservation of an entire 32-bit register.
