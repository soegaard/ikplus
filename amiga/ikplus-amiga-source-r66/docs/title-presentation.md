# Title presentation and display effects (R4, refined through R14)

R4 recovers the title presentation as a coordinated sequence of small
subroutines. The main thread animates and captures fighters; a VBlank
service independently runs the title-stage table. This explains how the
logo, credits, rearranged production card, moving fighter copies and
keyboard-controls panel can share the screen.

The maintained reconstruction is in
[title-presentation.cnf](../disassembly/annotations/title-presentation.cnf),
and the readable instructions are in
[ikplus.asm](../source/ikplus.asm). All addresses here are runtime
addresses. Subtract `$0600` to obtain an unpacked-file offset.

R12's [puzzle contracts](title-puzzle-contracts.md) and
[reproducible manifest](title-puzzle-contracts.json) refine the tile reveal,
strip schedules, palette rotation and plane-specific split described below.
They use static instruction/data checks and bounded word/pixel models.

R14 adds the [miniature-fighter contracts](title-replica-contracts.md),
[palette and help-stream contracts](title-palette-contracts.md) and
[panel-painter contracts](title-panel-contracts.md). These pin exact sample
positions, state-read order, palette-word handling and drawing boundaries.
Their accompanying manifests retain reproducible instruction and model evidence.

## Reading order

| Address | Entry | Role |
| --- | --- | --- |
| `$24AC` | `RunTitlePresentation` | Prepare buffers and particles, wait for the preview signal, run fighter captures, then enter ordinary play |
| `$120C` | `ServiceTitleVBlank` | Existing interrupt-service entry that calls the recovered stage dispatcher |
| `$2A98` | `StepTitlePresentation` | Maintain stage state, publish palette values and call the selected handler |
| `$2B02` | `TitleStageHandlers` | The table describing presentation order |
| `$280A` | `DrawTitleFighterReplicas` | Copy delayed normal/mirrored masks to 22 display locations |
| `$28C8` / `$290C` | `CaptureHalfSizeFighterMask` / `CaptureQuarterSizeFighterMask` | Populate the two 16-frame histories |
| `$2F1E` / `$308E` | `InitializeTitleParticles` / `StepAndDrawTitleParticles` | Initialize and render the introductory points |
| `$5206` / `$53CA` | `TitleStageRevealPuzzleTiles` / `TitleStageSlidePuzzleStrips` | Assemble and move pieces of the production card |
| `$55F6` | `TitleStageSplitCard` | Move selected bitplanes outward, then inward, in two split passes |
| `$5720` | `FadeTitlePaletteTowardTarget` | Move each RGB nibble toward a selected target palette |
| `$58E0` | `TitleStageAnimateHelpColors` | Interpret the help panel's color stream and rotation commands |

These names describe observed code/data behavior. They are not recovered
original-author identifiers.

## The two cooperating control paths

`RunTitlePresentation` resets stage flags, chooses `$70000` as the display
buffer and `$78000` as the drawing buffer, resets restoration and collision
pointers, and clears selected screen/work areas. It disables human control
and enables computer control outside ordinary fighting. It initializes
the title particle records and copies the logo panel into the central
display area. Its wait loop at `$25B4` then waits for the palette stage
at `$4FB2` to set `TitleFighterPreviewReady`.

The fighter setup after that wait has a retained-register detail. It clears
D0.W once at `$25BE`, then visits slots 2, 1 and 0. Each pass calls
`ForceFighterMove` at `$25DA` and subsequently loads D0.B with `$57` to
store the blank visible pose. Because the loop does not clear D0 again,
the forced active moves are `$00` for slot 2 and `$57` for slots 1 and 0;
all three visible poses and requests are respectively `$57` and `$00`.
The active move and visible pose are separate fields.

