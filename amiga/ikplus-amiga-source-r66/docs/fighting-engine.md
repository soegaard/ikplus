# Reading the normal fighting engine

This guide follows the normal three-fighter game from input through
animation, drawing, contact and scoring. The labels are descriptive
reconstruction names. Their source evidence is the original opcode stream
and its data tables, not recovered author symbols or source from another
platform. The [current status](current-status.md) distinguishes those local
rules from retained runtime observations and open questions.

All addresses below are **runtime addresses**. The image loads at `$0600`,
so subtract `$0600` to obtain a file offset. Range ends are exclusive.
The corresponding instructions, original addresses and larger gameplay/data
comments are in [ikplus.asm](../source/ikplus.asm). Detailed companions cover
[human input, moves and animation](fighter-input-and-animation.md),
[the full input/animation contracts](fighter-control-contracts.md),
[fighter painters](fighter-painter-contracts.md),
[clock and publication order](frame-timing.md),
[raw-input sampling](input-sampling.md) and
[contact and reactions](fighter-contact-contracts.md).

## 1. Follow one iteration of the fight

The main dispatcher at `$0B38` selects a routine using the one-byte
`GameMode` at `$0678`. Mode 1 enters `StepFightRound` at `$1E4A`.
The player sees three fighters moving and attacking, a clock, score digits
and point markers. Internally, a fight iteration performs these operations:

| Stage | Source entry | Effect |
| --- | --- | --- |
| Check for the end of the round | `FightRoundContinues`, `$6200` | Examine the clock and the three point counts. |
| Translate human input | `TranslatePlayerJoystickCommands`, `$6D24` | Turn sampled joystick codes into requested move IDs. |
| Update each fighter | `UpdateAllFighters`, `$777E` | Visit slots 0, 1, 2; run control/AI selection and animation for each. |
| Restore and draw | `RestoreAndDrawFighters`, `$648C` | Remove previous fighter marks and draw the selected poses. |
| Pace and publish the frame | `WaitAndSwapFightFrame`, `$65A6` | Wait for the selected interval, synchronize to the raster and exchange buffer pointers. |
| Resolve attacks | `CheckAllFighterContacts`, `$7666` | Test eligible attacker/target pairs and apply hit reactions, points and score. |
| Trigger sounds and inspect pause input | `$13F6`, `$615A` | Respond to pose changes and possible mode changes. |

This order matters: a contact can change the target's state after the current
frame has been published. The resulting reaction is drawn on a later pass.
It would be misleading to describe all state changes as happening inside a
single fighter's drawing routine.

### Video timing and animation timing

`GameVBlankInterrupt` at `$0F8E` increments the master tick before its
presentation gates. Normal fight iterations are paced separately. The table
at `$65A0` contains `1,3,4,5,6,7`; the byte-wrapped sum of speed `$60F` and
`TimingAdjustment` at `$612` selects its entry without a table bounds check.
The wait at `$65A6` ends when the zero-extended counter at `$82E` is
**strictly greater than** the zero-extended threshold. That counter advances
only on the active, nonsuppressed, non-title, unfrozen service path. Rendering
and other work also affect the actual interval.

`PublishFightFrame` at `$65C4` is an alternate entry that skips that counter
wait. It still calls `WaitForRasterRange` at `$775C`, waiting for vertical
beam positions 210 through 250 inclusive before exchanging the pointers.
The selector at `$615` alternates between 0 and 4 to choose paired longwords
for screen buffers, restoration lists and collision masks. The screen bases
are `$70000` and `$78000`. Publication updates these RAM pointers through
ordered stores; VBlank later programs the selected display pointer into
hardware. `RenderFrameCounter` increments before the raster wait, so it is
not proof that a screen has already been displayed.

Countdowns used for hit feedback have their own interrupt-driven service.
At `$110C` and `$1116`, the award and recovery timers are decremented during
an active timer pass; earlier suspension/title paths can bypass that pass.
An animation entry therefore does not necessarily correspond to one video
refresh or one countdown decrement.

The secondary recovery wait at `$698+slot` decrements only when the hit timer
was already zero at the beginning of that slot's timer pass. A transition
from one to zero does not decrement both timers at once. The separate fight
clock needs mode 1 and slot 0's active move other than `$1C`; its initial
divider is 25 and its later reload is 50. The zero-clock grace and signed
round-end tests are detailed in [frame-timing.md](frame-timing.md).

