# Shared CPU sprite painting, masks and restoration records

R18's [planar-operand guide](planar-operands.md) gives the established plane,
scanline, collision-mask and scenery-stencil strides distinct names in
selected instructions. The geometry and clipping contracts below are retained.

R8 follows the shared routines at `$1BAFE..$1C18E` from their callers through
coordinate conversion, pixel operations, optional collision-mask writes and
background restoration. It names internal stages and existing pointer data;
**it adds no code ranges and changes no executable bytes**.

The maintained annotations are [sprite-contracts.cnf](../disassembly/annotations/sprite-contracts.cnf).
The exact opcode anchors, pointer values, direct-call inventory and bounded
arithmetic checks are in [sprite-contracts.json](sprite-contracts.json),
reproduced by [analyze-sprite-contracts.py](../tools/analyze-sprite-contracts.py).
All addresses below refer to [the assembly listing](../source/ikplus.asm),
loaded at `$600`. The reference is the locally rebuilt R2 image whose
362,496 bytes match the recorded unpacked retail SHA-256.

## What the player sees

The same small-object painter serves HUD pieces, message decorations,
floating awards, the shield, balls, bomb graphics and several scenery
visitors. It aligns a word-wide source column to pixel positions and
preserves the destination wherever the source color is zero. Different
callers choose whether to remember the old drawing area, contribute a
contact silhouette, or pass behind a scenery stencil.

Erasing an object is a separate operation. Some callers restore only its
opaque footprint; others leave a six-byte record that later restores a
full four-byte strip in each display plane. Those two erasure mechanisms
have different row-count and register contracts. The record reader normally
restores one more row than the recorded positive drawing height. This is
what the instructions do; the audit does not assign a purpose to the extra
row or claim a newly observed visual effect.

The reviewed routines perform ordinary CPU reads, rotates, logical
operations and stores. They do not program the Amiga hardware Blitter.
Established names such as `BlitMaskedObject` and `ApplyBlitterXCorrection`
remain for source continuity; their spelling is not hardware-use evidence.
This finding is scoped to the reviewed routines.

## How the data is represented

The shared painter reads runtime artwork in four scanline planes. For one
16-pixel source column, the four words are at `A0+0`, `A0+40`, `A0+80` and
`A0+120`. The next row starts 160 bytes later. Each destination plane is
modified through a longword, allowing a rotated 16-pixel word to span two
neighboring word positions. The runtime layout follows the startup word
rearrangement described in [shared-runtime.md](shared-runtime.md).

Collision silhouettes use a different layout: one 320-pixel plane, forty
bytes per row. The four physical images begin at `$66E20`, `$68E20`,
`$6AE20` and `$6CE20`. Read and write pointers select members of these
pairs; they are not embedded in the sprite artwork.

Restoration records contain an absolute destination longword followed by
one row/control word. Their two bases are `$1C1DC` and `$1C5DC`. These
records describe screen strips, not sprite IDs or saved copies of pixels.
The clean pixels come from `BackgroundBitmap` at `$2C5CA` when the records
are consumed.

## Public entries and inputs

| Entry | X input | Source interpretation | Result and preservation |
| --- | --- | --- | --- |
| `$1BAFE`, `DrawBonusSpriteAndShield` | Pixel X, masked to nine bits | Four source-plane words per row | Paints; preserves D0–D7/A0–A6 |
| `$1BB12`, `BlitMaskedObject` | Coarse X, masked to eight bits; one unit is two pixels | Same four-plane source | Same paint operation and preservation |
| `$1BCA8`, `RestoreSpriteBackgroundAtPixelX` | Pixel X | OR of four source-plane words defines opacity | Masked background copy; preserves D0–D7/A0–A6 |
| `$1BCBC`, `RestoreSpriteBackgroundAtCoarseX` | Coarse X | Same four-plane opacity | Same restoration and preservation |
| `$1BEF0`, `ClearSpriteSilhouette` | Pixel X | Only the word at A0 for each row | Clears selected pixels; working registers are scratch |
| `$1BFA8`, `OrBackgroundThroughSpriteMask` | Pixel X | Only the word at A0 for each row | ORs selected background bits; working registers are scratch |
| `$1C076`, `OrBackgroundAndTestSpriteContacts` | Pixel X | Only the word at A0 for each row | Same OR operation; separate contacts in D3/D4 |

For these entries, A0 supplies the source column or mask, A1 the framebuffer
base, D1 the stated X coordinate, D2 Y and D6 the **number of rows**. The
two painting entries also use D0.W to request a restoration record and A5
to select fixed clipping or a stencil. The masked background entries and
the three raw single-word mask entries ignore A5.