Move `$57` is outside the 41 nominal move IDs. Its setup reads start byte
`$9E61=$17` from the pose stream, producing cursor 23; its end lookup is
`$9E62=$05`. If the ordinary animation end test sees that unchanged state,
23 is already beyond 5 and it reselects a requested move. Subsequent
control decisions remain separate. This is a verified setup path, not a
claim about a faulty animation observed in play. The complete argument
widths and the matching high-score-browser loop are documented in
[fighter-control-contracts.md](fighter-control-contracts.md).

Once released, the foreground loop advances the three fighters using the
existing computer-control and animation routines, captures their mask,
and produces the delayed replicas. `TitlePreviewFrame` (`$96C`) determines
the ring-buffer slot and each replica's phase. During the initial preview
frames, capture is enabled progressively for the fighter slots. After
`TitleScriptFinished` is set, capture is disabled and the loop counts 19
visits before restoring the ordinary scene and calling `StartFightGame`.

Meanwhile, `ServiceTitleVBlank` calls `StepTitlePresentation`. Its state is
separate from the preview-frame counter:

| Address | State | Meaning |
| --- | --- | --- |
| `$095E` | `TitlePaletteStepCounter` | Component-fade pacing counter |
| `$0960` | `TitleStageIndex` | Current presentation-table index |
| `$0962` | `TitleStageAdvanceRequested` | The handler has finished and requests the next stage |
| `$0964` | `TitleScriptFinished` | No further executable stage is selected |
| `$0966` | `TitleStageTicks` | Service count for the current stage |
| `$0968` | `TitleExitFrameCount` | Foreground visits after the script finishes |
| `$096A` | `TitleFighterPreviewReady` | The title palette is ready for the foreground fighter preview |
| `$096C` | `TitlePreviewFrame` | Foreground history/replica phase |

The dispatcher increments the stage timer and publishes a palette using
the **old stage index**, before consuming an advance request. When an
advance is requested, it tests the finished flag; if clear, it clears the
request, increments the stage index and clears the stage timer. Thus one
call can publish the old stage's palette and execute the new stage's
handler. The finished test is inside that advance branch, rather than an
unconditional early gate on the dispatcher.

The table has **33 physical pointers**, including a final pointer to the
idle handler. In the normal advancing sequence, the comparison at `$2ADA`
rejects the shifted index at `$80`, so **indices 0–31 are called** and
reaching 32 sets the finished flag without executing the trailing pointer.
This is not a bound on every supplied raw index word: the word shift and
signed comparison can wrap or admit an address outside those normal slots.

`MainExecutionFrozen` (`$94C`) suppresses the indirect handler call after
the earlier counter, palette and stage-advance work. The handler-pointer
read also precedes this freeze test. A frozen call therefore still performs
that indexed memory read when it reaches the selection path.

## Presentation stages

The sequence below follows the actual pointers at `$2B02`. Short copy and
clear handlers generally request advancement immediately; waits and fades
keep their stage selected until their own conditions are satisfied.