## 2. Distinguish the fighter, move, frame cursor and pose

There are three fighter slots, numbered 0 through 2. Most fighter state uses
**parallel three-byte arrays**, with one byte per slot in each array.
Advancing to the next slot changes an index; it does not advance a pointer
to a large fighter structure.

| Address | Source name | Meaning |
| --- | --- | --- |
| `$067A` | `CurrentFighterSlot` | One shared current-slot byte. |
| `$067D` | `FighterPoseIds` | Visible pose ID for each fighter. |
| `$0680` | `FighterXPositions` | Coarse horizontal anchor for each fighter. |
| `$0683` | `FighterFacings` | Normal/mirrored orientation. |
| `$07ED` | `FighterTurnInputFlags` | Remembered correction when a scripted frame turns the fighter. |
| `$07F3` | `FighterRequestedMoves` | Command selected by input/control logic. |
| `$07F6` | `FighterFrameCursors` | Current index in the shared animation streams. |
| `$07F9` | `FighterNextFrameCursors` | Index to use on the next forward step. |
| `$07FC` | `FighterActiveMoves` | Currently playing sequence. |
| `$07FF` | `FighterMoveHeldFlags` | Set by move setup, cleared when a human request differs; a later match does not restore it. |
| `$0802` | `FighterPoseHoldCounters` | Held-update count; the hold path increments values below 120. |
| `$0805` | `FighterReverseFlags` | Reverse-playback latch. |
| `$0808` | `FighterReversibleFlags` | Retained reversible mask from the last forward-loaded frame, 0 or 4. |
| `$0814` | `FighterRecoveryFlags` | Stopped/recovery latch. |
| `$0817` | `FighterThreatPhaseFlags` | Frame-derived hint for input/AI, 0 or `$40`. |
| `$081A` / `$081D` | `FighterFrameFlags` / `FighterPreviousFrameFlags` | Current/previous control flags. |

The **move ID**, **global frame cursor** and **visible pose ID** are distinct
byte values. A move selects a slice of the streams; the cursor selects an
entry in that slice; the entry supplies a pose used by rendering and contact
detection. Different moves can reuse a pose, and a move can repeat one pose
in several entries.

### From a joystick to a requested move

For the standard move names, context substitutions and a short flag guide,
read [human input, fighter moves and animation](fighter-input-and-animation.md).
The detailed rules follow here.

The sampler at `$1B5E` reads `JOY0DAT` and `JOY1DAT` plus the fire lines in
CIAA. `NormalizeJoystickWord` at `$1B8E` converts these to five-bit lookup
indices: four direction bits and fire in bit 4. Player-slot 0's sampled byte
at `$850` comes from joystick port 1; slot 1's byte at `$851` comes from the
joystick 0/mouse port. The hardware reads, normalization and sampling order
are detailed in [input-sampling.md](input-sampling.md).

The translator at `$6D24` visits player-numbered slots 0 and 1. A zero
human-control byte leaves the old request untouched. For enabled slots,
mode 3 clears the request; other modes use the sampled byte to index one
of four 32-byte maps at `$6E6C`, `$6E8C`, `$6EAC` and `$6ECC`. The
translator does not mask that byte with 31; the ordinary sampler establishes
the five-bit domain. Ordinary map selection uses facing XOR the remembered
turn-input latch. Context maps use facing alone.

The context decision is ordered. A nonzero own hold counter selects an
ordinary map. Otherwise, the other player-numbered slot (`slot XOR 1`)
must have a nonzero threat byte; that slot need not be human-controlled.
The first geometry test classifies the other slot against this fighter.
A facing match requires quantized reference separation below eight to
select a context map. Only a failed facing test tries this fighter against
fighter 2, under the same facing and distance requirements and the already
tested threat gate. A first facing match that fails the distance test goes
straight to the ordinary maps.

