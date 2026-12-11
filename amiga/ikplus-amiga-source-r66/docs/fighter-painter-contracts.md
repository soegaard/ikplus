# Ordinary fighter CPU painters: packets, pixels and side effects

The three entries at `$93C8`, `$94C8` and `$95CE` paint the same pose artwork
with three different palette-index mappings. Their shared dispatcher at
`$9376` also selects the subsequent hit-feedback path. This audit makes the
distinction between those two responsibilities explicit and follows each
body packet through its screen writes, optional one-bit mask capture,
restoration record and floor-shadow call.

The reviewed dispatcher occupies `$9376..$93C8`; the three painters occupy
the following 772 bytes, ending at `$96CC`. The pointer and flag block
`$96CC..$96E0` is data. The move setup beginning at `$97B0` belongs to the
separate fighter-control audit. No instructions are newly decoded here,
and none of the original bytes change.

Evidence is the 362,496-byte unpacked retail image loaded at `$600`, with
SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.
[The analyzer](../tools/analyze-fighter-painter-contracts.py) checks exact
instruction bytes and emits [the contract manifest](fighter-painter-contracts.json).
Every address range below has an exclusive end. These are static source
contracts; no play session, emulator trace or live display observation is
claimed.

## What this adds to the earlier graphics documentation

The [pose atlas and its catalog](fighter-pose-atlas.md) already establish
the 96 pose slots, original pixel rasters, prepared and mirrored packet
hashes, and cross-references to 41 normal move streams. The
[fighting-engine guide](fighting-engine.md) introduces the three painter
maps, while the [shared sprite contracts](sprite-contracts.md) establish
the restoration reader and the smaller four-plane sprite helpers.

This pass preserves those artwork identities. It adds the fixed-slot
versus dispatcher-index contract; complete register and early-return
behavior; the precise ordering of count tests, record writes and masking;
the large painters' unclipped flat-address geometry; the capture flag's
sampling point; separate shadow control flow; and consequences of drawing
one opaque body after another. The packet manifest checks the existing
catalog against original bytes rather than replacing its artwork data.

## WHAT THE PLAYER SEES

The fighters share shapes but remain distinguishable through their color
mapping. At a source pixel with value zero, the old four-plane screen
pixel survives. At a nonzero source pixel, the painter replaces the old
color with its own mapped palette index. This allows a later fighter to
cover an earlier fighter where their opaque bodies overlap.

The floor shadow is a separate, single-plane operation after the body.
Hit feedback is later still, and is reached through the dispatcher rather
than through a direct call to a body painter. Message speakers and bomb
explosion figures use direct body calls with temporarily supplied fighter
state; they therefore follow the body's packet and shadow contracts while
bypassing that dispatcher continuation. The precise special-pose
selection paths remain documented in [special poses](special-poses.md).

Collision capture records body opacity. It does not encode which color
won a visible overlap and does not include the floor shadow. Its geometric
union can therefore differ from the set of currently visible body pixels.
This is distinct from the normal fighting engine's pose-anchor collision
tests, described in [collision contracts](collision-contracts.md).

## HOW THE DATA IS REPRESENTED

### Dispatch chooses an entry; the entry chooses fixed state bytes

The four longwords at `$9366` are absolute routine addresses:

| Masked dispatch index | Called body entry | Pose / X / facing bytes read by that entry | Byte reread for the effect gate |
|---:|---|---|---|
| 0 | `DrawFighterSlot0`, `$93C8` | `$67D / $680 / $683` | `$67D` |
| 1 | `DrawFighterSlot1`, `$94C8` | `$67E / $681 / $684` | `$67E` |
| 2 | `DrawFighterSlot2`, `$95CE` | `$67F / $682 / $685` | `$67F` |
| 3 | `DrawFighterSlot2`, `$95CE` | `$67F / $682 / $685` | `$680` |

At `$937C..$938E`, `CurrentFighterSlot.B & 3` is saved as the word
`DrawingFighterSlot`, multiplied by four, and used for the indirect call.
Each body entry then reads its own literal field addresses. It does not
read `CurrentFighterSlot` or `DrawingFighterSlot` to choose its body state.

