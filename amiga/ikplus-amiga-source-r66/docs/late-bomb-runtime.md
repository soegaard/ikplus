# R24: late bomb waits, early explosions and a successful turn

R24 observes a complete 32-bomb turn through ordinary joystick input in the unchanged native observation runner. The defender survives, the ten object slots drain, and player slot 1 receives 5000 points. Separate before/after captures also establish the count-27 wait change and the first early-fuse explosion.

These results extend the static contracts in [bomb-runtime-contracts.md](bomb-runtime-contracts.md) and the shorter R23 survival attempts. They do not change the game's instructions, data, code boundaries or native input handling.

## Evidence and checks

The campaign retains nine captures under `runtime/late-bomb-evidence`. Seven restore the original `bomb-entry.vasnap`; two restore the authenticated final snapshot of an earlier capture. Each uses the same immutable observation runner as R21–R23, with SHA-256:

```
e563674989e4f686995dc50fa5f91ebe88427d70a23bbc9747c0e616121455ae
```

The scripts contain ordinary joystick events. Planning experiments are not evidence for the results below. One incomplete first attempt at `success-ready` remains under `runtime/late-bomb/rejected`; the successful replacement is the canonical capture.

The offline validator is `tools/analyze-late-bomb-runtime.py`. Its generated output is [late-bomb-runtime.json](late-bomb-runtime.json). It checks the following evidence together:

- The canonical run plan, invocation metadata, immutable runner hash and exact delivered input prefix.
- Complete normal, instruction-dispatch and narrow physical-watch streams.
- The original checkpoint or declared parent's snapshot, including the continuation's starting frame and PC.
- Fourteen pinned instruction bodies, the score-offset table and the unchanged 10,020-instruction listing layout.
- The saved Chip RAM, PC and all sixteen data/address registers decoded independently from the vAmiga 4.3.6 snapshot format.
- Boundary-specific state, instruction-dispatch counts and before/after comparisons.

The generated report is an output of this process; it is not read as evidence. Recheck the retained report without emulation:

```sh
python tools/analyze-late-bomb-runtime.py --check
```

Fresh replay directories may contain a dependency-closed subset selected with the replay tool's `--only` option. Their semantic report includes only the available comparisons. A locally rebuilt runner may have a different binary hash; the report identifies that replay separately while keeping all input, frame, dispatch and saved-state checks. The retained observations always require the recorded immutable binary identity.

The nine captures contain 29,298 emulated frame advances and 386,567,062 instruction dispatches in total. These are workloads from repeated experiments, not unique time in one playthrough. The zero-frame continuation still executes one instruction. All nine narrow physical-watch captures are complete, with zero target transfers and no dropped records. That watcher does not monitor the bonus-object arrays.

| Capture | Starting state | Frame advances | Terminal preinstruction PC | Established observation |
| --- | --- | ---: | --- | --- |
| `late-wait-before` | Original bomb entry | 3642 | `$CB14` | Birth 27 copied wait 2 before the base clear |
| `late-wait-after` | Previous capture | 0 | `$CB18` | One instruction changed the base from 2 to 0 |
| `zero-initial-wait` | Postclear capture | 64 | `$CA7A` | Birth 28 copied wait 0; the previous parent reloaded live base 0 |
| `early-explosion-before` | Original bomb entry | 3746 | `$CC44` | Parent 0 has phase 26 and saved middle wait 0 |
| `early-explosion-after` | Original bomb entry | 3746 | `$CC4A` | The call returned with parent state 5 and three new fragments |
| `success-ready` | Original bomb entry | 4222 | `$C6C8` | 32 births, completion set, no hit, all ten slots drained |
| `award-before` | Original bomb entry | 4222 | `$C6D8` | Pending BCD `$50`, cleared award latch, score still 0 |
| `award-after` | Original bomb entry | 4222 | `$C6DC` | Player 1 now has 5000 points |
| `turn-finish` | Original bomb entry | 5434 | `$C7C2` | Both turns finished and ordinary mode restored |

A breakpoint stops before its named instruction. For example, `early-explosion-before` establishes admission to the call at `$CC44`; `early-explosion-after` and its coverage establish that the call executed and returned.

## Birth 27 retains an initial wait of two

