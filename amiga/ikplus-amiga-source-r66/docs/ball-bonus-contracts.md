# Ball-bonus scheduling, physics and state contracts (R8)

The ball bonus updates **five physical slots**, but only **four slots contain
balls, take contacts and contribute to completion**. Slot 4 holds the shield.
The scheduler creates at most 64 balls on its initialized path, raises speed
and gravity after each creation, and waits for both a spacing threshold and
a vacancy before declaring spawning complete. A contact marks that ball so
it cannot contact either shield or fighter again during its remaining life.

This guide follows `$B706..$C538` in [ikplus.asm](../source/ikplus.asm), with
small supporting paths in the mode dispatcher, VBlank service and round
transition. Addresses are runtime addresses; range ends are exclusive.
[ball-bonus-contracts.cnf](../disassembly/annotations/ball-bonus-contracts.cnf)
adds 36 semantic labels and instruction-level comments. It introduces **no
new executable ranges and no byte changes**. The reaction bytes at
`$BC5E..$BC64` and kind-toggle bytes at `$BCD4..$BCDC`, corrected to data in
R7, retain that classification.

[ball-bonus-contracts.json](ball-bonus-contracts.json) records the extracted
tables, opcode evidence and bounded enumerations. This is a static audit;
it does not measure timing, simulate collision bitmaps or establish the
visible outcome of unusual RAM accesses. Broader rendering contracts are
in [collision-contracts.md](collision-contracts.md) and
[shared-runtime.md](shared-runtime.md); shield body-art identification is in
[special-poses.md](special-poses.md).

## 1. The foreground turn and the interrupt update are separate

The mode dispatcher calls `EnterBonusRound` at `$0BA4` for game mode 5.
Human player slots are visited in order **1, then 0**. At `$B74A`, a zero
`HumanControlledFighters[slot]` skips that turn. Each admitted turn resets
object slots 0..4 through `InitializeBonusState`, initializes speed to
`$0080`, gravity to 12, count/completion/hit state to zero, and the player's
shield-state byte to 3 (`$B766..$B7B2`). It enables the shield and presents
the introduction before enabling ball updates and spawning.

`ServiceBonusFrame` (`$B93E`) restores the drawing background, updates the
scene message, selects the shield pose, draws the selected fighter and
shield, conditionally filters the floor shadow, and publishes a frame. It
repeats while `SceneHoldVBlanks` is nonzero. It sets `FrameVBlankCounter`
to 20 before the frame wait. This foreground presentation loop is not the
physics clock: the VBlank path calls `DispatchBonusBall` at `$11AC`, subject
to the interrupt service's earlier gates and this routine's own mode-5 and
`BallBonusEnabled` tests (`$BA8E..$BAA6`).

The foreground's outcome gates follow each frame service:

| Stage | Address | Exact condition and action |
| --- | --- | --- |
| `WaitForBallBonusOutcome` | `$B7F4` | Test player-hit first. Otherwise continue until spawning is complete and the counted ball total is zero. |
| `AwardBallBonusCompletion` | `$B80E` | Clear the score latch with the zero count, award packed BCD `$50` hundreds (5,000 points), and show message `$15`. |
| `BeginBallBonusHitReaction` | `$B84C` | Set hit class 1, clear recovery, request the previously chosen move `$11` or `$12`, and force that animation. |
| `DrainBallBonusAfterHit` | `$B874` | Update the reaction while recovery is unset, service presentation, and continue while the ball count is nonzero. |
| `NextBallBonusPlayer` | `$B8AC` | Decrement the player byte; a negative result exits without storing it. Thus the final stored slot remains zero. |
| `FinishBallBonusRound` | `$B8C4` | Wait, clear the presentation and lower scene, disable mask capture and ball updates, and return to mode 1. |

The 5,000-point success condition does **not** count 64 shield deflections.
It checks completion, no remaining counted balls and no player hit. A ball
can leave the admitted area without touching the shield. Likewise, the
post-hit drain does not wait for slot 4, so the shield's continued activity
does not hold up the turn (`$B808/$B8A6`, `$BAD2`).

