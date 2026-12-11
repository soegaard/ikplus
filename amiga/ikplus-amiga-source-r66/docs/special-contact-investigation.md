# R35 — special contact shapes, two-point awards, and the seven-point boundary

R35 closes the shared **five-plus-two point path** with an actual machine
before/after sequence. It also establishes a **human class-two award** and
two different outcomes of the special shape-$13 test. These are distinct
findings, not one combined special attack.

The precise **geometry-seven** shape case remains open. Four fixed trials
are retained as complete negative results: their intended turn setup did
not leave the human fighters facing the required direction. The original
retail disk check remains deferred.

## What the player sees, and what the game stores

| Observation | Actual result |
| --- | --- |
| Human white hits blue | Round points **3 → 5**, numerical score **600 → 1000**, floating **400** label |
| Red AI hits blue while holding five points | Round points **5 → 7**, numerical score **1800 → 2600** |
| HUD after the seven-point award | **Six** filled red pips, not seven; the next normal round check enters result mode 3 |
| Shape-$13 clear at geometry 0 | One contact-data byte changes; the target's visible pose is unchanged |
| Shape-$13 test at geometry 6 | Contact shape is retained; no Chip RAM bytes change during comparison/branch |

The two-point class does **not** mean every numerical score is exactly twice
its class-one counterpart. Attack indices 7 and 9 award 1000 in both score
tables. Numeric increments, floating-label selectors, and recovery times
are separate parallel tables. The demonstrated AI attack uses index 3:
it adds 800 numerically but selects the independently stored graphic 2,
whose artwork depicts 400. The original data is retained, not corrected.

## Two independent uses of orientation

| Decision | Geometry codes | Location |
| --- | --- | --- |
| Replace mapped shape `$13` with shape zero | **0 or 7** | `$7926..$7942` |
| Give class-two contact after a lane passes reach | **1 or 6** | `$7AA2..$7AAE`, then `$7AF4` |

For normal binary facings and nonwrapped positions, 1/6 are the face-to-face
arrangements. Geometry is formed from **body-reference bytes**, not simply
the left edges of sprites: X+12 for facing zero, X+28 for facing one, with
byte-wrapped subtraction. A shape-zero result does not imply class two or
even a successful hit. The lane/reach checks still follow it.

The index domains are also different:

- **Move `$0A`** is an animation sequence.
- **Pose `$1A`** is its third stored visible pose.
- **Contact shape `$13`** is the six-anchor row mapped from that pose.

Move `$0A` visits poses `$19,$1B,$1A,$00`. Holding the admitted human request
holds `$1B`; releasing it allows `$1A` to follow. Selecting another contact
shape does not change the visible pose.

## Human two-point hit: an inclusive endpoint really accepts

The preserved R30 two-human checkpoint and R31 white-attack script first
run for 1000 frames. This creates a new authenticated prefix with white at
three points. A fixed ordinary-input tail reaches pre-`$7AF4` after 20 more
frames, with white attacking blue:

| Field | Actual value |
| --- | --- |
| Attacker / target | Human white slot 0 / blue slot 2 |
| Poses | Attacker `$15`, target `$00` |
| Attack / lane / shape | Index 4 / lane 2 / shape 0 |
| X and facing | White 79/facing 0; blue 72/facing 1 |
| Geometry / facing pair | 1 / 1 |
| Attack anchor | `79 + 26 = 105` |
| Target anchor | `72 + 40 − 7 = 105` |
| Delta / width | **0 / 5**, accepted inclusively |

At pre-`$7AF4`, **D0.B is zero**, the table's class-selection flag. It is
not yet the binary hit class. The dependent CPU continuation reaches
pre-`$7B30` with **D0.W=2**, the class-two numeric score byte `$04`, and
white still at three points.

A second zero-complete-frame continuation stops pre-`$7D02`. It executes
the hit-class store, pending increment store, packed-BCD award and point
addition: white becomes **five**, blue's hit class becomes **two**, and
white's round/total score changes from 600 to 1000. All 2 MiB of Chip RAM
are compared; 76 byte positions differ, including stack and HUD writes.
The point-add instruction dispatches once; the seven-store does not.

The pending point byte `$842` was **already 2** from an earlier award.
Its unchanged value alone is not evidence of this new hit. The proof uses
the actual class register, executed stores and changed point byte.
The pending BCD byte was stale at pre-`$7AF4` too; class-two selection
replaces it before the award.

The two zero-frame controls use the frozen `human-held.keys` schedule,
which reasserts Down+Right after the tail's elapsed-20 release. They are
ordinary physical inputs, not unchanged-controller continuations of the
entire earlier input stream. No game RAM, registers or RNG are edited.

The 25-frame neutral successor paints six pip cells and shows the 400 label:

![Human two-point award and floating 400 label](../runtime/special-contact-evidence/sc-human-visible/framebuffer.png)

## A genuine five-plus-two sequence, one instruction boundary at a time

The short source-guided route comes from the retained R27 `scenery-fish`
trace. Its ordinary human session includes a naturally earned red-AI
five-point state. R35 repeats that unchanged keyboard-input prefix for
1300 frames, then uses neutral input. Five frames later, the AI's next
accepted hit reaches pre-`$7AF4`.

Red is attacker slot 1, using pose `$14` / attack index 3 against blue
slot 2. Geometry is 6; lane 1 has anchors 51/52, width 5 and delta 1.
The same class-two path applies to human and computer-controlled attackers.

At pre-`$7CF0`, red has **five** points, with `$842=2`, `D0.B=2`,
`D2.W=1` and `A0=$7D2`. Two separate continuations establish the change:

| Observed window | Dispatched instructions | Complete Chip RAM comparison |
| --- | --- | --- |
| Pre-`$7CF0` → pre-`$7CFC` | ADD, comparison and branch: exactly **three** | Only `$7D3` changes: **5 → 7** |
| Pre-`$7CFC` → pre-`$7D02` | The seven-store at `$7CFC`: exactly **one** | **Zero** changes: it writes **7 over 7** |

Thus the point-add window proves the actual five-to-seven transition.
The following seven-store is **idempotent** in this case. An equal RAM
snapshot does not imply that it was skipped: its instruction dispatch is
retained explicitly. CPU/device state still advances, so the equality
claim is limited to the complete inspected Chip RAM region.

The source checks the six-point round-end threshold at the beginning of
the next foreground fight iteration. It does not interrupt this award
halfway through. The 25-frame successor therefore has `[0,7,2]` points,
six filled red pips, a 2600 score and game mode 3:

![Seven stored red points, six visible pips and score 2600](../runtime/special-contact-evidence/sc-saturation-visible/framebuffer.png)

This is a **live AI five-plus-two witness for the shared game routine**.
The human three-plus-two witness is separate. R35 does not claim a human
five-plus-two capture or a live wrapped addition producing a value above
seven. The general signed-byte clamp is independently covered by the
bounded static model and all 65,536 byte-addition combinations.

## Shape zero versus retained shape: exact RAM controls

Two new observation stops reuse previously established ordinary-input
routes. They do not inject a pose or place a fighter in memory.

| Window | Actual pair | Geometry | Executed instructions | Chip RAM difference |
| --- | --- | ---: | --- | --- |
| `$7942 → $7946` | White pose `$43` attacks blue pose `$1A` | **0** | One `CLR.B` | Only `$835: $13 → 0` |
| `$793A → $7946` | Blue pose `$45` attacks white pose `$1A` | **6** | Comparison and branch | **None** |

The first stop arrives after 600 frames; the second after 2805. Neither
window changes the visible target pose. Shape zero has anchors
`[13,13,7,18,3,22]`; shape `$13` has `[6,15,7,17,$80,19]`, with `$80`
marking an absent lane. The substitution therefore changes the contact-shape
anchors, including making lane 4 present, without changing the pair-geometry
byte or substituting artwork.

## Geometry seven: the intended setup did not complete

The fixed preparatory input pressed Down+Fire on both human controllers,
released at frame 12, and ran to frame 80. Both move-$0D requests were
accepted, but both human facing bytes remained zero. The trace/counter
pattern is consistent with early release cancelling the reversible first
entry before the turning entry is reached. Walking Left also does not
directly set a fighter's facing.

All four predeclared phase trials then run their complete 160-frame bounds.
None reaches `$793A`. Their attacker onsets are 16, 24, 32 and 40 frames
relative to the same restored setup. Since the mirrored-facing prerequisite
was not achieved, these are **failed-setup probes**, not a demonstration
that geometry seven is unreachable. No further adaptive input search was
performed after this bounded family.

The R31 generator's historical comment that Up+Right+Fire requests `$0A`
in the mirrored map is incorrect. It requests `$0A` in the **normal** map
and `$10` in the mirrored map; Up+Left+Fire reverses those values. R31's
actual red fighter initially faced zero, so the physical script and its
preserved results remain valid despite that rationale error. Original
scripts and evidence are retained unchanged; the R35 listing documents
the distinction and the ordinary map's facing-XOR-turn-latch selection.

## Protocol, replay and cumulative coverage

The [initial protocol](../runtime/special-contact/protocol-initial.json),
scripts and native observer identities were frozen before any R35 capture.
All eleven initial cases completed, including the misses. Only the nine
qualifying, predeclared controls were then selected in the
[continuation record](../runtime/special-contact/continuations.json).

All **20 cases** independently replayed with freshly replayed dependent
parents. Full normalized machine snapshots, CPU state, framebuffers,
physical logs, per-PC counters and complete normalized traces agree.
The R34 native observer binary is reused unchanged. Independent replays
are not added to gameplay coverage.

| Measurement | R34 baseline | R35 cumulative |
| --- | ---: | ---: |
| Complete canonical capture workloads | 199 | **219** |
| Emulated frames | 280,177 | **286,677** |
| Instruction dispatches | 3,687,015,289 | **3,774,928,257** |
| Visited instruction starts | 9,653 / 10,020 | **9,653 / 10,020 (96.34%)** |
| Unvisited starts / regions | 367 / 41 | **367 / 41** |
| Visited direct-call targets | 222 / 229 | **222 / 229** |

R35 adds 6500 observed frames and 87,912,968 dispatches but **no newly
visited instruction addresses**. Its contribution is stronger semantic
evidence for already visited code. Repeated prefixes are separate capture
workloads, not newly discovered continuous game time or branch coverage.

The source remains the lossless recreation of the unpacked executable,
not recovered author source. Historical runtime checkpoints retain their
documented disk-check bypass; the retail assembly retains its original
disk-check call. No new game-code patch or synthetic gameplay is used.

See [the exact runtime audit](special-contact-runtime.json),
[the cumulative coverage](special-contact-coverage.json),
[the independent replay record](../runtime/special-contact/replay-verification.json),
[the regression report](special-contact-regressions.json), and
[reproduction instructions](../runtime/special-contact/README.md).

**Next useful question:** obtain a correctly observed turn and released
move-$0A pose before another bounded geometry-seven test. The source-level
scoring and five-plus-two investigation no longer depends on that case.