The first arrival at `$CB14` has these values:

| Field | Address or source | Value |
| --- | --- | ---: |
| Successful birth count | `$69C` | 27 |
| Selected parent | `D1.W` | 0 |
| Parent flags | `$70B` | 1 |
| Parent state | `$747` | 1 |
| Copied parent wait | `$75B` | 2 |
| Global wait base | `$8D7` | 2 |
| Completed scan cursor | `$6A1` | 10 |

The selected parent comes from `D1.W`. The global object cursor has already reached 10 because spawning follows the entire slot scan.

The parent has already received its wait through `$CA74`. The global base clear has not yet executed. Dispatch coverage contains 27 successful birth increments, 27 wait copies, 23 base subtractions and zero dispatches of `$CB14`.

The `late-wait-after` continuation restores this exact snapshot and stops at `$CB18`. It executes only the `CLR.B` at `$CB14`. The global base is now 0; the same parent's copied wait is still 2. There is no intervening allocation.

This distinguishes two operations that a higher-level rewrite could accidentally combine. Birth 27 copies 2 into its own initial wait, then changes the base used by future allocations and later state transitions. Birth 27 does not start with an initial wait of 0.

## Birth 28 and the live middle-wait reload

The next continuation stops just after the copy at `$CA74`, before `$CA7A`, 64 frames after the postclear checkpoint. It records:

| Observation | Parent 0 | Parent 1 |
| --- | ---: | ---: |
| Role | Existing birth 27 | New birth 28 |
| Flags | 1 | 1 |
| State | 2 | 1 |
| Saved wait | 0 | 0 |
| Fuse phase at `$751 + slot` | 16 | 0 |

The new parent is selected by `D1.W = 1`; the global scan cursor remains 10. The spawn count is 28 and the global base is 0. This establishes a later parent's zero initial wait directly from its saved RAM.

The same continuation executes exactly one `$CB40` reload. Parent 0 moves from state 1 with wait 2 to state 2 with saved wait 0. This matches the source ordering: when the initial wait expires, state 1 copies the **current** global base into the saved middle wait. It does not keep the parent's original initial-wait value.

The fields are separate arrays. The bomb fuse phase is at `$751 + slot`; the shared sprite phase used by fragments is at `$733 + slot`.

## The first early explosion creates three fragments

The first pre-`$CC44` capture selects parent 0. The saved state is 2, the fuse phase is 26, the middle wait is 0, and `MasterVBlankTick AND 3` is 0. Parent 1 is also active in state 2, with fuse phase 9. The global birth count is already 28.

The matching postcall capture stops at `$CC4A` with the same delivered input prefix and original checkpoint. Its changes establish one call to `ExplodeBombIntoFragments`:

- Parent 0 enters state 5, which preserves the central explosion for foreground drawing.
- Slots 2, 3 and 4 become active fragments in state 6. Slot 5 remains inactive.
- Their graphic kinds are 0, 1 and 2; shared sprite phases are 7, gravity is 24 and floor height is 116.
- The three-fragment choice executes once, because the other parent remains active.
- Fragment flag/state stores increase by three; the parent state-5 store increases by one.

This observation occurs before those later fragment slots receive their same-scan movement and spin updates. The stored active-scan count is still 1 even though five flags are now nonzero. The count describes the ordered visits completed so far; it is not an instantaneous count of the live flags.

The successful-turn replay eventually records 26 late-fuse explosion calls and six early-fuse explosion calls. All 32 parents reach fragment creation. There are 22 three-fragment choices and ten four-fragment choices, producing 106 initialized fragments in this particular turn. No bomb-kick commit executes in that replay.

## Completion requires the objects to drain

At the pre-`$C6C8` success gate, the saved state contains:

| Field | Value |
| --- | ---: |
| Turn player and selected scorer | Slot 1 |
| Successful births | 32 |
| Spawning complete | 1 |
| Completed active-scan count | 0 |
| Player hit latch | 0 |
| All ten object flags | 0 |
| All ten object states | 0 |
| Global fuse-wait base | 0 |

The successful replay dispatches the birth increment 32 times, the initial-wait copy 32 times, the base subtraction 23 times and the base clear six times. The six clears belong to births 27 through 32; only the first changes 2 to 0.