Every mapped result is stored in `FighterRequestedMoves`; nonzero results
also update the last-nonzero request array at `$820`. The complete mapping,
geometry operands and five changed cells per facing are documented in
[fighter-control-contracts.md](fighter-control-contracts.md). The tactical
choices inside the control/AI routine at `$6FF0` are traced in the
[computer-controller chapter](fighter-ai.md), including the original
overlapping-table behavior for move `$28`.

## 3. Read an animation as three matching rows

The move table at `$9E0A` has 42 boundary bytes for **41 moves**, IDs
`$00..$28`. Move `m` uses indices from `start[m]` through `start[m+1]-1`.
`FighterMoveEndOffsets` at `$9E0B` is an alias one byte into the same table.
It is not a separately allocated list of ends.

Three streams use exactly the same global index:

| Base | Source label | Entry type |
| --- | --- | --- |
| `$9E34` | `FighterPoseStream` | Unsigned pose ID. |
| `$9F28` | `FighterXDeltaStream` | Signed horizontal displacement byte. |
| `$A01C` | `FighterFrameFlagStream` | Combined control bits. |

Each stream contains **243 used entries and one zero padding byte**. The
listing formats these as one `DC.B` row per move, with matching comments
showing the move ID and stream-index interval. The
[animation manifest](fighter-animation-tables.json) records every original
byte, signed interpretation, address and boundary used by the formatter.

For example, move `$03` uses indices 12 through 17:

| Global index | Pose ID (decimal) | Signed X step | Flags |
| ---: | ---: | ---: | --- |
| 12 | 1 | 5 | `$00` |
| 13 | 2 | 6 | `$10` |
| 14 | 3 | 2 | `$10` |
| 15 | 59 | 4 | `$10` |
| 16 | 12 | 5 | `$10` |
| 17 | 0 | 2 | `$10` |

Move `$07` traverses the corresponding walking poses in reverse order, with
negative displacement bytes. The facing-dependent input maps swap these
two move IDs for opposite horizontal input. Together, those observations
establish the walking pair. They do not establish names for every other
sequence.

One coarse X unit equals **two displayed pixels**, before the renderer's
placement offsets. These movement entries are signed bytes, unlike the
bonus balls' 8.8 fixed-point velocities. The fighter animation state machine
does not integrate a separate world Y velocity; the pose's graphics packets
provide its vertical body placement.

### Move setup and argument widths

`SelectRequestedFighterMove` at `$97B0` clears D0.W/D1.W before loading a
request byte. The direct `ForceFighterMove` entry at `$9830` has a stricter
caller contract: D2.W selects the fighter, D0.B is stored as the active move
and idle-counter byte, but `MOVE.W D0,D1` supplies the **signed word index**
for the start lookup at `$9E0A`. For an ordinary nominal ID, the caller
must establish a zero high byte in D0.W. A byte write alone does not do so,
and the helper has no local table-bound check. For example, D0.W=`$0100`
stores active move zero while reading start byte `$9F0A`, not `$9E0A`.

Setup initializes both cursors and the held-since-start latch, then clears
selected playback, hold, turn and recovery state. It does not immediately
replace the visible pose or clear the retained threat hint. Title and
high-score setup also provide real examples of a different retained-value
contract: after the first slot they pass `$57`, the blank pose ID, as the
next active move. The exact stores and subsequent end-test behavior are
covered in [fighter-control-contracts.md](fighter-control-contracts.md).
For nominal move zero, forward playback reselects before loading a pose;
its stored interval `[0,2)` does not mean that both idle entries ordinarily
advance in sequence.

### Frame flags and held poses

| Mask | Established use |
| --- | --- |
| `$01` | Select which of fighter slots 0 and 1 is drawn in front. |
| `$02` | Flip facing and set the turn-input correction latch. |
| `$04` | Permit reversal or cancellation after a human request changes. |
| `$08` | Permit a human pose to remain held while the request matches the active move. |
| `$10` | Permit a move transition under the corresponding input conditions. |
| `$20` | Enter stopped/recovery state and clear an auxiliary overlay flag. |
| `$40` | Supply a threat/action-phase hint to input and AI. |

The `$40` bit is not a universal damage-enable flag: the contact pass makes
that decision using pose and geometry tables. Nor do all flags necessarily
execute independently; the held-pose path can return before the general
frame-side-effect block.

