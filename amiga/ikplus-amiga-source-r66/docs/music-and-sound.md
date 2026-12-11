# Music and sampled sound

IK+ has two related audio systems:

1. **Sampled sound effects** use numeric effect IDs and temporarily own
   hardware audio channel 3.
2. **Background music** advances four software voice records and normally
   writes them to hardware channels 0 through 3.

The two systems share channel 3, but they do not share one event format or one
queue. This chapter follows the state and call order used by the program.

## 1. Audio work begins in VBlank

`GameVBlankInterrupt` performs the early audio work in this order:

```text
promote one pending effect
        ↓
step the music service
        ↓
continue display and input work
```

This order matters. A delayed or pose-selected sound requested later in the
same VBlank cannot be promoted by the promotion call that has already run. It
waits for a later eligible VBlank.

The music service has its own gate. When `TimingAdjustment` is nonzero, it
increments `MusicSkipTickCounter`. A signed result of 6 or more clears the
counter and skips that service call. Otherwise the service tests
`MusicPlaybackEnabled`; only a nonzero value steps the four voices.

These counters measure eligible service calls. They are not a direct count of
seconds or guaranteed audio samples.

## 2. Effect requests are single-entry latches

`RequestSoundEffect` receives an effect ID in `D1.W`.

- It keeps the low five bits.
- IDs 18 through 31 are rejected.
- `SoundEffectsEnabled` must be nonzero.
- Foreground code writes one ID/pending pair.
- VBlank code writes a separate ID/pending pair.

Each pair is one mutable slot, not a FIFO queue. A later request to the same
side replaces the earlier ID before it is promoted. Rejected input does not
clear a request that was already pending.

At the start of a later VBlank, `PromotePendingSoundEffect` chooses at most one
request. The foreground latch has priority. If it is empty, the VBlank latch
is tried. Promotion copies the ID to active state, marks channel 3 as owned by
the effect system, and clears the AUD3 interrupt and DMA bits before the
Copper-timed handoff.

## 3. The Copper stages start and consume an effect

Both display Copper lists request the game Copper interrupt three times.
`CopperAudioPhase` selects the stage:

| Signed phase | Action |
| --- | --- |
| 0 or negative | Silence AUD3 and clear its interrupt/DMA bits |
| 1 | Store completion count 2 and program the active sample |
| Greater than 1 | Optionally program again, then consume active ID/request |

Every path increments the phase word. Clearing the active request does not by
itself return channel 3 to the music system. That happens in the AUD3
completion interrupt.

`ProgramAudio3Sample` accepts IDs 0 through 17. Two offset tables select the
stored start and end of each PCM sample. The code converts the byte extent to
the even word count written to `AUD3LEN`, chooses a period, writes volume 64,
and enables the AUD3 interrupt and DMA.

The period rule depends on game mode:

- mode 7 uses a fixed period;
- mode 5 uses bonus-object count and the VBlank tick;
- other modes consume two values from the retail random service.

The numeric ID is kept because the source does not establish an audible name
for every sample.

## 4. The AUD3 interrupt releases channel 3

`Audio3SampleInterrupt` tests the AUD3 request bit, acknowledges it, performs
the original fixed reads, and decrements `Audio3InterruptCountdown`.

Only an incoming value of 2 becomes 1 and keeps the effect active. Every other
result takes the stop path. The stop path clears AUD3 DMA and interrupt enable,
installs a safe one-word sample, and clears `Audio3EffectActive`.

It does not rebuild the music voice. When the music service next owns channel
3, it simply selects the real AUD3 registers again. There is no copy from the
dummy register block and no automatic sample restart.

## 5. Delayed and pose-selected effects

`DelayedSoundTicks` and `DelayedSoundId` are one shared pair. A positive delay
replaces both values. On each eligible active-service VBlank, the count is
decremented. When it becomes zero, the retained ID is requested. The ID is not
cleared afterward.

Fighter sounds are selected only when a fighter's visible pose changes.
`DispatchFighterPoseSounds` visits slots 2, 1 and 0. Seventeen pose IDs index
parallel tables for:

- movement immediate ID, delay and delayed ID;
- contact immediate ID, delay and delayed ID;
- reaction immediate ID.

The current fighter state chooses the table group:

1. `FighterHitThisPass` selects contact data;
2. otherwise a nonzero `FighterHitClasses` value selects reaction data;
3. otherwise any frame bit in mask `$4D` selects movement data.

The mask contains drawing priority, reversible, hold and threat bits. It is a
sound-selection gate, not a contact test.

All fighters share one immediate ID and one delayed pair. Because slots are
visited 2, 1 and 0, the last nonnegative immediate ID wins. A delayed pair can
come from a different fighter than that final immediate ID.

## 6. Four music voices

`StepAllMusicChannels` services four voice records:

| Voice | State base | Normal hardware |
| ---: | --- | --- |
| 0 | `$D5D4` | AUD0 |
| 1 | `$D612` | AUD1 |
| 2 | `$D650` | AUD2 |
| 3 | `$D68E` | AUD3 |

Each record is 62 bytes (`$3E`), not 64 bytes. `A0` points to the record;
`A2` points to the channel registers. `D1.W` carries the DMA-enable command and
`D5.W` the matching clear mask.