| Index | Handler address | Observable operation |
| ---: | --- | --- |
| 0 | `$2B86` | Idle until an advance is requested |
| 1 | `$2B8C` | Initialize the particle-effect raster/color state |
| 2 | `$2BA4` | Animate particles, Copper color band and timed palette changes |
| 3 | `$4E20` | Run the point renderer for a short five-tick stage |
| 4 | `$4E56` | Fade the point palette toward the accent target |
| 5 | `$4E8A` | Fade the points to black |
| 6 | `$4E9E` | Clear the displayed 320×200 four-plane screen |
| 7 | `$4ED8` | Copy the logo panel |
| 8 | `$4EE6` | Mask-composite the upper credits |
| 9 | `$4EF4` | Mask-composite the lower credits |
| 10 | `$4F22` | Approach the first logo/credit palette |
| 11 | `$4F52` | Approach the second logo/credit palette |
| 12 | `$4F82` | Approach the third logo/credit palette |
| 13 | `$4FB2` | Reach the preview palette and signal `TitleFighterPreviewReady` |
| 14 | `$4FD0` | Hold until the stage counter reaches 300 |
| 15 | `$5002` | Fade toward a red credit palette |
| 16 | `$5032` | Fade the credit palette entries out |
| 17 | `$5062` | Copy the full credit panel, clear surrounding bands and mark its pixels for the upper palette group |
| 18 | `$5082` | Hold for 50 stage ticks |
| 19 | `$5094` | Fade the credit panel out |
| 20 | `$50C2` | Clear the central panel and upper palette entries |
| 21 | `$5104` | Hold for 20 stage ticks |
| 22 | `$5136` | Initialize the tile reveal and its palette |
| 23 | `$5206` | Reveal the 60 production-card tiles |
| 24 | `$53CA` | Execute the selected strip-sliding schedule |
| 25 | `$55A4` | Cycle colors until the signed stage counter reaches 200 |
| 26 | `$55DE` | Initialize two 80-service split passes |
| 27 | `$55F6` | Move plane 1 horizontally and plane 0 vertically outward, then planes 3 and 2 inward |
| 28 | `$50C2` | Reuse the central-panel clearing handler |
| 29 | `$50A4` | Wait 50 ticks and reset help-color cursor/rotation state |
| 30 | `$5712` | Copy the controls/help panel |
| 31 | `$58E0` | Advance the help color stream and encoded rotations |

These are service-counter thresholds, not newly measured wall-clock
durations. Several stages share helpers and some table entries share an
entire handler.

## Delayed fighter replicas

The title uses the existing fighters and their generated one-bit masks.
It does not carry a separate complete set of miniature fighter animations.

`CaptureHalfSizeFighterMask` reads from the mask region beginning at
`$67FA0`. Through `CompressTitleMaskWords` (`$294A`), half-size output
pixel `(x,y)` takes input pixel **`(2x+1,2y)`**: odd X columns and even Y
rows. The result is a **160×40 one-bit image, 800 bytes**. It also reverses
word bits and word order to produce a horizontal reflection.
`CaptureQuarterSizeFighterMask` repeats the operation on the normal half
capture, giving an **80×20 image, 200 bytes**, whose pixel `(x,y)` takes
original input **`(4x+3,4y)`**. Neither stage averages neighboring pixels.

The capture routines preserve `D0-D7` and `A0-A6`. Both receive the normal
destination in `A1`; the quarter-size routine also receives its source in
`A0`. Mirrored output begins at the normal destination plus `$F1E0`.
The condition-code register is changed, despite preservation of the
general registers.

| Table | Contents |
| --- | --- |
| `$26EE` | Sixteen pointers to 800-byte large history slots |
| `$272E` | Sixteen pointers to 200-byte small history slots |
| `$276E` | Twenty-two phase offsets |
| `$2785` | Twenty-two normal/mirrored selectors |
| `$279B` | Twenty-two height selectors, 40 or 20 |
| `$27B2` | Twenty-two absolute display destinations |

`DrawTitleFighterReplicas` adds each phase offset to the low byte of the
preview counter and masks the result to 0–15. It reads the preview word
separately for each of the 22 entries. Height 40 selects the large history;
every other byte selects the small history. A negative mirror selector
adds `$F1E0` to the chosen source pointer. The foreground captures the
current ring slot before drawing these replicas, so stored phase offsets
`+4` and `+3` select samples aged 12 and 13 frames under the normal
successive frame sequence.

`BlitTitleFighterReplica` (`$29E0`) copies 20 bytes per scanline for the
40-row image, or 10 bytes for the 20-row image. It advances the destination
by 160 bytes per scanline. The destination table selects particular
bitplane addresses; the copied history itself contains one-bit masks.
The 22 stored entries perform 3,400 copy stores covering 11,600 distinct
destination bytes. Each entry writes one plane, with no transparency or
clipping test. The raw height contract is broader than the two table
values: only 40 selects the longword path, and a zero height enters the
body-first `DBF` loop for 65,536 rows.

