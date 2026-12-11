# Title puzzle and card-split contracts (R12)

The production card is revealed as sixty tiles, restored by one of two
sliding schedules, and then dissolved by moving individual bitplanes.
**Both stored schedules reconstruct the prepared source card exactly.**
The alternate reveal map repeats source tile 30 and omits tile 10, but
those two tiles contain identical bitmap words. The split's first pass
moves its selected planes outward; its second pass moves other planes
inward. Its boundary behavior needs more precision than “clear the vacant
edge.”

This audit uses the preserved [assembly](../source/ikplus.asm), the
[new annotation fragment](../disassembly/annotations/title-puzzle-contracts.cnf),
and the reproducible [manifest](title-puzzle-contracts.json). The
[analyzer](../tools/analyze-title-puzzle-contracts.py) checks the original
image, complete instruction ranges, tables, and bounded word/pixel models.
No emulator session, playthrough, display capture, or elapsed-time
measurement is reported. Addresses are runtime addresses; subtract `$600`
for offsets into the unpacked image. Ranges exclude their end unless stated
otherwise.

## WHAT THE PLAYER SEES

A scrambled production card appears one rectangular piece at a time.
A blank cell then travels through the card as strips of neighboring pieces
move into it. Once the stored schedule is complete, the bitmap words match
the prepared source card. Seven upper palette entries rotate during the
reveal, sliding, hold, and split handlers.

The final transition changes separate palette-index bits in different
directions. It does not move four complete-color copies of the card.
The first horizontal and vertical pass selects planes 1 and 0; the second
selects planes 3 and 2. Each horizontal half loses pixels at its outgoing
edge. The vertical routines include an extra row and overlapping center
writes, detailed below. These descriptions follow the code and source
artwork; they do not claim a newly observed screen composition.

## HOW THE DATA IS REPRESENTED

The fixed display buffer begins at `$70000`. A scanline has four consecutive
40-byte plane rows, giving a 160-byte full scanline stride. The puzzle
begins at `$7262A`: plane 0, screen `(80,61)`. Ten 16-pixel columns and six
13-row tile rows produce a **160×78-pixel** area, screen X 80–239 and Y
61–138. Each tile contains 52 big-endian words, or 104 bytes across four
planes. [`$5230..$5276`](../source/ikplus.asm)

The source starts at `$293DE`, corresponding to `(160,120)` in the title
sheet at `$248CA`. The source must first undergo the established startup
word permutation: stored group word `4*g+p` becomes runtime plane-row word
`20*p+g`. The analyzer reproduces this preparation and independently reads
source pixels directly from the saved packed groups. It compares all
3,120 card words against those independently addressed pixels. See
[artwork-preparation.md](artwork-preparation.md) for the wider startup
contract. [`$1BF8..$1C36`](../source/ikplus.asm)

| State address | Word meaning | Initializer |
| --- | --- | --- |
| `$5180` | Tiles already copied | Clear to zero |
| `$5182` | Next destination tile | Clear to zero |
| `$5184` | Destination stride | Select 7, 37, 13, or 17 |
| `$52CC` | Pixel steps within the current strip move | Clear to zero |
| `$52CE` | Current strip move index | Clear to zero |
| `$52D0` | Current move finished | Clear to zero |
| `$55DA` | Split visits remaining in this pass | Set to 80 by `$55DE` |
| `$55DC` | Split passes remaining | Set to 2 by `$55DE` |

All these slots and the intervening maps/arrays remain data. The new CNF
adds **38 internal or palette labels**, with no `CODE` or `PTRS` directives.
Label names and addresses are checked against every other maintained CNF
under `disassembly`, including the base configurations.

## Initialization and reveal

`$5136` resets the five reveal/move words listed above, obtains a byte from
the shared random service, and uses `byte AND 6` as a **byte offset** into
four stride words at `$5186`. Bits 1–2 choose the entry; bit 0 has no effect.
Each selection has 64 preimages among the 256 possible byte inputs. That
is a property of the mask, not a claim about the generator's distribution.
The routine then copies all 32 bytes of the palette at `$5116` to `$2A5A`
and requests stage advancement. It does not clear screen pixels or reseed
the generator. [`$5136..$5180`](../source/ikplus.asm)

The reveal begins at destination 0. On each executed call, `$5206` cycles
the palette, reads the saved count and destination, selects a source map,
and copies one tile. The `ANDI.W #0` at `$5218` clears the entire low word
before `BNE`; it imposes no throttle. Even a retained high byte from
`MOVE.B` cannot change that result.

