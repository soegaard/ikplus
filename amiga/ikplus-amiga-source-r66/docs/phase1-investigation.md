# R27 — scenery, German text and auxiliary composition

R27 completes the first three groups in the R26 plan using the unchanged native
observer and ordinary physical keyboard/controller input. It adds readable
source comments and reproducible evidence, not altered gameplay.

## Result and scope

| Measurement | R26 | R27 |
| --- | ---: | ---: |
| Canonical gameplay captures in the accumulated corpus | 58 | 84 |
| Decoded instruction starts observed | 9,570 | 9,610 |
| Decoded instruction starts in the listing | 10,020 | 10,020 |
| Address coverage | 95.51% | 95.91% |
| Unvisited starts / contiguous runs | 450 / 63 | 410 / 47 |
| Direct-call target entries observed | 222 / 229 | 222 / 229 |

The new 26 captures total **27,435 emulated frames and 361,384,186 dispatches**.
All 23 intended instruction starts are observed. Seventeen additional starts
execute along the ordinary routes: first-human inactivity handling, a
round-points store, and the nonqualifying-score presentation suffix. These are
incidental dispatch witnesses, not a claim that all later planned scenarios
have been explained or completed.

The combined corpus contains 169,054 frames and 2,207,675,145 dispatches across
separate checkpoint workloads. There are no unexpected in-image starts, odd-PC
dispatches or upper-alias dispatches. The one known listing-address variant is
unchanged: the supplied runtime snapshot has three NOPs where the retail image
calls its disk-signature check. The assembly reconstruction retains the retail
bytes. R27 does not restore, bypass or exercise the special ID24 failure case.

The 40 gains all come from R26's ordinary-input candidate class. Its remaining
count is 73. The other historical classifications remain 69 producer/data-gated,
189 residual, 72 retail-variant, 3 timing and 4 unresolved instructions.
See [the exact address/part mapping](phase1-progress.json). The old
[R26 review](unvisited-regions.md) remains unchanged and explicitly historical.

## 1. Requested scenery

The four original R19 key schedules were replayed separately from the same
authenticated `human-fight` checkpoint, now with complete instruction counters.
Each full run lasts 4,500 frames. Five shorter independent prefixes provide
actual in-event images; their intermediate trace records match their full-run
prefixes exactly.

All 14 target starts execute once across the **four full** cases: four request
stores, their four following branches, and the three-instruction PAC and PERI
requested-selection paths. Prefix replays also execute these instructions;
their counts are reported separately rather than mistaken for unique events.

| Request | Post-store observation | Requested event observed | Request acknowledged | Event ends |
| --- | ---: | --- | --- | --- |
| PAC | Frame 141 | ID 6 by frame 142 | By frame 142 | After 300, by 305 |
| FISH | Frame 161 | ID 4 at frame 161 | After 162, by 163 | After 220, by 225 |
| BIRD | Frame 161 | ID 1 at frame 161 | After 840, by 845 | After 840, by 845 |
| PERI | Frame 171 | ID 7 by frame 172 | By frame 172 | After 500, by 505 |

Frame numbers are relative to this checkpoint. These are ordered observation
bounds, not per-instruction timestamps for every transition. The request flags
are **WORDs**, stored as `$FFFF`, not byte booleans. Fish clears its flag during
initialization; birds keep theirs until the flight ends. PAC and PERI counters
identify the requested extended selectors, distinguishing these appearances
from unrelated ambient selection.

The yellow visitor, fish/splash mark and periscope are visible in their prefix
frames. The first bird image at frame 300 has no confidently distinguishable
silhouette; it remains a valid counted attempt. A later frame-650 prefix shows
two silhouettes left of the gate. The first attempt to retain that later prefix
had an incomplete trace; it is preserved under `runtime/phase1-excluded` and
excluded. An identical-input retry is the complete canonical witness.

![Requested periscope at elapsed frame 260](../runtime/phase1-evidence/scenery-peri-visible/framebuffer.png)

The basic-choice byte left by an earlier event is not an extended PAC/PERI
selection index. Neither simultaneous request priority nor every possible
ambient/command timing is proved by these four cases.

Details: [independent scenery audit](phase1-scenery.json),
[full campaign notes](r27-scenery-findings.json).

## 2. German scenes, ranked names and headings

One ordinary GERM input sequence starts a consecutive seven-capture session.
The game accepts packed signature `$A2929332` and sets the language WORD to 1.
The result scene selects German width 18, adds two border cells, uses stream
`$1B340`, and substitutes the ranked name from `$1BA0A`. Standings `[1,2,0]`
select `ROT ` first. The completed result frame reads:

```text
ROT GEWINNT
BLAU BLEIBT DRIN
WEISS IST RAUS
```

