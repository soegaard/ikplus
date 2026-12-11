# Human input, fighter moves and animation

This chapter explains the path from a joystick direction to a visible fighter
pose. It also explains the frame flags and the separate contact test.

The most important distinction is:

```text
joystick code -> requested move -> active move -> stream entry
              -> pose + X step + frame flags
```

A **move ID** is not a **pose ID**. One move normally uses several poses, and
different moves can reuse the same pose artwork.

## 1. The sixteen standard human moves

Directions are relative to the fighter. **Forward** means the way the fighter
is facing; **Back** means the opposite way. The normal and mirrored tables make
screen-left and screen-right swap automatically.

### Without Fire

| Direction | Move | Name |
| --- | ---: | --- |
| Up | `$01` | Jump up |
| Up + Forward | `$02` | Face punch |
| Forward | `$03` | Walk forward |
| Down + Forward | `$04` | Shin kick |
| Down | `$05` | Footsweep |
| Down + Back | `$06` | Stomach punch |
| Back | `$07` | Walk backward |
| Up + Back | `$08` | Reverse punch |

### With Fire

| Direction | Move | Name |
| --- | ---: | --- |
| Up | `$09` | Flying kick |
| Up + Forward | `$0A` | Head butt |
| Forward | `$0B` | Stomach kick |
| Down + Forward | `$0C` | Face kick |
| Down | `$0D` | Reverse footsweep |
| Down + Back | `$0E` | Reverse back kick |
| Back | `$0F` | Back flip |
| Up + Back | `$10` | Double head-kick |

Neutral input requests move `$00` in both Fire states.

The names above come from the game's help screen. They are attached to the
move-table rows in `FighterPoseStream`, `FighterXDeltaStream` and
`FighterFrameFlagStream`.

## 2. The context input map

The game sometimes uses a different map during a nearby threat window. This
is not a separate player mode, and it is not triggered by distance alone.

The context map is considered only when:

1. this fighter's pose-hold counter is zero;
2. the other player-numbered slot has frame-threat byte `$40`;
3. the pair is in facing geometry 1 or 6; and
4. quarter-distance is below 8.

Quarter-distance is:

```text
abs(signed wrapped reference-X difference) >> 2
```

A failed first facing test can try fighter 2. A first opponent that faces the
player but is too far away does not fall back to fighter 2. The fighter-2 test
still uses the threat byte from the first opponent.

When the context map is selected, the forward-side directions keep their
normal meanings. The back side changes:

| Relative input | Without Fire | With Fire |
| --- | --- | --- |
| Up + Back | move `$14` | move `$14` |
| Back | move `$14` | move `$14` |
| Down + Back | move `$06` | move `$06` |

Move `$14` has no confirmed original name. It contains four stationary entries,
all using pose `$13` (decimal 19). “Context move” is therefore a descriptive
name, not a recovered author label.

## 3. Move requests do not draw poses

`TranslatePlayerJoystickCommands` stores a requested move at `$7F3+slot`.
The request is one byte. A nonzero request is also remembered at `$820+slot`.

Later, move setup copies a selected move to `FighterActiveMoves` and reads its
start offset from `FighterMoveStartOffsets`. It initializes the current and
next stream cursors. It does **not** immediately replace the visible pose.
The first pose is loaded by a later animation update.

This separation matters for hit reactions too: reaction setup can select a new
active move while the old pose remains visible until the next update.

## 4. The three parallel streams

The table at `$9E0A` contains 42 boundary bytes. They define 41 moves,
`$00..$28`, plus the final end value 243. Move `m` uses:

```text
start[m] .. start[m+1]-1
```

The same global entry index is used in three streams:

| Address | Source label | Value |
| --- | --- | --- |
| `$9E34` | `FighterPoseStream` | visible pose ID |
| `$9F28` | `FighterXDeltaStream` | signed horizontal step |
| `$A01C` | `FighterFrameFlagStream` | control-bit mask |

A repeated pose ID means exactly the same artwork is drawn again. The X step
and flags can still differ because they are stored in separate streams.

One coarse X unit is two displayed pixels before the drawing offsets. Facing
controls the direction in which the signed step is applied.

## 5. Frame flags

Frame flags control animation and fighter state. They do not replace the
pose-based hit tables.

| Bit | Name | Meaning |
| ---: | --- | --- |
| `$01` | Draw priority | For fighter slots 0 or 1, request drawing last. This is not attack priority. |
| `$02` | Turn | Toggle facing before applying this entry's X step. |
| `$04` | Reversible | A changed human request can start reverse playback. |
| `$08` | Hold | A human can remain on this entry while the request still matches. |
| `$10` | Transition | The sequence can accept a new move at this point when the held-since-start latch is clear. |
| `$20` | Recovery | Enter recovery after applying this entry's step. |
| `$40` | Threat | Mark a threat phase for human context input and AI decisions. This is not hit permission. |

Several bits can be set at once. For example, `$45` means:

```text
$40 threat + $04 reversible + $01 draw priority
```

### Held poses

For a human frame with bit `$08`, the first visit applies its X step. Later
visits keep the same pose and position while the hold count increases, up to
120. The contact pass uses that count: in the ordinary range, hold counts 2
or greater stop the held attack pose from awarding another hit.

## 6. Hitting is a separate pose-based test

The ordinary contact pass does not ask whether frame flag `$40` or `$01` is
set. It first checks whether the attacker's visible pose is one of these ten
attack poses:

```text
$0E, $10, $12, $14, $15, $1B, $20, $43, $45, $44
```

It then checks:

1. the attacker's copied hold count;
2. whether the target is already in a hit reaction;
3. the target pose's contact-shape row;
4. enabled contact lanes;
5. facing; and
6. horizontal reach.

Some target poses map to `$FF`, which means they have no ordinary contact
shape and are skipped by this routine.

Therefore:

- `$40` means the move is in a threat phase, not that it can hit now;
- `$01` changes drawing order, not contact priority;
- the attacker's **pose ID** decides whether the contact pass treats it as an
  attack pose.

## 7. Example: Flying kick, move `$09`

Move `$09` uses:

```text
pose:   5, 22, 69, 69, 23, 5, 0
flags: 45, 40, 40, 41, 01, 00, 10
```

The first four entries carry threat bit `$40`. The actual recognized attack
pose is pose 69 (`$45`), which appears in entries three and four. The first two
threat entries do not use a recognized attack pose.

This is why “threat frame” and “attack pose” must remain separate terms.

## Source locations

- Hardware sampling: `ReadJoystickPorts`, `$1B5E`
- Input translation: `TranslatePlayerJoystickCommands`, `$6D24`
- Context decision: `TestOtherPlayerThreatForContext`, `$6D64`
- Human move maps: `$6E6C..$6EEB`
- Move setup: `SelectRequestedFighterMove`, `$97B0`
- Animation update: `UpdateFighterAnimation`, `$98F8`
- Move boundaries and streams: `$9E0A..$A10F`
- Contact attack table: `AttackPoseIds`, `$74B0`
- Contact pass: `CheckAllFighterContacts`, `$7666`