The preservation at the two painting and two masked-restoration entries
includes the original A1 and D6. An adjusted destination is therefore not
returned in A1. Successful drawing publishes it through
`LastSpriteDrawAddress` at `$18934`; rejected coordinates clear that
longword. An accepted source whose pixels all happen to be transparent
still publishes the calculated address. Condition codes are not saved.

The separate collision-only entries at `$1BDBA/$1BDCE` preserve the R7
contract: D0/D1 return fighter and secondary-mask overlap bits; the other
ordinary registers are preserved. The ball caller supplies eleven rows,
and `$1BE00` subtracts one before the loop. See
[collision-contracts.md](collision-contracts.md); no twelve-row claim is
reintroduced here.

## Coordinate normalization and fixed clipping

Let `x` be normalized pixel X. For the pixel entry it is `D1 & 511`; for
the coarse entry it is `2 * (D1 & 255)`. The common address calculation is:

```text
rotation = x & 15
column_bytes = 2 * floor(x / 16) - 4
destination = framebuffer + 160 * normalized_y + column_bytes
```

The four-byte subtraction corresponds to a 32-pixel displacement. With
ordinary first-plane coordinates, a source pixel at horizontal offset `p`
appears at `x - 32 + p`. This describes the routine's coordinate system;
callers already include their own origins.

With A5 equal to zero, the fixed path selects these masks:

| Normalized pixel X | Longword clip mask | Result |
| --- | --- | --- |
| 0–15 | No row loop | Reject |
| 16–31 | `$0000FFFF` | Keep the part entering the left edge |
| 32–335 | `$FFFFFFFF` | Keep all aligned source bits |
| 336–351 | `$FFFF0000` | Keep the part before the right edge |
| 352–511 | No row loop | Reject |

These are masks on changed pixel bits, not limits on memory accesses. In
the left bucket the adjusted column is −2 bytes, and the longword begins
before the nominal plane row. In the right bucket the longword begins at
byte 38 and crosses the forty-byte plane boundary. The masked-out half is
preserved by the compositing operation, but the longword is still read
and written.

### Y and the actual row count

The helpers do not all normalize Y in the same way:

| Entries | Y normalization |
| --- | --- |
| Main painting, masked background restoration, single-word silhouette clear | `D2 & $FFF` |
| Single-word background OR, background OR/contact test, collision-only test | `D2 & $FF` |

After normalization, Y at least 200 is rejected. For input heights **1
through 200**, an accepted call processes `min(height, 200-Y)` rows. The
code compares the word-sized `Y+height` with 201, clips when necessary,
then subtracts one before a body-first `DBF` loop. The independent model
checks both Y masks across all twelve-bit Y values and those 200 heights.

That compact formula must not be extended to arbitrary word values.
The sum and comparison retain 16-bit arithmetic and a signed branch.
Zero height has no explicit rejection: subtracting one produces `$FFFF`,
and an otherwise accepted body-first loop executes 65,536 times. This is
a static counter consequence, not evidence that a normal caller supplies
zero height. A wrapper preserves the caller's original height even though
its internal copy is clipped and consumed.

### Nonzero A5 selects a different path

At `$1BB62`, `CMPA.W #0,A5` compares the full A5 register with a
sign-extended zero. A nonzero A5 bypasses the fixed horizontal rejects
and fixed masks. Instead, the painter sets:

```text
stencil_pointer = $1A324
                + signed16(40*(normalized_y-16) + ((coarse_x & $F8)>>2))
```

Each row reads a longword mask and advances this pointer by A5. The
demonstrated scenery callers use A5=40. There is no local `Y>=16` guard
and no fixed-edge fallback after entering this branch; callers are
responsible for the stencil coordinates they supply.

The base really is **`$1A324`**. Its first four file bytes, `$9BCC4E75`,
overlap the tail of an existing `CLR.L` instruction and the following
`RTS`. The established source normalization keeps the true alias and its
references. This audit preserves that code/data overlap rather than
moving the stencil to the next convenient data line.

## Four-plane composition and masked background copy

For each plane word `P`, the compositor at `$1BC26` computes:

```text
aligned_plane = ROR32(P << 16, rotation) & current_clip
opacity = aligned_plane_0 | aligned_plane_1
        | aligned_plane_2 | aligned_plane_3
new_destination_plane = (old_destination_plane & ~opacity) | aligned_plane
```

The OR of the four aligned planes is the source silhouette. Thus color
zero is transparent, while any nonzero source color replaces all four
destination bits at that pixel. No separate stored transparency plane is
read by this painter.

