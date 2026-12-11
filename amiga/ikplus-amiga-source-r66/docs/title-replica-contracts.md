# Title miniatures: sampled masks, reflected histories and delayed copies

R14 follows the title's miniature fighters from the shared one-bit capture
mask through two reductions, sixteen-slot histories and twenty-two fixed
screen copies. The six complete drawing entries cover **151 instructions /
434 bytes**. The foreground preview and residual caller contribute a further
**136 supporting instructions / 616 bytes**.

The [assembly](../source/ikplus.asm),
[annotations](../disassembly/annotations/title-replica-contracts.cnf),
[manifest](title-replica-contracts.json) and
[analyzer](../tools/analyze-title-replica-contracts.py) retain exact addresses
and instruction bytes. These are reconstructed names. The previous
[title overview](title-presentation.md), [fighter painter contracts](fighter-painter-contracts.md)
and [frame timing](frame-timing.md) explain the surrounding services.

## WHAT THE PLAYER SEES

The title reuses the current fighters' opacity masks to produce smaller
silhouettes. Some screen positions combine separate delayed masks in
several bitplanes, allowing the active palette to color their overlaps.
Other miniatures appear at the sides of the central panels. Reflection
supplies the right-side copies.

Reduction selects particular source pixels and rows. Fine detail on the
other columns or rows can disappear; the instructions do not average or
merge neighboring pixels. When the title script finishes, new captures
become blank and replace older history slots before the foreground exits.
These descriptions follow the code/data contracts below, without claiming
a new emulator playthrough or measured duration.

## HOW THE DATA IS REPRESENTED

| Entry | Address | Contract |
| --- | --- | --- |
| Half-size capture | `$28C8` | Read the fixed mask at `$67FA0`; write normal and reflected 160×40 masks |
| Quarter-size capture | `$290C` | Read the normal half-size mask in A0; write normal and reflected 80×20 masks |
| Two-word compression | `$294A` | Select alternate bits from D0.W and D1.W into D0.W |
| Word reversal | `$299C` | Reverse sixteen bits; return the word in D0.W and D1.W |
| Replica dispatcher | `$280A` | Select and draw twenty-two table-described history images |
| Shared copier | `$29E0` | Copy contiguous source rows into one screen plane at a 160-byte stride |

Both captures receive the normal destination in A1. Their reflected output
starts at that address plus `$F1E0`. The histories are runtime working RAM
outside the loaded image, so their pointer values must not be interpreted
as offsets into stored artwork.

### Exact sample positions

Number source pixels from the left, starting at zero. For output pixel
`(x,y)`, the half-size sample is:

```text
half(x,y) = source(2*x + 1, 2*y)
```

It keeps source X positions 1,3,…,319 and Y positions 0,2,…,78, relative to
`$67FA0`. The normal output is 160×40 bits, or 800 bytes. Each output row
has ten words. The source pointer consumes forty bytes and skips forty
more after each row.

The quarter capture applies that same choice to the normal half-size
image:

```text
quarter(x,y) = half(2*x + 1, 2*y)
             = source(4*x + 3, 4*y)
```

Its 80×20-bit output is 200 bytes, with five words per row. It consumes
twenty source bytes and skips the next twenty. The source row skipped
after the last iteration is not read.

`CompressTitleMaskWords` performs eight `LSR.W`/`ROXR.L` pairs for each
input word. They retain numeric word bits 14,12,…,0; because the leftmost
pixel uses bit 15, those are the odd pixel columns. The first packed byte
becomes the result's upper byte, and the second becomes its lower byte.
A symbolic dependency evaluator follows every input bit through the
literal instructions and establishes that the low-word result is
independent of incoming high words and X. It does not model N/Z/V/C
symbolically; separate numeric fixtures and complete captures check the
numeric evaluator.

### Reflection reverses both bits and word order

`ReverseTitleMaskWord` reverses all sixteen bits. The capture stores each
reversed word through a predecrementing destination, making the whole row
a horizontal reflection. At the next row, the address adjustment moves
to the next reflected row's right edge.

