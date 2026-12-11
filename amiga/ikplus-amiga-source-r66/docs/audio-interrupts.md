# Interrupts, sound effects and music

R18's [audio-operand guide](effect-operands.md) links the selected control
commands to standard Amiga bit names and explains their set/clear selectors.
The instruction and hardware-effect qualifications below remain in force.

R3 identifies the interrupt dispatch chain, the sampled-effect handoff and
the four-voice music interpreter. The names describe what the preserved
opcodes do. Sample names, musical authorship and a hardware listening test
are outside this pass. Addresses below are runtime addresses; subtract
`$0600` to locate the same bytes in the unpacked image.

The maintained annotations are in
[audio-interrupts.cnf](../disassembly/annotations/audio-interrupts.cnf).
The complete instructions appear in [ikplus.asm](../source/ikplus.asm).
R6's [music-data.md](music-data.md) adds the extracted music-data catalog
and the detailed audit of the initial voice records and their shared fields.
R7's [effect-samples.md](effect-samples.md) and its JSON catalog add exact
sample extents, programmed lengths, the complete pose matrix, and the
conditional request provenance for 17 of the 18 accepted effect IDs.
R9's [music-runtime-contracts.md](music-runtime-contracts.md) adds the exact
service and duration ordering, pitch/envelope arithmetic, DMA write words,
ownership handback and register contracts. Its bounded models check stored
data and CPU-side transitions; they do not observe live audio hardware.
R12's [effect-runtime-contracts.md](effect-runtime-contracts.md) adds exact
request/promotion writes, signed Copper phases, qualified audio completion,
retained reset state and bounded comparisons of supplied CPU-entry orders.

## Interrupt entry points

`InstallGameInterruptVectors` at `$1936` clears interrupt enables and
requests, then writes these CPU vectors:

| CPU level | Vector address | Handler | Role |
| --- | --- | --- | --- |
| 1 | `$64` | `$19B8` | Acknowledge pending requests and return |
| 2 | `$68` | `$19B8` | Same shared handler |
| 3 | `$6C` | `$1984` | Choose Copper or VBlank handling |
| 4 | `$70` | `$12CC` | Audio-channel-3 completion |
| 5 | `$74` | `$19B8` | Shared acknowledge handler |
| 6 | `$78` | `$19B8` | Shared acknowledge handler |
| 7 | `$7C` | `$19B8` | Shared acknowledge handler |

`DispatchLevel3Interrupt` first saves `INTREQR` and `INTENAR` into words at
`$1980` and `$1982`. It tests Copper request bit 4 before VBlank bit 5 and
branches directly into the selected handler. There is no intervening
`JSR`, so the destination finishes the original interrupt with `RTE`.
Both main handlers preserve `D0–D7/A0–A6`. The audio handler saves
`D0–D2`; its body uses D0 and D1. These facts are visible at `$1984..$19C4`,
`$0F8E..$0F9E`, `$1228..$1238` and `$12CC..$133C`.

The source retains unusual `ANDI.W` operations on the read-address
`INTREQR`. These are original instructions, not mistakes introduced by
symbol substitution. The reconstruction does not replace them with a
different instruction sequence.

`EnableGameDisplayAndInterrupts` at `$19C4` silences/stops audio-3 hardware,
reinstalls its level-4 vector, resets selected display timing fields, sets
the display pointer to `$78000`, waits for raster lines 2 through 10,
prepares the display registers and writes `DMACON`
`$8380` and `INTENA` `$C030`. The latter enables the master, Copper and
VBlank interrupt bits. It then sets `SR` to `$2000` and returns.
`DisableGameDmaAndInterrupts` at `$1A2C` performs the broad shutdown.
The called `ResetAudio3Effects` helper at `$13CC` clears no effect request,
phase, completion countdown, owner or delayed field. The separate session
clear at `$77C6` includes owner and pose/delay bytes in `$650..$98B`, while
retaining the completion word at `$12CA` and all words at `$15D8..$15E5`.

## Why an effect is not started directly by its caller

The ordinary gameplay caller supplies a sound ID in `D1.W` to
`RequestSoundEffect` (`$159A`). The routine masks the value to five bits,
rejects IDs 18 through 31 and checks `SoundEffectsEnabled` at `$611`.
It writes one of two single-entry request latches:

| State | Address | Meaning |
| --- | --- | --- |
| `InVBlankService` | `$616` | Selects the interrupt-side latch while VBlank services run |
| `MainSoundRequestPending` | `$15DA` | A foreground request is present |
| `MainSoundRequestId` | `$15DE` | Foreground request ID |
| `InterruptSoundRequestPending` | `$15E4` | A VBlank-side request is present |
| `InterruptSoundRequestId` | `$15E2` | VBlank-side request ID |
| `ActiveSoundRequest` | `$15DC` | A promoted request awaits Copper processing |
| `ActiveSoundId` | `$15E0` | ID selected for sample programming |
| `Audio3EffectActive` | `$94E` | Music must yield channel 3 |

These are overwriteable latches, not FIFO queues. A second request to the
same latch replaces the first. `PromotePendingSoundEffect` at `$15E6`
prefers the foreground latch; it checks the VBlank-side latch only when
no foreground request is pending. A selected request sets `$94E` to
`$FFFF`, clears its interrupt enable, then clears channel-3 DMA. Promotion
unconditionally overwrites `ActiveSoundRequest` with the pending word
being tested, including zero; nonzero values are copied verbatim. With
neither latch pending, active pending becomes zero while active ID and
owner remain. Both source ID words and the unselected latch are retained.
Promotion does not reset phase, completion countdown or delayed state.
The rest of the VBlank service then continues. A delayed sound requested later in the
same VBlank must wait for a subsequent promotion. These ordering facts
follow from calls at `$0FC2`, `$0FC8` and `$1160`.

### The Copper stages

VBlank clears `CopperAudioPhase` at `$15D8`. Each of the two display
Copper lists contains three writes requesting Copper interrupts. The
short list at `$0E74` places them after scanline waits `$43`, `$57` and
`$6B`; its request writes are at `$0EA4`, `$0EAC` and `$0EB4`. The other
list's corresponding request writes are at `$0C9C`, `$0D00` and `$0D38`.

`GameCopperInterrupt` (`$1228`) acknowledges the Copper source, enables
CPU interrupts with `SR=$2000`, saves the general registers and examines
the phase counter:

| Phase word | With a promoted request |
| --- | --- |
| `$0000` or `$8000..$FFFF` | Write volume zero, period one, interrupt clear `$0400`, then DMA clear `$0008` |
| `$0001` | Set `Audio3InterruptCountdown` to 2 and call `ProgramAudio3Sample` |
| `$0002..$7FFF` | Program again unless countdown equals 1, then clear active ID before active pending |

The comparison at `$1238` is word-sized and BGT is signed. The ordinary
0,1,2 sequence uses these three stages; high-bit phase words enter the first
stage. Every path increments the word modulo 65536, restores registers and
returns with `RTE`. The later signed-phase branch conditionally programs
again and never clears owner. Countdown one skips programming; it implies
a preceding qualifying audio entry only with the additional history that
phase one stored two and the countdown was otherwise unchanged.

`Audio3SampleInterrupt` (`$12CC`) saves D0–D2 and performs the original
`ANDI.W #$0400,INTREQR`. If the supplied read has AUD3 clear, it skips the
framebuffer reads, decrement and stop sequence, but still writes the common
final acknowledge. With AUD3 set it acknowledges, performs thirteen
longword reads from fixed `$78000`, then decrements the countdown word
modulo 65536. Only incoming 2 produces result 1 and avoids stopping.
Otherwise the order is DMA clear, interrupt clear, period 1, longword
pointer `$12C6`, length 1, then owner `$94E` clear. It does not write volume
or clear request latches, active ID, phase or the delayed pair. The final
audio acknowledge is common to every path. `Audio3StopSample` is named
for this use; the bytes remain `$80,$80,$80,$80`. No physical consequence
of the write to read-only `INTREQR`, audible identity or elapsed duration
is inferred; R12 documents the supplied-read model's precise scope.

## Samples and pitch

`ProgramAudio3Sample` at `$162C` indexes two 32-entry longword tables.
Only their first 18 entries are accepted by both request and programming paths; the
remaining 14 entries are zero-filled.

| Table | Address | Interpretation |
| --- | --- | --- |
| `EffectSampleStartOffsets` | `$342CA` | Relative byte offset of each sample's beginning |
| `EffectSampleEndOffsets` | `$3434A` | Relative byte offset of each sample's end |
| `EffectSampleData` | `$343CA` | Base added to the selected start offset |

The address sent to `AUD3LCH` has its low bit cleared; all 18 stored starts
are already even, so none moves. The length is computed from `end-start`
with **`LSR.W #1` followed by `ANDI.L #$7FFE`** before the low word is
written to `AUD3LEN`. The exact count is
`(((end-start) & $FFFF) >> 1) & $7FFE`. Every observed extent fits in
16 bits, so these byte lengths round down to multiples of four.
The volume is always set to 64 in this routine (`$16D8`).