After the entire bonus returns, `$0BAA/$0BAE` increment
`BallRoundDifficultyIndex` and mask it with 7. Difficulty therefore advances
once for the whole bonus, not once per player. The two admitted players
use the same difficulty but receive separately restarted speed/gravity
ramps.

## 2. RAM layout and selective reset

The shared object fields are ten-byte parallel arrays, not packed records.
X and Y fractions, integers and velocity halves are separated by field
arrays. Their existing base labels are listed in
[bomb-bonus.md](bomb-bonus.md). Ball mode uses indices 0..4 from that shared
storage; it does not give bomb-state values to its four projectile slots.

This pass names the remaining ball-specific scalar and contact fields:

| Address | Name | Representation and use |
| --- | --- | --- |
| `$6A6` | `BallShieldDrawEnabled` | Byte tested by `DrawBonusShield`, separate from slot 4's flags. |
| `$6A7` | `BallFighterContactFlags` | Ten stored bytes; the ball path clears and uses indices 0..3 only. |
| `$6B1` | `BallShieldContactFlags` | Ten stored bytes with the same four-slot use, holding secondary-mask contacts for each ball. |
| `$8D3/$8D4` | `BallSpawnSpeedFraction` / `BallSpawnSpeedInteger` | Split positive speed used for the next spawn and distance accumulation. The fraction precedes the integer in RAM. |
| `$8D5/$8D6` | `BallSpawnDistanceFraction` / `BallSpawnDistanceInteger` | Split accumulated distance; threshold 44 integer units. |
| `$8DD` | `BallShieldView` | Byte selecting the shield graphic layout; initialized turns select 0, 1 or 2 through the pose tables. |
| `$8E8` | `BallRoundDifficultyIndex` | Byte masked to eight settings when consumed and after round advancement. |

`InitializeBonusState` (`$BA02`) clears the requested prefix, inclusive of
the supplied `D1.W` index. Its ten fields are flags, both X-velocity halves,
both Y-velocity halves, sprite kind, gravity, X integer, X fraction and Y
integer. It **does not clear Y fraction, floor, sprite phase, bounce count,
bomb state or drawing pointers**. Turn setup separately clears five saved
framebuffer pointers at `$B73C..$B746`; the spawner initializes the fields
it needs individually.

Two persistent values are easy to lose in a high-level rewrite:

* Turn initialization does **not** clear `$8D5/$8D6`. The next player's
  first spacing wait can inherit the preceding turn's accumulator.
* An actual spawn clears Y fraction and both Y-velocity halves, but writes
  only the **integer** X position (`$C03C/$C052`). A reused slot therefore
  keeps its previous X fraction. Its bounce count also persists. The prefix
  reset clears X fractions at the beginning of an admitted turn, so the
  first use and later reuse of a slot have different histories.

The byte `$8DA` is also written as 3 at `$B7A6`. No functional reader was
established in this audit; it is not renamed as an additional shield-state
field. Scratch `$84A` is used by human-input translation as well as shield
selection; R15 names it `SharedInputCodeScratch` and retains its shared status.

## 3. Contact order, counting and the fifth slot

`DispatchBonusBall` first calls `CheckBonusCollisions` for all four balls,
then clears the active count and updates slots **4, 3, 2, 1, 0**
(`$BAAC..$BABC`). Any nonzero flags byte admits an update. The established
active values include bit 0, but the dispatcher tests the entire byte,
not bit 0 alone.

Slot 4 skips contact handling and counting. Each active ball slot increments
the count **before** physics can retire it (`$BAD6`). Thus a ball retired
in that update can remain in the reported count until the next pass. After
all slots, the routine draws four ball sprites, draws four shadows, and
only then calls the spawner (`$BC4A/$BC50/$BC56`). A newly created ball is
not included in the count or drawings that preceded its creation.

The contact path first tests flag `$02`. If clear, shield contact has
priority over fighter contact. A shield hit replaces flags with `$13`,
negates X velocity, queues sound `$0B` for kind 7 or `$0F` otherwise, and
awards BCD `$01` hundreds to `SequenceFighterSlot` (`$BAF6..$BB46`). The
score wrapper at `$7E18` temporarily clears and later restores the score
latch and pending award; an already nonzero latch does not suppress this
100-point award. Accumulated score changes remain in place.

