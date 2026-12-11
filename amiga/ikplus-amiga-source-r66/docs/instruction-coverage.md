# Instruction coverage and targeted game input (R21)

This is the retained R21 campaign report. The [R22 follow-up](targeted-runtime.md)
adds 160 observed instruction starts. The residual-delay entry below is
corrected using the R22 [disk-path audit](retail-disk-path.md); R21's measured
counts remain unchanged.

R21 adds instruction-execution coverage to the local native vAmiga runner,
then uses the uncovered addresses to choose useful gameplay experiments.
The resulting 17 gameplay captures reach **9,352 of 10,020 decoded instruction
start addresses**, including **222 of 229 direct-call target entries**.
Targeted input adds **694 addresses and 11 call entries** beyond the three
baseline replays. Normal play now exercises high-score qualification, stable
table insertion, the border animation, joystick letter selection and saving
three accepted initials.

The source remains a byte-exact reconstruction of the 362,496-byte reference.
This stage adds comments and measured evidence; it adds no runtime-address
names, CPU ranges, constants or executable changes. All seven unresolved
data fields retain their existing automatic labels.

## What the numbers measure

| Recorded set | Emulated frames | Visited listing starts | Address coverage | Visited direct-call entries |
| --- | ---: | ---: | ---: | ---: |
| Three baseline replays | 29,000 | 8,658 / 10,020 | 86.41% | 211 / 229 |
| Baselines plus ten command/shield probes | 38,900 | 9,004 / 10,020 | 89.86% | 216 / 229 |
| All gameplay, including four high-score segments | **49,097** | **9,352 / 10,020** | **93.33%** | **222 / 229** |

These are unions of instruction **start addresses**. Counts are not additive
between runs because the same code executes repeatedly. The frame total sums
recorded intervals, including different replays of the same checkpoint; it
is not one continuous play session. Earlier R19/R20 captures remain included
in the project but did not collect this instruction coverage and are not
silently added to these totals.

The observer records **645,591,469 instruction dispatches** across the 17
gameplay captures. Every recorded PC is inside the unpacked image. Every
visited image address is either a known decoded instruction start or one of
the two extra NOP starts in the uploaded disk variant. No unexpected start,
odd PC, upper-address PC alias, or other changed/mixed first opcode was
observed in these captures.

### The uploaded disk differs at one retail call

The reference has `JSR CheckStartupDiskSignature` at `$180A`, encoded as
`4E B9 00 02 47 5C`. The supplied disk's unpacked image has three NOPs there:
`4E 71 4E 71 4E 71`. The NOP at `$180A` counts as a visited **listing address**,
but it does not execute the reference JSR. The NOPs at `$180C` and `$180E`
are separately classified variant-only instruction starts.

Consequently **9,351** of the 9,352 visited listing starts have the reference
first opcode word throughout their recorded dispatches. The reconstruction
continues to assemble the retail JSR. The observation does not justify
changing the source to the supplied disk's variant.

The coverage percentage is not a reconstruction-completion percentage.
Reassembling identical bytes, naming a routine, understanding its data, and
executing each of its branches are different claims. A visited entry can
still contain unvisited branches. A first-opcode match does not check every
extension word or prove that the instruction completed without an exception.

## How coverage is collected

The native runner uses vAmigaWeb core 4.3.6, pinned to commit
`42bdfa2f70c0f1a34d6bad74a378c021cf04e42a`. A small hook in Moira's instruction
logger records the dispatch PC and the instruction word actually taken from
the prefetch queue. The hook runs after the CPU's interrupt, STOP and trace
handling gates, immediately before the selected instruction handler.

Each even address in `$000600..$058DFF` has a fixed counter plus its first
and last observed opcode words and a variation flag. There is no per-dispatch
allocation or trace-file write. The observer binds to the selected CPU object,
so helper or clone CPUs are excluded. It captures the CPU's address mask when
observation starts. Counts outside the image, odd addresses and upper-address
aliases have explicit fields rather than disappearing from the totals.

