# R28 — round ties and inactive participants

R28 establishes all three requested inactivity outcomes with ordinary inputs:
white removed, red removed, and both humans removed followed by the actual
title-dispatch call. The separate bounded tie campaign does **not** find an
exact top-pair or all-three tie. Its five lower-pair ties and one strict
ordering are retained, not converted into successes or discarded.

This is the fourth follow-up group from the [R26 audit](unvisited-regions.md),
using R27 as the baseline. It adds runtime evidence to ranking and outcome
contracts already established in R11. It does not claim those static rules as
new discoveries, and it does not perform the next high-score-boundary group.

## Scope and baseline

The delivered baseline is `ikplus-amiga-source-r27.zip`, 172,730,073 bytes,
SHA-256 `7b2d86950a74b02212f0515fee45fe916f10c17297f9cbf6c83c425f36c0046e`.
All earlier runtime evidence is retained unchanged.

The unchanged native vAmiga observer runs locally. Every new scenario uses an
authentic existing checkpoint and physical keyboard/controller events. There
are no new RAM, register, program-counter, code, score or request-history
patches, no selective AI freeze, and no new ADF acquisition.

The supplied runtime checkpoint retains its previously documented three NOPs
at `$180A..$180F`, replacing the retail disk-check call. This is an inherited
runtime variant, not an R28 intervention. The reconstructed assembly continues
to contain the original retail call and reassembles to the exact retail image.

The [scope record](../runtime/rounds/protocol.json), per-run invocations and
input scripts document the bounded setup. The frozen replay expectations are
computed from the completed observations; they are not predictions claimed
to predate execution.

## What changed in coverage

| Measurement | R27 | R28 |
| --- | ---: | ---: |
| Complete canonical captures | 84 | 115 |
| Visited decoded instruction starts | 9,610 / 10,020 | 9,636 / 10,020 |
| Instruction-start coverage | 95.91% | 96.17% |
| Unvisited instruction starts | 410 | 384 |
| Contiguous unvisited regions | 47 | 45 |
| Visited direct-call entries | 222 / 229 | 222 / 229 |

The 31 new captures contain **20,853 emulated frames** and **282,331,740
instruction dispatches**. They comprise 19 inactivity/continuation captures
and 12 before/after captures for six tie trials. They are separate checkpoint
workloads, not 31 independent whole games or one uninterrupted run.

Exactly 26 previously unvisited starts become observed:

- 12 instructions in the second-human test/removal path, `$5F9A..$5FCC`.
- 13 instructions in the both-idle removal/title-transition path,
  `$5FD0..$600C`.
- One incidental contact instruction at `$790A`.

The first-human removal path already had incidental R27 counters. R28 adds a
controlled explanation and before/after evidence, not new coverage for it.
The incidental `$790A` witness does not complete the later special-contact
investigation. All seven top-pair/all-three-tie targets remain at zero.

The cumulative raw union contains 189,907 frames and 2,490,006,885 dispatches.
There are no unexpected in-image starts, odd-PC dispatches or upper-alias
dispatches. The known `$180A` opcode variant remains explicitly separate from
the 9,635 stable reference first-opcode addresses.

The [coverage report](rounds-coverage.json) is rebuilt from raw captures. The
[progress report](rounds-progress.json) maps its changes onto the unchanged
R26 partition. Remaining ordinary-input candidates fall from 73 to 47 starts;
the other classes remain 69 data-contract-gated, 189 residual, 72 retail-variant,
3 timing candidates and 4 unresolved starts. The seven previously unresolved
data fields remain unresolved.

Instruction-start coverage is not branch coverage or a percentage of the game
whose meaning is understood.

## Inactivity: what the player sees

Each scenario starts a fresh two-human game with ordinary F2. Physical port 2
controls slot 0, the white fighter; physical port 1 controls slot 1, the red
fighter. Slot 2 is computer-controlled.

| Ordinary controls | Warning shown | Human flags afterward, slots 0/1/2 | Stored human count | Subsequent observed behavior |
| --- | --- | --- | ---: | --- |
| White neutral; red holds Up | WHITE HAS BEEN / TERMINATED FOR / BEING LAZY... | `0 / 1 / 0` | 2 | Rank-retention loop preserves the cleared white flag |
| White holds Up; red neutral | RED HAS BEEN / TERMINATED FOR / BEING LAZY... | `1 / 0 / 0` | 2 | Rank-retention loop preserves the cleared red flag |
| Both neutral | IT SEEMS THAT WE / HAVE A LIFELESS / CROWD IN TODAY... | `0 / 0 / 0` | 0 | Mode 8, then the actual title call and visible title animation |

The first two warnings use scene-message IDs `$24` and `$25`; the both-idle
warning uses `$23`. These are **scene** IDs, not the separate auxiliary-message
namespace or its exceptional ID24 path.