The stored intervals are adjacent, with no gap or overlap, and occupy
81,454 bytes at `$343CA..$481F8` (exclusive end). The hardware is programmed
with 81,444 bytes in total. Five IDs each omit two original tail bytes:

| ID | Omitted tail bytes |
| --- | --- |
| `$01` | `08 04` |
| `$0B` | `2C 20` |
| `$0C` | `00 04` |
| `$0E` | `04 04` |
| `$0F` | `24 1C` |

These tails contain nonzero data, not zero padding. The separate 40-byte
region `$481F8..$48220` is zero-filled and lies outside every selected
sample; `FighterPoseOffsets` begins at `$48220`. The new numeric labels
use hexadecimal IDs and preserve every stored byte. ID `$0A` is accepted
and has a valid interval, but no request producer is identified in the
current decoded catalog. This does not prove total runtime unreachability.

The programmed audio period follows three paths:

| Game mode | Period expression | Evidence |
| --- | --- | --- |
| 7, bomb bonus | `$0166` = 358 | `$1680..$168A` |
| 5, ball bonus | `($01A4 - 2*BonusSpawnCount + (MasterVBlankTick & 7)) & $FFFF` | `$168E..$16B0` |
| Other modes | `$013A + (random1 & 63) + (random2 & 15)` | `$16B4..$16D0` |

The ordinary expression has the arithmetic range 314 through 392; this
does not establish that each value occurs in a particular run. The period
is selected by mode/state rather than stored as a per-sample property.

### Sounds selected by fighter poses

`DispatchFighterPoseSounds` (`$13F6`, already named in R2) examines slots
2, 1 and 0. Changed poses are passed to `SelectFighterPoseSound`
(`$14E6`). It searches 17 pose IDs at `$145C`, then selects among parallel
17-byte tables:

| Table | Address | Used when |
| --- | --- | --- |
| `MovementSoundIds` | `$146D` | No contact/reaction selection and `(frame flags & $4D) != 0` |
| `MovementSoundDelays` | `$147E` | Delay for a follow-up movement effect |
| `MovementDelayedSoundIds` | `$148F` | That follow-up effect's ID |
| `ContactSoundIds` | `$14A0` | `FighterHitThisPass[slot]` is nonzero |
| `ContactSoundDelays` | `$14B1` | Delay for a follow-up contact effect |
| `ContactDelayedSoundIds` | `$14C2` | That follow-up effect's ID |
| `ReactionSoundIds` | `$14D3` | No new contact and `FighterHitClasses[slot]` is nonzero |

Any selected frame bit is enough; the movement test does not require all
bits in `$4D`. Negative sound bytes do not replace the selected ID.
Positive signed delay bytes replace the shared
`DelayedSoundTicks`/`DelayedSoundId` at `$86E/$86F`; zero and negative
delays leave that pair alone. Delay assignment precedes the immediate-ID
test, so a row can schedule a delayed effect with no immediate selection.
The last qualifying immediate choice and last positive delay in the
2,1,0 traversal win independently and can originate from different fighters.
Only a nonnegative final immediate ID is requested at `$1454`.

### Delayed requests and other gameplay producers

The delay pair has four direct ID writers. The contact and movement
table paths write the count first (`$152E/$1580`), then the ID
(`$1536/$1588`). Bonus recovery writes the ID first at `$BA82`, then
count 3 at `$BA86`: current pose `$2E` selects `$0D`, and pose `$2A`
selects `$0E`. This helper has no pose-change test; repeated qualifying
calls reload the count. First fragment/body contact similarly writes ID
`$11` at `$CEC2`, count 3 at `$CEC6`, and also requests `$11` immediately
at `$CECC`. These are separate byte stores, not an atomic request pair;
the static catalog does not simulate interrupt interleavings.

The countdown at `$114A..$1160` advances only on eligible services.
Screen suppression, restart redirection, title mode and foreground freeze
bypass that block. Its unit is therefore not an unconditional VBlank or
a guaranteed elapsed duration. Expiry leaves the ID stored, and the
post-round comparison at `$5E9E` can suppress pose sounds on retained ID
`$06` even when its countdown is already zero. Promotion has already run
at `$FC2`; later bonus requests in the same VBlank can overwrite the
newly queued interrupt request.

