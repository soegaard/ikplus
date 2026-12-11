# VBlank gates, clocks, waits and frame publication (R9)

IK+ has several clocks with different update conditions. The master tick,
scene hold, active-service counters, fight-clock divider and frame-publication
counter are separate fields. A pause, freeze or title transition therefore
does not stop all of them together. This chapter follows the actual branch
order and arithmetic, including the handoff between foreground drawing and
the display-pointer writes in VBlank.

The evidence is the [single-file assembly](../source/ikplus.asm), maintained
[frame-timing annotations](../disassembly/annotations/frame-timing.cnf), and
[frame-timing.json](frame-timing.json). The new fragment adds 39 names,
ten banner locations and seventeen comments, without changing code boundaries.
The analyzer pins the reviewed instruction encodings and all 26 decoded calls to the
four wait/publication entries discussed here. Runtime addresses assume the
known image origin `$600`.

## What the player sees

Fighters advance through a foreground update/draw/contact loop. Video
interrupts separately sample controls, service audio and update selected
timers and scenery. Choosing another game speed changes a threshold used by
the foreground loop; it does not replace every timer with that same clock.
The ordinary mode-6 pause presentation, title mode and foreground freeze
follow different paths.

Publication selects the completed drawing and the masks that accompany it,
then prepares the other set for the next draw. The interrupt's display helper
later writes the selected screen address into hardware registers. The code
provides the order of these operations; the audit does not measure their
raster timing or infer a particular screen artifact from an intermediate
RAM state.

## How the timing state is represented

| Address | Field | Size and established role |
| --- | --- | --- |
| `$608` | `MasterVBlankTick` | Byte incremented near VBlank entry; other routines also write it |
| `$612` | `TimingAdjustment` | Byte shared by pacing, badge selection and music-service skipping |
| `$615` | `BufferSetOffset` | Byte normalized to 0 or 4 during publication |
| `$616` | `InVBlankService` | Byte set during this handler, cleared on its ordinary return and restart paths |
| `$618` | `ScreenUpdatesSuppressed` | Word tested before global keyboard commands and again after the title gate |
| `$634/$638` | Display/draw framebuffer pointers | Absolute longwords |
| `$644` | `VBlankFramebufferPtr` | Longword copied from the selected display pointer during early VBlank work |
| `$7D1` | `SceneHoldVBlanks` | Nonzero byte decremented before presentation gates |
| `$7DF` | `FightTimeBcd` | Two decimal digits in one packed-BCD byte |
| `$7E0` | `ActiveVBlankCounter` | Byte incremented on the active-service path; no decoded reader established |
| `$82E` | `FrameVBlankCounter` | Byte incremented on that same active path and cleared during publication |
| `$83F` | `FightSecondCountdown` | Byte divider, initialized to 25 and reloaded with 50 after a clock decrement |
| `$85C` | `InitialsRepeatTicks` | Byte incremented on the active path |
| `$862` | `UiVBlankWrapCount` | Byte incremented when the master byte wraps; UI paths also modify it |
| `$930` | `RenderFrameCounter` | Byte incremented when entering publication, before its raster wait |
| `$94C` | `MainExecutionFrozen` | Word controlling foreground continuation rewriting and the later active-service gate |

Byte counters wrap modulo 256. The master byte and UI wrap byte must not be
treated as an immutable combined elapsed-time word: initials and high-score
paths independently clear or mask them. The named `$7E0` byte is inside the
session-state clear; the name records its observed increment, not an inferred
purpose for an otherwise unused clock.

## 1. Read the VBlank gates in source order

The handler saves fifteen general registers, acknowledges the VBlank source,
writes `SR=$2200`, clears the Copper-audio phase and sets its context byte.
It then increments the master tick, increments the wrap byte on overflow,
and decrements a nonzero scene hold (`$FAA..$FBE`).

Before the first suppression test it also:

1. Promotes a pending sound effect and calls the music service.
2. Programs display bitplane pointers, then copies the selected display
   pointer to `$644`.
3. Refreshes mutable scene palette words.
4. Samples the keyboard and joysticks.

The first suppression test is `$FE2`. Its nonzero branch selects the plain
display list, writes the black palette and returns. It skips global keyboard
commands, freeze processing, restart handling, title dispatch and all later
active timers. This is distinct from merely sampling keyboard events.

