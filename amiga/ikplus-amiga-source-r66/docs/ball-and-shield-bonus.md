# Ball-and-shield bonus

This chapter explains the ball bonus as two cooperating services:

```text
foreground service
    restores and draws the next frame
    reads the defender's joystick
    selects shield and fighter poses
    publishes the frame

VBlank service
    tests the published contact images
    updates ball and shield motion
    advances ball art
    spawns later balls
```

A foreground service call is not one physics step. The VBlank service is the
clock for ball motion and spawning.

## 1. One turn for each human player

`EnterBonusRound` tries human slot 1 and then human slot 0. A slot without
human control is skipped.

For each admitted player, setup:

- clears selected fields for object slots 0 through 4;
- resets the spawn count, completion flag and player-hit flag;
- starts the next spawn speed at raw 8.8 value `$0080`;
- starts gravity at 12;
- selects shield state 3;
- activates slot 4 as the shield object;
- shows the start message;
- clears the two published contact images;
- enables ball drawing and VBlank ball service.

The shared object storage is a set of parallel arrays. It is not five packed
records. `InitializeBonusState` clears ten byte arrays, but it does not clear
every field associated with a slot. In particular, it does not clear Y
fraction, floor, sprite phase, bounce count or saved drawing pointers.

The split spawn-distance accumulator is also not cleared at the beginning of
a player turn. It is cleared after an actual spawn.

## 2. Physical slots and counted balls

The ball service visits physical slots in this order:

```text
4, 3, 2, 1, 0
```

Slots 0 through 3 are balls. Slot 4 is the shield object.

Any nonzero flags byte marks a slot as active. Slot 4 receives motion and
sprite-phase updates, but it does not receive ball contact handling and is not
included in `BonusActiveObjectCount`.

A ball is counted before its physics update. A ball retired during the update
can therefore remain in the reported count until the next service call.
Likewise, the spawner runs after drawing, so a newly created ball is first
counted and drawn on a later call.

## 3. Foreground frame service

`ServiceBonusFrame` performs this order:

1. Restore the drawing background.
2. Update the scene message.
3. Select the current shield state from the joystick.
4. Draw the defender.
5. Draw the shield.
6. Optionally filter the floor shadow.
7. Wait and publish the frame.

When `SceneHoldVBlanks` is nonzero, the service repeats this whole sequence.
The ball physics still advances through the separate VBlank path.

The shield draw uses slot 4's split X coordinate and integer Y coordinate.
The input pixel position is:

```text
X = 2*Xinteger + top_bit(Xfraction)
Y = Yinteger + 96
```

Shield view 1 draws two adjacent strips. Views 0 and 2 draw one strip. View 1
can use alternate artwork when its enable word is nonzero.

When secondary-mask capture is enabled, the same shield opacity is ORed into
the writable one-bit contact image.

## 4. Shield input is a seven-state machine

Fire is ignored. The active-low joystick direction nibble is mapped to one of
nine input categories. The current state and category index a 7×9 transition
table:

```text
index = (9*old_state + category) AND $FF
```

Most table values are direct next states. Values `$80` and `$82` are relative
to the old facing:

```text
next_state = 4*(old_facing XOR 1) + (value AND 3)
```

For initialized state 0..6 and facing 0..1, every joystick input returns a
state in 0..6. Arbitrary RAM values are not range-checked.

Neutral input preserves the current state. Neutral category 3 is not the same
as centre state 3. To stop at the centre, move through the centre and release
the joystick there.

The seven states directly select:

- shield X and Y;
- shield artwork view;
- defender facing;
- defender pose;
- defender X.

These are direct pose writes. They do not start a normal fighter move stream.

## 5. Contact order

Before any slot moves, `CheckBonusCollisions` builds two Boolean results for
each ball:

- overlap with the published fighter-body image;
- overlap with the published shield image.

The service then handles shield contact before body contact.

Flags bit `$02` means that this ball has already handled a contact. Normal ball
motion never clears that bit, so one ball can score or hit only once during its
remaining lifetime.

### Shield contact

The first shield contact:

- replaces ball flags with `$13`;
- negates horizontal velocity;
- requests a deflection sound;
- awards 100 points to the current bonus player.

The ball remains active, but bit `$02` prevents another shield or body contact.

### Fighter-body contact

The first body contact:

- sets `BonusPlayerHit`;
- configures slot 4 as a falling shield;
- chooses reaction move `$11` or `$12` from ball direction and fighter facing;
- changes the colliding ball velocity;
- requests a hit sound;
- replaces the ball flags with `$13`.

Slot 4 was already visited at the beginning of the current VBlank scan. Its
new motion therefore starts on the next scan.

Other balls may still report a first body contact after `BonusPlayerHit` is
set. Those balls take a shorter path: Y velocity is negated, sound `$03` is
requested and flags become `$13`. They do not choose another reaction.

## 6. Sound design

The contact paths also define a small audible event grammar. Ordinary shield
deflection requests `$0F`; graphic kind 7 substitutes `$0B`. The first body
contact requests `$11`, then the selected recoil path queues `$0D` or `$0E`
when pose `$2E` or `$2A` is reached. Later body contacts use `$03`.

