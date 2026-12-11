# R23: the opposite-facing bomb kick

Ordinary controller input now reaches the facing-zero kick-strip body at **`$C8DC..$C8E2`** and kicks a bomb with **positive horizontal velocity**. The successful 2,000-frame replay executes the kick-commit body once, skips the X-negation call, and reaches the 100-point award call once. A separate short replay stops immediately after the direction branch and directly preserves the resulting velocity and flag bytes.

The three experiments use the immutable local `ikplus-trace-r21-stable` runner, vAmiga core 4.3.6, and the existing `bomb-entry.vasnap` checkpoint. They change controller state only. They do not edit game memory, modify CPU registers, redirect execution, or substitute a synthetic game state. The checked report is [opposite-kick.json](opposite-kick.json).

## What the player does

Bomb entry resets the fighter to the nonzero-facing direction. Walking alone does not turn the fighter. Down with Fire selects move `$0D`; its second stream entry has flags `$46`, including the `$02` turn bit. The executed turn instruction XORs the facing byte with one. The later Down pulses then draw low-kick strips using the opposite placement calculation.

The successful script releases both axes and Fire, holds Left from frame 20 to frame 115, then holds Down and Fire together from frame 120 to frame 144. From frame 170 it alternates Down for 16 frames and release for 16 frames. Both controller ports receive the same schedule. The first bonus turn belongs to human fighter slot 1, controlled by physical port 1. The captured positive kick occurs during that first turn.

The input tables are checked as numeric source bytes. All four normal/mirrored and ordinary/context maps select move `$0D` at index `$1D`, and move `$05` at index `$0D`. Move `$0D` occupies stream entries 64 through 68, with poses `$3A,$21,$20,$21,$00` and flags `$45,$46,$08,$10,$10`. Its later low pose can itself reach the kick strip before the separate Down pulse train begins.

## Recorded experiments

| Replay | Initial Left interval | Turn interval | Down pulses begin | Frames executed | Facing-zero strip body | Admitted kick body | 100-point award call |
|---|---|---|---:|---:|---:|---:|---:|
| `opposite-turn-lowkick` | 20–65 | 70–94 | 120 | 2,000 | 66 | 0 | 0 |
| `opposite-turn-left95` | 20–115 | 120–144 | 170 | 2,000 | 28 | 1 | 1 |
| `opposite-positive-commit` | Same as the preceding replay | Same | 170 | 211 | 5 | 1 | 0 |

The first positioning trial is retained because it demonstrates the difference between drawing the strip and contacting a bomb. It reaches the missing strip body 66 times but never enters the admitted kick body. Extending the initial walk moves the first fighter farther left, and the second experiment produces a positive-X kick.

The short experiment replays the same initial input as the second experiment. It stops at `$D21A` before that instruction executes. It is an observation of the same initial kick under the same input schedule, not evidence of a second distinct kick in one game. The 4,211 frames in this report are a combined workload across separate checkpoint branches.

The complete captures are in `runtime/bonus-evidence/`; replay scripts are in `runtime/bonus/inputs/`. Every retained run has normal and physical traces, dispatch coverage, summaries, a final snapshot, and an invocation manifest. The final snapshot is useful as an event-time observation only in the short experiment; the two 2,000-frame snapshots describe later states.

## The missing strip placement

The source accepts pose `$20` or `$15` only while the hold counter is below three. With facing zero, the three instructions at `$C8DC`, `$C8E0`, and `$C8E2` calculate and select:

```
strip_x = (fighter_x + pose_edge_span - 4) modulo 256
```

Pose `$20` has edge span 36, so its strip lies 32 coarse X units beyond the stored fighter X. The normal-coordinate calculation is now observed directly: each of the three instructions dispatches 28 times in the successful full replay. The same replay also draws 54 strips through the existing nonzero-facing calculation during later gameplay.

The resumed observation stops at `$C8DC` record the selected fighter and the pre-add X coordinate. They are explicitly pre-dispatch records; execution coverage separately establishes that the stopped instructions subsequently ran. All recorded facing-zero strip stops have pose `$20`, fighter slot 1, and a zero facing value. The report retains the individual frame and X observations instead of treating the final snapshot as the position at every strip draw.

## A positive-X kick, observed at the actual consumer

The full successful replay reaches the nonzero-contact latch test at `$D1B6` twice. Only one of those visits passes the already-kicked guard and enters `$D1C6`. Every instruction in the admitted kick body through the final register restore executes once except the conditional negation call at `$D214`, which remains unexecuted.