The driver writes `coverage.json` after execution stops and checks that the
entry counts, unique-address count and overall counter partition agree. An
independent Python analyzer joins the results to the checked source index,
all 98 contiguous decoded CPU spans, the 229 direct-call targets, and the
computed-transfer manifest. Instruction history remains enabled whenever
coverage is requested, even if ordinary watchpoint stops are disabled.

The isolated dispatch fixture deliberately executes six instructions at the
same test address. It confirms six recorded dispatches, a changed opcode
word, and exclusion of fixture results from the gameplay union. The existing
physical-memory fixture checks CPU and Agnus transfers separately. Synthetic
fixtures intentionally alter their test machine state; the 17 gameplay
captures use normal game inputs and checkpoint restoration.

### Matched machine-state control

The 3,000-frame startup run was repeated with physical observation and
instruction coverage enabled. Its final state was compared independently to
the retained R20 physical-observer control. The encoded snapshot and decoded
state match after normalizing only the eight-byte capture timestamp. The
framebuffer matches exactly; configuration and deterministic summary fields
also agree. This establishes equivalence for that replay, alongside the
observer's read-only design. It is not a claim that every possible emulator
state has been exhaustively compared.

See [the comparison result](../runtime/coverage-evidence/coverage-equivalence.json)
and [the independent decoder](../tools/compare-runtime-state.py).

## Targeted keyboard and shield probes

The first three runs cover startup, title/attract behavior and a 20,000-frame
two-player session. The following probes start from the already recorded
human-fight or shield-entry checkpoints. Keyboard events include explicit
press/release timing; joystick events use the emulator's normal controller
interfaces.

| Probe | Frames | Evidence from executed command bodies or consumers |
| --- | ---: | --- |
| Options | 900 | All five F6–F10 speed stores; volume decrease/increase; accent, gray, speaker, music and effects changes |
| Pause | 1,300 | Space enters pause; P toggles twice; the enabled sound-service call runs 140 times; Space resumes and restores fighters |
| Freeze | 550 | FREZ saves and replaces the interrupted PC; Q clears freeze and restores it; the parking NOP and branch each dispatch 1,525,389 times |
| Warm title | 3,500 | TITL enters supervisor startup and the common reset; cold high-score initialization is skipped; sampled mode bytes are `1 → 8 → 0 → 1` |
| Shield option, initial probe | 500 | B toggles the option twice, but the alternate-artwork load is never executed |
| Shield option, corrected probe | 650 | B plus right/left/right controller motion reaches the center-view test and alternate-artwork load twice |
| German help | 650 | GERM sets the language state; Help accepts the message; the German text pointer is selected 45 times |
| English help | 750 | GERM followed by UK clears the language state; Help reaches the English text pointer 45 times |
| Audio filter | 650 | FILT twice reaches both state stores and both corresponding CIA operations |
| Extra music servicing | 450 | FAST reaches each of the three extra service calls ten times, totaling 30 additional service calls |

The shield correction is a useful example of the purpose of coverage. A
keyboard comparison or an option store alone does not show that the intended
rendering path ran. The initial probe is retained as **partial**, and the
corrected probe explicitly checks the consumer at `$B9DA`.

Similarly, the FAST result counts service calls, not notes or a persistent
tempo setting. Prefix keys can have their own ordinary key effects; those
effects are not automatically attributed to the completed word command.

The [scenario analyzer](../tools/analyze-coverage-scenarios.py) checks delivered
events, complete traces, source-matching opcodes, relevant sampled modes and
the actual accepted bodies. Its [report](coverage-scenarios.json) records nine
accepted probes and the retained partial shield probe.

## Normal-play high-score entry

The final four captures form one dependent replay chain. Each continuation
loads the preceding capture's exact snapshot. They use ordinary joystick
input; there is no score patch, forced game-mode change or debugger jump into
the high-score routine.

