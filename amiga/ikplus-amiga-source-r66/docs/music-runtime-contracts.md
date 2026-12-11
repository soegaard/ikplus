# Music interpreter: service order, duration, pitch and channel ownership

R17's [named field operands](music-fields.md) replace numeric displacements
in 70 existing instructions while preserving their exact encodings and this
runtime catalog. The 25 equates describe field offsets and record stride.

R16's [physical music layout](music-layout.md) displays the state and event
fields directly in the assembly and catalogs adjacent unlisted records.
It preserves the contracts below and establishes no additional playback path.

R9 documents the runtime contract of the existing music interpreter at
`$D284..$D5D2` and its service/control entries at `$133C..$13F6`. It adds
internal names and comments without adding code ranges or changing bytes.
R6's [music-data catalog](music-data.md) remains authoritative for the
62-byte voice records, patterns, descriptors, envelopes and adjacent-word
reads. This chapter explains the order in which those fields are used.
R12's [effect-runtime-contracts.md](effect-runtime-contracts.md) documents
the effect-side request, promotion, Copper and qualifying audio-entry
contracts that set or clear channel-3 ownership, including retained reset
state and explicitly supplied local entry sequences.

Three distinctions matter when following the listing. A note or rest
consumes its first duration unit during decoding. A duration of one is
handled before an attack phase can switch to its loop. And handing audio
channel 3 back from an effect does not copy its dummy registers or insert
an automatic sample restart. These are instruction-level contracts, not
new listening observations.

The evidence is in [music-runtime-contracts.cnf](../disassembly/annotations/music-runtime-contracts.cnf),
[music-runtime-contracts.json](music-runtime-contracts.json) and
[the source listing](../source/ikplus.asm). The reproducible checker is
[analyze-music-runtime-contracts.py](../tools/analyze-music-runtime-contracts.py).
It verifies 216 instruction rows, 44 selected control anchors and the
existing data catalog, then applies bounded arithmetic and abstract voice
models. It does not execute a 68000 or emulate Paula.

All addresses are runtime addresses with origin `$600`; range ends are
exclusive. The underlying reference remains 362,496 bytes with SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.

## What the player sees and hears

The music uses four independently serviced software voices. Each reads
periods, durations, sample selections and envelope/pitch commands from
its own pattern order. All four pass through the same interpreter. An
effect can borrow the fourth hardware audio channel while that voice's
software state continues advancing into a RAM write sink.

The code explains when registers are programmed and which software
state advances. It does not establish an audible instrument name, a
measured note length or a hardware sample-completion time. “Attack,”
“loop,” “slide” and “modulation” below identify the established data fields
and code paths. In particular, the loop-programming branch is selected
by software duration/phase state, not by an audio-completion interrupt.

## How the data is represented

The four bases are `$D5D4`, `$D612`, `$D650` and `$D68E`, exactly 62 bytes
apart. Important fields for this audit are:

| Offset | Representation | Runtime role |
| --- | --- | --- |
| +0 | Word | Nonzero bypasses the entire voice call |
| +2 | Word | Remaining duration, interpreted through equality tests and word decrements |
| +4 | Word | Descriptor mode and later sample phase; phase 3 requests loop programming |
| +6 | Word | Current period, including accumulated pitch changes |
| +8/+10/+12/+14 | Four words | Slide mode, step, unsigned limit, delay |
| +16 | Word | Modulation phase; zero disables it |
| +18 | Longword | Current envelope cursor |
| +22 | Longword | Saved event cursor, committed by timed note/rest paths |
| +26/+30 | Two longwords | Next pattern-pointer cursor and saved restart list |
| +34 | Longword | Envelope start selected by a command |
| +38/+42 | Longword/word | Attack sample address and word length |
| +44/+48 | Longword/word | Loop sample address and word length |
| +50/+52/+54/+56 | Four words | Modulation countdown, reload, additive step, subtractive step |
| +58/+60 | Two words | Original stored fields with no read consumer in this decoded player |

