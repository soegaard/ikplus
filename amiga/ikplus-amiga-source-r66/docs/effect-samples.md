# Sampled effects: exact extents and request provenance

R7 identifies the stored bytes and conditional request paths for the **18 accepted effect IDs, `$00..$11`**. Their intervals form one contiguous **81,454-byte bank at `$343CA..$481F8`**, with no stored overlap or gap. The audio programmer supplies **81,444 bytes in total**: its even-word length rule omits two bytes from each of five samples. Those ten bytes contain original nonzero data; they are different from the separate 40 zero bytes after the bank.

The decoded request paths account for **17 accepted IDs**. ID `$0A` has a valid sample interval but no identified request producer in this audit. Numeric labels deliberately retain that uncertainty. The original R7 catalog did not listen to the samples or assign audible
identities. R66 keeps the numeric IDs canonical but adds a separately bounded
perceptual analysis for the six effects used by the ball/shield bonus. See
[ball/shield bonus sound design](ball-shield-sound-design.md) and its
[evidence record](ball-shield-audio-evidence.json).

The machine-readable companion is [effect-samples.json](effect-samples.json). The original interrupt and music handoff is described in [audio-interrupts.md](audio-interrupts.md), and the separate music data structures are in [music-data.md](music-data.md). Addresses below are runtime addresses; file offsets equal address minus `$600`. All interval ends are exclusive.

R12's [effect-runtime-contracts.md](effect-runtime-contracts.md) extends this
catalog with exact latch writes and retention, signed Copper phases,
qualified audio completion and bounded supplied-entry comparisons. The
sample extents and request provenance below remain the R7 data catalog.

## What the player sees and hears

Changed fighter poses can request an effect, and some pose branches also arrange a later request. Shield contact, contact with the player, reflected floor movement and central bomb explosions have additional explicit request sites. A restart path also requests an effect after `StartFightGame` returns.

These associations describe code conditions. Perceptual descriptions in the
R66 ball/shield chapter are a separate evidence class; they do not change the
request provenance here. A request still does not establish whether it wins
arbitration or how many times a listener hears it. Foreground and interrupt requests each use one overwriteable ID/pending latch; only one is promoted at a time. A single shared delay pair is reused by the pose and bonus paths. The Copper/audio handlers then control channel 3, so even a correctly traced request is not equivalent to one independently scheduled playback.

## How the data is represented

Two arrays at `$342CA` and `$3434A` hold **32 big-endian longword offsets each**, relative to `EffectSampleData=$343CA`. The first array supplies starts; the second supplies exclusive ends. These are relative integers, not absolute pointers. Both arrays contain 18 valid entries followed by 14 zeros. The zeros remain visible in the source; IDs `$12..$1F` are rejected by both the request routine and the programmer.

`RequestSoundEffect` first masks `D1.W` with `$001F` at `$159A`, then rejects the masked value if it is at least 18 at `$159E..$15A2`. Thus the accepted IDs are the values **after masking**: an arbitrary raw value with higher bits set can alias an accepted ID. `SoundEffectsEnabled` is checked next. `ProgramAudio3Sample` repeats the mask and bound at `$1630..$1638` before indexing either table.

The sample bytes are payload, with no per-sample header in the selected interval. The new labels use **hexadecimal suffixes**: `EffectSample0A` is ID `$0A`, `EffectSample10` is ID `$10`, and `EffectSample11` is ID `$11`. ID `$00` retains the existing `EffectSampleData` label. `EffectSampleBankEnd` marks the exclusive end at `$481F8`.

### Stored intervals and hardware lengths

