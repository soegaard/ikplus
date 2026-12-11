# Special pose selectors and hit overlays (R6)

**All 18 drawable poses absent from the 41 normal move streams now have
identified selection paths.** Two belong to the ball-bonus shield
controller, one holds the high-score sign, six animate the scene-message
figure, and nine form the central bomb explosion. Together with the 67
poses used by normal move streams, these account for all **85 drawable
slots** in the original 96-entry pose table.

| Pose IDs | Count | Proven role | Selecting code/data |
| --- | ---: | --- | --- |
| `$18`, `$23` | 2 | Defender body poses selected with the ball-bonus shield state | `SelectShieldPose`, `$C3EC`; seven-byte map at `$C530`; write at `$C4A0` |
| `$3F` | 1 | Fighter holding the “TOP 50 SCORES” sign | `BrowseHighScoreTable`; direct write at `$A374` |
| `$46..$48` | 3 | Default scene-message speaker images | Four-phase cycle at `$8190`, selected by `$8194` |
| `$52..$54` | 3 | Alternate scene-message speaker images | The same cycle plus the `$0C` bias at `$617` |
| `$49..$51` | 9 | Central bomb-explosion images | Ten-byte sequence at `$CCF2`; pose write at `$CD9A` |

The [R5 atlas](fighter-pose-atlas.svg) supplies the numbered pictures.
[special-pose-uses.json](special-pose-uses.json) records every one of these
18 slots, its packet address, selector evidence, shadow-row address and
the complete tables behind these paths. The maintained additions are in
[special-poses.cnf](../disassembly/annotations/special-poses.cnf); the
instructions remain in [ikplus.asm](../source/ikplus.asm). All addresses
here are runtime addresses. Subtract `$0600` for a reference-file offset;
range ends are exclusive unless stated otherwise.

## 1. Keep three index domains separate

The visible pose ID at `FighterPoseIds + slot` selects the packet table at
`$48220`. A normal **move ID** selects a slice of the pose, displacement
and flag streams. A **contact-shape index** selects collision anchors.
Equal numeric values do not make those indices interchangeable.

This matters especially for pose `$23`, which did not appear in the normal
move-stream catalog. The literal `$23` loaded at `$790A` selects contact
shape 35, and the literal at `$995A` selects recovery move 35. Neither
instruction writes pose 35. Its actual selector is the shield-state map
at `$C530`, whose entry is copied to the pose array at `$C4A0`.

The reviewed pose producers include normal forward/reverse stream loads,
round/title/pause resets, shield-state selection, high-score setup, bonus
clearing, and the two temporary drawing substitutions described below.
AI and human move requests ultimately use the ordinary stream loader;
their move IDs are not additional direct pose IDs. The JSON lists the
reviewed producer instructions and their distinct roles.

## 2. The missing `$18` and `$23` frames belong to the shield controller

`ServiceBonusFrame` calls `SelectShieldPose` at `$B948`, then draws the
selected fighter. This controller returns immediately when
`BonusPlayerHit` is nonzero. Otherwise `SequenceFighterSlot` selects the
bonus player's joystick, state byte and drawing fields. Normal bonus
turns use human slots 0 and 1.

The controller masks the sampled joystick with `$0F`, so the fire bit is
excluded from this lookup. `ShieldInputCodes` at `$C4BE` maps those 16
possible nibbles to nine input-column codes:

```text
joystick nibble: 0 1 2 3 4 5 6 7 8 9 A B C D E F
input column:   0 0 0 0 0 6 4 5 0 2 0 1 0 8 7 3
```

The current shield state is stored in the selected byte of
`FighterRequestedMoves`. Here that field indexes a **seven-state shield
controller**, rather than one of the 41 ordinary fighting sequences.
The next-state lookup uses `(9*state + input_column) & 255` in the 63-byte table
at `$C4CE`:

| State | Input 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 0 | 0 | 1 | 1 | 0 | 4 | 3 | 3 | 0 | 1 |
| 1 | 0 | 1 | 2 | 1 | 3 | 3 | 3 | 0 | 2 |
| 2 | 1 | 1 | 2 | 2 | 3 | 3 | 6 | 1 | 2 |
| 3 | 0 | 1 | 2 | 3 | 4 | 5 | 6 | `$80` | `$82` |
| 4 | 0 | 3 | 3 | 4 | 4 | 5 | 5 | 4 | 5 |
| 5 | 3 | 3 | 3 | 5 | 4 | 5 | 6 | 4 | 6 |
| 6 | 3 | 3 | 2 | 6 | 5 | 5 | 6 | 5 | 6 |