During startup, ordinary fighter slots 0, 1 and 2 begin mask capture at
preview words 0, 16 and 32. A nonzero finished word disables each fighter's
mask capture but still permits its screen painting. With that word stable,
the exit counter initially zero and no other mask/history writers, there
are 18 final blank capture/draw visits; visit 19 exits before capture.
All sixteen history slots have been replaced by the sixteenth such visit.
The exit comparison is signed, so this description is qualified by those
initial conditions rather than asserted for every raw counter word.

The histories occupy working RAM outside the loaded image. In particular,
the mirrored large history starts at `$78000`, so simply reading those
addresses from the unpacked file would not reveal initialized title
frames.

## Introductory points and their fixed-point records

`InitializeTitleParticles` writes 300 consecutive 12-byte records at
`$312C`, ending at `$3F3C` (exclusive). R11's
[particle contracts](title-particle-contracts.md) check the complete
initializer and painter, their signed gates and ordered memory writes.
Each record has six big-endian words:

| Offset | Field | Use |
| ---: | --- | --- |
| `+0` | X position | Six fractional bits |
| `+2` | Y position | Six fractional bits |
| `+4` | Signed X increment | Added to X by the point renderer |
| `+6` | Signed Y increment | Added to Y by the point renderer |
| `+8` | Previous bit mask | Erase or retain the old plotted pixel |
| `+10` | Previous byte offset | Locate that old pixel relative to `$70078` |

This representation differs from the bonus balls' 8.8 state. The renderer
shifts positions right by **six**, so 64 internal units equal one pixel.
It constrains X to `$1540 <= X < $3980` and Y to
`$0B40 <= Y < $2580`, corresponding to a central region beginning at
pixel `(85,45)`. A step outside a bound reverses that velocity component
and adds it to the already failed candidate. From a legal starting
coordinate, this cancels back to the old position and reverses the next
step's direction; it does not apply a reflected displacement immediately.

Starting positions come from one of four pointers at `$2F0C`; some
pointers reuse the same pattern. The generator obtains signed random
components through `$2E94`, which calls the word-producing random core
directly. Candidate magnitudes must have a bitwise OR of at least 32.
After multiplication, the code compares only the product's low word,
using a signed test against `$2000`. Within the candidate domain it rejects
products `$2001..$7FFF`, but accepts `$8000..$10000` as well as products at
most `$2000`. Accepted signed components are arithmetically shifted right
once before storage.
That procedure should not be replaced in the commentary by a claim of
Euclidean speed normalization.

`StepAndDrawTitleParticles` uses a 16-word bit-mask table at `$306E` and
the four-plane scanline stride of 160. Its base is `$70078`, plane 3 of
the fixed display buffer. The last two record words make it possible to
erase the previous pixel before plotting the new one.

Within the long particle stage, ordinary timer values 0–299 move all
300 records. At tick 300, `RedirectTitleLeadingParticles` changes the
first 25 velocities after the painter call, provided the earlier raster
increment arm does not bypass that test. Timer values 300–389 move the
first 25 and erase the other 275 without moving them. Values 390–32767
retain the leading points' old pixels as trails. These are signed-word
tests: negative timer words take the all-300 path. The next presentation stage resets
the stage timer, so that gating must not be described as permanently
deleting the other records.

## The Copper color sweep

`SelectTitleWipeCopper` (`$2CB8`) updates and selects the Copper program
at `$2D3C`. It contains display setup and successive palette bands.
`UpdateTitleWipeCopperWaits` patches nine WAIT words using the raster
offset at `$2B88`.

The patcher forms `(offset << 8) + $3401`, writes `$2D68`, increments by
`$0100`, and writes **the same `$2D68` word again**. It then writes the
following line values at `$2D8C`, `$2DB0`, `$2DD4`, `$2DF8`, `$2E1C`,
`$2E40`, `$2E64` and `$2E88`. R4 preserves both writes; it does not
silently tidy this into a different sequence.

