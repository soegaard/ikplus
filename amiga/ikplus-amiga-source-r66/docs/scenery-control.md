# Scenery control, water services, birds and the visitor

R4 follows the background service from its startup and VBlank entry points
through event selection, restoration and the previously opaque bird and
Pac-Man-style visitor handlers. It also corrects two code/data boundaries
and identifies an overlap between a cleanup instruction and the base used
for the scenery stencil.

The maintained changes are in
[scenery-control.cnf](../disassembly/annotations/scenery-control.cnf); the
complete instructions remain in [ikplus.asm](../source/ikplus.asm). Every
address in this document is an Amiga runtime address. Subtract `$0600` for
the byte offset in the unpacked image.

R12 adds [water runtime contracts](water-runtime-contracts.md) for phase
generation and exact painting writes, and [scenery-event contracts](scenery-event-contracts.md)
for request priority, random consumption, placement and periscope byte scripts.
R13 adds [bird contracts](bird-runtime-contracts.md),
[spider/crawler/fish contracts](creature-runtime-contracts.md),
[leaf/visitor contracts](leaf-visitor-contracts.md) and
[the exact reset contract](scenery-reset-contracts.md).

## The two external entry points

| Entry | Target | Caller and purpose |
| --- | --- | --- |
| `InitializeScenery`, `$1894C` | `ResetSceneryState`, `$18958` | Called during startup at `$1816` |
| `ServiceSceneryInterrupt`, `$18952` | `StepWaterAndScenery`, `$18C42` | Called from the game VBlank handler at `$1166` |

Each entry consists of an absolute `JMP`. The target eventually returns
with `RTS` to the caller of the entry stub. Despite its name, the scenery
interrupt service is not itself a CPU interrupt-vector handler and does
not return with `RTE`.

`ResetSceneryState` seeds the water tables, clears the active event and
four request words, resets the visitor path and three periscope words,
forgets four previous-draw addresses and zeros sixteen landed-leaf
history entries. It retains shared X/frame/tick/motion, the bird bank,
fish timing/init, periscope body/wake state, extended X/Y/init/frame and
the landed-leaf cursor. Its 126 writes cover 236 distinct bytes; no
framebuffer is read or written, so forgotten marks are not erased by
this local reset. The detailed field map is in the
[R13 reset audit](scenery-reset-contracts.md).

The reset also stores `$18C7E` in `WaterPhaseHandlerPtr` (`$18848`). The
recovered tick path calls `$18C7E` directly; the stored pointer is not
evidence of an indirect call on that path. Startup calls the reset at
`$1816` only on its cold branch: signature equality at `$17F2` skips to
`$18C2`, past this call.

The water initializer at `$18A1E` copies 21 initial phase bytes to
`WaterRowPhases` (`$18869`) and fills the following 21 step bytes at
`$1887E` with 31, equivalent to minus one modulo 32. It clears 21-word
work areas at `$188BE` and `$188E8`, then initializes `$188CA/$188CC` to
32. The former area contains the foam routine's eight active destination
offsets; the latter holds the reflection's 21 pattern offsets.
The two byte-mask arrays are not cleared by this initializer. Their zero
values in the loaded image differ from retained masks on a repeated call.

## One serviced frame

`StepWaterAndScenery` performs these operations in this order
(`$18C42..$18C7E`):

1. Restore the previous fish, crawler and periscope marks, each guarded
   by its active event ID and saved destination address.
2. On an even `MasterVBlankTick`, call `AnimateWaterPhases`.
3. Paint the shoreline, foam and sun reflection.
4. Increment `SceneryTick` and dispatch the current event handler.

Only phase advancement is halved at this point. The three water painters
and the event dispatcher execute on every call that reaches this service.
The outer VBlank handler has its own title, freeze and screen-update
gates, so these are serviced-call relationships rather than a promise
that every routine executes on every hardware VBlank.