If the first gate passes, the handler remembers which freeze branch it
entered, runs `ServiceKeyboardCommands`, and tests the resulting freeze word.
An unfreeze restores the saved interrupted PC; a newly accepted freeze saves
that PC and substitutes `ParkMainExecution`. The exact exception-frame
mechanism is documented in [program-services.md](program-services.md) and
[exception-transfers.md](exception-transfers.md).

The remaining decisions are ordered as follows:

| Priority | Test | Consequence |
| ---: | --- | --- |
| 1 | Restart request nonzero | Construct a replacement exception frame and enter game restart |
| 2 | Mode is 8 | Run title VBlank service and return |
| 3 | Suppression word now nonzero | Return |
| 4 | Freeze word now nonzero | Return |
| 5 | All preceding gates passed | Run active counters, feedback, scenery and bonus-dispatch calls |
| 6 | Mode is 1 and slot 0's active move is not `$1C` | Also advance auxiliary hold and the fight clock |

The title decision precedes the later freeze test. Ordinary mode-6 pause can
run active-service timers, while its fight-clock gate fails. The sound/music
calls and scene-hold decrement precede all of these decisions.

The manifest enumerates 576 Boolean/mode snapshots around a **returning**
keyboard call. This verifies the described local gates; it does not execute
the keyboard service, establish every snapshot's reachability, or model
interrupt nesting. Warm-start and other nonreturning transfers must still be
read as transfers, not ordinary returns into this table.

## 2. Hit feedback includes two timers in series

On the active path, the handler visits `A0=$8BB,$8BC,$8BD`. These select the
three award-display timers. Each nonzero display timer decrements independently.

For that same fighter it then tests the hit-recovery byte at `A0+3`, followed
conditionally by the secondary wait at `A0-547`:

```text
if hit_recovery != 0:
    hit_recovery = (hit_recovery - 1) & 255
else if secondary_wait != 0:
    secondary_wait = (secondary_wait - 1) & 255
```

The secondary addresses are `$698,$699,$69A`, the existing
`FighterRecoveryWaitTicks` array. A hit-recovery value of 1 becomes zero but
still takes the branch that bypasses the secondary decrement.

| Before: hit / secondary | After one eligible pass | After two eligible passes |
| --- | --- | --- |
| 1 / 1 | 0 / 1 | 0 / 0 |
| 2 / 120 | 1 / 120 | 0 / 120 |
| 0 / 120 | 0 / 119 | 0 / 118 |

The audit checks all 65,536 pairs of input bytes. These are nonzero tests,
so high-bit byte values still count down normally here. The display timer is
not added to the two recovery waits, and suspension can interrupt the sequence
of eligible passes. This sharpens the existing explanation of the
[post-round recovery hold](round-results.md).

## 3. The BCD round clock and its zero-clock grace

Round setup writes divider 25 and displayed time `$30` (`$630A/$6310`). Each
eligible fight-clock pass first decrements the divider **unconditionally**.
If its new value is zero and the displayed clock is nonzero, it decrements
that BCD byte and reloads the divider with 50. If the displayed clock is
already zero, it leaves the divider at zero. On the next eligible pass that
zero wraps to 255.

The `SBCD` instruction consumes the extend flag. Here a zero divider result
can only have come from old divider 1, so the preceding `SUBQ.B` performed
`1-1` without a borrow and left `X=0`. The intervening branches and moves
preserve X. The valid-BCD clock therefore loses exactly one displayed unit;
there is no missing explicit CCR clear on this path.

Foreground `FightRoundContinues` does not end solely because the displayed
byte is zero. At zero it also requires a **signed byte divider below 20**.
Otherwise it still examines the three point bytes, each through a signed
comparison with 6. The exact arbitrary-byte domains are:

| Gate | Bytes that end the round |
| --- | --- |
| Time is zero, divider below 20 as signed byte | 0–19 and `$80..$FF` |
| A point byte is at least 6 as signed byte | 6–127 |

The return is `D0.W=0` with Z set when the round ends, or `D0.W=1` with Z
clear when it continues. D0's upper word is retained.