After the body returns, `$9390..$939C` reloads the retained index and reads
`FighterPoseIds[index]` into `DrawingFighterPose`. For indices 0–2 this is
the corresponding pose byte. Index 3 still means 3 at this point, so the
read is `$680`, the fighter-zero X byte. The fourth table pointer aliases
the slot-two body routine; it does not normalize the retained slot to 2.
This describes the local contract for that selector. It does not establish
a normal caller choosing index 3 or a particular downstream visual result.

If the reread word is `$24..$2F` inclusive, the dispatcher calls
`DrawFloatingHitAward` at `$9290`, `DrawHitReactionEffect` at `$91D6`, then
`DrawAdditionalHitEffect` at `$92FE`. Those helpers apply their own timer,
pose or enable tests. Passing the outer gate does not imply that all three
draw. Direct calls to a body entry bypass the saved-slot write, the pose
reread and all three of these calls. The new labels at `$9390` and `$93C6`
identify this continuation and its shared return; they are internal labels.

### Register contract and nonnull setup

The entries have no `MOVEM` preservation wrapper. Their normal inputs are
the fixed state bytes and shared framebuffer, restoration and mask state,
with A7 supplying the ordinary call stack.

| Register or state | Use during a nonnull body draw |
|---|---|
| A0 | Prepared packet cursor; reads a four-byte header and six bytes per source row |
| A1 | Signed prepared offset plus screen anchor; advances 160 bytes per painted row |
| A2 | Constant 160-byte screen row stride |
| A3 | Local restoration append cursor, loaded from `$640` |
| A4 | Flat-address collision-mask destination for the current packet |
| A5 | Screen anchor, computed once before reading packet headers |
| D0–D4 | Pointer arithmetic, shifted source planes, opacity and composition scratch |
| D5.W | `FighterMaskCaptureEnabled` sampled once at entry setup |
| D6.W | Original count, then `(count & $7F)-1` for the body-first row loop |
| D7.W | Horizontal phase `2*(X & 7)`, one of 0, 2, …, 14 |

Among D0–D7/A0–A6, **A6 alone is preserved across every direct body-painter
path**. The body and its floor-shadow helper do not use it. D0–D7/A0–A5 and
the condition codes are scratch from the caller's perspective. Operations
on D5.W and D7.W do not establish cleared upper words, so these are word
contracts.

The dispatcher has a wider scratch set: its effect helpers use A6, for
example at `$9256/$9260` and `$9334`. A caller of `DrawSelectedFighter`
therefore cannot inherit the direct body's A6 preservation. Neither entry
family defines a uniform Boolean or result register.

The shadow helper leaves A2–A5, D5.W and D7.W unchanged, but can replace
A0/A1 and D0–D4/D6. Consequently, even after a completed body list, A0 need
not remain a packet-end pointer and D6 need not remain the terminating zero
word. A4 has no newly assigned value when a nonnull list is empty. These
details follow from the complete body and shadow instruction sequences,
not from an assumed calling convention.

### Relative pointers, facing and blank slots

Each body entry clears D0.W, loads its unsigned pose byte, and shifts that
word left twice. A facing byte of zero chooses `FighterPoseOffsets` at
`$48220`; every nonzero facing value chooses the generated table at
`$57820`. Both tables contain relative longwords resolved against **the
same base `$48220`**. There is no local bound check against the table's
96 entries. For example, a pose byte of 96 would address the first longword
after the table, at the shadow-bank boundary. This observation does not
assert such a pose byte is selected by ordinary game code.

The actual slot categories have different control flow:

| Slots | Original table / packet state | Body behavior |
|---|---|---|
| `$00..$54` | 85 distinct nonzero lists with packets | Paint packets, publish advanced cursor, invoke shadow helper |
| `$55..$57` | Three distinct nonzero pointers to empty lists | Read terminator, publish the unchanged cursor, invoke shadow helper |
| `$58..$5F` | Eight zero table longwords | Return before anchor setup, cursor access/publication or shadow call |

