# Normal fighter contact and reaction contracts (R10)

The normal contact pass has an ordered, stateful contract: it recognizes an
attacking **pose**, checks an earlier snapshot of its hold counter, checks the
target's **live hit class**, and then tests ordered pose anchors. A successful
lane writes target feedback state, awards the attacker, and initializes the
target's reaction. It also changes which pair the caller will visit next.

R10 makes those gates, arithmetic widths and side effects explicit. This is a
static audit of the pinned retail image, not an observed playthrough. The
reconstruction adds names and comments to already decoded instructions and
does not change image bytes or introduce new code ranges.

All addresses are runtime addresses; subtract `$600` for file offsets. Range
ends are exclusive. The main evidence is the instruction listing in
[ikplus.asm](../source/ikplus.asm), the literal opcode proofs and extracted
tables in [fighter-contact-contracts.json](fighter-contact-contracts.json),
and the reproducible [analyzer](../tools/analyze-fighter-contact-contracts.py).
New annotation text lives in
[fighter-contact-contracts.cnf](../disassembly/annotations/fighter-contact-contracts.cnf).

| Audited operation | Address range | Decoded bytes |
| --- | --- | ---: |
| `CheckAllFighterContacts` | `$7666..$773C` | 214 |
| `ResolveFighterAttackContact` | `$78D2..$7C32` | 864 |
| `AddRoundPointsAndDrawPips` | `$7CCC..$7D38` | 108 |

These ranges contain **302 instructions and 1,186 bytes**. The audit also
checks the complete geometry and forced-move helpers, 37 supporting
instructions, 25 literal opcode proofs, and 26 table regions totaling 530
bytes. The HUD glyph painter has a separate contract; this chapter records
its call sites and preservation boundary without redefining its painter.

## 1. The pair loop snapshots holds, not whole fighters

**What the player sees.** The normal fight caller publishes the completed
frame at `$1E80`, runs contact resolution at `$1E86`, and then invokes pose
sound selection at `$1E8C`. A newly selected reaction needs a later animation
update to load its first pose. The same pass can continue examining fighters
whose live reaction state was changed earlier in that pass.

**How the data is represented.** At `$7676..$7684`, a descending three-slot
loop copies `FighterPoseHoldCounters` at `$802` into
`ContactPoseHoldSnapshot` at `$8FC` and clears all three
`FighterHitThisPass` bytes at `$80E`. The latter flags identify attackers
that connect; they are separate from target hit classes at `$80B`.

Each pair then follows this order:

1. Read its attacker from `$78C0+cursor`. Search attack indexes 9 down to 0
   for that fighter's visible pose. The trailing `$FF` at `$74BA` is not
   searched. The attacker's active move and `$40` threat flag do not enable
   or disable this recognition test.
2. If `$84E` is signed negative, store the recognized attacker slot there.
   This happens before the hold and target gates. Normal-round setup writes
   `$FF` at `$63A4`; the contact pass itself does not reset the byte. The new
   name `FirstRecognizedAttackSlot` describes that limited write contract.
   It does not identify the first scored hit or establish a priority rule.
3. Test the attacker's saved hold count with **signed-byte** `CMPI #2/BGE`
   at `$76E0/$76E4`. Bytes 2..127 reject; 0, 1 and `$80..$FF` pass. The
   ordinary hold domain established by the interpreter is 0..120, so its
   accepted values are just 0 and 1. The high-bit cases describe literal
   arithmetic, not established gameplay states.
4. Store `ActingFighterSlot` and `AttackTypeIndex`, select the target, and
   require its live `FighterHitClasses` byte to equal zero. There is no
   corresponding attacker-hit-class gate.
5. Call the resolver. Clear D0.W/D1.W/D2.W and reread the target's hit class
   at `$771E`. A nonzero result takes the successful-contact cursor path.
   This caller does not depend on a Boolean returned in D0.

The live/snapshot distinction matters even without assigning attack names.
Forced reaction setup clears a target's current hold byte, but does not
change the copy already made at `$8FC`. If that target is later considered
as an attacker, the original snapshot still governs the hold gate. Its
visible pose is also retained until animation advances. These statements
follow the contact and forced-setup stores; they do not claim that every
possible combination of supplied states occurs in play.

### Cursor replacement changes the next pair

The pair cursor starts at 5. Every path eventually performs the common byte
decrement at `$76C0`. A successful contact first replaces the cursor using
the six bytes at `$78BA`; that replacement is **not** already the next index.

| Current cursor | Attacker → target | Next on rejection/miss | Replacement on hit | Next on hit |
| ---: | --- | ---: | ---: | ---: |
| 5 | 2 → 0 | 4 | 3 | 2 |
| 4 | 2 → 1 | 3 | 3 | 2 |
| 3 | 1 → 0 | 2 | 1 | 0 |
| 2 | 1 → 2 | 1 | 1 | 0 |
| 1 | 0 → 1 | 0 | 0 | −1 |
| 0 | 0 → 2 | −1 | 0 | −1 |

