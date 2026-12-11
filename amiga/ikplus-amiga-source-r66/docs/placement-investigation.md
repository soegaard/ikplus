# R30 — crowded scene-message placement

R30 completes the sixth R26 follow-up group with six predeclared ordinary-input
trials. **None reaches the below-six-cell narrow-gap adjustment.** The closest
actual result leaves seven free cells. All six misses are retained, and two
selected controls are followed through exact placement, drawing and publication.

A useful incidental result is recorded separately: three trials execute the
top-pair-tie selector, adding five previously unvisited instruction starts.
That does not convert the placement target into a success or execute the
all-three-tie branch.

## Scope, baseline and observer

The delivered baseline is `ikplus-amiga-source-r29.zip`, 283,752,633 bytes,
SHA-256 `79f3383de76478b4edf735d7ece6c643e450f018171bef1d36f687f509890c2e`.
Historical evidence is preserved unchanged.

Only ordinary keyboard and physical joystick actions are used. There are no
new game-RAM, coordinate, pose, facing, occupancy, register, PC, game-code or
random-state writes, and no AI freeze. The inherited runtime variant still
contains three NOPs at $180A..$180F; the reconstructed assembly retains the
original retail disk-check call. No new disk acquisition is involved.

The native observer is rebuilt from the unchanged retained sources and exact
vAmigaWeb core commit `42bdfa2f70c0f1a34d6bad74a378c021cf04e42a`.
Its executable is 11,902,824 bytes, with SHA-256
`ba2564e1635dd38e2b15e24a4ab4dd7c1f21e2ba1fd715f40491ce1f3d2ec22e`.
This is **not** the historical R29 binary. The
[observer record](../runtime/placement/observer.json) pins the new identity.
A 3,000-frame startup control matches the retained normalized complete machine
state and framebuffer exactly; the isolated six-dispatch fixture also passes.
Neither control is counted as new campaign gameplay.

The [initial protocol](../runtime/placement/protocol-initial.json) predates the
sweep. A [pre-continuation amendment](../runtime/placement/continuations.json)
records the selected controls and corrects an invalid provisional publication
address, $65E8, to the actual post-publication RTS at $663A. No capture used
$65E8. Both records and the [final protocol](../runtime/placement/protocol.json)
are retained and pinned in the frozen replay plan. Expected outputs were
frozen after exploration and then checked by independent execution.

## The actual six-trial result

A fixed 250-frame preparation sends F2 at elapsed frame 100 and F10 at 200.
Its snapshot confirms mode 1, human flags [1,1,0], two humans, speed selection 4,
and X positions [36,82,122]. All six trials resume this exact unedited state.
Physical port 2 controls white slot 0; port 1 controls red slot 1.

The sweep uses neutral, Up, Down, and three finite outward pulses. During
each outward pulse white moves Left and red moves Right without fire;
both return to Down afterward. Every trial reaches $80CA after 1,540 frames,
with mode 3, a newly selected nonnegative scene ID and visibility zero.

| Trial | X positions at placement | Pose IDs | Occupied intervals, slots 0/1/2 | First longest free interval |
| --- | --- | --- | --- | --- |
| Neutral | [38,82,35] | [0,0,0] | [5,12), [16,23), [0,14) | [23,40), length 17 |
| Both Up | [150,150,144] | [0,0,0] | [33,40), [33,40), [32,39) | [0,32), length 32 |
| Both Down | [61,107,49] | [0,0,0] | [11,18), [22,29), [0,15) | [29,40), length 11 |
| Outward at 1000 for 12 frames | [82,131,70] | [0,0,0] | [16,23), [28,35), [13,20) | [0,13), length 13 |
| Outward at 1000 for 24 frames | [47,107,3] | [0,0,0] | [7,14), [22,29), [0,10) | [29,40), length 11 |
| Outward at 1300 for 12 frames | [68,120,39] | [47,0,0] | [13,22), [26,33), [0,12) | [33,40), length 7 |

These intervals are produced from actual pose-edge bytes and facings, including
slot 2's specific edge extension. The full 40-byte occupancy map, all three
start/end/span arrays, and the first-longest scan agree with the independent
source model in every stopped state.

$80CA is **before** the length test: arrival alone does not prove its branch.
The selected controls' successors execute $80CA/$80CE/$80D2 and arrive at
$8132 with the narrow body still unvisited. The other four trials stop at
the gate and are not silently credited with subsequent drawing.

Post-round recovery matters. The game clears human requested moves and
continues updating poses during its 100-service-tick recovery. Holding Down
during the fight therefore does not imply a Down pose at message placement.
The last trial even retains pose 47 for white at the gate. These observations
do not prove the desired crowded geometry impossible; the six-trial bound is
simply exhausted.

## Two complete placement and drawing controls

Per the protocol, the first smallest-gap trial and the first widest distinct
control are continued. No new movement search is added.