The Copper program is data for another processor. It remains data in the
68000 listing, including its final `$FFFFFFFE` end wait. These writes
modify Copper-list parameters, not 68000 instruction encodings.

## Tile reveal, strip moves and card separation

The production-card area is a **10×6 grid of 60 tiles**, each 16 pixels
wide and 13 rows high: 160×78 pixels at screen X 80–239, Y 61–138.
`GetTitlePuzzleTileAddress` computes an address from a tile index using
its quotient and remainder upon division by ten. Each row of tiles advances
by `13 × 160` framebuffer bytes; each column advances by two bytes within
a plane. The reveal replaces all four plane words on each of thirteen
scanlines, copying 52 words per tile from the startup-converted title sheet.

The reveal chooses a destination stride from **7, 37, 13 or 17**. Each is
coprime to 60, so repeatedly adding that stride modulo 60 visits all
destination cells exactly once. A 60-byte lookup table supplies the
source tile for the current destination. Zero at `$62A` selects map/schedule
A; any nonzero word selects B. This flag is separate from the German-text
flag at `$632` and is sampled again on each reveal or strip-dispatch call.

Map A is a permutation of source IDs 0–59. Map B repeats source ID 30 and
omits ID 10, but the two prepared 104-byte tiles are identical. Both stored
schedules therefore restore the same source bitmap. Each first discards
blank source tile 11; subsequent moves discard the newly blank cell.
These are bitmap and dataflow results from the
[R12 bounded models](title-puzzle-contracts.md), not a new playthrough.

After the reveal, four word arrays describe each strip move: column,
row, length and direction. The normal schedule runs 14 moves; the
alternate schedule runs 15. The direction table at `$53BA` contains
verified pointers to:

| Direction index | Helper | Exact touched region per pixel visit |
| ---: | --- | --- |
| 0 | `$5470`, `ShiftTitlePuzzleStripRight` | Thirteen rows in all four planes; columns `column..column+length`, using LSR/ROXR |
| 1 | `$5552`, `ShiftTitlePuzzleStripDown` | One word per plane through `(length+1) × 13` scanlines from the selected tile; initially zero carried words clear the first row |
| 2 | `$54B4`, `ShiftTitlePuzzleStripLeft` | Thirteen rows in all four planes; columns `column−1..column+length−1`, using LSL/ROXL |
| 3 | `$5504`, `ShiftTitlePuzzleStripUp` | Begin one tile row above the selected tile; copy `(length+1) × 13−1` subsequent scanlines upward, then clear the final four word slots |

The horizontal touched width is **length+1 words**, and the vertical
height is **(length+1) × 13 scanlines**, including the receiving neighbor.
Each horizontal plane row seeds its own X carry; the LEA/DBF loop preserves
it between adjacent words, without carrying into another plane or scanline.
Sixteen horizontal steps or thirteen vertical steps complete a tile-sized
displacement and set the move-finished flag.

The dispatcher then clears that flag, increments the move index and clears
the pixel-step count. It recognizes an exhausted schedule on the following
visit. Layout A takes **203 movement visits plus one terminal visit**;
layout B takes **216 plus one**. Both the reveal and move dispatcher contain
an `ANDI.W #0` followed by a conditional branch (`$5218` and `$53D4`).
Those masks are literally zero and impose no hidden frame-rate throttle.

The later split uses two passes of 80 executed calls. Horizontal shifts
run on each call; vertical copies run when the separately sampled master
byte has bit 0 set. Its planes and directions are:

| Initialized pass | Horizontal helper | Vertical helper |
| --- | --- | --- |
| First, passes word 2 | Plane 1: left 80 pixels left, right 80 pixels right | Plane 0: outward |
| Second, passes word 1 | Plane 3: left 80 pixels right, right 80 pixels left | Plane 2: inward |

