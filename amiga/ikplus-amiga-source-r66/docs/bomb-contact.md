# R23: observing the first fragment hit and extending a bomb turn

The new contact checkpoint identifies an actual fragment-to-fighter overlap before the game applies the hit. A second set of ordinary movement schedules extends the first bomb turn to **17 successful bomb spawns** before failure. That is the best result among the tested schedules; the successful 32-bomb finish is still unobserved.

The checked data is in [bomb-contact.json](bomb-contact.json). These eight experiments use the stable local vAmiga runner, core 4.3.6, and the existing `bomb-entry.vasnap`. They use controller input and observation breakpoints only. No game-state edits, register edits, or forced execution addresses are involved.

## The direct contact observation

The first experiment holds Right from the start of the first bomb turn. It stops at **`$CEBE` after 1,528 emulated frames**, immediately before the first instruction of `BeginFirstBombFragmentHit` executes.

By that point, the fragment restoration routine has called `OrBackgroundAndTestSpriteContacts` and received nonzero overlap in D3. It has also tested that `BonusPlayerHit` remains zero. These are the actual gates for an admitted fragment hit. The stop records D3=`$00001800`; the independently decoded snapshot still has `BonusPlayerHit=0`.

The snapshot identifies **fragment slot 6 and fighter slot 1**. The slot number comes from the saved `CurrentBonusObjectSlot` byte at `$06A1`. The raw contact helper uses scratch registers, so a register that held the slot before that call is not treated as the slot identity afterward.

| Observed field | Address | Value at the pre-hit checkpoint |
|---|---:|---|
| Bonus spawn count | `$069C` | 9 |
| Active-object scan counter, partway through the scan | `$069E` | 3 |
| Current object slot | `$06A1` | 6 |
| Selected fighter slot | `$0679` | 1 |
| Player-hit latch | `$06A5` | 0 |
| Fighter X | `$0681` | 134 |
| Fighter facing | `$0684` | 1 |
| Current fighter pose byte in RAM | `$067E` | `$3B` |
| Fragment flags | `$0711` | `$01` |
| Fragment state | `$074D` | 6 |
| Fragment X, integer/fraction | `$06F3`, `$06E9` | `$97:$B1` = 151 + 177/256 coarse units |
| Fragment Y, integer/fraction | `$06CB`, `$06C1` | `$3B:$60` = 59 + 96/256 stored units |
| Fragment X velocity, integer/fraction | `$06FD`, `$0707` | `$00:$BF` = +191/256 |
| Fragment Y velocity, integer/fraction | `$06DF`, `$06D5` | `$FD:$F0` = −528/256 |
| Fragment gravity | `$071B` | `$18` |
| Graphic kind | `$0775` | 0 |
| Sprite phase | `$0739` | 1 |

The active-object counter is still being accumulated at this stop; three is
not a count of every active slot in the snapshot. State 6 is the fragment
state. The source uses the first collision bitmap to test contact with the
fighter; this is distinct from the secondary bitmap used by the bomb kick
strip. The fragment restoration shape uses the retained kind and phase, nine
rows, X derived from the split coordinate, and stored Y integer plus 96.

This checkpoint captures the fragment's incoming velocity and the fighter's current pose before the reaction. The stopped `$CEBE` instruction has **zero dispatches**, as do the later hit-latch store at `$CEE6` and both velocity-reversal calls at `$CF0E` and `$CF14`. The source specifies those subsequent operations, but they have not yet occurred in this snapshot. The seven full failure experiments below do execute those consumers once each.

The current RAM pose does not by itself identify the published collision
silhouette. The later [published-mask audit](published-bomb-mask.md) reuses
this same checkpoint and compares the complete buffers with the original
artwork: the published first collision mask matches mirrored pose `$0C` at
X=134, while the work mask matches the current pose `$3B`. This refines the
interpretation of the retained fields without adding a capture or changing
the R23 counts.

## Ordinary movement away from the contact region

The direct observation suggested a useful experiment: remain near the right edge initially, then traverse away before the contact seen in the stationary-edge replay. All seven traversal schedules begin by holding Right on both ports. At elapsed frame 1,300 they switch to Left, then alternate horizontal direction at a fixed interval. Fire remains released.

Each run has a 6,000-frame budget and two observation breakpoints: `$C6C8` at the successful-bonus path, and `$C766` at the next-player boundary. The first reached breakpoint ends the run. All seven runs reach `$C766` with the player-hit latch set and no active objects remaining.