| ID | Start offset | End offset | Stored memory interval | Stored bytes | `AUD3LEN` words | Programmed bytes | Omitted tail |
|---|---:|---:|---|---:|---:|---:|---|
| `$00` | `$00000` | `$00F78` | `$343CA..$35342` | 3,960 | 1,980 | 3,960 | — |
| `$01` | `$00F78` | `$020FE` | `$35342..$364C8` | 4,486 | 2,242 | 4,484 | `08 04` |
| `$02` | `$020FE` | `$031D6` | `$364C8..$375A0` | 4,312 | 2,156 | 4,312 | — |
| `$03` | `$031D6` | `$040EE` | `$375A0..$384B8` | 3,864 | 1,932 | 3,864 | — |
| `$04` | `$040EE` | `$050EA` | `$384B8..$394B4` | 4,092 | 2,046 | 4,092 | — |
| `$05` | `$050EA` | `$06306` | `$394B4..$3A6D0` | 4,636 | 2,318 | 4,636 | — |
| `$06` | `$06306` | `$07D9E` | `$3A6D0..$3C168` | 6,808 | 3,404 | 6,808 | — |
| `$07` | `$07D9E` | `$08E06` | `$3C168..$3D1D0` | 4,200 | 2,100 | 4,200 | — |
| `$08` | `$08E06` | `$0A102` | `$3D1D0..$3E4CC` | 4,860 | 2,430 | 4,860 | — |
| `$09` | `$0A102` | `$0ADB2` | `$3E4CC..$3F17C` | 3,248 | 1,624 | 3,248 | — |
| `$0A` | `$0ADB2` | `$0B6AE` | `$3F17C..$3FA78` | 2,300 | 1,150 | 2,300 | — |
| `$0B` | `$0B6AE` | `$0C14C` | `$3FA78..$40516` | 2,718 | 1,358 | 2,716 | `2C 20` |
| `$0C` | `$0C14C` | `$0CB76` | `$40516..$40F40` | 2,602 | 1,300 | 2,600 | `00 04` |
| `$0D` | `$0CB76` | `$0E326` | `$40F40..$426F0` | 6,064 | 3,032 | 6,064 | — |
| `$0E` | `$0E326` | `$0F744` | `$426F0..$43B0E` | 5,150 | 2,574 | 5,148 | `04 04` |
| `$0F` | `$0F744` | `$10ED6` | `$43B0E..$452A0` | 6,034 | 3,016 | 6,032 | `24 1C` |
| `$10` | `$10ED6` | `$1355E` | `$452A0..$47928` | 9,864 | 4,932 | 9,864 | — |
| `$11` | `$1355E` | `$13E2E` | `$47928..$481F8` | 2,256 | 1,128 | 2,256 | — |

For every stored interval, the end equals the next start. The programmed intervals leave five two-byte holes immediately before the next sample. Nothing is copied or removed from the source; the omitted bytes are retained in their original locations. The JSON records both stored and programmed SHA-256 hashes for each sample, so the two interpretations can be checked independently.

The final selected sample ends before `$481F8`. The bytes at `$481F8..$48220` are all zero, and `FighterPoseOffsets` begins at `$48220`. This 40-byte gap is outside every accepted effect interval. Its boundary falls inside a longword formerly printed at `$481F6`; the new end label forces the source to show the correct separation.

### Exact register arithmetic

At `$1654`, the programmer preserves the relative start in `D4`. It then adds `$343CA` and clears bit 0 with a **word-sized** `ANDI` before writing `AUD3LCH/AUD3LCL` at `$1660`. The high word is unchanged by that operation. Every stored start is already even, so none moves.

The length path subtracts the original relative start from the end at `$1670`, applies `LSR.W #1` at `$1672`, then `ANDI.L #$00007FFE` at `$1674`. The exact result is:

```text
start_pointer = (0x343CA + start_offset) & 0xFFFFFFFE
AUD3LEN = (((end_offset - start_offset) & 0xFFFF) >> 1) & 0x7FFE
programmed_bytes = 2 * AUD3LEN
```

It is significant that the shift operates on the low word, followed by a longword mask. All 18 observed extents fit in 16 bits, so for this bank the expression simplifies to rounding the byte count down to a multiple of four. It is not a general full-width division of an arbitrary longword extent.

The programmer writes volume 64 at `$16D8`. It does not store a fixed period alongside each sample: mode 7 retains period 358; mode 5 uses `(420 - 2*BonusSpawnCount + (MasterVBlankTick & 7)) & $FFFF`; other modes use `314 + (first random byte & 63) + (second random byte & 15)`. The last expression has the arithmetic range 314..392, without claiming every value is reached in a particular run. These mode-dependent periods are another reason not to assign a single duration or pitch to a sample entry from its length alone. The controlling instructions are `$1680..$16D2`.

## The 17-pose sound matrix

`SoundTriggerPoseIds` at `$145C` is followed by seven parallel 17-byte arrays. The entire matrix occupies 136 bytes through `$14E4`; two zero bytes align the following `SelectFighterPoseSound` code at `$14E6`.