Reversing bits alone would reverse each word independently. The reversed
word order is also essential to the complete 160- or 80-pixel reflection.

| Capture | Source word reads | Output word stores | Normal + reflected bytes |
| --- | ---: | ---: | ---: |
| Half-size | 800 | 800 | 800 + 800 |
| Quarter-size | 200 | 200 | 200 + 200 |

The captures preserve D0–D7 and A0–A6 through their MOVEM wrappers. Condition
codes change: the final N/Z describe the last reflected word, V/C clear,
and X equals the last packed word's bit zero. The standalone compression
helper uses D0/D1 as scratch. Standalone reversal preserves their high
words, replaces both low words with the reversal, and leaves X equal to
the incoming D1 bit zero.

## Histories and the order of capture

| Bank | Start | Exclusive end | Slots × bytes |
| --- | --- | --- | --- |
| Large normal | `$68E20` | `$6C020` | 16 × 800 |
| Small normal | `$6C020` | `$6CCA0` | 16 × 200 |
| Large reflected | `$78000` | `$7B200` | 16 × 800 |
| Small reflected | `$7B200` | `$7BE80` | 16 × 200 |

The foreground chooses the current slot with `TitlePreviewFrame & 15`,
captures the large mask, passes that preserved normal destination as the
quarter capture's source, and then draws all replicas. It increments the
frame word only after those copies.

Initialization clears 32,000 bytes in each fixed framebuffer. Its separate
normal-history clear uses D7=`$0FA0` with inclusive DBF, clearing **16,004
bytes**, including one extra longword immediately after the two normal
banks. The later per-visit mask clear covers **3,520 bytes / 88 rows**,
although half-size capture samples an 80-row source rectangle. These
counts are derived from the pinned foreground loops.

## Twenty-two screen copies

For each replica, the dispatcher rereads the preview word, adds the stored
phase to its low byte, and masks the result to fifteen:

```text
slot = (preview_frame + phase_byte) & 15
```

There is a separate word read inside each of the twenty-two iterations.
The routine itself does not latch one value for the entire call. Ordinary
foreground code increments the word afterward; supplied changing-read
fixtures establish the local behavior without claiming such changes
normally occur during the call.

A negative mirror byte adds `$F1E0` to the source. Exactly height forty
chooses the large history; the stored alternative is twenty. Destinations
are fixed addresses in `$70000`, selecting one bitplane per copy. The first
eleven entries are normal and the following eleven are their reflected
partners:

| Pair indices | Stored phase | Age after current capture | Size | Y | Plane | Normal X | Reflected X |
| --- | ---: | ---: | --- | ---: | ---: | ---: | ---: |
| 0 / 11 | +0 | 0 | 160×40 | 0 | 0 | 0 | 160 |
| 1 / 12 | -1 | 1 | 160×40 | 0 | 1 | 0 | 160 |
| 2 / 13 | -2 | 2 | 160×40 | 0 | 2 | 0 | 160 |
| 3 / 14 | -1 | 1 | 160×40 | 160 | 0 | 0 | 160 |
| 4 / 15 | -8 | 8 | 160×40 | 160 | 1 | 0 | 160 |
| 5 / 16 | -15 | 15 | 160×40 | 160 | 2 | 0 | 160 |
| 6 / 17 | +4 | 12 | 80×20 | 60 | 1 | 0 | 240 |
| 7 / 18 | -5 | 5 | 80×20 | 90 | 0 | 0 | 240 |
| 8 / 19 | -7 | 7 | 80×20 | 90 | 1 | 0 | 240 |
| 9 / 20 | -9 | 9 | 80×20 | 90 | 2 | 0 | 240 |
| 10 / 21 | +3 | 13 | 80×20 | 120 | 2 | 0 | 240 |

The age column assumes that the current slot has just been captured and
older slots have survived without other writers. Positive phase four
therefore selects the slot twelve visits old, and positive phase three
selects thirteen visits old. Before the ring has filled, initialization
provides blank slots. These are history visits, not measured video frames.