`HoldFighterPose` at `$9B4C` applies the frame's displacement on its first
held update, then increments the hold counter without advancing the frame.
It therefore sustains a pose without applying the same step repeatedly.
The contact pass snapshots those counters and rejects a held attack when
its snapshot is at least two within the nominal 0..120 range: only 0 and 1
pass. The literal comparison is signed-byte, so arbitrary `$80..$FF`
snapshots also pass; their reachability is not established by this test.

The held-since-start latch and the pose-hold counter serve different tests.
Once a differing human request clears the former, matching the old move
again does not set it back. A frame's `$08` hold test can nevertheless
accept a matching request with that latch already clear. Holding returns
before the later turn, foreground and recovery side effects, although the
new pose and flag-derived fields have already been loaded.

Reverse playback is tightly limited on the nominal, forward-derived
paths. Eleven moves contain 13 reversible entries. For nine of those moves,
the reversible entry is the first one, so decrementing the cursor immediately
crosses below the move's start and reselects a request. Only moves `$0D` and
`$10` can load one preceding pose, at stream indices 64 and 88 respectively;
the next reverse update then crosses the start. This bound excludes stale,
externally supplied or aliased out-of-range state. Reverse loading retains
the flags and threat hint and does not undo an earlier facing change, so
it is not a general replay of a move's side effects in reverse order. The
bounded enumeration and displacement examples are in
[fighter-control-contracts.md](fighter-control-contracts.md).

### A condition-code dependency worth preserving

The movement entry at `$9CD8` starts with a conditional branch using the
**incoming Z flag**. Forward playback supplies it from a facing-byte load;
reverse playback supplies it from facing XOR reverse. Merely placing the
same byte in a register while changing the condition codes would break
this entry's contract. The source banner explicitly documents this detail.

Movement and boundary calculations retain their original widths. After the
displacement, ordinary forward playback with facing zero forms extents
`[X, X+span]`; nonzero facing forms `[X+40-span, X+40]`. Each of those
operations wraps as a byte. Reverse playback selects the opposite
displacement/extent path, but boundary corrections still consult the actual
facing byte. A zero-extended left edge at most 17 takes the left correction
and skips the right test; otherwise a right edge above 174 takes the right
correction. A final X byte at least 208 becomes 16, without repeating the
edge tests. The exact mixed byte/word correction formulas are recorded in
[fighter-control-contracts.md](fighter-control-contracts.md).

## 4. Understand what constitutes a hit

Normal fighting uses **pose-dependent contact anchors and horizontal
intervals**. The bonus round's one-bit mask intersection is a separate
algorithm.

`CheckAllFighterContacts` visits six directed attacker/target pairs. With
no accepted hit, its order is `2→0, 2→1, 1→0, 1→2, 0→1, 0→2`. After a
successful hit, a table changes the traversal cursor before its next
decrement. Retaining this ordering is necessary to preserve same-pass
outcomes; an arbitrary all-pairs loop would not express the same logic.

All three hold counts are captured once before the pair loop, while target
hit classes are read live. A nonzero target class prevents a contact call;
there is no corresponding attacker-hit-class gate. Reaction setup can clear
a fighter's live hold, but a later pair in this pass still tests its original
snapshot. This distinction preserves the ordered state changes within a pass.

The tables beginning at `$74B0` recognize ten attacking pose IDs. Parallel
tables supply contact offset, width, eligible lanes, recovery duration,
numeric score, displayed award image and reaction. The target pose maps
through `$7544` to one of **36 six-byte contact shapes** at `$758D`.
Although the ordinary map reaches only shape 34, mapped shape 23 with
attack index 2 becomes shape 35 at `$790A`, so the final row is significant.
A second substitution changes mapped shape 19 to shape 0 for geometry
codes 0 or 7. These substitutions select contact anchors without changing
the visible target pose.

The listing displays each contact shape on one six-byte `DC.B` row, and each
reaction on one four-byte row. The [contact manifest](fighter-contact-tables.json)
preserves the exact bytes and addresses used to check this presentation.

A shape contains six horizontal anchors. `$80` marks a lane with no anchor;
the corresponding attack-mask bit selects whether a remaining lane is
eligible. Facing chooses `X+offset` or `X+40-offset`. The evaluator accepts
an oriented byte separation in the inclusive interval **0 through width**.
Neither endpoint is excluded.

