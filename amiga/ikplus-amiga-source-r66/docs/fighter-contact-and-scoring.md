# Fighter contact, hit reactions and scoring

This chapter follows one possible hit from the current fighter poses to the
visible reaction and score changes. It describes the normal fight contact
path. Bonus-game collision code uses different masks and rules.

## 1. Contact is tested after the frame is published

One normal fight pass updates the fighters, draws their current poses, publishes
the frame, and only then calls `CheckAllFighterContacts`.

A successful contact therefore does not immediately replace the target's
visible pose. The contact code selects a reaction move. A later animation
update loads that move's first pose.

```text
published fighter poses
    → test six directed attacker/target pairs
    → test one attack against target geometry
    → commit hit state and score
    → select target reaction move
    → later animation update draws the reaction
```

## 2. Pair geometry

`ClassifyFighterPairGeometry` receives two fighter slots:

- `D2`: acting fighter;
- `D1`: other fighter.

The routine builds one body-reference X value for each fighter:

```text
facing 0: X + 12
nonzero facing: X + 28
```

The subtraction is byte arithmetic. Its sign supplies the side bit. The two
facing bytes supply the low two bits. With normal facing values 0 and 1, the
result is a geometry code from 0 through 7.

The same routine stores:

- the magnitude of the wrapped signed-byte X difference; and
- that magnitude divided by four.

The AI and context-input code use these distance values. Contact code uses the
geometry code for facing formulas, hit class and two special target-shape rules.

## 3. Ten visible poses can attack

The contact pass does not ask whether the move has the `THREAT` flag. It asks
whether the attacker's **current pose ID** appears in `AttackPoseIds`.

| Attack index | Pose | X offset | Lane mask | Width | Class 1 score | Class 2 score |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 0 | `$0E` | 34 | `$30` | 7 | 100 | 200 |
| 1 | `$10` | 32 | `$20` | 6 | 400 | 800 |
| 2 | `$12` | 30 | `$30` | 6 | 200 | 400 |
| 3 | `$14` | 23 | `$10` | 5 | 400 | 800 |
| 4 | `$15` | 26 | `$0C` | 5 | 200 | 400 |
| 5 | `$1B` | 21 | `$20` | 6 | 500 | 1000 |
| 6 | `$20` | 34 | `$03` | 4 | 200 | 400 |
| 7 | `$43` | 33 | `$20` | 6 | 1000 | 1000 |
| 8 | `$45` | 28 | `$20` | 6 | 400 | 800 |
| 9 | `$44` | 0 | `$20` | 6 | 1000 | 1000 |

The score bytes are packed BCD hundreds. For example, `$02` means 200,
`$04` means 400, and `$10` means 1000.

Each attack also has separate tables for:

- floating-award graphic;
- target recovery time; and
- reaction descriptor.

Round points, numerical score, floating graphic and recovery time are separate
values. A two-point hit does not always double the numerical score.

## 4. The contact pass tests six directed pairs

The fixed order is:

```text
2 → 0
2 → 1
1 → 0
1 → 2
0 → 1
0 → 2
```

Before testing any pair, the routine copies all three pose-hold counters to a
snapshot and clears the three per-pass attacker-hit flags.

For each pair it requires:

1. the attacker pose is one of the ten attack poses;
2. the saved hold counter passes the signed `< 2` test;
3. the target hit class is zero; and
4. at least one enabled contact lane passes the reach test.

Normal hold counters are 0 through 120. Therefore only 0 and 1 pass in normal
state. This stops a held attack pose from awarding another hit on every fight
pass.

A nonzero target hit class means the target is already in a hit reaction. The
pair is skipped. The attacker's own hit class is not a matching rejection gate.

After a successful hit, a small table changes the pair cursor before the common
decrement. This preserves the intended pair order and prevents the successful
branch from testing every later pair. One contact pass can commit at most two
hits.

## 5. The target pose selects a contact shape

`TargetPoseContactShapes` maps the target's visible pose to a contact-shape ID.

- `$FF` rejects the target pose.
- A valid shape selects six coarse-X anchors.
- `$80` in one of those six entries means that lane is absent.

These are geometry tables. They are not sprite masks and do not alter the
visible artwork.

Two special substitutions happen before lane testing:

1. target pose `$20` normally maps to shape `$17`; attack index 2 substitutes
   shape `$23`;