| Consumer | Address | Full successful replay | Short stopped replay |
|---|---:|---:|---:|
| Enter the admitted kick body | `$D1C6` | 1 | 1 |
| Store flags `$13` | `$D1E4` | 1 | 1 |
| Store gravity `$30` | `$D1EA` | 1 | 1 |
| Store vertical integer/fraction bytes | `$D1F0`, `$D1F6` | 1 each | 1 each |
| Store final horizontal integer/fraction bytes | `$D1FC`, `$D202` | 1 each | 1 each |
| Branch on the selected fighter's facing | `$D210` | 1 | 1 |
| Negate horizontal velocity | `$D214` | 0 | 0 |
| Set the pending score to one hundred | `$D21A` | 1 | **0** |
| Call the score-award helper | `$D22A` | 1 | **0** |
| Restore the saved registers | `$D238` | 1 | 0 |

At elapsed frame 211, the full replay's observation stop at `$D210` records SR=`$2204`, with the zero flag set. D1.W selects bomb object 0 and D2.W selects fighter 1. The pinned instruction bytes branch directly to `$D21A` for facing zero and skip `$D214`. The full replay continues through score setup and the award call.

The short replay stops at the destination `$D21A` during the same elapsed frame. Its CPU PC and instruction PC both equal `$D21A`. The snapshot decoder extracts Chip RAM independently of the normal trace and verifies the following bytes:

| Field | Address | Observed value |
|---|---:|---|
| Selected bomb object | `$06A1` | 0 |
| Selected bonus fighter | `$0679` | 1 |
| Fighter X | `$0681` | 46 |
| Fighter facing | `$0684` | 0 |
| Fighter pose | `$067E` | `$20` |
| Fighter hold counter | `$0803` | 1 |
| Bomb flags | `$070B` | `$13` |
| Bomb gravity | `$0715` | `$30` |
| Bomb X velocity, integer/fraction | `$06F7`, `$0701` | `$01:$00`, signed 8.8 **+1.0** |
| Bomb Y velocity, integer/fraction | `$06D9`, `$06CF` | `$FD:$00`, signed 8.8 **−3.0** |
| Bomb X, integer/fraction | `$06ED`, `$06E3` | `$50:$00`, 80.0 coarse units |
| Bomb Y, integer/fraction | `$06C5`, `$06BB` | `$56:$00`, 86.0 stored units |
| Bomb state | `$0747` | 1 |
| Fuse phase | `$0751` | 0 |

The fighter's pose and X imply strip X=78 under the checked source calculation. The positive horizontal velocity is directly present in the saved object state; it is not inferred solely from a label or an attempted input. The score award has **not** executed in this checkpoint. Its subsequent execution is established by the full replay, which has one dispatch at `$D22A`.

The fuse value is a post-kick observation. The source body contains no fuse reset, but a single saved value cannot establish a measured before-and-after comparison of the fuse.

## Exact observation configuration

All runs request 2,000 frames and enable dispatch coverage, the existing physical watcher, and a state sample every 25 frames. The configured observation breakpoints are retained explicitly, including a target that was never reached in the first trial.

| Replay | Configured `--break-at` addresses | Resume after stops | Observed stops |
|---|---|---|---:|
| `opposite-turn-lowkick` | `$C8DC`, `$D210` | Yes | 66 at `$C8DC`; zero at `$D210` |
| `opposite-turn-left95` | `$C8DC`, `$D210` | Yes | 28 at `$C8DC`; one at `$D210` |
| `opposite-positive-commit` | `$D21A` | No | One at `$D21A` |

The raw start event stores a breakpoint count, not the complete address list. Each `invocation.json` therefore retains the exact configured list from the recorded runner command. The audit compares that manifest with the fixed expected configuration, the raw count, and every observed stop. It does not invent a stop for a configured address that was never reached.

For example, from a project checkout with the stable runner available:

```sh
ikplus-trace-r21-stable --snapshot runtime/checkpoints/bomb-entry.vasnap --out replay-positive-commit --frames 2000 --sample-every 25 --coverage --physical-watch --input-script runtime/bonus/inputs/opposite-positive-commit.keys --break-at 0xD21A
```

## Offline verification and remaining limits

Run:

```sh
python3 tools/analyze-opposite-kick.py --check
```

The analyzer accepts `--evidence` and `--inputs` overrides. It verifies complete normal and physical captures; exact start and end frame bounds; controller schedules, delivery frames, IDs and post-batch states; all periodic samples; the complete configured breakpoint lists; pre-dispatch stop semantics; and the observed instruction counts and stable first opcode words. It pins the numeric move tables, the turning instructions, the strip calculation, and the kick direction/velocity body. It also decodes each final snapshot independently, checks its PC and game fields against the summary, and compares the relevant source tables and instruction bodies with saved RAM.

All three runs have zero unexpected stops, zero dropped physical records, and no physical-output failure. The existing physical watcher records zero target transfers in these experiments. That is a complete capture of its narrow address set; it is not a memory-write history for the newly observed bomb and fighter fields.

This result resolves the question of whether ordinary input can reach the facing-zero strip and the positive-X kick path. It does not establish the 32-bomb success condition, the spawn-27 wait-removal branch, or the 5,000-point successful-bonus award. Those consumers remain outside the evidence of these three experiments.