![White-player inactivity warning](../runtime/rounds-evidence/inactive-p0-message/framebuffer.png)

![Both-idle warning, before the title transition](../runtime/rounds-evidence/inactive-both-message/framebuffer.png)

The red warning and title-animation images are retained alongside their
canonical PPMs in `inactive-p1-message` and `inactive-both-title-render`.
The PNGs are lossless convenience conversions, not replacements for the
original framebuffer evidence.

## Inactivity: how the state is represented

The decision does not inspect only the current joystick position. It uses the
last nonzero **translated move request** remembered for each fighter. That is
a compact remembered value, not a full history of physical button events.

At the eligible decisions, current requests are zero during results, while
the remembered slot values are respectively `0/1/0`, `1/0/0` and `0/0/0`.
Recovery clears current requests at `$5E5C`; the warning intervals execute
neither current-request nor remembered-history stores, leaving those values
unchanged. Between round 1 and round 2, the reset at `$626C` clears remembered
history; ordinary Up input then rebuilds it for round 2.

The pre-existing source contract admits inactivity only after its result,
human-count, outcome-index and signed-round gates. In these three sessions:

- Round 1 supplies the negative control. Message 6/outcome 10 otherwise
  qualify, but the signed round-number test bypasses inactivity. Both human
  flags survive all three stores in the normal retention loop.
- Round 2 is the first eligible round. Every case has initial flags `1/1/0`,
  count 2, standings `[2,0,1]`, saved ranked-human mask 3, lower-pair tie class
  offset 7, outcome index 10 and result-table byte `$63`.
- The high nibble of `$63` selects result message 6; the low bits supply
  rank-retention mask 3. The inactivity warning can replace the ordinary
  result announcement without recomputing the saved ranking.

The three cases each reached the intended branch on their first eligible
round, within the cap of three eligible rounds per case. No later eligible
round was needed. These deterministic paths do not establish how frequently
the behavior occurs in general play.

### Individual removal and delayed recount

The white-idle case reaches `$5F66` before dispatch. Its separate successor
executes the clear once, changing the flags to `0/1/0`, drawing the inactive
HUD marker and publishing scene `$24`. The following branch skips the red
test. Reversing the ordinary controls reaches `$5FAC`; its successor clears
only the red flag and publishes scene `$25`.

Both human score prefixes are `$0000`. The source compares the signed
two-byte packed-BCD prefix against `$0050`. R28 proves the observed low-score
cases, **not** the threshold or signed-edge cases.

The later retention loop ANDs its rank mask into the **current** human flags.
It therefore cannot re-enable a flag already cleared by inactivity. At the
recorded `$6114` endpoints, the surviving flags remain `0/1/0` or `1/0/0`, but
`HumanPlayerCount` is still 2 and the saved ranked-human mask is still 3.

Those cached fields are not live recounts. The source places a later human
recount in fighter initialization at `$63C4..$63F0`. The captured endpoints
precede that work, and advancing from round 2 can enter the round-3 shield
bonus first. R28 does not claim an observed immediate recount to 1 or label
the retained count a newly discovered gameplay defect.

### Both idle and the title path

The both-idle predicate is checked before either individual score-prefix
test. The recorded zero scores are observations, not extra gates on this
branch. The separate successor executes `$5FD0`, `$5FD4` and `$5FD8` once each,
clearing both flags and the count, draws two inactive markers and publishes
the lifeless-crowd warning. The saved ranked-human mask remains 3.

The warning capture stops at `$6002` **before** the mode-8 store. A further
continuation executes that store, clears outside-fight computer control at
`$6008`, takes `$600C->$61D2`, and reaches `$BE0` before dispatch. The final
title-render continuation then executes both `$BE0` and the `$24AC` title
entry once and displays the red logo animation. No ordinary `$60D0` retention
path runs in this both-idle chain.

This distinguishes a selected mode from an actual title call. Title
initialization subsequently clears round-point bytes and re-enables
outside-fight control. Old saved ranking fields are not a fresh ranking of
those cleared points.

The independent [inactivity audit](round-inactivity.json) checks all 19 raw
captures, exact source anchors, input events, stop phases, memory fields and
dispatch counts. Its 52 tests mutate in-memory copies only.

## Exact ties: six finite trials, no target witness

The ranking key is `(round points, high round-score byte, low round-score
byte)`, compared lexicographically as unsigned bytes with stable tie order.
Equal points alone are not sufficient, and equal score bytes are not
sufficient when points differ. An exact upper-pair tie is distinct from two
fighters tied below a higher-scoring third fighter.

