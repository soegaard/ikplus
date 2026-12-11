# Bomb bonus: spawning, fuses, kicks and fragments

The bomb bonus is game mode 7. It uses two update paths:

```text
foreground service
    draws the player, kick strip and central explosions
    publishes the next screen

VBlank service
    scans ten object slots
    advances bombs and fragments
    creates new bombs
```

A foreground service call is not one bomb-physics step. Bomb motion and fuse
state advance in the VBlank service.

## 1. Turns and completion

The mode tries human slot 1, then human slot 0. A slot without human control is
skipped.

At the start of an admitted turn, the game:

- clears selected shared object fields for slots 0 through 9;
- resets spawn count, completion and hit state;
- selects fight speed 1;
- sets the fuse-wait base to 48;
- sets gravity to 24;
- chooses the first spawn interval from an eight-byte difficulty table;
- sets the first countdown to 25;
- shows scene message `$20`;
- enables bomb drawing and the VBlank object service.

The turn succeeds only when:

```text
BonusPlayerHit == 0
BonusSpawningComplete != 0
BonusActiveObjectCount == 0
```

Success awards 5,000 points. A kick has already awarded its separate 100
points. After a fragment hit, foreground code plays the selected fighter
reaction and waits for all active objects to drain.

## 2. Ten slots in two reserved groups

The shared bonus arrays have ten slots. Bomb mode assigns them as two fixed
groups:

```text
parent 0: bomb slot 0, fragment slots 2,3,4,5
parent 1: bomb slot 1, fragment slots 6,7,8,9
```

A new parent can use a group only when all five flags bytes in that group are
zero. The scheduler prefers parent 0.

The flags byte and the bomb-state byte are separate. A nonzero flags byte means
the slot is active. The state byte selects a handler.

The VBlank scan visits slots 0 through 9 in increasing order. It counts an
active slot before running that slot's handler. Therefore:

- a slot retired by its handler can remain in the reported count for this scan;
- fragments created in later slots can run during the same scan;
- a new parent created after the scan is not counted until a later VBlank.

## 3. State table

The state dispatcher uses `(state AND 7)*4` to read one of eight longword
pointers.

| State | Meaning | VBlank action |
|---:|---|---|
| 0 | Inactive/no special state | No-op |
| 1 | Initial fuse wait | Restore, test kick, decrement wait, move and draw |
| 2 | Early fuse | Restore, test kick, advance phase every fourth master tick |
| 3 | Middle fuse wait | Restore, test kick, decrement wait, move and draw |
| 4 | Late fuse | Restore, test kick, advance phase every fourth master tick |
| 5 | Central explosion | VBlank no-op; foreground draws it |
| 6 | Fragment | Restore/contact test, move, spin and draw |
| 7 | Unused/no-op state | No-op |

The state is masked to three bits. States 0, 5 and 7 point to the same no-op
routine.

## 4. Spawning

Each turn starts with one of these initial intervals:

```text
150, 120, 90, 50, 50, 50, 50, 25
```

A visible scene message pauses the spawn countdown. Otherwise the countdown is
decremented as a byte. A spawn attempt occurs only when the new value is zero.
An incoming zero wraps to `$FF`, so it does not attempt immediately.

Before checking for a free group, the game updates the next interval:

```text
new interval = max(old interval, 16) - 8
```

The updated interval and countdown remain stored even when both groups are busy.
A busy attempt does not increase the successful-spawn count.

The first six successful births use columns:

```text
8, 7, 6, 12, 13, 14
```

Later births use `(randomByte AND 15)+3`. Coarse X becomes:

```text
column*8 + 16
```

The word cursor is read before the `<6` test. On later births the fetched byte
is discarded and replaced by the random column.

Spawning completes after 32 successful births. A later scheduler visit sets the
completion latch.

## 5. Fuse timing

A parent starts in state 1. Its first wait is copied from the current global
fuse-wait base. The base is then shortened for future bombs.

If the signed base is at least 4, the game subtracts 2. When the new spawn count
reaches 27, it clears the base after the current parent has copied it. Thus
later parents can have zero waits.

State 1 decrements its wait byte. Wrapped result zero or negative enters state 2
and reloads the *current* global wait base.

State 2 increments the fuse phase every fourth master tick. At signed phase 26:

- nonzero saved wait selects state 3;
- zero creates fragments immediately and skips the remaining fuse stages.

State 3 decrements the wait and enters state 4 on wrapped result zero or
negative.

State 4 increments the phase every fourth master tick. A signed phase above 35
creates fragments.

Motion and drawing continue during the wait states and most transition visits.
A kick does not restart or delay the fuse.