**Contact suppression lasts for the remaining projectile lifetime.** No
normal ball update clears bit `$02`. Floor processing can clear `$10`,
but `$13` then becomes `$03`, which still suppresses both shield and body
contacts. Retirement clears flags, and a later spawn replaces them with
`$01` or `$31`. This is stronger than a temporary overlap debounce.

The first body contact at `$BB8C` latches `BonusPlayerHit`, which blocks
future spawning and shield selection. It assigns the shield slot:

| Field in slot 4 | Address | Assigned value |
| --- | --- | --- |
| Gravity | `$719` | 36 |
| Floor Y | `$723` | 127 |
| X velocity integer/fraction | `$6FB/$705` | `$0040` for facing 0, `$FFC0` for facing 1: +0.25 or −0.25 coarse units. |
| Y velocity integer/fraction | `$6DD/$6D3` | `$FFC0`, or −0.25 vertical units. |

Slot 4 was already processed at the start of this pass, so these assignments
first affect its **next** physics update. The colliding ball's Y velocity
is zeroed; its X-velocity sign XOR the defender's facing chooses reaction
`$11/$12` through `$BC5E` (`$BBFC..$BC1E`). The `ASL.B`/`ROXL.B` pair brings
the original integer-byte sign into bit 0 before the XOR. Its flags then
become `$13`.

Other balls can still have their first body contact after the player-hit
latch is set. That path negates their Y velocity, requests sound `$03`, and
also replaces flags with `$13` (`$BB64..$BB86`, `$BC24`). It does not launch
another shield or choose a new reaction.

## 4. Split arithmetic and branch order

`AdvanceBallFixedPoint` (`$BCDC`) reloads the slot from
`CurrentBonusObjectSlot`. The integer/fraction pairs represent 16-bit
values modulo 65,536; velocity interpretation is signed 8.8. Gravity is an
unsigned fractional increment. The order is:

1. Add gravity to Y velocity, carrying from its fraction to its integer.
2. Add the updated Y velocity to Y position, again carrying between arrays.
3. Test the zero-extended Y integer against the zero-extended floor byte.
4. If it reaches the floor, reflect the integer and process bounce flags.
   Otherwise, retire when the Y integer is at least 104.
5. Integrate X, then retain only integer X values **3 through 182**.

The signed `BLT/BGE` mnemonics in the position gates do not make position
bytes signed: the preceding clears and byte loads make their word operands
values 0..255 (`$BD32..$BD3A`, `$BE60..$BE6A`, `$BE94..$BEAE`). `CLR.W`
preserves X, so the clear between fractional addition and integer `ADDX`
does not discard the carry.

### Coarse reflection is not a complete fixed-point reflection

At `$BD3E..$BD50`, the new integer is
`(2*floor - Yinteger) & 255`. The fraction is untouched. For example, an
integrated Y of `86 + 64/256` with floor 85 becomes `84 + 64/256`;
reflecting the entire fixed-point value would instead give `83 + 192/256`.
The original coarse-only behavior is preserved.

The Y≥104 retirement test exists **only on the no-floor-crossing branch**.
An integrated Y of 110 with floor 127 retires, whereas Y=130 with that same
floor takes reflection first and skips that Y-retirement test. Normal
ball floors are 85; the shield starts with floor 115 and changes to 127
on a hit. An explanation that simply clamps or kills all Y≥104 would change
the instruction behavior.

### Bounce flag meanings and order

After reflection, the routine negates Y velocity. A nonzero result increments
the retained bounce-count byte and may request floor sound `$03`, but only
when both sound cooldowns are zero (`$BD54..$BD8C`). Then it applies:

| Mask | Action at a floor crossing |
| --- | --- |
| `$08` | Halve Y velocity first. |
| `$20` with `$10` set | Halve Y velocity again, then clear `$10`. |
| `$20` with `$10` clear | Double Y velocity modulo 65,536, then set `$30`. |
| `$10` without `$20` | Halve Y velocity once, then clear `$10`. |
| `$04` | Finally halve X velocity. |