If internal A6 is nonzero, the same opacity is ORed into the secondary
one-bit write image. A6 advances forty bytes per row. A0 and A1 advance
160 bytes, while A4 advances by A5. An A5 of zero keeps reading the same
fixed clip mask.

`RestoreMaskedBackgroundRows` at `$1BD5C` first ORs the four unaligned
source words. It rotates that low-word value, uses a swapped fixed clip
mask, then swaps the result. This is algebraically equivalent to the
high-word-first alignment above. The verified mask `M` selects a true
background copy in every plane:

```text
destination = (old_destination & ~M) | (background & M)
```

Its background pointer is `$2C5CA + (adjusted_destination & $7FFE)`.
It advances A0/A1/A2 by 160 bytes per row. This helper does not inspect
the collision-mask images or record a restoration entry.

### Internal entry register contracts

The internal loop entries can also be read independently of their public
wrappers. They expect already prepared pointers, masks and a **raw DBF
counter**, so a direct caller cannot pass the public height unchanged.

| Internal entry | Registers changed by that entry | Relevant unchanged registers |
| --- | --- | --- |
| `$1BC26`, `ComposeMaskedPixels` | D0–D6, A0, A1, A4; A6 when capture is active | D7, A2, A3, A5 |
| `$1BC16`, `RecordRestoreEntryAndComposePixels` | Same, plus A3 and the global list cursor | Same except A3 |
| `$1BD5C`, `RestoreMaskedBackgroundRows` | D0, D1, D4, D6, A0–A2 | D2, D3, D5, D7, A3–A6 |

The public MOVEM wrappers account for the preserved registers observed by
callers. For example, `$C318` paints a ball and then stores the preserved
framebuffer base in `BonusObjectPreviousFramebuffers`, not the adjusted
screen address calculated inside the painter.

## Raw one-word mask operations

The raw helpers read only `(A0)` on each row, advancing A0 by 160. They
do not combine the words in the other three source planes. All use fixed
edge masks and ignore A5.

| Entry | Per-plane pixel operation | Registers that can change |
| --- | --- | --- |
| `$1BEF0`, clear | `old & ~M` | D0–D7/A0–A2 |
| `$1BFA8`, OR background | `old | (background & M)` | D0–D7/A0–A2 |
| `$1C076`, OR and contacts | Same OR, plus two mask intersections | D0–D7/A0–A4 |

The clear helper calculates A2 as if preparing a background lookup but
does not use or advance it in its row loop. The OR helpers advance A2
with the background rows. A3–A6 are untouched by clear and OR-only;
contact/OR leaves A5/A6 untouched. Early rejection can return before some
of these preparations, so callers should not infer an adjusted-pointer
result on every path.

The OR operation does not clear existing bits. If an old bit is one,
its background bit is zero and the mask is one, OR-only leaves one;
a masked copy would yield zero. Clearing and then ORing with matching
geometry does implement a masked copy. No decoded direct caller of the
standalone `$1BFA8` entry is identified in the maintained source; its
operation is established from its body, not an invented caller.

At `$1C076`, D3 accumulates the OR of overlap bits from
`FighterCollisionBufferPtr`; D4 does the same for
`ShieldCollisionBufferPtr`. The latter is the secondary image and
represents a kick region in bomb mode. The names of the read pointers
remain unchanged. These results are bit patterns, not contact counts.
Full rejection sets both to zero at `$1C188`. A completed loop also puts
`D3|D4` in D2, but early rejection does not consistently set D2, so D2
is scratch rather than a general Boolean return value.

The bomb-body caller explicitly saves D1/D2/D6/D7/A1 around the raw clear
at `$D0F8` and restores them afterward. This is materially different from
the public shared painter, which saves those registers itself.

## Collision-mask addresses follow a flat display offset

Several reviewed paths reduce a display pointer to a one-plane address:
generic capture at `$1BBD8`, record cleanup at `$AE8A`, the collision-only
test at `$1BE70`, and contact/OR at `$1C10C`. Their common arithmetic is:

```text
o = adjusted_destination & $7FFE
q, r = divmod(o, 160)
mask_offset = 40*q + r
```

It is tempting to replace this with `40*Y + column_bytes`. That is valid
for the usual nonnegative first-plane column, but not for every accepted
fixed-clipping coordinate. The subtraction of four display bytes has
already happened before this division.

| Accepted left-edge case | Exact offset | Simple geometric expression | Difference |
| --- | --- | --- | ---: |
| Pixel X 16–31, Y at least 1 | `40*Y + 118` | `40*Y - 2` | +120 bytes |
| Pixel X 16–31, Y=0 | 8,286 | −2 | +8,288 bytes |

