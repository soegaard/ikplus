# International Karate Plus — annotated Amiga 68000 reconstruction (R35)

This project reconstructs a **single, readable Motorola 68000 assembly file**
from the **unpacked 1988 Amiga retail executable** of *International Karate
Plus* (IK+). It incorporates the existing, independently studied Stage 28
gameplay research and the [Amiga include
files](https://github.com/meithecatte/amiga-includes/tree/master/Include)
specified for this project.

**Result: verified byte-for-byte identical to the unpacked reference**.
See the [R35 verification record](docs/special-contact-verification.txt).

## R35 — two-point contact and the real five-plus-two boundary

R35 isolates three previously incomplete fighting-engine questions using
ordinary-input machine captures, with no game-state injection:

- **Human class two:** white hits blue at geometry 1, with equal contact
  anchors at the inclusive reach endpoint. Points change **3 → 5**, score
  **600 → 1000**, and the later image shows the floating 400 label.
- **Shared five-plus-two path:** a red-AI hit at geometry 6 has five points
  immediately before `ADD.B`. Exactly one Chip RAM byte changes **5 → 7**.
  The next seven-store executes once but changes no RAM: it writes 7 over
  the already stored 7. Six pips are drawn and the next round check enters
  mode 3. This is an AI witness, not a human-at-five capture.
- **Shape `$13`:** geometry 0 clears only the contact-shape byte; geometry 6
  retains it with no RAM change during the comparison. The visible pose
  does not change. Shape selection and two-point class selection are
  different tests using different geometry codes.

**Geometry seven remains open.** The fixed turn setup did not finish turning
either human; all four following finite phase probes missed and are retained
as failed-setup results. This is not an impossibility claim. The original
retail disk check remains deferred.

All **20 new captures** independently reproduce exact machine state,
physical logs, execution counters and framebuffers. The R34 native observer
is reused unchanged. The cumulative union is now **219 captures, 286,677
frames and 3,774,928,257 dispatches**. Instruction-address coverage remains
**9,653/10,020 (96.34%)**; this round strengthens semantic evidence rather
than adding new instruction addresses. All historical R34 files remain
present and all historical runtime evidence remains byte-identical.

Start with the [R35 investigation](docs/special-contact-investigation.md),
[exact runtime audit](docs/special-contact-runtime.json),
[coverage report](docs/special-contact-coverage.json),
[replay record](runtime/special-contact/replay-verification.json),
[regression results](docs/special-contact-regressions.json), and
[reproduction instructions](runtime/special-contact/README.md).

## R34 — a real fighting hit and its score/pip update

R34 returns to the **ordinary fighting engine** while leaving the retail
disk-check task deferred. A real two-human joystick sequence reaches the
contact-commit instruction `$7B30` at frame +117. The live machine identifies
white attacking red with pose `$15`, target pose `$20`/shape `$17`, attack
index 4 and an eligible lane-2 contact: anchors 81 and 84, reach width 5,
oriented delta 2. The geometry-zero branch selects **class one**.

An authentic **zero-complete-frame continuation** executes the hit, packed-BCD
scoring and point add, stopping before the pip count read at `$7D02`:
red's hit class changes `0→1`, white's points `0→1`, and white's round and
total score BCD hundreds `00→02`, i.e. **200 points**. The two full Chip RAM
snapshots differ in exactly 85 bytes: 50 stack, 11 game-state and 24
double-buffer score-glyph bytes. A 25-frame successor executes six pip paints
and shows the fallen red fighter and floating 200-point label.

Four predetermined ordinary-input continuations from a naturally earned
**five-point** checkpoint miss the class-two branch `$7AF4`; a
five-plus-two-to-seven **runtime witness remains open**, although the source
arithmetic is understood. All eight new canonical captures and all misses
pass independent complete native replay. The fresh observer was rebuilt from
the same pinned sources; its binary checksum differs from the older R30
observer and is explicitly recorded as such.

| Measurement | R33 | R34 |
| --- | ---: | ---: |
| Canonical gameplay captures | 191 | **199** |
| Emulated frames | 277,610 | **280,177** |
| Visited instruction starts | 9,653 / 10,020 | **9,653 / 10,020 (96.34%)** |
| Unvisited starts / regions | 367 / 41 | **367 / 41** |
| Direct-call targets | 222 / 229 | **222 / 229** |

See the [R34 investigation](docs/fighting-investigation.md),
[exact CPU/Chip-RAM audit](docs/fighting-runtime.json),
[199-run coverage](docs/fighting-coverage.json),
[native replay record](runtime/fighting/replay-verification.json) and
[reproduction instructions](runtime/fighting/README.md). All earlier
historical captures, original source bytes and maintained addresses are
preserved. The next open follow-ups include shape-`$13` geometry and a
genuine class-two award from five points; the retail disk check remains
explicitly **out of scope**.

## R33 — static AI producer and bottom-clipping audit

R33 completes **group 9** of the R26 follow-up roadmap, auditing three
unvisited instruction regions **without altering the game or running new
emulator captures**. The source comments, exact original-opcode checks,
finite-domain analysis and 62 adversarial regression tests are reproducible.

- **AI `$7088`: conditional, still open.** All 256 possible active-move bytes
  restrict loaded frame cursors to 0–242. No loaded frame has both human
  hold `$08` and threat `$40`. None of 41 nominal moves admits a held
  frame followed later by threat within the same move. Two aliased IDs
  `$48/$54` in an **upper-approximate** AI request set permit that sequence
  on paper; a real handoff preserving a human hold counter is **not
  established**, so neither reachability nor universal impossibility is
  claimed.
- **Restore bottom clip `$1BCE8`: bounded exclusion.** All four identified
  callers (scene pointer, high-score border, ball restore, bomb fuse) have
  admitted Y/height sums below the clipping threshold when initialized by
  the known source paths. This proof includes byte wrapping, inactive
  slots, and carry in the four-ball 16-bit D2 loop.
- **Collision bottom clip `$1BDFA`: bounded exclusion.** The sole established
  ball collision caller has height 11; the post-reflection floor-85 ball
  domain omits the exact stored-Y clip preimage 94–103. Unknown writers,
  changed floors and new direct callers are outside both exclusions.

| Measurement | R32 | R33 |
| --- | ---: | ---: |
| Canonical gameplay captures | 191 | **191 (unchanged)** |
| Emulated frames | 277,610 | **277,610 (unchanged)** |
| Visited instruction starts | 9,653 / 10,020 | **9,653 / 10,020 (96.34%)** |
| Unvisited starts / gaps | 367 / 41 | **367 / 41** |
| Direct-call entries | 222 / 229 | **222 / 229** |
| New bounded static tests | — | **62** |

See the [R33 investigation](docs/producer-investigation.md),
[machine-readable contract](docs/producer-domains.json),
[historical preservation audit](docs/producer-preservation.json) and
[verification record](docs/producer-verification.txt). The full archive
preserves all R19–R32 original captures and offline tests. The smaller
source-and-tools archive intentionally omits raw captures and tests;
it still contains the readable source, annotations and static report.

Next, R26 **group 10** requires an independently provenance-checked
retail disk and boot route to examine the original disk-check behavior.
The existing runtime bypass with three NOPs at `$180A` is insufficient;
R33 does **not** assume access to a genuine retail disk.

## R32 — real title return and two-human difficulty cap

R32 completes the **eighth bounded follow-up group** from the R26 roadmap:
natural title, no-human demonstration and bonus difficulty transitions.
Four finite trials start from **authentic R19/R28 checkpoints** with only
ordinary physical inputs. Two qualifying first arrivals are followed by
separately declared, zero-frame before/after machine-state controls and
25-frame visible successors. All eight captures passed independent replay.

The R28 both-idle title caller `$BE0` naturally returns after **2,877
frames** to `$BE6`; the one-instruction branch continuation changes **no
Chip RAM bytes**. An authentic R19 two-human session naturally reaches the
mode-5 bonus cap at `$638C` after **1,493 frames**, with difficulty 6.
Executing `$638C` and `$6392` changes **only `$83D`: 6 → 5**. Neither proof
uses a synthesized CPU state, RAM patch, AI freeze or changed game code.

Both independent 24,000-frame no-human demonstrations are **bounded misses**
for `$6302`: each advances eight actual rounds but naturally restarts its
session and difficulty state instead of reaching the wrap store. No
universal unreachability claim is made.

| Measurement | R31 baseline | R32 |
| --- | ---: | ---: |
| Canonical gameplay captures | 183 | **191** |
| Emulated frames | 225,190 | **277,610** |
| Visited decoded instruction starts | 9,650 / 10,020 | **9,653 / 10,020** |
| Instruction-start coverage | 96.31% | **96.34%** |
| Unvisited starts / regions | 370 / 42 | **367 / 41** |
| Direct-call entries | 222 / 229 | **222 / 229** |

The eight new captures contribute **52,420 frames and 678,683,019
dispatches**. The three new executed instruction starts are exactly `$BE6`,
`$638C`, `$6392`. All earlier evidence is retained, and retail source
assembly bytes remain unchanged.

Start with the [R32 investigation](docs/progression-investigation.md),
[exact runtime audit](docs/progression-runtime.json),
[updated coverage](docs/progression-coverage.json),
[unvisited partition](docs/progression-progress.json) and
[replay instructions](runtime/progression/README.md).
The [independent replay record](runtime/progression/replay-verification.json)
checks all eight captures with no retries; those verification runs are not
added to the gameplay coverage totals.

At the R32 handoff, R26 **group 9** was the next task: a static producer
audit of the AI threat/hold path and bottom-clipping branches. That audit
is now documented above under R33; the R32 no-human wrap and earlier
bounded misses remain open.

## R31 — authentic special contact-shape store and bounded scoring trials

R31 takes up the seventh R26 follow-up group. It executes **15 fixed
ordinary-input trials** from the same authenticated two-human checkpoint, then
three separately predeclared dependent controls. The existing red-attack
trial naturally reaches the special type-two pose pairing at `$790A`.

A genuine stopped CPU state records **red attacker pose `$12`, attack type 2,
white target pose `$20`, initially mapped contact shape `$17`**. A separate
zero-frame, two-instruction continuation changes **exactly one Chip RAM byte:
`$835` from zero to `$23` (35)**. A 25-frame ordinary successor awards no
points; this is a verified shape substitution, not proof of a scored hit.

The six bounded shape-`$13` phase attempts do **not** reach `$793A`. The
white repeated-attack case naturally reaches five then six points but does
**not** produce a five-plus-two award or dispatch `$7CFC` in this round.
All complete misses are retained. The 18 canonical captures passed an
independent full replay with no retries.

| Measurement | R30 baseline | R31 |
| --- | ---: | ---: |
| Canonical gameplay captures | 165 | **183** |
| Visited decoded instruction starts | 9,650 / 10,020 | **9,650 / 10,020** |
| Instruction-start coverage | 96.31% | **96.31%** |
| Unvisited starts / regions | 370 / 42 | **370 / 42** |
| Direct-call entries | 222 / 229 | **222 / 229** |

The **18 new captures** add **9,579 frames and 133,214,256 actual instruction
dispatches** but *no* newly observed instruction starts. All contact target
opcodes had already been visited incidentally in earlier rounds; R31 adds
stronger causal before/after RAM evidence. The source, labels, opcode operands
and retail image remain unchanged apart from explanatory comments.

Start with [the R31 investigation](docs/contact-investigation.md),
[the exact semantic report](docs/contact-runtime.json),
[progress against the unchanged R26 partition](docs/contact-progress.json),
and [replay instructions](runtime/contact/README.md).
[Independent replay verification](runtime/contact/replay-verification.json)
checks all 18 captures against fresh executions and excludes those checks
from gameplay coverage. The next distinct group concerns natural title,
demonstration and difficulty progression; the two unfinished R31 targets
remain open.


## R30 — bounded crowded-placement trials and verified drawing controls

R30 completes the sixth R26 follow-up group as a **bounded investigation**.
Six predeclared ordinary-input trials reach the actual scene-message placement
gate. None leaves a longest free interval below six cells: the observed lengths
are **17, 32, 11, 13, 11 and 7**. The 23-instruction narrow adjustment therefore
remains without a gameplay witness. All complete misses are retained.

The first smallest-gap case and the widest control are continued through
centering, stored columns, actual drawing calls, buffer publication and a
25-frame visible successor. Their source-derived placement predictions match
the raw workspace and CPU checkpoints. The closest case is a seven-cell
trailing gap, not a narrow-path success.

| Measurement | R29 baseline | R30 |
| --- | ---: | ---: |
| Complete canonical gameplay captures | 146 | 165 |
| Visited decoded instruction starts | 9,645 / 10,020 | 9,650 / 10,020 |
| Instruction-start coverage | 96.26% | 96.31% |
| Unvisited instruction starts | 375 | 370 |
| Contiguous unvisited regions | 42 | 42 |
| Visited direct-call target entries | 222 / 229 | 222 / 229 |

The **19 new captures** contain **9,550 emulated frames**. Five new instruction
starts are incidental top-pair-tie witnesses in three placement trials;
**none is a planned narrow-placement target**. The all-three-tie selector and
R29's near-bottom qualifying-score viewport remain open. No labels, instruction
operands, code/data boundaries or game bytes change.

R30 also corrects a planning typo: the R26 X=[24,84,132] example has its first
longest gap at start12, length5; 17 is the exclusive end. The historical R26
reports remain unchanged and the correction is explicit in this round.
The local model preserves byte arithmetic, signed tests, the marker's
do-while behavior, full indexed pose-byte access and bounded correction loops.
Its synthetic fixtures do not enter gameplay coverage.

The native observer was rebuilt from the exact retained sources and pinned
core patch. Its new executable hash is recorded separately; it is not
represented as the old R29 binary. Startup machine-state/framebuffer and
isolated dispatch-fixture controls pass before the campaign.
An explicit pre-continuation amendment corrects a provisional publication
breakpoint to the real instruction boundary at $663A; no capture used the
invalid provisional address.

Start with [the R30 investigation](docs/placement-investigation.md),
[semantic evidence](docs/placement-runtime.json),
[progress against the R26 partition](docs/placement-progress.json), and
[replay instructions](runtime/placement/README.md).
[Independent replay verification](runtime/placement/replay-verification.json)
compares all 19 cases with fresh parent-dependent executions. Verification
runs do not add gameplay coverage.



## R29 — high-score source, rejection and draw order

R29 runs the fifth follow-up group from R26 in the **local native emulator**.
It confirms the second-human score source, follows a genuine nonzero rejection
through both messages into the browser, and records both naturally selected
fighter/text drawing orders. The three bounded attempts at a near-bottom
qualifying score all finish below the cutoff; **that viewport case remains
open**. All completed misses are included.

| Measurement | R28 baseline | R29 |
| --- | ---: | ---: |
| Complete canonical gameplay captures | 115 | 146 |
| Visited decoded instruction starts | 9,636 / 10,020 | 9,645 / 10,020 |
| Instruction-start coverage | 96.17% | 96.26% |
| Unvisited instruction starts | 384 | 375 |
| Contiguous unvisited regions | 45 | 42 |
| Visited direct-call target entries | 222 / 229 | 222 / 229 |

The **31 new captures** contain 16,154 emulated frames. They add **nine
instruction starts**: seven planned targets and two incidental contact tests.
No labels, instruction operands, code/data boundaries or game bytes change.

The useful distinctions are:

- The recorded score-copy path selects red's score of zero, not white's 2,800
  or the computer's 9,100. It follows the zero byte-sum bypass and is not
  miscounted as a nonzero comparison rejection.
- A separate white-player score of 2,000 is compared against the actual
  5,100-point cutoff, followed through the nonqualification warning, practice
  warning and browser. Both human flags are cleared; the cached human count
  remains 1 at these boundaries.
- Two ordinary browser entries naturally select the two drawing orders.
  Before/after checkpoints prove the drawing calls, shadow filter and buffer
  publication. Complete visible frames are retained; unlike game states are
  not presented as a pixel-matched visual experiment.
- Three finite red Down pulses of 120, 240 and 360 frames all leave red at
  5,000 points. Each reaches the correct sole-red candidate route, but none
  qualifies. The bottom-row clamp is still a source contract without a live
  witness in this campaign.
- Qualifying initials completion returns toward the title; rejection enters
  the browser. These are distinct continuation paths.

Start with [the R29 investigation](docs/highscore-investigation.md),
[replay instructions](runtime/highscore/README.md), and
[progress against the unchanged R26 partition](docs/highscore-progress.json).
The [independent replay record](runtime/highscore/replay-verification.json)
checks fresh parent-dependent executions against all retained captures.
Verification reruns do not add gameplay coverage.

The full archive retains all earlier evidence. A separate, smaller
source-and-tools archive supports reading and byte-identical assembly without
the large runtime corpus; its `README-SOURCE-BUNDLE.txt` describes what is
omitted. Full regeneration and runtime audits require the full archive.

## R28 — retained inactive-player and bounded tie trials

R28 tests the fourth follow-up group from R26 in the **local native emulator**.
Three ordinary two-human sessions establish the separate white-player,
red-player and both-player inactivity outcomes. Six bounded tie trials produce
five lower-pair ties and one strict ordering; **none produces an exact top-pair
or all-three tie**. Those complete misses are retained as evidence.

| Measurement | R27 baseline | R28 |
| --- | ---: | ---: |
| Complete canonical gameplay captures | 84 | 115 |
| Visited decoded instruction starts | 9,610 / 10,020 | 9,636 / 10,020 |
| Instruction-start coverage | 95.91% | 96.17% |
| Unvisited instruction starts | 410 | 384 |
| Contiguous unvisited regions | 47 | 45 |
| Visited direct-call target entries | 222 / 229 | 222 / 229 |

The **31 new captures** execute 20,853 frames and add **26 instruction starts**:
25 planned inactivity instructions and one incidental contact instruction.
The seven exact top-pair/all-three-tie targets remain unvisited. No game bytes,
labels, operands or code/data boundaries change.

The most useful observations are:

- Round 1 bypasses inactivity in all three cases; round 2 reaches the intended
  removal path. The decision uses the **last nonzero translated move request**,
  not simply the joystick position at the end of the round.
- An individually idle white or red player receives a distinct warning and
  loses its human-control flag. The later rank-retention loop does not restore
  that flag. The stored human count remains 2 at these observed boundaries;
  it is not an immediate recount of the active flags.
- Both idle players take a different branch: both flags and the count are
  cleared, the lifeless-crowd message is shown, and a separate continuation
  executes the actual title-dispatch call.
- The saved ranked-human mask remains 3 after every removal. It describes the
  pre-removal ranking, not current participation.
- Equal visible points alone do not establish an exact tie. The ranking key
  also contains the two round-score bytes. The six tie trials stop after
  result selection, before announcement rendering.

Start with [the R28 investigation](docs/rounds-investigation.md),
[replay instructions](runtime/rounds/README.md), and
[current progress against the R26 review](docs/rounds-progress.json).
The complete earlier work remains included. High-score boundary cases were
the next investigation at R28; the R29 section above records the later results.

All 31 canonical cases have independent replay comparisons for normalized
traces, per-address profiles, complete normalized snapshots, Chip RAM,
framebuffer files and exact physical-access logs. The
[comparison record](runtime/rounds/replay-verification.json) discloses one
verification-only trace found incomplete at a later check and the separate
seven-capture dependency-chain retry. No missing records were reconstructed;
the original canonical captures are intact. Verification reruns are not added
to the coverage union.

## R27 — retained first three planned replay groups

R27 runs the requested experiments in the **local native emulator**, with
ordinary keyboard/controller input and the unchanged observation code. It
connects the requested scenery events, German text consumers, and auxiliary
message drawing to actual instruction counters, stopped machine states and
rendered frames. There are no new labels, code/data boundaries or game bytes.

| Measurement | R26 baseline | R27 |
| --- | ---: | ---: |
| Complete canonical gameplay captures | 58 | 84 |
| Visited decoded instruction starts | 9,570 / 10,020 | 9,610 / 10,020 |
| Address coverage | 95.51% | 95.91% |
| Unvisited instruction starts | 450 | 410 |
| Contiguous unvisited regions | 63 | 47 |
| Visited direct-call target entries | 222 / 229 | 222 / 229 |

The **26 new captures** execute 27,435 frames and add **40 instruction starts**:
all **23 planned targets**, plus **17 incidental route witnesses**. Complete
misses remain in the corpus. One incomplete technical capture is retained
separately and excluded. These are checkpoint-based workloads, not one
uninterrupted game; dispatch coverage is not branch coverage or a percentage
of recovered source meaning.

The useful new observations are:

- PAC, FISH, BIRD and PERI reach their exact request stores and consumers.
  Fish acknowledges its request during initialization; birds retain theirs
  throughout the flight. The sampled transition bounds are documented.
- GERM selects the result-panel width, German stream, ranked fighter names
  and high-score headings. A real `$5F` byte is skipped in the scene text,
  producing `UNBEDINGT BEN`; the separate high-score font path displays the
  same encoded umlaut in `GÜRTEL`. This legacy behavior is preserved.
- ID19 is drawn before the shadow filter. Exact before/after snapshots match
  the original glyph and filter models over the entire 32,000-byte bitmap.
  The published ID19 line is not clearly legible in the retained raster, so
  the report does not claim otherwise.
- Help accepted during mode-3 results retains hold 250 through recovery and
  remaining-time award drawing. Both distinct callers now have witnesses.

Start with [the R27 investigation](docs/phase1-investigation.md),
[replay instructions](runtime/phase1/README.md), and
[current progress against the R26 review](docs/phase1-progress.json).
The old R26 review and its zero-counter source markers remain historical;
the new R27 comments explicitly add the later observations.

All 26 cases were independently replayed and compared: normalized traces,
per-address counts, normalized complete snapshots, Chip RAM and framebuffer
files match. The [comparison record](runtime/phase1/replay-verification.json)
also records the repeated shadow group after one verification trace was found
incomplete. Repeated verification executions are not added to coverage.

## R26 — retained historical gap audit

R26 turns the remaining coverage gaps into a bounded, reviewable investigation
plan. Every one of the **450 unvisited decoded instructions**, grouped into
**63 contiguous regions**, is accounted for. Four mixed-purpose regions are
split along their actual instruction boundaries; the complete review has
**79 classification parts**.

This is a **static audit, not a new emulator campaign**. The retained 58 R21–R25
captures still visit **9,570 of 10,020 instruction starts (95.51%)**, and
**222 of 229 direct-call entries**. A zero counter does not mean a routine is
unknown or unreachable. In particular, R19 already observed the four requested
scenery events, but those captures have no full instruction counters.

| Reviewed class | Instructions | What it means |
| --- | ---: | --- |
| Ordinary-input candidates | 113 | Concrete normal-input scenarios worth testing; not new runtime results |
| Timing/hardware candidates | 3 | Entry depends on the actual interrupt/service conditions |
| Producer/data-contract-gated | 69 | The reviewed normal producers do not supply the necessary state or data |
| Residual islands and their internal helpers | 189 | No external entry in the established unchanged-code graph |
| Retail disk-check path and its failure consumers | 72 | The uploaded variant omits the original check call |
| Unresolved producer bounds | 4 | Two clipping gates need a complete coordinate-lifetime argument |

The reproducible inventory decodes **1,909 direct transfers** and keeps them
separate from possible sequential continuations, the **68 stored dispatch
pointers plus two immediate callbacks**, and vector/rewritten-return references.
It validates the exact region partition, source instruction operands, pointer
operands and the unchanged baseline against the raw captures. Recorded source
dispatches are **not** presented as recorded branch outcomes.

The most useful distinctions are now explicit:

- German scene messages, ranked names and high-score headings use different
  consumers from the already captured German Help text.
- Ordinary ID19 auxiliary text is drawn before shadows. Help accepted during
  results can persist into recovery and remaining-time award drawing.
- The ignored-text-byte test and the absent `$9E` normal-height command are
  separate subpaths, even though they share one coverage gap.
- The alternate title layout and optional music timing byte have no established
  nonzero producer in the reviewed image. Longer play alone is not a plan for
  reaching them.
- The retail disk region contains a live scan, a CPU-mask-gated completion
  handler, a live finish helper, and a separate residual drive-pulse island.
  A stored vector is not evidence that the CPU accepted an interrupt.

Start with [the complete R26 audit and ten ranked follow-up groups](docs/unvisited-regions.md).
[The machine-readable inventory](docs/unvisited-regions.json) includes exact
incoming references and per-part conditions; the three maintained reviews are
in `docs/unvisited-reviews`. Fourteen explanatory source-comment sections and
generated audit markers make the key findings visible directly in `ikplus.asm`.
No labels, operands, code/data boundaries or executable bytes are changed.

Recheck the historical audit without running an emulator:

```sh
python3 tools/analyze-unvisited-regions.py --check
python3 tests/test-unvisited-regions.py
```

All earlier source research, runnable tools, planners, fixtures and runtime
evidence remain included. The seven unresolved data fields are still unnamed.

## Retained R25 work

The [R25 verification record](runtime/ball-completion/source-verification.txt)
is retained with its original evidence.

R25 verifies a complete **64-ball shield turn without a hit**, using ordinary
joystick inputs in the local native vAmiga emulator. Six independent continuous
replays start at the original shield-entry checkpoint. They isolate the spawn
completion store, the successful drain, the **5,000-point completion award**,
and the eventual return to the ordinary game mode.

The selected player's score rises from **6,400 to 11,400**, with the other
players' scores unchanged. All 64 balls are deflected in this run. The game's
general completion rule is not a count of deflections: it limits births to 64,
sets a separate completion flag on a later eligible spawn check, and waits for
all four counted ball slots to drain without a hit. At the completion-flag
store this run has 64 births but only 63 deflections.

The independent replay reaches the success gate at elapsed frame **3,065**.
Its complete **2,097,152-byte Chip RAM** matches the planner's frozen candidate;
this is not a claim that every CPU, chipset or debugger field is identical.
The new source comments also explain that neutral input **holds the current
shield position**, rather than centering it.

The 58 combined R21–R25 captures visit **9,570 of 10,020 decoded instruction
starts (95.51%)**, **24 more** than R24. Direct-call entries remain **222 of
229**. Planner branches and test fixtures are excluded. This is recorded
instruction execution, not complete branch coverage or a percentage of
recovered meaning. The seven unresolved data fields remain unnamed; this
stage observes only seven already-understood initializer writes to `$08DA`
across its separate replays.

Start with the [R25 investigation](docs/ball-completion-investigation.md) and
[replay instructions](runtime/ball-completion/README.md). The complete source,
inputs, planner, raw captures, snapshot comparisons and offline validators are
included. All earlier source analysis and runtime evidence remain included.

## Retained R24 work

The [R24 verification record](runtime/late-bomb/source-verification.txt) is
retained with its original evidence.

R24 reaches a complete **32-bomb turn without a hit**, using only ordinary
joystick inputs in the local native vAmiga emulator. A separate branching
planner found the sequence; the unchanged observation runner replayed it from
the original checkpoint. The retained before/after snapshots prove the
**5,000-point success award**, with the other players' scores unchanged.

The late fuse behavior now has direct execution evidence. Bomb 27 receives an
initial wait of 2 before the shared wait is cleared. Bomb 28 receives an initial
wait of 0. The completed turn executes six shared-wait clears and six early
explosions. Two short checkpoint continuations isolate the clear instruction
and the next allocation; their exact parent snapshots are authenticated.

The combined R21–R24 captures visit **9,546 of 10,020 decoded instruction
starts (95.27%)**, a gain of **17** over R23, across 52 recorded gameplay
segments. **222 of 229 direct-call target entries** are observed. These are
execution measurements; they do not measure recovered meaning or complete
branch coverage. The nine new canonical segments execute 29,298 frames.
Planner branches and the rejected incomplete trace are excluded from these totals.

A second audit explains an important collision detail in the retained R23
first-hit snapshot. The current pose is `$3B`, while the published collision
buffer exactly matches mirrored pose `$0C`. The work buffer matches `$3B`.
Both identities are checked across all 8,000 bytes; this demonstrates the
buffer distinction at this checkpoint without assuming a fixed frame delay.

Start with the [R24 investigation](docs/late-bomb-investigation.md),
[late bomb-turn contracts](docs/late-bomb-runtime.md), and
[published collision-mask audit](docs/published-bomb-mask.md).
[runtime/late-bomb](runtime/late-bomb/README.md) provides the exact inputs,
checkpoint-aware replay script and provenance, plus the separate planner source.
All earlier source analysis and runtime evidence remain included.

The **seven unresolved data fields remain unnamed**. The complete R24 physical
captures record no transfers to their eight watched bytes. The full assembly
retains every original byte, the existing 2,643 maintained runtime-address
names, and the existing code/data boundaries.

## Retained R23 work

R23 added seventeen local experiments and a bounded audit of two residual
mask regions, reaching 9,529 listing starts. Its opposite-facing kick snapshot
records horizontal velocity +1.0, vertical velocity −3.0, flags `$13` and
gravity `$30`; the full replay reaches the following 100-point award.

R23's best traversal schedule reached seventeen bomb births. The captures
established random-column selection after the six initial columns, the spawn
interval floor and right-edge drawing/contact clipping. R24 builds on that
safe opening to reach the late-fuse and success branches.

The residual-mask audit accounts for 87 unvisited instructions without claiming
universal dead code. See the [R23 investigation](docs/bonus-investigation.md),
[opposite-facing kick](docs/opposite-kick.md),
[survival trials](docs/bomb-survival.md),
[contact experiments](docs/bomb-contact.md), and
[mask reachability audit](docs/mask-reachability.md).

## Retained R22 work

R22 added nine local experiments, raising coverage by 160 instruction starts.
It established held-pose release and backward walking, three mirrored bomb-kick
commits, title/help/reset paths, manual high-score browsing and initials timeout.
The [R22 investigation](docs/targeted-runtime.md) and
[fighter/bomb report](docs/fighter-bomb-probes.md) retain the detailed evidence.

The [music audit](docs/music-reachability.md) found no command events for four
unvisited handlers in the loaded closed voice sequences. The
[retail disk audit](docs/retail-disk-path.md) identified missing inherited drive
selection in the available checkpoint and separated the live finish from a
residual delay caller. No restored retail-check execution is claimed.

## Retained R21 and earlier work

R21 adds **instruction-execution coverage** to the local native vAmiga runner.
The three baseline replays visit 8,658 of the 10,020 decoded instruction
start addresses. Targeted keyboard commands and ordinary joystick play raise
that to **9,352 addresses (93.33%)**, including **222 of the 229 direct-call
target entries**. This measures execution in the recorded scenarios, not the
percentage of source reconstructed or the completeness of every branch.

The high-score investigation reaches **8,900 points** through the game's own
fighting and round logic, then enters **AEX** with the joystick. Independent
snapshot decoding confirms the score, the candidate's stable position after
an equal existing score, and all three stored initials. Other probes exercise
pause, freeze/resume, warm title restart, language/help, sound options and the
alternate shield graphic. An initial shield probe accepted the command but
missed the drawing branch; the corrected probe reaches that consumer.

The [coverage investigation](docs/instruction-coverage.md) explains the results,
the seven unvisited direct-call entries and the distinction between unvisited
code and unresolved data. All **seven unresolved data fields remain unnamed**.
The recorded instruction starts match the listing except for the three known
uploaded NOPs replacing the retail disk-check call; no other unexpected start
or first-opcode change was observed. The full R19/R20 runners and evidence are
retained, and [runtime/coverage](runtime/coverage/README.md) contains the new
core patch, driver and replay scripts.

R20 observes actual **physical Chip RAM transfers** to the eight bytes occupied
by the seven unresolved fields. It extends the local native vAmiga runner to
record CPU reads and writes after memory mapping, and chipset DMA accesses.
Separate read and write records expose the read-before-write behavior of the
68000's memory `CLR` instructions. These bus reads do not establish a use of
the previous value by the game.

The [physical-memory investigation](docs/physical-runtime.md) explains the
measured results, isolated observer controls, snapshot/framebuffer comparison
and remaining limits. The [physical runner](runtime/physical/README.md) includes
the full core patch and replay instructions. All seven field meanings remain
unresolved; this stage strengthens the evidence without inventing names or
changing executable bytes. The R19 evidence and runner remain intact.

R19 added native execution evidence for the seven unresolved fields. A local
vAmiga runner now reproduces keyboard commands, two-player controller input,
ordinary round progression and both bonus modes. It records exact stopped
instructions and register state, periodic game-state samples and reusable
checkpoints. The game advances through its own code; the runner does not patch
RAM or force execution into a mode.

The [runtime investigation](docs/native-runtime.md) distinguishes observed
initialization, generic random-memory reads and dedicated semantic use. All
seven field meanings remain unresolved. No routine, runtime-address name,
instruction range, constant or executable byte is added by this stage.
The [input-path guide](docs/native-input-paths.md) explains how the real controls
reach the bonus rounds, and [runtime/README.md](runtime/README.md) contains the
build and replay commands. The complete runner and measured evidence are included.

The source retains R18's operand improvements:

R18 replaces literals in **108 existing instructions** with verified names
and expressions: eighteen title-particle instructions, seventy-two shared
sprite instructions, and eighteen audio-control instructions. The changes
connect the existing runtime analysis directly to the operands in the source.

The particle constants distinguish six record fields, a twelve-byte stride,
the 300-record population, the leading group of 25 and the six fractional
coordinate bits. The planar constants give separate names to screen-plane,
collision-mask and scenery-stencil strides even where their values are all
40 bytes. Audio commands use ten definitions from the external Amiga includes,
and two immediate sample addresses now use their established labels.

There are **39 source-defined assembly constants**: the retained 25 music
offsets/stride, ten particle constants and four geometry constants. The new
[constant index](docs/assembly-constants.md) separates these values from
runtime addresses and include-defined hardware bits. The build verifier checks
their actual values in the assembler's symbol table.

The source retains **2,643 maintained runtime-address names**, **10,020 decoded
instructions** and **40,378 instruction bytes**. No runtime-address labels,
CPU ranges or pointer ranges are added. All seven remaining automatic data
fields stay unresolved. Earlier subsystem research, R15's naming audit,
R16's boundary/music-data work and R17's water/font/startup work are included.

All **229 direct-call target addresses** in the decoded listing have
descriptive names and start at decoded instructions. These targets are
unchanged from R17. All **five computed JSR** and
**two computed JMP** sites are checked against a separate dispatch manifest:
68 stored pointers plus two immediate callback choices. This coverage
statement applies to the decoded instruction set, not every possible path
through the executable.

| Reference fact | Value |
| --- | --- |
| Architecture | Motorola 68000, Amiga OCS-era custom chips |
| Original runtime load address | `$00000600` |
| Unpacked binary length | 362,496 bytes |
| SHA-256 | `009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d` |
| Assembler tested | vasm M68k, Motorola syntax, binary output, `-no-opt` |
| Disassembler tested | IRA 2.09 |
| Maintained runtime-address names | All 2,643 checked against vasm's assembled values |
| Source-defined assembly constants | All 39 checked separately against vasm |
| Audio include constants used by R18 | All 10 checked against vasm |

## Start here

**`source/ikplus.asm`** is the completed assembly listing. It includes:

- Original byte-exact instructions and original data/bitmaps.
- Descriptive names at the verified entry points. Unknown addresses retain
  `LAB_*` labels rather than guessed functionality.
- Large section comments explicitly distinguishing **what the player sees**
  from **how the data is represented**, followed by relevant implementation
  details where known.
- Symbolic custom-chip and CIA register offsets via Amiga system includes.
- The original runtime addresses and opcode bytes as disassembler comments.

Start with [fighting-engine.md](docs/fighting-engine.md) for the normal
fighting loop, then use [address-map.md](docs/address-map.md) to find the
corresponding routines and tables. [data-representation.md](docs/data-representation.md)
explains planar graphics and the bonus game's 8.8 fixed-point state.
[fighter-animation-tables.json](docs/fighter-animation-tables.json) contains
the independently extracted move boundaries and parallel animation streams.
[fighter-contact-tables.json](docs/fighter-contact-tables.json) preserves the
attack arrays, reaction descriptors and target contact shapes.

The new R21 reading routes are:

| Interest | Guide |
| --- | --- |
| Baseline and targeted execution, unvisited code and remaining unknowns | [Coverage investigation](docs/instruction-coverage.md), [address-level manifest](docs/instruction-coverage.json) |
| Accepted command bodies and actual rendering consumers | [Command evidence](docs/coverage-scenarios.json) |
| Natural high-score qualification, stable insertion and stored AEX initials | [Snapshot and execution evidence](docs/highscore-runtime.json), [raw framebuffer](docs/highscore-runtime.png) |
| Physical reads/writes during the new coverage scenarios | [R21 physical evidence](docs/coverage-physical.json) |
| Native build, full emulator patch, input scripts and exact replay | [Coverage runner](runtime/coverage/README.md) |
| Coverage-enabled versus R20 startup control | [Machine-state comparison](runtime/coverage-evidence/coverage-equivalence.json) |

The retained R20 reading routes are:

| Interest | Guide |
| --- | --- |
| Physical CPU/DMA accesses, clear-related reads and remaining unknowns | [Physical-memory investigation](docs/physical-runtime.md), [measured manifest](docs/physical-runtime.json) |
| Observer patch, synthetic controls, field meanings and native replay | [Physical runner](runtime/physical/README.md) |
| Independent snapshot/framebuffer comparison | [Comparison tool](tools/compare-runtime-state.py), [control result](runtime/physical-evidence/observer-equivalence.json) |

The retained R19 reading routes are:

| Interest | Guide |
| --- | --- |
| Native scenery, bonus and long-session observations; watchpoint limits | [Runtime investigation](docs/native-runtime.md), [evidence manifest](docs/native-runtime.json) |
| Authentic two-player progression using ordinary input | [Native input paths](docs/native-input-paths.md) |
| Build, input scripts, checkpoints, trace format and replay commands | [Native runner](runtime/README.md) |

The retained R18 reading routes are:

| Interest | Guide |
| --- | --- |
| Particle fields, stride, loop counts, Q6 shifts and implicit record accesses | [particle-fields.md](docs/particle-fields.md), [particle operand manifest](docs/particle-fields.json) |
| Four-plane geometry, collision rows, stencil rows and unchanged clipping arithmetic | [planar-operands.md](docs/planar-operands.md), [geometry operand manifest](docs/planar-operands.json) |
| Include-defined DMA/interrupt commands and two immediate sample addresses | [effect-operands.md](docs/effect-operands.md), [audio operand manifest](docs/effect-operands.json) |
| Source constants, external bit names and their definitions | [assembly-constants.md](docs/assembly-constants.md), [sortable constants](docs/assembly-constants.tsv) |

The retained R17 reading routes are:

| Interest | Guide |
| --- | --- |
| Named voice offsets in real instructions, cross-field longwords and +62 reads | [music-fields.md](docs/music-fields.md), [field manifest](docs/music-fields.json) |
| Readable water rows, reflection records, shoreline arrays, foam and byte drift | [water-layout.md](docs/water-layout.md), [water layout](docs/water-layout.json) |
| Eight-row HUD records, plane-mask words and every stored glyph | [font-layout.md](docs/font-layout.md), [font atlas](docs/font-atlas.svg), [font manifest](docs/font-layout.json) |
| Display-enable write order, inherited enables and selected startup retention | [machine-ownership.md](docs/machine-ownership.md), [machine manifest](docs/machine-ownership.json) |

The retained R16 reading routes are:

| Interest | Guide |
| --- | --- |
| Readable voice/event/descriptor/envelope fields and adjacent unlisted records | [music-layout.md](docs/music-layout.md), [music manifest](docs/music-layout.json) |
| Low-memory writes, session clear, random-read aliases and occupancy-map exclusion | [unresolved-low-state.md](docs/unresolved-low-state.md), [low-state manifest](docs/unresolved-low-state.json) |
| Four scenery bytes, wider-access inventory, bounded selectors and nearby water arrays | [unresolved-scenery-state.md](docs/unresolved-scenery-state.md), [scenery-state manifest](docs/unresolved-scenery-state.json) |
| Direct-target closure, 98 CPU spans, data gaps and limited opcode-signature scans | [code-boundaries.md](docs/code-boundaries.md), [boundary manifest](docs/code-boundaries.json) |

The retained R15 reading routes are:

| Interest | Guide |
| --- | --- |
| Complete automatic-label inventory, reference categories and seven remaining unknowns | [label-audit.md](docs/label-audit.md), [combined manifest](docs/label-audit.json) |
| Startup, modes, title, round results, HUD and input stages | [label-audit-control.md](docs/label-audit-control.md) |
| Speaker placement, message gates, fighter transitions, glyphs and scores | [label-audit-messages.md](docs/label-audit-messages.md) |
| Bonus outcome loops, drawing joins, residual helpers and disk scan bounds | [label-audit-bonus.md](docs/label-audit-bonus.md) |
| Array elements, shared scratch, glyph-edge mask, marker countdown and corrected address expressions | [label-audit-data.md](docs/label-audit-data.md) |

The retained R14 reading routes are:

| Interest | Guide |
| --- | --- |
| Exact half/quarter sampling, reflection, sixteen-frame histories and 22 delayed replicas | [title-replica-contracts.md](docs/title-replica-contracts.md), [replica manifest](docs/title-replica-contracts.json) |
| Palette publication, signed fade pacing, state retention and full-word help tokens | [title-palette-contracts.md](docs/title-palette-contracts.md), [palette manifest](docs/title-palette-contracts.json) |
| Fixed framebuffer destinations, masked credits, boundary rows, pattern fills and color promotion | [title-panel-contracts.md](docs/title-panel-contracts.md), [panel manifest](docs/title-panel-contracts.json) |
| Shadow painter inputs, eight-row clears, seven-row filters and separate pointer observations | [floor-shadow-contracts.md](docs/floor-shadow-contracts.md), [shadow manifest](docs/floor-shadow-contracts.json) |

The retained R13 reading routes are:

| Interest | Guide |
| --- | --- |
| Bird movement, restore order, clipping and cross-buffer plane writes | [bird-runtime-contracts.md](docs/bird-runtime-contracts.md), [bird manifest](docs/bird-runtime-contracts.json) |
| Spider thread construction, crawler movement, fish cycles and restoration footprints | [creature-runtime-contracts.md](docs/creature-runtime-contracts.md), [creature manifest](docs/creature-runtime-contracts.json) |
| Leaf drift and landed-mark history, visitor paths, parity samples and endpoint behavior | [leaf-visitor-contracts.md](docs/leaf-visitor-contracts.md), [leaf/visitor manifest](docs/leaf-visitor-contracts.json) |
| Exact scenery reset writes, retained counters/masks and forgotten drawing addresses | [scenery-reset-contracts.md](docs/scenery-reset-contracts.md), [reset manifest](docs/scenery-reset-contracts.json) |

The retained R12 reading routes are:

| Interest | Guide |
| --- | --- |
| Effect latches, promotion, signed Copper phases, completion and retained reset state | [effect-runtime-contracts.md](docs/effect-runtime-contracts.md), [effect runtime manifest](docs/effect-runtime-contracts.json) |
| Tile permutations, both movement schedules, plane-specific strip/split operations and boundary rows | [title-puzzle-contracts.md](docs/title-puzzle-contracts.md), [puzzle manifest](docs/title-puzzle-contracts.json) |
| Twenty-one water rows, masks before drift, reflection planes, shoreline truth table and foam writes | [water-runtime-contracts.md](docs/water-runtime-contracts.md), [water manifest](docs/water-runtime-contracts.json) |
| Scenery request priority, random consumption, periscope tokens, holds, wake and restoration | [scenery-event-contracts.md](docs/scenery-event-contracts.md), [event manifest](docs/scenery-event-contracts.json) |

The retained R11 reading routes are:

| Interest | Guide |
| --- | --- |
| AI decision order, random consumption, signed gates and requested-move initialization | [ai-runtime-contracts.md](docs/ai-runtime-contracts.md), [AI runtime manifest](docs/ai-runtime-contracts.json) |
| Slot scanning, spawn ramps, fuse transitions, fragment creation and inherited state | [bomb-runtime-contracts.md](docs/bomb-runtime-contracts.md), [bomb runtime manifest](docs/bomb-runtime-contracts.json) |
| Signed velocity-product acceptance, exact record extent, boundary retries and painter order | [title-particle-contracts.md](docs/title-particle-contracts.md), [particle manifest](docs/title-particle-contracts.json) |
| Stable ranking, outcome reachability, signed inactivity tests, time awards and pause flags | [round-outcome-contracts.md](docs/round-outcome-contracts.md), [outcome manifest](docs/round-outcome-contracts.json) |

The retained R10 reading routes are:

| Interest | Guide |
| --- | --- |
| Keyboard gate, inverted direction bits, fire bit, port/player order and service tail | [input-sampling.md](docs/input-sampling.md), [input manifest](docs/input-sampling.json) |
| Signed hold gates, ordered contact passes, geometry, reaction state, score and pips | [fighter-contact-contracts.md](docs/fighter-contact-contracts.md), [contact manifest](docs/fighter-contact-contracts.json) |
| HUD replacement, scene masking, panel edges, index preconditions and background restoration | [text-painter-contracts.md](docs/text-painter-contracts.md), [text-painter manifest](docs/text-painter-contracts.json) |
| Three bank permutations, mirror generation, word restores and both startup screens | [artwork-preparation.md](docs/artwork-preparation.md), [artwork manifest](docs/artwork-preparation.json) |
| 131 counted names, original record fields, linked ordering and unresolved address meaning | [counted-name-records.md](docs/counted-name-records.md), [record manifest](docs/counted-name-records.json) |

The retained R9 reading routes are:

| Interest | Guide |
| --- | --- |
| Ordered human-input maps, requested moves, reversal, facing and edge corrections | [fighter-control-contracts.md](docs/fighter-control-contracts.md), [control manifest](docs/fighter-control-contracts.json) |
| Three body painters, 316 packets, color planes, collision capture, restore records and shadows | [fighter-painter-contracts.md](docs/fighter-painter-contracts.md), [painter manifest](docs/fighter-painter-contracts.json) |
| Music service gating, duration priority, loop setup, pitch, envelopes and effect arbitration | [music-runtime-contracts.md](docs/music-runtime-contracts.md), [music-runtime manifest](docs/music-runtime-contracts.json) |
| VBlank gates, recovery counters, packed-BCD clock, frame pacing, raster windows and publication | [frame-timing.md](docs/frame-timing.md), [timing manifest](docs/frame-timing.json) |

The retained R8 reading routes are:

| Interest | Guide |
| --- | --- |
| Four ball slots, the shield slot, spawn ramps, retained state and collision flags | [ball-bonus-contracts.md](docs/ball-bonus-contracts.md), [ball-state manifest](docs/ball-bonus-contracts.json) |
| Generated default scores, qualification, stable sorting, initials and signed belt thresholds | [highscore-contracts.md](docs/highscore-contracts.md), [score manifest](docs/highscore-contracts.json) |
| CPU sprite painters, clipping, one-bit masks and six-byte restoration records | [sprite-contracts.md](docs/sprite-contracts.md), [painter manifest](docs/sprite-contracts.json) |
| Shared random state, byte operations, signed memory lookups and all 38 call sites | [random-service.md](docs/random-service.md), [random-service manifest](docs/random-service.json) |

The retained R7 reading routes are:

| Interest | Guide |
| --- | --- |
| Scene and auxiliary message grammars, exact strings, language limits and font codes | [text-scripts.md](docs/text-scripts.md), [text catalog](docs/text-scripts.json) |
| Three Copper programs, mutable colors, title waits and list selection | [display-copper.md](docs/display-copper.md), [stored palette chart](docs/copper-palette-schedule.svg), [display manifest](docs/display-copper.json) |
| Eighteen samples, request provenance, delayed requests and omitted tail bytes | [effect-samples.md](docs/effect-samples.md), [sample manifest](docs/effect-samples.json) |
| Vectors, TRAP/RTE, rewritten returns, conditional code writes and residual drive control | [exception-transfers.md](docs/exception-transfers.md), [transfer manifest](docs/exception-transfers.json) |
| Eleven-row ball collision test, clipping, alternate X entry and returned masks | [collision-contracts.md](docs/collision-contracts.md) |

The retained R6 reading routes are:

| Interest | Guide |
| --- | --- |
| Function keys, press/release history, option signatures and hidden-message triggers | [keyboard-commands.md](docs/keyboard-commands.md), [extracted keyboard tables](docs/keyboard-commands.json) |
| All eighteen special poses, temporary slot borrowing and hit overlays | [special-poses.md](docs/special-poses.md), [selector/table manifest](docs/special-pose-uses.json) |
| AI distance bounds, move-$28 response bytes and aliased animation intervals | [ai-table-contracts.md](docs/ai-table-contracts.md), [extracted contracts](docs/ai-table-contracts.json) |
| Four music restart lists, event formats, instruments, envelopes and state overlap | [music-data.md](docs/music-data.md), [extracted music data](docs/music-data.json) |
| Three hexadecimal HUD writers and the limits of their reachability evidence | [residual-print.md](docs/residual-print.md) |

The retained R5 reading routes are:

| Interest | Guide |
| --- | --- |
| Ranking, ties, human retention, time awards, pause and initialization | [round-results.md](docs/round-results.md) |
| Exact pointer slots, duplicates, selector arithmetic and range limits | [dispatch-tables.md](docs/dispatch-tables.md) |
| Computed JSR/JMP destinations and direct JMP inventory | [control-flow-index.md](docs/control-flow-index.md) |
| 85 drawable poses, three empty lists and eight absent pointers | [fighter-pose-atlas.svg](docs/fighter-pose-atlas.svg), [atlas guide](docs/fighter-pose-atlas.md) |
| Packet boundaries and move-to-pose cross-references | [fighter-pose-catalog.json](docs/fighter-pose-catalog.json) |
| Four recovered instruction islands and their reachability limits | [residual-code.md](docs/residual-code.md) |

The retained R4 reading routes are:

| Interest | Guide |
| --- | --- |
| Bomb states, fuse timing, kicks, central blasts and fragments | [bomb-bonus.md](docs/bomb-bonus.md) |
| Title stages, particles, miniature fighters, tiles and palettes | [title-presentation.md](docs/title-presentation.md) |
| Water scheduling, event priority, birds, visitor and periscopes | [scenery-control.md](docs/scenery-control.md) |
| Artwork conversion, waits, masks, shadow helpers and address verification | [shared-runtime.md](docs/shared-runtime.md) |
| Message pointers and decorative marks, plus retained text/high-score analysis | [text-highscores.md](docs/text-highscores.md) |

The retained subsystem guides and navigation indexes are:

| Interest | Guide |
| --- | --- |
| Computer decisions, targets, distance and move tables | [fighter-ai.md](docs/fighter-ai.md) |
| IRQ dispatch, sound requests, sample playback and music commands | [audio-interrupts.md](docs/audio-interrupts.md) |
| Two text interpreters, high-score arrays and initials | [text-highscores.md](docs/text-highscores.md) |
| Startup, keyboard service, freeze, shadows and restoration | [program-services.md](docs/program-services.md) |
| Every direct call target, its address and call sites | [subroutine-index.md](docs/subroutine-index.md) |
| Machine-readable navigation and counts | [symbol-index.tsv](docs/symbol-index.tsv), [call-sites.tsv](docs/call-sites.tsv), [jump-sites.tsv](docs/jump-sites.tsv), [source-index.json](docs/source-index.json) |

Semantic labels, verified code ranges and banner comments are maintained in
`disassembly/ikplus.cnf` and the topic-specific fragments under
`disassembly/annotations/`. The assembled listing remains one file.

### Fighting-engine detail retained from R2

The normal fight is traced from keyboard/joystick sampling through
facing-dependent command maps, per-fighter animation, drawing, frame
publication, contacts and pose-triggered sounds. Fighter state consists
of parallel three-byte arrays. Its 41 move sequences share 243 entries in
three streams: visible pose, signed horizontal displacement and frame flags.
The assembly displays those streams by move, including their padding bytes.

The contact annotations explain the ten attacking poses, target contact
lanes, facing-dependent reach, reaction selection, round-point pips and
packed-BCD scores. The graphics annotations describe the three CPU painters,
relative pose offsets, startup generation of mirrored graphics, restoration
records and double buffering. The pacing comments distinguish VBlank ticks
from fighter updates and explain the raster wait before buffer exchange.

### Build the source

Clone/check out the external include files. This reconstruction was tested
against the `meithecatte/amiga-includes` revision
`899280c5bf164b439f0c025fb9fd5886bc83ccb5`:

```sh
git clone https://github.com/meithecatte/amiga-includes.git
```

Build using `vasmm68k_mot` (vasm's Motorola-syntax M68k assembler):

```sh
vasmm68k_mot -no-opt -Fbin \
  -I/path/to/amiga-includes/Include \
  -o ikplus-reassembled.bin source/ikplus.asm
```

The output is the **unpacked image**, not a bootable ADF or a replacement
for the retail disk/crunching/loader process. Its origin is `$600`.

Or build and verify the size, SHA-256 and every maintained label address:

```sh
python3 tools/verify.py \
  --assembler /path/to/vasmm68k_mot \
  --include-dir /path/to/amiga-includes/Include
```

If you have independently unpacked your retail game image, supply
`--original /path/to/unpacked-ikplus.bin` to make an additional **byte-for-byte
comparison** against that file.

### Reproduce the disassembly

The shipped assembly is complete; regeneration is only needed when refining
code/data boundaries or section commentary. With IRA, vasm, the include files
and the **same** unpacked retail input:

```sh
python3 tools/regenerate.py \
  --original /path/to/unpacked-ikplus.bin \
  --ira /path/to/ira \
  --assembler /path/to/vasmm68k_mot \
  --include-dir /path/to/amiga-includes/Include
```

The pipeline is:

1. Combine IRA's saved automatic code ranges with the base annotation file
   and every `disassembly/annotations/*.cnf` fragment
   (`merge-ira-config.py`).
2. Disassemble with `-CONFIG` to obtain symbolic source and original bytes.
3. Add a readable introduction and translate absolute hardware constants
   into references to standard include-file offsets (`finish-source.py`).
   Preserve the exact `$1A324` stencil alias that overlaps an instruction.
4. Decode the audited memory-rotate word pairs in the shadow filter and
   title strip/split effects
   (`decode-memory-rotates.py`). This is a narrowly scoped presentation fix
   for IRA 2.09 output, not a scan of arbitrary graphic data for opcodes.
5. Check the animation tables against the independent JSON extraction and
   format the three streams as one row per move
   (`format-fighter-tables.py`).
6. Check and format the attack arrays, reaction descriptors and six-anchor
   contact shapes (`format-contact-tables.py`).
7. Check all 68 stored dispatch pointers and the two immediate callbacks;
   emit one symbolic pointer per slot (`format-dispatch-tables.py`). Check
   and format eleven round/pause/HUD tables (`format-round-tables.py`) and
   six keyboard tables (`format-keyboard-tables.py`). The maintained music
   `PTRS` ranges already make IRA emit 1,223 exact symbolic pointer locations;
   those remain data and are excluded from instruction counts. R8 adds
   native pointer formatting for fourteen existing screen/mask buffer
   fields, preserving all 56 bytes.
8. Decode and format the three Copper lists as register/wait data
   (`format-copper-lists.py`), the message streams and their supporting tables
   (`format-text-scripts.py`), and ten sound-effect arrays
   (`format-effect-tables.py`). Each formatter checks the original data and
   validates its emitted bytes; these regions remain data, not CPU code.
   R8 also formats twelve high-score/HUD/default-initials table regions
   (`format-highscore-tables.py`) immediately after the text formatter.
   R10 formats 131 counted-name records after the effect arrays
   (`format-counted-name-records.py`), preserving link fields, values,
   metadata, counted bytes and padding as original data.
   R12 formats the eight periscope streams as byte-token rows
   (`format-scenery-scripts.py`), preserving all 194 original bytes and
   their labels, comments and boundaries.
   R13 formats forty-two ambient table/frame regions covering 786 bytes
   (`format-scenery-tables.py`): placement arrays, bird masks, spider
   reveal tables, fish parameters, leaf drift, visitor paths and twenty
   symbolic frame pointers. Labels and comments retain their byte positions.
   R14 formats twenty-two title table regions covering 1,008 bytes
   (`format-title-tables.py`): 32 numeric runtime history pointers,
   replica phases/selectors/destinations, palettes and the 162-word help
   stream. Each help word retains both its low-twelve-bit color and
   high-nibble control value. Labels and comments keep their byte offsets.
   R16 formats four music regions covering 5,118 bytes
   (`format-music-data.py`): 96 voice fields, 1,054 event records, eighteen
   descriptors and twenty-six envelope streams. Unlisted records retain
   their original positions and do not become pattern-order list entries.
   R17 formats thirteen water tables in five spans, totaling 952 bytes
   (`format-water-data.py`), and 640 bytes of color masks and eight-row HUD
   records (`format-hud-font-data.py`). Their field widths, stored tails,
   comments and original byte positions remain explicit.
   It then replaces 76 music-field displacements in 70 instructions and
   inserts 25 offset/stride equates (`normalize-music-fields.py`). Instruction
   widths, original (A0) addressing and all opcode bytes stay unchanged.
   R18 follows with three verified operand passes
   (`normalize-particle-fields.py`, `normalize-planar-operands.py` and
   `normalize-effect-operands.py`). They change 108 selected instruction rows
   and add fourteen local constants. Existing include names supply the audio
   bit values. Postincrement, MOVEM and dynamic A5 forms stay explicit.
9. Normalize five LEA operands, including one instruction-extension
   reference, and fourteen buffer pointers
   (`normalize-address-expressions.py`). Exact byte/value checks precede
   replacing the expressions and removing three now-unreferenced automatic
   data anchors plus a duplicate instruction alias; all other text survives.
10. Assemble, hash, compare bytes and check all maintained label addresses
   against vasm's complete symbol listing (`verify.py`). Check all 39 local
   constants and the ten selected audio include values independently of
   opcode comments.
11. Rebuild the call, jump, computed-transfer and semantic-symbol indexes
   from the final listing
   (`build-source-index.py`). Direct destinations are decoded from the
   preserved instruction bytes; computed sites are checked against their
   independently audited selection tables or callback assignments.
   Generate the separate assembly-constant index and its field-offset/record-
   stride subset; counts, scale bits and geometry strides are not addresses.
12. Reproduce the 325-location automatic-label inventory and verify the
   final names, all frozen references and local evidence against the source,
   image and assembler listing (`analyze-label-audit.py`).
13. Check the R16 code-boundary, low-state, scenery-state and physical music
   manifests against the rebuilt image and final source. These checks use
   stable numeric addresses and encoded instructions rather than automatic
   label suffixes.
14. Check the R17 water layout, fonts/atlas, machine-write sequence and music
   fields. Compare all 25 field/stride equates with the assembler listing,
   and recheck the retained R9 music runtime catalog after the operand rewrite.
15. Check the R18 particle, planar and audio operand manifests against the
   final source and assembler listing. Reproduce the retained R11 particle,
   R8 sprite, R12 effect-runtime and R7 effect-sample manifests after the
   symbolic operand changes.
16. Check the R19 native runtime evidence manifest against the bundled raw
    traces, summaries, instruction classifications and random-read arithmetic
    (`analyze-native-runtime.py --check`). This validates recorded evidence;
    it does not rerun the emulator. Native replay commands are separate.
17. Check the R20 physical transfer manifest and isolated controls against
    complete captures (`analyze-physical-runtime.py --check`). Physical
    transfers and instruction-level watchpoint pauses are separate units.
    The observer's matched startup comparison is reproduced with
    `compare-runtime-state.py`; the replay script runs both native cores.
18. Check the R21 instruction-start coverage, accepted command bodies,
    independently decoded high-score snapshots and new physical captures.
    The instruction and scenario reports distinguish first-opcode execution,
    breakpoint arrival, partial experiments and complete consumer paths.
    The new runner's startup comparison is recorded separately from R20's.

The static pose atlas is independently reproducible from the same image:

```sh
python3 tools/render-fighter-pose-atlas.py --image build/reconstructed.bin --check
```

Remove `--check` to regenerate its SVG, guide, catalog and data-label fragment.
The decoder reproduces packet conversion and mirroring, and compares its
pixels with an independent four-plane painter at all eight X alignments.

The keyboard and AI extractions can also be reproduced independently:

```sh
python3 tools/analyze-keyboard-commands.py --image build/reconstructed.bin --check
python3 tools/analyze-ai-table-contracts.py build/reconstructed.bin --output /tmp/ai-table-contracts.json
```

Compare the second output with `docs/ai-table-contracts.json`. These bounded
analyses check bytes and local instruction contracts; they do not emulate a
complete game session.

The retained R7 manifests also have independent checks against that same image:

```sh
python3 tools/analyze-copper-lists.py --image build/reconstructed.bin --check
python3 tools/analyze-text-scripts.py --image build/reconstructed.bin --check
python3 tools/analyze-effect-samples.py build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-exception-transfers.py --original build/reconstructed.bin --source source/ikplus.asm --check
```

These checks reproduce the data catalogs and verify the opcode anchors used
by the behavioral explanations. They do not execute the game or its
conditional memory-write paths.

The R18 checks are reproduced after the verified build with:

```sh
python3 tools/analyze-particle-fields.py --image build/reconstructed.bin --source source/ikplus.asm --listing build/reconstructed.lst --check
python3 tools/normalize-particle-fields.py source/ikplus.asm --original build/reconstructed.bin --check
python3 tools/analyze-planar-operands.py --image build/reconstructed.bin --source source/ikplus.asm --listing build/reconstructed.lst --check
python3 tools/normalize-planar-operands.py source/ikplus.asm --original build/reconstructed.bin --check
python3 tools/analyze-effect-operands.py --image build/reconstructed.bin --source source/ikplus.asm --listing build/reconstructed.lst --check
python3 tools/normalize-effect-operands.py source/ikplus.asm --original build/reconstructed.bin --check
```

The retained R17 checks are:

```sh
python3 tools/analyze-music-fields.py --image build/reconstructed.bin --source source/ikplus.asm --listing build/reconstructed.lst --check
python3 tools/normalize-music-fields.py source/ikplus.asm --original build/reconstructed.bin --check
python3 tools/analyze-water-layout.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/format-water-data.py source/ikplus.asm --original build/reconstructed.bin --check
python3 tools/render-font-atlas.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/format-hud-font-data.py source/ikplus.asm --original build/reconstructed.bin --check
python3 tools/analyze-machine-ownership.py --image build/reconstructed.bin --source source/ikplus.asm --check
```

The retained R16 audits and music formatting are reproduced with:

```sh
python3 tools/analyze-code-boundaries.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-unresolved-low-state.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-unresolved-scenery-state.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-music-layout.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/format-music-data.py source/ikplus.asm --original build/reconstructed.bin --check
```

The retained R15 naming audit and current address normalizer are reproduced with:

```sh
python3 tools/analyze-label-audit.py --image build/reconstructed.bin \
  --source source/ikplus.asm --listing build/reconstructed.lst --check
python3 tools/normalize-address-expressions.py source/ikplus.asm \
  --original build/reconstructed.bin --check
```

The retained R14 contract audits are reproduced with:

```sh
python3 tools/analyze-title-replica-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-title-palette-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-title-panel-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-floor-shadow-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
```

The retained R13 contract audits are reproduced with:

```sh
python3 tools/analyze-bird-runtime-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-creature-runtime-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-leaf-visitor-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-scenery-reset-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
```

The retained R12 contract audits are reproduced with:

```sh
python3 tools/analyze-effect-runtime-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-title-puzzle-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-water-runtime-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-scenery-event-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
```

The retained R11 contract audits are reproduced with:

```sh
python3 tools/analyze-ai-runtime-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-bomb-runtime-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-title-particle-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-round-outcome-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
```

The retained R10 contract audits are reproduced with:

```sh
python3 tools/analyze-input-sampling.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-fighter-contact-contracts.py build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-text-painter-contracts.py --image build/reconstructed.bin --check
python3 tools/analyze-artwork-preparation.py --image build/reconstructed.bin --source source/ikplus.asm --check
```

The counted-name guide documents its separate data-formatting and manifest
checks. Its names are displayed as strings, not imported as code labels.

The retained R9 contract audits are reproduced with:

```sh
python3 tools/analyze-fighter-control-contracts.py build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-fighter-painter-contracts.py --image build/reconstructed.bin --check
python3 tools/analyze-music-runtime-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-frame-timing.py --image build/reconstructed.bin --source source/ikplus.asm --check
```

The retained R8 contract audits are reproduced with:

```sh
python3 tools/analyze-ball-bonus-contracts.py build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-highscore-contracts.py --image build/reconstructed.bin --check
python3 tools/analyze-sprite-contracts.py --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/analyze-random-service.py --image build/reconstructed.bin --check
```

The manifests distinguish extracted bytes, opcode evidence, bounded model
checks and assumptions that still require a runtime observation.

Do **not** use IRA's `-PREPROC` and `-CONFIG` at the same time: the preprocessing
pass generates a configuration file which is then consumed by the next pass.

## Selected routines

| Runtime address | Source label | What it does |
| --- | --- | --- |
| `$0F8E` | `GameVBlankInterrupt` | Shared VBlank interrupt and game services |
| `$1228` | `GameCopperInterrupt` | Stage a sound effect across Copper interrupt phases |
| `$12CC` | `Audio3SampleInterrupt` | Finish an effect and release audio channel 3 |
| `$159A` | `RequestSoundEffect` | Write a foreground or VBlank-side sound request latch |
| `$162C` | `ProgramAudio3Sample` | Program sample address, length, pitch, volume and DMA |
| `$1984` | `DispatchLevel3Interrupt` | Route Copper and VBlank interrupt requests |
| `$1A48` | `PollKeyboardAndJoysticks` | Sample keyboard and both joystick ports |
| `$1E4A` | `StepFightRound` | One ordinary-fight main-loop iteration |
| `$24AC` | `RunTitlePresentation` | Foreground title sequence and miniature-fighter preview |
| `$2A98` | `StepTitlePresentation` | VBlank dispatch of title stages 0..31 |
| `$2F1E` | `InitializeTitleParticles` | Prepare 300 twelve-byte Q6 particle records |
| `$5206` | `TitleStageRevealPuzzleTiles` | Reveal the 60-tile production card |
| `$5720` | `FadeTitlePaletteTowardTarget` | Move each RGB component toward a target palette |
| `$5D12` | `ResolveFightRound` | Rank fighters, present results, apply time awards and continuation |
| `$5EB4` | `RedirectFailedDiskCheckReturn` | Internal stage replacing the pending return PC on failed startup status |
| `$615A` | `CheckPauseRequest` | Return pause acceptance in the Z flag with a cooldown |
| `$61D4` | `CompareFighterStandings` | Compare points and BCD round-score keys in condition codes |
| `$65A6` | `WaitAndSwapFightFrame` | Pace and publish the completed fight frame |
| `$667A` | `ServiceKeyboardCommands` | Apply global keyboard commands and options |
| `$6D24` | `TranslatePlayerJoystickCommands` | Map human input to move requests |
| `$6F42` | `SelectComputerOpponent` | Select another fighter from state and target tables |
| `$6FF0` | `UpdateComputerFighterControl` | Select reactive or proactive computer moves |
| `$7666` | `CheckAllFighterContacts` | Examine the six directed fighter pairs |
| `$785C` | `RetailRandomByte` | Retail random-byte generator interface |
| `$78D2` | `ResolveFighterAttackContact` | Test pose-based contact lanes and reach |
| `$7D44` | `AwardScoreAndDrawDigits` | Add packed-BCD score and update the HUD |
| `$8A2E` | `InterpretSceneMessage` | Decode names, numbers, colors and text layout commands |
| `$9376` | `DrawSelectedFighter` | Dispatch the current fighter's CPU painter |
| `$98F8` | `UpdateFighterAnimation` | Advance one fighter's animation state |
| `$A6EA` | `EnterHighScoreInitials` | Select and accept three initial glyphs |
| `$AD16` | `SortHighScoreRows` | Stably sort the six parallel high-score fields |
| `$AF7E` | `DrawFighterFloorShadow` | Draw an eight-row shadow selected by pose and facing |
| `$B706` | `EnterBonusRound` | Enter shield/ball stage |
| `$BA8E` | `DispatchBonusBall` | Update five physical slots; count and test contacts for four ball slots |
| `$BCDC` | `AdvanceBallFixedPoint` | Integrate fixed-point movement |
| `$C3EC` | `SelectShieldPose` | Seven shield movement/graphic poses |
| `$C538/$C552/$C56C` | `ResidualDrawHudHex32/16/8` | Eight-, four- or two-digit HUD hexadecimal output; external entry unproved |
| `$C5AC` | `EnterBombBonusRound` | Set up and run the bomb-kicking bonus |
| `$C930` | `ServiceBombBonusObjects` | Dispatch ten bomb/fragment slots in VBlank |
| `$CFCC` | `ExplodeBombIntoFragments` | Create a parent's four reserved fragments |
| `$D15A` | `RestoreBombAndCheckKick` | Restore the previous bomb, test the kick mask and award points |
| `$D284` | `StepAllMusicChannels` | Advance four music voices with effect-channel arbitration |
| `$18C7E` | `AnimateWaterPhases` | Water update and phase changes |
| `$18CE2` | `AnimateSunReflection` | Wavering sunset reflection |
| `$18DC2` | `AnimateShoreline` | Breaking waves at shore |
| `$18F44` | `AnimateWaterFoam` | Foam/sparkle bitplane writes |
| `$1922C` | `DispatchSceneryEvents` | Select occasional scenery animation |
| `$193E6` | `AnimateFlyingBirds` | Move and animate the bird silhouettes |
| `$196A2` | `AnimateHangingSpider` | Spider movement and progressive reveal |
| `$1992C` | `AnimateTinyCrawler` | Tiny crawler animation |
| `$19A04` | `AnimateJumpingFish` | Fish jumps and animation phases |
| `$19CE4` | `AnimateFallingLeaves` | Leaf drift and old-mark restoration |
| `$19ED8` | `AnimatePacmanVisitor` | Follow one of four paths with a ten-frame mouth cycle |
| `$1A182` | `AnimatePeriscope` | Select one of eight scripts and eight sites using separate random calls |
| `$1BAFE` | `DrawBonusSpriteAndShield` | Shared CPU bitmap painter |
| `$1BDBA` | `IntersectCollisionBitplanes` | Exact shield/fighter pixel-mask test |
| `$1BDCE` | `IntersectCollisionBitplanesCoarseX` | Alternate two-pixel X contract; external caller unestablished |
| `$1C076` | `OrBackgroundAndTestSpriteContacts` | Restore masked background bits and accumulate two contact results |
| `$24890` | `ResidualPulseStartupDriveLines` | Residual drive-line pulse sequence; external caller unestablished |
| `$248C0` | `ResidualStartupDriveDelay` | Internal delay called three times by that sequence |

## R18 operand readability

- **Particles:** six named word offsets describe Q6 X/Y, signed increments,
  and previous-pixel metadata. Stride/count expressions retain the original
  descending DBF loops. The initializer's six `(A0)+` writes and the MOVEM
  record transfers keep their shorter addressing forms. The separate timer
  literal 300 is not given a particle-population name.
- **Planar drawing:** 72 selected operands expose plane offsets, scanline
  strides and the separate row strides of collision masks and the scenery
  stencil. Products such as `PlanarPlaneBytes*2` retain the encoded 80-byte
  displacement. The existing flat display-offset conversion, edge clipping
  and dynamic A5 stencil advance are unchanged.
- **Audio:** sixteen command/mask operands use established `DMAF_*` and
  `INTF_*` definitions. The set selector and master-enable bits remain
  distinguishable. The original read/modify/write directed at `INTREQR`
  is preserved and qualified; the source does not invent a hardware effect
  for it. Two immediate sample operands use existing address labels.
- **Navigation:** 39 source constants and ten selected include constants
  have their own index and assembled-value checks. Only 32 of the local
  constants are record offsets or record strides; the other seven are
  counts, a coordinate shift and geometry strides. None adds a call target.

## R17 findings and corrections

- The music interpreter's A0 voice base remains unchanged throughout its
  pinned body. Its field operands now use readable byte offsets. The seven
  longword stores that span fields keep that qualification, and the two
  following-record reads use `MusicVoiceSize` rather than implying a larger
  record. The 25 equates are indexed separately from runtime addresses.
- Water storage remains physically unchanged: 26 phase seeds include five
  tail bytes, 24 row offsets include three tail bytes, and 22 shape rows
  include one twelve-byte row outside the established 21-row consumer.
  Nine reflection records show four longwords each. Shoreline destinations
  and indices remain separate longword/word arrays with paired site numbers;
  the 160 foam offsets are words and all sixteen drift steps are bytes.
- Sixteen four-word plane-mask records and 64 eight-byte HUD glyph records
  now have one canonical source row each. The atlas also displays all 48
  five-row scene records. All 6,016 pixel positions are checked, including
  1,953 set pixels. Thirteen all-zero HUD records keep numeric IDs. The
  stored scene code `$5F` is marked outside the ordinary literal gate.
- Display enabling publishes the four `$78000`-based bitplane pointers twice.
  Its set/clear commands preserve unrelated DMA/interrupt-enable bits when
  called alone. Its final `SR=$2000` can admit an interrupt before RTS, so
  returned-register values remain an uninterrupted local contract.
  Signature-equal startup skips the cold sound-effects-enable store while
  the common tail still enables music. Loaded zeros and executed resets
  are distinguished in the selected low-state inventory.

## Findings retained from R16

- The physical music event span contains 1,054 records. The established 79
  initial-list views cover 1,030 of them; the other 24 form seven terminated
  fragments in 98 bytes. Their labels describe structure, without inventing
  active playback, instruments or measured durations. The three adjacent
  descriptor-shaped records previously cataloged by R6 now have explicit
  labels, along with eight additional envelope-shaped streams and a
  descriptor-region end marker.
- The session clear covers `[$650,$98C)`, including `$08DA` and `$0903`, while
  excluding `$062C`. Broad indexed random-memory reads can touch both bytes
  of `$062C` and each of the other low fields. The decoded fixed-address
  inventory establishes their direct writers but no field-specific consumer.
  The speaker occupancy-map path retains base `$904`; its bounded indexing
  does not turn the preceding `$903` byte into a demonstrated sentinel.
- The four scenery bytes at `$1885A..$1885D` have four known direct byte
  writers, no overlapping wider fixed access, and no demonstrated consumer
  from the nearby water arrays. Established selector paths choose the four
  zero table entries, but raw high-byte state can select other data because
  a byte shift preserves the high byte of the word index. The guide states
  that bound explicitly rather than claiming an unconditional zero result.
- The source contains 98 contiguous CPU spans and 97 intervening data gaps.
  All 1,909 direct transfers target decoded instruction starts; each span
  ends in a return or unconditional transfer. Limited raw opcode scans do
  not supply sufficient evidence to add a CODE range. Return-shaped words
  in data and a counted-name value equal to `$B36` remain data observations.
- At `$1C1B0`, `LEA $1234.W,A2` now prints its original numeric value instead
  of using the unrelated `SaveCopperAudioRegisters` code label. The genuine
  code label stays at `$1234`. The residual routine does not dereference A2
  or call that address before its self-erasing restart; the wider purpose
  of the value remains unknown.

## Findings retained from R15

- All 261 previously automatic instruction labels now describe local loops,
  gates, joins, returns or internal stages. None is a newly claimed direct-call
  target. Residual helpers retain explicit limits on external reachability.
- The data pass identifies 54 array elements, shared work locations, fixed
  strings or table anchors. `$08F7` is the second player-marker blink counter,
  established through its indexed countdown consumer. `$062E` masks extra
  glyph-edge pixels; zero suppresses those edges while retaining glyph-body
  drawing. Shared scratch bytes are not assigned exclusive subsystem ownership.
- Speaker placement has distinct occupied-start, exclusive-end and span arrays,
  a forty-byte occupancy map, and a longest-free-run result. Ties retain the
  earlier run. The third end's signed value >=29 is replaced with 39, rather
  than being described as a general upper clamp.
- The water offsets `$30D0/$3D52` now appear numerically. The spider background
  anchor appears as `BackgroundBitmap-2`. Twelve external buffer pointers no
  longer appear as offsets from the executable's final byte. Three misleading
  automatic anchors disappear; all stored bytes and genuine code labels remain.
- Seven data fields remain unresolved: `$062C`, `$08DA`, `$0903`, and
  `$1885A..$1885D`. Their known writes and outstanding questions are recorded
  individually in the [complete audit](docs/label-audit.md).

The central checker pins all 325 original addresses and 521 references. It
distinguishes branches and jumps from memory operands, address-taking and
stored pointer expressions. In particular, `$5EB4` takes the extension-word
address `$0BE0+2`; that reference is not a call. Actual assembled symbol values
and full-image byte comparison supply separate fidelity checks.

## Findings retained from R14

- Half-size miniature pixel `(x,y)` takes original mask pixel `(2x+1,2y)`;
  quarter size takes `(4x+3,4y)`. These are bit samples without averaging.
  Reflection reverses both bits and word order. The foreground captures
  the current history slot before copying 22 replicas; ordinary stored
  phases +4 and +3 therefore select ages 12 and 13. A complete replica pass
  performs 3,400 stores covering 11,600 distinct bytes in selected planes.
- The foreground's normal finished sequence makes 18 blank capture/draw
  visits and exits before capture on visit 19, given an initial zero exit
  counter, stable finished state and no other mask/history writers. The
  raw copier uses its longword path only for height 40; zero height enters
  a body-first `DBF` loop for 65,536 rows. This raw-input result is separate
  from the stored 40/20-row replica entries.
- The title dispatcher publishes the old stage's palette before consuming
  an advance request, and reads its selected handler pointer before testing
  freeze. Fade completion requires an additional admitted no-change pass
  after the final component reaches its target. The signed interval test
  admits every call for nonpositive intervals and none for positive
  intervals 16–32767; ordinary wrappers supply intervals 1–5.
- The help effect copies full words, retaining their high control nibbles.
  Its ordinary path consumes 154 of 162 stored words and performs 144
  rotations. The final consumed `$3000` loads three cycles, but the next
  admitted cursor-limit check completes before those rotations execute.
  Help preparation retains the delay; an initial low nibble zero takes
  sixteen calls to reach its first update.
- Title panels write fixed `$70000`, independently of framebuffer pointer
  fields. The lower and full credit copies include the prepared background's
  first row. The full copy writes 81 rows, then its lower clear erases the
  last two; the remaining copied region is Y 62–140. Upper/lower masked
  credits share an idempotent boundary row. The center fill repeats twenty
  runtime palette bytes and only constitutes a zero clear when they are zero.
- The floor filter has 39 ordered chains per half, transforming outer
  portions of plane-zero rows 193–199 while retaining row 192 and the
  documented central bands. It performs 372 word stores, covering 236
  distinct bytes when both pointer reads select the same framebuffer.
  Each half reads the drawing pointer separately. Every chain seeds its
  own X flag, and another call applies the transformation again.

The four new audits compare literal instruction behavior with separately
expressed bounded contracts and symbolic bit/pixel models. R14 adds
**101 internal instruction labels and 10 data labels**, with no new
direct-call targets, decoded instructions or code/data ranges. The title
formatter preserves 1,008 bytes in 22 regions. Earlier labels retain their
established addresses, and the broader title and shadow guides now reflect
these refined contracts.

## Findings retained from R13

- Birds restore their old mark, save the next destination, and only then
  reject horizontally clipped positions. Their frame-offset addition wraps
  as a byte. The painter copies its plane-0 result from the `$78000` buffer
  into both buffers; other planes retain their own pixels outside the mask.
  Zero-mask edge words are still accessed, and flat addresses can cross
  a plane-row boundary.
- The spider stores two sixteen-word mask slots and reads seven-row
  windows. Successive descent windows leave a one-bit thread above the
  creature, while ascent erases it. Its dedicated painter bypasses the
  scenery stencil. The crawler's tick gate limits progression, while
  nonprogression calls still paint.
- Fish initialization retains the previous tick and advances it in the
  same call. The vertical arc is encoded in artwork, with Y fixed after
  initialization. Cycle restart and final completion both return before
  painting, but only restart applies the eight-unit coarse-X cycle step.
  Crawler, fish, leaf and visitor cleanup each restores one more row than
  its corresponding paint request.
- Leaves sample drift and redraw on every service call; master-byte parity
  gates only vertical advancement and its new landing-threshold sample.
  They use fixed edge masks without the scenery stencil. Landing paints
  the new mark into both buffers before erasing the oldest history entry.
  Supplied overlap fixtures show how that erasure can affect the new mark;
  they do not establish a newly observed game defect.
- The visitor samples master-byte parity separately for frame advancement
  and movement. Endpoint equality after movement ends the event without
  painting the endpoint. Its two ten-pointer lists repeat five prepared
  artwork sources per direction, now named and shown symbolically.
- Scenery reset performs 126 writes covering 236 distinct bytes, retains
  several animation fields and the leaf-history cursor, and never touches
  a framebuffer. Clearing saved draw addresses therefore forgets marks
  without erasing their pixels. The startup signature-equality branch
  skips this reset call.

The four new audits compare literal instruction behavior with separately
expressed bounded contracts. R13 adds **92 internal instruction labels and
31 data labels**, with no new direct-call targets or decoded instructions.
The ambient formatter preserves 786 bytes across 42 frame/table regions,
including the twenty visitor pointer slots. All earlier labels remain at
their established addresses.

## R12 findings and corrections

- Sound-effect requests are overwriteable latches. Promotion can clear the
  active-request field when neither pending latch is set while retaining
  other state. Copper phase selection uses a signed word comparison;
  negative phase words take the first stage. Completion decrements only
  when the supplied request-register value has the audio-3 bit set, while
  the final acknowledge occurs on every handler path. The reset helper
  stops/silences the channel without clearing its software request fields.
- All four tile strides visit the sixty destination cells. Alternate map B
  repeats source tile 30 and omits 10, but those two prepared tiles contain
  identical bytes. Independent word/pixel models complete the two stored
  schedules. The card split touches a 79th boundary row beyond the tiled
  78-row region, uses different planes/directions on its two passes, and
  preserves the second vertical pass's source row 78.
- Water initialization seeds phase/step bytes and offset words but leaves
  both mask arrays unchanged. A phase service builds masks before slow
  drift changes the phases. Reflection records are sixteen bytes: eight
  for each variable plane. Shoreline planes have different replacement and
  AND-clear rules. Foam executes 24 one-byte stores across twelve spatial
  slots in each of two fixed framebuffers; those slots can overlap.
- Scenery selection consumes one random byte even on ordinary waiting
  calls. Request routes consume different counts and clear requests at
  different stages. A selection prepares the next event without calling
  its handler immediately. The crawler's first placement index is formed
  before its stored cursor is normalized.
- Periscope hold is tested before decoding. A high-bit token can reload
  hold 10 repeatedly because cursor advancement also requires its tick
  phase gate. All eight streams begin with FE: the first initialized visit
  paints one body row and wake frame 1. Wake advancement then occurs six
  calls apart in its ordinary domain. The body address is saved before
  the wake changes the shared last-draw address; outer cleanup copies twelve
  rows. Supplied script timelines are model calls, not measured durations.

### Findings retained from R11

- AI response selection consumes random values before the negative-selector
  bypass; initiative selection takes its negative-selector return before
  drawing. The response and initiative paths therefore have distinct random
  consumption contracts. The idle timeout override applies only after its
  earlier threat/hold gates. The requested move and the move initialized
  for display are not always the same byte.
- Bomb spawning occurs after the active-slot scan. A new parent is first
  counted and drawn on a later eligible service, whereas fragments created
  by an earlier slot can run later in the same scan. Spawn 27 still copies
  a fuse wait of 2 before the global base becomes zero; spawns 28–32 copy
  zero initially. Fragment creation retains position fractions and bounce
  count. Ordinary kicked-bomb flags permit one vertical-velocity halving,
  without setting the separate horizontal-halving bit.
- Title velocity selection compares the signed low word of a multiplication.
  It rejects products `$2001..$7FFF` but accepts `$8000..$10000` within the
  candidate domain, subject to the separate OR test. A failed boundary step
  reverses velocity and adds it to the failed candidate; from a legal start
  this returns to the old coordinate. The 300 records end at `$3F3C`, and
  the painter's signed timer gates and erase/draw order are explicit.
- Round ranking is a stable three-comparison network over unsigned byte
  keys. Across all thirteen weak orderings and the ordinary binary human
  setup, outcome indexes 12, 17, 22, 24 and 26 are absent. This result is
  conditional on that setup, not a claim of whole-program unreachability.
- Inactivity handling uses signed comparisons: valid BCD rounds 2–79 pass
  its round gate, and eligible total-score bands include both 0–4,999 and
  800,000–999,999. The high-score band is a local instruction consequence,
  not a newly reproduced game event. Under normal time-award preconditions,
  displayed time T produces T awards and T+1 loop visits, because the final
  zero-time visit still sets the pending award, clears its latch and selects
  the winner. Pause rejection during cooldown preserves incoming D0;
  callers use the returned condition codes.

### Findings retained from R10

- The input sampler stores inactive-high direction bits and an active-high
  fire bit. Neutral is `$0F`; neutral plus fire is `$1F`. JOY0DAT updates
  player slot 1 before JOY1DAT updates slot 0, with a separate CIA read for
  each fire bit. The PORTS gate affects keyboard decoding; both joystick
  polls and the complete handshake tail execute on every ordinary call.
- Contact evaluation snapshots hold bytes but reads live target hit state.
  Its signed-byte hold test admits `$00/$01` and high-bit values; within
  the nominal 0–120 hold range only 0 and 1 pass. There is no attacker
  hit-class gate. The contact guide traces the early attack marker,
  inclusive horizontal intervals, both shape overrides and exact commit
  order. Pip addition wraps as a byte before signed saturation, so the
  usual seven-point cap must not be generalized to every possible byte.
- HUD glyphs replace complete 8-by-8 cells in both fixed screens; zero
  font bits clear pixels. Scene glyphs preserve pixels outside their mask.
  Byte operations feed word indexes, making caller-established D0/D1
  bits 8–15 significant. Panel width acceptance is a wrapped byte test,
  and address masks are not screen clipping. The background restoration
  model checks all 3,360 copied bytes in their startup-prepared layout.
- `MOVEM.W` restores sign-extended words into full registers. The bit
  reversal and planar-row helpers retain saved low words but replace
  incoming upper halves. The mirror-offset helper uses a different
  word-only restore and leaves the division quotient in D1's upper word.
  The old broader preservation comments have been corrected.
- Artwork preparation reproduces all three 32,000-byte bank permutations
  and the entire 62,960-byte generated mirror bank. All 88 nonzero pose
  lists, 316 live packets and 8,880 packet rows agree with the earlier
  catalog. The startup signature gate and packed-art once flag are distinct;
  deliberate repeat transforms are modeled without claiming an observed
  repeat-start defect.
- The loaded image contains 131 counted-name records in the later mirror
  shadow destination. Their link relationships and ordering are reproducible,
  but their producer and the meaning of their stored values remain
  unproved. They receive readable data formatting, without guessed game
  routine names. Original metadata and padding bytes remain intact.

### Findings retained from R9

- Human input uses an **ordered context test**. It first checks the other
  player-numbered fighter; fighter 2 is a fallback only when that pair's
  facing test fails. A pair that faces correctly but is too far goes to
  the ordinary map. Context mapping uses current facing; ordinary mapping
  uses facing XOR the turn latch. The
  [control guide](docs/fighter-control-contracts.md) gives all gates and the
  exact byte-width movement and boundary corrections.
- Of eleven moves containing reversible entries, only **moves `$0D` and
  `$10`** permit an earlier-pose load in the audited ordinary forward-derived
  reversal domain. The other reversible entries cancel at their start.
  Reverse loading retains the previous flags, threat and next cursor;
  it does not undo an already applied turn.
- `ForceFighterMove` stores a byte move ID but indexes its start table using
  **D0.W**. The title and high-score setup loops clear D0 once, then retain
  the blank-pose value `$57` across later iterations. Slots 2, 1 and 0 receive
  move IDs `0, $57, $57`, with `$57` producing start/end bytes `$17/$05`.
  The guide records subsequent reselection and reviewed caller preconditions
  without claiming a reproduced visible failure.
- The three fighter painters now have explicit color-plane, register,
  capture, restoration and shadow contracts. All **316 stored packets and
  8,880 packet rows** agree with the retained atlas. Missing pointers and
  nonnull empty lists take different paths. The whole count word is tested
  before masking to seven bits; the guide separates actual stored heights
  from unusual prepared-input DBF behavior. Body painters preserve A6;
  the dispatcher's overlay paths do not promise that preservation.
- Music service applies its optional skip counter **before** testing the
  playback flag. Within a voice, duration zero decodes the next event and
  duration one finishes the current sample before the phase-3 loop setup
  test. Encoded durations 1 and 2 therefore skip that setup in bounded tests;
  the actual catalog's timed records have durations **6 through 288**.
  Four complete abstract voice cycles reproduce **22,848 eligible calls
  per voice** from the independently extracted R6 timelines.
- Pitch slides use wrapping word arithmetic and unequal unsigned stop
  conditions. Envelope scaling selects product bits 4 through 10 and does
  not saturate at 64. While an effect owns voice 3, music advances against
  dummy audio registers but still performs master-enable and zero-mask
  `DMACON` writes. Returning ownership does not copy the dummy registers or
  automatically restart the note. The
  [music runtime guide](docs/music-runtime-contracts.md) keeps CPU writes
  separate from any unmeasured audible result.
- The [timing guide](docs/frame-timing.md) distinguishes the early master
  tick, gated active counters, fight-clock divider and publication-entry
  counter. The second recovery wait advances only when the first was
  **already zero** at service entry. The fight clock starts with a divider
  of 25 and reloads 50 on a nonzero-time subtraction; zero time does not
  reload it. Frame publication increments its counter before the raster
  wait, then exchanges RAM pointers through eight ordered stores.
- `WaitVBlankTicks` counts **observed changes in a byte**. Count zero still
  waits for one change when its outer mode gate admits entry; the inner
  loop does not recheck that mode. Unseen increments, a full-byte wrap and
  other routines' writes prevent treating every observed change as exactly
  one hardware frame. Raster waits accept inclusive signed-word bounds;
  the known windows contain nine and 41 beam positions respectively.

### Findings retained from R8

- The bonus loop updates slots **4, 3, 2, 1, 0**. Slot 4 holds the shield;
  only slots 0–3 count as balls and receive ball-contact handling. A contact
  sets a suppression bit that ordinary ball paths retain for the rest of
  that projectile's lifetime. Split positions wrap modulo 65,536, while
  floor and retirement tests compare zero-extended integer bytes. The
  [ball guide](docs/ball-bonus-contracts.md) also traces inherited fractions,
  the spacing accumulator, vacancy selection and the later completion latch.
- Bonus entry can call the shield selector before assigning its new player
  slot. Under the documented inherited-slot and hit-flag conditions, the
  selector reads and writes neighboring state through an index of `$FF`.
  The later pointer clear removes the pointer aliases. These exact accesses
  are documented without claiming an observed screen effect.
- The loaded high-score arrays are zero. Cold startup generates **51 rows**
  from **153 of 174 stored initials bytes**: 50 visible scores from 10,000
  through 5,100 and a 5,000-point insertion workspace. The first initials
  spell a keyboard hint across successive rows. The remaining 21 seed bytes
  lie outside the initialization loop. All rows and 24 belt records appear
  in the [high-score guide](docs/highscore-contracts.md).
- High-score qualification tests a wrapping byte sum. For example,
  `$67 + $99` wraps to zero, bypassing initials entry for that encoded score;
  the common tail still sorts all 51 rows. The belt helper instead compares
  a joined word as signed, so valid BCD words `$8000..$9999` return rank zero.
  The initials finish tail paints the current selection but stores the
  separate accepted buffer; after the third acceptance these can differ.
  The guide keeps these static results separate from ordinary-play reachability
  and display timing.
- The reviewed sprite helpers use **CPU pixel operations**. Their HUD badge
  caller paints **five rows**. Six-byte restoration records contain a
  destination longword and row/control word; the consumer restores
  **`(word & $7F) + 1` rows** after its whole-word terminator test. Its
  59-record limit and 360-byte clear do not establish a checked capacity for
  the appenders. The [sprite guide](docs/sprite-contracts.md) also explains
  clipping, register preservation, independent mask capture and the exact
  display-to-mask address calculation.
- The random core preserves the cursor's high byte through its byte mixing.
  `SUB.B RandomLookupCursor.W,D0` subtracts the byte at `$92E`, the cursor's
  **high byte**. Both lookups use signed word indexes into live memory and
  can address bytes outside the supplied image. The
  [random-service guide](docs/random-service.md) supplies exact arithmetic,
  reset coverage, all 38 call sites and examples that report unknown memory
  explicitly; it makes no statistical-quality or runtime-failure claim.
- Twelve additional high-score/HUD/initials regions now display **346 bytes**
  as readable tables. Fourteen existing buffer fields display **56 bytes**
  as native symbolic pointers. All remain DATA, and every emitted byte is
  unchanged.

### Findings retained from R7

- The four message-table allocations contain 149 pointer/reserve slots.
  Their 104 distinct selected streams and one unreferenced auxiliary stream
  occupy **3,860 bytes**. Script bytes, control tokens, substitutions and
  pointer aliases are now explicit. The German scene interpreter skips the
  stored Ü font code; the German auxiliary table contains only 24 pointers,
  while its selector mask allows 32 indices.
- The three Copper programs contain **264 records / 1,056 bytes**. They now
  use the external include-file register offsets, with exact labels on six
  mutable RGB words. The plain list has no palette writes, and the title
  wipe list has no interrupt-request writes. Ten CPU stores patch nine
  distinct wipe waits, preserving the repeated first store.
- Eighteen accepted effects occupy **81,454 stored sample bytes**. The
  original length calculation programs **81,444 bytes** across those spans;
  ten trailing bytes are omitted, including nonzero sample data. Seventeen
  IDs have identified request provenance. ID `$0A` has a valid sample but no demonstrated producer, so
  its identity remains numeric. Delayed sound IDs can outlive their counters.
- The exception audit checks eleven vector-writing instructions covering
  22 slots, one TRAP, seven RTE instructions, three explicit stack
  replacements and three demonstrated stores into instruction storage.
  The startup path keeps the CPU interrupt mask at 7 during its bounded
  disk poll: installing the temporary level-1 handler does not prove that
  handler executes on the demonstrated path.
- A second consumer of the failed disk-check state can schedule auxiliary
  message 24. Under its specific ID/countdown conditions, the auxiliary
  routine enters a memory-write path that modifies instruction storage.
  The guide records those conditions and exact stores without claiming a
  reproduced crash, screen result or completed loop.
- The new **56-byte residual drive-control block** contains fifteen decoded
  instructions and an internal delay. Four bonus arrays occupy fourteen
  bytes previously covered by a broad code range; three apparent
  instructions were actually data. These boundary changes preserve bytes.
- The ball caller passes height 11, and the collision helper decrements it
  before `DBF`, so the unclipped intersection test covers **eleven rows**.
  The earlier twelve-row description is corrected throughout the guides.

### Findings retained from R6

- All **85 drawable poses** now have an identified normal-stream or special
  selector. The eighteen special poses serve the shield bonus, high-score
  sign, message speakers and central bomb explosion. Drawing a special image
  sometimes temporarily borrows a fighter's state and restores it afterward.
- Keyboard history stores translated physical key events, including releases.
  The ten option signatures and twenty message signatures are exact event
  patterns, not ASCII strings. The nominal `FAST` signature makes three
  additional music-service calls; those calls can replace `A1`, affecting
  later single-byte tests in the same keyboard-service pass.
- Move `$28` has a fresh threat frame whose response-class lookup reads
  `$1A` from the adjacent proactive table. Its four response rows produce
  23 distinct requests, twelve above the defined `$00..$28` move range.
  Five of those initialize empty/reversed intervals; seven interpret following
  pose bytes as nonempty animation intervals. This establishes local data
  flow, not a measured frequency or a complete runtime outcome.
- Four music restart lists contain **1,048 pattern-pointer entries** targeting
  79 distinct event starts. The state records are 62 bytes apart. The copied
  `+62` word belongs to the next voice for the first three voices and to the
  zero bootstrap sentinel for the fourth. No reader of the destination
  `+60` field or its paired `+58` field was identified in the decoded player,
  so no audible effect is attributed to those stores.
- The newly decoded 108-byte block prints fixed-width uppercase hexadecimal
  values using the existing HUD painter. Only its internal wrapper calls
  are established; an active debug feature is not claimed.

### Findings retained from R5

- The startup disk-check result is consumed later at `$5EB8`. Failure
  replaces the pending round-result return address with `ParkMainExecution`;
  execution does not jump there immediately at the test.
- Inactivity checks use signed comparisons for the round byte and high
  score word. Valid BCD rounds `$80..$99` skip those checks, and the high-score
  sign bit must not be mistaken for an unsigned threshold.
- A 100-tick pre-result hold does not guarantee completion of recovery waits
  initialized to 120. Time awards apply to the first-ranked fighter on the
  eligible path, rather than being shared automatically between tied slots.
- The music command is already a byte offset. The runtime's `<= $64` gate
  does not establish alignment or bounds for the eleven-entry table; valid
  table offsets are `$00,$04,...,$28`.
- The 88 nonzero pose pointers include three empty lists. R6 now traces the
  eighteen drawable poses absent from the 41 ordinary move streams.
- The residual title helper passes height 39, selecting a narrow ten-byte
  row path. The residual restart helper performs word-sized data patches
  and clears only its own prefix. Their execution in ordinary play is
  unestablished, and their original bytes are preserved.

### Corrections retained from R4

- `$18D56..$18DC2` contains 108 bytes of shoreline tables; `$19366..$1936E`
  contains eight bytes of event/default tables. Both are now data.
- `SceneryScreenStencil` remains exactly `$1A324`, overlapping the final
  `CLR.L`/`RTS` bytes of periscope cleanup. Its bulk bitmap starts at `$1A328`.
  A dedicated equate and assembler-symbol check prevent silent label drift.
- `$C164` is `DrawAllBallShadows`; actual ball-sprite drawing is `$C2C6`.
- Drawing and cleanup heights follow their actual calling contracts. The
  ball painter and its collision test each request eleven rows (R7 corrects
  the earlier twelve-row collision claim), and
  scenery restoration can include an extra row.
- The bonus initializer leaves Y fraction untouched. Bomb-fragment creation
  preserves its original alignment and byte-add quirks. A kick's final
  horizontal velocity is ±1.0 after an earlier store is overwritten.
- The title table physically contains 33 pointers, but only entries 0..31
  are dispatched by normal stage progression. Repeated Copper stores, literal zero masks and unusual
  row counts are preserved and explained.

See [address-map.md](docs/address-map.md) for further data and code addresses.

## Fidelity and honest limitations

**Byte-exact does not mean decompiled original source.** Symbols and data
types not present in the executable cannot always be recovered. Unidentified
regions remain `DC.*` / `DS.*`, and seven automatically labelled data fields
retain explicit uncertainties. R15's complete local instruction naming and
R16's boundary survey do not prove that all executable regions or behaviors
have been found. R16's unlisted music structures do not establish runtime use.
The original author may have used entirely
different names and source layout. The retained R3 analysis explains the computer controller's
main decision paths and table arithmetic; familiar attack names for every
move/pose and the player-visible consequence of the overlapping move `$28`
lookup remain unresolved. Numeric sound IDs also retain numeric meanings
until listening or runtime evidence establishes their names.

R18 passed full regeneration and byte-for-byte comparison with a binary
assembled from the saved R2 listing. Both match the recorded unpacked retail
image's length and SHA-256 above. This session did not independently unpack
a new retail copy. These checks establish byte preservation; they do not
constitute a new Amiga runtime test or confirmation of every comment by play.

The indexes distinguish named code addresses, data labels, internal decision
blocks, direct targets and computed transfers. R5 decoded the bodies near
`$286A`, `$2E9C`, `$973E` and `$1C18E`; R6 adds `$C538..$C5A4`, and R7 adds
`$24890..$248C8`. Their external
entry paths remain unproved. Opaque regions elsewhere still remain. Naming every
current direct target does not establish all possible code boundaries,
and the static atlas does not reproduce live Copper colors or game timing.

The Stage 28 Racket/Skia port separately has its own renderer, tests and
approximations; this project does not modify it, and does not imply that
every ported ambient event plays in the original bonus-game mode. The
water, scenery and bonus explanations here refer to **retail executable
evidence**, not to an asserted original source-code architecture.

## Copyright and external dependencies

No Amiga retail binary, commercial asset bundle, or copied include-file
directory is included. The reconstructed source necessarily encodes the
game's original executable bytes and graphic data, so permission to
redistribute it publicly is **not** implied. The specified `amiga-includes`
repository describes its license as **unknown**; the includes are used via
an external path and are not vendored here.

This is a research/inspection artifact; it does not claim original IK+
source authorship or copyright ownership.
