# Bomb bonus: fuse states, kicking, explosions and fragments

The bomb bonus is **game mode 7**. Its foreground loop controls one human
fighter at a time, while a separate service in the VBlank interrupt advances
a ten-slot object system. Slots 0 and 1 hold bombs; slots 2–5 and 6–9 are
their respective fragment groups. The central blast is drawn separately by
borrowing the third fighter's painter.

This R4 pass recovers **1,902 instruction bytes** previously represented as
raw data. It also names the shared object arrays, the bomb-specific state
machine, the spawn scheduler, the fuse tables, kicking and fragment contact.
The six recovered ranges were independently disassembled and reassembled
with the existing R3 annotations. The resulting full image was byte-for-byte
identical to the 362,496-byte reference, with SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.

The evidence is the opcode stream in
[`source/ikplus.asm`](../source/ikplus.asm), with maintained annotations in
[`bomb-bonus.cnf`](../disassembly/annotations/bomb-bonus.cnf). Addresses below
are hexadecimal **runtime addresses**; subtract `$600` for an unpacked-file
offset. Byte fidelity establishes the reconstruction, while gameplay
interpretations here remain static analysis rather than a new playthrough.
R11's [bomb runtime contracts](bomb-runtime-contracts.md) check the complete
state handlers, scan/spawn order, retained fields and signed byte domains.

## Principal routines

| Address | Label | Calling contract or role |
| --- | --- | --- |
| `$C5AC` | `EnterBombBonusRound` | Main-mode entry; saves the speed setting, visits human slots 1 then 0, and restores fight mode on return. |
| `$C7C4` | `ResetBombBonusScene` | Clears fighter/message presentation in both buffers using empty pose `$57`. |
| `$C82E` | `ServiceBombBonusFrame` | Foreground drawing/input service; repeats while the existing delay byte at `$7D1` remains nonzero. |
| `$C88A` | `DrawBombKickContactStrip` | Uses `SequenceFighterSlot`, its pose, facing, position and hold count. |
| `$C930` | `ServiceBombBonusObjects` | VBlank entry; requires mode 7 and `BombBonusEnabled`, scans slots 0–9. |
| `$C99E` | `SpawnBombWhenReady` | Uses global spawn/countdown state and both reserved groups. |
| `$CB1C` | `StepBombInitialFuseWait` | State 1; uses `CurrentBonusObjectSlot`. |
| `$CBFC` | `StepBombEarlyFuse` | State 2. |
| `$CC66` | `StepBombMiddleFuseWait` | State 3. |
| `$CCA4` | `StepBombLateFuse` | State 4. |
| `$CCFC` | `DrawActiveBombExplosions` | Foreground dispatcher for active state-5 bombs in slots 0 and 1. |
| `$CD36` | `DrawBombExplosion` | `D1.W` selects bomb 0 or 1; temporarily saves and replaces fighter 2's drawing state. |
| `$CDDA` | `StepBombFragment` | State 6; restores/tests the previous drawing, moves, spins and redraws a fragment. |
| `$CE46` | `RestoreBombFragmentAndCheckPlayer` | Uses the selected slot and saved framebuffer; reads the first collision-mask result in `D3`. |
| `$CF1C` | `DrawBombFragment` | Uses the selected slot, kind, phase, coordinates and VBlank framebuffer. |
| `$CFCC` | `ExplodeBombIntoFragments` | Accepts selected slot 0 or 1; creates its fragments and changes the parent to state 5. |
| `$D0B8` | `DrawBombBodyAndFuse` | Clears the body silhouette, draws its fuse, stores the framebuffer and updates its floor mark. |
| `$D15A` | `RestoreBombAndCheckKick` | Restores the old body/fuse, reads second-mask contact in `D4`, and awards a first kick. |

Most object routines obtain their index from `CurrentBonusObjectSlot`
(`$6A1`). They use scratch registers; they are not generic reentrant object
methods. The foreground and interrupt paths also share state. The existing
outer interrupt saves the interrupted CPU context.

## Two update clocks

The foreground service at `$C82E` restores backgrounds and messages, reads
human input, advances the fighter, draws the fighter and kick strip, draws
central explosions, filters floor shadows, swaps the frame and services
pose sounds. Once `BonusPlayerHit` is nonzero, this loop stops accepting
ordinary movement and lets the turn-ending code play the reaction.

`GameVBlankInterrupt` calls `$C930` at `$11B2`. This service advances the bomb
and fragment objects independently of the foreground frame publication.
Fuse-animation increments have an additional `MasterVBlankTick & 3 == 0`
gate. Central-explosion pose cursors advance when the foreground draws them.
These paths should not be collapsed into one presumed animation rate.