Negation is two's complement across the separated bytes. Halving uses
`ASR.B` on the integer followed by `ROXR.B` on the fraction; it is a signed
arithmetic shift of the entire 16-bit value. For example, raw `$FFFD`
(−3) halves to `$FFFE` (−2), not `$FFFF` (−1). The enumerator checks all
65,536 possible inputs for each helper operation.

The ordinary ball path establishes flags `$01`; its alternating variant
starts at `$31`. The latter alternates floor states `$31 → $21 → $31`.
Contact replaces either with `$13`, whose next floor crossing produces
`$03`. With retirement, the resulting normal-domain flag set is
`$00,$01,$03,$13,$21,$31`. Masks `$04/$08` remain meaningful options in the
shared physics routine, but normal ball spawning/contact does not set them.

`RetireBonusObject` (`$BE6E`) clears exactly flags, X integer and
`BombObjectStates[slot]`. It does not clear the rest of an imagined object
record. The caller still invokes `AdvanceBallSpritePhase` afterward, even
if this physics call just retired the slot (`$BC2E/$BC34`).

## 5. Spawn scheduling and the eight difficulty settings

`SpawnBonusBall` returns immediately after a player hit. Otherwise it tests
the **integer** distance against 44 before changing the accumulator. Below
44, it adds the current split spawn speed and returns, even if that addition
crosses the threshold (`$BF4C..$BF72`). At or above 44, it searches empty
flags slots 3 down to 0. If none is vacant, it returns without accumulating
more distance.

Only a found vacancy reaches the count comparison. Signed byte count<64
creates a ball; otherwise `$BFA2` sets `BonusSpawningComplete`. Initialized
counts stay in 0..64, so this produces 64 creations. Arbitrary byte values
`$80..$FF` would be negative at this comparison; it is not an unsigned,
general-purpose safety bound.

The 64th creation resets distance to zero like every earlier one and does
not itself set completion. A later threshold-qualified call with a vacancy
must latch completion. This ordering explains why success can lag the last
creation and why vacancy checks matter even after the count limit.

Each ball receives the current speed and gravity **before** they are
increased for the next one. Speed begins at raw `$0080` (0.5 coarse X
units), rises by `$0008` (1/32 unit) after each actual spawn, and follows
these original tables:

| Difficulty | Cap fraction at `$C134` | Normal full speed cap | First ball using cap | Alternating-bounce slots |
| ---: | --- | ---: | ---: | --- |
| 0 | `$40` | `$0140` = 1.25 | 25 | None |
| 1 | `$60` | `$0160` = 1.375 | 29 | 3 |
| 2 | `$80` | `$0180` = 1.5 | 33 | 3 |
| 3 | `$A0` | `$01A0` = 1.625 | 37 | None |
| 4 | `$C0` | `$01C0` = 1.75 | 41 | 2, 3 |
| 5 | `$E0` | `$01E0` = 1.875 | 45 | 1, 2, 3 |
| 6 | `$E0` | `$01E0` = 1.875 | 45 | 0, 1, 2, 3 |
| 7 | `$00` | `$0100` = 1.0 | 17 | 1, 2, 3 |

The actual speed gate is “signed integer byte<1, **or** zero-extended
fraction<selected cap”; it is not a general 16-bit saturation operation
(`$C06A..$C09E`). The initialized increments reach each tabulated cap
exactly. Gravity begins at 12, increases by one after each spawn while its
signed byte is below 56, and is first used at 56 by ball 45
(`$C0A2..$C0AE`). Existing balls keep their assigned gravity.

For zero distance, a constant positive raw speed `s` and an available slot,
the scheduler needs `ceil((44*256)/s)+1` calls to reach creation: the extra
call tests the threshold after the final addition. From speed `$0080`
this is 89 calls. After a spawn, the **increased** speed drives the next
interval. Full slots, hit state and service gates can lengthen or prevent
it; these are service-call counts, not promised elapsed seconds.

### Side, height, kind and phase use different selectors