A complete call makes **3,400 stores covering 11,600 distinct bytes**. It
copies source values directly: there is no transparency test, blending,
clipping, allocation or restoration-list entry in this copier. The other
screen planes determine how its one-bit output combines into colors.

## The shared copier has one exact width test

`BlitTitleFighterReplica` copies D4.W into D7.W, subtracts one, and compares
with thirty-nine. An incoming height of forty alone chooses five
longwords per row. Every other value chooses five words per row. Source
rows are contiguous; destinations advance 160 bytes.

| Incoming D4.W | Row bytes | Rows | Meaning |
| --- | ---: | ---: | --- |
| 40 | 20 | 40 | Ordinary large replica |
| 20 | 10 | 20 | Ordinary small replica |
| 39 | 10 | 39 | Existing residual caller's narrow interpretation |
| 0 | 10 | 65,536 | Raw body-first DBF behavior |

The residual entry at `$286A` selects a large history pointer but supplies
height thirty-nine. It therefore consumes 390 contiguous bytes, without
preserving the large-history twenty-byte source stride. Its lack of an
established ordinary caller remains documented in
[residual-code.md](residual-code.md).

The copier preserves D0–D7/A0–A1; A2–A6 are unused. Its condition codes are
not preserved. The analyzer exhausts all 65,536 height words through the
width/count selection prefix, while complete memory-copy fixtures use
seven explicit bounded heights. It does not execute a full 65,536-row copy.

## Progressive admission and the exit gate

Before each selected fighter draw, the foreground reads the finished word.
Any nonzero value disables that draw's mask capture. While unfinished,
slots 0,1,2 begin capture at preview words 0,16,32 respectively. After
`frame >> 4` reaches four, all ordinary slots are admitted. The flag controls
mask capture; the fighter drawing call still occurs.

The finished word is read again after the three fighters. If nonzero, the
exit word increments with sixteen-bit wrap, and a **signed** comparison
branches away when the new value exceeds eighteen. This happens before
history capture, replica drawing, preview-word advancement and the tick
wait. Raw high-bit or wrapping words therefore do not obey an unrestricted
unsigned “at least nineteen” interpretation.

Starting with an exit count of zero and a stable finished flag gives
eighteen blank captures and replica draws, followed by exit on visit
nineteen. Under the stated no-other-history-writer assumption, all sixteen
slots have become blank after sixteen captures. The final two drawing
visits retain that blank history. The analyzer checks sixteen initial
ring phases using the actual selector and the previously checked blank
capture result. The read samples are independent; this timeline explicitly
assumes stable state for each visit.

## Reproduce and interpret the evidence

```sh
python3 tools/analyze-title-replica-contracts.py \
  --image /path/to/unpacked-ikplus.bin \
  --source source/ikplus.asm --check
```

The checker pins the complete reference image and every instruction in its
six primary and two support spans. It checks source bytes, mnemonics and
exact instruction boundaries, including rejection of extra interior rows.
It does not depend on operand-label spelling or an older generated manifest.

The two bit-dependency maps cover all input-bit combinations for their
restricted straight-line operations. Seventy-six numeric input pairs,
including high-word bits and both X states, separately exercise both
primitive routines. Twenty-two complete half captures and twenty-two
complete quarter captures compare ordered writes, source reads, preserved
registers, condition codes and **352,000 output pixel comparisons** with
the separate pixel model.

The remaining domains are 5,632 table selections, all 65,536 copier height
prefixes, seven complete copier cases, eighteen complete twenty-two-replica
draws, 196,608 frame/slot gate combinations, thirty-two finished gate cases,
all 65,536 exit counter words and sixteen bounded drain timelines.

The literal evaluator abstracts balanced JSR/RTS and MOVEM stack traffic;
it does not simulate bus cycles, interrupts, raster output, external
fighter/AI services or a complete startup. Full replica draws use supplied
runtime masks. Memory preservation and local sampling contracts do not
establish a live palette, duration, ordinary concurrent write or newly
observed visual defect.
