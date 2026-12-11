# Instruction-execution coverage for R21

This directory contains the native runner, complete emulator patch and replay
script used to count the instructions IK+ actually starts executing. It extends
the physical Chip RAM observation in [the R20 runner](../physical/README.md).
The original R19 and R20 runners and their evidence are retained separately.

Normal scenarios restore a supplied checkpoint and deliver keyboard or joystick
input through vAmiga's device interfaces. They do not patch game RAM, registers
or code. The separate `dispatch-probe` scenario deliberately installs a small
synthetic test and is excluded from every gameplay coverage total.

The results are described in
[instruction-coverage.md](../../docs/instruction-coverage.md). Machine-readable
evidence is in `../coverage-evidence`; the four analysis reports are in `../../docs`.

## Build the native runner

The tested environment is Linux x86-64, GCC 13.3, C++20, CMake and native zlib.
The official [vAmigaWeb repository](https://github.com/vAmigaWeb/vAmigaWeb) is
pinned to commit `42bdfa2f70c0f1a34d6bad74a378c021cf04e42a`, core version 4.3.6.
Run these commands from this directory, using a fresh checkout:

```sh
git clone https://github.com/vAmigaWeb/vAmigaWeb.git vendor/vAmigaWeb
git -C vendor/vAmigaWeb checkout 42bdfa2f70c0f1a34d6bad74a378c021cf04e42a
git -C vendor/vAmigaWeb apply --check "$PWD/vAmiga-core.patch"
git -C vendor/vAmigaWeb apply "$PWD/vAmiga-core.patch"
cmake -S . -B build -DVAMIGA_SOURCE_DIR="$PWD/vendor/vAmigaWeb" -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=g++
cmake --build build --parallel 4
```

The patch includes all five affected core files:

| Core file | Change |
| --- | --- |
| `Components/Denise/PixelEngine.cpp` | Include `<cmath>` for the native build |
| `Components/Memory/Memory.cpp` | Observe actual CPU and Agnus Chip RAM transfers |
| `Components/Memory/ChipRamObserver.h` | Declare the physical observer interface |
| `Components/CPU/Moira/MoiraDebugger.cpp` | Count instruction dispatches in the bound CPU |
| `Components/CPU/Moira/InstructionCoverage.h` | Declare coverage counters and the readout interface |

The patch was applied to pristine copies from the pinned commit, and all five
resulting files were compared byte for byte with the working sources. Both new
headers are included; no extra emulator files need to be copied manually.

A native macOS build has not been tested. This web fork's Clang branch contains
Emscripten-specific flags, so the demonstrated native build explicitly selects
GCC. `VAMIGA_SOURCE_DIR` can instead select an existing checkout with this exact
patch applied.

## Replay the investigation

Run the complete campaign with:

```sh
python3 replay.py --runner ./build/ikplus-trace --output replay-r21
```

The script resolves every checkpoint and input script relative to the package.
Output directories must be new. After each process exits it checks complete
ordinary, physical and coverage records. It then runs the applicable analyzers
and the startup state comparison.

Use a subset for a focused investigation:

```sh
python3 replay.py --output replay-shield --only shield-graphic shield-graphic-centered
python3 replay.py --output replay-scores --only score-initials
python3 replay.py --output unused --only score-initials --plan-only
```

The score example automatically runs all four dependent segments in order.
`--plan-only` prints commands and dependencies without writing output or running
the emulator. Baseline and command scenarios are independent branches restored
from bundled checkpoints. Their order in a coverage report is an accumulation
order, not a claim that they form one continuous game.

### Checkpoints and inputs

The supplied R19 checkpoints are byte-identical to those used for these captures:

| Bundled checkpoint | Purpose |
| --- | --- |
| `../checkpoints/ikplus-unpacked-entry.vAmiga` | Start at `$0600`; startup control and isolated fixture |
| `../checkpoints/startup-3000.vasnap` | Attract and two-player baselines |
| `../checkpoints/human-fight.vasnap` | Command probes and first score segment |
| `../checkpoints/shield-entry.vasnap` | Both shield-artwork probes |

The four high-score segments use each newly produced `final.vasnap` as the next
segment's input. Snapshot restoration resets external joystick positions in
this core. The attack, release and initials scripts therefore apply explicit
device actions at elapsed frame zero. The baseline uses the retained
`../inputs/two-player-jump.keys`; new command and score scripts are in `inputs`.

The capture matrix is:

| Scenario | Starting checkpoint | Requested frames | Input or stopping condition |
| --- | --- | ---: | --- |
| `startup-control` | Unpacked entry | 3,000 | No input |
| `attract` | Startup 3,000 | 6,000 | No input |
| `two-player-baseline` | Startup 3,000 | 20,000 | F2, then Up on both ports |
| `options` | Human fight | 900 | Speed, volume, accents, gray, speaker, music and effects |
| `pause` | Human fight | 1,300 | Space, P, P, Space |
| `freeze` | Human fight | 550 | FREZ, then Q |
| `warm-title` | Human fight | 3,500 | TITL |
| `shield-graphic` | Shield entry | 500 | B twice; neutral joystick |
| `shield-graphic-centered` | Shield entry | 650 | B with right/left/right controller movement |
| `german-help` | Human fight | 650 | GERM, then Help |
| `english-help` | Human fight | 750 | GERM, UK, then Help |
| `filter` | Human fight | 650 | FILT twice |
| `fast-music` | Human fight | 450 | FAST, then Q |
| `score-attack-a` | Human fight | 3,000 | Up, left and fire on physical port 2 |
| `score-attack-b` | Previous score segment | 6,000 | Reapply the same held input |
| `score-qualify` | Previous score segment | 3,000 maximum | Release controls; stop before `$A6EA` |
| `score-initials` | Qualification breakpoint | 500 | Select and accept AEX through joystick input |

The recorded qualification segment reaches its breakpoint after 697 frames.
The complete campaign therefore contains 49,097 gameplay frames. The fixture
is separate and contributes no gameplay frames. Baselines and attack segments
sample state every 100 frames; command, qualification and initials segments
sample every 25 frames. The source scripts preserve exact event timing and
hold duration.

## What one coverage count means

The hook is in Moira's `Debugger::logInstruction`, after IRQ, trace-exception,
HALTED and STOP handling and immediately before the opcode handler. One count
means that the selected CPU started that opcode. An instruction that later
raises an exception still counts. Interrupt or exception entry does not itself
create an instruction record, and debugger memory reads and speculative
prefetches do not count as dispatches.

Coverage binds one exact Moira instance. Run-ahead clones and independent VMs
do not contribute. Starting coverage resets its host-side counters and captures
the CPU address mask. Install, stop and read it only while the selected CPU is
stopped; the address mask must remain fixed during the interval. The hook does
not alter emulated registers, RAM, execution flags or snapshot state, and
allocates no memory per instruction.

The fixed address interval is `$000600` through `$058DFF`, the unpacked image.
Every even address in that interval has a counter slot. The hook does not decide
which slots are code. The analyzer independently compares observed starts with
the 10,020 instruction locations decoded in the reconstruction. Data regions
are therefore not counted as unexecuted instructions.

`--coverage` keeps instruction logging enabled throughout the run. `--no-watch`
disables the eight logical CPU watchpoints but does not disable logging needed
by coverage. The recorded gameplay scenarios leave those logical watches
enabled and also use `--physical-watch`. The synthetic probe disables logical
watches because it validates the physical and dispatch instruments separately.

### Limits of the measurement

The report establishes address execution and the dispatched first opcode word.
It does not establish full instruction operands, every branch outcome, every
call edge, every possible argument, or complete behavior of a routine. A visited
call target means its entry instruction was dispatched at least once. A nearby
source label is a navigation aid, not a proven routine boundary.

The uploaded image differs from the assembly reference at `$180A..$180F`:
three NOPs replace `JSR CheckStartupDiskSignature`. The analyzer records this
known variant explicitly. A dispatch at `$180A` therefore does not establish
execution of the reference JSR or its disk-check callee. No further game-image
changes are introduced by the gameplay runner.

## Coverage output

Normal runs write `coverage.json` alongside `trace.jsonl`, `summary.json`,
`physical.jsonl`, `physical-summary.json`, `framebuffer.ppm` and `final.vasnap`.
The complete coverage document is published through a temporary-file rename
after emulation stops.

| Field | Meaning |
| --- | --- |
| `schema` | `ikplus-instruction-coverage-r21-v1` |
| `fixture` | Whether this is the isolated synthetic probe |
| `complete` | True only in a finished coverage document |
| `initial_frame`, `final_frame`, `frames_executed` | Observed interval in emulator frames |
| `image_begin`, `image_end` | Covered bus-PC range; upper bound is exclusive |
| `cpu_address_mask` | Address mask captured from the bound CPU |
| `total_dispatches` | Every observed instruction start in that CPU |
| `in_image_dispatches` | Dispatches at even masked PCs inside the image |
| `out_of_image_dispatches` | Dispatches at even masked PCs outside the image |
| `odd_pc_dispatches` | Dispatches at odd masked PCs, kept separate |
| `upper_alias_dispatches` | Starts whose raw PC differs from the masked bus PC |
| `unique_image_pcs` | Number of distinct in-image start addresses |
| `entries` | Address-sorted nonzero per-PC records |

Each entry contains `pc`, `count`, `upper_alias_dispatches`, `first_opcode`,
`last_opcode` and `opcode_varied`. The opcode words come from the dispatched
instruction register, not a later debugger read of memory. `opcode_varied`
remains true if any dispatch at that PC differed from the first word, even if
the final word returned to its original value. Operand changes beyond the
first word are outside this measurement.

The counter partition is:

```text
total_dispatches = in_image_dispatches + out_of_image_dispatches + odd_pc_dispatches
```

Per-address counts must sum to `in_image_dispatches`, and the entry count must
equal `unique_image_pcs`. Both the driver and analyzer check these invariants.

Physical access semantics remain those documented by the R20 runner. Complete
`physical.jsonl` ends with the exact `physical-summary.json` record; ordinary
`trace.jsonl` ends with the exact `summary.json` record for a gameplay run.
The current runner buffers and atomically publishes both JSONL streams before
teardown. Physical records are therefore available as a complete file when
the run finishes, rather than as an incremental live log.

## Isolated dispatch and memory probe

```sh
./build/ikplus-trace --snapshot ../checkpoints/ikplus-unpacked-entry.vAmiga --out probe --physical-probe --coverage
```

This deliberately changes test RAM, CPU registers, code and hardware state.
It starts six instructions at `$20000`, with first opcode `$1010` and last
opcode `$5210`; the coverage record must have `opcode_varied=true`. The fixture
also retains R20's 22 physical-observer operations and 21 target-overlapping
transfers. The ordinary trace must end with `fixture_complete`.

The process exits without saving a gameplay checkpoint. Its results validate
instrumentation paths and remain excluded from gameplay coverage, access
totals and claims about the original game's natural behavior.

## Capture provenance and state preservation

The first complete R21 captures used the retained R20 `physical_trace.h`, which
wrote physical JSONL incrementally. An incomplete German physical log exposed
a publication problem. The current header buffers the same records and
publishes the complete file atomically; it does not change the physical hook,
callback predicates, game execution or coverage counters. The incomplete
capture was discarded and rerun. No missing records were synthesized.

The bundled captures use two documented source profiles:

| Profile | Captures |
| --- | --- |
| R21 coverage with R20 incremental physical publication | `attract`, `two-player-baseline`, `options`, `pause`, `freeze`, `warm-title`, both shield probes, `english-help`, `filter`, `fast-music`, `dispatch-probe` |
| R21 coverage with atomic physical publication | `startup-control`, `german-help`, and all four score segments |

Both profiles use the same R21 coverage hook, driver, coverage writer and
synthetic fixture. Their physical header versions are both supplied: the older
one in `../physical/physical_trace.h`, the current one here. `provenance.json`
records exact source hashes, per-capture profile assignments, checkpoint and
input hashes, and the final executable's hash. The earlier executable is not
available for a trustworthy binary hash; its source profile is recorded instead.
A fresh build from this directory uses atomic publication for every replay.

The 3,000-frame startup run was compared with the retained R20 observed control.
Encoded and independently decoded snapshots match after normalizing only the
capture timestamp; framebuffer, configuration and non-performance summary
fields also match. The comparison is in
`../coverage-evidence/coverage-equivalence.json`. This checks preservation for
that interval; it is not a proof for every possible game state.

## Reanalyze the bundled evidence

From the project root:

```sh
python3 tools/analyze-instruction-coverage.py --check
python3 tools/analyze-physical-runtime.py --evidence-dir runtime/coverage-evidence --output docs/coverage-physical.json --check
python3 tools/analyze-coverage-scenarios.py --evidence runtime/coverage-evidence --output docs/coverage-scenarios.json
python3 tools/analyze-highscore-runtime.py --evidence runtime/coverage-evidence --output docs/highscore-runtime.json
```

The command analyzer checks accepted command bodies and relevant consumers,
not merely visits to comparisons. It preserves the original shield scenario as
partial: B toggled the option, but the alternate-artwork branch was not entered.
The corrected controller-crossing scenario visits that consumer. The high-score
analyzer additionally decodes the four captured snapshots to verify scores,
the insertion row, accepted initials, parallel score-table arrays and the
pre-dispatch qualification breakpoint.