| Actual case | Saved gap | Speaker column | Text-left column | Placement rule |
| --- | --- | ---: | ---: | --- |
| Closest, trailing gap | start 33, length 7 | 33 | 17 | (7-6)>>1 = 0, then right-edge text placement |
| Wide, leading gap | start 0, length 32 | 13 | 6 | (32-6)>>1 = 13, then centered text placement |

Each chain records separate stops at $8132, $818E, $7EE2, $65A6 and $663A,
then a 25-frame successor. Thus the evidence separates a selected position,
stored columns, returned panel/text/speaker drawing, shadow filtering,
ordered buffer publication and a later scanned raster. These two unlike
game states are not a pixel-matched visual experiment.

The closest case shows the speaker at the right, accompanying a result
announcement. The wide case places the speaker left of the clustered fighters,
under a tie announcement. The lossless PNGs were visually reviewed and are
pixel-identical conversions of the original PPMs:

![Closest retained placement: seven-cell gap](../runtime/placement-evidence/placement-close-visible/framebuffer.png)

![Wide-gap placement control](../runtime/placement-evidence/placement-wide-visible/framebuffer.png)

The [semantic audit](placement-runtime.json) checks the actual source anchors,
snapshot fields, gate and successor profiles, drawing calls and publication
state. It does not infer a narrow correction from the presence of a speaker.

## Incidental top-pair-tie evidence

The Both Down trial and both frame-1000 outward-pulse trials naturally execute
$5DC8, $5DCC, $5DD2, $5DE0 and $5DE4 once each. These are the first retained
ordinary witnesses for the top-pair comparison and offset-14 selector.

At the later placement gate, the complete ranking keys (round points,
score-high byte, score-low byte) are:

| Trial | White key | Red key | Blue key |
| --- | --- | --- | --- |
| Both Down | [1,0,2] | [0,0,0] | [1,0,2] |
| Outward 1000/12 | [2,0,4] | [0,0,0] | [2,0,4] |
| Outward 1000/24 | [1,0,2] | [0,0,0] | [1,0,2] |

All three retain standings [0,2,1], ranked-human mask 5, outcome index 19,
and result/scene ID 7, consistent with the existing stable-ranking model.
These are prefix dispatch counters plus a consistent post-recovery snapshot,
**not before-comparison CPU-register captures**. No new tie-search campaign
was performed. The all-three offset at $5DD6/$5DDA remains unvisited.

## Corrected planning example and model limits

R26's synthetic X=[24,84,132], poses=[32,32,32], facings=[0,0,0] example produces
[2,12), [17,27), [29,39). Its first longest free interval is **[12,17)**:
start 12, length 5. The historical description incorrectly called 17 the start.
Those historical reports remain intact; this correction is explicit and tested.

This example enters only 18 of the 23 narrow-target instruction locations in
the local model: neither neighbor belongs to slot 2. The fixture is not an
ordinary gameplay observation and is excluded from coverage.

The reusable model in `tools/placement_geometry.py` preserves:

- byte wrapping and signed-byte comparisons separately from signed-word indexes;
- the marker's do-while semantics, including a possible start=end write;
- slot 2's specific corrections and overwrite priority;
- the first-longest tie rule and trailing-run flush;
- the full indexed pose-byte window, including actual bytes beyond the nominal
  pose table when a raw pose index selects them;
- explicit stops for missing/out-of-map bytes or the 512-iteration limit.

A model stop is not a claim that the 68000 faults, and a locally terminating
fixture is not a proof of termination for all arbitrary game states.

## Coverage, reproducibility and remaining work

The 19 new captures execute 9,550 frames and 133,583,982 instruction dispatches.
They extend the 146-capture R29 baseline to **165 captures** and
**9,650 / 10,020 visited starts (96.31%)**. Five starts are incidental gains;
zero of the 23 narrow-placement targets is newly observed.
There are 370 unvisited starts in 42 contiguous regions, with direct-call
entries unchanged at 222/229.

The cumulative workload is 215,611 frames and 2,839,172,519 dispatches.
There are no odd-PC, upper-alias or unexpected in-image dispatches.
The known runtime NOP at $180A remains distinct from the retail opcode.
Instruction-start coverage is not branch coverage or a percentage of source
meaning recovered.

All 19 captures have an independent replay using fresh parent snapshots,
exact non-host trace fields, per-address profiles, physical logs, normalized
full snapshots, Chip RAM and framebuffer comparisons. Verification executions
are not extra gameplay captures. See
[the comparison record](../runtime/placement/replay-verification.json) and
[replay instructions](../runtime/placement/README.md).

The narrow-placement path, exact all-three tie, R29 bottom-row qualification
and seven unresolved data-field meanings remain open. The next planned R26
group is the separately scoped special-contact/point-saturation investigation;
this round does not begin it.