| Selector at `$62A` | Map | Source-ID properties |
| --- | --- | --- |
| Zero | 60 bytes at `$518E` | A permutation of IDs 0–59 |
| Any nonzero word | 60 bytes at `$51CA` | ID 30 occurs twice; ID 10 is absent |

Both maps are indexed by the **destination**, and the selected byte is the
source tile number. The layout word is read again on every reveal call
and every strip-dispatch call. The complete schedule models keep it
stable; changing it midway is not covered by a claim that either stored
schedule runs in isolation. `$62A` is separate from the text-language flag.

After copying, the destination is increased by the selected stride and
reduced by 60 once if necessary. All four strides are coprime to 60, so
each visits every destination once and returns to zero after 60 visits.
The largest intermediate sum is `59+37=96`; one subtraction is sufficient.
The sixtieth call requests advancement and stores count 60, destination 0.
There is no entry guard against calling the reveal again with that state:
an ignored advance request would permit another copy into destination 0.
[`$5276..$52A0`](../source/ikplus.asm)

### Tile address arithmetic and widths

For a legal tile index `n` from 0 through 59, `$52A0` returns:

```text
A0 = incoming A0 + 2*(n mod 10) + 2080*(n div 10)
D0.L = 2*(n mod 10)
D1.L = 2080*(n div 10)
D2.L = n mod 10
```

`DIVU` receives a zero-extended input word. The quotient is multiplied by
160 and then 13; the second `MULU` consumes only the first product's low
word. Both indexed `LEA` instructions use **signed word offsets**. These
widths make no difference for the sixty legal indices, but the routine
has no bounds check. For an arbitrary input word its effective offset is
`2*(n mod 10) + signed16(2080*(n div 10))`; its final D1 longword is
`13*((160*(n div 10)) AND $FFFF)`. For example, input 160 gives a row offset
of −32,256, not +33,280. The analyzer checks all 65,536 input words against
these formulas. D3–D7 and A1–A6 remain unchanged by this helper.
[`$52A0..$52CC`](../source/ikplus.asm)

Each copy then replaces the four words at offsets 0, 40, 80, and 120 and
advances both pointers by 160. `DBF` starts at 12, so it executes thirteen
rows. It neither masks the source nor ORs it into old screen contents.
The complete reveal replaces 3,120 distinct words, or 6,240 bytes.

## Strip schedules, footprints, and completion

`$53CA` chooses four parallel arrays of column, row, length, and direction.
It reads each with byte offset `2*move_index`, builds
`A2=$7262A+2*column+2080*row`, places the length in D7.W, and calls a pointer
from `$53BA` using `4*direction`. The stored directions are all 0–3, and
every stored rectangle stays within the 160×78 card. The dispatcher itself
checks only `signed16(move_index) < 14` or `< 15`; it does not reject a
negative index or separately clamp the direction. Its second literal zero
mask at `$53D4` also imposes no throttle. [`$53CA..$5470`](../source/ikplus.asm)

| Layout | Columns | Rows | Lengths | Directions | Moves |
| --- | --- | --- | --- | --- | ---: |
| A | `$52D2` | `$52EE` | `$530A` | `$5326` | 14 |
| B | `$5342` | `$5360` | `$537E` | `$539C` | 15 |

The exact schedules are below. Each tuple is `(column, row, length,
direction)`; directions are R=right, D=down, L=left, U=up.

| Move index | Layout A | Layout B |
| ---: | --- | --- |
| 0 | `(1,2,3,D)` | `(0,1,3,U)` |
| 1 | `(2,2,5,L)` | `(1,3,8,L)` |
| 2 | `(6,3,1,U)` | `(8,4,1,U)` |
| 3 | `(3,3,3,R)` | `(7,4,1,R)` |
| 4 | `(3,1,2,D)` | `(7,0,4,D)` |
| 5 | `(4,1,4,L)` | `(2,0,5,R)` |
| 6 | `(7,2,3,U)` | `(2,1,2,U)` |
| 7 | `(2,4,5,R)` | `(3,2,4,L)` |
| 8 | `(2,0,4,D)` | `(6,3,2,U)` |
| 9 | `(3,0,7,L)` | `(4,4,2,R)` |
| 10 | `(9,1,5,U)` | `(4,1,3,D)` |
| 11 | `(0,5,9,R)` | `(5,1,5,L)` |
| 12 | `(0,1,4,D)` | `(9,2,4,U)` |
| 13 | `(1,1,1,L)` | `(1,5,8,R)` |
| 14 | — | `(1,1,4,D)` |

### Horizontal chains include a neighboring tile