The null path has already cleared A1 to zero and loaded a zero longword
into D0; A0 still points at the selected table. The other setup registers
have not been assigned. On the nonnull empty path the ordinary coordinate
and capture setup has run. All three retail empty-list slots also have
zero shadow artwork, so this control-flow difference does not add opaque
shadow bits for those slots. The generated mirrored table preserves the
eight null entries.

### Stored, prepared and mirrored packet headers

The 88 nonzero original lists occupy `$4A1A0..$57810` contiguously. They
contain 316 nonterminating packets and 8,880 source rows. Each packet has:

| Field | Width | Interpretation at the body painter |
|---|---:|---|
| Prepared destination offset | 2 bytes | `MOVEA.W` sign-extends it before adding A5 |
| Count/control word | 2 bytes | Whole-word zero terminates; otherwise low seven bits seed the row count |
| P0, P1, P2 for each row | 6 bytes | Three big-endian 16-bit source-plane words, bit 15 leftmost |

One packet supplies a sixteen-pixel-wide strip. The list provides the
horizontal structure through independently positioned packets; there is no
additional horizontal-column loop inside the painter. The next live
header is `4 + 6*height` bytes after the previous header. Every retail live
count has upper bits clear and is between 1 and 74 inclusive. Prepared
byte columns are 0, 2, 4, 6 or 8, and packet rows collectively occupy
local Y 22 through 95. All prepared offsets are nonnegative signed words.
All 88 terminators have both offset and count zero.

Startup changes the normal offset word in place. If the stored word is
`u`, `ConvertFighterPacketOffset` at `$1E2A` computes:

```text
q, r = unsigned_divmod(u, 160)
prepared = 160*q + (r >> 2)
```

For the generated facing, `MirrorFighterPacketOffset` at `$1DF4` keeps the
row and replaces the prepared byte column `c` with `8-c`. Startup also
reverses the bits of each source word. Thus the 80-pixel local artwork
uses the mirror coordinate `79-local_x`. A nonzero mirrored table entry
is the original relative offset plus `$F600`; the generated packet bank
is `$597A0..$66E10`. Part of it lies beyond the loaded image's end. The
manifest verifies that generated content from the original packets and
the converter instructions; it does not treat file bytes at the mirror
addresses as initialized artwork.

There is a precise ordering difference between startup and drawing.
At `$1DA0..$1DA6`, startup masks the count with `$7F` **before** deciding
whether the list has ended. It leaves the normal count word unchanged,
writes the masked positive count into a mirrored packet, and writes a
zero/zero mirrored terminator when the masked count is zero. The painters
test the whole count word first, at `$942C..$942E`, `$952C..$952E` or
`$9632..$9634`, and only then mask the live count.

For retail data these interpretations agree. For the complete 16-bit
input domain, the painter's local arithmetic is:

| Count/control class | Number of possible words | Painter consequence |
|---|---:|---|
| `$0000` | 1 | End the list; no row is drawn |
| Nonzero low seven bits | 65,024 | Draw exactly `word & $7F` rows |
| Nonzero whole word, zero low seven bits | 511 | Subtract one to `$FFFF`; body-first `DBF` executes 65,536 rows |

The last row is a contract for a hypothetical prepared header, not a
packet present in the image or a claimed runtime failure. A record reader
given such a nonzero high-bits-only count instead masks it to zero and
restores one row. [The existing restoration guide](sprite-contracts.md)
explains that separate consumer contract.

## Screen coordinates and the actual memory operations

For the fixed slot's unsigned X byte, setup computes:

```text
phase  = 2*(X & 7)
anchor = DrawFramebufferPtr + $3BFC + ((X & $F8) >> 2)
packet_destination = anchor + signed16(prepared_offset)
```

Since `$3BFC = 96*160-4`, the nominal raster coordinates agree with the
atlas: `screen_x = 2*X-32+local_x` and `screen_y = 96+local_y`. Actual body
rows therefore range from 118 through 191 in this artwork. The anchor has
no separate Y input; vertical pose placement comes from packet headers.

