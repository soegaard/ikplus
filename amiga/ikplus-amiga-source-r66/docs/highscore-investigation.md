# R29 — high-score source, rejection and presentation

R29 confirms three parts of the fifth R26 follow-up group: the second-human
score source, a complete nonzero-score rejection, and both natural browser
drawing orders. The bounded attempt to obtain a near-bottom qualifying score
does **not** succeed. Its three complete misses are retained; the bottom-row
viewport clamp remains unobserved.

The results add runtime evidence to the existing
[high-score contracts](highscore-contracts.md), not a claim that those static
rules were newly discovered. R28's exact top-pair/all-three tie cases also
remain open; they are not rerun in this campaign.

## Scope and provenance

The delivered baseline is `ikplus-amiga-source-r28.zip`, 229,332,298 bytes,
SHA-256 `d8bc0459ba03814d8dbe26177279161ec945dfd5b8f8bdd56d40dd896e14fb8e`.
All earlier evidence is retained unchanged.

The unchanged native vAmiga observer runs locally from authentic checkpoints
with ordinary physical controller inputs. There are no new RAM, register,
program-counter, code, score, table, marker or random-state changes, no AI
freeze, and no new ADF acquisition. The runtime checkpoints retain the already
documented three NOPs at `$180A..$180F` instead of the retail disk-check call.
The reconstructed source retains the retail call and still reassembles to the
exact retail image.

The [protocol](../runtime/highscore/protocol.json) was written before these
runs. The finite [bottom-row schedules](../runtime/highscore/bottom-attempts.json)
were declared before the earning trials; the later, separately declared layer
continuations reuse existing browser entries. The final replay plan pins both
records and every input/checkpoint identity. Its expected outcomes were frozen
after exploration and tested by subsequent independent execution.

The two source/rejection cases succeed on their first eligible schedules.
Their unused Left alternatives are retained as declared inputs, not counted
as executed trials. Exactly two naturally randomized browser entries are
needed; twelve short layer captures continue those same entries rather than
creating twelve additional random selections.

## Results at a glance

| Question | Actual observation | Status |
| --- | --- | --- |
| Does the nonzero third-place slot select the second human's score? | Seven instructions select red's zero score from `$7D9/$7DA`, with distinct white 2,800 and computer 9,100 totals | Confirmed |
| Does a nonzero rejected score complete both warning displays and reach the browser? | White 2,000 fails against row 49's 5,100; scene 19, practice scene 20, sort and browser all complete | Confirmed |
| Does a candidate in sorted rows 45–49 use the bottom viewport? | All three earning trials leave red at 5,000, below the current cutoff | Not reached; setup misses retained |
| Do both natural drawing-order branches execute and publish frames? | The two browser entries select bits 0 and 1; separate successors prove calls, filter and publication | Confirmed |

## What changes in coverage

| Measurement | R28 | R29 |
| --- | ---: | ---: |
| Complete canonical gameplay captures | 115 | 146 |
| Visited decoded instruction starts | 9,636 / 10,020 | 9,645 / 10,020 |
| Instruction-start coverage | 96.17% | 96.26% |
| Unvisited instruction starts | 384 | 375 |
| Contiguous unvisited regions | 45 | 42 |
| Visited direct-call target entries | 222 / 229 | 222 / 229 |

The **31 new captures** contain **16,154 emulated frames** and
**215,581,652 instruction dispatches**: twelve source/rejection captures,
seven bottom-setup/trial captures, and twelve layer continuations. These are
checkpoint workloads, not 31 independent whole games or a continuous session.

Nine previously unvisited starts become observed:

- `$A15A`, the alternate score-source offset.
- `$A4B2/$A4B8/$A4BE/$A4C4/$A4CA/$A4CE`, the alternate renderer branch.
- `$793A/$793E`, two incidental contact-geometry tests.

The practice suffix already had R27 zero-sum witnesses. R21 also had a
nonzero rejection prefix. R29 supplies a complete same-chain nonzero
rejection witness; it does not add those already visited instructions again
or splice older runs together as proof of a single execution.

The incidental contact counters do not establish which special contact
outcome occurred or complete the later contact-investigation group. The
three bottom-clamp starts `$A220/$A224/$A228` remain unvisited.

The cumulative union now contains 206,061 frames and 2,705,588,537 dispatches.
There are no unexpected in-image starts, odd-PC dispatches or upper-alias
dispatches. The known `$180A` runtime variant remains separate from the
9,644 stable reference first-opcode addresses.