The right helper `$5470` executes thirteen scanlines, four planes each.
For each plane row it performs a plain `LSR` on the selected column, then
**length** `ROXR` operations on successive words. The touched columns are
`column..column+length`, giving `length+1` words. Each pixel step inserts
zero at the left edge and discards the outgoing rightmost bit.

The left helper `$54B4` seeds its plain `LSL` at
`column+length−1`, then performs **length** `ROXL` operations backward,
ending at `column−1`. Its touched columns are
`column−1..column+length−1`. It inserts zero at the right edge and discards
the outgoing leftmost bit. These widths include the tile receiving the
moving strip; the schedule length alone is not the complete touched
width. [`$5470..$5504`](../source/ikplus.asm)

The plain shift seeds X afresh for every plane row. `LEA` and `DBF` do not
alter X, so the rotate chain carries bits between adjacent words but never
across plane or scanline boundaries. Sixteen pixel visits move a strip by
one whole tile and leave a zero tile at the vacated end. The helpers do
not inspect whether the receiving tile was blank.

### Vertical loops include a neighboring tile row

| Helper | First touched row relative to selected tile | Exact work per visit |
| --- | --- | --- |
| `$5552`, down | Selected tile's first scanline | Carry four initially zero words through `(length+1)*13` scanlines |
| `$5504`, up | Thirteen scanlines before the selected tile | Copy the next scanline forward `(length+1)*13−1` times; clear the final four word slots |

Down clears the first word of each plane and discards the last old row.
Up clears the final word of each plane. Neither clears an entire 160-byte
scanline. Both move only one 16-pixel column, and thirteen visits complete
a tile displacement. Their valid stored lengths are 1–5; the horizontal
basis model covers all positive lengths 1–9. These are bounded contracts
for the actual scripts, not general-purpose clipping routines.
[`$5504..$55A4`](../source/ikplus.asm)

### The exhausted schedule is recognized on the next visit

Each helper increments `$52CC` as a word and uses a signed comparison
against 16 or 13 to set `$52D0`. After a completed helper returns, the
dispatcher clears that flag, increments the move index, and clears the
pixel count. Its limit test was already passed earlier in the call.
Therefore the final pixel operation does **not** request stage advancement;
the next visit notices the exhausted array.

| Layout | Horizontal moves | Vertical moves | Movement visits | Visit that requests advancement |
| --- | ---: | ---: | ---: | ---: |
| A | 7 × 16 | 7 × 13 | 203 | 204 |
| B | 7 × 16 | 8 × 13 | 216 | 217 |

The independent whole-tile model finds that the first move discards source
ID 11, whose 52 words are all zero. Every later move discards the newly
blank cell. Layout A finishes with each source tile in its own cell except
that tile 11 is represented by inserted zeros. Layout B has the same
result with source ID 30 at destination 10. Since prepared tiles 10 and 30
are equal, both resulting card bitmaps exactly match the prepared source.
The analyzer also runs both schedules with distinct synthetic word payloads,
so this proof does not silently depend on all discarded pixels being zero.

## Color cycling and the hold stage

`$55BC` tests the low two bits of the master byte at `$608`. On an eligible
call it loads seven words at `$2A6C..$2A7A` into D0–D6 with `MOVEM.W`,
which sign-extends them. It then stores old entries 9–14 into entries 10–15
and old entry 15 into entry 9:

```text
new[9..15] = old[15], old[9], old[10], old[11], old[12], old[13], old[14]
```

These are complete word copies, not component fades or masked 12-bit color
operations. Entries 0–8 and all bitmap bits remain untouched. D7 and all
address registers are preserved. The initial seven words are
`$000,$400,$800,$E00,$A00,$600,$400`; seven successful rotations restore
all entries. On a bypass, D0's low word becomes 1–3 while its upper word
survives; D1–D6 are untouched. [`$55BC..$55DA`](../source/ikplus.asm)

Eligibility is **`master_byte AND 3 == 0` on each call**. There is no local
“already rotated this tick” latch, and the byte is not an internal rotation
counter. The title dispatcher publishes the current palette before calling
the selected stage, whereas this helper only modifies the palette in RAM.
These orderings do not establish an observed display latency.
[`$2A98..$2AB8`](../source/ikplus.asm)

`$55A4` cycles first and then requests advancement when the signed stage
tick is at least 200. The dispatcher increments the stage timer before
checking advancement and resets it to zero on an accepted advance. A
simple uninterrupted progression that enters this hold at tick zero visits
values 0 through 200, including the entry visit. The verified statement is
the threshold and order; it is not a newly measured 200-frame duration.

## The split: exact planes, half widths, and boundary rows