The first qualifying lane commits once and returns. `ResolveFighterAttackContact`
at `$78D2` prepares target feedback, stores the target's hit class and sets
the pending point increment. It selects the attacker in `CurrentFighterSlot`,
marks that attacker's `FighterHitThisPass`, and calls score drawing followed
by pip drawing. It then writes the reaction request and selects the target
for forced move setup, which retains the current visible pose until a later
animation update. The caller rereads the target hit class after return;
there is no dependable Boolean-result contract in `D0`.

After a lane passes reach, pair geometry 1 or 6 selects class two on the
binary-facing paths. This is a separate decision from the geometry-0/7
shape substitution above. Selecting shape zero alone establishes neither
an accepted contact nor a two-point award.

Reaction descriptors are ten groups of four bytes, indexed by attack type
and the two facing flags. Their low seven bits select a move. The high bit
is stored separately to request an auxiliary graphic. The exact gate order,
four separation formulas, cursor replacements and bounded models are in
[fighter-contact-contracts.md](fighter-contact-contracts.md).

## 5. Keep point pips, decimal score and displayed awards separate

The player sees three related forms of feedback, stored differently:

| Feedback | Representation and update |
| --- | --- |
| Round-point pips | Ordinary integer bytes at `$7D2`; add one or two according to hit class. |
| Current-round score used for standings | Separate high/low packed-BCD byte arrays at `$843` and `$846`, in hundreds of points. |
| Cumulative displayed score | Three contiguous packed-BCD bytes per fighter at `$7D6`, rendered as six decimal digits. |
| Floating numeric award | Bitmap selector, timer, attacker-color slot and X/Y fields. |

For ordinary small nonnegative counts and increments,
`AddRoundPointsAndDrawPips` stores at most seven points but draws six pips.
Within that domain, the round-completion threshold is six. A two-point award
from five can therefore reach seven without adding a seventh displayed
marker. Literally, addition wraps modulo 256 before a signed-byte clamp:
results 7..127 become 7, while `$80..$FF` remain unchanged. The signed
drawing comparison makes those high-bit counts display zero filled cells;
these are boundary probes, not established ordinary states. A zero increment
still redraws all six cells, and the pending increment is retained.

`AwardScoreAndDrawDigits` uses `ABCD`. The pending award at `$83C` is in
**packed-BCD hundreds**: `$02` means 200 points and `$10` means 1000.
It adds this to the low current-round score byte and carries into the high
one. For the cumulative score, it adds to the middle of the three BCD bytes
and carries into the first; these awards leave the final two decimal digits
untouched. A latch prevents duplicate awards until cleared.

The floating labels are six original images depicting 100, 200, 400, 500,
800 and 1000. Their selectors are independent of the numeric award tables.
For attack indices 3 and 6 (poses `$14` and `$20`), the original numeric
increments are twice the amounts depicted by their selected labels. The
listing documents and preserves both sets of values; this is a table
discrepancy, not sufficient evidence alone to assign intent or declare a
gameplay bug.