| Segment | Frames executed | Input and observed result |
| --- | ---: | --- |
| `score-attack-a` | 3,000 | Hold up-left and fire on controller port 2; fighter zero's final score is 2,000 |
| `score-attack-b` | 6,000 | Continue from that snapshot with the same input; final score is 8,900, during round 4 |
| `score-qualify` | 697 | Release the controls; normal loss/qualification processing reaches `$A6EA` and stops before its first instruction dispatches |
| `score-initials` | 500 | Release, select letters with right/left, and accept three fire edges; AEX is saved in the table |

Holding fire also interacts with normal restart handling. The 2,000 and 8,900
values are verified checkpoint totals; the report does not assume that every
point came from one move or that scores accumulate across session resets.
Attack selection depends on facing and fighter state, and the game's normal
time awards also affect totals.

### What is displayed and what is stored

Fighter zero's three packed-BCD score bytes at `$7D6..$7D8` become
`$00,$89,$00`, representing 8,900 points. The high-score table stores scores
in hundreds, using two parallel bytes per row; the candidate therefore has
high/low bytes `$00,$89`.

The table has **six parallel arrays of 51 bytes**: high score byte, low score
byte, candidate marker, and three initial glyphs. Fifty rows are displayed;
the extra row is insertion workspace. The independent snapshot check compares
all 51 rows and all six fields to the expected stable insertion, rather than
only checking the chosen row.

The new candidate settles at **zero-based row 12**, immediately after the
existing 8,900-point row 11. The existing row's initials are preserved. This
matches the strict swap condition in the source: equal scores do not swap.
The qualification run executes the row-swap entry 38 times, moving the
candidate from workspace row 50 to row 12. Each of the two field-swap store
sites executes 228 times: six fields for each of those 38 swaps.

The initials buffer at `$936..$938` ends as `$11,$15,$28`. These are small-font
glyph indices for **AEX**, not ASCII bytes. The same three values appear at
row 12 of the arrays based at `$A27`, `$A5A` and `$A8D`. Between the qualification
and final snapshots, only those three candidate initials fields change in
the table. The border-enable word at `$946` is `$0001`.

The input routine accepts three fire edges. Its decrement and increment
bodies each execute four times, and each final array store executes once.
Both border traversal callbacks and the indirect callback dispatch are
observed. This establishes the real UI path as well as the stored outcome.

A breakpoint arrival is recorded separately from execution: the qualification
capture has **zero** dispatches at `$A6EA`, while the following initials
capture has **one**. The final checkpoint has no remaining human flags after
the losing player's high-score processing; it is not expected to retain the
earlier `[1,0,0]` human state.

The [high-score analyzer](../tools/analyze-highscore-runtime.py) decodes the
four snapshots independently, checks complete ordinary/coverage/physical
captures, validates delivered input and verifies the continuation chain.
Its [measured report](highscore-runtime.json) contains the exact values,
source opcodes and dispatch counts. The [raw final framebuffer](highscore-runtime.png)
is included as an unscaled emulator raster; numeric assertions come from
the decoded state rather than reading pixels.

## What remains unvisited

There are **668 unvisited decoded instruction starts**. Seven are direct-call
target entries; many others are internal branches inside routines whose
entries have already been observed.

| Unvisited direct-call entry | Address | Current explanation and limit |
| --- | --- | --- |
| `ResidualCopyMaskToFourPlanes` | `$978A` | Existing mask-display wrappers call it, but static analysis has established no normal gameplay entry to those residual wrappers |
| `HalveBonusVelocityX` | `$BF20` | The sole direct caller requires bonus-object flag bit `$04`; the audited normal spawn/contact/retirement paths do not produce that bit |
| `ResidualDrawHudHex16` | `$C552` | The residual hexadecimal writer block has internal wrapper calls but no established external normal trigger |
| `ResidualDrawHudHex8` | `$C56C` | Same residual writer block; no active debug-mode claim follows from its presence |
| `CheckStartupDiskSignature` | `$2475C` | The uploaded image replaces its retail startup call with three NOPs |
| `FinishStartupDriveSelection` | `$24878` | Called from the skipped disk-check path |
| `ResidualStartupDriveDelay` | `$248C0` | R22 correction: its three callers belong to the separate residual island at `$24890`; the live drive-finishing routine returns at `$2488E` |