The initial side/height mixture is byte arithmetic:
`ROR8(MasterVBlankTick,4) XOR byte[$18869]`, then add `byte[$1886C]` modulo
256 (`$BFD0..$BFE4`). Its low three bits select
`BallSpawnYChoices = [32,48,64,32,48,64,32,32]` at `$C124`. Its sign bit
selects the side: clear gives X integer 4 and positive velocity; set gives
X integer 182 and negated velocity. Both preserve the reused X fraction.

Later, a separate `RetailRandomByte` call supplies the same low-three-bit
value to **both** initial graphic kind and phase (`$C0B8..$C0CC`). The
random routine's surrounding-memory accesses are documented in
[random-service.md](random-service.md); this audit makes no uniformity
claim for its output.

`BallAlternatingBounceSlotThresholds` at `$C12C` is
`[4,3,3,4,2,1,0,1]`. A slot at or above its difficulty's threshold becomes
the alternating variant: flags `$31`, kind 1, phase 0 and Y of 32 or 48,
chosen by `(tick + byte[$1886F]) & 1` (`$C0D4..$C11C`). The RNG call has
already happened even though this path overwrites its kind and phase.
These are **slot thresholds**, not random percentages; the highest-vacancy
allocation rule and slot lifetimes affect which creations use them.

`AdvanceBallSpritePhase` wraps initialized phases through 0..8. A negative
X-integer byte decrements phase; zero or positive increments it, including
zero X speed. When flags contain `$20` and `(MasterVBlankTick & 7)==0`, the
eight-byte toggle map exchanges kinds 0/1 and leaves 2..7 unchanged
(`$BC64..$BCD2`).

## 6. Drawing and contact consume related but distinct state

The ball sprite and shadow loops visit only slots 3..0. They do not test
flags. Retirement writes X integer zero, allowing existing clipping to
reject the slot's drawing; no new active-flag test is inserted in this
reconstruction. Sprite selection is `$1E2BC + kind*$6E0 + phase*2`, with
eleven rows requested. The loop stores its input framebuffer base in
`BonusObjectPreviousFramebuffers[slot]` (`$C2C6..$C32A`).

The collision pass clears the first four contact bytes in each array and
skips a slot whose saved framebuffer pointer is zero. It restores the old
sprite background, derives current source art/coordinates, and tests
eleven rows against both active masks. Before the first player hit it
also requires pixel X in `[119,270)`; after the hit, that extra window is
bypassed (`$C3A8..$C3C0`). Results are reduced to Boolean bytes independently
from D0 (fighter mask) and D1 (shield/secondary mask).

The shield is a different foreground draw: `$B97A` requires both
`BallShieldDrawEnabled` and nonzero flags in slot 4, requests 23 rows, and
can draw a second adjacent word column for view 1. Normal pose selection
writes the shield's integer X/Y, not its fractions. Once hit state disables
selection, the same slot's physics can move the drawn shield independently.

Input pixel X is `2*Xinteger + (Xfraction >> 7)` and Y is `Yinteger+96`.
The shared painter's destination correction shifts the visible image 32
pixels left of that input X; it must not be applied twice when interpreting
the separate collision eligibility window. Row counts and clipping are
derived in the linked collision/graphics guides rather than inferred from
the source cell's storage stride.

## 7. Shield closure and the pre-turn `$FF` slot alias

During an initialized turn, `SelectShieldPose` consumes a player slot 0 or
1, state 0..6, and facing 0/1. Masking the joystick to four bits discards
fire. The 16-byte input map chooses one of nine table columns. Exact
instruction-width behavior is:

```text
table_index = (9 * old_state + input_category) & 255
next_state = byte[$C4CE + table_index]
if next_state has bit 7 set:
    next_state = (4 * (old_facing XOR 1) + (next_state & 3)) & 255
```

`MULU #9` is followed by `ADD.B` and a byte copy into cleared `D1`; it is
the byte operations, not a later explicit bounds check, that truncate the
index (`$C420..$C430`). The 224 combinations of seven states, two facing
values and sixteen inputs all return states 0..6. This proves closure of
that initialized domain, not validity for arbitrary RAM. Output tables
select shield/fighter origins, view, facing and drawing pose; the complete
seven-row interpretation is in [special-poses.md](special-poses.md).