| Direction-change interval | Replay | Successful spawns | Random-column calls | Frames to the later failed-turn boundary |
|---:|---|---:|---:|---:|
| 180 | `contact-shuttle-180` | 10 | 4 | 1,919 |
| 220 | `contact-shuttle-220` | 11 | 5 | 2,129 |
| 260 | `contact-shuttle-260` | 12 | 6 | 2,175 |
| **300** | **`contact-edge-shuttle`** | **17** | **11** | **2,856** |
| 340 | `contact-shuttle-340` | 12 | 6 | 2,176 |
| 380 | `contact-shuttle-380` | 10 | 4 | 1,918 |
| 420 | `contact-shuttle-420` | 10 | 4 | 1,919 |

The successful-spawn increment at `$CA2A` agrees with the decoded spawn-count byte in every terminal snapshot. The random selector at `$CAA4` runs once for each successful birth after the first six, which explains the second numeric column.

The 300-frame schedule improves the observed progress to 17 births. The surrounding intervals do not improve it, so the result is sensitive to the timing of the traversals. This bounded sweep does not identify an optimal schedule or place a limit on what ordinary play can achieve.

The frame totals in the last column include the hit reaction, the remaining objects' drain, and the transition wait. They are **not exact contact times**. The corresponding terminal snapshots therefore do not supply the fragment or fighter coordinates at the original collision. At these boundaries `CurrentBonusObjectSlot=10` is the completed scan's sentinel, not a valid object slot or the colliding fragment's identity.

The direct-contact row and the seven later failure endpoints also have different stopping conditions. The 1,528-frame pre-hit observation should not be compared directly with a failure-endpoint frame count as though both measured the instant of contact.

## What the observed consumers establish

| Consumer | Address | Direct pre-hit replay | Each completed traversal replay |
|---|---:|---:|---:|
| First fragment hit body | `$CEBE` | 0; stopped before dispatch | 1 |
| Set the player-hit latch | `$CEE6` | 0 | 1 |
| Reverse fragment Y velocity | `$CF0E` | 0 | 1 |
| Reverse fragment X velocity | `$CF14` | 0 | 1 |
| Successful-spawn count increment | `$CA2A` | 9 | 10–17, as listed above |
| Random spawn-column selector | `$CAA4` | 3 | 4–11, as listed above |
| Spawn-27 fuse-wait removal | `$CB14` | 0 | 0 |
| Successful completion path | `$C6C8` | 0 | 0 |
| Successful 5,000-point award | `$C6D8` | 0 | 0 |
| Next-player instruction | `$C766` | 0 | 0; stopped before dispatch |

The raw breakpoint record and dispatch coverage have different meanings. Reaching the pre-`$C766` stop establishes the control-flow boundary and saved state. It does not add a dispatch to `$C766`. Likewise, the pre-`$CEBE` record establishes an admitted contact while leaving the hit body unexecuted.

Against the fixed **26-run R22 baseline of 9,512 visited instruction starts**, the direct pre-hit replay reaches five additional starts. Each completed traversal reaches eleven additional starts. Their union contains eleven, not the sum of the individual gains. These starts overlap the other R23 survival probes; the main coverage report performs the combined union.

## Evidence and validation

The complete captures are under `runtime/bonus-evidence/`, with replay scripts in `runtime/bonus/inputs/`. Each experiment retains its original normal trace, summary, dispatch coverage, physical trace and summary, final snapshot, and an `invocation.json` manifest. The manifest pins the runner and starting-checkpoint hashes, original input/checkpoint identities, and the full configured breakpoint list, including the success breakpoint that never fires.

All eight retained runs finish at their intended observation boundary, have zero unexpected stops, and have complete physical captures with zero dropped records and no output failure. Samples occur every 25 frames. The shorter failed runs execute only the schedule prefix up to their stopping frame; later scheduled direction changes are retained in the input file and explicitly counted as undelivered.

The first attempt at the 420-frame schedule had an incomplete normal trace and was excluded. The packaged evidence is a complete repeated capture. No missing trace rows were reconstructed from stdout or fabricated.

Run the audit from the project directory:

```sh
python3 tools/analyze-bomb-contact.py --check
```

The analyzer accepts `--evidence`, `--inputs`, and `--baseline` overrides. It verifies the exact controller schedules and delivered prefixes, event sequence IDs, controller states after same-frame batches, periodic samples, start/end frame counts, configured breakpoints, and pre-dispatch stop semantics. It checks every visited instruction's first opcode within the pinned contact, spawn, service, and outcome bodies; decodes the snapshots independently; checks the contact-time fields only in the appropriate pre-hit snapshot; and recomputes coverage against the fixed R22 baseline.

The physical watcher remains restricted to its existing unresolved-address set. A complete zero-target-transfer file does not provide a history of every fragment's position or velocity. The direct snapshot fills one precisely timed observation; it does not turn the entire run into a memory-write trace.

The remaining late-turn questions are still concrete: reach spawn 27 to observe the wait-removal path, reach all 32 births, drain the last objects without being hit, and observe the successful award. The present results establish that the turn can be extended beyond the initial spawn pattern and that the failure can be inspected at the actual collision consumer.