The object scan runs in **increasing slot order**. It increments the active
count before calling each handler. Consequently, a slot cleared by its
handler has already contributed to that pass's count. An explosion in
slot 0 or 1 can also create later fragment slots which are processed in the
same scan. Both ordering details matter when reproducing timing.

## State representation

The bonus modes share actual storage and call the same movement routine;
that reuse is established by the instructions, not inferred from visual
similarity. Each field below is a **ten-byte array**, indexed by slot.

| Address | Label | Representation |
| --- | --- | --- |
| `$6BB` | `BonusObjectYFractions` | Low byte of vertical position. |
| `$6C5` | `BonusObjectYIntegers` | High byte of vertical position. |
| `$6CF` | `BonusObjectVelocityYFractions` | Low byte of vertical velocity. |
| `$6D9` | `BonusObjectVelocityYIntegers` | Signed high byte of vertical velocity. |
| `$6E3` | `BonusObjectXFractions` | Low byte of horizontal position. |
| `$6ED` | `BonusObjectXIntegers` | High byte of horizontal position, in two-pixel units. |
| `$6F7` | `BonusObjectVelocityXIntegers` | Signed high byte of horizontal velocity. |
| `$701` | `BonusObjectVelocityXFractions` | Low byte of horizontal velocity. |
| `$70B` | `BonusObjectFlags` | Nonzero means active; individual bits also control contacts and bounce behavior. |
| `$715` | `BonusObjectGravity` | Added to the vertical-velocity low byte, carrying into the high byte. |
| `$71F` | `BonusObjectFloorY` | Vertical integer coordinate used by shared floor handling. |
| `$729` | `BonusObjectSpriteKinds` | Shared sprite selector; the bomb fragments have their own separate graphic-kind array. |
| `$733` | `BonusObjectSpritePhases` | Shared phase field; fragments wrap it modulo eight. |
| `$73D` | `BonusObjectBounceCounts` | Incremented by the shared floor-contact path. |
| `$747` | `BombObjectStates` | Mode-7 handler selector, distinct from the flags. |
| `$751` | `BombFusePhases` | Fuse graphic phase. |
| `$75B` | `BombFuseWaitTicks` | Per-bomb wait byte. |
| `$765` | `BombExplosionFrameCursors` | Central-blast pose cursor. |
| `$76F` | `BombFragmentGraphicKinds` | Fragment bank selector, ordinarily piece ordinal 0–3. |

Position and velocity halves are **not adjacent big-endian words**. For
example, X's high and low bytes reside ten bytes apart. Normal integration
uses byte `ADD`/`ADDX` sequences to preserve the fractional carry.

Drawing constructs pixel X as `2*Xinteger + (Xfraction >> 7)` and passes
`Yinteger + 96`. The shared bitmap routines also subtract four destination
bytes, so their input X should not be equated blindly with the visible
sprite's left edge.

Two arrays use a different element size:

| Address | Label | Representation |
| --- | --- | --- |
| `$77A` | `BonusObjectPreviousFramebuffers` | Ten longwords, one old framebuffer base per object. |
| `$7A2` | `BonusObjectShadowPointers` | Ten longwords, one previously drawn floor-mark address per object. |

`VBlankFramebufferPtr` (`$644`) is copied from the display framebuffer in
the VBlank service. Bomb and fragment painting uses this snapshot; the
foreground fighter drawing uses its own drawing-buffer selection.

## Object states

The table at `$C90E` stores **eight absolute longword pointers**. The
dispatcher indexes it with `(BombObjectStates[slot] & 7) * 4`.

| State | Handler | Transition |
| --- | --- | --- |
| 0 | `$C92E`, no-op | No transition here. |
| 1 | `$CB1C`, initial wait | Decrement wait; at zero or negative, enter state 2 and reload from the current global wait base. |
| 2 | `$CBFC`, early fuse | Increment phase on every fourth master tick. At phase 26, enter state 3 if the saved wait is nonzero; otherwise explode. |
| 3 | `$CC66`, middle wait | Decrement wait; at zero or negative, enter state 4. |
| 4 | `$CCA4`, late fuse | Increment phase on every fourth master tick; explode after phase 35. |
| 5 | `$C92E`, no-op in VBlank | Foreground `$CCFC/$CD36` draws the central blast and eventually clears the parent. |
| 6 | `$CDDA`, fragment | Restore/test, integrate physics, change spin phase and draw. |
| 7 | `$C92E`, no-op | No transition here. |