The declared cap was three trials for a top-pair tie and three for an
all-three tie, with at most 4,000 frames per trial. All six completed their
ranking stops within that bound. No extra search was added after the misses.

The table below shows raw byte keys; `$14` and `$16` are hexadecimal byte
values, not decimal totals or an interpretation of the on-screen score.

| Trial | Keys in original slots 0 / 1 / 2 | Actual class | Stable ranks | Outcome index / table byte / saved message |
| --- | --- | --- | --- | --- |
| Upper target, Left | `(0,0,0)` / `(6,0,$16)` / `(0,0,0)` | Lower pair tied | `[1,0,2]` | `9 / $63 / 6` |
| Upper target, Down | `(0,0,0)` / `(0,0,0)` / `(2,0,4)` | Lower pair tied | `[2,0,1]` | `9 / $63 / 6` |
| Upper target, Up+Left | `(0,0,0)` / `(2,0,$14)` / `(6,0,$14)` | Strict ordering | `[2,1,0]` | `1 / $00 / 0` |
| All-three target, both Left | `(0,0,0)` / `(0,0,0)` / `(4,0,$14)` | Lower pair tied | `[2,0,1]` | `10 / $63 / 6` |
| All-three target, Left/Right | `(0,0,0)` / `(0,0,0)` / `(2,0,4)` | Lower pair tied | `[2,0,1]` | `10 / $63 / 6` |
| All-three target, both Down | `(0,0,0)` / `(0,0,0)` / `(2,0,4)` | Lower pair tied | `[2,0,1]` | `10 / $63 / 6` |

The first three use the original one-human checkpoint. The all-three trials
accept ordinary F2 for two humans and F10 for slower global foreground
pacing. F10 raw `$59` selects index 4, threshold 6; F6 would select the fastest
threshold, not the slowest. All gameplay remains live. Down and Up+Left can
produce attacks and are not described as harmless movement-only inputs.

Each trial stops at `$5D12` before ranking, then replays a short successor to
`$5E3C` after the saved-result store. Those successors complete zero whole
frames but execute 131 or 139 ranking instructions. Scene-message `$691`
remains `$FF`; only the selected result at `$694` is established. No rendered
target announcement is claimed.

All seven starts `$5DC8`, `$5DCC`, `$5DD2`, `$5DD6`, `$5DDA`, `$5DE0` and
`$5DE4` remain unexecuted. This is a bounded negative result, **not proof that
the paths are unreachable**. The [tie audit](round-ties.json) reconstructs
the keys, ordering, input acceptance, table selection and counts from all
12 raw captures. Its 28 tests reject false-positive tie and rendering claims.

## Reproducibility and evidence integrity

The [common replay driver](../runtime/rounds/README.md) validates complete
capture framing, input order and acceptance, observer settings, checkpoint
identity, actual instruction counters and stopped states. It rejects erased
dependencies and path aliases; dependent replay captures must use freshly
produced parents. Physical-log hashes are pinned as well as semantically
validated. All valid misses remain part of the canonical set.

All 31 cases were independently executed. The final
[comparison record](../runtime/rounds/replay-verification.json) matches
normalized logical traces, full per-address profiles, normalized complete
snapshots, every Chip RAM byte, exact framebuffer files and both exact
physical-observation files. Trace normalization removes only host
input/checkpoint paths and wall-clock duration/rate. Snapshot normalization
removes only its thumbnail timestamp; provenance is checked separately.

One verification-only trace, `inactive-both-message`, was later found missing
its summary despite the initial immediate replay checks passing. The cause
is not established. All 31 original canonical captures remained complete.
The failed verification output was preserved without repair, and its entire
seven-capture both-idle dependency chain was independently rerun in a new
directory. The final comparison records the incomplete file's identity and
uses that complete retry chain. It does not reconstruct missing data.

Verification executions are not extra gameplay evidence. Temporary replay
build outputs are not bundled; their comparison identities and the explicit
retry disposition are. There are no incomplete/excluded R28 canonical
attempts. Historical exclusions remain preserved as historical exclusions.

R28 adds explanatory COMMENT fragments at existing addresses and integrates
them into the regenerated readable source. It does not add labels or change
instruction operands, code/data classification or executable bytes. See the
[verification record](rounds-verification.txt) for the final source identity,
byte comparison and complete test results.

## What remains worth investigating

The next planned group is **high-score boundary behavior**, with ordinary
inputs and exact before/after evidence. It is separate from the low-score
inactivity examples above. Before starting it, pin down which table-comparison
boundaries can be reached from authentic checkpoints without state patches.

The top-pair/all-three question remains open. A useful future attempt should
begin with a more selective, bounded setup derived from the full three-byte
key and live input rules. Simply extending the same six unsuccessful paths
would not establish the missing condition. The high-score group can proceed
without treating those ties as solved.