There is also a proven **earlier caller without the normal slot setup**.
`AdvanceRoundCycle` initializes `SequenceFighterSlot=2` at `$6254` and
decrements through slots 2,1,0 to `$FF` at `$6294/$6298`. Its bonus branch
skips `InitializeFightersForRound`. On entry to the ball mode, `$B714`
calls `ClearBonusPresentation` before `$B730` assigns slot 1. That helper
calls `ServiceBonusFrame` twice, each of which calls the selector.

When `BonusPlayerHit` is zero, the selector zero-extends the sequence byte
and applies **no player-slot mask**. For slot `$FF`, the operand arithmetic
therefore gives:

| Ordinary base plus `$FF` | Aliased address | Access |
| --- | --- | --- |
| `PlayerJoystickCodes` `$850` | `$94F` | Read the low byte of the word `Audio3EffectActive`. |
| `FighterRequestedMoves` `$7F3` | `$8F2` | Read and overwrite the state byte. |
| `FighterFacings` `$683` | `$782` | Read if a relative transition needs facing; overwrite with selected facing. This is a byte of saved framebuffer pointer slot 2. |
| `FighterPoseIds` `$67D` | `$77C` | Write the selected pose into a byte of saved framebuffer pointer slot 0. |
| `FighterXPositions` `$680` | `$77F` | Write the selected coarse X into a byte of saved framebuffer pointer slot 1. |

The shield's own slot-4 integer coordinates and view are written normally.
The later five-longword clear at `$B744` covers `[$77A,$78E)`, erasing all
three pointer aliases before normal ball setup proceeds. It does not clear
`$8F2`. A nonzero `BonusPlayerHit` instead returns before these indexed
accesses, so this is a conditional path, not an unconditional statement
about every bonus entry.

The demonstrated audio writes make `Audio3EffectActive` either `$0000` or
`$FFFF` (`$132A/$15FA`). With initial alias state `$8F2=0`, their low bytes
select input columns 0 or 3; both return state 0. The bounded model checks
those cases, including a second selector call. It does **not** promote
that initial-byte assumption into a whole-program invariant or infer a
particular screen artifact.

This ordering also qualifies the name `ClearBonusPresentation`: it first
writes empty fighter poses, but its subsequent frame services can reselect
poses whenever the hit gate is clear. Treating it as a pure pose-array
clear, or initializing the slot earlier to simplify its contract, would
change the original behavior.

## 8. Reproduction and scope

Run from the project root with the unpacked origin-`$600` reference:

```bash
python3 tools/analyze-ball-bonus-contracts.py /path/to/reference-r2.bin
python3 tools/analyze-ball-bonus-contracts.py /path/to/reference-r2.bin --check
```

The first command writes the manifest; `--check` compares it without writing.
The tool requires the known 362,496-byte SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.
It verifies all **865 decoded instruction rows / 3,434 instruction bytes**
in the audited interval against the image, retains 234 selected opcode
anchors and extracts 15 tables. It enumerates 512 normal spawn-ramp cases,
224 shield transitions, all 65,536 negations, all 65,536 arithmetic halves,
and 192 floor-flag examples. Register-symbol renaming does not affect the
manifest because anchors use addresses, mnemonics and raw bytes.

Internal-stage names such as `ReflectBonusObjectAtFloor`, `FindVacantBallSlot`
and `StoreShieldPoseState` identify verified branches and fall-through
blocks; they are not claims of independently callable APIs. Existing
public entries retain their real contracts: the physics and phase helpers
reload `CurrentBonusObjectSlot`, the negate/halve helpers take `D1.W`, the
spawner consumes global state, and the shield selector consumes the
unmasked sequence slot and related RAM. These routines generally use
scratch registers and nested calls rather than a uniform saved-register
convention.

The audit intentionally stops short of a whole-game simulation. It does
not assign statistical probabilities to the side/height mixture, promise
wall-clock spawn intervals, prove every arbitrary state byte safe, or claim
an observed visual outcome for the pre-turn alias. Those limits preserve
the distinction between exact instruction behavior and runtime evidence.