The complete catalog records nine decoded request calls. In addition to
the pose and delayed dispatchers, fixed-ID sites cover restart (`$0F`),
ball/shield contact (`$0B` or `$0F`), ball/player contact (`$03` or `$11`),
shared ball/bomb/fragment floor reflection (`$03`), the first accepted
central explosion draw (`$10`) and fragment/player contact (`$11`). Their
precise state/cooldown gates are in [effect-samples.md](effect-samples.md).
These are conditional gameplay associations; they neither assign audible
names nor guarantee that a request survives the overwriteable latches.

## The four-voice music interpreter

`ServiceMusicTick` (`$133C`) handles the skip counter **before** testing
`MusicPlaybackEnabled` (`$610`). With `TimingAdjustment` (`$612`) nonzero,
it increments `MusicSkipTickCounter` (`$902`) as a byte and compares the
result with 6 using signed `BLT`. A signed result of 6 or greater resets
the counter and returns; every other result reaches the playback gate.
In the ordinary 0..5 counter cycle, five calls reach that gate and the
sixth is skipped. The counter still advances while music is disabled.
With `TimingAdjustment` zero, the counter is left unchanged. High-bit
counter values take the signed-less-than path, so the ordinary sixth-call
description is not a statement about all possible byte states. The flag's
broader timing meaning remains unresolved; no measured playback rate is
assigned here. These operations are at `$133C..$1366`.

Only a nonzero playback flag calls `StepAllMusicChannels` (`$D284`).
`EnableMusicPlayback` (`$13BE`) sets the enable byte and volume scale 15;
`StopAllAudioAndMusic` (`$1368`) silences all four channels and clears the
enable byte. Neither routine reinitializes the voice records or skip
counter.

The dispatcher visits four explicit state bases and hardware channels:

| Voice | State base | Normal register base |
| --- | --- | --- |
| 0 | `$D5D4` | `$DFF0A0`, audio 0 |
| 1 | `$D612` | `$DFF0B0`, audio 1 |
| 2 | `$D650` | `$DFF0C0`, audio 2 |
| 3 | `$D68E` | `$DFF0D0`, audio 3 |