These are **flat memory addresses**. The painters perform no horizontal
or vertical clipping, no checks on the packet's row count, and no check
that a longword lies within one forty-byte plane. The nominal raster
equations describe the usual geometry; they do not impose clipping when
an arbitrary X byte moves a destination before or beyond a plane boundary.

The row loop zero-extends each source word, rotates its 32-bit value
right by `phase`, and swaps the high and low words. For all eight used
phases, the aligned result is exactly:

```text
P = SWAP32(ROR32(zeroextend16(source_word), phase))
  = (source_word << 16) >> phase
M = P0 | P1 | P2
new_plane = (old_plane & ~M) | mapped_source_plane
```

Every destination access is a full 32-bit read/modify/write, at offsets
0, 40, 80 and 120 from A1. At phase zero, the second word's opacity is
zero, but that word is still accessed and written back. The source cursor
advances six bytes per row, the display destination advances 160, and
an enabled mask destination advances forty. A3 advances six bytes once
per packet, independently of its height.

### The three plane mappings

| Body painter | Destination planes 0 / 1 / 2 / 3 | Source indices 0…7 mapped over an opaque pixel |
|---|---|---|
| Slot 0 | `0 / P0 / P1 / P2` | `0, 2, 4, 6, 8, 10, 12, 14` |
| Slot 1 | `P1 / P0 / P1 / P2` | `0, 2, 5, 7, 8, 10, 13, 15` |
| Slot 2 | `P1 / P0 / 0 / P2` | `0, 2, 1, 3, 8, 10, 9, 11` |

The zero entry in the mapping table describes the plane mapping
algebraically; an actual source-zero pixel has zero opacity and preserves
the old color. Source index 7 is included for the full three-bit mapping,
although the existing catalog records no such opaque pixels in this
artwork. These are palette indices, not fixed RGB colors. The Copper and
palette services determine their live color values.

The exact differing composition blocks begin at `$9484`, `$9584` and
`$968A`. Slot zero clears destination plane zero under opacity. Slot one
inserts P1 into both destination planes zero and two. Slot two clears
destination plane two. All three form their opacity from the same union
of source planes before performing these color changes.

## Collision-mask capture uses flat screen-offset division

Each nonnull painter setup samples the word at `$96DC` into D5.W. Any
nonzero sampled value enables capture for all packets in that call.
There is **no `InVBlankService` gate** here. That differs from the smaller
sprite wrappers described in [sprite contracts](sprite-contracts.md).

For every live packet, including when capture is disabled, the painter
calculates A4:

```text
delta = packet_destination - DrawFramebufferPtr
q, r  = unsigned_divmod(delta, 160)
A4    = FighterMaskWritePtr + 40*q + r
```

The remainder is not converted or clipped. The row loop conditionally ORs
the complete shifted opacity longword into `(A4)` and advances A4 by forty
bytes. It does neither operation on the disabled path. The display
composition still proceeds in either case. No body path clears old mask
bits or stores a color value into the mask.

This formula matters at a left-edge address. The first packet of pose
`$00` starts at local Y 46 and byte column zero. For X=0, its nominal screen
row is 142 and its relative column is −4. The literal display offset is
`142*160-4 = 22716`. Division produces quotient 141 and remainder 156,
so the mask offset is `141*40+156 = 5796`, not `142*40-4 = 5676`.
At X=16, the packet begins at column zero and maps to mask offset 5680.
These values illustrate the flat-address contract; they do not establish
that either position is used by a particular game sequence.

The analyzer enumerates all 316 retail packet headers, both facings and
all 256 possible X bytes. That is 161,792 address cases. The literal mask
offset equals the simple `40*screen_row+relative_column` expression in
159,256 cases and exceeds it by 120 in the remaining 2,536 left-edge
cases. All quotient computations fit the unsigned division result in this
bounded domain. Body mask writes occupy relative bytes within
`[4720,7762)` for normal facing and `[4722,7762)` for mirrored facing.
These aggregate spans do not imply that every intermediate byte is touched
or that all enumerated X values are reachable.