States 1–4 restore the previous bomb and test kicking before advancing
physics. They continue to move a kicked bomb while its fuse advances.
A successful kick does **not** reset its state, phase or wait counter.

## Spawning and difficulty

Each player's turn starts with spawn count zero, countdown 25 and fuse wait
base 48. `BombRoundDifficultyIndex` cycles over 0–7 between bomb rounds;
the initial spawn intervals at `$C5A4` are:

| Round difficulty index | Initial interval |
| --- | --- |
| 0 | 150 |
| 1 | 120 |
| 2 | 90 |
| 3–6 | 50 |
| 7 | 25 |

A visible scene message pauses the spawn countdown. When it expires, the
scheduler first sets the next interval to `max(oldInterval, 16) - 8` and
reloads the countdown. It then looks for a completely inactive reserved
group, preferring `{0,2,3,4,5}` over `{1,6,7,8,9}`. If neither group is free,
the attempt still consumes the countdown and reduces the interval; the
successful-spawn counter is not incremented.

The first six successful spawns use column values `8,7,6,12,13,14` from
`$C994`. Later spawns use `(randomByte & 15) + 3`. X is `column*8 + 16`,
so the initial coarse X positions are `80,72,64,112,120,128`, and the random
range is 40–160. Y and floor Y start at 86. Velocity, position fractions,
fuse phase, bounce count and blast cursor start at zero; flags and state
become 1. Initial gravity is zero, so the new bomb rests at its floor until
another path changes its movement.

The column-selection code fetches a table byte even for a cursor of 6 or
more, then overwrites that value with its random selection. The file stores
additional bytes after the first six; these are not evidence of extra
scripted spawns.

The per-bomb wait is copied from `BombFuseWaitBase` (`$8D7`). After a
successful spawn, that base decreases by two while it is at least four;
the count-27 rule then makes it zero. Spawn 27 has already copied wait 2;
only spawns 28–32 initially copy zero. State 1 later reloads its wait
from the **then-current** global base, which can differ from its spawn-time
value.

At 32 successful spawns, the next scheduler visit sets
`BonusSpawningComplete`. The foreground success path waits for the
remaining active objects to drain before awarding 5,000 points. The count
is not a limit of 32 simultaneously allocated objects.

## What a kick tests

The short contact strip at `$C88A` is enabled only for fighter pose `$20`
or `$15`, with pose-hold count below three. Its location depends on the
fighter's coarse X, facing and pose span. It is drawn at Y=184 with height
one. After startup's artwork conversion, the runtime source at `$22DBC`
contains `$AA00` in all four plane words. Their OR supplies the contact mask.

The common painter also captures that strip into the **second collision
bitmap**, enabled by the word at `$96DE`. The bitmap historically named
`ShieldCollisionBufferPtr` is therefore used for a kick strip in this mode.
The first bitmap still captures the fighter's body.

`RestoreBombAndCheckKick` passes the previous bomb's ten-row body mask to
`OrBackgroundAndTestSpriteContacts` (`$1C076`). That helper restores
background bits in an area previously cleared by the silhouette operation
and returns separate intersections. The bomb routine tests **`D4`, the
second-mask result**. If flag bit 1 is not already set, it:

- Sets flags to `$13`, including the already-kicked latch and shared
  bounce-damping bit.
- Sets gravity to `$30`, vertical velocity to −3.0 and horizontal velocity
  to +1.0 or −1.0 according to fighter facing: two horizontal screen pixels
  per movement call. The normal `$13 → $03` floor transition halves Y once;
  this path does not set the separate bit that would halve X.
- Awards packed-BCD `$01` hundreds: **100 points**.
- Preserves the existing fuse state and counters.

The hit is awarded with the bonus player's slot temporarily selected for
the normal score routine. Subsequent overlap cannot repeatedly award
points while the already-kicked flag remains set.

The earlier store of 4 to the horizontal-velocity integer at `$D1CE` is
overwritten by the indexed store of 1 at `$D1FC`. At that point `A0` points
to the flags array, and displacement −20 reaches the X-velocity integer
array. The fraction is cleared before facing can negate the final value.

The bomb-body routine does not use the first-mask intersection as a failed
turn. The decoded failed-turn path comes from fragment/body contact.

## Fuse graphics and the central blast

`DrawBombBodyAndFuse` clears a ten-row dark silhouette from the mask at
`$22E7C`, then draws a 13-row fuse graphic eight rows above the body. The
pointer table at `$CB60` contains 39 entries, but rendering uses
`min(phase & 63, 35)`. The final three stored entries are therefore not
selected by this drawing path.