The twenty-one phases advance modulo 32. `WaterPhaseTick` at `$1884E`
increments on each phase update. Its wrap to zero admits the additional
drift step at `$191A0`; `WaterDriftTick` then increments and its high
nibble selects a four-entry moving window in the sixteen drift bytes.
For row `r`, that step's table index is
`((WaterDriftTick >> 4) + (r & 3)) & 15`, and the resulting phase is again
masked to 31. The dispatch relationship establishes why the drift is
much slower than the ordinary water oscillation.
The phase routine builds masks and reflection offsets before calling drift.
Current painting therefore uses the already generated masks, while foam
relocation can read phases changed by that later drift step.

## There is one current scenery event

`DispatchCurrentSceneryHandler` at `$19214` masks `SceneryEventId` to
three bits and indexes the eight absolute pointers at `$191F4`:

| Event ID | Handler | Visible role |
| --- | --- | --- |
| 0 | `$1922C`, `DispatchSceneryEvents` | Wait for or select a new event |
| 1 | `$193E6`, `AnimateFlyingBirds` | A small flock of birds |
| 2 | `$196A2`, `AnimateHangingSpider` | Hanging spider |
| 3 | `$1992C`, `AnimateTinyCrawler` | Small crawling creature |
| 4 | `$19A04`, `AnimateJumpingFish` | Jumping fish |
| 5 | `$19CE4`, `AnimateFallingLeaves` | Falling leaf and landed-mark history |
| 6 | `$19ED8`, `AnimatePacmanVisitor` | Circular mouth-opening visitor |
| 7 | `$1A182`, `AnimatePeriscope` | Periscope body and wake |

One event can display multiple objects: the bird artwork contains a flock,
and landed leaves persist as remembered marks. This does not imply
independent, simultaneously running state machines for all seven event
types. The current handler is selected by one byte.

### Selection rules

The scheduler clears the event ID to zero and returns immediately in
bonus modes 5 or 7, or while `HighScoreBorderEnabled` is nonzero
(`$1922C..$1924A`). These gates suppress **new selection** at ID zero;
they are not a global test inserted into every active-event handler.

It then applies request priority:

| Request word | Effect |
| --- | --- |
| `$18912`, `VisitorEventRequested` | Select extended event 6 |
| `$18918`, `PeriscopeEventRequested` | Select extended event 7 |
| `$18914`, `FishEventRequested` | Prepare the basic fish group |
| `$18916`, `BirdEventRequested` | Prepare a randomly selected bird site |

The visitor request takes priority over the periscope request. Both take
priority over fish and bird requests. The extended selector consumes its
request word immediately; fish consumes its request during first-frame
initialization (`$19A20`), and birds clear their request when reaching the
endpoint (`$19430`).

Without an explicit request, selection requires
`(SceneryTick & $FD) == 0`, so the low byte must be **0 or 2**. The counter
is incremented by the dispatcher even while ID zero waits. The code
already consumes one random value before testing that normal scheduling
gate, then obtains another value when the gate passes. This ordering
matters when reproducing the retail random sequence.

A decisive random value below `$80` selects a basic group using its low
five bits. The high two bits index the four bytes `1,2,3,4` at `$19366`;
the low three bits initially identify a site. Three parallel 32-byte
arrays at `$19376/$19396/$193B6` supply coarse X, Y and color flags.
Crawler sites instead cycle through an eight-entry cursor. Fish later
replace their provisional coordinates using their own sixteen-position
tables and choose direction/repeats in their handler.

The other normal branch enters `ChooseExtendedSceneryEvent` (`$19C1A`).
Its sixteen-byte table at `$19C74` contains thirteen entries for leaves,
one for the visitor and two for periscopes. Those are **table weights**,
not measured event-frequency percentages: timing, active-event duration,
request overrides and random-generator history also affect what appears.

## Shared state and coordinate systems

