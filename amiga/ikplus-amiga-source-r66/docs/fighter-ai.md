# Computer fighter: target and move selection

This chapter explains how a computer-controlled fighter chooses a target and
starts a move. It describes the current source contract. The detailed table
and register derivations remain in
[AI table contracts](ai-table-contracts.md) and
[AI runtime contracts](ai-runtime-contracts.md).

The controller is table driven. It does not reason about named martial-arts
techniques. It combines target state, pair geometry, distance, difficulty and
shared random bytes to select a **move ID**. The normal fighter animation code
then turns that move into poses, X steps and frame flags.

```text
may choose now?
    -> choose target
    -> classify pair geometry
    -> respond to a threat, or test initiative
    -> choose a move ID
    -> initialize the normal move/animation state
```

A move ID is not a pose ID. See
[human input, moves and animation](fighter-input-and-animation.md) for the
shared move engine and flag meanings.

## Main entries

| Address | Label | Purpose |
| --- | --- | --- |
| `$2890` | `ConfigureTickDrivenAiSettings` | Set AI parameters for a title/presentation path. |
| `$6F04` | `ConfigureAiForRound` | Set response, initiative and target parameters for a round. |
| `$6F42` | `SelectComputerOpponent` | Choose one target slot. |
| `$6FF0` | `UpdateComputerFighterControl` | Main decision entry for one fighter slot. |
| `$705C` | `EvaluateComputerOpponentThreat` | Try to react to a target's threat phase. |
| `$7160` | `CheckAiIdleInitiative` | Apply the idle shortcut before initiative. |
| `$7176` | `TestAiInitiativeThreshold` | Decide whether to act proactively. |
| `$719E` | `SelectAiProactiveMove` | Choose a move from target, geometry and distance. |
| `$727E` | `StartComputerSelectedMove` | Pass the selected move to the shared animation setup. |
| `$73DE` | `RandomAiChoiceIndex` | Select a bounded move-list index. |

Labels inside the decision chain name internal stages. They are not all
independent, register-preserving subroutines.

## 1. When may the computer choose a move?

`UpdateComputerFighterControl` first rejects cases where no AI decision should
run:

- Outside normal fight mode 1, `ComputerControlOutsideFight` must be nonzero.
- A human-controlled fighter returns without an AI choice.
- A non-idle active move can change only when its current animation entry has
  transition bit `$10`.

The controller chooses a target and refreshes pair geometry before the last
move-timing test. If no new move is allowed, the normal outer loop still
advances the current animation afterward.

## 2. Round parameters

The controller uses three separate bytes:

| Field | Meaning |
| --- | --- |
| `AiResponseDifficulty` | Selects thresholds for reacting to threat phases. |
| `AiInitiativeDifficulty` | Selects the proactive-action threshold. |
| `AiTargetTableBias` | Selects one of two target-table views in one-human play. |

At round start, response and initiative both begin with
`FightDifficultyIndex`. The code indexes three eight-byte tables with:

```text
RoundNumberBcd AND 7
```

The round byte is packed BCD. This is not decimal round number modulo 8. A
zero response or initiative override keeps the copied global difficulty. A
nonzero byte replaces it. Negative selector bytes have special gate behavior,
explained below. Target bias is always copied and is either 0 or 6.

The title presentation has another setup routine. It fixes global difficulty
at 5, uses live tick bits to select target bias and response level, and sets
initiative level to 5. The tick is read twice; it is not latched once.

## 3. Choosing a target

Input is `ActingFighterSlot`. Output is `OtherFighterSlot` and the same slot
number in `D1.W`.

### Zero or two human fighters

Two three-byte tables name the two nominal opponents for each acting slot.
The code compares their **round-point bytes**, not their packed-BCD scores and
not their distances. The larger signed byte wins. A tie keeps the first
candidate.

If the chosen target already has a nonzero hit class, one table lookup replaces
it. The replacement is not checked again. The code also does not exclude the
acting fighter from that remap, so the exact table behavior must be preserved.

### One human fighter

The ordinary one-human index is computed with byte arithmetic:

```text
actingSlot + 3 * HumanControlledFighters[1] + AiTargetTableBias
```

Bias 0 and bias 6 select different six-byte views. The primary and fallback
views overlap in memory. If the primary target has a nonzero hit class, the
same index selects one fallback target. That fallback is not checked again.