The session then reaches a genuine ignored byte, `$5F`, in German scene 20 at
stream `$1B5F1`, offset `$19`. An exact stopped continuation executes **only**
the comparison at `$8BFC` and unequal branch at `$8C00`, reaching `$8C1A`.
No complete frame elapses, but two instructions do execute. The complete Chip
RAM image, line 1, column 12, height 0 and byte offset 25 remain unchanged;
the stop is still before the following offset increment.

The resulting scene visibly says `UNBEDINGT BEN`: its stored U-umlaut byte is
skipped. The five-instruction `$9E` normal-height body remains unvisited; no
synthetic `$9E` token is inserted to make it execute.

The same session continues naturally into the high-score browser. It selects
heading source `$1BA22` and visibly draws `POS / NAME / GÜRTEL / SCORE`, with
German `WEISS` belt labels. The high-score display uses a separate small-font
path that accepts `$5F`. Thus language selection and character handling are
not one uniform renderer. This inconsistency is documented, not corrected in
the byte-identical reconstruction.

Details: [independent German audit](phase1-german.json),
[full campaign notes](r27-german-findings.json).

## 3. Auxiliary messages and shadows/results

The ordinary S-up, L-up, A-up, N-down sequence supplies signature `$9FA69E31`
and selects ID19. Its first stopped call at `$1F08` has mode 1, hold 243 and
edge-highlight mask zero. That stop is before dispatch; successor captures
execute the call 17 times in total.

Two exact call-boundary continuations explain the ordering:

| Boundary | What the unmodified game did | Measured bitmap change |
| --- | --- | --- |
| `$1F08` to `$1F0E` | Drew ID19's glyphs | 183 bytes, rows 193–197, all four planes |
| `$1F0E` to `$1F14` | Applied the outward shadow filter | 141 bytes, rows 193–199, plane zero only |

At both stages, the **entire 32,000-byte drawing bitmap** agrees with a model
derived from the original text stream, font bytes and filter code. The filter
register contract also agrees. The final stop is before publication of that
frame. The separately published raster does not establish a clearly legible
complete ID19 line, so it is not presented as visual proof of readable text.
Palette entry 15 is a color index, not a fixed RGB color.

For Help during results, two earlier single-human setups finish with time zero
and outcome 1. Both are retained valid misses. The name `aux-round-nonzero`
records an attempted hypothesis, not a successful result.

The successful ordinary route starts from the retained bomb-entry checkpoint
with Up reapplied on both physical joystick ports. It reaches round 7 recovery
with points `[0,0,6]`, remaining time `$11` (**11 decimal seconds**), human flags
`[1,1,0]`, remembered moves `[1,1,0]` and outcome index 10. Help is accepted
two frames into recovery, selecting ID3 and auxiliary hold 250.

The recovery caller `$6560` then executes 21 times. The time-award caller
`$6044` executes once in its successor capture. The auxiliary hold remains 250
throughout this mode-3 chain: the ordinary mode-1 decrement at `$11D8` never
executes. This is not a universal claim that a Help message lasts 250 displayed
frames. The published time-award frame retains the belt/help line:

![Help remains visible with the time-award panel](../runtime/phase1-evidence/aux-time-award-render/framebuffer.png)

No ID24 acceptance, ID24-only draw branch or destructive body executes in the
ten auxiliary captures. Details: [independent auxiliary audit](phase1-auxiliary.json),
[full campaign notes](r27-auxiliary-findings.json).

## Reproducibility and limits

All 26 canonical cases were independently replayed. Normalized traces,
per-address counts, normalized complete snapshots, every Chip RAM byte and
exact framebuffer files agree. The compact
[verification record](../runtime/phase1/replay-verification.json) documents the
repeat of one verification dependency group after a retained trace was found
incomplete. Verification executions are not added to gameplay totals.

The [replay guide](../runtime/phase1/README.md) provides read-only validation,
separate-output replay, dependency selection and regression-test commands.
All new comments preserve the original instructions and operands. The
retail assembly is regenerated and reassembled independently; see the
[build verification](phase1-verification.txt).

These results do not establish every branch, every random sequence, every
visible frame or all possible participant combinations. Instruction-start
counts do not by themselves prove completion or operand values. The seven
previously unresolved data fields remain semantically unresolved; the narrow
physical observer is not a general watch of all game memory.

## Next investigation

The strongest next group is **ties and participant retention**, followed by
**high-score boundary cases**. R27 has incidental first-human inactivity and
score-rejection dispatches that provide useful starting witnesses, but it has
not attributed the reverse/second-human case, simultaneous inactivity, exact
upper/all-tie keys, bottom-viewport clamp or alternate display ordering.

Keep those as separate bounded ordinary-input cases. Record their ranking
keys, remembered requests, human flags, candidate score/table position and
rendered outcome before deciding whether the later R26 experiment is complete.