The [raw-derived coverage](highscore-coverage.json) and
[R26 partition mapping](highscore-progress.json) leave 38 ordinary-input
candidates, 69 data-contract-gated starts, 189 residual starts, 72 retail-variant
starts, three timing candidates and four unresolved starts. The seven
previously unresolved data fields remain unresolved. Instruction-start
coverage is not branch coverage or a percentage of recovered meaning.

## Second-human source: what is actually selected

The candidate run resumes the R28 white-inactivity continuation and applies
ordinary Up on physical port 1, which controls red. After 3,730 frames, the
game reaches `$A152` with third-place fighter slot 1 and initials controller 1.
Those are separate fields; equality in this observation is not a reason to
treat them as one field.

White, red and computer totals are 2,800, 0 and 9,100. The next capture runs
exactly seven instructions and stops before `$A174`, without completing another
video frame. `$A15A` sets `D2=3`; `A0=$7D6` addresses the packed-BCD total-score
array. The copy reads `$7D9/$7DA`, the first two bytes of red's three-byte total,
and puts zero into the row-50 candidate score. Its marker becomes 1.

The distinct other scores and exact copy instructions positively attribute
the zero value to red. This is stronger than observing a zero-filled row
without knowing which source was read.

The following gate adds the two score bytes **modulo 256**. In this run both
bytes are zero, so it bypasses dot initialization, the row comparison and
scene 19. The old `ADM` initials remain in the candidate workspace. Practice
scene 20 still completes and leads to the browser. This is a zero-sum bypass,
not a nonzero comparison rejection; unusual nonzero BCD byte-sum cases were
not exercised.

## Nonzero rejection: what the player sees

The separate rejection run resumes an authentic R21 checkpoint where ordinary
attacks have already earned white 2,000 points. Physical port 2 holds Up, with
fire released. After 735 frames, the same source entry selects white slot 0.
The current lowest visible score is 5,100.

The candidate high/low bytes are `$00/$20`; the threshold is `$00/$51`.
The nonzero sum admits comparison and initializes the three candidate initials
to dots. At the stop before `$A19E`, `D1=49`, `D2=50`, and `SR=$2000`, with
`N=V=Z=0`. The strict qualification branch is not taken. Its successor proves
the branch execution and completes the first warning.

The visible messages are:

> WHITE DID WELL BUT / HAS NOT QUALIFIED / FOR HALL OF FAME

then:

> PRACTICE IS / DEFINITELY / RECOMMENDED

These are scene-message IDs 19 and 20, not auxiliary-message IDs. The first
display completes its 200 hold decrements. The subsequent segment takes 155
whole frames, including setup and HUD work, and completes all 150 practice
hold decrements. Hold values are not silently equated with elapsed segment
length.

Before the practice tail, the human flags are `[1,0,0]`. The tail explicitly
clears both human flags. The cached human count remains 1 in these snapshots:
this code does not immediately recount the flags. The zero-score red route
has the analogous `[0,1,0]` to `[0,0,0]` transition.

The continuation after `$A1D8` actually executes the jump, the stable 51-row
sort and the browser call. The 50 visible rows remain unchanged; the low
candidate stays in workspace row 50 with its marker. True rejection retains
the dots, whereas zero-sum bypass retains `ADM`. Both browser routes then run
25 additional frames so the evidence is not only a pre-render breakpoint.

The [candidate audit](highscore-candidates.json) checks source anchors, exact
copy dispatches, candidate bytes, comparator flags, holds, participant fields,
table contents, browser initialization and complete captures.

## Bottom-row attempt: why it is still open

The existing successful bomb-turn checkpoint contains white 100, red 5,000
and computer 12,800 points. A one-frame ordinary continuation reaches an
initialized normal round 7: all poses and round state have been reset by the
game itself, before the test inputs begin.

The visible table tail, rows 44–49, is 5,600, 5,500, 5,400, 5,300, 5,200,
5,100. Under the established strict comparison and stable insertion contract,
a candidate of 5,200–5,600 would occupy rows 49–45; equality with the 5,100
cutoff would not qualify.

Red Down without fire requests a move whose attacking pose can award a small
increment. That is a setup hypothesis, not a promise of a hit. Three finite
pulses were declared in advance; all start from the same initialized checkpoint.