This is table-based target selection. It is not a nearest-fighter search.

## 4. Responding to a threat phase

Frame flag `$40` is copied into `FighterThreatPhaseFlags`. It means that an
animation entry is in a threat phase. It is **not** proof of contact and it is
not hit permission.

A threat response requires all of these:

- the selected target has a nonzero threat byte;
- the target's pose-hold count is below 4; and
- quarter-distance `q` is below 9.

The target's active move then indexes a response-class table. A negative class
skips threat response and enters the initiative gate.

Moves `$02`, `$05` and `$06` first use a restricted response test. If it
accepts, the low two random bits select one of four row entries. If that test
fails, or for other nonnegative classes, the general response uses a new random
byte and can select one of eight entries.

The response row is:

```text
foldedGeometry = geometry                    when geometry < 4
foldedGeometry = (geometry AND 3) XOR 3       otherwise
row = 2 * foldedGeometry + responseClass
index = (8 * row + choice) AND $FF
```

For normal classes 0 and 1, this stays inside the eight-row response table.

## 5. Initiative and proactive moves

No threat, or a target hold count of at least 4, enters the idle route. If the
acting fighter's idle counter is at least 48, the controller chooses a
proactive move without the initiative random test.

Other failures—such as a distant threat, a negative response class or a failed
general response—enter the initiative gate directly. They do not test the idle
counter first.

At the initiative gate:

- a negative selector returns without drawing a random byte;
- selectors 0..5 draw once; and
- the controller proceeds when the random byte is at least the selected
  threshold.

This order differs from the response gates. Both response gates draw first and
only then check whether their selector is negative.

After initiative succeeds, selection follows this order:

1. If the target is already reacting, choose from a 12-entry list.
2. Otherwise inspect pair geometry.
3. Use quarter-distance `q` to select a list or row.

| Geometry | Distance | Choice source |
| --- | --- | --- |
| Facing away | `q < 8` | Close 12-entry list. |
| Facing away | `8 <= q < 12` | Fixed move `$0E`. |
| Facing away | `q >= 12` | Far 12-entry list. |
| Facing toward | `q >= 10` | Far 12-entry list. |
| Facing toward | `q < 10` | One row of the close-range table. |

The close-range table has nine rows of twelve move IDs. `q=0` and `q=1`
share row 0; `q=2..9` select rows 1..8. Global difficulty limits the usable
prefix to 12, 10, 8, 8, 6 or 6 entries.

## 6. Bounded random choice

`RandomAiChoiceIndex` receives a positive bound in `D1.B`. Known callers use
6, 8, 10 or 12.

The helper:

1. draws one random byte;
2. tests `sample AND 31` against the bound;
3. if rejected, tests the **same** sample `AND 15`; and
4. only after a second rejection draws again.

It returns the accepted index in `D1.W` and restores the caller's complete
`D0.L`. A simple remainder operation would change both selection and shared
random-stream consumption.

## 7. Starting the selected move

The selected byte is stored briefly in `FighterRequestedMoves[actingSlot]`.
`SelectRequestedFighterMove` initializes the active move and its animation
cursors. The controller then clears only the request byte.

The active move remains. No pose is loaded or drawn until the later animation
update. A zero request can also cause the animation setup to select idle
variation `$20` before the request is cleared.

## 8. Important table overlap

The response-class lookup does not check the active move against the 41 defined
move streams or against the response-table length. Bytes beginning at `$72F8`
have two uses:

- proactive move-list entries `$19,$1B,$1A`; and
- response classes for active moves `$26,$27,$28`.

Move `$28` can have threat bit `$40`, so its class lookup reads `$1A`. That
class makes the byte-sized response calculation leave the normal 64-byte grid.
Some resulting bytes are instruction bytes, but the controller reads them as
move requests. Some requests are above the defined maximum move `$28`.

This overlap is part of the retail program and must not be clamped or repaired
in a byte-preserving reconstruction. The exact byte paths are established. A
particular visible effect or its frequency in normal play is not established.
See [AI table contracts](ai-table-contracts.md) for the full address and alias
tables.

## Limits

The source establishes branch order, table indexes, thresholds and state
changes. It does not establish an original martial-arts name for every AI-only
move. Numeric move IDs remain numeric where the game does not supply a safe
name.

This editorial pass adds no gameplay capture. Historical experiments and
bounded analyses remain in their detailed reports and in the separate evidence
baseline.