`$80` and `$82` are special transition codes. The code at `$C438` resolves
them as `4*(old_facing XOR 1) + (transition_byte AND 3)`. For the valid
facing bits 0 and 1, this produces state 0, 2, 4 or 6. Checking all seven
states, both facing values and all 16 joystick nibbles gives **224
combinations**, all resolving to states 0–6. This is a property of the
stored tables and valid state, not a separate array-bounds check in the
routine.

That valid-state result does not establish the entry conditions for every
call. R8's [ball-bonus contracts](ball-bonus-contracts.md) trace an early
presentation call before the player slot/state initialization, including
the conditional aliases caused by an inherited slot byte `$FF`.

The resulting state selects seven matching rows of drawing data:

| State | Pose | Facing | Fighter coarse X | Shield coarse X | Shield Y integer | Shield view |
| ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 0 | `$18` | 1 | 72 | 88 | 32 | 0 |
| 1 | `$23` | 1 | 72 | 88 | 53 | 0 |
| 2 | `$22` | 1 | 72 | 88 | 74 | 0 |
| 3 | `$3A` | 1 | 72 | 88 | 53 | 1 |
| 4 | `$18` | 0 | 88 | 104 | 32 | 2 |
| 5 | `$23` | 0 | 88 | 104 | 53 | 2 |
| 6 | `$22` | 0 | 88 | 104 | 74 | 2 |

The pose bytes are exactly `$18,$23,$22,$3A,$18,$23,$22`. States 0/4 and
1/5 therefore establish the previously missing `$18` and `$23` as upper
and middle shield-defender body poses. `$22` and `$3A` are shared with
normal animation streams. This classification comes from the controller
and its shield-height table, without assigning an attack name to either
silhouette.

The pose table ends at `$C537`; that following byte is padding. Numeric
printing code begins at `$C538`, documented in
[residual-print.md](residual-print.md). Neither the padding nor those
opcodes constitutes more shield states.

## 3. Six speaker images reuse fighter zero temporarily

`UpdateSceneMessage` calls `DrawMessageSpeaker` at `$7EDC`. The speaker
routine saves fighter 0's pose, facing and X, substitutes a small figure,
calls `DrawFighterSlot0` directly, and restores all three saved fields.
Thus a scene message can display its figure without replacing the active
fighter's persistent animation state.

The four bytes at `$8190` are `$46,$47,$48,$47`. The repeated middle image
is intentional. A bias byte at `$617` selects one of two image sets:

| Bias | Static image | Phase 0 | Phase 1 | Phase 2 | Phase 3 |
| --- | --- | --- | --- | --- | --- |
| `$00` | `$46` | `$46` | `$47` | `$48` | `$47` |
| `$0C` | `$52` | `$52` | `$53` | `$54` | `$53` |

`ResetSessionState` clears the bias at `$18E6`. The keyboard service
compares its translated key code with `$24` at `$68EC` and toggles the
bias between 0 and 12 at `$68F4..$6904`. Those keyboard instructions are
documented by the keyboard pass; this fragment names the shared bias and
its pose-cycle table. The value changes the **pose number**, so the alternate
shirt pixels come from different artwork rather than a palette switch.

The static image is selected first. Animation replaces it only when both
of these conditions hold:

- The **signed byte** comparison of `FrameVBlankCounter` with 10 permits
  the animated path at `$81B8`.
- `MessageSpeakerAnimationFlags[PreviousSceneMessageId]` is nonzero.

The animated phase is `RenderFrameCounter & 3`. That counter advances on
publication entry at `$65C4`, before the raster wait and pointer exchange;
the [timing guide](frame-timing.md) distinguishes those events from VBlank
ticks. The signed comparison also should not be rewritten as a universal
unsigned guard on arbitrary counter bytes.

The flag storage at `$89FE..$8A2E` contains 48 bytes. For normal message
IDs 0–39, animation is enabled for decimal IDs **10–15, 20, 23–31 and
35–37**. All remaining normal IDs use the static speaker image. The JSON
retains all 48 stored flag bytes, including the trailing zeros.

Before drawing, facing is set to zero and the coarse X byte becomes
`4*MessageSpeakerColumn + 20`, with byte storage preserving the original
wrap behavior. The direct painter call at `$81FA` bypasses
`DrawSelectedFighter` and its hit-overlay dispatch. The normal painter's
restoration and shadow behavior still applies. Speaker decoration marks
are a later, separate call at `$8210`, described in
[text-highscores.md](text-highscores.md).

## 4. High-score scenes select fixed poses directly

### The sign holder

`BrowseHighScoreTable` initially assigns empty pose `$57` to all three
fighter slots. It then sets slot 0 to coarse X=18, facing=0 and pose `$3F`
at `$A36E..$A37A`. The atlas identifies the sign as “TOP 50 SCORES”; the
code connects that artwork directly to the high-score browser.