| Red Down pulse | Recorded earning segment | Subsequent neutral frames to `$A152` | Red score at candidate entry | Result |
| ---: | ---: | ---: | ---: | --- |
| 120 frames | 121 frames, including release | 3,215 | 5,000 | Below cutoff |
| 240 frames | 241 frames, including release | 3,345 | 5,000 | Below cutoff |
| 360 frames | 361 frames, including release | 3,775 | 5,000 | Below cutoff |

All three reach the correct sole-red route in round 8, with third-place slot
and initials controller both 1. No further earning input is introduced after
the declared release. They stop before the score copy at `$A152`; these are
score-setup misses, not failed executions of the viewport clamp. There is no
fourth earning trial or fabricated candidate score.

The source contract remains: for sorted candidate rows 45–49, first-visible
row becomes 45 and selected line becomes `candidate_row - 45`. This campaign
does not provide a live insertion, initials-entry or title-return witness for
that case. A later targeted attempt should first establish an ordinary small
award with before/after score evidence, then preserve the required elimination
route, rather than merely lengthen the same ineffective Down pulses.

## Browser composition: order, publication and visible frames

The two browser entries call the ordinary random service. The red-zero route
selects bit 0 at `$82A`; the true-rejection route selects bit 1. No random seed,
draw-order bit or intermediate CPU state is changed. Only two of the allowed
four entry cases are needed.

Both branches first restore the background and draw fighter 1 and sign-holder
fighter 0. They then differ as follows:

| Natural bit | Ordered remainder of the scene |
| ---: | --- |
| 0 | Fighter 2 → shadow filter → score rows → publish |
| 1 | Score rows → fighter 2 → shadow filter → publish |

Six dependent captures per branch stop around the actual calls, filter,
publication and a visible-frame successor. An arrival at a call is not counted
as execution; the following capture must contain its dispatch. Zero-whole-frame
successors still execute CPU instructions. Publication state is checked
separately from the later fully scanned raster.

![Naturally selected bit 0 browser scene](../runtime/highscore-evidence/layer-under-visible/framebuffer.png)

![Naturally selected bit 1 browser scene](../runtime/highscore-evidence/layer-over-visible/framebuffer.png)

These lossless PNGs are pixel-identical conversions of the canonical PPMs.
The fighters occupy different positions in the two game states. The images
therefore show real browser scenes, **not** a controlled A/B test isolating
one overlapping glyph/fighter pixel. Source order and dependent calls prove
the compositing order; they do not alone prove a particular visible occlusion.

A terminal RAM viewport value can already belong to the next in-progress
draw, while the framebuffer shows the last published frame. The report does
not infer displayed ranks solely from terminal `$8FA`. The
[presentation audit](highscore-presentation.json) records exact stopped states,
call counts, buffer selection and the limits of the visual comparison.

## Reproduction, verification and delivery

The [runtime instructions](../runtime/highscore/README.md) describe read-only
checks and fresh native replay. The
[verification record](highscore-verification.txt) records byte-identical
assembly, offline tests, historical-file preservation and exact comparison
results. The [independent replay record](../runtime/highscore/replay-verification.json)
retains file identities and any verification-only retry disposition.

One later integrity check found `reject-up-source-before/trace.jsonl` in the
initial independent replay incomplete, although the replay had passed its
immediate checks. All 31 canonical captures remained complete. The incomplete
verification output was preserved without repair; a separate dependency-closed
retry covers that source case and all its compared descendants. Its cause is
not established. Verification repeats are not added to gameplay coverage.
The [diagnostic copy](../runtime/highscore-verification-diagnostics/README.md)
retains the incomplete file unchanged, separately from the canonical evidence.

The full archive preserves the entire R28 project and adds the R29 work.
The smaller source-and-tools archive contains the same readable source and
supports independent byte-identical assembly, but omits the bulky raw runtime
corpus. It is a convenience download, not a substitute for reproducible
runtime evidence.

## Next bounded questions

The open high-score case is now specific: earn a small ordinary increment
from the 5,000-point checkpoint and keep red as the eventual candidate. The
three failed pulse schedules constrain that setup; they do not establish
unreachability.

The next separate R26 group is crowded scene-message speaker placement when
no six-cell gap is free. It should use its own finite movement/phase sweep and
keep actual fighter footprints, chosen gap, correction-loop bounds and
published text position separate. Neither that group nor the later detailed
contact cases is claimed complete by R29's incidental counters.