`DrawActiveBombExplosions` checks only parent slots 0 and 1, requiring
an active flag and state 5. `DrawBombExplosion` saves fighter 2's pose,
X, facing and fighter-mask capture flag. It disables capture, places the
borrowed fighter painter at `bombX - 8`, and draws pose IDs `$49` through
`$51`, followed by a `$FF` sentinel. This is nine blast poses. Sound `$10`
is requested on the first pose.

The sentinel, or an adjusted X outside `[16,152)`, clears the parent
object. The saved fighter state is restored on every return. This blast
drawing does not add its pixels to the fighter collision mask, and its
cursor follows foreground calls rather than the fragment update clock.

## Fragment creation and contact

`ExplodeBombIntoFragments` accepts parent slots 0 and 1 only. It selects
that parent's reserved group and creates four pieces, reduced to three
when the other parent bomb is still active. Each piece receives:

| Field | Initial value |
| --- | --- |
| Flags and state | Flags 1, state 6 |
| Gravity and floor | 24 and 116 |
| Spin phase | 7 |
| Graphic kind | Piece ordinal 0, 1, 2 or 3 |
| X offsets | `0,0,4,4` coarse units |
| Y offsets | `−2,+2,−2,+2` |
| Horizontal velocity | Parent velocity plus a sampled table adjustment |
| Vertical velocity | Sampled from sixteen signed 8.8 values between −3.0 and −1.5 |

The horizontal adjustment table contains:

```text
−191, −176, −160, −128, −96, −64, −32, −16,
0, 16, 32, 48, 80, 128, 160, 191
```

Those are signed 8.8 raw values, with 256 units representing 1.0. The
initializer adds the low and high bytes **independently**, using ordinary
byte `ADD` twice; it does not propagate a fractional carry into the high
byte. Preserve the instructions rather than replacing them indiscriminately
with an ordinary 16-bit addition.
For the audited ordinary parent velocities `0`, `+$0100` and `−$0100`,
the fractional byte is zero and all 48 parent/table combinations agree
with word addition. The discrepancy belongs to the wider arbitrary-word
domain, not an established difference on those ordinary bomb paths.

Fragment creation writes integer positions but retains each target slot's
X/Y fractions and bounce count. Shared sprite kind, fuse phase/wait and
blast cursor also remain. It does not perform a whole-record reset or
copy the parent's position fractions into the fragments.

There is another order-dependent detail: the first fragment reads the
parent's original X, then the initializer masks the parent's X with `$F8`.
Later loop iterations read that aligned value. A rewrite that aligns all
fragment origins before entering the loop changes the first fragment.

The spin table at `$CE36` contains four rows of four signed byte steps.
The row is `slot & 3`; the column is `MasterVBlankTick & 3`. The resulting
phase is reduced modulo eight. The mask source is:

```text
$1DC94 + $640*(graphicKind & 3) + 2*(phase & 7)
```

`DrawBombFragment` calls `ClearSpriteSilhouette` for nine rows, clearing
all four display planes beneath the shape. Thus these pieces are masked
dark silhouettes, distinct from the ball-mode sprite graphic table.

Before each movement step, `RestoreBombFragmentAndCheckPlayer` uses the
saved framebuffer and previous coordinates to restore the old fragment
and check contact. It tests **`D3`, the first collision-bitmap result**.
A first body hit sets `BonusPlayerHit`, selects reaction move `$11` or
`$12` from velocity direction and fighter facing, requests sound `$11`
with a delayed repeat, and reverses both fragment velocities. It does not
immediately delete that fragment. New spawning stops after the hit, while
existing objects continue until the foreground failure sequence can end.

## Recovered boundaries and validation

| Code range, end exclusive | Recovered bytes |
| --- | --- |
| `$C92E..$C992` | 100 |
| `$C99E..$CB60` | 450 |
| `$CBFC..$CCF2` | 246 |
| `$CDDA..$CE36` | 92 |
| `$CE46..$CF84` | 318 |
| `$CFCC..$D284` | 696 |
| **Total** | **1,902** |

The intervening dispatch pointers, column data, fuse pointers, explosion
poses, spin steps and velocity tables remain data. Each range was tested
through IRA, the existing source finishing/memory-rotate steps, and vasm
with `-no-opt -Fbin`; the complete resulting image matched the reference.
The current R5 verification record is the authoritative package-level check.

The strongest distinctions for further emulation work are the two update
clocks, increasing slot order, state-versus-flags separation, the reuse of
the second collision bitmap for kicking, and byte-level initialization
quirks. The bomb bonus should not be reproduced by changing only the
ball game's sprite graphics.