With no accepted contact, all six pairs are visited in the order shown. On
ordinary completion, the memory cursor finishes as byte `$FF`.

The analyzer enumerates 32,768 supplied-state cases: three recognition bits,
three representative hold gates, three initial target-hit-state bits and
six independent pair outcomes. The loop permits at most **two commits** in
this domain, with no attacker or target receiving two commits in a single
pass. Its histograms are verification counts, not encounter probabilities.
Pair outcomes are deliberately supplied independently; the enumeration does
not prove that all such outcomes fit one simultaneous set of poses and X
positions.

For example, supplied hits at cursors 4 and 2 yield `2→1` followed by
`1→2`: the second attacker is already marked as hit, but its hit class is
not an attacker gate. If fighter 1 began with hold snapshot 2, the first
reaction clears its live hold yet its later attack is still rejected. Both
traces are saved in the manifest with every visited cursor and gate result.

## 2. Target shapes, geometry and ordered lanes

**What the player sees.** A recognized attack pose can still miss because
the target has no eligible contact shape, because the chosen lane is absent,
or because its anchor falls outside the width interval. Normal fighting
uses these pose-dependent anchors rather than the bonus-round pixel-mask
intersection described in [collision-contracts.md](collision-contracts.md).

**How the data is represented.** The resolver reads attacker slot `$67B`,
target slot `$686` and attack index `$7D0` from RAM. It clears D0.W/D1.W/D2.W
before indexing; it does not validate slot, attack, target-pose or difficulty
bounds, and does not normalize facing bytes. The bounded contact model uses
slots 0..2, attack indexes 0..9, the 73 stored target-map entries and binary
facings. Aliased reads beyond these tables are outside that model.

The target pose selects a byte at `$7544+pose`. Any negative byte rejects at
`$78EC`; the stored absent value is `$FF`. There are two substitutions:

| Initial map result | Additional condition | Shape used | Stored target pose producing that result |
| --- | --- | --- | --- |
| `$17` = 23 | Attack index 2 | `$23` = 35 | `$20` = 32 |
| `$13` = 19 | Geometry 0 or 7 | 0 | `$1A` = 26 |

The first substitution occurs before geometry classification and the second
after it. They change contact-shape selection, not the visible pose. Shape
35 is the final stored six-byte row and is not padding.

### Full geometry and the facing pair have different uses

`ClassifyFighterPairGeometry` at `$7402` forms reference X as `X+12` for
zero facing and `X+28` for nonzero facing, with byte wrapping. For binary
facings, its result is:

`geometry = 4 × [signed-byte(attackerReference − targetReference) ≥ 0] + 2 × attackerFacing + targetFacing`

Equality sets bit 2. This is the sign of a wrapped byte difference, so it
should not be replaced with an unbounded comparison of world coordinates.
The helper also writes absolute signed-byte distance and quarter-distance
scratch, even though this resolver does not use those two distance fields.
`ContactFacingPair` receives only `geometry & 3`; class selection later uses
the complete geometry byte.

The class table at `$72C2` contains zero only at indexes 1 and 6. These
geometries select class 2; the other six select class 1. The class becomes
the ordinary binary point increment, while numeric score, award image and
recovery duration come from independent parallel tables.

### The ten recognized attack poses

| Attack index | Pose ID | Contact offset | Width | Enabled lanes |
| ---: | --- | ---: | ---: | --- |
| 0 | `$0E` | 34 | 7 | 0, 1 |
| 1 | `$10` | 32 | 6 | 0 |
| 2 | `$12` | 30 | 6 | 0, 1 |
| 3 | `$14` | 23 | 5 | 1 |
| 4 | `$15` | 26 | 5 | 2, 3 |
| 5 | `$1B` | 21 | 6 | 0 |
| 6 | `$20` | 34 | 4 | 4, 5 |
| 7 | `$43` | 33 | 6 | 0 |
| 8 | `$45` | 28 | 6 | 0 |
| 9 | `$44` | 0 | 6 | 0 |

These are numeric reconstruction identities, not inferred attack names.
The [original contact-table manifest](fighter-contact-tables.json) preserves
all source arrays; the new manifest crosschecks those bytes and combines
the class-specific awards and four reaction descriptors for each attack.

The loop visits lanes 0 through 5, corresponding to bits
`$20,$10,$08,$04,$02,$01`. It tests the mask before reading the shape row.
The row index is formed with byte arithmetic as `shape*6+lane`; ordinary
shapes 0..35 address the 216 shape bytes without wrapping. A loaded negative
anchor skips the lane. The stored sentinel is `$80`, but the branch would
also reject any other high-bit byte.