| Address | Field | Representation |
| --- | --- | --- |
| `$18850` | `SceneryEventId` | Current event byte, 0 through 7 |
| `$18851/$18852` | `SceneryY` / `SceneryCoarseX` | Shared byte coordinates for basic events |
| `$18853` | `SceneryFrameIndex` | Shared animation/progression byte |
| `$18854` | `SceneryTick` | Service counter low byte |
| `$18858` | `SceneryMotionFlags` | Event-specific direction/phase flags |
| `$18859` | `SceneryMonochromeColor` | Zero/nonzero selects plane-0 silhouette color |
| `$18860/$18861` | `CrawlerSiteCursor` / `ScenerySiteIndex` | Site-selection state |
| `$18863` | `SceneryRepeatCount` | Repeat state used by the fish handler |
| `$18865` | `BirdFrameBankOffset` | Byte offset 0, 40, 80 or 120 |
| `$18866..$18868` | Fish timing/init bytes | Frame tick, period and initialization flag |
| `$18928/$1892C/$18930` | Previous bird/fish/crawler addresses | Remembered framebuffer destinations |
| `$18934` | `LastSpriteDrawAddress` | Shared painter's latest destination output |
| `$19BCC` | `ExtendedPreviousDrawAddress` | Shared remembered address for events 5, 6 and 7 |
| `$19BD0/$19BD2` | `ExtendedSceneryX/Y` | Shared word coordinates; X units depend on the handler |
| `$19BD4` | `ExtendedSceneryNeedsInit` | Shared word initialization flag |
| `$19BD6` | `PacmanFrameIndex` | Visitor frame counter |
| `$19BD8` | `LandedLeafDrawAddresses` | Sixteen longword addresses in a circular history |
| `$19C18` | `LandedLeafCursor` | Index masked to 0 through 15 |

The basic event X byte generally denotes two-pixel coarse units.
The leaf and visitor handlers pass their word X to the **pixel-X** entry
at `$1BAFE`. The periscope prepares a coarse word X for `$1BB12`.
The shared word field therefore must not be assigned one universal
coordinate scale. Both painter entries apply a four-byte destination
correction, making the visible image begin 32 pixels left of the
unadjusted horizontal anchor.

## Birds: small CPU-painted silhouettes

The handler at `$193E6` admits a call only when `SceneryTick & 3` is zero.
There is no once-per-tick latch: a rejected call skips movement, restoration
and drawing. An eight-byte direction table at `$193D6` chooses byte-wrapped
`X+1` for zero or `X-1` for nonzero. The adjacent endpoint table at `$193DE`
is tested against the new coarse X. Equality clears the event and request,
restores the old mark and returns without drawing the endpoint. Ordinary
site indices are 0–7; the handler itself does not mask the site byte.

The artwork at `$1944A` is **160 bytes**: four banks, each containing four
16-by-5 one-bit frames. Bank zero shows a single flapping bird; the other
banks add a second silhouette at different relative positions. The
source masks were rendered directly for identification. These are not
inferred merely from movement direction or a remembered game feature.

`DrawBirdFlock` (`$1954E`) first restores the old mark, then computes and
saves the new destination before rejecting coarse X below 8 or at least
176. Even a rejected position therefore leaves a newly remembered address.
The source offset is `(BirdFrameBankOffset + 10*(SceneryCoarseX & 3)) & 255`:
the addition wraps as a byte. Ordinary bank values are 0, 40, 80 and 120.
The painter shifts by `2*(SceneryCoarseX & 7)`, applies the scene stencil
and fixed edge masks, and writes **both framebuffers**.

Opaque silhouette bits clear planes 1, 2 and 3 independently in each
buffer; their pixels outside the mask survive. Plane 0 instead derives
its result from `$78000`, applies the shared color flag and copies that
result to both buffers. Even zero-mask edge words are read and written,
so differing plane-0 pixels in `$70000` can be replaced outside the bird
silhouette. Addresses are flat: edge accesses can cross a plane-row
boundary. The [bird audit](bird-runtime-contracts.md) gives the exact
footprints and bounded pixel comparisons.

The saved address at `$18928` includes the four-byte left adjustment.
`RestoreBirdBackgrounds` (`$194EA`) masks the address with `$7FFE` to
obtain a buffer-relative offset, then copies four-byte-wide strips from
`$2C5CA` into both `$70000` and `$78000`, in four planes and five rows.
Only a full zero saved pointer skips restoration; a nonzero pointer can
normalize to offset zero. The routine does not clear the saved address
itself; this differs from the fish/crawler/periscope wrappers.

## Spider, crawler and fish

The spider uses its own seven-row painter, copying background plane words
through two 16-word mask slots into both fixed framebuffers. It bypasses
the scenery stencil. Successive one-row descents leave the previous
single-pixel top row outside the next paint window, producing the thread;
ascent erases it. Its tick and signed phase gates are documented in the
[creature audit](creature-runtime-contracts.md).