For Y at least 1, the display offset `160*Y-2` has quotient `Y-1` and
remainder 158. Multiplying only the quotient by forty gives the first
row above. At Y=0, masking the preceding address with `$7FFE` produces
32,766 before division. Both fixed framebuffer bases yield these results.

The model checks 134,400 accepted X/Y/framebuffer combinations: 6,368
have the +120 difference, and 32 have the Y=0 difference. These are exact
address-calculation consequences. The audit does not establish which of
those coordinates reach each caller in play, or whether a visible defect
results. The original conversion is retained and documented.

## Mask capture, recording and frame publication

At `$1BBB4`, a successful coordinate path stores the adjusted destination
and initially disables mask capture by setting internal A6 to zero.
It then applies two distinct gates:

| Operation | Condition |
| --- | --- |
| Append a restoration record | `InVBlankService == 0` and incoming `D0.W != 0` |
| Capture secondary silhouette | `InVBlankService == 0` and `SecondaryMaskCaptureEnabled != 0` |

In interrupt context the helper clears internal D0.W and bypasses the
secondary-pointer setup. Outside that gate, the two choices are independent:
recording does not imply capture, and capture does not imply recording.
`SecondaryMaskWritePtr` is the longword at `$96D8`;
`SecondaryMaskCaptureEnabled` is the word at `$96DE`.
The neighboring `$96DC` controls fighter-mask capture.

`PublishFightFrame` toggles `BufferSetOffset` between 0 and 4 and reads
seven pairs of longwords at `$663C..$6673`. R8 represents these fourteen
original pointers symbolically as data:

| Selected byte offset | Drawing buffer | Restoration list | Display buffer | Fighter read | Secondary read | Fighter write | Secondary write |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | `$78000` | `$1C1DC` | `$70000` | `$66E20` | `$6AE20` | `$68E20` | `$6CE20` |
| 4 | `$70000` | `$1C5DC` | `$78000` | `$68E20` | `$6CE20` | `$66E20` | `$6AE20` |

The fields begin at offsets 0, 8, 16, 24, 32, 40 and 48 from the table.
At `$6602`, publication explicitly resets `RestoreListCursor` to the newly
selected base. Initialization can set these fields independently; the
table describes publication, not a permanent invariant throughout startup
and every intermediate update.

## Six-byte restoration-record lifecycle

| Offset | Size | Meaning |
| --- | --- | --- |
| +0 | Four bytes | Absolute adjusted framebuffer destination |
| +4 | Two bytes | Original row/control word |

There are two demonstrated writer families. The generic append at
`$1BC16` receives the painter's decremented loop counter, writes it, adds
one back in memory and advances the global cursor by six. For ordinary
positive heights, it therefore records the actual clipped height. The
fighter append blocks at `$9434/$9534/$963A` instead copy the original
prepared-packet count/control word, preserving high flags. Only afterward
does each fighter painter mask its local count with `$7F` and subtract
one for drawing. Their global cursor is published after the packet stream
terminates.

The [ordinary fighter painter contracts](fighter-painter-contracts.md)
trace those three packet loops and their floor shadows in detail. The
body painters test the **whole count word** for zero before masking;
startup's packet converter tests after masking instead. The retail
packets have clear upper count bits, so these interpretations agree on
the original data. Direct body calls preserve A6 while using D0–D7/A0–A5
as scratch; `DrawSelectedFighter` also calls overlay helpers that can
replace A6. This differs from the broad preservation of the shared sprite
wrappers described above.

Neither append path checks the list's capacity or explicitly writes a
following zero terminator. The normal cleared prefix supplies zero entries
that have not yet been filled.

### Consumption is not the reverse of the drawing counter conversion

`RestoreFighterBackgrounds` starts at `RestoreListBasePtr`. It increments
the record index before comparing with sixty, so it processes at most
**59 records**, indices 0–58. It then reads destination and row word,
stopping if either the destination or the **whole unmasked row word** is
zero.

After those checks it sets `D1 = row_word & $7F` and enters the row body
without subtracting one. The result is `(row_word & $7F)+1` restored
rows. Examples make the distinction clear:

| Stored word | Reader behavior |
| --- | --- |
| `$0000` | Terminates the list before drawing |
| `$0001` | Restores 2 rows |
| `$0005` | Restores 6 rows |
| `$000B` | Restores 12 rows |
| `$0017` | Restores 24 rows |
| `$007F` | Restores 128 rows |
| `$0080` | Nonzero whole word; masks to zero and restores 1 row |
| `$00C8` | Masks 200 to 72 and restores 73 rows |

