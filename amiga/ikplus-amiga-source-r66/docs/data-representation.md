# What the game shows, and how its data is represented

This guide connects visible game behaviour to the values, tables and memory
layouts used by the original program. Matching comments appear near the
instructions in [ikplus.asm](../source/ikplus.asm). The
[reader's guide](readers-guide.md) supplies terminology and reading routes.

The [assembly-constant index](assembly-constants.md) distinguishes record
offsets, strides, counts and scales from absolute addresses and hardware
bits. Detailed companions cover [particle fields](particle-fields.md),
[planar geometry](planar-operands.md), [audio operands](effect-operands.md),
[music layout](music-layout.md), [water tables](water-layout.md),
[fonts](font-layout.md) and [display/startup ordering](machine-ownership.md).
The [current-status page](current-status.md) keeps known memory accesses
separate from unresolved field meanings and unobserved behaviour.
The [runtime-state layout](runtime-state-layout.md) maps persistence regions,
parallel arrays, scratch storage and high-score memory.
The [static-table catalog](static-tables-and-assets.md) gives exact stored
counts, selector domains, units, padding and terminator rules for the main
movement, pose, contact, font, message, sample and music tables.

## Frame timing and the video hardware

The video service handles VBlank at `$0F8E`. It acknowledges bit 5 of the
custom-chip interrupt-request register (`INTREQ` at absolute `$DFF09C`),
increments the early byte counter at `$0608`, invokes game services, and
returns using `RTE`. Later counters and services have separate mode,
suppression and freeze gates. UI paths also write the early counter, so
its stored byte is not a universal elapsed-frame measure. The
[timing audit](frame-timing.md) follows each gate and writer.

The ordinary fight has a separate speed-controlled update cadence. Its
frame loop waits until the gated active-service counter at `$082E`
**strictly exceeds** the selected threshold before publishing buffer
pointers. The threshold table contains `1, 3, 4, 5, 6, 7`, selected with the
byte-wrapped sum of the speed byte at `$060F` and `TimingAdjustment` at
`$0612`. The lookup has no local six-entry bound check. These are counter
thresholds, not frame rates. Fighter
animation and the normal combat pass advance at this separately paced cadence.

The Amiga display is assembled from **planar bitmaps** (multiple one-bit
planes per pixel). The reviewed fighter and shared sprite painters change
these pixels with CPU memory operations; their historical `Blit` labels do
not establish use of the hardware Blitter.
The **Copper** programs raster timing and can alter colors during a frame.
Consequently a source pixel is not inherently a fixed RGB color: its
visible palette may depend on the scanline.

The sun and shore wave code tests even parity of the early master tick;
its nominal phase rate would be 25 Hz under continuous 50 Hz PAL service
without other counter writes. The bonus-ball stage is serviced on the
ordinary active branch, nominally 50 Hz under the same refresh assumption
when its gates remain open. Those are conditional rates, not timing
measurements. Video refresh, background phase changes, bonus physics and
fighting updates have distinct scheduling rules.

## Normal fighting: three slots and parallel animation streams

The three fighters have separate **parallel three-byte arrays**, with one
byte per slot. Pose IDs at `$067D`, coarse X positions at `$0680`, and facing
flags at `$0683` are independent fields. The requested move (`$07F3`), active
move (`$07FC`) and frame-stream cursor (`$07F6`) are also separate byte arrays:
a move number, a sequence position and a visible pose number have different
meanings even though all three fit in one byte.

The move index at `$9E0A` contains **42 byte offsets defining 41 moves**.
Move `m` uses the half-open interval `[start[m], start[m+1])`. The final boundary
is 243. Three parallel streams contain those **243 entries**, followed by
one zero padding byte each:

| Address | Per-entry value | How the player sees it |
| --- | --- | --- |
| `$9E34` | Visible pose ID | The next body pose and its drawing packets |
| `$9F28` | Signed byte X displacement | A horizontal step synchronized with the pose |
| `$A01C` | Frame flags | Holding, turning, reversal, move transitions and recovery |

Fighter X uses **integer coarse units**, with **one coarse X unit equal to
two screen pixels** before the drawing offsets. Each signed delta is added
or subtracted according to direction, using byte arithmetic. There is no
8.8 fractional position in this fighter state. Vertical placement is supplied
by the selected pose's drawing packets, rather than a separate fighter Y
integrator in the animation dispatcher.

A held human pose applies its displacement once, then keeps the same stream
position while increasing a hold counter. A changed command can finish or
reverse an action according to its current frame flags. Separate recovery
latches and countdowns control when a fighter starts the next recovery
sequence. The detailed state fields and control flow are documented in
[The normal fighting engine](fighting-engine.md).

## Normal fighting: contact geometry and decimal scoring

Ordinary fighting uses **pose-dependent contact tables**. The attack pose
selects reach, width and an eligible-lane mask; the target pose selects up
to six horizontal contact anchors. Facing mirrors the coordinates, and
the contact routine tests oriented separation against the attack interval.
The six directed fighter pairs are examined in the original traversal order,
with state checks and post-hit traversal changes affecting later candidates.

This representation is distinct from the bonus game's one-bit collision
bitmaps described below. Ordinary blows use the pose/contact geometry; bonus
balls use intersections of bitmap masks.

Scores use **packed BCD**, with two decimal digits in each byte. The pending
award at `$083C` is in **hundreds of points**: `$02` means 200 points and `$10`
means 1,000 points. `ABCD` adds the award and propagates decimal carry. The
current-round score keeps its high and low BCD bytes in separate arrays at
`$0843` and `$0846`; each cumulative total at `$07D6` uses three contiguous
BCD bytes for six decimal digits. Round-point pips are a separate count,
typically increased by one or two on a successful hit.

## Bonus-ball physics: byte arrays and 8.8 fixed point

Instead of an array of structures, the retail code uses **separate indexed
ten-byte arrays**, shared by both bonus modes. Ball creation normally uses
four slots, although parts of its dispatcher also examine index four for
the shield. Bomb mode uses two parent slots and eight reserved fragment
slots; its extra state/fuse arrays begin at `$747`.

| Runtime RAM | Meaning | Representation |
| --- | --- | --- |
| `$06BB` | Y fraction | Low byte of Y in 8.8 |
| `$06C5` | Y coarse | High byte of Y |
| `$06CF` | Y-velocity fraction | Low byte of signed velocity |
| `$06D9` | Y-velocity integral | Signed high byte |
| `$06E3` | X fraction | Low byte of X in 8.8 |
| `$06ED` | X coarse | High byte of X |
| `$06F7` | X-velocity integral | Signed high byte |
| `$0701` | X-velocity fraction | Low byte |
| `$070B` | Flags and state | Bit field |
| `$0715` | Gravity fraction | Byte / 256 |
| `$071F` | Ground height | Usually 85 |
| `$0729` | Sprite variant | 0..7 |
| `$0733` | Rotation phase | 0..8 |
| `$073D` | Bounce counter | Byte |

With modulo-65536 arithmetic, signed velocities and a fraction in the low
eight bits:

```text
vertical_velocity += gravity
vertical_position += vertical_velocity
horizontal_position += horizontal_velocity
```

The 68000 implements the cross-byte carry with `ADD.B`/`ADDX.B` and performs
velocity sign changes in dedicated helper routines. A floor hit reflects the
coarse Y byte modulo 256 while leaving its fraction unchanged, and reverses
vertical velocity subject to special flags. Floor and retirement gates
compare zero-extended integer position bytes as values 0..255. They do not
interpret those position bytes as signed coordinates. The exact update order
and state lifetime are in [ball-bonus-contracts.md](ball-bonus-contracts.md).

**One coarse X unit equals two screen pixels.** The fractional byte supplies
the intermediate pixel in the drawing coordinate:

```text
screen_x = 2 * x_coarse + (x_fraction >= 128 ? 1 : 0)
screen_y = y_coarse + 96
```

An X velocity of `$0100` therefore means **2 screen pixels per active bonus
VBlank**, nominally 50 updates per second.
Each ball's visible image cycles among **nine rotation phases**; there are
separate sprite variants and distinct state bits governing bounce and flash.
Both the ball drawing loop and its mask-intersection call request eleven
rows before clipping. The collision helper decrements the height before
DBF; the ball caller does not test twelve rows. See
[collision-contracts.md](collision-contracts.md). Source-cell dimensions and
actual processed height remain separate facts.

The common initializer at `$BA02` clears a selected prefix of ten fields,
but leaves the Y-fraction array unchanged. Velocity negation propagates the
fractional carry, and velocity halving is a signed arithmetic shift across
the two separated bytes. Bomb-specific fragment creation has additional
alignment and independent-byte-add behavior; see
[bomb-bonus.md](bomb-bonus.md) and [shared-runtime.md](shared-runtime.md).

## Shield control and actual collisions

The shield has **seven controlling poses**, selected by the 16-byte joystick
remapping table at `$C4BE` and a **7 × 9 state-transition table** at `$C4CE`.
Neighboring parallel tables select sprites, X/Y placement and facing.

The shield and fighter are each represented by a **separate active 320 × 200
one-bit collision bitmap**: `40 bytes/row × 200 rows = 8,000 bytes` each.
The longword addresses at `$96D0` and `$96CC` point to these buffers.
There are four physical masks in two buffer pairs, at `$66E20`, `$68E20`,
`$6AE20` and `$6CE20`; `$96E0` explicitly clears all four.

The exact mask intersection routine at `$1BDBA` shifts sprite bits into
bitplane-word alignment, intersects **up to 11 scanlines for the ball caller**,
and accumulates the
result for shield and fighter separately (`D1` and `D0`). When a ball touches
both in one update, shield handling has precedence.

The shared painter subtracts **four framebuffer bytes** from the input X position,
equivalent to **32 screen pixels**. Drawing and collision eligibility use
different coordinate origins; applying the correction twice misplaces sprites.

Bomb mode reuses the second mask for a one-row kick-contact strip. The
restoration/contact helper at `$1C076` returns fighter contact in `D3` and
second-mask contact in `D4`. Bombs use the latter for kicking; fragments
use the former to end a turn. These registers hold ORed intersection bits,
not contact-point counts. The helper's background operation is an OR through
the mask, with silhouette clearing performed separately.

## Title presentation uses different representations

The title stage table contains 33 longword pointers; the normal advancing
sequence dispatches indices 0–31. Its miniature fighters use two
sixteen-frame histories of resized one-bit masks, distributed among 22
delayed and mirrored replicas. Half-size pixel `(x,y)` samples original
`(2x+1,2y)`; quarter size samples `(4x+3,4y)`. These are selected bits,
without averaging. Reflection reverses both bits and word order across
each row. The [miniature contracts](title-replica-contracts.md) describe
capture order, ring phases and the raw copier-height behavior.
The particle effect uses 300 twelve-byte records with six fractional bits
in its coordinates and velocities, rather than the bonus game's split 8.8
arrays. The production-card reveal uses a 10×6 grid of 16-by-13-pixel tiles.

Palette transitions compare individual four-bit RGB components. The final
help effect instead reads a word stream whose low twelve bits are color
and whose high nibble can request rotation cycles. The complete words are
copied into the runtime palette, retaining that high nibble. The ordinary
path consumes 154 of 162 stored words; its final token loads rotations
that the next admitted cursor-limit check bypasses. These words remain data
even where their bit patterns resemble 68000 opcodes. The
[palette contracts](title-palette-contracts.md) distinguish signed fade
pacing, state retention and ordered palette publication. The full stage
order is described in [title-presentation.md](title-presentation.md).

The artwork banks also change representation during startup. Stored groups
of four plane words are rearranged into four 40-byte plane spans per
160-byte scanline. This in-place conversion must be reproduced before
interpreting the title and sprite-sheet bytes as runtime graphics.
The [panel contracts](title-panel-contracts.md) follow the actual boundaries:
the 41-row lower credit copy and 81-row full copy include prepared
background row zero, immediately after the title sheet. Panel destinations
use fixed `$70000`. The center fill repeats twenty runtime palette bytes;
it clears pixels only when that pattern contains zeros.

## Animated shore and scenery

| Player-visible effect | Representation in the original executable |
| --- | --- |
| Sunset reflection | 64 pixels × 21 scanlines; nine sixteen-byte records each supply eight bytes for plane 2 and eight for plane 3 |
| Shoreline ripples | 18 points; planes 1/2 receive mask bytes, while planes 0/3 are AND-cleared under the mask |
| Water foam | Eight offset words, twelve spatial slots per buffer, 24 one-byte stores across both fixed framebuffers; slots can overlap |
| Birds | Four banks of four 16×5 one-bit frames; plane-0 result is copied from the `$78000` buffer into both buffers, with planes 1–3 masked separately |
| Spider | Two 16-word mask slots feeding seven-row paint windows; successive descent windows retain a one-bit thread, and ascent erases it |
| Tiny crawler | Twelve 16×5 source cells, four rows painted and five restored; calls with tick low bits zero advance the pose, while other calls still paint; moves three coarse X units per loop |
| Jumping fish | Twenty phases per direction, two bitmap strips, 16 candidate X/Y locations; 14 rows painted and 15 restored, with the arc encoded in artwork |
| Falling leaves | 16 candidate starting locations, signed word drift, 16-slot circular history; a landed mark is painted before the old history entry is erased |
| Mouth-opening visitor | Two ten-pointer directional lists, each repeating five distinct prepared sources, and four separately selected path segments |
| Periscope | Eight scripts and eight sites selected by separate random calls, 22 body poses and a seven-frame wake |

The small crawler's background restoration can erase leaves in its path.
This explains the earlier appearance of “leaf eating” without requiring a
separately verified larger worm sprite. The distinct retail event scheduler
is *not* equivalent to the debug mode that shows all effects at once in the
Skia port.

The retail scheduler holds one current event ID. One selected event can
contain a bird flock or leave persistent leaf marks, but that does not
establish a separate concurrently running controller for every event type.
New selection is suppressed in bonus modes 5 and 7; the exact request
priority and active-event behavior are documented in
[scenery-control.md](scenery-control.md).

The [bird](bird-runtime-contracts.md),
[creature](creature-runtime-contracts.md) and
[leaf/visitor](leaf-visitor-contracts.md) audits distinguish stored cells,
runtime source windows and actual paint/restore footprints. Their tables
also retain byte/word wrapping and signed comparisons. Leaves use fixed
edge masks without the scenery stencil; the visitor enables that stencil
only for its signed interior-X range. The
[reset audit](scenery-reset-contracts.md) records which state is cleared or
retained and why forgetting a draw address does not itself erase pixels.

## Special poses and temporary state substitution

The ordinary move streams reference 67 of the 85 drawable fighter poses.
The [selector audit](special-poses.md) accounts for the remaining eighteen:
two shield-bonus body poses, the high-score sign, two sets of three
message-speaker poses, and
nine central bomb-explosion images. These share the same packet renderer
without all representing ordinary fighting stances.

The speaker and explosion painters temporarily replace selected fighter
state fields, draw the special image and restore the saved state. Separate
hit marks and bursts use their own artwork and gates. The complete selectors,
table bytes and restoration contracts are in [special-poses.md](special-poses.md).
The [pose atlas](fighter-pose-atlas.md) retains numeric IDs and diagnostic
colors; selector tracing and pixel reconstruction establish different facts.

## Keyboard events, music events and overlapping table views

Keyboard commands use **translated physical key events**, not ASCII text.
Accepted presses shift the recent-history array; releases replace its current
byte without shifting. Four recent bytes form a longword compared with option
and message signatures. The [keyboard guide](keyboard-commands.md) records
the exact press/release patterns, mode gates and reset lifetimes. It also
explains how extra music-service calls can change the `A1` cursor before
later single-key comparisons in that same service pass.

Music consists of four restart-pointer lists, command/note streams,
instrument descriptors and volume envelopes. The listing names 1,223 stored
pointer locations while retaining them as data. The [music guide](music-data.md)
distinguishes 79 entry points from 1,030 unique event records and explains
shared tails and the 62-byte state stride. Adjacent-state reads into a field
with no demonstrated reader do not by themselves establish an audible effect.

The AI has another overlapping interpretation: move `$28` reads its response
class from a neighboring proactive move list. Twelve resulting request values
exceed the defined 41-move range. The initializer then treats following pose
bytes as animation boundaries; five requests form empty/reversed intervals
and seven form nonempty spans. [ai-table-contracts.md](ai-table-contracts.md)
separates these exact local accesses from retained-state assumptions and
runtime reachability.

## Text scripts, Copper programs and effect samples

The listing describes three important non-CPU data formats explicitly.
[Text scripts](text-scripts.md) retain the two interpreters' different
control bytes and distinguish stored glyph codes from characters actually
accepted by the scene interpreter. Pointer aliases and physically present
entries beyond selector bounds remain visible in the catalog.

[Copper programs](display-copper.md) consist of register-offset/value pairs
and raster waits. The three lists contain 264 pairs in 1,056 bytes. Six
mutable palette words are now named separately from their register words;
the [palette schedule](copper-palette-schedule.svg) visualizes the stored RGB
values before those runtime patches. Copper records remain data in the
68000 instruction index.

[Effect samples](effect-samples.md) use two relative-offset tables with 32
slots each, of which the request path accepts eighteen. Their stored ranges
are contiguous, but the audio programmer's even-word mask omits two tail
bytes from each of five ranges. Those ten bytes are preserved and are not
zero padding. Demonstrated request paths account for seventeen IDs; sample
`$0A` retains a numeric name without a proven request path or audible identity.

Six reaction/velocity bytes and eight sprite-kind mapping bytes are kept
outside the bonus CODE declarations. The bytes are consumed
through indexed data reads. Their resemblance to CPU opcodes is insufficient
reason to classify them as executable instructions.

## What is not yet known

The [current-status page](current-status.md) summarizes the open questions
and the limits of the retained observations. Visible names of every numbered
move, full runtime consequences of unusual overlapping lookups, some graphics
pointers and opaque regions outside the established call/table paths still
need further analysis.

Four [residual instruction islands](residual-code.md), three
[hexadecimal HUD writers](residual-print.md) and the residual drive-line
helper in the [exception/return audit](exception-transfers.md) retain their
unproved external-entry qualifications. Unresolved names remain generic or
are explicitly marked as unknown. Recovered labels and comments do not
claim the author's original names or every original design invariant.