The shared bytes `$652`, `$653` and `$67C` are temporary workspace, also
used elsewhere. In this routine they hold intermediate shape/anchor
arithmetic and the lane cursor. They are not persistent per-fighter fields.

## 3. The exact horizontal interval includes equality

Let `A` be the attack anchor, `T` the target-lane anchor and `W` the attack
width. Each anchor is computed as a byte:

| Facing | Anchor formula |
| --- | --- |
| Zero | `u8(X + offset)` |
| Nonzero | `u8(X + 40 − offset)` |

For the four binary facing pairs, the resolver then computes:

| Facing pair | Attacker facing | Target facing | Tested byte delta |
| ---: | ---: | ---: | --- |
| 0 | 0 | 0 | `u8(A − T + W)` |
| 1 | 0 | 1 | `u8(A − T)` |
| 2 | 1 | 0 | `u8(T − A)` |
| 3 | 1 | 1 | `u8(T − A + W)` |

`u8` means reduction modulo 256. The code writes this byte to `$836`,
rejects it if signed negative, zero-extends it, and accepts it when it is
less than or equal to the zero-extended width. The explicit `BEQ` at
`$7A9C` precedes the `BGE` rejection. Both delta 0 and delta `W` qualify.

For the stored widths 4..7, enumeration of all 256 anchor differences proves
a useful equivalent endpoint description: facing pairs 0/2 require
`u8(T−A) ≤ W`, and pairs 1/3 require `u8(A−T) ≤ W`. This equivalence is
checked against the instruction-style delta model; it does not remove byte
wrapping from either calculation.

The complete local contact enumeration uses 10 attacks × 73 target-map
entries × 4 binary facing pairs × 256 relative X bytes, or **747,520
snapshots**. Setting target X to zero represents the relative byte domain;
adding the same byte translation to both positions preserves all differences
used by this model. The analyzer separately checks 4,864 translated examples.

There are 10,251 accepted snapshots, 378,869 mapped snapshots with no passing
lane, and 358,400 rejected map entries. These are counts in an artificial
parameter grid, not measured hit rates. Within this exact domain, attack
index 9 never reaches class 2, although its class-2 table bytes still exist
and remain preserved. That bounded result does not establish whole-program
unreachability under unchecked or nonbinary state.

The first eligible, present lane whose interval passes commits and returns.
The function does not accumulate several lane contacts into several awards.

## 4. One accepted lane commits several kinds of state

**What the player sees.** A contact supplies the target's reaction and
floating-award feedback, while changing the attacker's score and point pips.
The current visible pose is retained until animation runs again.

**How the data is represented.** The commit is ordered; the selected target
and selected scorer are deliberately different. The exact stores and calls
are recorded in the manifest's `reaction_commit` field.

| Order | Writes or calls | Recipient or meaning |
| ---: | --- | --- |
| 1 | Select pending BCD score, graphic selector, recovery byte and display byte | Graphic/timers are indexed by target; display byte is recovery minus 25 |
| 2 | Store hit class and pending point increment | Target gets class 1/2; the shared increment gets the same binary value |
| 3 | Store award attacker slot and X/Y | Target entry receives attacker identity, `u8(targetX+12)`, and Y 121/125/129 for target 0/1/2 |
| 4 | Store secondary recovery wait and clear score latch | Difficulty 0..5 selects bytes 255, 200, 150, 100, 75, 50 |
| 5 | Update foreground selector for nominal attacker 0/1 | Attacker 2 leaves the selector alone |
| 6 | Select attacker as current slot; mark its hit flag | `$80E+attacker` becomes 1 |
| 7 | Call score, then pips | `$7BA0` calls `$7D44`; `$7BA6` calls `$7CCC` |
| 8 | Store descriptor flag, burst X and target request | Descriptor is indexed by `4*attack+facingPair` |
| 9 | Select target as current slot; force its move | `$7C12` initializes the low-seven-bit reaction and returns |

Numeric awards are packed-BCD hundreds and are independent of graphic
selectors. Their arithmetic is covered in
[highscore-contracts.md](highscore-contracts.md). This path explicitly clears
the duplicate-score latch, so the subsequent score call follows its active
path. Pips do not consult that latch.

The descriptor high bit becomes target `HitBurstEnabled` 0 or 1. Burst X is
stored even for a zero enable flag: `u8(targetX+4)`, with another 18 for a
nonzero target facing. The separate drawing helper additionally requires
poses `$28..$2A` before drawing that auxiliary artwork. The flag alone is
not evidence that the effect is already on screen.

