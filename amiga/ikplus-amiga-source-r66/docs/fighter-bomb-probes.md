# R22 fighter holds, walk exits and bomb kicks

Two ordinary joystick replays reach **117 additional decoded instruction starts** beyond the complete R21 evidence set. The fighter replay exercises held poses, release handling and the backward-walk exit. The bomb replay reaches the kick collision consumer and dispatches the complete kick-commit body and its score-award call **three times**.

The emulator ran locally using the immutable `ikplus-trace-r21-stable` runner. Neither replay edits game RAM, redirects execution, or inserts a synthetic game state. Both start from an existing gameplay checkpoint and finish at their requested frame limit.

The machine-readable evidence and offline checks are in [fighter-bomb-probes.json](fighter-bomb-probes.json). The source contracts remain visible in [fighter-control-contracts.md](fighter-control-contracts.md) and [bomb-runtime-contracts.md](bomb-runtime-contracts.md).

## Recorded experiments

| Replay | Starting checkpoint | Frames | Joystick events | New starts versus R21 |
|---|---|---:|---:|---:|
| `fighter-hold-walk` | `runtime/checkpoints/human-fight.vasnap` | 1,500 | 16 | 42 |
| `bomb-kick-pulses` | R19 `bomb-entry/final.vasnap`, also bundled as `runtime/checkpoints/bomb-entry.vasnap` | 2,000 | 240 | 109 |

The gains overlap at 34 starts in the held-pose handler. Their union adds 117 starts to the R21 total of 9,352, giving **9,469 visited starts when only these two probes are added**. Other R22 experiments are accounted for by the main coverage report. These experiments are separate checkpoint branches; 3,500 frames is their combined workload.

Each replay includes a complete normal trace, dispatch coverage, physical watcher trace, run summary and final snapshot under `runtime/targeted-evidence/`. The scripts are under `runtime/targeted/inputs/`. State samples occur every 25 emulated frames. Both runs have zero unexpected stops, zero dropped physical records and no physical-output failure.

## Holding and releasing a fighting pose

The first replay uses physical joystick port 2, which controls human fighter slot 0. It starts by releasing both axes and fire, holds Down from frame 25 through frame 450, then releases it. Later inputs include left and right walking, diagonal low actions and another Down hold.

Down with fire released selects move `$05` in all four normal/context and normal/mirrored input maps. Its four stream entries have poses `$21,$20,$21,$00` and frame flags `$45,$08,$10,$10`. The `$08` flag makes the central pose eligible for human holding. Those table bytes are checked directly against the numeric source listing and both terminal snapshots.

| Consumer | Address | Fighter replay dispatches | What the executed body establishes |
|---|---:|---:|---|
| Compare the held move with the current request | `$9AFA` | 106 | The human held-pose request path was entered. |
| Release a held pose | `$9B1E` | 4 | The hold counter is cleared on the release path. |
| Clear reverse and reversible latches | `$9B26`, `$9B2E` | 4 each | Both release stores execute. |
| Save the next cursor and recheck the request | `$9B42`, `$9B46` | 4 each | The release path reaches its cursor store and continuation. |
| Enter matching-request hold handling | `$9B4C` | 102 | The current pose is retained by the hold handler. |
| Apply first-visit displacement | `$9B58` | 5 | Five visits take the initial-displacement call. |
| Increment the hold counter | `$9B74` | 102 | The increment instruction executes on every recorded threshold visit. |

The source body applies the frame displacement on the first hold visit, then increments the hold counter without advancing the frame cursor. A changed request with a nonzero hold count clears the hold/reverse/reversible fields, stores current cursor plus one as the next cursor, and returns to request handling. The replay now establishes that this source path is used during ordinary joystick play.

The source compares the zero-extended hold counter with 120. Counts already at least 120 are retained; they are not reduced to 120. This replay does **not** demonstrate the saturation case: the threshold test and increment each execute 102 times. These are aggregate counts across holds, not the duration of one uninterrupted held pose.

## The backward-walk exit

The input sequence walks in both directions and releases the stick. The move `$07` exit body at `$9BC4` runs once. The facing-zero immediate load at `$9BD4`, byte addition at `$9BDC`, and next-move jump at `$9BE0` also run once.

The pinned instructions start with the byte value `3`, substitute `$FD` when facing is zero, then add the low byte to the fighter's X position. Therefore the source contract is **−3 coarse X units for facing zero, or +3 for nonzero facing**, with byte arithmetic. The executed `$9BD4` path identifies the negative case in this replay.

