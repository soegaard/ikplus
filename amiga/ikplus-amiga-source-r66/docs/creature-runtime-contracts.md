# Spider, crawler and fish runtime contracts — R13

This pass follows the small scenery creatures through their actual byte
tests, table lookups, painter inputs and restoration calls. It adds names to
internal stages and data views while retaining every original instruction.
The source evidence covers **234 instructions / 1,032 bytes** in six complete
primary spans, plus **114 supporting instructions / 502 bytes**.

The maintained files are [creature-runtime-contracts.cnf](../disassembly/annotations/creature-runtime-contracts.cnf),
[creature-runtime-contracts.json](creature-runtime-contracts.json), and
[analyze-creature-runtime-contracts.py](../tools/analyze-creature-runtime-contracts.py).
The instructions remain in the single [ikplus.asm](../source/ikplus.asm).
Addresses below are hexadecimal runtime addresses; subtract `$600` for
the offset in the established 362,496-byte reference image.

## What the player sees and what the state represents

| Creature | Visible behavior | State and representation |
| --- | --- | --- |
| Spider | A small leg pose emerges, descends on a fine thread, then rises out of view | One shared frame byte, a direction bit, eight depth limits, two padded one-bit pose slots, and two word tables |
| Crawler | A tiny creature advances through a short crawling sequence | Twelve prepared four-plane cells, a byte phase, a coarse-X byte and eight endpoints |
| Fish | A fish follows a short jump and may repeat nearby | Twenty prepared poses per direction, a signed byte timer comparison, sixteen position entries and a repeat byte |

These descriptions identify the stored graphics and CPU-side behavior.
The audit supplies local inputs; it does not add a new emulator playthrough,
screen capture or hardware timing measurement.

The [scenery overview](scenery-control.md) explains the one-event dispatcher.
The [R12 event audit](scenery-event-contracts.md) covers request selection and
periscopes, and the [reset audit](scenery-reset-contracts.md) separates loaded
state from what repeated initialization actually clears. Shared painter and
startup-conversion details remain in [sprite-contracts.md](sprite-contracts.md)
and [artwork-preparation.md](artwork-preparation.md).

## Entry boundaries and service order

| Entry | Complete span, exclusive end | Local gate and result |
| --- | --- | --- |
| `AnimateHangingSpider` | `$196A2..$1981A` | Low two scenery-tick bits must be zero; no local event-ID test |
| `RestorePreviousCrawlerMark` | `$19904..$1992C` | Event 3 and nonzero saved address admit restoration |
| `AnimateTinyCrawler` | `$1992C..$199CC` | Tick gates movement and endpoint testing; other calls still paint |
| `AnimateJumpingFish` | `$19A04..$19B6A` | Event must equal 4 before any initialization or stepping |
| `RestorePreviousFishMark` | `$19B6A..$19B92` | Event 4 and nonzero saved address admit restoration |
| `RestoreSceneryStrip` | `$19B92..$19BCC` | Full destination pointer and an inclusive word DBF counter |

The outer service calls fish, crawler and periscope restoration **before**
water painting and current-event dispatch (`$18C42..$18C7E`). The dispatcher
then increments `SceneryTick` before calling the selected handler. A terminal
creature call can therefore skip its own paint after the ordinary outer
service has already restored its old mark.

Direct entry has a narrower contract: neither crawler nor fish clears its
saved draw address merely because the animation terminates. The restoration
wrapper is a separate operation. Spider painting uses no saved-address field.

## Spider: two independent byte gates

`AnimateHangingSpider` first tests `SceneryTick & 3`. A nonzero result returns
without either movement or drawing. An admitted call next examines the
**high two bits of the separately sampled master byte** at `$608`.

| Master byte | Action before painting |
| --- | --- |
| 0–63 | Keep the frame byte; test the water phase and possibly toggle direction |
| 64–255 | Perform an ascent or descent step selected by motion bit 0 |