`$55DE` cycles the colors, sets the split words to 80 visits and 2 passes,
and requests the split stage. `$55F6` cycles again on each executed call,
runs the horizontal helper, and reads bit 0 of the master byte separately
to decide whether to run the vertical helper. Only after those buffer
operations does it decrement the split counter.

The 80th call reloads the counter to 80 and decrements the passes word to
1. The 160th does the same reload, decrements passes to 0, and requests
advancement **on that call**. Unlike strip-schedule completion, no extra
terminal call is necessary. Forty vertical calls per pass follows only
when the supplied master-byte parity alternates over those eighty calls.
The local split counter alone does not prove that parity sequence.
[`$55DE..$562E`](../source/ikplus.asm)

### Horizontal: each half is an independent 80-pixel chain

| Passes word | Selected plane and first address | Left half, X 80–159 | Right half, X 160–239 |
| --- | --- | --- | --- |
| 2 in the initialized first pass; any value other than 1 takes this arm | Plane 1, `$72652` | Shift left | Shift right |
| 1 in the initialized second pass | Plane 3, `$726A2` | Shift right | Shift left |

Each half is five words with its own plain seed shift and four rotates.
No bit crosses the center between the halves. Zero enters each half's
incoming edge, and its outgoing edge is discarded. `DBF` starts at `$4E`,
so both arms process **79 rows**, Y 61–139. This includes one row beyond
the 78-row reveal. Each visit writes 790 words, or 1,580 bytes, in just one
plane. Eighty visits clear both selected halves for any initial bits.
[`$562E..$56AA`](../source/ikplus.asm)

### Vertical: preserve the center alias and the retained row

Define relative row 0 as screen Y 61; relative row 78 is Y 139. Each of
39 iterations performs an ordered 20-byte copy upward and then a 20-byte
copy downward. The final loop executes five pairs of `CLR.L` instructions.
The resulting row mappings are exact:

| Initialized pass | Final mapping within the selected plane |
| --- | --- |
| First, plane 0 | New rows 0–38 = old rows 1–39; new row 39 = zero; new rows 40–78 = old rows 39–77 |
| Second, plane 2 | New row 0 = zero; new rows 1–38 = old rows 0–37; new row 39 = zero; new rows 40–77 = old rows 41–78; new row 78 = old row 78 |

On the first pass, old row 39 supplies both sides before being cleared.
A2 and A3 both start at `$73E8A`, so the clear loop writes the **same row
twice**. There are 800 word writes to 790 distinct words. Forty such
vertical calls clear all 79 rows of plane 0.

On the second pass, the first upward copy writes old row 40 to row 39,
and the following downward copy overwrites it with old row 38. The final
clear erases row 39 anyway, and separately clears row 0. **Row 78 is read
but neither written nor cleared.** There are 800 word writes to 780
distinct words. A nonzero row 78 can repeatedly feed the lower region;
after forty such calls, rows 40–78 contain that retained row while rows
0–39 are zero. [`$56AA..$5712`](../source/ikplus.asm)

The earlier central clear at `$50C2` spans X 80–239 and Y 40–159 in all
four planes, so its static footprint includes this boundary row. The
split helper nevertheless has no check that the row remains blank.
The complete-transition models therefore test both a zero boundary and
a nonzero boundary, with no concurrent writers. With a zero plane-2
boundary and forty vertical calls per pass, the 79-row four-plane region
finishes zero; with a nonzero boundary, the specified plane-2 residual
remains. This is a bounded dataflow result, not a claim about interleaving
with foreground drawing in the running game.

## Useful register boundaries

The complete instruction ranges contain no general save/restore prologue.
Callers should not infer a broad preservation convention from a helper's
name. Within the verified positive-length domain:

| Helper | Useful preserved registers | Scratch or return details |
| --- | --- | --- |
| `$5136`, initialization | A1–A6 | D0–D7 end with the copied palette longwords; A0 points at `$5186` |
| `$52A0`, tile address | D3–D7, A1–A6 | A0 adjusted; D0–D2 as specified above |
| `$5470` / `$54B4`, horizontal strip | D0–D3, D7, A3–A6 | A0–A2, D4–D6 scratch; A2 advances by 2,080 bytes |
| `$5504`, upward strip | D0–D6, A0–A1, A3–A6 | A2 reaches final cleared row; D7.L=`$0000FFFF` |
| `$5552`, downward strip | D5–D6, A0–A1, A3–A6 | D0–D4 retain low words from the final discarded row; A2 advances by the complete touched height; D7.L=`$0000FFFF` |
| `$55BC`, color cycle | D7, A0–A6 | D0–D6 sign-extend loaded words on the eligible arm |
| `$562E`, horizontal split | D0–D6, A1–A6 | A0 scratch; D7.W=`$FFFF`, with incoming upper word retained |
| `$56AA`, vertical split | D5–D6, A4–A6 | D0–D4 and A0–A3 scratch; D7.W=`$FFFF`, with incoming upper word retained |