Each horizontal half is an independent five-word chain. Pixels do not
cross the center between halves. The loop processes **79 rows**, Y 61–139,
including one boundary row beyond the 78-row reveal. Eighty calls clear
the selected plane's two halves. The 160th split call requests advancement
immediately, leaving the visits word at 80 and the passes word at zero.
Forty vertical copies per pass assumes alternating master-byte parity;
the split counter alone does not establish that input sequence.

For the vertical helper, relative row 0 means Y 61 and row 78 means Y 139.
On the first pass, old plane-0 rows 1–39 become rows 0–38, and old rows
39–77 become rows 40–78. Old row 39 supplies both halves before the same
center row is cleared twice through aliased pointers. On the second pass,
plane-2 rows 0 and 39 clear, old rows 0–37 become rows 1–38, and old rows
41–78 become rows 40–77. Row 39 receives two ordered copies before its
clear; **row 78 is read but never cleared or written**. A nonzero plane-2
boundary row can repeatedly feed the lower region. The preceding center
clear covers this row, but the split helper itself does not guarantee its
contents or exclude other writers.

During these card effects, `CycleTitlePuzzleColors` (`$55BC`) rotates
palette entries 9–15 **on each executed call whose sampled master byte
has low bits 00**. It has no local once-per-tick latch. The rotation copies
whole words: old entry 15 becomes entry 9, and old entries 9–14 become
10–15. The dispatcher publishes colors before calling the stage; this
helper updates the palette in RAM. Exact instruction, table, footprint and
model evidence is retained in [title-puzzle-contracts.json](title-puzzle-contracts.json).

## Palette transitions and help-color commands

`FadeTitlePaletteTowardTarget` takes a pointer to 16 target color words
in `A1` and an update interval in `D0.W`. The counter increments and is
masked to 0–15 before a **signed** interval comparison: intervals at most
zero always admit an update, while positive intervals 16–32767 never do.
For all 16 current colors, an admitted pass compares and adjusts each of
the three four-bit RGB components by one step, retaining the high nibble.
Completion needs a later admitted pass that finds no differences and sets
`TitleStageAdvanceRequested`; the pass making the last color change does
not set it. Gated and changing passes retain any previous advance value.

This common helper explains many short stage routines: they supply a
different target palette and interval, then return. The current 32-byte
palette is at `$2A5A`; the initial black palette is at `$2A1A`. Palette
tables between the handlers remain data.

The final help-panel effect has a different representation. It slides
an eight-word window into palette entries 8–15, copying **complete 16-bit
words** without stripping their high nibbles. The low 12 bits represent
the Amiga color; a nonzero high nibble loads that many cycles of an
eight-step rotation. Values such as `$EEEE`, `$4EEE` and `$3000` therefore
combine color with control information. They remain data even where their
bit patterns resemble opcodes.

The cursor begins at `$579C`, with preceding zero words providing the
initial window. State at `$96E`, `$970`, `$972` and `$974` stores the
stream cursor, remaining rotation cycles, steps and service delay. The
recurring delay is reset to three after an update. An update is admitted
only when the old delay's low nibble is one. Starting from zero first
decrements to `$FFFF` and takes sixteen calls to admit the first update;
the preparation stage retains the previous delay word.

The ordinary stream path loads **154 of the 162 stored words** and performs
144 rotation updates. Its last consumed word is `$3000` at `$58CE`, which
advances the cursor from 132 to 134 and loads three cycles of eight steps.
The next admitted call meets the cursor limit **before** rotating, leaving
those cycles unexecuted and the final eight stored words unused. The
[R14 palette guide](title-palette-contracts.md) records complete wrapper
timelines and the raw word-domain limits separately.

## Graphics-sheet layout and exact copy counts

The title sheet begins at `$248CA` and contains the logo, help panel,
credits and production/publisher card. Its stored layout places four
plane words together for each 16-pixel group. Startup `$1BF8` converts
each 160-byte scanline into four contiguous 40-byte plane rows, in place,
for 200 scanlines. The title helpers then use that **runtime layout**.

