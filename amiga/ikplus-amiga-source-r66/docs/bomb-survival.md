# Bomb survival probes: later spawn selection (R23)

Six ordinary-controller attempts confirm the **random-column spawn path after
the first six bombs**, the minimum spawn interval, and two right-edge clipping
paths. They add **11 decoded instruction starts** beyond the complete R22
evidence. All six attempts fail during the first human turn; none establishes
successful completion of the 32-bomb schedule.

The experiment retains every completed attempt, including the shorter runs.
The workload is **8,640 emulated frames and 115,913,639 instruction dispatches**
across six branches from one checkpoint. It is not one continuous game.

## What was run

Each attempt starts at `EnterBombBonusRound` (`$C5AC`) in the existing
[bomb-entry checkpoint](../runtime/checkpoints/bomb-entry.vasnap). The checkpoint
has two humans enabled. The round selects fighter slot 1 first, then slot 0.
Both physical controller ports receive the same input schedule, but these
captures stop before the first turn advances to slot 0.

The experiments use the immutable native `ikplus-trace-r21-stable` runner with
the unchanged vAmiga 4.3.6 core. They request 6,000 frames, periodic samples
every 25 frames, instruction coverage, ordinary logical watches and the
existing narrow physical watcher. The scripts release both axes and fire at
frame zero before applying their first direction. They make no game-memory,
code, CPU-register or forced-PC changes.

Two terminal observational breakpoints are configured in every run:

| Address | Meaning | Outcome in these captures |
| --- | --- | --- |
| `$C6C8` | Success path after the spawning-complete and active-object gates | Unreached |
| `$C766` | Next-player path, before the slot decrement | Reached before execution |

The exact configured addresses are preserved in each `invocation.json`.
Those records describe the observed command invocation. The runner's raw
start record independently records the breakpoint count and resume policy,
but does not list the configured addresses. Its stop record identifies the
actual target and explicitly states `instruction_executed: false`.

## Results

| Capture | Input after the initial releases | Frames executed | Bomb births | Random selections | Kick commits |
| --- | --- | ---: | ---: | ---: | ---: |
| `survival-edge-left` | Hold Left | 966 | 3 | 0 | 0 |
| `survival-edge-right` | Hold Right | 1,865 | 9 | 3 | 0 |
| `survival-right-down` | Hold Right to frame 100, then hold Down | 1,862 | 9 | 3 | 0 |
| `survival-right-up` | Hold Right to frame 100, then hold Up | 711 | 2 | 0 | 0 |
| `survival-right-pulses` | Hold Right to frame 100, then alternate 16 frames Down and 16 frames neutral | 1,373 | 6 | 0 | 1 |
| `survival-right-upfire` | Hold Right; add Up and Fire at frame 100 | 1,863 | 9 | 3 | 0 |

Every attempt admits one fragment hit, drains the remaining objects, completes
the failure delay, and reaches `$C766`. The nine-birth runs demonstrate later
spawn selection. They do not complete the bomb schedule. The fixed Up input
leaves the fighter farther left; these inputs do not implement a general
survival strategy.

The pulsed script contains 1,116 scheduled controller actions. Only its first
246 are delivered before the terminal stop at frame 1,373. The later actions
remain in the script for reproducibility and are explicitly counted as
undelivered. The other scripts deliver all six or ten scheduled actions.

## Random columns and the spawn-interval floor

`InitializeReservedBomb` increments the successful allocation count at
`$CA2A`. Each capture's dispatch count at that instruction agrees with both
the final byte `BonusSpawnCount` and the final word
`BombSpawnPatternCursor`. The turn-reset path executes once, and no
next-player store executes, so these totals belong to the same first turn.

The first six successful allocations use columns 8, 7, 6, 12, 13 and 14.
After that, `$CAA4` calls `RetailRandomByte`; `$CAA8` masks its result with 15,
`$CAAC` adds 3, and `$CAAE` transfers the selected column. The pinned source
then shifts the column left by three and adds 16 to form the coarse X value.
The source still performs its earlier table fetch before replacing that byte
with the random selection, as documented in
[bomb runtime contracts](bomb-runtime-contracts.md).

Each of those four random-path instructions dispatches **three times** in
each of `survival-edge-right`, `survival-right-down` and
`survival-right-upfire`. It dispatches zero times in the other three runs.
This is nine observed selections across three independent attempts. The
captures do not log the individual random return values or resulting columns
at their consumer instructions.

The spawn-interval clamp store at `$C9D0` is also newly observed:

| Capture | `$C9D0` dispatches | Terminal spawn interval |
| --- | ---: | ---: |
| `survival-edge-right` | 2 | 8 |
| `survival-right-down` | 1 | 8 |
| `survival-right-upfire` | 1 | 8 |

The source sets the interval to 16 when it is at most 16, then subtracts 8
at `$C9D6` before testing either reserved group. The resulting floor is 8.
These are countdown-expiry attempts; an occupied group can retain the
reloaded interval without producing a new bomb. They must not be counted as
successful allocations.

## Failure and the first-player boundary