2. target pose `$1A` maps to shape `$13`; pair geometry 0 or 7 substitutes
   shape 0.

Changing the shape does not prove that a hit occurred. An enabled lane must
still pass the horizontal reach test.

## 6. Lane and reach testing

Each attack has a six-bit lane mask. Lanes are visited in this order:

```text
lane:  0   1   2   3   4   5
bit:  $20 $10 $08 $04 $02 $01
```

A disabled lane skips the target anchor lookup.

The attack anchor is:

```text
facing 0: attack X + attack offset
nonzero facing: attack X + 40 - attack offset
```

The target anchor uses the same normal/mirrored form with the selected target
shape's lane offset.

Let `A` be the attack anchor, `T` the target anchor, and `W` the attack width.
The four facing-pair values calculate:

```text
0: A - T + W
1: A - T
2: T - A
3: T - A + W
```

The arithmetic is byte arithmetic. A result with the sign bit set rejects the
lane. Otherwise the lane succeeds when the zero-extended result is at most
`W`. Both endpoints are included.

The first successful lane commits the contact. Later lanes are not tested for a
second award.

## 7. Hit class

After reach succeeds, pair geometry selects hit class:

```text
geometry 1 or 6 → hit class 2
all other normal geometry values → hit class 1
```

Hit class is also the round-point increment: one or two points. It selects the
class-specific score, floating graphic and recovery table entries.

This class decision is separate from target-shape selection. For example,
shape `$13` is replaced by shape zero for geometry 0 or 7, while hit class 2
uses geometry 1 or 6.

## 8. Committing a hit

`CommitFighterContact` performs these steps in order:

1. store the target hit class;
2. store the pending round-point increment;
3. set target-indexed floating-award state and position;
4. load the difficulty-dependent secondary wait;
5. clear the score-award latch;
6. select and mark the attacker;
7. add the packed-BCD numerical score;
8. add the round points and redraw pips;
9. initialize the target reaction move.

Interrupts are not disabled around this sequence. The stores have a program
order, but they are not one atomic transaction.

## 9. Reaction descriptors

The reaction table has four bytes per attack. The two facing bits choose one
byte.

```text
bit 7        → enable the extra hit burst
low 7 bits   → reaction move ID
```

Reaction setup clears target hold, reversal, frame and recovery latches. It
keeps the target's current pose, X, facing, threat flag and hit class. The first
pose of the reaction is loaded on a later animation update.

## 10. Round points and six pips

`AddRoundPointsAndDrawPips` adds the pending byte increment to the selected
fighter's round-point byte.

The addition wraps as a byte. A signed comparison then replaces results
`$07..$7F` with 7. High-bit values are not clamped by that comparison.

Exactly six pip cells are drawn. Stored values 6 and 7 both fill all six cells.
The next round-completion check treats stored values 6 or 7 as finishing values.

Round points are not the numerical score.

## 11. Numerical score

`AwardScoreAndDrawDigits` uses packed BCD.

`PendingScoreHundredsBcd` represents hundreds of points. The routine:

1. adds the award to the two-byte round score;
2. starts a separate BCD carry chain for the first two bytes of the fighter's
   three-byte total score;
3. leaves the final two decimal digits of the total unchanged; and
4. redraws six HUD digits in both framebuffers.

Leading zeroes are blanked, but the sixth digit is always drawn. A nonzero
`ScoreAwardLatch` skips both arithmetic and drawing. The pending award byte is
not cleared by the routine.

`AwardScorePreservingPendingState` temporarily saves the pending award and
latch, calls the normal routine, and restores those two bytes. It does not undo
the accumulated score.

## 12. Important distinctions

Keep these values separate when reading the source:

| Value | Meaning |
| --- | --- |
| Move ID | Selects an animation sequence |
| Pose ID | Selects visible fighter artwork and pose-dependent tables |
| Attack index | Selects one row of the ten attack tables |
| Contact-shape ID | Selects six target anchors |
| Pair geometry | Encodes side and facing relationship |
| Hit class | Selects one- or two-point consequences after reach succeeds |
| Round points | Integer count used by pips and round completion |
| Numerical score | Packed-BCD score used by HUD and standings |
| Floating award | Separate temporary graphic and timer |

The detailed research reports retain the runtime witnesses and unsuccessful
setups. This chapter gives the current code contract rather than the history of
how it was established.