The crawler's low-two-bit tick test gates progression and endpoint checks,
but other calls still draw. Its twelve stored five-row cells have a blank
fifth row, and the shared painter receives four rows. The fish receives
fourteen rows; its apparent vertical arc is in the artwork, while its Y
field remains fixed after initialization. Fish initialization retains the
old tick and immediately advances it. Both a cycle restart and final
completion return before painting; only a restart applies the eight-unit
coarse-X cycle step. The separate pose-six adjustment moves X by four.

## Falling leaves and persistent marks

`AnimateFallingLeaves` at `$19CE4` samples drift and redraws on every call.
Only Y advancement and its fresh landing-threshold sample require an odd
master byte. Initialization chooses one of sixteen paired X/Y entries,
adds 32 to X, forgets the moving address and continues through the same
service call. The horizontal correction adds three when signed X is below
242; it does not clamp X to that value.

An airborne leaf paints two rows into `DisplayFramebufferPtr`. Its next
cleanup restores three rows in both fixed framebuffers. Leaf paints set
`A5` to zero and use the fixed edge masks, without scenery-stencil stepping.

Landing paints into `$78000` and then `$70000` **before** restoring the old
entry selected by the sixteen-slot history cursor. It records the second
new paint's address, advances the cursor modulo sixteen and clears the
moving address. The old three-row restoration rectangle can overlap and
erase part of the new two-row mark in supplied fixtures. This is a bounded
model result, not a newly observed game defect. The complete ordering and
word arithmetic are in the [leaf/visitor audit](leaf-visitor-contracts.md).

## The mouth-opening visitor

`AnimatePacmanVisitor` is a descriptive name for the inspected artwork,
not a recovered original symbol. The source graphics must first undergo
the startup planar conversion performed by `$1BF8`; reading the stored
image as already converted scanline planes produces misleading pictures.
After that conversion, the two ten-pointer lists at `$19E88/$19EB0`
show the circular visitor opening and closing its mouth in the two
directions.

Four path entries at `$19E68..$19E88` supply signed pixel step, starting
X, terminal X and Y:

| Path index | Step | Start X | End X | Y |
| --- | --- | --- | --- | --- |
| 0 | +1 | 16 | 96 | 108 |
| 1 | -1 | 96 | 16 | 108 |
| 2 | -1 | 352 | 322 | 100 |
| 3 | +1 | 306 | 352 | 100 |

These are stored anchors, before the shared painter's 32-pixel left
correction. The path index persists across visitor events and advances
modulo four only when the current path reaches its endpoint. A single
event runs one table entry, not an uninterrupted four-segment tour.

The handler reads the master byte separately for frame advancement and
horizontal movement. Each advances on its own even sample; assuming both
samples have the same parity is an additional timing assumption. Ordinary
frame indices wrap at ten, but the instruction uses a signed word test,
not a general modulo operation for arbitrary raw frame words. Negative
steps select the left-facing pointer list. Each list has ten stored slots
with repeated pointers to five distinct prepared artwork sources.

Cleanup restores nine rows at the actual remembered framebuffer address,
then clears it. A nonterminal call paints eight rows through
`VBlankFramebufferPtr` at `$644`, the pointer captured by the VBlank
handler. Exact endpoint equality after movement advances the path modulo
four, clears the event and returns without painting. Signed stored X in
`[34,340)` enables the row-stepped scene stencil; edge positions use fixed
masks. The shared painter independently applies its own X masking and
acceptance rules, publishing a zero draw address when it rejects X.

## Restoration and painting have different row-count contracts

The recovered cleanup wrappers make an existing distinction explicit:

| Object | Rows supplied to painter | Rows actually painted | Cleanup DBF value | Rows restored |
| --- | --- | --- | --- | --- |
| Crawler | 4 | 4 | 4 | 5 |
| Fish | 14 | 14 | 14 | 15 |
| Leaf | 2 | 2 | 2 | 3 |
| Visitor | 8 | 8 | 8 | 9 |
| Periscope body and wake | 9 and 4, with wake at Y+7 | Overall extent 11 | 11 | 12 |