The complete admitted-hit body from `$CEBE` through the velocity-reversal
call at `$CF14` executes exactly once in each run. In particular, the
`BonusPlayerHit` store at `$CEE6` and reaction selection at `$CF08` each
execute once. The foreground failure entry `$C6FA`, final draw-disable store
`$C756` and delay call `$C762` also execute once.

The independently decoded terminal snapshots have:

| Field | All six terminal values |
| --- | --- |
| CPU PC and PC0 | `$C766` |
| Game mode | 7 |
| Sequence and current fighter slots | 1 |
| `BonusPlayerHit` | 1 |
| `BonusSpawningComplete` | 0 |
| `BonusActiveObjectCount` | 0 |
| All ten object flags | Zero |
| Fighter hit classes | `[0,1,0]` |

The flags provide the direct terminal evidence that no object remains active;
the separate active count is the earlier ordered scan observation. Inactive
object state bytes can retain old values and are not interpreted as active
objects.

Slot 0 remains at X=120 with blank pose `$57` and its previous 100-point score.
Slot 1 has the following terminal state:

| Capture | Coarse X | Pose | Stored hit-reaction move | Score |
| --- | ---: | --- | --- | ---: |
| `survival-edge-left` | 12 | `$2F` | `$11` | 0 |
| `survival-edge-right` | 134 | `$2B` | `$12` | 0 |
| `survival-right-down` | 134 | `$2B` | `$12` | 0 |
| `survival-right-up` | 38 | `$2F` | `$11` | 0 |
| `survival-right-pulses` | 87 | `$2F` | `$11` | 100 |
| `survival-right-upfire` | 134 | `$2B` | `$12` | 0 |

These values describe the end of the failure drain. They do not identify
the contacting fragment, the contact coordinates, or the fighter's pose at
the instant of contact. The root campaign's separate focused probes, if
present, should be consulted for event-time evidence.

The terminal `$C766` instruction itself has **zero dispatches**. The
subsequent decrement and slot stores have not executed. The success
breakpoint `$C6C8` is also unexecuted, but for a different reason: it was
never reached. The stop record distinguishes the two cases.

## One admitted kick and right-edge rendering

The pulsed run executes every instruction in the half-open kick-commit body
`[$D1C6,$D23C)` once, including the 100-point award call at `$D22A`.
Its terminal slot-1 score is 100. `$D23C` itself begins common fuse restoration
and is not part of this once-only body; non-kick paths reach it too.

`survival-right-down` adds six drawing/contact instruction starts. The
silhouette-clear path loads the right clip mask at `$1BF70`, compares against
the full-rejection limit at `$1BF76`, and branches at `$1BF7A`. The contact
painter has the corresponding instructions at `$1C0F6`, `$1C0FC` and
`$1C100`. Each dispatches **20 times** in that run and zero times in the
other five.

The pinned source compares the coarse coordinate with 168 before selecting
the right clip mask, and with 176 before rejecting the operation entirely.
The dispatch evidence establishes that these instructions run. It does not
provide the object identity or exact coordinate for each visit, nor does a
branch-instruction count alone prove which exit it took.

## Remaining limits

The longest attempts reach nine births. The following consumers remain at
zero across this six-run set:

| Consumer | Address |
| --- | --- |
| Count-27 global fuse-wait removal | `$CB14` |
| Early-fuse explosion when saved wait is zero | `$CC44` |
| Spawning-complete store and return branch | `$C9A8`, `$C9AE` |
| Foreground success gate and award path | `$C6C2`, `$C6C8`, `$C6CC`, `$C6D8` |

Their static contracts remain useful, but this experiment supplies no new
runtime confirmation for those paths. All failures are retained rather than
selecting only the longest attempts.

## Reproduce the audit

Run the offline checks from the project directory:

```sh
python tools/analyze-bomb-survival.py --check
```

The analyzer also accepts `--evidence`, `--inputs` and `--output`. Its default
inputs are the six capture directories under `runtime/bonus-evidence` and
their scripts under `runtime/bonus/inputs`.

The [machine-readable report](bomb-survival.json) is reconstructed from raw
captures and decoded snapshots; the analyzer never loads that report as
evidence. It checks the start/summary pairs, exact requested and executed frame
bounds, terminal stop semantics, scheduled and delivered input sequences,
post-batch controller states, periodic samples, complete physical records,
stable consumer opcode words and binary-body hashes. It rebuilds the R22
baseline from all 26 retained gameplay captures and excludes injected
fixtures. The six attempts add 11 starts to that baseline, yielding 9,523
visited starts before any other R23 probes are included.

The existing physical watcher records zero target transfers in all six
attempts, with no dropped records or I/O failure. This is a complete capture
of that watcher's narrow address set, not a history of every bomb or fighter
write. The normal logical watcher likewise records no known writes here.

Replay configuration and hashes are retained beside every capture. The
runner SHA-256 is
`e563674989e4f686995dc50fa5f91ebe88427d70a23bbc9747c0e616121455ae`;
the common starting snapshot SHA-256 is
`e8513d2f2bcfc8f9927c2991b0c8e10776233bafbebba0396cd02bc9f726c624`.
The report records hashes for every capture, snapshot, invocation record and
input script.