Thus “one extra row” describes ordinary stored heights 1–127, not every
possible word. The reader has no new bottom-clipping step; it trusts the
record. Each row copies four bytes in each of four planes from the clean
background. When the corresponding capture flag is enabled, it also
clears a four-byte strip of that write-mask image. This operation restores
whole strips and does not recompute sprite opacity.

### Clearing storage and resetting the cursor are different actions

Every exit from the reader calls `ClearFighterRestorationList` at `$AF00`.
The clear starts at `base+360`; ten predecrement MOVEM stores each write
nine zero longwords. It clears exactly **360 bytes**, equivalent to sixty
six-byte slots. A3 finishes at the list base. The routine clobbers
D0–D7/A0/A3 and **does not write `RestoreListCursor`**. Publication at
`$6602` supplies the cursor reset.

The reference contains zeros throughout `$1C1DC..$1CA5B`. The second list
base is 1,024 bytes after the first. Those larger stored zero spans do not
prove a checked allocation of that many records: the observed consumer
cap, clear prefix and unchecked append behavior are the narrower facts.

`RestoreLowerSceneAndResetLists` at `$ADAE` is another distinct operation.
After restoring the lower scene in both buffers, its stores at
`$ADB4/$ADBA/$ADC0/$ADC6` clear only the first longword and following word
of each list. That resets the two list heads, not the entire 360-byte
prefix, larger storage area or append-cursor variable.

## Caller examples and actual row requests

The JSON verifies all decoded direct calls to the reviewed public and
internal entries, plus the two bindings of the high-score border callback.
These examples connect selected input values to demonstrated callers:

| Caller or call site | Inputs relevant here | Row consequence before bottom clipping |
| --- | --- | --- |
| HUD badge calls `$6C60/$6C6C/$6C78/$6C84` | D6=5, D0=0, A5=0 | Five rows in two adjacent columns and both buffers; corrects the earlier six-row wording |
| Message decoration at `$7F3C` | D6=7, D0=1, A5=0 | Paint 7 rows; ordinary saved record restores 8 |
| Floating award at `$927E/$9288` | D6=12, D0=1, A5=0 | Paint 12 rows; ordinary saved record restores 13 |
| Shield at `$B9E2/$B9FA` | D6=23, D0=1, A5=0 | Paint 23-row columns; an ordinary saved record restores 24 |
| Ball at `$C318` | D6=11, D0=0, A5=0 | Paint 11 rows without requesting a restoration record |
| Bomb kick strip at `$C906` | D6=1, D0=1, A5=0 | Paint one row and request a record |
| Fragment contact/clear at `$CEAA/$CF7C` | D6=9 | Raw helper processes nine rows |
| Bomb body clear at `$D0F8` | D6=10 | Raw clear processes ten rows; caller saves working registers |
| Bomb fuse at `$D132` | D6=13, D0=0, A5=0 | Paint thirteen rows |
| High-score border callback at `$A5CC` | D6=3; A6 selected by `$A4F2/$A51C` | Calls pixel restoration or painting for three rows |
| Fish at `$19B58` | D6=14, A5=40 | Fourteen-row stencil path |
| Crawler at `$199BA` | D6=4, A5=40 | Four-row stencil path; its separate cleanup uses a raw DBF count |

This table describes call-site inputs and arithmetic, not a new emulator
session. Other callers and fixed geometry remain in the manifest; naming
a call site does not prove every branch leading to it executes in normal
play.

## Reproduction and scope of validation

```sh
python3 tools/analyze-sprite-contracts.py \
  --image build/reconstructed.bin --source source/ikplus.asm --check
```

The analyzer pins the image size and SHA-256, checks exact opcode and
direct-call bytes, verifies all fourteen pointer values, checks the three
fixed clip masks and the stored zero area, and regenerates the JSON
deterministically. Its independent models cover:

- 8,192 single-pixel rotation/clipping cases, including equivalence of the
  drawing and restoration swap/rotate forms;
- 256 coarse-to-pixel entry equivalences;
- 1,638,400 positive-height/Y clipping cases and the zero-height DBF case;
- 512 four-plane per-pixel composition cases and eight clear/OR truth cases;
- 134,400 display-offset-to-mask calculations, including the left bucket;
- selected restoration word values and 62 list-prefix lengths around the
  fifty-nine-record consumption limit.

These checks are bounded raw-byte and arithmetic checks. They do not
execute the routines on an Amiga, emulate interrupts, time CPU/Copper
interactions, prove all pointer accesses safe, or establish gameplay
reachability for unusual inputs. The eleven-row ball collision contract,
true `$1A324` stencil alias, original extra restoration row and unchecked
append behavior are all preserved.