`$1BAFE/$1BB12` decrement incoming `D6` before their drawing loop
(`$1BB44`). `RestoreSceneryStrip` at `$19B92` uses `D6` directly as the
`DBF` counter. Consequently the same numeric register value restores
one more row than it paints. Source-cell dimensions and restoration
heights should not be substituted for the actual drawing height.

The new wrappers at `$19904` and `$1A300` follow the already identified
fish wrapper: test the current event ID, load a remembered destination,
restore the strip if nonzero, then clear the saved destination. The
periscope cleanup restores the combined body/wake extent.

### Periscope script and location use separate selectors

The script index at `$1891C` is selected by one random call at `$1A1B0`.
A **second** random call at `$1A1BE` selects a position pair from
`$1A162/$1A172`. The eight scripts are therefore not fixed one-to-one to
the eight locations. Separate selectors do not establish statistical
independence in the actual random stream. Words `$1891E..$18926` hold
script cursor, hold countdown, body frame, wake frame and wake countdown.

R12 labels all eight streams: 194 bytes at `$1A080..$1A142`, each ending
in `$FF`. Hold is tested before token decoding. A high-bit token sets hold
10, but cursor advancement also requires byte `$608 & 3` to be zero on
the decode visit. A marker can therefore be reread and reload its hold.
The `$FE` marker retains a special frame value which paints one row of
body frame zero, followed by the normal four-row wake. `$FF` clears the
event and returns before wake processing or drawing.

The handler samples `DisplayFramebufferPtr` once for both paint calls.
It saves the body address before the wake changes the shared last-draw
field. The [R12 event audit](scenery-event-contracts.md) records this order,
all stored tokens, signed wake-counter domains and bounded script replays.

## Corrections to code/data classification

Two broad ranges in the earlier reconstruction decoded tables as
instructions. Their consumers establish the correct boundaries:

| Range, end exclusive | Correct meaning | Evidence |
| --- | --- | --- |
| `$18D56..$18D9E` | Eighteen longword shoreline destination offsets | Read with `MOVEA.L (A6)+` at `$18DDC` |
| `$18D9E..$18DC2` | Eighteen word offsets into water-mask bytes | Read at `$18DE0`, then used to index the mask bytes |
| `$19366..$1936A` | Four event IDs `1,2,3,4` | Indexed at `$192D4` |
| `$1936A..$1936E` | Four initial group bytes, all zero | Indexed at `$192CC` |

The sun-reflection code ends at `$18D56`, and the shoreline routine starts
at `$18DC2`; the scheduler's final `RTS` ends at `$19366`. R4 returns
**116 bytes** to data rather than presenting plausible-looking but false
`MOVE`, `BTST` or `ORI` instructions.

### The stencil base overlaps the cleanup tail

The helper at `$1A300` ends with:

| Address | Bytes | Instruction |
| --- | --- | --- |
| `$1A320` | `42 B9 00 01 9B CC` | `CLR.L ExtendedPreviousDrawAddress` |
| `$1A326` | `4E 75` | `RTS` |

Painters use **`$1A324`** as `SceneryScreenStencil`, which points into
the final operand word and following `RTS`. The bulk bitmap bytes start
four bytes later at `$1A328`. The reconstruction must preserve the
referenced base and the decoded cleanup instructions simultaneously.

IRA relocates a label inside an instruction to the instruction's start
and adds an offset to its references. For this special case, the final
source preserves `SceneryScreenStencil` as the true `$1A324` alias rather
than silently changing the symbol to `$1A320`. The address normalization
and assembly check are retained in the current build.

## Scope of this pass

The new fragment decodes **1,078 instruction bytes** previously emitted
as data, while the two boundary corrections return 116 bytes to data.
Existing named spider, crawler, fish, leaf, periscope and water routines
retain their identities. Birds and the visitor are identified from their
bitmap shapes as well as instruction flow; the shared state names are
based on reads and writes, not assumed original structure definitions.

The pass does not claim a new emulator playthrough. In particular,
steady-state event frequencies depend on the complete random-call and
VBlank history. Whole-image reassembly establishes byte preservation;
it does not replace runtime observation of every visible interaction.
