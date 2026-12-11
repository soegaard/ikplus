# Title, scenery and bonus games

This chapter explains four visual systems that share drawing code but use
separate state and timing:

```text
title foreground loop + title VBlank stages
ordinary-scene water service + one ambient event
ball-bonus foreground drawing + VBlank ball service
bomb-bonus foreground drawing + VBlank bomb service
```

A foreground call is not the same as a VBlank interrupt. A stored animation
entry is not necessarily one displayed video frame. The source comments use
those terms separately.

## 1. Title presentation

The title sequence uses two cooperating paths.

`RunTitlePresentation` is the foreground path. It prepares the title screens
and particles, waits until the palette is ready for the fighter preview, then
updates three computer-controlled fighters. Their generated one-bit masks are
captured at two sizes and copied to fixed screen positions.

`ServiceTitleVBlank` calls `StepTitlePresentation`. This path advances a table
of palette, panel, particle and transition stages. It owns
`TitleStageIndex`, `TitleStageTicks` and `TitleStageAdvanceRequested`.
The foreground preview has its own `TitlePreviewFrame` counter.

The two paths communicate through two words:

- `TitleFighterPreviewReady` releases the foreground preview loop.
- `TitleScriptFinished` tells the foreground loop that no later title stage
  will run.

After the script finishes, the foreground loop stops new mask captures and
counts 19 more visits before restoring the ordinary scene and starting play.

### Stage dispatch

`StepTitlePresentation` performs work in this order:

1. Increment the stage tick.
2. Publish the current palette using the old stage index.
3. Consume a pending advance request.
4. Select the stage handler.
5. Skip the call if `MainExecutionFrozen` is nonzero.

The table stores 33 pointers. Normal progression calls slots 0 through 31.
Reaching index 32 marks the script finished; the final stored idle pointer is
not used as a terminator.

### Preview fighters and replicas

The three preview fighters use the ordinary fighter-control and animation
code. `InitializeTitlePreviewFighter` visits slots 2, 1 and 0. D0 is cleared
only before the loop, so slot 2 is forced to move `$00`, while slots 1 and 0
receive move `$57` after D0.B is changed by the blank-pose store. All three
visible pose bytes are set to `$57`. Active move and visible pose remain
separate fields.

Each preview visit clears the shared fighter mask, advances the fighters, then
captures the current mask into two 16-entry history rings:

- Half size: 160×40 one-bit pixels, 800 bytes.
- Quarter size: 80×20 one-bit pixels, 200 bytes.

The down-sampling keeps selected source pixels; it does not average them.
Each capture also stores a horizontal reflection. `DrawTitleFighterReplicas`
uses tables for delay, size, reflection, colour and fixed destination to draw
22 copies. It has no clipping or restoration list.

### Particles and Copper wipe

The title particle array has 300 records. Each record has six words:

```text
X, Y, dX, dY, previous pixel mask, previous byte offset
```

X and Y have six fraction bits. This is different from the bonus objects'
8.8 representation.

`StepAndDrawTitleParticles` can erase the previous pixel, add signed velocity,
reflect at fixed bounds and draw one new pixel. The stage tick can restrict the
work to the first 25 records. `RedirectTitleLeadingParticles` changes only the
velocity words of those 25 records.

The moving colour band is a Copper list. `UpdateTitleWipeCopperWaits` patches
its raster wait words. `SelectTitleWipeCopper` installs the list and reads
`COPJMP1` to restart it. These writes change Copper data, not 68000 code.

### Production-card puzzle

The production card is a 10×6 grid of 60 tiles. Each tile is 16 pixels wide,
13 rows high and has four bitplanes.

`TitleStageInitializePuzzle` clears the reveal/move state. A random byte
selects destination stride 7, 37, 13 or 17. Every stride is coprime to 60, so
repeated addition modulo 60 visits every destination exactly once.

`TitleStageRevealPuzzleTiles` copies one tile on each call. Layout A is a
permutation of source IDs 0 through 59. Layout B repeats source tile 30 and
omits tile 10; those two prepared tiles are identical.

After the reveal, `TitleStageSlidePuzzleStrips` reads four parallel arrays:
column, row, length and direction. A helper shifts one pixel per call. Sixteen
horizontal shifts or thirteen vertical shifts move a strip by one tile.