| Array | Address | Entry interpretation |
|---|---|---|
| `SoundTriggerPoseIds` | `$145C` | Pose ID matched by a bounded search of 17 entries |
| `MovementSoundIds` | `$146D` | Immediate ID for the frame-flag branch |
| `MovementSoundDelays` | `$147E` | Signed delay byte for that branch |
| `MovementDelayedSoundIds` | `$148F` | ID used when that delay is positive |
| `ContactSoundIds` | `$14A0` | Immediate ID when the slot's contact flag is nonzero |
| `ContactSoundDelays` | `$14B1` | Signed delay byte for that branch |
| `ContactDelayedSoundIds` | `$14C2` | ID used when that delay is positive |
| `ReactionSoundIds` | `$14D3` | Immediate ID when the slot's hit class is nonzero |

The following is the exact row mapping. A dash represents the stored byte `$FF`, not zero. IDs and poses are hexadecimal; delay values are decimal eligible service counts.

| Row | Pose | Movement ID | Delay | Later ID | Contact ID | Delay | Later ID | Reaction ID |
|---:|---|---|---:|---|---|---:|---|---|
| 0 | `$1B` | `$05` | — | — | `$01` | 4 | `$01` | — |
| 1 | `$07` | — | 1 | `$08` | — | — | — | — |
| 2 | `$0E` | `$00` | — | — | `$05` | 8 | `$06` | — |
| 3 | `$06` | — | 3 | `$08` | — | — | — | — |
| 4 | `$10` | `$02` | 1 | `$04` | `$01` | 3 | `$01` | — |
| 5 | `$12` | `$01` | — | — | `$05` | — | — | — |
| 6 | `$14` | `$02` | — | — | `$00` | — | — | — |
| 7 | `$15` | — | 3 | `$07` | `$00` | 3 | `$00` | — |
| 8 | `$45` | `$08` | — | — | `$01` | 8 | `$06` | — |
| 9 | `$20` | `$04` | 2 | `$04` | `$09` | 3 | `$02` | — |
| 10 | `$2F` | — | — | — | — | — | — | `$0D` |
| 11 | `$2B` | — | — | — | — | — | — | `$0C` |
| 12 | `$27` | — | — | — | — | — | — | `$0E` |
| 13 | `$43` | `$09` | — | — | `$04` | 4 | `$04` | — |
| 14 | `$3D` | `$09` | — | — | — | — | — | — |
| 15 | `$44` | `$02` | — | — | `$05` | 6 | `$05` | — |
| 16 | `$3A` | — | 4 | `$09` | — | — | — | — |

Ten of these pose IDs are the ten entries in `AttackPoseIds` at `$74B0`: `$0E,$10,$12,$14,$15,$1B,$20,$43,$45,$44`. The three reaction rows are the hit-reaction poses documented in [special-poses.md](special-poses.md). These structural associations do not turn the sample IDs into named punches or cries; the other poses remain numeric here.

### Selection order and overwrites

`DispatchFighterPoseSounds` at `$13F6` returns immediately if effects are disabled. Otherwise it resets the immediate selection to `$FF` and visits fighter slots **2, 1, 0**. For each slot, `$1422..$142C` reads the previous pose, stores the current pose, and skips selection if the pose has not changed. The previous-pose byte is therefore updated even when later flags or table entries produce no sound.

For a matched pose, `SelectFighterPoseSound` chooses exactly one branch:

1. Nonzero `FighterHitThisPass[slot]` selects the contact ID/delay arrays at `$150E..$153C`.
2. Otherwise, nonzero `FighterHitClasses[slot]` selects the reaction ID at `$1542..$1556`.
3. Otherwise, the movement arrays are eligible only if `(PoseSoundFrameFlags & $4D) != 0` at `$155C..$1564`. **Any** selected bit is enough; this is not an equality test or a requirement that all bits be set.

The immediate ID is tested for negativity only at `$158E`. A negative entry leaves the previous selected ID intact. A positive signed delay is written earlier, so rows `$07,$06,$15,$3A` can schedule a movement delay without an immediate movement effect. A nonpositive delay leaves an existing pending delay untouched.

Consequently, the last eligible nonnegative immediate ID wins the request at `$1454`, while the last eligible positive delay independently wins the shared delay pair. The two choices can belong to different fighters. These are neither per-fighter audio channels nor a list of effects waiting to play.

Four decoded foreground call sites invoke the pose dispatcher: `$1E8C` in the fighting frame after contact checks; `$5C74` in pause mode when `PausePoseSoundsEnabled` is nonzero; `$5ECE` in post-round recovery when `RoundRecoverySoundSuppressed` is zero; and `$C87E` in the bomb bonus frame. The ordinary ball bonus recovery has its own delayed helper described below. A pose-table row alone does not establish that every mode containing that pose calls this dispatcher.