The continuing browser loop calls `UpdateFightersOneAndTwo` at `$7772`.
That entry starts its update cursor at slot 1, preserving slot 0's sign
pose while updating slots 1 and 2. `DrawHighScoreSceneFrame` draws slot 0
through `DrawSelectedFighter` at `$A486`.

The byte at `$82A`, named `HighScoreFighter2OverRows`, chooses the drawing
order of fighter 2 and the score rows. Zero draws fighter 2 before the
rows; nonzero draws it afterward. It affects overlap, not the pose ID.

### Initials entry and its short pose change

The qualifying-player path in `ProcessHighScoreEntry` has another direct
sequence. At `$A244..$A276`, the last-ranked fighter slot receives facing
zero, coarse X=20 and pose `$30`; the other two ranked slots receive empty
pose `$57`. After initials have been entered, the selected figure changes
to `$31`, requests a wait of 40 ticks, returns to `$30`, and requests a wait
of 100 ticks. These direct writes are at `$A260`, `$A29A` and `$A2B8`.

Poses `$30` and `$31` already occur in the normal move streams. Their use
here demonstrates why a pose can have more than one scene role. A pose ID
alone is insufficient to infer which move is active or how long a scene
will keep the picture visible.

## 5. Nine explosion poses borrow fighter two

The central bomb explosion uses `BombExplosionPoseIds` at `$CCF2`:

```text
49 4A 4B 4C 4D 4E 4F 50 51 FF
```

`DrawActiveBombExplosions` checks only bomb slots 0 and 1, requiring an
active flag and bomb state 5. It calls `DrawBombExplosion` with the bomb
slot in `D1.W`. The spawn path clears that bomb's explosion cursor at
`$CA7A`, establishing the beginning of the sequence.

The draw routine saves fighter 2's pose, X, facing and the fighter-mask
capture flag. It disables mask capture, sets facing to zero and computes
the temporary coarse X as `(bomb_x - 8) & $FF`. Values below 16 or at least
152 terminate the parent effect. At an accepted position, the old cursor
selects a pose, the stored cursor increments, and the pose is painted using
`DrawFighterSlot2` at `$CDBC`. Cursor zero also requests sound ID `$10`.

The normal drawing indices are **0–8**. At index 9, `$FF` is written
transiently to the borrowed pose byte, then detected as negative before
the painter runs. The routine clears the explosion cursor, parent active
flag and parent state, and restores the saved fighter state. Every exit
uses that restoration tail.

The instruction at `$CD90` masks the index with `$0F`, but the stored
sequence is only **ten bytes**, not sixteen. Initialization and the index-9
sentinel establish the normal range; the mask alone does not establish a
16-entry pose table. The JSON records the mask and the actual table length
separately.

These images are the circular central blast seen in the atlas. Bomb
fragments have their own state-6 movement and converted bitmap path; they
are not additional frames in this pose sequence. The fighter painter still
uses the corresponding shadow rows, which are nonempty for several later
blast images. The R5 atlas intentionally shows only the pose packets.
The surrounding bomb state machine is described in
[bomb-bonus.md](bomb-bonus.md).

## 6. Hit overlays use a separate artwork representation

`DrawSelectedFighter` first calls the appropriate body painter. It invokes
its three hit-feedback helpers only when the body pose lies in the
inclusive interval **`$24..$2F`**. Each helper then applies its own gate:

| Helper | Additional gate | Selection and artwork |
| --- | --- | --- |
| `DrawFloatingHitAward`, `$9290` | Award timer at `$8BB+slot` is nonzero | One of six award graphics, with an attacker-color bank |
| `DrawHitReactionEffect`, `$91D6` | Hit-recovery timer at `$8BE+slot` is nonzero; pose is `$27`, `$2B` or `$2F` | Five phases of small reaction marks, with six position/pointer rows |
| `DrawAdditionalHitEffect`, `$92FE` | Burst latch at `$8E0+slot` is nonzero; pose is `$28`, `$29` or `$2A` | Three expanding-burst frames at `$23860 + 4*(pose-$28)` |

These helpers do not select extra entries from `FighterPoseOffsets`.
They paint columns from the converted **four-plane sprite sheet** at
`$1CA5C`, using `BlitMaskedObject`. That differs from the fighter table's
three-plane sparse packet lists. Startup `$1BF8` rearranges each sheet
scanline into four 40-byte plane rows, so the addresses below refer to
the converted runtime layout.

### Five-phase reaction marks

The six rows selected by `$91D6` are:

| Body pose | Facing | Coarse X offset | Pixel Y | First-column base | Second-column base |
| --- | --- | ---: | ---: | --- | --- |
| `$27` | 0 | 6 | 149 | `$221DC` | `$221DE` |
| `$2B` | 0 | -7 | 173 | `$21A5E` | `$21A5C` |
| `$2F` | 0 | 20 | 174 | `$221DC` | `$221DE` |
| `$27` | nonzero | 17 | 149 | `$21A5E` | `$21A5C` |
| `$2B` | nonzero | 31 | 174 | `$221DC` | `$221DE` |
| `$2F` | nonzero | 2 | 175 | `$21A5E` | `$21A5C` |

The X offsets are six signed words at `$918E`; the Y values are six words
at `$919A`. The first and second column pointers are separate six-longword
arrays at `$91A6` and `$91BE`. Both pointers receive `4*phase`. Two
16-pixel columns, placed 16 pixels apart, form a **32×12** image.

The per-slot phase at `$8C1` increments before use and wraps to zero at
five. This happens **before** the three accepted poses are checked, as
long as the recovery timer is nonzero and the outer dispatcher admitted
the body pose. Therefore intermediate reaction poses can advance the
phase without drawing these marks. This path does not reset the phase
when a new contact begins.

### The three-frame burst and its saved position

`ResolveFighterAttackContact` reads the reaction descriptor at
`$751C + 4*attack_type + ContactFacingPair`. Its low seven bits select a
reaction **move**. Bit 7 becomes `HitBurstEnabled[slot]` at `$7BD4`.
The code also saves a coarse X for the burst at `$7BF6`: target X+4, plus
another 18 when the target was mirrored, reduced to a byte on storage.
The burst uses this captured position rather than continually following
the target's later X.

Six descriptor entries enable that latch:

| Attack-table index | Attacking pose | Facing-pair index | Descriptor | Reaction move |
| ---: | --- | ---: | --- | --- |
| 1 | `$10` | 1 | `$92` | `$12` |
| 3 | `$14` | 1 | `$92` | `$12` |
| 3 | `$14` | 2 | `$92` | `$12` |
| 5 | `$1B` | 1 | `$A7` | `$27` |
| 8 | `$45` | 1 | `$92` | `$12` |
| 8 | `$45` | 2 | `$92` | `$12` |

Both reaction moves contain body poses `$28,$29,$2A,$2B`; move `$12`
holds the final pose through repeated entries. The burst helper accepts
only the first three pose IDs, assigning frame indices 0, 1 and 2. It
draws two 16-pixel columns for **24 rows** at Y=131. The source pointers
are `$23860+4*frame` and two bytes later. Frame flag `$20` later clears
the latch at `$9C44` when the animation enters stopped recovery.

Static decoding of the source columns confirms an expanding and dispersing
burst pattern. The labels describe that visible effect and its gate; they
do not turn descriptor indices into guessed attack names.

### Floating awards

The award helper uses the source address
`$234AC + 4*graphic_selector + $640*attacker_slot`. The ordinary award
tables supply selectors 0–5. Two 16-pixel columns are drawn for nine rows,
using the saved X/Y fields. These selectors identify the existing numeric
award bitmaps, independently of body pose IDs and of the numeric score
increment. The distinction is discussed in
[fighting-engine.md](fighting-engine.md).

## 7. Empty images, evidence and remaining limits

The direct setup paths repeatedly use pose `$57` as an empty image.
`ClearBonusPresentation` writes it to all three slots at `$B902..$B90A`,
and `ResetBombBonusScene` does so at `$C7C8..$C7D0`. High-score setup uses
it for figures that should not appear. Its packet pointer is nonzero,
but its list immediately terminates; its shadow rows are also zero.
Slots `$55` and `$56` are other empty lists, while `$58..$5F` are zero
pointers. This pass found no normal setter selecting those other blanks.

The manifest preserves **19 complete source tables**, with exact raw bytes,
address ranges and decoded values. It includes all 18 pose roles, all
seven shield rows, both speaker cycles, the complete ten-byte bomb
sequence, six hit-mark position/pointer rows and the six burst-enabling
descriptors. The 224 shield transition combinations were checked, and
the 67 ordinary plus 18 special pose IDs form exactly the drawable range
`$00..$54`.

The residual routine at `$1C18E` also writes words in the pose-offset
table. Its external entry remains unproved, as recorded in
[residual-code.md](residual-code.md). It is not evidence for another normal
pose-selection role. The current conclusions concern the decoded callers,
their valid state progression and their original tables; they do not
claim that arbitrary corrupt indices are bounded or that every opaque
byte in the executable has been proved unreachable.

No one of the 18 previously unassigned drawable poses remains without a
selector. Remaining limits are runtime timing, the full effect of live
palette/Copper state and the externally unproved residual path. This pass
is a static code/data trace, with no new emulator run. Numeric packet names
and all R5 atlas files remain unchanged.