Preservation by a leaf helper does not mean its enclosing stage preserves
those registers: preceding palette calls and dispatcher setup have their
own effects. Condition codes are scratch.

## R12 qualifications to the earlier overview

The high-level schedules and callback order in
[title-presentation.md](title-presentation.md) and
[dispatch-tables.md](dispatch-tables.md) remain supported. These precise
changes are needed when updating the earlier summary and CNF banners:

| Earlier location or wording | Exact qualification |
| --- | --- |
| `title-presentation.md`, stage 27 and “Tile reveal, strip moves and card separation”; CNF `$55F6`, “Parts of the card move apart horizontally and vertically” | The first selected planes move outward; the second selected planes move inward. These are individual plane bits, not complete-color pieces. |
| Same section and CNF `$55F6`, “The vertical helper clears newly vacant edges” / “clears the vacated edge” | First pass clears one aliased center row twice. Second pass clears rows 0 and 39 and retains row 78, which can supply repeated nonzero data. |
| Same section, “palette entries 9–15 rotate every fourth master tick” | On each executed helper call, rotate if the sampled master byte has low bits 00. There is no local once-per-tick latch. |
| Tile dimensions and two source maps | Reveal is 78 rows, while horizontal split is 79. Map B is not an ID permutation, but the duplicated/omitted tiles are bitmap-identical. These are refinements, not evidence of a visual fault. |
| Four strip helpers and completed schedules | Horizontal touched width is length+1; vertical touched height is `(length+1)*13`. A/B require 203/216 movement visits plus one final exhausted-schedule visit. |

Only the four new puzzle files are owned by this audit; this section
records the shared-file edits for integration rather than silently making
them in the older guide.

## Reproducible verification

```sh
python tools/analyze-title-puzzle-contracts.py --image /path/to/reference-r2.bin
python tools/analyze-title-puzzle-contracts.py --image /path/to/reference-r2.bin --source source/ikplus.asm --check
```

The first form writes only `docs/title-puzzle-contracts.json`. `--check`
recomputes and compares it without writing. The image must be exactly
362,496 bytes with origin `$600` and SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.
Source evidence uses runtime addresses, literal bytes, mnemonic sequences,
and complete instruction boundaries; regenerated operand names and generic
labels are irrelevant.

The primary scope is fourteen complete entries: `$5136..$5180`,
`$5206..$52A0`, `$52A0..$52CC`, `$53CA..$5470`, `$5470..$54B4`,
`$54B4..$5504`, `$5504..$5552`, `$5552..$55A4`, `$55A4..$55BC`,
`$55BC..$55DA`, `$55DE..$55F6`, `$55F6..$562E`, `$562E..$56AA`, and
`$56AA..$5712`: **1,108 bytes and 277 instructions**. The interspersed
maps, state words, move arrays, and callback pointers are separately pinned
as data. Additional literal support ranges pin artwork conversion,
preceding center clearing, palette publication, timer reset, and the random
byte wrapper.

The finite checks cover:

- All 65,536 tile-index words, all 256 stride-selector bytes, and all four
  complete 60-destination orders.
- 1,746 horizontal zero/basis vectors across positive lengths 1–9, checked
  through all sixteen intermediate steps, and 530 vertical zero/basis
  vectors across lengths 1–5, checked through all thirteen steps.
- Eight complete reveals, covering both maps and all four strides, compared
  with independently addressed packed-source pixels, including untouched
  surrounding screen words.
- Four complete strip schedules: both layouts with prepared retail artwork
  and with distinct synthetic payloads. Pixel and word models agree after
  each of 838 individual movement visits; whole-tile models agree after
  every completed move.
- All 256 palette eligibility bytes, signed `MOVEM.W` fixtures, preservation
  of lower palette entries, and the seven-rotation cycle.
- Eight direct split-helper cases and four complete 160-call transitions,
  checking both parity phases and both extra-row assumptions. All 648
  complete-frame comparisons include untouched surrounding pixels and planes.

These checks establish local arithmetic, indexing, buffer footprints, and
completion behavior under the stated model inputs. They do not claim an
actual shared-RNG sequence, unchanged selector under all gameplay, absence
of concurrent writers, observed palette colors, or any wall-clock duration.