## All nine decoded effect-request calls

| Call address | Fixed ID or source | Demonstrated condition |
|---|---|---|
| `$00B08` | `$0F` | `RestartGame` has returned from `StartFightGame`; immediate selection is at `$B04`. |
| `$01160` | `DelayedSoundId` | The shared nonzero countdown has just decremented to zero. |
| `$01454` | `SelectedPoseSoundId` | The pose traversal left a nonnegative immediate selection. |
| `$0BB10` | `$0F`, or `$0B` for graphic kind 7 | An active ball slot below 4 has flag bit 1 clear and a nonzero shield-overlap byte. |
| `$0BB80` | `$03` | The ball body-overlap path runs with `BonusPlayerHit` already nonzero. |
| `$0BBA4` | `$11` | The ball body-overlap path finds `BonusPlayerHit` zero and sets it to one. |
| `$0BD8C` | `$03` | Shared object physics reflects at the object's floor with nonzero vertical velocity and both sound cooldowns zero. |
| `$0CD88` | `$10` | The old central-explosion cursor is zero, after adjusted X passes clipping. |
| `$0CECC` | `$11` | A previously drawn fragment overlaps the body mask while the player is not already hit; this path also stores a delayed `$11`. |

### Ball contact conditions

`DispatchBonusBall` requires game mode 5 and `BallBonusEnabled`. Its contact
branches handle active object slots 0..3 with object flag bit 1 clear; slot 4
goes directly to the shared physics path.

`CheckBonusCollisions` distinguishes the two masks: the return in `D0` sets the per-object body-overlap bytes at `$6A7`, while `D1` sets the shield-overlap bytes at `$6B1` (`$C3C0..$C3E0`). `DispatchBonusBall` checks the shield result first. Graphic kind 7 changes its requested ID from `$0F` to `$0B` at `$BB02..$BB0C`.

That shield request does **not** wait for a sound cooldown to reach zero. It sets `BonusDeflectionSoundCooldown` to 30 afterward. The body paths choose `$03` for an additional contact after the hit state was already set, and `$11` for the first contact; the latter sets both cooldowns to 50. These are conditional request associations, not audible names for the samples.

### Floor contacts are shared by both bonus modes

`AdvanceBallFixedPoint` is a maintained name for a shared routine. Its floor-reflection branch requests `$03` at `$BD8C`; it is called by the ball dispatcher at `$BC2E`, four bomb fuse states at `$CB46,$CC4C,$CC8A,$CCD8`, and moving fragments at `$CDF2`.

The request is reached after comparing Y with the object's floor and negating vertical velocity. The integer and fractional velocity bytes must not both be zero. Both `BonusDeflectionSoundCooldown` and `BonusImpactSoundCooldown` must be zero; the routine sets the latter to 10 before requesting the effect. Other gates in the object handlers still determine whether the shared physics routine is reached.

### Central explosion and fragment contact

`DrawBombExplosion` requests `$10` only when the old pose cursor is zero and `bombX-8`, calculated with the original byte subtraction, falls in the accepted interval `[16,152)`. The request precedes incrementing the cursor at `$CD8C`. This concerns the central explosion painter, which is separate from the moving fragment handlers.

`RestoreBombFragmentAndCheckPlayer` first requires a saved previous framebuffer address. Its restoration/contact helper returns body-mask overlap in `D3`. With a nonzero overlap and `BonusPlayerHit` still zero, it sets delayed ID `$11`, writes count 3, and requests `$11` immediately at `$CECC`. This establishes two requested opportunities for the same ID, subject to the shared latches and later overwrites; it does not prove two audible playbacks.

## The delayed request is one mutable pair

`DelayedSoundTicks` is the byte at `$86E`; `DelayedSoundId` is the adjacent byte at `$86F`. Both are zero in the stored reference image. Four decoded direct writers assign the ID:

| ID write | Count write | Producer | Assignment order |
|---|---|---|---|
| `$1536` | `$152E` | Positive contact delay and matching delayed-ID table entry | Count, then ID |
| `$1588` | `$1580` | Positive movement delay and matching delayed-ID table entry | Count, then ID |
| `$BA82` | `$BA86` | Bonus recovery pose `$2E` → ID `$0D`; pose `$2A` → ID `$0E`; count 3 | ID, then count |
| `$CEC2` | `$CEC6` | First fragment/body contact; ID `$11`, count 3 | ID, then count |