The no-motion window compares byte `$1887A`, now named `WaterRow17Phase`,
with 15 using signed `BGE` (`$196BC..$196D0`). Values 0–14 and `$80..$FF`
toggle **only bit 0** of `SceneryMotionFlags`; 15–127 retain it. Ordinary water
updates keep phases in 0–31, but the raw-byte condition is wider. Both
branches then paint the current frame. There is no once-per-window latch:
repeated admitted calls in this window can toggle again.

Outside that window, ascent executes `SUBQ.B #1` on the frame and tests N
with `BPL`. Incoming zero becomes `$FF`, clears the event, and returns before
painting. Incoming `$80` instead becomes `$7F` and continues; this is a test
of the wrapped result, not a signed comparison of the old frame with zero.

Descent increments the byte and compares the new value with the selected
limit using signed `BLT`. Reaching the limit assigns the **entire motion
byte to one**, clearing any other bits. The newly reached frame is still
painted. The eight stored site limits are:

| Site | Initial coarse X | Initial Y | Limit |
| ---: | ---: | ---: | ---: |
| 0 | 60 | 42 | 35 |
| 1 | 132 | 42 | 39 |
| 2 | 149 | 67 | 19 |
| 3 | 162 | 62 | 29 |
| 4 | 114 | 58 | 19 |
| 5 | 90 | 58 | 19 |
| 6 | 98 | 57 | 19 |
| 7 | 80 | 43 | 19 |

Those positions come from the spider group, entries 8–15 of the three
placement arrays. With initialized frame zero and ordinary direction
updates, the maximum reached frame is 39. The raw control checks also
exercise high-bit frames without dereferencing their resulting table indices.

## Spider: the reveal tables and retained thread

The pose data at `$1981A` and `$1983A` occupies **two 32-byte slots**, each
with sixteen words. The first five words contain pixels; the other eleven
are zero. The first word in both poses is `$1000`, a single set pixel.

The painter selects slot `(frame & 1) XOR 1`. Its two table views are:

| Data view | Address | Declared entries | Meaning for frame `f`, 0–40 |
| --- | --- | ---: | --- |
| `SpiderDestinationRowOffsets` | `$1985A` | 41 words | `160 × max(f−6, 0)` bytes |
| `SpiderSourceRevealOffsets` | `$198AC` | 41 words | `2 × max(6−f, 0)` bytes within the selected pose slot |
| `SpiderRevealOffsetPadding` | `$198FE` | 3 words | Preserved zero tail, outside those paired views |

Every paint visits **seven source words**. Frames zero and one produce
blank windows. Frame two reveals one nonzero row; later early frames reveal
more of the body at the same destination. From frame six onward, the source
starts at the pose's first word and the destination advances by scanlines.

Parity matters to the exact read extent: across the declared frames, slot
zero supplies words 0–11 and slot one supplies words 0–12. Their final four
and three zero words are never read by these windows. The tables have no
runtime bounds check; the declared view is not a statement about arbitrary
frame-byte reachability.

The destination's first word is:

```text
framebuffer + 160 × Y + 2 × floor(coarse_X / 8) − 2
            + SpiderDestinationRowOffsets[frame]
```

The direct painter has a **two-byte left correction**, distinct from the
shared sprite painter's four-byte correction. It rotates a zero-extended
source word right by `2 × (coarse_X & 7)` using `ROR.L`, then uses only the
low word. Bits that leave that word do not wrap back into it.

For each row, clean words are read from the prepared `BackgroundBitmap`
at the corresponding position. A zero mask copies those words directly.
For a nonzero shifted mask:

| Plane | Stored word |
| --- | --- |
| 0, color byte zero | `background & ~mask` |
| 0, color byte nonzero | `(background & ~mask) | mask` |
| 1, 2 and 3 | `background & ~mask` |

The handler writes both `$78000` and `$70000`: seven rows × four planes ×
two buffers gives **56 word stores / 112 distinct written bytes** per paint.
It reads no scene stencil. Background outside the mask comes from the clean
background bank, so it does not preserve arbitrary marks already in those
written words.