The capture does not record the X field immediately before and after this addition. The signed movement meaning follows from the decoded instruction bytes; the dispatch counts prove that the corresponding body was entered. The final snapshot is a later observation and is not presented as the coordinate at that exit.

## Drawing a kick strip and actually kicking a bomb

The bomb replay starts at `$C5AC`, the normal mode-7 bonus entry. The source gives human slot 1 the first turn and slot 0 the second. Physical port 1 controls slot 1; port 2 controls slot 0.

The script releases fire on both ports, holds Left from frame 20 through frame 60, and then repeatedly presses Down for 16 frames and releases it for 16 frames. The pulse train begins at frame 100. There are 58 Down pulses per port. The final Down press is at frame 1,924 and its release is at frame 1,940.

Pulsing matters because the kick strip is short lived. `DrawBombKickContactStrip` accepts pose `$20` or `$15` only while its hold counter is below three. An indefinitely held low kick would keep its pose while losing the strip. The strip uses Y=184 and one row. Its coarse X depends on facing and the selected pose's edge span.

| Consumer | Address | Bomb replay dispatches |
|---|---:|---:|
| Call ordinary input translation | `$C848` | 439 |
| Call fighter animation | `$C84C` | 439 |
| Enter the kick-strip routine | `$C88A` | 471 |
| Accept one of the two low-kick poses | `$C8AA` | 151 |
| Pass the hold-count limit | `$C8BC` | 101 |
| Locate the mirrored strip | `$C8E4` | 101 |
| Call the strip painter | `$C906` | 101 |
| Test a nonzero bomb/strip overlap against the already-kicked latch | `$D1B6` | 7 |
| Enter the admitted kick body | `$D1C6` | 3 |
| Write the new object flags | `$D1E4` | 3 |
| Write the final X-speed magnitude | `$D1FC` | 3 |
| Negate X speed for the mirrored facing | `$D214` | 3 |
| Call the one-hundred-point award helper | `$D22A` | 3 |
| Restore registers at the end of the kick body | `$D238` | 3 |

The accepted strip is captured in the secondary collision bitmap. In bomb mode the bomb restoration routine reads that bitmap and returns its overlap in D4. Only nonzero overlap can reach `$D1B6`; the already-kicked bit then decides whether to enter the commit body.

The distinction between 101 strip draws and three admitted kick commits matters. A painter call alone would not establish that a bomb was hit. This replay reaches the collision consumer, the flag and velocity store instructions, the score-award call and the final register restore. All of these have the expected unchanging first opcode word in the capture.

The source writes flags `$13`, gravity `$30`, vertical velocity −3.0 and horizontal velocity of magnitude 1.0. An earlier integer-X store of 4 is overwritten by 1 before the direction test. The nonzero-facing branch calls the X-negation helper. Existing fuse state and counters are not reset by this body. Pending score is packed-BCD `$01` hundreds, so the award call represents 100 points per admitted kick.

These are source semantics combined with observed execution of the commit body. The aggregate trace does not identify the object slot, exact contact coordinates or individual RAM values at each of the three kicks. It does not justify assigning those three commits to particular players or particular bombs.

Moving kicked bombs also reach previously unvisited saved-shadow restoration/storage and left-clipping paths. Those starts are included in the 109-start bomb gain; they are not additional kick events.

## Verification and limits

Run the offline audit from the reconstructed project directory:

```sh
python3 tools/analyze-fighter-bomb-probes.py --check
```

The analyzer checks the complete normal start/summary pair, exact executed frame bounds, stop-record totals, complete physical capture, sequential joystick event IDs, requested and delivered input frames, periodic samples, and the bundled input scripts. Same-frame controller actions are checked against the post-batch controller state, matching how the runner queues actions before recording them.

It pins six relevant instruction bodies and their lengths, checks the decoded instruction layout, decodes the numeric move tables and key immediate operands, and compares every visited instruction in those bodies with the observed first opcode word. The terminal snapshot decoder independently checks the final CPU PC and basic game state against the normal summary. Source comments are excluded from all instruction hashes.

The physical watcher remains scoped to its existing narrow set of addresses. It records nine target transfers in the fighter replay and zero in the bomb replay. A complete zero-transfer capture is valid, but neither file supplies a write history for fighter hold/X fields or bomb flags/velocities. Those fields must not be described as event-time physical observations.

The bomb experiment ends in mode 7 with the active turn hit. It does not reach the 32-bomb completion condition or the 5,000-point success award. The opposite-facing strip branch at `$C8DC`, random spawn selection after the six initial columns, and the count-27 fuse-wait removal remain unvisited in these two probes. Their absence here is a coverage limit, not proof that they are unreachable.
