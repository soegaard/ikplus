# IK+ Amiga ball bonus: annotated retail-code reconstruction

## Provenance and scope

This document describes the **1988 retail Amiga IK+ executable**, not the
separate Atari ST experimental `GRFX5.S` source and not the later WHDLoad
patches.  The retail executable was decrunched from `IK+.Image` and has:

    SHA1 87e53039e2330e6fc626e9938555745be88e71e6
    Length 362,496 bytes
    Load address $0600

Runtime address **A** corresponds to decompressed-image offset `A-$0600`.
The companion `retail-ball-disassembly.asm` lists the pertinent real 68000
instructions; it is reproducible with `disassemble.py`.

The WHDLoad [`ik+.asm`](https://github.com/wepl/winstalls/tree/master/games/IK%2B)
identifies the shield stage at `$B106+$600 = $B706` and the bomb stage at
`$BFAC+$600 = $C5AC`.  It also provides a patch near `$B3DA+$600` for the
shield graphics.  These are reliable anchors for identifying the original
game code.  **The WHDLoad source is a patch, not Archer Maclean's game source.**

## Main control flow

| Runtime address | Original behaviour |
| --- | --- |
| `$0F8E` | Interrupt handler entry; acknowledges vertical blank (`INTREQ` bit 5) |
| `$0FAA` | Increments tick byte `$608` |
| `$11AC` | Calls `$BA8E` during the active bonus round |
| `$B706` | Shield/balls stage initialization and stage loop |
| `$B93E` | Repeated display and stage work |
| `$BA8E` | Ball-specific collision dispatch, motion, animation and creation |
| `$BC64` | Animation phase and flashing-variant update |
| `$BCDC` | Fixed-point movement, floor reflection, bounds |
| `$BEB2` | Negate vertical 8.8 velocity |
| `$BEDA` | Negate horizontal 8.8 velocity |
| `$BF02` | Halve vertical 8.8 velocity arithmetically |
| `$BF20` | Halve horizontal 8.8 velocity arithmetically |
| `$BF3E` | Spawn scheduler and speed/gravity progression |
| `$C2C6` | Draw sprites, indexed by design and rotation phase |
| `$C32C` | Player and shield pixel-mask collision dispatch |
| `$C3EC` | Decode shield facing and position via lookup tables |
| `$1BAFE` | Generic graphic-object painter (also used by bonus sprites) |
| `$1BCA8` | Bitmap mask/compositor helper |
| `$1BDBA` | Collision mask evaluator returning separate contact fields |
| `$785C` | Original random-byte wrapper, returns low byte from `$786A` |
| `$786A` | Self-modifying random generator with three 16-bit state words |

The handler at `$0F8E` acknowledges `#$20` in `$DFF09C`, the Amiga vertical
blank interrupt bit, and ends in `RTE`.  On an ordinary PAL Amiga this is a
**50 Hz ball update**, not 25 Hz, while the bonus round is active and not
blocked/paused.  The 25 fps YouTube recording samples approximately every
other original update.

## Per-object RAM layout

Each field below is a byte array indexed by projectile slot.  There are four
creation slots `0..3`; the original dispatcher also examines index 4.

| Array base | Role | Representation |
| --- | --- | --- |
| `$6BB` | Vertical position fraction | unsigned low byte |
| `$6C5` | Vertical position coarse | unsigned high byte |
| `$6CF` | Vertical velocity fraction | low byte of signed 8.8 |
| `$6D9` | Vertical velocity integral | signed high byte |
| `$6E3` | Horizontal position fraction | unsigned low byte |
| `$6ED` | Horizontal position coarse | unsigned high byte |
| `$6F7` | Horizontal velocity integral | signed high byte |
| `$701` | Horizontal velocity fraction | low byte of signed 8.8 |
| `$70B` | Projectile flags/state | bit field |
| `$715` | Gravity fractional increment | positive byte / 256 |
| `$71F` | Ground collision height | byte; ordinarily 85 |
| `$729` | Bitmap variant | 0..7 |
| `$733` | Rotation phase | 0..8 |
| `$73D` | Bounce counter | byte |

Global RAM includes `$8D4:$8D3` for the unsigned current spawn speed,
`$8D6:$8D5` for the spawn distance accumulator, `$8DF` for current gravity,
`$69C` for spawned count, and `$608` for the VBL frame tick.

## Exact motion mathematics

The executable uses **8.8 fixed point** (an integer byte and a fractional
byte).  The 68000 uses `ADD.B` and `ADDX.B` to propagate carries between the
bytes.  Equivalently, with 16-bit wraparound:

    vy_raw = signed16(vy_raw + gravity)
    y_raw  = unsigned16(y_raw + vy_raw)

    if y_coarse >= floor_y:             ; usually 85
        y_coarse = 2 * floor_y - y_coarse   ; preserve y_fraction
        vy_raw = -vy_raw
        apply_object_state_flags()

    x_raw = unsigned16(x_raw + vx_raw)
    if x_coarse < 3 or x_coarse >= 183: remove projectile

**Crucial coordinate detail:** The horizontal renderer at `$C2C6` shifts the
coarse x byte left one position and incorporates the top bit of its fractional
byte.  Thus:

    screen_x = 2*x_coarse + (x_fraction >= 128 ? 1 : 0)
    screen_y = y_coarse + 96

So horizontal velocities are expressed in *half-screen-pixel units*.  A raw
velocity of `$0100` means two **visible** screen pixels per 50 Hz update.

### Connection to the recorded velocity tiers

| At 25 fps | Screen px / PAL tick | Raw 8.8 horizontal velocity |
| --- | --- | --- |
| 4 pixels / recording frame | 2.00 | `$0100` |
| 4.5 (alternating 4/5) | 2.25 | `$0120` |
| 5 | 2.50 | `$0140` |

The 4/5 alternation is a **direct consequence of pixel quantization** and
fractional movement, not necessarily an intentional two-speed animation.

## Bouncing and the special ball

The ordinary floor collision at `$BD3E` is elastic: reverse vertical
velocity and reflect the coarse y position.  These operations do not simply
restart a canned bounce animation.  The vertical acceleration is applied on
every simulation update.

Common projectile state bytes:

| Value / bit | Identified behaviour |
| --- | --- |
| `$01` | Normal travelling ball |
| `$31` | Special travelling projectile |
| `$13` | State assigned after a shield deflection |
| Bit `$20` | Special response; flash 0↔1 every eight master ticks |
| Bit `$10` | Modify the next vertical rebound and then clear this bit |
| Bit `$08` | Halve vertical rebound (if set) |
| Bit `$04` | Halve horizontal velocity on bounce (if set) |

When the **special state `$31`** reaches the floor, the first rebound is
halved and clears bit `$10`.  On the next rebound, vertical velocity is
doubled and bit `$10` is set again.  This alternation produces visibly
different bounce heights.  Independently, the sprite-index table at `$BCD4`
maps `0↔1` and leaves `2..7` alone.  The special sprite's design switches
on ticks satisfying `(frame_counter & 7) == 0`.

Every active object's rotation phase increments when moving right, and
decrements when moving left, modulo **9**, once per projectile update.  At
50 Hz this is a nine-phase cycle about every 0.18 s.  The sprite indexed as
variant 7 is the rolling head; its deflection also selects a distinct sound.

## Spawn schedule, geometry and difficulty

The stage initializes the horizontal speed to raw `$0080` (one visible screen
pixel per 50 Hz update), gravity to `$0C/256`, and the spawn accumulator to 0.

The spawn timer adds the global 8.8 speed every tick.  Once its integer byte
reaches **44**, the next available projectile slot is used, the accumulator
is reset, and global difficulty values advance.  A maximum of **64** balls
is scheduled.  This ties arrival spacing to ball speed: faster balls spawn
more frequently, roughly maintaining their separation.

The eight-byte initial-height table at `$C124` contains:

    32, 48, 64, 32, 48, 64, 32, 32

Thus the standard initial heights are 32, 48, and 64, with repeated table
entries causing a non-uniform distribution when index bytes are uniform.

The original positions are coarse `x=4` (left) and `x=182` (right); the right
side negates the horizontal velocity.  The floor is `y=85`.

The spawn speed grows by **8/256 internal units** after an accepted spawn,
subject to a conditional threshold selection.  This corresponds to just
`1/16` visible screen pixel per 50 Hz update added to the speed of later
balls.  During the initial `speed_coarse=0` stage, increments are unconditional.
Once the integer speed byte reaches at least one, the code compares the
fractional speed against a selected element of the table at `$C134`:

    64, 96, 128, 160, 192, 224, 224, 0

If the fractional speed is already greater than or equal to that threshold,
the increment is skipped.  A later ball retains the global speed at the
moment it was created; it does **not** continuously accelerate horizontally
in mid-flight.

Separately, the per-ball gravity value starts at `12/256` pixel/tick² and
increases by `1/256` after a spawn until it reaches `56/256`.

The table at `$C12C` contains `4,3,3,4,2,1,0,1`.  The spawning routine
compares the chosen slot against this table to select the special `$31`
state.  The special initial height is then selected from the first two
entries of the height table (`32` or `48`).

## Recovered original random routine — revision 2

The first reconstruction used a substitute generator for all ball choices.
Tracing `$BFD0-$C11C` shows that **only sprite design/phase is chosen by the
retail `$785C` random routine**. Other decisions use the frame counter and
changing RAM bytes, with no additional generator calls:

| Decision | Original code | Calculation |
| --- | --- | --- |
| Entry side and normal height | `$BFD0-$BFEA` | `d=(ROR8(frame,4) XOR mem[$18869] + mem[$1886C]) mod 256`; bit 7 selects side; low 3 bits choose height |
| Speed gate and special threshold | `$C060-$C0E0` | `mem[$8E8] & 7`, used for both eight-entry tables |
| Ordinary sprite design and initial phase | `$C0B8-$C0CC` | `retail_random_byte() & 7` |
| Special height | `$C0EE-$C11C` | `(frame + mem[$1886F]) & 1` chooses 32 or 48 |

The `$785C/$786A` routine is implemented in `ikplus-retail-entropy.rkt`.
On each call it increments a 16-bit counter at `$92E` and adds `$1B1`,
`$23B`, `$2B3` to mutable words at `$7856`, `$7858`, `$785A`, **inside the
writable loaded image**. It reads a byte from `$785C+counter`, adds the
eight-bit VBL tick, reads a second byte from `$785C+$64+D0.W` (preserving
the counter's high byte in `D0`), then applies XOR, subtraction, unsigned
multiplication, and the three updated state words.

With the original image, zero initial state and consecutive ticks `1..16`,
the computed bytes are:

    183, 190, 135, 0, 230, 200, 128, 112,
    88, 198, 56, 64, 241, 36, 81, 192

The **algorithm is now recovered**, but reproducing an exact recorded
playthrough also requires the stage-entry counter and state, random calls
made elsewhere, and the changing live bytes `$18869/$1886C/$1886F/$8E8`.
Use `make-world #:retail-entropy` to supply those. A runtime RAM snapshot
would establish their actual values during a game.

## Shield interaction and known limitations

The game uses original pixel-mask collision routines near `$C32C` and
`$1BDBA`. The latter intersects a projectile silhouette against **two
independent one-bit collision buffers**, each 40 bytes wide by 200 rows.
`$96CC` points to the fighter buffer, `$96D0` to the shield buffer;
`$96D4/$96D8` are the corresponding drawing-buffer pointers. The four
physical regions at `$66E20`, `$68E20`, `$6AE20`, and `$6CE20` are used
for swapping and clearing. The high-level collision transitions are:

- A shield deflection reverses horizontal velocity and sets state `$13`.
- A player hit sets the game-over/round-termination flag `$6A5`.
- Deflections trigger sound and scoring; the head selects a different sound.

The collision code also reveals important precision details:

- `$C3B0-$C3BC` skips ball tests outside **unadjusted blitter X = 119..269**.
  This is an early horizontal gate, not a test of the visible sprite's X.
- `$1BE18` subtracts four destination bitplane bytes, shifting the
  projectile by **32 physical pixels left** of its blitter X. The same
  correction had already been accounted for in the shield/fighter sprite
  positions, but was missing from projectile display until Stage 28.
- `$1BE9C-$1BEAA` ORs four 16-bit source bitplanes into a silhouette and
  `SWAP`s it to the high word of a 32-bit mask. `$1BEB0` rotates this
  mask right by `(blitter-X & 15)`. The screen read starts at
  `16*floor(blitter-X/16) - 32` physical pixels.
- `$1BE86/$1BE8C` load the two 1-bit screen pointers; subsequent `AND.l`
  instructions accumulate separate 32-bit contact fields. The loop runs
  **12 projectile rows** (`$1BECE`).
- `D1` means shield contact, handled before fighter contact (`D0`).
- Once deflected, state `$13` has bit 1 set, and `$BAE2-$BAE6` bypasses
  the collision branches for that projectile.

`extract_ball_masks.py` exports **72 candidate 16×12 silhouettes** from
original bitmap source `$1E2BC`: eight designs and nine phases. The source
offset is `design*$6E0 + phase*2`; each row is `$A0` bytes apart and has
four bitplane words at offsets `$00,$28,$50,$78`.
`retail-ball-mask-sheet.png` previews these masks, and
`retail-ball-masks.json` supplies the bits to `ikplus-ball-masks.rkt`, which
provides an optional pixel-based comparison layer. The playable Stage 28
uses `ikplus-shield-collision.rkt` to pack separate 8,000-byte scene buffers
and evaluate the retail **aligned 32-bit, 12-row intersections**. The
bundled PNG-derived 16×11 projectile alpha provides the eleven known rows;
the remaining original row is modelled as transparent until verified.

**Provisional graphics caveat:** Some raw source phases look incomplete.
Bitmap memory may be rewritten during game initialization; compare against
emulator memory dumps for the source images *and both collision buffers*
before treating the exact masks as authoritative. The packed collision math
now matches the original's operations, but its buffer contents are created
from the visible PNG coverage, not sampled from the game's double-buffered
runtime RAM. `verify_retail_collision_buffers.py` uses an independent
pixel-level oracle over 108,864 coordinate/pose/sprite cases to guard the
layout, bit order, aligned reads, eligibility gate and X correction.

Without a runtime snapshot, the standalone model still uses a labelled
replacement generator. With the retail image, the original generator
arithmetic is available but other game calls and changing RAM values must
also be supplied to replay precisely.

There is also an additional sprite/data slot processed by the original
dispatcher; the standalone simulation models the four ordinary spawn slots.
Music, scoring, sprite-mask drawing and shield controls are out of scope for
the physics-only module.

## Evidence strength

**Directly observed in retail machine code:** fixed-point integration, 50 Hz
VBL dispatch, speed/spawn/gravity tables, nine-phase direction-aware rotation,
special-ball flags, entry and floor coordinates, and velocity reversals.

**Implementation assumptions:** substitute random state in standalone mode,
image-derived candidate silhouettes, external fighter/shield coverage,
unmodelled additional RNG calls and extra projectile slot.

The original M68K bytes remain available for independent verification using
`disassemble.py` and `retail-ball-disassembly.asm`.