The fields are separate byte stores. The static associations above describe the writer order; they do not assume an atomic pair or simulate interrupt interleavings.

`QueueBonusReactionSound` at `$BA5A` is called from ball recovery at `$B890` and bomb recovery at `$C73E`. It examines the selected fighter's **current pose** and has no pose-change comparison. A qualifying repeated call reloads count 3; it can therefore postpone the expiry as well as replace another producer's delayed request.

The countdown is serviced at `$114A..$1160`. Screen suppression, restart redirection, the title-mode branch and a frozen foreground all bypass this block earlier in VBlank. Counts therefore measure **eligible services**, not an unconditional number of VBlanks or a guaranteed elapsed duration. The two bonus sound cooldowns are decremented immediately before it and share these preceding gates.

When the countdown reaches zero, the routine reads the retained ID and calls `RequestSoundEffect`; it does not clear the ID. This request goes to the interrupt latch because `InVBlankService` is set. Promotion already happened at `$FC2`, so it must wait for a subsequent promotion, and later bonus-object requests in the same VBlank can overwrite that interrupt latch. Foreground pending requests have priority at promotion.

The retained value has a further consumer: `$5E9E` compares `DelayedSoundId` with `$06` when setting up post-round recovery. A match sets `RoundRecoverySoundSuppressed`, bypassing the pose dispatcher in that recovery loop. There is **no countdown check** at this comparison, so a retained ID whose delay has already expired still matches. The table producers of delayed `$06` are the contact rows for poses `$0E` and `$45`, both with count 8.

## ID coverage and remaining uncertainty

IDs `$00,$01,$02,$04,$05,$06,$07,$08,$09,$0C,$0D,$0E` have pose-table associations. `$0D/$0E` also have the explicit bonus-recovery assignments. Direct fixed-ID requests cover `$03,$0B,$0F,$10,$11`. Their union contains 17 IDs and leaves `$0A` unaccounted for.

That is an inventory of the current decoded paths, not a proof that all possible execution, modified state or undiscovered code can never request `$0A`. The accepted entry is retained and named; no sample is deleted or called unused merely because its producer is not identified.

`ResidualGenerateSampleMixedValue` also reads bytes using `EffectSampleData` as its base at `$2EB8..$2EC2`. Those reads do not program the audio hardware or produce an effect ID. The residual-code guide does not establish a normal caller, so this is kept separate from playback provenance.

## Reproduction and verification

The analysis pins the 362,496-byte image at origin `$600` to SHA-256:

```text
009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d
```

The input used here is the locally rebuilt R2 reference whose bytes match that recorded unpacked retail hash. This is not a new disk extraction. From the project root:

```sh
python tools/analyze-effect-samples.py /path/to/reference-r2.bin --source source/ikplus.asm
python tools/analyze-effect-samples.py /path/to/reference-r2.bin --source source/ikplus.asm --check
python tools/format-effect-tables.py source/ikplus.asm --original /path/to/reference-r2.bin
```

The analyzer verifies the image hash, exact opcode evidence, all 64 offset slots, the 136 pose-table bytes, both padding regions, stored continuity, programmed lengths, omitted tails, and per-sample hashes. Its optional source check corroborates all nine decoded calls and all four direct delayed-ID writes. A raw scan of both literal `JSR RequestSoundEffect` encodings finds exactly those nine sites; the scan is corroboration, not a method for classifying arbitrary bytes as code.

The formatter displays each relative longword offset and each parallel pose byte on its own row, with address/index comments. It checks the ten arrays against a pinned aggregate hash and, when supplied, the original image; it reparses every emitted table and verifies that the label sequence is unchanged before writing once. Unexpected bytes, expressions, internal labels or boundaries cause failure before a source write. A repeated successful formatting pass is byte-for-byte idempotent.

Targeted checks passed on an isolated IRA listing: all 19 new labels resolved
to their declared addresses, all 392 formatted table bytes matched the
reference, and a second formatting pass produced identical output. An extra
byte in the final table and an unsupported expression both caused failure
without changing the input file. A modified manifest was also rejected.
Every new inline comment was checked against an existing instruction start.

**This contribution adds no `CODE` range and recovers zero instruction bytes.** The formatter presents **392 existing DATA bytes**: 256 offset bytes plus 136 pose-array bytes. The 19 new labels identify 17 further sample starts, the bank end, and the two-byte pose-table alignment boundary. Whole-image byte identity and the maintained-label address gate remain the integration checks for the combined R7 source.