The completion store at `$C9A8` executes 164 times before this foreground observation. It is a repeatedly written latch, not a counter of completed bombs. The 32nd birth does not itself set it: a later scheduler call observes the birth limit. The foreground then waits for a completed scan with no active objects and checks that no fragment hit occurred.

Neither the first-hit handler, its hit-latch store nor the failure-reaction entry executes in this successful-turn prefix. The award setup at `$C6C8` is still pending at the captured boundary.

## The award is exactly 5000 points for player 1

The two award captures use the same checkpoint, input script and delivered input prefix. At pre-`$C6D8`, the duplicate-award latch is 0, the pending score byte and message-number byte are both `$50`, and the selected scorer is player 1. `$50` is packed BCD for fifty hundreds.

At pre-`$C6DC`, the helper has returned. The score latch is `$50`, and each of the four round/total score stores has executed once.

| Player slot | Total score before | Total score after | Change |
| --- | ---: | ---: | ---: |
| 0 | 100 | 100 | 0 |
| 1 | 0 | 5000 | +5000 |
| 2 | 12800 | 12800 | 0 |

Player 1's two-byte round score changes from BCD `$0000` to `$0050`, in hundreds. The other round scores remain unchanged. The validator checks valid BCD, the selected player's modular increment and the absence of changes to the other players. It does not interpret `$50` as binary 80.

This pair verifies the award for slot 1. It does not establish a second successful award for slot 0.

## The round returns to ordinary play

The longer `turn-finish` replay uses the same success script and retains the verified scores. It observes one success branch, one completion-award call, two turn-end joins and one player-slot change from 1 to 0.

Player 0 subsequently fails after four births. The final saved state therefore has spawn count 4, completion 0, hit 1 and wait base 40. The whole replay's birth-increment count is 36, combining the successful 32-bomb turn and the later four-bomb failed turn. A terminal spawn byte alone would conceal the first player's success because it is reset for each player.

At pre-`$C7C2`, ordinary game mode 1 has been stored, bomb service is disabled, both collision-mask capture words are clear, and the saved fighting speed is restored. Player 1's 5000-point award remains intact. The exit is established; two successful player turns are not claimed.

## Why horizontal damping remains unvisited

`HalveBonusVelocityX` at `$BF20` still has no observed call in these nine captures. Its only direct caller is `$BE50`. That call requires the shared movement routine to take its floor-reflection path and then find **bit 2, mask `$04`, set in the selected object's flags**.

The audited normal writers establish the following values and transformations:

| Writer family | Flag operation | Representative stores |
| --- | --- | --- |
| Initialization and retirement | Assign 0 | `$BA08`, `$BE72`, `$CACC`–`$CAD8`, `$CDB0` |
| Shield, ordinary balls, bomb parents and fragments | Assign 1 | `$B7B8`, `$C018`, `$CA32`, `$D03E` |
| Ball contact and first bomb kick | Assign `$13` | `$BB24`, `$BC28`, `$D1E4` |
| Alternating-bounce ball | Assign `$31` | `$C0E8` |
| Later ball contact | OR `$10` | `$BB70` |
| Alternating bounce | OR `$30` | `$BE10` |
| Vertical damping completion | AND `$EF` | `$BDDC`, `$BE3C` |

The validator starts with the assignment values and computes their closure under the reviewed OR/AND operations. Every result keeps bit 2 clear. This is an overapproximation: it applies every transformation to every member even where the game would impose an additional condition. Its members are `$00,$01,$03,$10,$11,$13,$20,$21,$23,$30,$31,$33`; none satisfies the horizontal-damping mask.

This is a **bounded static result**. It assumes ordinary slot initialization, valid slot indexing and flag changes confined to the reviewed normal writers. It excludes external RAM changes, injected states and undiscovered aliasing writers. Under those assumptions, more ordinary bomb-survival input cannot supply the missing flag. The result does not assert that the helper is unreachable from every conceivable machine state.

The exact helper remains useful documentation: it arithmetically shifts the signed high byte of X velocity, then rotates the low byte through the carry, thereby halving the combined signed 8.8 value. R24 strengthens the explanation for its lack of ordinary gameplay coverage without manufacturing an execution of it.
