# R32 — natural title returns, no-human demonstrations and difficulty cap

R32 investigates the eighth follow-up group in the unchanged R26 audit with
**ordinary physical controller inputs and authentic historical checkpoints**.
It verifies two previously unwitnessed transitions at actual dispatch and
full-memory boundaries: the title caller's return through `$BE6`, and the
two-human bonus difficulty cap at `$638C`. The third goal, the no-human
difficulty wrap at `$6302`, remains a **bounded negative result**, not a
claim of unreachable code.

The source reconstruction is still the original unpacked retail executable;
R32 changes explanatory source annotations, documentation and evidence, not
game bytes, instruction boundaries, operands or labels.

## Roots and finite protocol

The unchanged R31 full archive is `ikplus-amiga-source-r31.zip`, 357,234,070
bytes, SHA-256
`ac3690fa6b30b5b257d1d10f4996d7c5165f3b06c6bee0a1f5884af2ee535032`.
The new investigation reuses its entire 183-capture historical union.

Four distinct real machine snapshots were inventoried and hashed **before
R32 gameplay**; see [the root inventory](progression-root-inventory.json):

| R32 case | Actual inherited origin | Relevant initial state |
| --- | --- | --- |
| Title return | R28 both-idle title arrival, pre-call `$BE0` | Mode 8; no human players |
| Demo from startup | R19 startup frame 3,000 | Mode 8; no human players; difficulty 5 |
| Demo after session | R28 both-idle title render | Mode 8; no human players; difficulty 0 |
| Bonus cap | R19 genuine 80,000-frame two-human continuation | Mode 3; humans `1/1`; BCD round `$61`; difficulty 5 |

The R19 80,000-frame session is **checkpoint provenance**, not 80,000 new
R32 frames. The unchanged native observer is exactly 11,902,824 bytes,
SHA-256
`ba2564e1635dd38e2b15e24a4ab4dd7c1f21e2ba1fd715f40491ce1f3d2ec22e`.
No observer rebuild is claimed. The checkpoints inherit the previously
documented runtime-only three-NOP bypass of the disk check at
`$180A..$180F`; the reconstructed retail code retains the original `JSR`.

The [initial protocol](../runtime/progression/protocol-initial.json), SHA-256
`608a232cfa03cdb77fd20d7f1b021d0ee7b5e72f8e6fee195c9565f967ad997f`,
was frozen **before** the four gameplay trials. It pins root hashes, source
addresses, input files, sample interval, breakpoint and frame caps. Both
joystick ports are genuine physical inputs: port 2 controls white/slot 0;
port 1 controls red/slot 1. There are no new RAM, CPU, PC, RNG, difficulty,
score, human-flag, mode, game-code or pose injections, no AI freeze and no
adaptive search.

After all four primary results were known, the
[continuation amendment](../runtime/progression/continuations.json) was
recorded **before** any dependent control was executed. It selected the
first eligible real title and bonus stops for exact zero-frame successor
checks and at most 25 ordinary frames each. The two full demo misses were
retained; no new demo search was added. The [final protocol](../runtime/progression/protocol.json)
references this history. Replay expectations were frozen **after captures**
in the [eight-case plan](../runtime/progression-evidence/plan.json), not
misrepresented as advance predictions.

## Fixed primary trials

| Case | Physical input | Bound | Measured result |
| --- | --- | ---: | --- |
| `progress-title-return` | Neutral | 10,000 frames | Pre-dispatch `$BE6` after **2,877** frames; actual caller `$BE0`, mode 1 |
| `progress-demo-startup` | Neutral | 24,000 frames | 8 round advances, 0 dispatches of `$6302`; complete negative |
| `progress-demo-after-session` | Neutral | 24,000 frames | 8 round advances, 0 dispatches of `$6302`; complete negative |
| `progress-bonus-cap` | Both ports hold Up | 12,000 frames | Pre-dispatch `$638C` after **1,493** frames; difficulty 6, mode 5, two humans |

The primary title and bonus breakpoints are *before* their target
instructions. Their dispatch and effect are established by the separate
dependent controls below, not silently inferred from arrival. The two demo
trials run to exactly their declared finite limits.

### Title: actual return, not a startup jump

At `$BE0` the live R28 both-idle mode-8 dispatcher calls
`RunTitlePresentation`. After 2,877 ordinary neutral frames that original
call returns to `$BE6`, now in mode 1. The separately frozen zero-frame
successor executes **exactly one** `$BE6 BRA.W` instruction and stops before
`$BEC`. Comparing the **entire two-megabyte Chip RAM** before and after this
single instruction finds **no changed bytes**. Twenty-five additional
ordinary neutral frames leave the game in mode 1, with no human flags.

![Title-return successor after 25 ordinary frames](../runtime/progression-evidence/progress-title-visible/framebuffer.png)