The anchor uses the draw pointer read during initial setup; the mask
calculation rereads `DrawFramebufferPtr` and `FighterMaskWritePtr` for
each packet. The arithmetic checks hold those globals consistent. They
do not infer interrupt interleavings or guarantee that this group of reads
is atomic.

## Restoration records and the separate floor shadow

### Packet records are appended before painting

Immediately after accepting a nonterminating header, each painter writes
the absolute A1 destination as a longword and the **original unmasked**
count as a word through A3. Only afterward does it apply `$7F` and subtract
one from the local count. Each actual body call can append at most six
records from this packet bank; pose `$3F` is the sole six-packet pose.
Effects and other painters can append additional records to the same list,
so this is not a bound on a complete frame's list usage.

There is no capacity check and no following terminator write. The global
cursor is published only when the list's zero count has been read, at
`$94B4`, `$95BA` or `$96B8`, before calling the shadow helper. A null table
pointer skips that publication; an empty list publishes the same cursor.

`RestoreFighterBackgrounds` at `$AE58` reads the shared six-byte records.
Its exact behavior was established in R8 and is checked here at the
specific consumer instructions:

- It can consume at most 59 records, because it increments the record
  counter before comparing it with 60.
- It stops on a zero destination or a zero whole count word.
- It masks the count to seven bits and uses it directly in a body-first
  `DBF`, restoring `low_seven_count+1` rows. Actual packet heights 1–74
  therefore lead to 2–75 restored rows.
- Each restored row copies four full longwords from the static background,
  with optional clearing of the corresponding writable mask strips.
- Every exit clears the 360-byte list prefix. That helper does not reset
  the append cursor; buffer publication does so at `$6602`.

The consumer derives its background-relative offset using
`destination & $7FFE`. For both framebuffer bases, `$70000` and `$78000`,
the analyzer verifies that this equals the body writer's subtraction of
the framebuffer base for every packet/X/facing case above. The equality
also gives the same flat mask mapping. It does not turn the restoration
reader into a clipped raster operation.

### Floor shadows have implicit inputs and their own cleanup

After cursor publication, the body rereads its fixed pose and facing bytes
into D0.B/D1.B and calls `DrawFighterFloorShadow` at `$AF7E`. A5 and D7.W
are additional implicit inputs: the helper reuses the body anchor and
horizontal phase. `GameMode == 8` returns before drawing.

Each pose has eighty shadow bytes: eight rows of five 16-bit words. The
normal bank is `$483A0..$4A1A0`; the generated mirror bank is
`$579A0..$597A0`. Startup reverses both word order and the bits within each
word, producing an 80-pixel horizontal mirror. The helper places the first
row at `A5+$3C00`, nominally screen row 192, and advances 160 bytes for each
of eight rows.

With ordinary body anchors it ORs into screen plane zero. The destination
is a flat address with no clipping: unchecked raw X anchors can cross the
nominal plane boundary. A rotated source word can contribute to its current
and following destination word; the five source words therefore cause six
destination words, twelve bytes, to be accessed per row. The helper neither
clears opaque background bits nor writes a
restoration record or collision mask. Seventy-five of the 96 retail
shadow entries have nonzero bits. Ten drawable body poses have empty
shadows: `$16`, `$17`, `$1F`, `$29`, `$42..$45`, `$49` and `$4A`.

`RestoreFrameBackground` at `$AE4A` calls the record reader and then
`ClearDrawingShadowPlane`. The latter clears forty bytes of plane zero
for each bottom row 192–199. Shadow filtering at `$B00A` is a further
caller-controlled operation, outside each body entry. This separation
explains why the body packet terminator, shadow artwork and shadow cleanup
must be described individually.
R14's [floor-shadow contracts](floor-shadow-contracts.md) extend this
account with complete painter and clear traces, all raw byte anchors,
register-count rotation cases, and both filter halves with their separate
framebuffer-pointer reads.

## Callers and draw-order effects

The manifest records 18 decoded direct calls to `DrawSelectedFighter`,
one direct call to slot zero, none directly to slot one, one directly to
slot two, and the three body-to-shadow calls. It checks all 23 against
their original absolute-JSR bytes. The four stored dispatch pointers are
recorded separately. This is a claim about the maintained decoded listing,
not a claim that opaque byte ranges contain no further references.