A deliberately bounded model starts at time 30/divider 25, keeps all points
zero, applies one eligible timer service per step and queries continuation
after each step:

| Eligible service count | Displayed time | Divider | Immediate continuation query |
| ---: | ---: | ---: | --- |
| 0 | 30 | 25 | Continue |
| 25 | 29 | 50 | Continue |
| 75 | 28 | 50 | Continue |
| 1,475 | 0 | 50 | Continue |
| 1,505 | 0 | 20 | Continue |
| 1,506 | 0 | 19 | End |

These are service counts under the stated assumptions, not a measured round
duration. Actual queries occur in the separately paced foreground loop;
other state writes, point limits, mode changes and slot 0's `$1C` gate can
change the sequence. The analyzer also checks all 25,600 combinations of
valid BCD clock values and divider bytes for one local timer step.

## 4. Foreground pacing uses a changing byte threshold

`WaitAndSwapFightFrame` at `$65A6` clears D2.W, loads the speed byte and adds
`TimingAdjustment` with `ADD.B`. The effective index is:

```text
index = (FightSpeedSelection + TimingAdjustment) & 255
threshold = byte[ $65A0 + index ]
```

The six stored table bytes are `1,3,4,5,6,7`. The sampled threshold and
elapsed counter are both zero-extended to words. Consequently their signed
word comparison has the same order as unsigned bytes: keep waiting while
`counter <= threshold`; proceed when `counter > threshold`.

For the five keyboard-selected speed values and adjustment zero:

| Speed index | Threshold | First admitted counter value |
| ---: | ---: | ---: |
| 0 | 1 | 2 |
| 1 | 3 | 4 |
| 2 | 4 | 5 |
| 3 | 5 | 6 |
| 4 | 6 | 7 |

Every unsuccessful comparison branches back to `$65A6`, re-reading speed,
adjustment, threshold and counter. A changed speed can affect an ongoing
wait. The counter wraps as a byte, and only the active VBlank path increments
it. Rendering and prior HUD work can already have consumed part of an interval
before foreground reaches this loop; the table is not a standalone frame-rate
schedule.

There is no six-entry bounds check. Across all pairs of possible input bytes,
1,536 pairs produce indexes 0–5 and 64,000 produce indexes beyond the declared
table. These counts characterize arithmetic, not normal input distributions.
The source preserves subsequent bytes rather than introducing a clamp.

`TimingAdjustment` is loaded as zero and explicitly cleared at `$17E6`,
before startup's cold/warm signature branch. Its other reviewed uses subtract
it in the speed-badge index and gate the music service's skip counter. No
nonzero initialization or physical PAL/NTSC meaning is established. The
[music-runtime guide](music-runtime-contracts.md) describes the skip logic.

## 5. Publication selects matched buffers through ordered stores

`PublishFightFrame` at `$65C4` is a separate callable entry after the pacing
loop. It increments `RenderFrameCounter` **before** its raster wait. The
counter therefore records entries to publication, rather than proving that
each corresponding screen has already been displayed.

After the raster predicate accepts 210–250 inclusive, the routine clears the
elapsed counter and suppression word, then computes
`BufferSetOffset = (BufferSetOffset XOR 4) AND 4`. All 256 input bytes become
either 0 or 4. Its fourteen stored pointer values are:

| Selected field | Offset from `$663C` | Selector 0 | Selector 4 |
| --- | ---: | --- | --- |
| Draw framebuffer | 0 | `$78000` | `$70000` |
| Restoration-list base | 8 | `$1C1DC` | `$1C5DC` |
| Display framebuffer | 16 | `$70000` | `$78000` |
| Fighter collision read image | 24 | `$66E20` | `$68E20` |
| Secondary collision read image | 32 | `$6AE20` | `$6CE20` |
| Fighter mask write image | 40 | `$68E20` | `$66E20` |
| Secondary mask write image | 48 | `$6CE20` | `$6AE20` |

The routine writes draw pointer, restoration base, restoration cursor,
display pointer, the two mask-read pointers, then the two mask-write pointers.
`RestoreListCursor` is explicitly copied from the selected base. Clearing a
list's bytes elsewhere is a separate operation and does not reset that cursor.

For coherent initial selector states, completed publication makes the old
draw screen the new display screen, and the old mask-write images the new
mask-read images. Session initialization can assign these fields separately;
the pair table is not an invariant for every intermediate state.