The thread follows directly from this write pattern. During a one-row
descent, the previous top row is outside the new seven-row rectangle and
retains its single set pixel. Successive calls leave a vertical thread.
During ascent, the moving rectangle reconstructs the lower background and
progressively removes it. Independent word and pixel models agree throughout
32 supplied descent/ascent traces, including two color branches and patterned
backgrounds. Each trace restores the visited region to its original words.
Those traces force an admitted movement visit each time; they do not assign
a completion duration to the separately gated live animation.

## Crawler: movement is gated, drawing usually is not

At `$1992C`, scenery-tick phases 1, 2 and 3 go directly to painting. Phase
zero increments the animation byte. The signed new value 12–127 causes a
three-unit coarse-X step and resets the phase to zero; new high-bit values
follow signed `BLT` and retain that value. The ordinary initialized cycle
is therefore 0–11, but the raw byte behavior is not unsigned modulo twelve.

Every eligible phase-zero call next checks its endpoint, whether or not a
twelve-pose cycle has just completed. Both X and the endpoint are
zero-extended before `CMP.W`, so all coordinate bytes 0–255 compare as
nonnegative values here. X at or beyond the endpoint clears the event and
returns without painting. Noneligible calls skip the endpoint test entirely.

| Site | Start coarse X | Endpoint | Completed twelve-pose cycles before termination |
| ---: | ---: | ---: | ---: |
| 0 | 16 | 75 | 20 |
| 1 | 76 | 92 | 6 |
| 2 | 96 | 112 | 6 |
| 3 | 115 | 160 | 15 |
| 4 | 164 | 174 | 4 |
| 5 | 79 | 112 | 11 |
| 6 | 115 | 155 | 14 |
| 7 | 164 | 174 | 4 |

The counts use initialized phase zero and the stored sites. The analyzer
checks all eight paths under four initial tick phases with explicitly
consecutive supplied tick bytes. It also checks arbitrary byte-phase and
coordinate conditions separately.

### Prepared crawler cells and the extra cleanup row

The source pointer is `$1DDBC + 2 × frame` in the startup-converted sprite
sheet. The paint call supplies coarse X, Y, D6=4, ordinary composition mode
and A5=40 for the row-stepped stencil. It samples `DisplayFramebufferPtr`;
the shared painter preserves its register inputs and publishes the actual
destination through `LastSpriteDrawAddress`. The crawler copies that value,
including zero after rejection, into its saved-address field.

There are twelve cells with five stored rows each. **Every fifth row is
zero in all four planes**, and the actual painter consumes four rows.
Cells 6–11 contain cells 0–5 shifted three pixels right. The external
three-coarse-unit step after twelve phases is six pixels in the shared
painter's coordinate system. These are independently extracted prepared
artwork facts, with no new visible-defect inference.

`RestorePreviousCrawlerMark` requires event 3 and a nonzero saved address.
It supplies D6=4 to the raw DBF helper, which restores **five rows / 80 bytes**,
then clears the saved address. The fifth cleanup row is included even though
only four rows were painted.

## Fish: initialization shares its second random result

The fish handler first requires event 4. Nonzero `FishInitializationPending`
then clears that byte, clears the request word, and consumes two supplied
random-byte returns in this order:

| Selection | Input bits |
| --- | --- |
| Period 3 or 4 | Bit 0 of the first byte |
| One of sixteen X/Y sites | Bits 0–3 of the second byte |
| Motion byte 0 or 1 | Bit 5 of the second byte |
| Whether to load the site's repeat count | Either high bit of the second byte set |

Bit 4 of the second byte is unused. Position, direction and repeat
eligibility share that one byte; they are not separate random calls.

| Site | X | Y | Enabled repeat count |
| ---: | ---: | ---: | ---: |
| 0 | 20 | 74 | 0 |
| 1 | 20 | 85 | 0 |
| 2 | 32 | 78 | 1 |
| 3 | 36 | 90 | 1 |
| 4 | 48 | 84 | 1 |
| 5 | 64 | 80 | 2 |
| 6 | 84 | 81 | 1 |
| 7 | 112 | 79 | 2 |
| 8 | 122 | 80 | 1 |
| 9 | 132 | 85 | 2 |
| 10 | 144 | 76 | 1 |
| 11 | 164 | 78 | 0 |
| 12 | 70 | 82 | 3 |
| 13 | 104 | 82 | 2 |
| 14 | 128 | 88 | 2 |
| 15 | 36 | 91 | 1 |