| Reviewed context | Ordering or bypass contract |
|---|---|
| Ordinary `DrawAllFightersInOrder`, `$6492..$64C8` | Draw slot 2, then `(selector & 1) XOR 1`, then a separately reread `selector & 1` |
| Pause drawing, `$64C8..$6528` | Slot 2 and a copy at X+$68; slot 1 and X+$44; slot 0 and X+$1E; temporary byte offsets are subtracted afterward |
| Title preview call, `$266A` | Uses the dispatcher within its preview loop and capture-state setup |
| High-score drawing, `$A47A/$A486/$A49A/$A4BE` | Slots 1 then 0; slot 2 is drawn before or after score rows according to `HighScoreFighter2OverRows` |
| Message speaker, `$81FA` | Direct fixed slot-zero body call using temporary state; no dispatcher overlay continuation |
| Bomb explosion, `$CDBC` | Direct fixed slot-two body call using temporary state; no dispatcher overlay continuation |
| Ball and bomb round calls, `$B94E/$C80E/$C822/$C852` | Use the same dispatcher and body/mask contracts within their own round-specific setup |

With a stable `ForegroundFighterSelector`, the ordinary order is
`2,1,0` when its low bit is zero and `2,0,1` when it is one. The routine
reads that byte twice; the ordering statement assumes it is unchanged
between those reads. Pause offsets use byte arithmetic, including
modulo-256 wrap. Neither call pattern adds clipping inside the painter.
The setup and movement requests of these callers are separate contracts;
blank pose selection alone does not imply a particular movement request.

At any overlapping nonzero body pixel, the later painter writes its full
mapped color under opacity. For example, source color 2 maps to screen
indices 4, 5 and 1 for slots 0, 1 and 2. The final index at that pixel is
therefore determined by which such body pixel is painted last. A later
transparent source pixel retains the existing result.

Enabled collision capture instead ORs opacity. For the same geometry and
stable mask state, changing the order of body draws does not remove
previous opacity bits. The shadow helper also uses OR, on a separate
screen-plane region; subsequent filters and other screen writers are
outside this simple body-overlap statement.

## Reproduction and verification boundary

Run the analyzer on the known reference image:

```sh
python3 tools/analyze-fighter-painter-contracts.py --image /path/to/reference-r2.bin
python3 tools/analyze-fighter-painter-contracts.py --image /path/to/reference-r2.bin --check
```

It uses only the Python standard library. Normal operation writes only
`docs/fighter-painter-contracts.json`; `--check` compares that manifest
without writing. The source, images, previous catalogs and annotations
are read-only inputs. No formatter is required.

The checks cover:

- All 82 dispatcher bytes and all 772 body-painter bytes, plus selected
  converter, draw-order, restoration and shadow code: 54 exact opcode
  evidence records in total.
- Four dispatch pointers; all 96 pose offsets; all 316 live headers and
  88 terminators; stored, prepared and mirrored hashes matching the
  existing atlas; and its 243 normal move-stream pose references.
- All 65,536 source words at eight horizontal phases: 524,288 comparisons
  of the rotate/swap operation with the independent shifted-word formula.
- All eight source colors, sixteen previous screen colors and three
  painter maps: 384 scalar composition cases, including transparency.
- All 65,536 control words classified by the exact whole-word/masked-count
  decisions, without executing a hypothetical oversized draw.
- 161,792 packet/X/facing address cases, with 323,584 comparisons against
  the two framebuffer bases used by the restoration reader.
- Every shadow row in both facings at all eight phases: 12,288 comparisons
  of the five-word OR sequence with an independently shifted 80-bit row.

The new annotation fragment adds 23 internal labels and no `CODE` range.
Their purposes are to expose the packet header, mask-address calculation,
row loop, per-slot composition, finish and return boundaries. None
asserts a new subroutine entry or renames an artwork item. Unchecked pose
indices, unusual control words and all-X arithmetic domains remain local
contracts; no particular game reachability, timing interleaving or visible
failure is inferred from them.