When an effect owns channel 3, the fourth voice still advances. Its sample
address, length, period and volume writes through A2 go to RAM at `$FAF4`.
Its channel bit is removed from the two DMA words, but the absolute
`DMACON` stores still occur: `$8200` sets the master-enable bit without
altering channel 3's enable, and `$0000` clears no bits. The arbitration
at `$D2DE..$D300` redirects those A2 fields rather than all hardware writes.
The register-bit interpretation and exact write sites are documented in
the [runtime guide](music-runtime-contracts.md#dma-words-and-channel-3-ownership).

After effect ownership clears, the next service selects the real A2 base.
It does not copy the dummy block back, reconstruct the previous sample
position or automatically restart DMA. A continuing phase-1 voice may
write only volume; a phase-3 loop transition writes address/length without
an enable store. The next note supplies its usual enable operation.
These are CPU-side path contracts, not observations of audible recovery.

`StepMusicChannel` (`$D308`) takes `A0` as the state pointer, `A2` as the
register base, `D1.W` as the DMA enable value and `D5.W` as the disable
mask. It uses scratch data/address registers; the outer VBlank handler
provides preservation. A nonzero word at `A0+0` bypasses that voice.
That outer save protects the interrupted foreground, not an intermediate
caller's scratch registers. This matters to the keyboard FAST path, which
calls the service three times and then continues using `A1`; see
[keyboard-commands.md](keyboard-commands.md) for the resulting `A1` contract.

After bypass handling, duration zero decodes events and duration one
finishes the timed event **before** sample phase 3 is considered. Only a
remaining duration greater than one can take the phase-3 loop-programming
path. Finish, loop and ordinary continuation decrement the duration and
then perform pitch/envelope work; a newly decoded note or rest follows its
own onset path. Notes and rests initially store the encoded duration minus
one. The exact branch ordering is at `$D312..$D330`, with finish and loop
tails at `$D4CA..$D4E2` and `$D430..$D448`.

### Mutable voice fields

| Offset from `A0` | Width | Observed role |
| --- | --- | --- |
| `+0` | word | Voice bypass flag |
| `+2` | word | Remaining note/rest duration |
| `+4` | word | Sample handling phase/mode |
| `+6` | word | Current audio period |
| `+8,+10,+12,+14` | words | Period-slide mode, step, limit, delay |
| `+16` | word | Pitch-modulation phase |
| `+18` | long | Current volume-envelope cursor |
| `+22` | long | Current event cursor |
| `+26` | long | Next pattern-pointer cursor |
| `+30` | long | Saved pattern-list restart pointer |
| `+34` | long | Envelope start pointer |
| `+38,+42` | long, word | Attack sample address and length |
| `+44,+48` | long, word | Loop sample address and length |
| `+50,+52` | words | Modulation countdown and reload |
| `+54,+56` | words | Modulation's increasing/decreasing period steps |
| `+58,+60` | words | Additional stored words; no reader demonstrated in the decoded music player |

The four state bases are **62 bytes apart**, but the note/rest paths also
copy `word[A0+62]` into `word[A0+60]` (`$D470`, `$D4AC`). R6 resolves the
source of every such read:

| Voice | `A0+62` address | Source word |
| --- | --- | --- |
| 0 | `$D612` | Voice 1's `+0` bypass word |
| 1 | `$D650` | Voice 2's `+0` bypass word |
| 2 | `$D68E` | Voice 3's `+0` bypass word |
| 3 | `$D6CC` | Zero first word of the shared bootstrap sentinel |

The modulation command's final longword store at `$D5A2` writes both `+58`
and `+60`; the note/rest copy subsequently overwrites `+60`. The decoded
player has **no demonstrated reader of either `+58` or `+60`**, so the copy
does not establish an audible effect or an additional modulation mechanism.
These are four 62-byte records with the explicit adjacent-word reads above.
The [music-data guide](music-data.md) records the bootstrap and field-use
evidence without treating the records as independent 64-byte structures.

The volume-envelope interpreter reads words, holding the previous value
when the next word equals `$00FF`. It multiplies by `MusicVolumeScale`
at `$626`, shifts the low word right four, masks with `$7F`, and writes
the result to `AUDxVOL` (`$D3F0..$D416`). Period slides and alternating
period offsets are separate mechanisms (`$D334..$D3EE`).

### Event words and command offsets

An unsigned event word greater than 100 is an audio period, followed by
a duration word. Values at or below 100 take a jump-table path. Valid
commands in the recovered 11-entry table use the **byte offsets** below:
there is no multiplication by four in the dispatcher (`$D4E2..$D4EE`).

| Command word | Handler | Effect |
| --- | --- | --- |
| `$00` | `$D51A` | Return from this service call |
| `$04` | `$D536` | Select an instrument descriptor |
| `$08` | `$D566` | Select the next pattern; restart the saved list at a zero pointer |
| `$0C` | `$D580` | Set the envelope start pointer |
| `$10` | `$D588` | Load four period-slide parameter words |
| `$14` | `$D594` | Enable/load pitch-modulation parameters |
| `$18` | `$D5AA` | Clear period-slide mode |
| `$1C` | `$D5B2` | Clear pitch-modulation phase |
| `$20` | `$D49A` | Read a rest duration and install a zero-volume envelope |
| `$24` | `$D51E` | Clear CIAA port bit 1 |
| `$28` | `$D52A` | Set CIAA port bit 1 |

The final two commands use the bit named `CIAB_LED` by the requested
Amiga include files. The table does not imply that every value up to
100 is a valid command: misaligned or larger offsets would index
outside the recovered entries, and there is no range correction here.

An instrument descriptor starts with a mode word. Mode zero immediately
loads the hardware sample pointer/length; other modes copy an attack
pointer/length and loop pointer/length into state. A new nonzero-mode note
programs the attack and sets phase 3; a later service programs its loop
only when the remaining duration exceeds one. The attack and loop phases
are implemented at `$D418` and `$D430`; their names do not establish when
the audio hardware consumes the corresponding writes.

## Code/data boundaries and remaining limits

This fragment recovers **1,554 bytes of instructions** from regions
previously emitted as data: 760 bytes in the interrupt/sample-service
areas and 794 bytes in the music player. These deliberately excluded
regions remain data:

| Range | Contents |
| --- | --- |
| `$12C6..$12CA` | Four placeholder sample bytes |
| `$12CA..$12CC` | Audio interrupt countdown word |
| `$15D8..$15E6` | Copper phase and request-state words |
| `$1980..$1984` | Saved interrupt request/enable words |
| `$D4C2..$D4CA` | Zero-envelope values and hold markers |
| `$D4EE..$D51A` | Eleven command-handler longwords |
| `$D5D2` onward | Music state and stream data |

`MusicServiceReturn` at `$1366` is also a writable code address: the
special-message path at `$1F48` decrements a longword beginning there.
The source must preserve both the instruction bytes and that unusual
reference. A symbolic label does not make the location immutable.

The command structure, sample offset tables and pitch expressions are
established by instruction/data inspection. The associations between
numeric effect IDs and recognizable sounds still need listening or
runtime tracing. The final whole-image assembly comparison verifies
that the annotations and recovered code preserve the executable; it
does not independently establish every musical or game-design meaning.