No local interrupt mask makes these eight stores one indivisible operation.
The manifest contains the nine store prefixes for each selector, eighteen
snapshots in total. It does not claim that hardware or a particular interrupt
actually observes every prefix. The calls that redraw round status and update
belt colors occur after the pointer stores.

Those final calls also establish a useful register result. `DrawRoundTime`
ends with `ANDI.W #$F,D0`; its glyph painter preserves D0. The belt-color
routine preserves D0, including through its saved-register rank helper.
Thus the ordinary return from publication leaves D0.W in 0–15: the low nibble
last sampled from the clock by the HUD tail. This does not promise that the
RAM clock is still unchanged at return. It does establish a zero higher
index byte for the reviewed subsequent byte-sized move loads discussed in
[fighter-control-contracts.md](fighter-control-contracts.md).

The VBlank helper at `$EF4` programs four display-plane addresses 40 bytes
apart from `DisplayFramebufferPtr`; early VBlank then captures that pointer
at `$644`. `PublishFightFrame` itself selects the RAM pointers. The subsequent
hardware-write time depends on execution scheduling.

## 6. Tick waits count observations, and raster waits use word bounds

### `WaitVBlankTicks` at `$773C`

Mode zero returns immediately at the outer check. Otherwise the routine
samples the low master byte in D0.B, polls until a different byte is observed,
then tests and decrements D1.W. With mode continuously nonzero, count zero
still requires one observation, and positive word count n requires n unequal
observations. A word such as `$FFFF` is a long decrementing count; there is
no signed-negative early return.

The inner polling loop does not recheck mode. A transition to mode zero
while the tick byte stays equal therefore does not itself release that loop.
After a change and a nonfinal decrement, the next outer check can return.

An observed change can represent several intervening tick increments, or an
explicit write by another routine. Conversely, 256 unseen increments can
leave the same byte and remain undetected. The helper counts comparisons
that differ, not every event between comparisons. Its six bounded trace
examples include wrapping, count zero, a mode change during the inner poll,
and a trace that remains pending. Pending means the supplied observations
did not complete the wait; it is not a predicted hardware timeout.

D0.B is scratch, but its upper 24 bits remain unchanged. D1.W is the counter,
with D1's upper word retained. The helper does not save registers or install
its own interrupt policy.

### `WaitForRasterRange` at `$775C`

This helper reads a longword at `VPOSR`, shifts it right eight bits, and
applies `ANDI.W #$1FF,D3`. The low word is the nine-bit beam coordinate.
Because the AND is word-sized, D3's upper word can retain bits from the
shifted read. Treating all of D3.L as a zero-extended beam value would change
the contract.

Signed word comparisons accept `D0.W <= beam <= D1.W`. Both boundaries are
inclusive. The decoded startup caller requests 2–10, admitting nine of the
512 representable beam positions; publication requests 210–250, admitting
41. A reversed range such as 250–210 admits none, rather than representing a
window across wraparound. Bounds are not clamped or validated.

D0/D1 are unchanged. D3 and condition codes are scratch. The helper has no
timeout, and acceptance of a representable coordinate does not prove a
particular video mode will produce it. The 131,072 register cases vary all
512 beam values and all 256 possible surviving upper-byte tags; they verify
the extraction and upper-word distinction, not a display device.

## Reproduction and limits

```sh
python3 tools/analyze-frame-timing.py \
  --image build/reconstructed.bin --source source/ikplus.asm --check
```

The analyzer checks the full image hash, pinned opcodes, the six thresholds,
fourteen pointer values and all 26 wait/publication calls. Alongside the
models above, it checks 65,536 threshold/counter comparisons and all 65,536
speed/adjustment byte pairs. The models are deliberately local and state their
input assumptions. No interrupt scheduler, complete game, physical refresh
rate, sample playback or screen visibility is simulated.

Whole-image assembly and source-address checks are recorded separately in
[verification.txt](verification.txt). The wider foreground ordering is in
[fighting-engine.md](fighting-engine.md), restoration records in
[sprite-contracts.md](sprite-contracts.md), and exception-frame transfers in
[exception-transfers.md](exception-transfers.md).