When `Audio3EffectActive` is nonzero, voice 3 still advances, but its sample
address, length, period and volume writes go to dummy RAM at `$FAF4`. Its DMA
commands omit the AUD3 channel bit. This keeps the music sequence moving while
the sampled effect owns the hardware channel.

## 7. One voice service

`StepMusicChannel` first tests the record's bypass word. A nonzero value
returns without advancing that voice or writing audio. All four stored bypass
words are zero, and no writer for them is identified in the decoded player.

The remaining-duration word then chooses the path:

| Duration | Path |
| ---: | --- |
| 0 | Decode the next note, rest or command |
| 1 | Finish the current note before testing sample phase |
| More than 1 and phase 3 | Switch from attack data to loop data |
| Otherwise | Continue the note |

Continuing and finishing paths update period slide, pitch modulation and volume
envelope in that order. New note/rest events store encoded duration minus one.
Their duration unit is one eligible service of that voice.

## 8. Period slide, modulation and envelope

The slide and modulation systems both update the voice's current period.

### Period slide

- mode 0 disables the slide;
- mode 1 adds the step;
- other nonzero modes subtract the step;
- the result uses 16-bit word arithmetic;
- an unsigned limit test can clamp the value and clear the mode.

The equality behavior differs between add and subtract because of the exact
branch conditions. The source comments keep that distinction at the
instructions.

### Pitch modulation

Phase 0 disables modulation. A nonzero countdown only decrements. At zero, the
countdown reloads and the period changes:

- phases 1 and 2 subtract the configured step;
- phases 3 and 4 add the configured step;
- phase 5 wraps to phase 1.

### Volume envelope

The envelope is a stream of words. `$00FF` holds the previous value without
advancing the cursor. Other words are consumed. The selected value is
multiplied by `MusicVolumeScale`, shifted and masked before being written to
the channel volume register.

## 9. Notes, rests and commands

A pattern word greater than 100 is a hardware period followed by a duration.
A word at or below 100 is treated directly as a byte offset into the music
command pointer table.

The valid offsets are:

```text
$00 $04 $08 $0C $10 $14 $18 $1C $20 $24 $28
```

They are byte offsets, not command numbers. The decoder does not check
four-byte alignment or the actual 44-byte table size.

The handlers can:

- return;
- select an instrument descriptor;
- advance to the next pattern;
- select an envelope;
- set or clear period slide;
- set or clear pitch modulation;
- create a rest;
- clear or set CIAA port bit 1.

Most setup commands continue decoding in the same service until a note or rest
provides a duration.

A zero pattern pointer is a list terminator. It reloads the voice's saved
pattern-list start; it is not command word `$0000`. The adjacent longword-one
trailer is not dereferenced by this restart path.

## 10. Instrument data and the two unresolved words

An instrument descriptor either writes a direct sample address/length to the
channel or fills attack and loop fields in the voice record. The nonzero-mode
copy uses longword operations that cross the logical field boundaries; the
stored bytes are still the documented attack length, loop address and loop
length.

The last two words of each voice record are deliberately named only by their
positions:

- `MusicVoiceUnresolved58` at `+$3A`;
- `MusicVoiceUnresolved60` at `+$3C`.

Command `$14` writes both words. No decoded instruction reads either one.
Note and rest onset also copy word `+62` into word `+60`. Since the record size
is 62 bytes, this reads the next voice's bypass word; for voice 3 it reads the
first word of the zero bootstrap sentinel at `$D6CC`.

All those source words are zero in the stored image. The copy is real, but the
current code does not establish an audible purpose. The source therefore keeps
the fields unresolved instead of assigning an instrument or inter-voice role.

## 11. Perceptual interpretation in the ball bonus

R66 adds a separate human/audio reading of the six effects used by the
ball/shield bonus. Numeric IDs remain canonical; terms such as *metallic clang*,
*comic bonk*, *body thwack* and *groan* are marked as perceptual
interpretations, not recovered author labels.

That chapter also shows how the code constructs one failure performance from
separate stages: immediate `$11`, directional recoil, then delayed `$0D` or
`$0E`. It explains the silence of shield movement and the first falling-shield
landing, the global pitch rise during the round, and the temporary removal of
music voice 3 while AUD3 is occupied. See
[ball/shield bonus sound design](ball-shield-sound-design.md).

The WAV listener remains a separate evidence package. Its identity and limits
are recorded in
[ball-shield-audio-evidence.json](ball-shield-audio-evidence.json); no audio
file is bundled in this source/reference edition.

## 12. What the source does not claim

- Numeric effect IDs remain canonical. R66 gives six ball-bonus effects
  explicitly marked perceptual descriptions, not recovered sample names.
- Numeric music periods are not assigned note names.
- Instrument descriptors are not given guessed instrument names.
- Service counts are not converted to measured wall-clock durations.
- A table row is not proof that every gameplay mode reaches it.
- The unresolved `+58/+60` words are not called unused globally; they have no
  identified reader in the decoded player.

For exact data extents and the earlier derivations, see
[music state and data](music-data.md),
[music runtime contracts](music-runtime-contracts.md),
[sampled effect data](effect-samples.md), and
[effect runtime contracts](effect-runtime-contracts.md).