The fuse pointer table stores 39 pointers, but drawing and restoration use:

```text
min(fusePhase AND 63, 35)
```

Pointers 36 through 38 are therefore not selected by this code.

## 6. Kick detection

Foreground code draws a one-row contact strip for fighter pose `$20` or `$15`
while the signed pose-hold byte is below 3. The strip is recorded in the
secondary one-bit contact image.

The strip is only a mask. It does not kick a bomb by itself.

Before a bomb moves, `RestoreBombAndCheckKick` reconstructs the old bomb body at
its saved position and tests it against that secondary image. A kick is admitted
only when:

- the bomb is active;
- an old framebuffer pointer exists;
- secondary-mask overlap is nonzero;
- flags bit `$02` is clear.

The first kick sets:

```text
flags   = $13
gravity = $30
VY      = -$0300
VX      = +$0100 when fighter facing is 0
          -$0100 otherwise
```

It awards 100 points. The fuse state, phase and wait values are unchanged.

## 7. Bomb motion and drawing

Bombs reuse the shared split-8.8 bonus-object motion helper. Position and
velocity integer/fraction bytes live in parallel arrays, not packed records.

Each active parent is drawn in three parts:

1. clear the ten-row dark body silhouette;
2. draw the 13-row fuse at body Y minus 8;
3. update a separate floor mark.

The old framebuffer pointer is saved for later restoration and kick testing.
The floor mark has its own saved pointer.

Draw and restore use the same clamped fuse index. Restoration uses the old
coordinates, before the current VBlank motion.

## 8. Explosion and fragments

An exploding parent creates one reserved fragment group:

- four pieces when the other parent is inactive;
- three pieces when the other parent's flags byte is nonzero.

The routine accepts only parent slots 0 and 1. It assumes the reserved fragment
slots are free because the scheduler reserved the whole group.

Fragment setup writes integer X/Y, velocities, flags, state 6, graphic kind,
phase, gravity and floor. It deliberately retains old position fractions,
bounce count and unrelated array fields.

The first fragment reads the parent's original X. The parent X is then aligned
with `AND $F8`, so later fragments use the aligned value plus offsets 0 or 4.
Y offsets `$FE` and `$02` are byte-wrapped.

A fragment inherits parent horizontal velocity and adds a random table value.
The low and high bytes are added separately, with no carry from fraction to
integer. A second random byte selects vertical velocity.

After fragment creation, the parent enters state 5. It remains active and
counted while foreground code draws the central blast. The fragments move
independently.

## 9. Central blast

The blast table contains nine pose IDs `$49..$51` followed by `$FF`.
Foreground code borrows fighter slot 2 to draw the blast at bomb X minus 8.
Fighter-mask capture is disabled during that draw.

Cursor zero requests sound `$10`. Each draw increments the stored cursor but
uses the old cursor to select the current pose. The `$FF` sentinel, or an X
outside 16..151, retires the parent. Borrowed fighter state is restored on all
paths.

## 10. Fragment movement and contact

A state-6 fragment performs this order:

1. restore and test its previous drawing;
2. stop if the slot was retired;
3. run shared split-8.8 motion;
4. stop if motion retired it;
5. update spin phase;
6. draw the new silhouette.

Spin uses a 4×4 signed-step table. Row is `4*(slot AND 3)` and column is
`MasterVBlankTick AND 3`. Phase wraps to 0..7.

Fragment contact uses the published fighter-body image, not the secondary kick
image. The first admitted overlap:

- requests sound `$11` immediately and through a delay of 3;
- sets impact cooldown 50;
- sets `BonusPlayerHit`;
- chooses reaction move `$11` or `$12` from fragment X direction and fighter
  facing;
- negates both fragment velocities.

The fragment remains active. Later overlaps restore the drawing but do not
create another hit reaction.

Fragment art is a dark one-plane silhouette. Graphic kind selects one of four
banks and phase selects one of eight images. Drawing clears all four screen
planes under that silhouette.

## 11. Limits and preserved oddities

The current source preserves several unusual byte-level rules:

- active count is measured before each handler;
- later fragments can run in the same scan that creates them;
- the spawn column byte is fetched before the scripted/random choice;
- state waits use wrapped byte flags, not a clean positive countdown model;
- fragment horizontal adjustment omits carry between the fraction and integer
  byte additions;
- fragment setup retains some old array fields;
- one drain path clears `BallBonusEnabled` at `$069F` before bomb cleanup later
  clears `BombBonusEnabled` at `$06A0`.

These facts describe the instructions. They do not assign an unsupported design
purpose to the odd ordering or retained values.