The note/rest copy from `+62` to `+60` is unchanged. For voices 0–2 its
source is the next record's bypass word; voice 3 reads the zero bootstrap
sentinel. This audit does not reinterpret the records as 64-byte structures
or assign an effect to that unread destination. The exact addresses and
overlapping descriptor stores remain documented in
[music-data.md](music-data.md).

## Service eligibility precedes the playback-enable test

`ServiceMusicTick` at `$133C` first tests `TimingAdjustment`, byte `$612`.
If it is zero, the skip counter at `$902` is untouched. If nonzero, the
routine increments that counter as a byte and compares the result with
six using **signed `BLT`**. A result at least six clears the counter and
returns immediately. Only the remaining path tests
`MusicPlaybackEnabled` at `$610` and calls `StepAllMusicChannels`.

The usual counter cycle, beginning at zero, is therefore five voice
updates followed by one skipped call. Playback being disabled does not
freeze this counter: skip processing occurs first. Enabling music writes
the enable byte and volume scale 15; it does not reset the skip counter.
A stretch with zero `TimingAdjustment` also preserves the current phase
of that counter.

The signed comparison is part of the exact byte contract. For example,
an incoming counter `$7F` increments to `$80` and takes the eligible path,
because `$80` is negative as a signed byte. The regular 0–5 cycle is the
ordinary case, not a replacement for the original branch semantics.
These unusual counter examples are model fixtures, not evidence of a
normal nonzero setup for `TimingAdjustment`.

A skipped or disabled call changes no general registers. An active call
does not save the interpreter's scratch registers. No fixed seconds-per-call
conversion is assumed here; callers and their scheduling gates are a
separate contract.

## Priority inside one voice call

`StepMusicChannel` at `$D308` evaluates these cases in order:

| Priority | Condition on entry | Work before return |
| ---: | --- | --- |
| 1 | Bypass word nonzero | Return immediately; duration, pointers and audio fields remain untouched |
| 2 | Duration zero | Decode commands until a note, rest or command-return ends the call |
| 3 | Duration one | If sample mode is nonzero, write the DMA clear mask; decrement to zero; update pitch and envelope |
| 4 | Other duration, sample phase 3 | Program loop address/length; decrement duration; set phase 1; update pitch and envelope |
| 5 | Other duration/phase | Decrement duration; update pitch and envelope |

Within an ordinary pitch/envelope update, the order is **slide, then
modulation, then envelope**. The last duration unit still receives those
updates, even though the counter has just reached zero and DMA may have
been cleared. Decoding the next event waits for the next eligible call.

### Timed event onset consumes one unit

For a new note, `$D45E/$D462` store its encoded duration and immediately
subtract one. A rest does the same at `$D49A/$D49E`. Neither onset path
runs the slide/modulation update in that call. A note does apply its first
envelope value; a rest writes volume zero and returns.

For an ordinary encoded duration of six and a nonzero-mode instrument:

| Relative eligible call | Entry path | Remaining duration afterward | Sample programming |
| ---: | --- | ---: | --- |
| 0 | Decode note | 5 | Period, attack address/length, DMA enable, first envelope value |
| 1 | Phase-3 loop transition | 4 | Loop address/length, then pitch/envelope |
| 2 | Continue | 3 | Pitch/envelope |
| 3 | Continue | 2 | Pitch/envelope |
| 4 | Continue | 1 | Pitch/envelope |
| 5 | Finish | 0 | DMA clear, then pitch/envelope |
| 6 | Decode next timed event | Depends on that event | Its control prefix and onset work |

The table describes CPU programming order. It does not assert that the
attack finishes playing between calls 0 and 1, or that a sample boundary
coincides with either call.

Three boundary durations expose why the priority matters:

| Encoded duration | Software consequence |
| --- | --- |
| 1 | Onset stores zero. The next call decodes another event; the finish and loop branches are both skipped. |
| 2 | Onset stores one. The next call finishes before testing phase 3, so no loop is programmed for that note. |
| 0 | Onset underflows to `$FFFF`; the next event is reached after 65,536 eligible calls in the uninterrupted model. |

All 811 distinct timed records in the referenced R6 views use positive
durations from 6 through 288. The short and zero cases document code
behavior outside that observed set; they are not newly found score events.

## Commands, cursor commitment and pattern boundaries

Unsigned event words above 100 are period/duration notes. Values at or
below 100 enter the existing indirect command table as **byte offsets**.
The actual defined values are 0, 4, …, 40. The dispatcher does not enforce
alignment or the table's tighter upper bound. The data catalog uses only
defined offsets; the model rejects undefined offsets rather than emulating
an arbitrary indirect jump.

Most commands continue immediately at `DecodeMusicEventWord`. Selecting
an instrument, envelope, slide or modulation does not itself consume a
timed service unit. Advancing a pattern can pass through a setup-only
pattern and reach another pattern's first note/rest in that same call.

Only the timed note and rest paths save the temporary A1 event cursor
back to `state+22`. Command `$00` performs `NOP; RTS` without that store.
Consequently, a zero-duration call that reaches it can begin again at the
old saved cursor next time. An untimed prefix can repeat, while any state
changes already made by its commands remain. A prefix that changes a
pattern-list cursor can also affect which path a subsequent call takes;
return does not roll those writes back. Command zero is defined but absent
from the four lists' referenced views.

The envelope command changes `+34`, the envelope **start**, without
immediately replacing the active `+18` cursor. A following note resets the
active cursor from that start. A rest performs the same copy and then
replaces it with `ZeroMusicEnvelope` before returning.

Pattern advance reads the longword through `+26`, advances that stored
cursor by four and enters the selected stream. At a zero terminator,
the restart path replaces `+26` from `+30`. Its temporary increment to
the adjacent trailer address is overwritten before dereference. The
longword-1 trailers are still not observed repeat counters.

Under the abstract model's stated initial-state and uninterrupted-call
assumptions, all four complete lists reach their next-cycle timed onset
after **22,848 eligible voice calls**. This agrees with the independently
flattened R6 duration timelines. It does not establish a wall-clock
duration or that every mutable pitch field returns to its initial value.

## Descriptor mode, attack phase and rest behavior

The same `+4` word serves first as a descriptor mode and later as a
sample-handling phase:

| Operation | Mode/phase effect | Register or state work |
| --- | --- | --- |
| Mode-zero descriptor command | Store zero at +4 | Write address and length directly through A2; no DMA write |
| Nonzero descriptor command | Store its mode at +4 | Copy attack/loop address-length fields into the voice; no DMA write |
| Note onset with +4=0 | Keep zero | Write period, DMA enable and envelope; do not reload an address/length here |
| Note onset with +4 nonzero | Set phase 3 | Program attack address/length before DMA enable and envelope |
| Later phase-3 call with duration greater than one | Set phase 1 | Program loop address/length; no DMA enable write in this branch |
| Finishing duration with +4 nonzero | Retain phase word | Write the supplied DMA clear mask |
| Finishing duration with +4=0 | Retain zero | Omit the DMA clear |

Referenced nonzero descriptors all contain mode 1. Their overlapping
longword copies at `+42` and `+46` correctly assemble the attack length,
loop address and loop length; the existing R6 field interpretation is
unchanged. Descriptor copies preserve literal sample addresses, including
odd stored values. This audit models written values rather than hardware
alignment or sample-fetch behavior.

A rest directly writes volume zero and sets the current envelope cursor
to `$D4C2`. It does **not** directly write DMACON, reset the sample phase,
clear a slide or reset modulation. Its zero-envelope words are
`0, 0, $00FF, $00FF`; the first marker holds the preceding zero, leaving
the second marker unconsumed on that path.

