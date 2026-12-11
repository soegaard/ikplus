# R25: complete shield-and-ball turn

R25 follows one successful shield turn from the original entry checkpoint,
using only ordinary joystick input. The player deflects all 64 balls, remains
unhit, and receives the 5,000-point completion award. Six separate continuous
replays stop at selected instructions to distinguish the birth limit, completion
flag, empty ball pool, and score update.

The executable is not modified. A separate planner explores full native
snapshots to find input, but no planner snapshot is used as an evidence replay's
starting state. The observation runner and its core patch are unchanged.

## What the player sees

The fighter holds the shield in seven positions while balls arrive from either
side. Each successful deflection in this run earns 100 points. Once the last
ball has left the counted pool, the successful turn receives an additional
5,000 points and follows the success presentation path.

Neutral joystick input leaves the shield in its current state. Returning to the
center from a side requires the opposite horizontal input, followed by release
when the center is reached. Continuing to hold that direction moves beyond the
center. The seven-by-nine selector table converges to the six side positions
within at most two selector calls; that is **not** a two-video-frame guarantee.
Fire is masked out by this selector.

## Independent stopped replays

Every row starts from `runtime/checkpoints/shield-entry.vasnap`, at original
frame 9,709 and PC `$B7A6`. Frames below are elapsed from that same start;
these rows are not consecutive slices of one recording. Breakpoints stop
before dispatching the instruction at the stated PC.

| Capture | Elapsed frames | Terminal PC | Dispatched instructions |
| --- | ---: | --- | ---: |
| `completion-before` | 2,974 | `$BFA2` | 36,387,269 |
| `completion-after` | 2,974 | `$BFA8` | 36,387,270 |
| `success-ready` | 3,065 | `$B80E` | 37,491,352 |
| `award-before` | 3,065 | `$B81E` | 37,491,356 |
| `award-after` | 3,065 | `$B822` | 37,492,572 |
| `turn-finish` | 3,783 | `$B8FC` | 46,346,880 |

These six runs total 18,926 emulated frames and 231,596,699 dispatches, with
their shared prefixes counted separately. Each retains the raw trace, coverage
counts, physical-memory trace, command and invocation records, final snapshot,
and framebuffer. The semantic audit reads these raw files, not its generated
report as evidence.

## How completion is represented

The game keeps the birth count, completion byte, hit latch and counted active
ball total separately. Slots 0–3 belong to balls; slot 4 is the shield and is
excluded from the active-ball count.

The 64th birth does not immediately set the completion byte. A later spawn
attempt must again find an eligible vacant slot and pass its spacing test.
At `$BFA2`, the observed run has 64 births, 63 deflections, vacancy cursor 3,
and integer spacing 45, above the threshold of 44. Executing that one store
changes only Chip RAM byte `$069D`, from 0 to 1; the paired snapshot has exactly
one additional dispatched instruction.

At `$B80E`, the hit latch is zero, completion is one, and all four ball slots
are empty. This run has now recorded 64 shield deflections. The general success
gate tests completion, no hit, and pool drainage; **64 deflections is this run's
outcome, not the definition of the gate**.

The observed difficulty is 0. Its speed ramp performs 24 increments from
`$0080` to `$0140` (0.5 to 1.25 in 8.8 fixed point); gravity performs 44
increments from 12 to 56. Static allocation ordering makes the first capped
speed apply to ball 25 and the first capped gravity to ball 45. These findings
do not assert the same sequence at every difficulty.

## Score and return to play

The score routine uses packed BCD. Before the success call, the selected human
slot 1 has 6,400 total points and 64 round-score hundreds. Afterwards it has
11,400 total points and 114 round-score hundreds. The other total scores remain
0 and 4,700. The independent before/after pair verifies one 5,000-point award,
rather than inferring it from a displayed message.

The longest replay also observes the second human turn, slot 0. That turn fails
after two births and no deflections; it is **not** another successful completion.
By `$B8FC`, the first player's award is retained, the ball service is disabled,
both collision-capture words are clear, and ordinary game mode 1 is restored.

## Planner validation and reproducibility

The frozen `inputs/success.keys` schedule contains 1,442 ordinary joystick
events, representing 205 timed controller-state entries. Both ports receive
the same positions; fire remains released. The planner's search rank is not the
player's score.

The candidate and independent `success-ready` snapshot match across all
2,097,152 Chip RAM bytes, without normalization. This deliberately does not
claim equality of all CPU, chipset, debugger, input-device or thumbnail state.
The [comparison report](ball-planner-chipram.json) records both snapshot hashes
and the common RAM hash. [Replay instructions](../runtime/ball-completion/README.md)
describe offline checks and native reproduction.

The observer was rebuilt from the pinned vAmigaWeb 4.3.6 commit. Its compiled
binary differs from the previously retained executable, so binary identity is
not claimed. The retained startup equivalence report compares the rebuilt
observer against the earlier control: encoded and decoded snapshots match
apart from the eight thumbnail timestamp bytes, and framebuffers match exactly.
The shorter shield comparison checks the retained trace records only.
The rebuilt-observer captures are retained in
`runtime/ball-completion/validation/`, outside the canonical gameplay coverage.
All 109 offline validator tests pass: 49 replay-validation cases and 60 semantic
cases, including deliberate corruptions confined to temporary test data.

## Coverage and remaining unknowns

The 58 canonical R21–R25 captures visit 9,570 of 10,020 decoded instruction
starts (95.51%), gaining 24 starts over R24. Direct-call target coverage remains
222 of 229. Newly observed paths include successful shield-turn presentation,
the completion store, and speed-limit handling. Planner exploration and
validation fixtures do not contribute to these totals. Coverage measures
execution, not complete branch coverage or the amount of recovered meaning.

The seven unresolved fields occupy eight watched bytes. R25 records seven
CPU writes to `$08DA`, all from the already-known turn initializer: one per
replay, plus the second turn in `turn-finish`. It records no reads or DMA
transfers to the watched bytes. This does not establish a new semantic consumer
or prove global disuse. All seven fields therefore remain unnamed.

Machine-readable results are in [the semantic report](ball-completion-runtime.json),
[coverage report](ball-completion-coverage.json), and
[physical-memory report](ball-completion-physical.json). The source retains the
original bytes, all established runtime-address names, and code/data boundaries.