The later split has two 80-call passes. The first moves selected planes
outward. The second moves other planes inward. Horizontal work runs on each
call; vertical work also depends on the sampled master-tick low bit.

### Palette and help panel

`FadeTitlePaletteTowardTarget` compares 16 current colours with 16 target
colours. On an admitted pass, each RGB nibble moves by one step. The pass that
makes the last change does not finish the stage; a later admitted pass with no
differences sets `TitleStageAdvanceRequested`.

The help-panel colour stream is different. It copies an eight-word window to
palette entries 8 through 15. A nonzero high nibble can also request rotations.
The stream cursor, delay and rotation counters are separate words.

## 2. Water and ambient scenery

`ServiceSceneryInterrupt` tail-jumps to `StepWaterAndScenery`. The selected
routine's `RTS` returns to the original caller.

One service call performs this order:

```text
restore old fish mark
restore old crawler mark
restore old periscope mark
optionally rebuild water phases and masks
paint shoreline
paint foam
paint sun reflection
dispatch the current scenery event
```

Water-phase rebuilding runs only on the selected master-tick parity. The three
water painters and current event dispatch run on every service call.

### Water state

There are 21 water rows. Each row has a phase, a phase step, primary and
secondary mask bytes, a reflection offset and a foam offset.

`AnimateWaterPhases` advances each phase modulo 32 and builds the masks and
reflection offsets. `AdvanceWaterPhaseDrift` runs afterward when the phase
counter wraps. Its changes therefore affect the next mask rebuild, not the
masks already used by the current call.

The three painters have different jobs:

- `AnimateShoreline` updates 18 fixed shoreline points.
- `AnimateWaterFoam` paints fixed sites in both framebuffers and advances
  stored offsets for the next call.
- `AnimateSunReflection` replaces fixed reflection rows in the display buffer
  and applies a final stencil to the last row.

These are direct planar operations, not hardware sprites.

### One active scenery event

`SceneryEventId` selects one of eight handlers. ID 0 is the event selector;
other values keep servicing the current event. `DispatchCurrentSceneryHandler`
increments `SceneryTick`, masks the event ID to three bits and tail-jumps
through the handler table.

When event 0 is selected, `DispatchSceneryEvents` applies mode and scene gates,
then checks explicit requests. The priority is:

```text
visitor → periscope → fish → birds → ordinary random selection
```

A blocked selection leaves pending request words unchanged. An active event's
handler does not repeat these selector gates.

### Basic events

Birds, spider, crawler and fish share some placement bytes but use different
clocks and painters.

- Birds move only on selected scenery ticks. Endpoint equality clears the
  event and restores the old mark without drawing at the endpoint.
- The spider has a scenery-tick gate and a second master-tick test. It rebuilds
  seven rows directly and does not read the scene stencil.
- The crawler advances its 12-pose cycle on selected ticks, but other calls
  still paint the current pose. It draws four rows and restores five.
- Fish event 4 initializes from two random bytes and follows a 20-pose jump.
  Signed byte timers control phase, period and repeat behavior.

`RestoreSceneryStrip` is a shared narrow-rectangle restore. D1 supplies the
old destination. D6 is an inclusive DBF counter, so the actual row count is
D6+1.

### Extended events

The extended selector chooses a falling leaf, the mouth-opening visitor or a
periscope. A visitor request has priority over a periscope request. With no
request, a 16-byte table chooses mostly leaves.

A falling leaf uses signed X drift on every call. Selected master ticks also
move Y and sample a landing level. Landed leaves are stored in a 16-address
history ring and can remain visible.

The visitor uses four paths and two ten-frame artwork lists. Frame and movement
have separate tick tests. Its descriptive name is reconstructed; it is not an
original author symbol.

The periscope uses one of eight scripts and one of eight positions, chosen by
separate random draws. Script tokens select body poses, holds and completion.
A separate seven-frame wake has its own delay.

`SceneryScreenStencil` is intentionally defined at `$1A324`, inside the final
`CLR.L`/`RTS` byte sequence of the periscope restore helper. The bulk stencil
bitmap begins at `$1A328`. Preserve that alias exactly.