The horizontal damping helper's arithmetic is understood. Its lack of
dispatch is a reachability question. Reviewed bonus lifecycles write flags
`$01`, `$13` or `$31`, modify `$10/$20`, or retire a slot to zero. None of
those reviewed writers creates `$04`. This supports dormant shared-physics
support in those paths; it is not a formal proof excluding every possible
computed write or corrupted state. The source audit is included in
[highscore-runtime.json](highscore-runtime.json).

All seven computed JSR/JMP instruction sites also execute in the recorded
union. The manifest reports candidate-entry visits separately, because a
visited candidate does not by itself prove an edge from a specific computed
transfer. Four listed music-command candidates remain unvisited:
`MusicCommandReturn`, `MusicCommandClearPeriodSlide`, `MusicCommandClearCiaBit1`
and `MusicCommandSetCiaBit1`. These are distinct from the direct-call-entry
list above.

The full [coverage manifest](instruction-coverage.json) preserves every
unvisited contiguous instruction run, per-span coverage, per-address counts,
entry observations and incremental gains. The nearest label is a navigation
anchor, not an inferred routine boundary.

## The seven unresolved data fields

These are a separate set from the seven unvisited call entries. They occupy
eight bytes: the word at `$62C`, the bytes at `$8DA` and `$903`, and four bytes
at `$1885A..$1885D`.

Physical observation remained active throughout all 17 gameplay captures.
It recorded **176 target transfers**: 116 known initialization writes and
60 read-before-write transfers from memory `CLR` instructions. There were
no target Agnus/DMA accesses, no generic random-memory reads of these fields
in this particular set, and no unclassified CPU transfers. The separate
physical fixture has 21 target transfers and is excluded from these counts.

The retained R20 long-session evidence still contains the earlier generic
random-memory reads. R21 neither replaces that evidence nor turns a quiet
new run into proof that a field is unused. A bus read performed as part of
clearing memory is not evidence that the game's logic consumes the old value.

The new pause, freeze, options, alternate-shield and high-score paths therefore
reduce a specific uncertainty—whether those paths reveal a dedicated consumer—
without establishing any new field meaning. The fields remain unnamed.
The [R21 physical report](coverage-physical.json) checks every recorded transfer
against the retained instruction/operand contracts.

## Reproduction and source preservation

The complete [coverage runner package](../runtime/coverage/README.md) contains
the pinned core patch, C++ driver and observer headers, CMake build, inputs,
replay script and source provenance. It uses bundled checkpoints already
produced through ordinary startup/gameplay. The score segments depend on the
newly produced preceding snapshots, making the qualification and entry chain
explicit.

Earlier complete R21 captures used the retained R20 physical logger's
incremental file publication. Startup, German-help and the four final score
segments were recorded with an atomic-publication version of that logger.
Only publication changed; the physical callback and coverage implementation
did not. Both source profiles are identified in the provenance. Incomplete
captures are rejected and are not part of the delivered evidence.

Run the independent reports from the project root:

```bash
python3 tools/analyze-instruction-coverage.py --check
python3 tools/analyze-coverage-scenarios.py --check
python3 tools/analyze-highscore-runtime.py --check
python3 tools/analyze-physical-runtime.py --evidence-dir runtime/coverage-evidence --output docs/coverage-physical.json --check
```

The normal `tools/regenerate.py` pipeline includes these checks alongside all
retained R19/R20 checks and the independent vasm reassembly. The binary must
remain 362,496 bytes with SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.
The 2,643 maintained runtime-address names, 39 local constants, ten selected
Amiga include constants, 10,020 decoded instructions and 229 direct-call
targets are unchanged.