Shield movement itself is silent. Generic floor-bounce `$03` requests are
throttled by two cooldowns, while direct shield and body contact requests ignore
those cooldowns. The first falling-shield landing occurs before the 50-count
post-hit cooldowns expire, so it is predictably silent.

Game mode 5 raises every effect as the spawn count grows by reducing the Paula
period from the early range 418..425 to the late range 292..299. Effects also
temporarily take AUD3 from music voice 3, so a collision both adds a sample and
thins the music.

The human-facing interpretation, exact event sequences, request-overwrite
limits and separate listening-evidence boundary are documented in
[ball/shield bonus sound design](ball-shield-sound-design.md).

## 7. Split 8.8 motion

Position and velocity are stored in separate integer and fraction byte arrays.
The arithmetic is signed 8.8 for velocity and modulo 16 bits for the stored
pairs.

`AdvanceBallFixedPoint` performs this order:

1. Add unsigned fractional gravity to Y velocity.
2. Add the updated Y velocity to Y position.
3. Test floor crossing.
4. If no floor was crossed, retire when integer Y is at least 104.
5. Add X velocity to X position.
6. Retire unless zero-extended integer X is in 3..182.

The floor reflection changes only the Y integer byte:

```text
Yinteger = (2*floor - Yinteger) AND $FF
```

The Y fraction is left unchanged. This is not an exact reflection of the full
8.8 value.

After reflection, Y velocity is negated and bounce flags are applied:

| Mask | Effect |
|---:|---|
| `$08` | Halve Y velocity first. |
| `$20` and `$10` set | Halve Y again, then clear `$10`. |
| `$20` and `$10` clear | Double Y, then set `$30`. |
| `$10` without `$20` | Halve Y once, then clear `$10`. |
| `$04` | Halve X velocity last. |

The ordinary ball starts with flags `$01`. The alternating-bounce variant
starts with `$31`. Contact changes either form to `$13`; the next floor contact
changes `$13` to `$03`.

Retirement clears only the flags byte, X integer and the shared bomb-state byte
for that slot. Other fields are left in RAM.

## 8. Spawning

Spawning stops after a player hit.

The spawner first tests the integer distance accumulator against 44. If it is
below 44, the current split speed is added and the routine returns. Even an
addition that crosses 44 does not spawn until a later call.

At or above 44, the spawner searches slots 3 down to 0 for the first zero flags
byte. If none is free, it returns without adding more distance.

Counts 0 through 63 create a ball. The 64th creation does not set completion
immediately. A later threshold-qualified call with a free slot sets
`BonusSpawningComplete`.

Each new ball receives the current speed and gravity. Those values are then
increased for later balls. Existing balls do not change.

Side, height and artwork use separate selectors:

- a mixed tick/state byte chooses side and one of eight Y values;
- a separate random byte supplies both initial kind and phase;
- a difficulty/slot threshold can replace the result with the
  alternating-bounce variant.

The eight difficulty settings use these stored tables:

```text
Y choices:        32,48,64,32,48,64,32,32
variant threshold: 4,3,3,4,2,1,0,1
speed cap fraction:40,60,80,A0,C0,E0,E0,00
```

The threshold is a slot number, not a random probability.

## 9. Drawing, shadows and published contact images

The ball-sprite loop visits slots 3 through 0. It does not test the flags byte.
A retired ball has X integer zero, and the painter's clipping removes it.

Sprite art is selected by kind and phase. Eleven rows are requested. The input
framebuffer pointer is saved for later restoration and contact testing.

Ball shadows use a separate eight-row one-plane painter. Integer Y selects an
overlapping source window, while X selects the shift and clipping masks. An old
saved shadow is restored before the new shadow is drawn.

The contact pass restores the old ball image, reconstructs the current art and
position, and tests up to eleven rows against both published one-bit images.
Before the first player hit it also requires pixel X in `[119,270)`. After a
hit, that extra window is skipped.

The two overlap results are reduced independently to Boolean bytes.

## 10. Completion and cleanup

A turn succeeds only when:

```text
BonusPlayerHit == 0
BonusSpawningComplete != 0
BonusActiveObjectCount == 0
```

Success awards 5,000 points. Shield deflections have already awarded 100 points
each; they are not counted by the completion gate.

After a hit, foreground code keeps presenting the reaction while the four
counted balls drain. Slot 4 does not hold the loop open.

After both human slots have been considered, the game:

- clears the bonus presentation in both buffer cycles;
- restores the lower scene;
- disables both one-bit capture paths;
- clears the contact images;
- disables ball service;
- returns to ordinary fight mode.

## 11. Early slot-$FF call

There is one unusual ordering case. On entry to the ball bonus,
`ClearBonusPresentation` can call `SelectShieldPose` before
`SequenceFighterSlot` is changed from `$FF` to 1.

The selector does not clamp the slot. Its indexed reads and writes therefore
alias nearby RAM. The later five-longword clear removes the three saved-pointer
aliases before the first normal turn. It does not clear the aliased state byte
at `$8F2`.

This behavior is preserved exactly. No visible purpose or ordinary screen
artifact is claimed for it.