Retained runtime evidence establishes a human three-plus-two award and a
separate AI five-plus-two award. In the latter, the addition stores seven
before the following store of seven, so that second store executes without
changing the value. The AI example does not establish a human-at-five
capture. See [current contact/scoring status](current-status.md#contact-and-scoring)
and the [exact investigation](special-contact-investigation.md).

Round results at `$5D12` compare point counts first, then the high and low
current-round BCD score bytes. They also convert remaining time into score
for the highest-ranked slot. The next-round routine clears round state and
initializes the displayed timer to packed BCD `$30`.

## 6. Follow a pose from its table to screen pixels

`DrawSelectedFighter` at `$9376` dispatches to three CPU painters at
`$93C8`, `$94C8` and `$95CE`. They share pose artwork but map its three
source planes into four destination planes differently:

| Fighter slot | Screen plane 0 | Plane 1 | Plane 2 | Plane 3 |
| --- | --- | --- | --- | --- |
| 0 | 0 | P0 | P1 | P2 |
| 1 | P1 | P0 | P1 | P2 |
| 2 | P1 | P0 | 0 | P2 |

This explains how shared poses produce distinguishable fighter colors. The
mapping is established by the stores; the visible RGB colors additionally
depend on the palette/Copper state.

The [fighter-painter contracts](fighter-painter-contracts.md) follow the
fixed state bytes read by each body entry, register use, packet counts,
mask capture and separate shadow/effect continuations. Direct body calls
read that entry's fixed fighter slot and bypass the dispatcher's later
hit-feedback calls.

The normal pose table at `$48220` has **96 big-endian longword offsets**,
88 nonzero in the reference image. Each nonzero offset is relative to
`$48220`. Startup builds a mirrored table at `$57820` and adds `$F600` to
the nonzero offsets. **Both tables still resolve against `$48220`.** Using
the mirrored table's address as its base would apply that displacement twice.

Startup also converts normal packet offsets in place and constructs the
mirrored packet data. Some generated graphics occupy RAM beyond the original
image's end at `$58E00`. Bytes printed at the mirrored bank's source
addresses are therefore not a ready-made copy of its initialized contents.

### Prepared packet format

| Field | Size | Interpretation |
| --- | --- | --- |
| Destination offset | One word | Signed offset relative to the fighter's base drawing position. |
| Count/control | One word | Low seven bits give the number of rows; a zero whole word terminates the pose before masking. |
| Source pixels for each row | Three words | P0, P1 and P2; each word describes 16 horizontal pixels. |

The painter forms opacity as `P0 OR P1 OR P2`, clears the corresponding
destination bits and inserts the mapped source planes. Transparent pixels
leave the background unchanged. Within one scanline, display planes start
at offsets 0, 40, 80 and 120; the following scanline begins 160 bytes later.

The X alignment combines `2*(X&7)` as the bit shift and `(X&$F8)>>2` as the
aligned byte offset. The common base `$3BFC = 96*160-4` supplies row 96
and the four-byte, 32-pixel leftward drawing correction. Packet offsets then
locate individual strips and vertical body parts.

Each packet appends a restoration record: destination pointer as a longword,
then its original count word. The saved cursor at `$640` advances through
those records. When the flag at `$96DC` is enabled, the painter additionally
ORs opacity into the one-bit buffer addressed through `$96D4`; this supports
bonus collision handling and is separate from normal fighting contacts.

The record reader does not repeat the painter's row-count decrement. After
checking the original whole word for zero, it masks with `$7F` and uses the
result directly in DBF, restoring `(word & $7F)+1` rows. Thus ordinary
positive heights 1–127 restore one extra row; high control bits are kept
in the record, and a nonzero word with zero low seven bits is not the
terminator. The audit preserves these original behaviors without assigning
intent to them.

At most 59 records are consumed. The subsequent clear erases a 360-byte
prefix but does not reset the append cursor; frame publication at `$6602`
does that separately. Appenders have no capacity check and do not write a
following terminator. The full record lifecycle, paired pointers and
shared CPU sprite contracts are documented in
[sprite-contracts.md](sprite-contracts.md).

Drawing order is slot 2 first, then the opposite of `$829&1`, then `$829&1`.
The frame flag `$01` can therefore change which of slots 0 and 1 appears in
front. This is a rendering decision, not an attack-priority flag.

## 7. Verification and limits

The source uses vasm's Motorola syntax and the specified external Amiga
include files. The source verifier checks the complete assembled image
against the established reference identity:

- Length: **362,496 bytes**.
- Load origin: **`$0600`**.
- SHA-256: **`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`**.

An independently supplied original image permits an additional explicit
byte-for-byte comparison. These checks validate preservation of executable
bytes and data, not every inferred semantic name. Source checking is not
a new playthrough or emulator test. The existing Racket/Skia prototype and
its gameplay tests are a separate artifact. See the
[current verification workflow](../README.md#assemble-and-check-the-source).

Other subject guides cover [AI decisions](fighter-ai.md),
[interrupts and audio](audio-interrupts.md),
[text and high scores](text-highscores.md) and
[startup/restoration services](program-services.md). The maintained
[open-question list](current-status.md#open-questions) includes visible names
of individual attacks and less familiar reaction overlays, unusual lookups,
and opaque code/data regions. Numeric IDs and generic labels remain where
the evidence does not yet support a more descriptive name.