The asset identities were checked by reproducing that word rearrangement
and decoding the resulting bitplanes. This is a static inspection of the
original data, not a new emulator playthrough. The credits contain Archer
Maclean and Dave Lowe; the main logo and keyboard-controls panel are also
identifiable. Directly treating the untouched file bytes as four runtime
plane rows produces misleading images.

| Helper | Source | Operation and exact row count |
| --- | --- | --- |
| `$5974` | `$248CA` | Copy the logo panel: 20 bytes per plane, **121** rows |
| `$59BE` | `$293CA` | Mask-composite upper credits: **41** rows |
| `$59D2` | `$2ACCA` | Mask-composite lower credits: **41** rows, ending with prepared background row 0 |
| `$5A3E` | `$293CA` | Copy full credit area: **81** rows; two **22**-row clears erase the last two copied rows |
| `$5AC6` | Current credit display | OR lower-plane pixels into plane 3, assigning nonzero pixels to the upper palette group |
| `$5AF2` | `$248DE` | Copy the controls/help panel: **120** rows |

The unusual counts follow the actual DBF initial values. They include
the original extra boundary rows; this reconstruction does not change
them to match nominal panel heights. The masked copies derive opacity
by ORing the four source planes, so zero-color source pixels preserve
the existing destination.

These painters address the fixed framebuffer at **`$70000`**, independently
of the display/drawing pointer fields, and use X 80–239. Upper and lower
masked credits share source row 160 and destination Y 102, so their shared
boundary composes idempotently. The lower and full copies reach source
`$2C5CA`, the first row of the prepared background following the title
sheet. The full copy writes Y 62–142, then its lower clear covers Y 141–162,
leaving 79 copied rows at Y 62–140.

The logo includes Y 160, while help copying and center filling end at
Y 159. `TitleStageClearCenterPanel` repeats twenty runtime bytes from
`TitleBlackPalette` across each plane and then copies the first sixteen
of those bytes into palette entries 8–15. It is a zero clear when that
runtime pattern is zero; it does not construct zero values itself.
The separate full-screen clear does construct zeros. The
[panel contracts](title-panel-contracts.md) give the exact ordered writes,
palette installation and plane-3 color promotion.

## Recovered boundaries and limitations

The original R4 fragment added **2,954 bytes of instruction coverage in 22 ranges**.
The code ranges intentionally stop around the inline data. Particularly
important separations are:

| Data region | Why it remains data |
| --- | --- |
| `$2B02..$2B86` | Stage-handler pointer table |
| `$2B88..$2B8C` | Mutable raster/color state |
| `$2C54..$2CB8` | Particle palettes and color ramp |
| `$2D3C..$2E90` | Copper program |
| `$2FBA..$2FE2` | Particle direction words and pointers |
| `$306C..$308E` | Padding and 16 pixel masks |
| `$312C` onward | Particle/work RAM, not an executable gap |
| Palettes between `$4E36` and `$5136` | Stage-specific RGB targets |
| `$5180..$5206` | Tile state, stride choices and source maps |
| `$52CC..$53CA` | Strip state, schedules and handler pointers |
| `$55DA..$55DE` | Split counters between routines |
| `$578C..$58E0` | Help-color stream, lead-in and trailing data |
| `$5B30..$5B42` | Existing pause-animation data before `RunPauseMode` |

Later passes documented the [residual instruction islands](residual-code.md),
including `$286A`, while retaining their external-reachability limits.
R14 adds internal labels, data names and contracts without changing any
code/data range. The reconstructed stage order and data formats are
grounded in the calls, tables and stores described above; exact on-screen
timing remains subject to the original interrupt/main-loop interaction.
Whole-image assembly and byte-fidelity results are recorded in
[verification.txt](verification.txt).