The `ANDI.W #$7F` at `$7C02` both extracts the reaction move and clears the
high byte of D0.W. This satisfies `ForceFighterMove`'s word-index contract.
The reaction request is written explicitly before that call. Setup writes
the active move and idle-counter byte, sets both cursors to the reaction's
start, sets the held-since-start latch, and clears reverse, reversible,
pose-hold, turn-input, current/previous frame and recovery-latch state.
It retains pose, X, facing, threat phase and hit class. See
[fighter-control-contracts.md](fighter-control-contracts.md) for the common
initializer and the later animation/recovery gates.

There is no interrupt exclusion around this sequence. The timer assignments
are exact byte writes; they are not an atomic guarantee that a later reader
observes the two timers exactly 25 apart. Active VBlank service can decrement
feedback timers between foreground stores. Its secondary wait begins
decrementing only when the hit-recovery timer was already zero at that
slot's service entry, as detailed in [frame-timing.md](frame-timing.md).

### Register and scratch contracts

The pair pass and resolver have no general register-save prologue. A miss
can still change geometry, shape, lane and anchor scratch; it does not
revert those writes. Score/point/reaction commits begin only after a lane
passes the width test.

On the reviewed successful resolver path, `CurrentFighterSlot` remains the
target, D0.W is the reaction's **start cursor**, D1.W is the reaction move,
D2.W is the target slot and D3.W is the contact width. The active score
helper leaves D5.W zero. A0 is `$814` after forced setup and A1 is `$698`
from the secondary-wait table store. D4, D6, D7 and A2–A6 survive that
reviewed path; the D0–D3/D5 upper words also survive its word/byte operations.
These values are path-specific consequences, not a Boolean API. The caller
correctly reloads the target class instead.

## 5. Point addition and six pip cells are separate limits

**What the player sees.** There are six pip cells. An ordinary two-point
award from five stores seven and displays six filled cells. A zero increment
also redraws the six cells, which is used by round setup at `$6280`.

**How the data is represented.** The literal update is:

`wrapped = u8(oldCount + pendingIncrement)`

`stored = 7 if signedByte(wrapped) >= 7 else wrapped`

The signed clamp at `$7CF4/$7CFA` changes bytes 7..127 to 7. High-bit bytes
`$80..$FF` remain untouched. The six-cell loop also uses a signed-byte
comparison: index 0..5 is filled only when it is less than the stored count.
Consequently high-bit stored counts produce zero filled cells in the
arbitrary-byte model.

| Old count | Increment | Wrapped result | Stored count | Filled cells |
| ---: | ---: | ---: | ---: | ---: |
| 0 | 0 | 0 | 0 | 0 |
| 5 | 2 | 7 | 7 | 6 |
| 7 | 2 | 9 | 7 | 6 |
| 127 | 1 | 128 | 128 | 0 |
| 255 | 1 | 0 | 0 | 0 |
| 255 | 2 | 1 | 1 | 1 |

The first three rows describe ordinary small-count arithmetic; the last
three are deliberate boundary probes without a reachability claim. All
65,536 old-byte/increment-byte pairs are checked, including overflow before
the clamp. Describing the routine as an unconditional unsigned saturation
at seven would change the original behavior.

Slots 0, 1 and 2 use cell origins 0, 10 and 20. Each of six calls draws glyph
`$0C`, choosing filled colors 1/4/5 or empty color 3. The helper writes both
screen buffers. The pip routine preserves all D0–D7/A0–A6 through its own
save mask and the reviewed glyph-helper preservation; CCR is not preserved.
Memory still changes: the count, the screen bytes and `HudTextColor`, which
retains the last cell's chosen color. The pending increment is not cleared,
so another call can apply it again.

## 6. Reproduce and interpret the checks

Run from the reconstruction directory:

```sh
python3 tools/analyze-fighter-contact-contracts.py /path/to/reference.bin --check
```

The reference must be 362,496 bytes, loaded at `$600`, with SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.
Without `--check`, the tool regenerates only
`docs/fighter-contact-contracts.json`. With it, the tool recomputes extraction
and every model and requires an exact match to the saved JSON.

Validation checks complete instruction coverage for the three scoped ranges
and the two supporting helpers, compares every selected instruction byte
with the pinned image, pins the interpretation-bearing opcodes independently
of symbol names, and crosschecks the earlier contact-table manifest. Models
cover 256 attack-pose lookups, 256 hold bytes, 4,096 interval cases, 747,520
contact snapshots, 4,864 common translations, 32,768 ordered pass snapshots
and 65,536 point additions. Digests make the large bounded enumerations
reviewable without embedding hundreds of thousands of rows.

These checks establish local table, arithmetic and gate contracts. They do
not run the whole game, model interrupt interleavings, identify attack names,
or turn arbitrary supplied states into observed gameplay. Ordinary binary
facings and stored map entries are kept separate from the unchecked wider
byte domains. The original score/image discrepancies and out-of-range
possibilities remain preserved.