Retaining phase can matter for unusual transitions. If a rest begins
while `+4` is still 3 and its duration is long enough, a subsequent call
can program the loop while continuing to write zero volume. The bounded
fixture demonstrates that branch ordering without claiming it occurs
in the referenced ordinary score.

## Period slides use unsigned limits after word arithmetic

The slide reads mode, step, limit and delay from `+8/+10/+12/+14`.
Zero mode disables it. A nonzero delay is decremented without a step,
including the call that changes it from one to zero. The next pitch
update arriving with delay zero can apply the step.

Mode 1 adds the step; every other nonzero mode subtracts it. The result
wraps to sixteen bits **before** the unsigned limit comparison:

| Direction | Continue with candidate and retain mode | Otherwise |
| --- | --- | --- |
| Add, mode 1 | `candidate <= limit` | Clamp to limit and clear slide mode |
| Subtract, other nonzero mode | `candidate > limit` | Clamp to limit and clear slide mode |

Equality is therefore asymmetric. Adding 100 to period 900 with limit
1000 reaches the limit but leaves the slide enabled. On the next update,
another step overshoots, clamps and disables it. Subtracting 100 from
1000 with limit 900 reaches equality and disables immediately.

These are unsigned tests of wrapped words, not saturating arithmetic over
unbounded integers. For example, `65530 + 10` becomes 4 and can remain
below an additive limit of 500. Likewise, `50 - 100` becomes 65486 and
can remain above a subtractive limit of 20. A zero step still marks the
period as changed for programming purposes when the slide path executes.

The two referenced slide payloads are `(2,10,170,36)` at `$E998` and
`(1,10,339,0)` at `$E9A6`. A new note does not reset a remaining slide
delay; only the relevant command or later decrements change those fields.

## Modulation follows the slide and changes the same stored period

Phase zero disables modulation. Otherwise, a nonzero countdown at `+50`
is decremented without applying a change. At zero, the routine reloads
it from `+52` and performs one phase step:

| Normal phase on entry | Period operation | Next phase |
| ---: | --- | ---: |
| 1 | Subtract word +56 | 2 |
| 2 | Subtract word +56 | 3 |
| 3 | Add word +54 | 4 |
| 4 | Add word +54 | 1 |

The interval between such changes is `reload+1` eligible **pitch-update**
calls. Note onsets are not pitch-update calls. They reset an active phase
to one while retaining its countdown. Rest onset leaves both unchanged.

There is no separate immutable base-period field used by this operation.
The slide first changes the local period, then modulation changes that
same value, and their combined result is saved at `+6`. With no other
intervening period write or phase reset, four normal modulation steps add
`2*(add_step-subtract_step)` modulo 65536. The five referenced modulation
payloads use equal add and subtract steps, but note onsets or a slide can
still change the surrounding sequence of values.

For example, a slide can move 995 above its limit of 1000, clamp to 1000
and disable itself. A simultaneous subtractive modulation step of five
then writes 995. The final period need not equal the slide's clamp value.

The code does not normalize arbitrary phase words into 1–4. Values at
least three take the additive branch; only an increment that reaches
five wraps to one. A phase of `$FFFF` increments to zero and subsequently
disables modulation. The catalog's commands and normal transitions use
the ordinary phases; the all-word phase model separately checks this
literal behavior.

`MusicPeriodChanged` at `$D5D2` is shared scratch. Each pitch update clears
it, then a slide and modulation step can increment it to one or two.
A nonzero value causes the combined period to be stored in both the
voice and the selected register base. Bypassed calls and new-event paths
need not clear it. Its final value is not a frame-wide summary of changes
across the four voices.

## Envelopes hold a value and recalculate its scaled write

At `$D3F0`, A1 is loaded from the current envelope cursor. The interpreter
always reads `word[A1-2]` first, then examines `word[A1]`:

- If the current word is `$00FF`, retain the preceding word and leave
  the cursor in place.
- Otherwise consume the current word and advance the cursor by two.

