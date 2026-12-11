# Native input route to both bonus modes

This chapter derives a repeatable input scenario from the reconstructed
instructions: start two human players with F2, then hold Up without fire on
both controllers. The purpose is to reach the shield and bomb bonuses through
ordinary game progression while observing unresolved state. The argument
below is **static evidence and an expected execution path**. It does not, by
itself, establish that a native run completed that path.

R19 has now measured this route: the two-human run reaches the first shield
setup at elapsed frame 4,398; continuation with Up reapplied reaches bomb entry
4,209 frames later. Both human-control flags remain set. The full traces and
the longer continuation are described in [native-runtime.md](native-runtime.md).
Restoring a snapshot resets the external joystick positions in this core, so
the continuation script explicitly reapplies both Up inputs at frame zero.

Addresses are hexadecimal runtime addresses. The instruction evidence is in
[ikplus.asm](../source/ikplus.asm), with the existing
[input-sampling](input-sampling.md), [round-outcome](round-outcome-contracts.md),
[fighter-contact](fighter-contact-contracts.md),
[ball-bonus](ball-bonus-contracts.md), and [bomb-bonus](bomb-bonus.md) contracts.

## Start and controller mapping

F2 has Amiga raw key position `$51`; the translation table at `$1ADE` maps it
to game command `$3C`. The ordinary handler at `$69E2` starts two humans.
Input acceptance has timing gates, so verify that bytes `$609/$60A` both
become 1 and `$60B` remains 0 before treating the session as established.
The restart follows the game's own initialization path, including the
session clear at `$77C6`.

`ReadJoystickPorts` at `$1B5E` reverses the physical-port order when storing
the player bytes. In the vAmiga API used by the local runner:

| Native controller | Amiga register | Game slot | Sampled byte |
| --- | --- | ---: | --- |
| `controlPort2.joystick` | `JOY1DAT` | 0 | `$850` |
| `controlPort1.joystick` | `JOY0DAT` | 1 | `$851` |

Use `GamePadAction::PULL_UP` on each controller and leave fire released.
These are controller events, not writes to the game's input bytes. The
native API queues joystick commands; the synchronous runner must service
the emulator command queue before advancing execution. The API and event
dispatch are in the pinned [vAmigaWeb source](https://github.com/vAmigaWeb/vAmigaWeb/tree/42bdfa2f70c0f1a34d6bad74a378c021cf04e42a/Core).

## Why Up is suitable

The sampler represents inactive directions with set bits and pressed fire
with a set bit. Up without fire therefore produces `$0E`. All four stored
fight maps at `$6E6C/$6E8C/$6EAC/$6ECC` map that index to move `$01`,
independent of facing, remembered turns, and the nearby-opponent context.

Move `$01` uses the decimal pose sequence `5,22,23,22,5,0` at `$9E36`.
None occurs in the ten recognized attacking poses at `$74B0`:
`14,16,18,20,21,27,32,67,69,68`. The normal hit-reaction moves
`$11/$12/$13/$1F/$26/$27` and recovery moves `$23/$24/$25` also contain
no recognized attacking pose. Holding Up is therefore expected to leave
both humans' ordinary-round attack scores at zero, even if the computer
hits them. Down is unsuitable for this particular scenario: its move `$05`
includes decimal pose 32, which is an attack.

Every nonzero translated request is remembered at `$6E3E` in
`FighterLastNonzeroRequests`, `$820..$822`. Holding Up refreshes the human
entries to 1 after every new-round reset. This matters because certain tied
results check inactivity from `$5EF8`: zero remembered requests can remove
an individual human, or return two idle humans to the title. A physical
input that translates to zero would not satisfy this requirement.

## Why tied humans continue

The round sorter compares round points `$7D2..$7D4`, then the two parallel
round-score arrays `$843..$845` and `$846..$848`. It does not compare total
scores. Equal keys preserve original slot order.

If the computer scores and both humans remain at zero, the humans tie for
second and third. Their ranked-human mask is 3; the outcome table selects
`$5CD7+3 = $5CDA`, containing `$63`. Its low three bits retain both lower
ranked humans. If all fighters remain tied, their stable ordering gives
ranked-human mask 6, and `$5CE5+6 = $5CEB` contains `$97`, retaining both
humans. The inactivity condition is avoided by the nonzero remembered
requests. The round can end on the computer's six points or the ordinary
timer at `$6200..$6238`; the scenario does not require a human to win.

Bonus awards may make total scores unequal. `AdvanceRoundCycle` clears
both round-score arrays, round points, and remembered requests at
`$6260..$626C` before the next fight, so those bonus awards do not break the
next ordinary-round tie. The held controllers then supply new requests.

## Shield, then bomb

Session initialization clears `RoundsSinceBonus` (`$84D`) and
`NextBonusIsBomb` (`$6A4`), then calls `AdvanceRoundCycle` at `$783E`.
The counter increments at `$6334`; equality with 3 selects a bonus at
`$6356`, resets the counter, and toggles `$6A4`. The BCD round number
`$7CF` advances on these cycle transitions, including bonus selections.

| Cycle result | Round byte | `$84D` | Mode |
| --- | --- | ---: | ---: |
| Initial fight | `$01` | 1 | 1 |
| After first fight | `$02` | 2 | 1 |
| After second fight | `$03` | 0 | 5, shield |
| After shield | `$04` | 1 | 1 |
| After next fight | `$05` | 2 | 1 |
| After following fight | `$06` | 0 | 7, bomb |

Both bonuses visit human slot 1 before slot 0. Neither their ordinary
failure paths nor their finish routines clear the human-control flags.
Shield finish selects mode 1 at `$B8F6`; dispatch then advances the cycle
at `$0BB4`. Bomb finish does the same at `$C7BC/$0BD2`. Consequently,
holding Up across bonus failures is expected to permit continued progress.

## Evidence to record in the native run

Record mode `$678`, human flags `$609..$60B`, points, round-score arrays,
remembered requests, round `$7CF`, bonus counter `$84D`, and next-bonus
selection `$6A4`. During each human shield turn, the known writer `$B7A6`
should store 3 to unresolved byte `$8DA`.

For a longer uninterrupted session, also record word `$92E`, the random
lookup cursor. The first indexed read at `$788E` addresses `$62C/$62D`
when the cursor is `$8DD0/$8DD1`, and `$8DA/$903` at `$907E/$90A7`.
Reaching those values naturally would extend the existing
[synthetic random-read evidence](unresolved-low-state.md). Such generic
memory reads establish dependencies, not a dedicated gameplay meaning
for the unresolved fields. Runtime observations must be reported separately
from this static progression argument.