## 3. Ball and shield bonus

The ball bonus also has two paths.

The foreground path reads the shield control, updates and draws the player,
draws the shield and balls, publishes the frame and services pose sounds.
The VBlank path updates four ball slots, handles contacts, runs fixed-point
motion and spawns new balls.

Each ball uses parallel arrays for split 8.8 X/Y position and velocity,
gravity, floor, flags, artwork kind/phase, saved framebuffer and shadow.
One coarse X unit is two displayed pixels before the painter's fixed offset.

### Contact order

For each ball slot, shield contact is handled before fighter-body contact.
A handled bit prevents later contacts for that ball.

The collision service tests two independent 320×200 one-bit maps:

- fighter opacity result in D0;
- shield opacity result in D1.

The test uses up to eleven rows. Shield contact reverses horizontal velocity
and requests the deflection sound. A first body hit sets the player-hit state,
selects a reaction and changes the ball velocity. The ball remains active.

### Motion and spawning

`AdvanceBallFixedPoint` performs the split-byte 8.8 integration. It adds
gravity to vertical velocity, then velocity to position. Floor reflection,
optional damping and retirement checks occur in the original branch order.

`SpawnBonusBall` accumulates travel distance and finds one of four free slots.
Side, height, artwork kind/phase and velocity are chosen by separate tables or
random samples. Later spawns raise speed and gravity through difficulty tables.

The foreground outcome loop succeeds only when spawning is complete and the
active-object count is zero. It awards 5,000 points. A body hit instead starts
the reaction path and lets remaining objects drain.

## 4. Bomb bonus

The bomb bonus uses ten object slots. Slots 0 and 1 are parent bombs. Each has
a reserved group of four fragment slots.

The foreground path updates the player, draws the kick strip, fighter and
central explosions, then publishes the frame. The VBlank path visits slots 0
through 9 in order, calls each active object's state handler and tries to spawn
a new bomb if the player has not been hit.

Because slots are visited in increasing order, fragments created in later
slots by an early parent can be serviced during the same scan.

### Bomb states

The active bomb states are:

| State | Meaning |
| ---: | --- |
| 1 | Initial fuse wait |
| 2 | Early fuse animation |
| 3 | Middle fuse wait |
| 4 | Late fuse animation |
| 5 | Central explosion drawn by the foreground path |
| 6 | Moving fragment |

States 1 through 4 restore the previous body, test a kick, advance their fuse
state and continue shared physics/drawing. A kick does not reset the fuse.

The spawn scheduler stops after 32 successful spawns. A busy reservation still
consumes the countdown and shortens the later interval. The first six spawn
columns are stored; later columns are random. The global fuse-wait base falls
during the turn, so later bombs can pass through the wait stages more quickly.

### Kicks and fragment hits use different masks

The player can kick with pose `$20` or `$15` during an early hold. The kick
strip is captured in the second collision bitmap. `RestoreBombAndCheckKick`
therefore tests the second result. A first kick sets gravity `$30`, vertical
velocity -3.0 and horizontal velocity +1.0 or -1.0 from facing, then awards
100 points. The bomb's fuse state continues.

Fragments test the first collision bitmap, which contains the fighter body.
A first fragment hit sets the player-hit state, chooses reaction `$11` or
`$12`, requests a sound and reverses both fragment velocities. The fragment is
not deleted immediately.

### Explosion and fragments

When a fuse finishes, `ExplodeBombIntoFragments` creates three or four pieces
in the parent's reserved group and changes the parent to state 5. Each piece
gets its own gravity, floor, artwork kind, phase and velocity. The initializer
retains some old target-slot fields, including fractions and bounce count; it
is not a whole-record reset.

The central blast is separate. `DrawBombExplosion` temporarily borrows fighter
slot 2 to draw nine explosion poses with fighter-mask capture disabled. It
restores the borrowed fighter state before returning.

## Reading limits

The local source comments state the current code contract. The detailed title,
water, scenery, ball and bomb reports retain proofs, unusual arbitrary-input
domains and runtime observation limits.

This editorial pass adds no emulator capture. A static rule is not automatically
proof that a player reaches every boundary during ordinary play. Likewise, a
failed bounded trial is not proof that a path is impossible.