Initialization retains `SceneryFrameIndex`, `FishFrameTick` and the saved
fish drawing address. It then falls through into timer service on the same
call. The ordinary basic-event selector clears the phase byte separately;
it does **not** clear `FishFrameTick`. The reset and selection contracts must
therefore remain distinct from this local initializer.

## Fish: signed counters, boundary returns and fixed Y

The handler increments `FishFrameTick` modulo 256 before comparing it with
`FishFramePeriod` using signed byte `BLT`. An admitted step increments the
phase byte and clears the tick. The following signed comparison admits
phase values 20–127 to cycle-boundary handling. Raw phases `$80..$FF` instead
take the drawing path; the finite raw-control checks do not dereference
their out-of-domain artwork indices.

At a cycle boundary, the repeat byte decrements before `BMI`:

| Incoming repeat byte | Result | Control action |
| --- | --- | --- |
| 0 | `$FF` | Clear the event |
| 1–128 | 0–127 | Clear phase/tick and prepare another cycle |
| 129–255 | 128–254 | Clear the event |

In particular, incoming `$80` becomes `$7F` and restarts. On restart the
coarse X changes by −8 when motion is zero and +8 for any nonzero motion.
**Both restart and completion return before painting.** Completion retains
the terminal phase, timer, period, coordinates and saved drawing address
locally; the already decremented repeat is retained too.

A separate test changes X at phase six only when the frame tick is zero:
−4 for motion zero and +4 otherwise. An ordinary initialized cycle performs
this correction once. Y is never changed after initialization; the vertical
jump shape is in the stored pose sequence.

With initial phase/tick zero, period `P` and loaded repeat `R`, a complete
supplied control trace has `R+1` cycles and:

```text
calls including boundary visits = 20 × P × (R+1)
paint calls                    = (20 × P − 1) × (R+1)
final coarse-X displacement    = direction × (4 × (R+1) + 8 × R)
```

The equations agree with all 512 semantic initializer cases: both first-byte
bit classes and every possible second byte. Eight representative complete
traces also execute the literal control-prefix opcodes. The full traces
hold other state writers absent and do not simulate water or painter traffic
between calls. They count handler calls, not measured frames or seconds.

### Fish drawing and restoration

The prepared source is `$1CA5C + 2 × frame`, with `$8C0` added for nonzero
motion. That separation is fourteen 160-byte prepared rows. Each direction
contains twenty frame columns; the paint call supplies D6=14 and A5=40.
After the shared painter returns, its published address is copied into
`PreviousFishDrawAddress`, including a zero rejection result.

`RestorePreviousFishMark` supplies D6=14 to the inclusive DBF helper. It
therefore restores **fifteen rows / 240 bytes**, then clears the saved address.
Its event and address gates retain the saved field when restoration is skipped.

## The shared rectangular restore contract

`RestoreSceneryStrip` takes the complete incoming D1.L as its destination.
It derives the clean source as `$2C5CA + (D1.L & $7FFE)`. Each body-first
iteration copies a longword in each of four planes, then advances both
pointers by 160 bytes. D6.W starts as an **inclusive counter**: zero performs
one row, four performs five, fourteen performs fifteen, and `$FFFF` would
perform 65,536 rows. The helper performs no coordinate or row clipping.
At coarse X 168–175, each four-byte copy begins at plane-row byte 38,
so its second word crosses into the following plane or scanline. The
address checks include the ordinary fish/crawler positions 168 and 173.

Its MOVEM saves D0–D3/D6/A0–A1; the body uses only that set, so all general
registers survive the helper. Condition codes do not. The wrappers themselves
have a narrower preservation contract:

| Wrapper path | Register changes |
| --- | --- |
| Event mismatch | No general-register change |
| Matching event, saved address zero | D1.L becomes zero; D6 is retained |
| Matching event, nonzero address | D1.L becomes that address; D6.W becomes 4 or 14, retaining its upper word |

Raw pointer/DBF examples describe arithmetic and loop population. Copy
footprints are checked with aligned ordinary framebuffer destinations;
the audit does not model address-error exceptions or arbitrary invalid memory.

## Register boundaries

| Entry | Registers that can change | Preserved general registers |
| --- | --- | --- |
| Spider | D0–D7, A0–A3 | A4–A6 |
| Crawler | D0–D3, D6, A0, A1, A5 | D4, D5, D7, A2–A4, A6 |
| Fish | D0–D3, D6, A0, A1, A5 | D4, D5, D7, A2–A4, A6 |
| Shared strip restore | None on return | All general registers |

Early control returns touch subsets of the listed registers. The random-byte
wrapper preserves all general registers except D0, and the shared painter
preserves its general-register inputs. Neither fact establishes a preserved
condition-code contract for a complete creature handler. Stack traffic and
interrupt interleavings are outside the finite models.

## Reproduction, evidence and verification scope

```sh
python3 tools/analyze-creature-runtime-contracts.py \
  --image /path/to/unpacked-ikplus.bin \
  --source source/ikplus.asm --check
```

Default execution writes only this topic's JSON. The check mode writes
nothing. It first requires the complete original image hash, contiguous
instruction spans, exact instruction bytes, and pinned address/mnemonic/byte
digests. Source operand spellings do not enter the evidence. Twenty literal
blocks and twelve table views, totaling 394 stored table bytes, expose the
operands and dimensions used by the models.

| Bounded check | Cases |
| --- | ---: |
| Spider scenery/master byte pairs | 65,536 |
| Spider water phase / representative motion-byte combinations | 2,048 |
| Spider all frame bytes, direction patterns and eight limits | 8,192 |
| Spider word/pixel row comparisons | 5,360 |
| Spider stored-site and declared-frame address combinations | 328 |
| Complete supplied spider thread traces | 32 |
| Crawler scenery-tick/frame byte pairs | 65,536 |
| Crawler X/site/gate combinations | 8,192 |
| Complete supplied crawler control traces | 32 |
| Fish semantic initializer pairs | 512 |
| Fish first-byte values with four second-byte fixtures | 1,024 |
| Fish event/init gates | 1,024 |
| Fish timer/period byte pairs | 65,536 |
| Fish phase/repeat byte pairs | 65,536 |
| Fish phase-six X/motion combinations | 1,024 |
| Complete fish field-model traces / literal-prefix traces | 512 / 8 |
| Restoration wrapper gates and register widths | 1,536 |
| Raw DBF-count examples / ordinary copy-footprint cases | 9 / 40 |

The opcode interpreter supports only the instructions reached in declared
control prefixes and restoration wrappers. It stops at the painting boundary,
abstracts random/restore calls and limits each entry to 200 instructions.
Separate word/pixel and address models cover the direct spider painter and
cleanup geometry. Shared sprite composition retains its existing audit.

Raw-state checks distinguish signed comparisons and wrapped subtraction from
ordinary initialized cycles. They do not establish that all those states occur
in play. Random samples are supplied, table populations are not frequencies,
and no call count is presented as an observed wall-clock duration.

## R13 qualifications to earlier summaries

- The old spider banner's “two seven-scanline poses” describes the paint
  window, but storage is two padded sixteen-word slots. Its direction
  window also needs the independent master-byte and signed water-phase tests.
- The crawler paints four rows and restores five; the fifth stored art row
  is blank. Its tick gate does not suppress drawing, and only eligible calls
  test the endpoint.
- Fish initialization keeps both animation counters and immediately services
  them. Position, direction and repeat eligibility share the second sample.
- Both fish cycle-boundary branches return before drawing. Period and phase
  comparisons are signed; the repeat test examines N after subtraction.
- The shared rectangular restore uses a body-first DBF counter. It does not
  have the shared sprite painter's row-count convention or clipping checks.