The preceding-word read happens even when its result will be replaced by
the current value. There is no local stream-boundary guard. The referenced
streams supply values before their hold markers; the audit does not
generalize that data property into a safety check in the routine.

The chosen word and `MusicVolumeScale` are unsigned multiplicands. The
actual instruction sequence is `MULU`, `LSR.W #4`, `ANDI.W #$7F`, followed
by a word write at A2+8:

```text
product = unsigned16(envelope_word) * unsigned16(scale)
volume_register_word = ((product & $FFFF) >> 4) & $7F
```

Equivalently, it selects product bits 4–10. It does not saturate to 64.
At the ordinary scale 15, the referenced values from zero through 64
produce register words within 0–60. A held value of 64 writes 60 at scale
15 and 32 at scale 8 without moving the envelope cursor.

The hardware's seven relevant volume bits do not represent 128 linear
levels: bit 6 selects maximum volume. That register interpretation comes
from the [Amiga Hardware Reference Manual, Appendix A](https://www.theflatnet.de/pub/cbm/amiga/AmigaDevDocs/hard_a.html).
The model records CPU-written words and does not convert them into
measured loudness.

Only the low word of D0 is shifted and masked. Its upper multiplication
word remains, so the routine does not provide a uniformly zero-extended
volume or Boolean result in D0. A1 returns at the advanced word or the
held marker, which matters to callers that use it after the service.

## DMA words and channel-3 ownership

`StepAllMusicChannels` services voices 0, 1, 2 and 3 in that order. It
supplies these register bases and DMA words:

| Voice / ownership | A2 register destination | D1 note-enable word | D5 finish-clear word |
| --- | --- | --- | --- |
| 0 | `$DFF0A0` | `$8201` | `$0001` |
| 1 | `$DFF0B0` | `$8202` | `$0002` |
| 2 | `$DFF0C0` | `$8204` | `$0004` |
| 3, available | `$DFF0D0` | `$8208` | `$0008` |
| 3, `Audio3EffectActive` nonzero | RAM `$FAF4` | `$8200` | `$0000` |

For DMACON, bit 15 chooses setting versus clearing selected bits; bit 9
is the master DMA enable and bits 0–3 are the audio-channel enables.
Zero mask bits leave their corresponding state unchanged. These meanings
are specified in the same [hardware manual's DMACON entry](https://www.theflatnet.de/pub/cbm/amiga/AmigaDevDocs/hard_a.html)
and agree with the supplied `hardware/dmabits.i` definitions.

The borrowed voice still performs its actual DMACON stores. `$8200`
sets the master bit without changing channel 3's enable bit; `$0000`
clears no DMA bits. Only sample address, length, period and volume writes
through A2 are redirected to RAM. The defined CIA-bit commands also
retain their separate hardware target, although neither occurs in the
referenced pattern views.

When the ownership word later becomes zero, A2 selects the hardware
again. There is no dummy-to-hardware copy and no special reacquisition
branch. A continuing phase-1 note may write only volume when its pitch
does not change. A phase-3 handback can write loop address/length but
still has no DMA-enable write on that branch. The next note path supplies
its usual enable operation. Actual sample position and audible recovery
cannot be inferred from the dummy state alone.

In the bounded voice-3 comparison, a full cycle with all audio fields
redirected to RAM reaches the same voice-record bytes and timed-event
positions as the available-channel model. It performs 2,647 `$8200`
DMACON writes and 2,776 zero-mask writes over 22,849 modeled calls,
including the first timed onset of the next cycle. Those are counts in
the stated model, not observed hardware traffic.

## Enable, stop and effect-channel reset do not reconstruct music state

| Entry | Explicit behavior | State not rebuilt by this body |
| --- | --- | --- |
| `$13BE`, `EnableMusicPlayback` | Set enable byte to one and scale word to 15 | Voice records and skip counter |
| `$1368`, `StopAllAudioAndMusic` | Write zero volume and period one to all channels; clear audio interrupt-enable and DMA-channel masks; clear music enable byte | Voice records, skip counter and effect request/ownership words |
| `$13CC`, `ResetAudio3Effects` | Write zero volume and period one for channel 3; clear its DMA/interrupt bits; install `$12CC` at vector `$70` | Music records and effect request/ownership words |

These bodies use memory/immediate operations without modifying general
registers. They do change condition codes. Enabling after a stop resumes
the saved interpreter path; it does not itself reload the period, sample
address, length or DMA enable for a voice frozen in the middle of an event.
Subsequent calls perform whatever writes that saved duration/phase requires.

These contracts describe the preserved instruction bytes. The separate
special-message path at `$1F48` can decrement a longword beginning at
`MusicServiceReturn` (`$1366`), spanning its RTS and the next instruction's
first word. That known code modification is covered by
[exception-transfers.md](exception-transfers.md); this local music model
does not execute the modified return path.

## General-register and return contracts

| Entry/path | Can change | Preserved general registers |
| --- | --- | --- |
| One `StepMusicChannel` call | D0, D2, D3, D4, D7; A1, A3, A4 | D1, D5, D6; A0, A2, A5, A6 |
| `StepAllMusicChannels` | Those scratch registers, plus its explicit A0/A2 and D1.W/D5.W selections | D6, A5, A6 |
| Skipped or disabled `ServiceMusicTick` | No general register | All general registers |
| Bypassed individual voice | No general register | All general registers |

The full four-voice routine finishes with A0 selecting voice 3 and A2
selecting its hardware or dummy register base. Its D1/D5 **low words**
are the final masks; the setup does not clear their incoming upper words.
Other scratch results depend on the final path. There is no consistent
Boolean or single numeric return value and no condition-code preservation.

A1 commonly returns as an envelope cursor, or as the next event position
after a rest. Command zero can leave a temporary event position. A bypassed
final voice can leave A1 from an earlier voice instead. The outer VBlank
register save protects the interrupted foreground, not a calling routine's
intermediate assumptions. The existing FAST-key qualification in
[keyboard-commands.md](keyboard-commands.md) remains applicable.

## Validation and limits

Reproduce the manifest with:

```sh
python3 tools/analyze-music-runtime-contracts.py \
  --image build/reconstructed.bin --source source/ikplus.asm --check
```

The checker verifies the reference length/hash, all 216 decoded instruction
rows in 980 assigned code bytes, 44 selected opcode anchors and 1,071
existing catalog byte records. It leaves the zero-envelope and dispatch
table data outside the code spans. Its arithmetic models cover:

- 1,024 combinations of skip counter, adjustment gate and playback gate;
- 196,608 duration/sample-phase branch combinations;
- 1,572,864 period/step/limit slide cases, including word wrap and equality;
- all 65,536 modulation phase words and all 65,536 countdown words;
- 393,216 envelope-word/scale products.

Representative state fixtures check short/zero durations, attack-to-loop
priority, command-return cursor commitment, held-envelope rescaling,
retained delays on note onset, slide-before-modulation, retained rest
state, bypass and two ownership-handback paths.

Finally, the model reads raw event and descriptor bytes while an independent
timeline is built from R6's ordered pattern views. Four complete catalog
cycles, plus an effect-owned repeat of voice 3, agree on their timed-event
positions. The longest encountered command/timed-event chain within one
call contains seven event words. The model has an explicit 512-word
command-chain guard; the original routine does not.

These checks assume uninterrupted calls, supplied original stream data,
initial voice records and no outside mutation. They do not simulate CPU
cycles, sample fetches, DMA completion, interrupts, a hardware memory map
or a listening session. Matching the model to a catalog is not independent
proof of every interpretation, and equal list durations are not a proof
of a whole-machine replay period. All original arithmetic, descriptor
bytes, cross-record copies and control-flow boundaries are preserved.