The screenshot is a lossless conversion of the retained raw PPM. It is a
subsequent visible state, not proof that a branch instruction changed any
pixels. Other normal title loops also execute `$BE6`. The unmatched-mode
NOP at `$BEA` is a **different** path and is not claimed as observed.

### Bonus: live difficulty 6 normalized to 5

The genuine R19 two-human round-`$61` state starts at difficulty 5. Holding
only ordinary Up inputs eventually advances through the next bonus
selection: the primary stop is at `$638C` in mode 5 with BCD round `$63`
(decimal 63), human flags `1/1`, and difficulty **6**. The actual source
instruction at `$637E` has incremented difficulty to 6. Its signed
comparison at `$6388` fails the less-than-six branch, selecting the cap.

The zero-frame successor dispatches exactly these two instructions:

1. `$638C MOVE.B #5,$83D`: overwrite the difficulty byte with 5.
2. `$6392 BRA.S`: return to the shared `$63AA` exit before that exit dispatches.

The complete before/after Chip RAM comparison finds **one and only one
changed byte: `$83D` goes from 6 to 5**. All other Chip RAM bytes, round
points and human flags are unchanged during this two-instruction control.
The subsequent 25 ordinary held-Up frames remain in mode 5, difficulty 5,
human flags `1/1`.

![Bonus continuation at difficulty five](../runtime/progression-evidence/progress-bonus-visible/framebuffer.png)

This is a causal machine-state witness of the cap, not a modified difficulty
fixture. It does not establish how every possible bonus round or player
configuration behaves.

### No-human wrap: 16 real round advances, no `$6302`

The source's no-human path increments difficulty at `$62F4`, compares its
signed value at `$62FE`, and can store 2 at `$6302` when the threshold is
reached. Both fixed 24,000-frame trials exercise **eight** real
`AdvanceRoundCycle` calls (`$623C`) and associated difficulty increments.
Neither executes `$6302`.

The observed non-human sequence is not one indefinitely escalating fight:
each session performs one short demonstration fight and then naturally
transitions through modes 1, 3, 4 and 8, returning to title and a fresh
session. `StartFightGame` invokes the session initialization that clears the
`$650..$98B` range, **including difficulty `$83D`**, before the next demo.
Each of the two complete runs shows four such cycles. That explains the
bounded non-observation without asserting universal unreachability: other
authentic paths, input schedules or longer game histories remain open.

## Coverage, replay and preservation

| Cumulative measurement | R31 | R32 |
| --- | ---: | ---: |
| Complete canonical captures | 183 | **191** |
| Captured emulated frames | 225,190 | **277,610** |
| Actual instruction dispatches | 2,972,386,775 | **3,651,069,794** |
| Visited decoded instruction starts | 9,650 / 10,020 | **9,653 / 10,020** |
| Instruction-start coverage | 96.31% | **96.34%** |
| Unvisited starts / regions | 370 / 42 | **367 / 41** |
| Direct-call target entries | 222 / 229 | **222 / 229** |

The **eight new captures** (four primary, two zero-frame and two visible
controls) add **52,420 emulated frames and 678,683,019 dispatches**. Exactly
three previously unseen starts are now visited: **`$BE6`, `$638C`, `$6392`**.
There are no unexpected in-image starts, odd-PC dispatches or upper-address
aliases. The new cumulative [coverage report](progression-coverage.json)
and [unchanged R26 partition report](progression-progress.json) preserve the
remaining 367 starts in 41 gaps. Counts are instruction *starts*, not
branches or a proportion of gameplay semantically explained.

All eight cases were re-executed from the frozen plan under the same native
observer in an **independent, fresh, dependency-respecting replay**. The
[comparison record](../runtime/progression/replay-verification.json) is
PASS with no retries: normalized traces, instruction profiles, physical
input acceptance, complete snapshots/Chip RAM and framebuffers agree.
Replays are verification, **not additional canonical gameplay runs**.

The [semantic audit](progression-runtime.json) confirms instruction encodings,
frozen plan lineage, original root hashes, all eight captured outcomes,
the complete before/after memory comparisons and the negative demo bounds.
Its [36 offline regressions](../tests/test-progression-runtime.py) use
private mutated copies to test rejection paths; they never mutate canonical
evidence. The [source-preservation audit](progression-preservation.json)
compares the R32 project with the exact R31 ZIP.

## Remaining work

The next distinct R26 follow-up, **group 9**, is a *static producer and
ownership audit* of the unresolved AI threat/hold path near `$7088` and
bottom clipping near `$1BCE8` and `$1BDFA`. Any later runtime campaigns
should be separately bounded and predeclared. The `$6302` no-human wrap,
R31 shape-`$13` geometry and five-plus-two score saturation, the narrow
placement path and earlier exact-tie/edge cases all remain explicit open
questions. The retail disk-check variant is a separate later category.
