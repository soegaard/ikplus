# R31 — special contact shapes and five-plus-two point saturation

R31 carries out the seventh follow-up group identified in R26 with ordinary
two-human game inputs. **The shape-$23 substitution is now verified at a live
CPU/RAM boundary.** The paired shape-$13 geometry test and a five-plus-two
point saturation remain **unobserved in this bounded R31 campaign**. The
15 complete planned trials, their negative results, and three separately
declared controls are all retained and independently replayed.

This is a semantic gain, **not a new instruction-coverage gain**: all five
addresses of interest had already been executed incidentally somewhere in the
R21–R30 union. R31 does not retroactively claim first execution of any of them.

## Provenance and protocol

The exact retained R30 baseline archive is `ikplus-amiga-source-r30.zip`,
322,492,470 bytes, SHA-256
`8a43243804daa3d388b8618b519753ffb09d39c0253aeb4de76b27f1e0178ea7`.
The preceding 165-capture union and all original R30 evidence are preserved.

All R31 cases begin with the authentic R30
[`placement-two-human-root`](../runtime/placement-evidence/placement-two-human-root/final.vasnap)
checkpoint, SHA-256
`97121461dbbc2883af352bb74e9817887fe8789bd458e3b09c320f6598b58a31`.
It is a live two-human, mode-1 fight at frame 6161, with human flags [1,1,0],
X positions [36,82,122] and all three round point bytes zero. Physical
joystick **port 2 controls white/slot 0; port 1 controls red/slot 1**.

There are **no new RAM, pose, score, collision-mask, CPU-register, PC, game
code or random-state writes**, and no AI freeze. Ordinary key/joystick
commands are the only new interventions. The restored checkpoint inherits
R30's runtime-only disk-check bypass (three NOPs at `$180A..$180F`), while the
retail reconstruction keeps its original disk-check `JSR`. No game patch or
retail binary is distributed.

The native observer is **exactly the unchanged, verified R30 executable**:
11,902,824 bytes, SHA-256
`ba2564e1635dd38e2b15e24a4ab4dd7c1f21e2ba1fd715f40491ce1f3d2ec22e`.
R31 does not claim to have rebuilt that observer. Its unchanged source/core
and R30 startup/isolated-dispatch controls are pinned by
[`observer.json`](../runtime/contact/observer.json).

The [original protocol](../runtime/contact/protocol-initial.json) was frozen
**before** the fifteen-trial sweep; its SHA-256 is
`376cac29826fc0426290ce847770d683ac6bf473d2ffc7cb0da6b6d95f108b05`.
After all fifteen outcomes were known, but **before any continuation capture**,
the three dependent controls and their unchanged physical input script were
recorded in [the continuation amendment](../runtime/contact/continuations.json).
The [final protocol](../runtime/contact/protocol.json) references both
records. The [frozen replay plan](../runtime/contact-evidence/plan.json) pins
all snapshots, inputs, observer settings, expected results and dependencies.
Expected outcomes were measured after exploration, not predicted beforehand.

## The bounded original sweep

Each finite script begins from the **same unedited checkpoint**, not from the
previous trial's outcome. Six shape-$23 scripts vary convergence (12 or 24
frames) and attack/target onset difference (-8, 0, +8 frames). Six shape-$13
scripts vary the same convergence and onset (0, +8, +16 frames). The other
three scripts are neutral, white repeated attacks and red repeated attacks.

| Family | Complete trials | Actual result |
| --- | ---: | --- |
| Neutral control | 1 × 500 frames | No special-shape or saturation target dispatched |
| Shape `$23` phase sweep | 6 × 500 frames | No `$790A` dispatch |
| Shape `$13` phase sweep | 6 × 500 frames | No `$793A`/`$793E`/`$7942` dispatch |
| White repeated-attack scoring | 1 × 1,500 frames | White naturally reaches five, then six points; no `$7CFC` dispatch |
| Red repeated-attack scoring | 1 × 1,500 frames | **17 actual `$790A` dispatches**; no `$7CFC` dispatch |

All fifteen trials run to their declared frame limits. Static nominal move
tables give possible poses and controls; they do not force the live movement
phase, attack-type gate, target facing, geometry or hit result. It would be
incorrect to call any of the twelve fixed phase misses a successful contact
because their scripts requested a matching move.

## An actual shape `$17` → `$23` store

The score-red script is the first and only predeclared trial that dispatched
`$790A`. The recorded control uses **the same, already frozen input file** to
stop just before its first such instruction at elapsed frame 54. This is a
separate dependent capture, not an added adaptive movement search.

The stopped CPU state and *live* Chip RAM have:

| Item | Observed value | Source interpretation |
| --- | --- | --- |
| Acting fighter `$67B` | slot 1, red | Original attacker |
| Target fighter `$686` | slot 0, white | Original target |
| Attacker pose | `$12` (18) | Move `$06`-related attack pose |
| Target pose | `$20` (32) | Move `$05`-related target pose |
| Attack-type byte `$7D0` | `2` | Type-two special-shape condition |
| D0 low byte | `$17` (23) | Initially selected target contact shape |
| D1 low word / D2 / D3 | `2` / `$20` / `$12` | Independent CPU corroboration of type and poses |
| Contact-shape byte `$835` | `0` | Before the pending shape-store instruction |

The stop is at `$790A`, **before** `MOVE.W #$0023,D0` executes. The
predeclared next control resumes that exact checkpoint with neutral physical
inputs and stops at `$7912` zero complete frames later. Its raw instruction
profile consists of precisely:

1. `$790A`: `MOVE.W #$0023,D0` — select shape index `$23` (35).
2. `$790E`: `MOVE.B D0,$835` — store the new contact-shape byte.

The breakpoint at `$7912` itself has **not** dispatched. Comparing the
entire Chip RAM in the two full machine snapshots finds **exactly one byte
changed: `$835` from `$00` to `$23`**. D0's new low word is `$0023`; all
fighter poses and round-point bytes remain unchanged. Thus the report
establishes both the actual preconditions and the actual machine effect, not
merely a disassembly branch target or an inferred change.

A third control continues this post-store state for 25 ordinary frames. Its
round-point bytes remain [0,0,0]. The lossless converted framebuffer below
shows that later gameplay state. It does **not** demonstrate an isolated
pixel effect of the two instructions, a registered hit or a scored hit.

![Twenty-five-frame visible successor after the verified shape store](../runtime/contact-evidence/contact-shape23-visible/framebuffer.png)

## What remains unproved

**Geometry-seven special shape `$13`.** The source maps target pose `$1A`
to shape `$13` and, in the relevant nonzero-contact geometry path, compares
geometry against seven at `$793A`; the branch at `$793E` and clear at `$7942`
select different outcomes. The six bounded R31 trials never reach that
comparison. These locations were visited in *different earlier campaigns*,
but R31 supplies neither a fresh geometry-seven/non-seven paired control nor
a successful-hit demonstration.

**Five-plus-two point saturation.** The source's pending point increment at
`$7CEC`, wrapped addition at `$7CF0`, signed comparison at `$7CF4`, and
seven-point store at `$7CFC` describe a `5+2 → 7` case. The white scoring
trial naturally records five round points at sampled frame **1025**, then
six at its later mode-change event on frame **1379**. It never dispatches
`$7CFC`; neither that sample sequence nor the final [6,0,2] points supplies
a pre-award increment-two CPU witness. Although `$7CFC` had already
dispatched three times across R21–R30, those historical counters alone do
not prove this particular five-plus-two state. The six-cell HUD and round
exit likewise remain separate from a verified saturation event.

## Coverage and independent replay

| Measurement | R30 baseline | R31 cumulative |
| --- | ---: | ---: |
| Canonical complete gameplay captures | 165 | **183** |
| Frames executed | 215,611 | **225,190** |
| Instruction dispatches | 2,839,172,519 | **2,972,386,775** |
| Visited decoded instruction starts | 9,650 / 10,020 | **9,650 / 10,020** |
| Instruction-start coverage | 96.31% | **96.31%** |
| Unvisited starts / contiguous regions | 370 / 42 | **370 / 42** |
| Visited direct-call entries | 222 / 229 | **222 / 229** |

The **18 new canonical captures** execute **9,579 frames** and
**133,214,256 dispatches**. There are zero newly visited starts, no new
direct-call target, and no unexpected, odd or upper-address alias dispatches.
The R30 baseline already recorded `$790A` ten times, `$793A`/`$793E`/`$7942`
once each and `$7CFC` three times. This is instruction-dispatch accounting,
not branch coverage or a percentage of semantic understanding.

The [independent replay record](../runtime/contact/replay-verification.json)
has **PASS** for every one of the 18 captures with no retries. Each freshly
replayed dependent control uses its *fresh parent* snapshot. Trace contents
apart from host paths/durations, CPU dispatch profiles, physical input logs,
normalized complete snapshots, Chip RAM and framebuffers match exactly. These
verification executions are **not** counted again toward gameplay coverage.

The [semantic audit](contact-runtime.json) checks source encodings, original
inputs, frozen identities, exact before/after CPU and RAM, scoring samples,
historical target counters and bounded negative results. Its 30 additional
[offline regressions](../tests/test-contact-runtime.py) include adversarial
mutations of *private in-memory copies*, never canonical gameplay evidence.

No game bytes, instruction boundaries, source operands or labels are changed.
The next distinct R26 follow-up is **natural session, demonstration and
difficulty progression** (`$BE6`, `$6302`, `$638C`); shape-$13 geometry and
five-plus-two saturation remain explicit open questions, not implicit wins.

