# Bonus investigation replay for R23

This directory replays the R23 bomb-bonus investigations with the unchanged
native vAmiga runner from [`../coverage`](../coverage/README.md). It adds
joystick schedules and a replay/validation entry point. The emulator patch,
instruction-coverage hook, logical watches, and physical Chip RAM observer
remain the R21 versions.

Every run restores the same bundled
[`bomb-entry.vasnap`](../checkpoints/bomb-entry.vasnap), then sends ordinary
joystick actions through the emulator's device interfaces. No run in this
campaign inserts a synthetic program or edits the game's memory, CPU
registers, or instructions. The checkpoint retains the supplied disk's
previously established three-NOP variant at `$180A..$180F`.

The [retained plan](../bonus-evidence/plan.json) defines the complete ordered
set of captures. Its order is used to accumulate coverage across independent
experiments. There are no chained checkpoints: each scenario starts at the
same point before bomb-bonus initialization, frame 13,918 and PC `$C5AC`.

## Plan, validate, or replay

Run these commands from the project root:

```sh
python3 runtime/bonus/replay.py --output replay-r23 --plan-only
python3 runtime/bonus/replay.py --validate-only
python3 runtime/bonus/replay.py --output replay-r23
```

`--plan-only` reads the canonical plan, checks the bundled checkpoint and
input files, cross-checks retained invocation metadata, and prints the exact
commands. It requires no compiled runner and creates no files or directories.

`--validate-only` validates the retained raw captures. It does not start the
emulator, rewrite the evidence, or regenerate reports. To validate a previous
replay, select its output directory:

```sh
python3 runtime/bonus/replay.py --validate-only --output replay-r23
```

An actual replay requires a **new** output directory. Existing directories,
including empty ones, are refused. The script writes the selected plan and
each run's command and invocation metadata, records its console output, and
checks the completed capture before starting the next run. If execution or
validation fails, it stops and leaves the files available for inspection.

The default native executable is `runtime/coverage/build/ikplus-trace`. Use a
different location with:

```sh
python3 runtime/bonus/replay.py --runner /absolute/path/to/ikplus-trace --output replay-r23
```

Select individual investigations with `--only`:

```sh
python3 runtime/bonus/replay.py --output replay-opposite --only opposite-turn-left95 opposite-positive-commit --plan-only
python3 runtime/bonus/replay.py --output replay-edge --only survival-edge-right
python3 runtime/bonus/replay.py --validate-only --only contact-right-first-hit contact-edge-shuttle
```

Names are read from the plan rather than a fixed list in Python. Selection
preserves the plan's canonical order and removes duplicate requests. An
unknown name is rejected. `--plan PATH` selects a different plan; otherwise
validation uses the selected evidence directory's `plan.json`, and planning
or replay uses the bundled R23 plan.

## Build the unchanged native runner

The tested build uses Linux x86-64, GCC 13.3, C++20, CMake, and native zlib.
The vAmigaWeb core is pinned to commit
`42bdfa2f70c0f1a34d6bad74a378c021cf04e42a`, core version 4.3.6. Starting from
the project root and a fresh vendor checkout:

```sh
cd runtime/coverage
git clone https://github.com/vAmigaWeb/vAmigaWeb.git vendor/vAmigaWeb
git -C vendor/vAmigaWeb checkout 42bdfa2f70c0f1a34d6bad74a378c021cf04e42a
git -C vendor/vAmigaWeb apply --check "$PWD/vAmiga-core.patch"
git -C vendor/vAmigaWeb apply "$PWD/vAmiga-core.patch"
cmake -S . -B build -DVAMIGA_SOURCE_DIR="$PWD/vendor/vAmigaWeb" -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=g++
cmake --build build --parallel 4
cd ../..
```

An existing checkout with that exact patch can be selected through
`VAMIGA_SOURCE_DIR`. A native macOS build has not been verified. The
[coverage runner documentation](../coverage/README.md) explains the native
build, the complete patch, and the observation hooks. No additional R23 core
patch is required.

## Inputs and stopping conditions

All scenarios use `--sample-every 25`, `--coverage`, and `--physical-watch`.
Ordinary logical watches and dispatch logging remain enabled by the existing
driver's defaults. The scripts contain joystick events for physical ports 1
and 2; no keyboard events are scheduled by this campaign.

| Scenarios | Requested maximum | Breakpoints | Behavior at a breakpoint |
| --- | ---: | --- | --- |
| `opposite-turn-lowkick`, `opposite-turn-left95` | 2,000 frames | `$C8DC`, `$D210` | Record the pre-dispatch state and resume |
| `opposite-positive-commit` | 2,000 frames | `$D21A` | Stop before this instruction |
| Six `survival-*` scenarios | 6,000 frames | `$C6C8`, `$C766` | Stop before the first reached target |
| `contact-right-first-hit` | 6,000 frames | `$CEBE` | Stop before the first reached target |
| `contact-edge-shuttle` and six `contact-shuttle-*` scenarios | 6,000 frames | `$C6C8`, `$C766` | Stop before the first reached target |

The six survival schedules are `survival-edge-right`, `survival-edge-left`,
`survival-right-up`, `survival-right-down`, `survival-right-upfire`, and
`survival-right-pulses`. The contact sweep uses traversal periods 180, 220,
260, 340, 380, and 420 frames; `contact-edge-shuttle` supplies the separate
300-frame schedule. The exact action times and directions remain in the
[`inputs`](inputs) files and the plan maps each scenario to its input file.

A terminal run's 6,000-frame value is a maximum. The replay does not replace
it with the original capture's observed stopping time. The runner stops when
it reaches a requested PC, before dispatching the instruction at that PC.
Only the two resuming opposite-facing probes must run to their full frame
limit. The plan declares the expected finish reason for every scenario.

Snapshot restoration resets the external joystick positions. The explicit
frame-zero actions in the scripts reestablish the intended device inputs.
Multiple actions due in the same frame are applied as a batch; the log records
the resulting state after the batch for each event in that batch.

## Validation, including pending inputs

After a newly executed run, and for every run selected by `--validate-only`,
the replay entry point checks:

- Complete ordinary and physical JSONL streams and matching summaries.
- A completed, non-fixture coverage document with valid address ordering,
  counters, frame interval, and dispatch partition.
- Complete physical records with no reported loss or I/O failure and the
  established eight-address target mapping.
- The core version, checkpoint state, input-script hash, frame limit, sample
  interval, observation configuration, and configured breakpoint addresses.
- State samples at the declared 25-frame intervals, consistent frame numbers,
  no unexpected stop, and the declared terminal or frame-limit condition.
- Every delivered joystick event against the exact scheduled prefix: requested
  frame, actual frame, port, action, event ID, and post-batch device state.
- Pre-dispatch breakpoint semantics and a nonempty final snapshot and
  framebuffer.

**Future scheduled input is allowed to remain pending when a terminal
breakpoint ends the run.** The number of scheduled events in the start record
therefore need not equal the number applied in the summary. For example, a
long repeated-kick schedule can have many unused events after a bonus ends.
This is not treated as lost input. Missing earlier events, changed events,
partial same-frame batches, duplicates, and prematurely delivered events are
rejected.

The driver schedules inputs at the top of each emulation loop. A terminal
breakpoint can occur before or after delivery of the batch at its final frame.
The validator requires every event before that frame, and permits either the
whole final-frame batch or none of it. A frame-limit finish exits before the
batch at the limit. This boundary rule follows the runner's loop rather than
assuming that every event at an integer stopping frame was necessarily sent.

The raw start record stores a breakpoint count, but not the complete set of
configured addresses. Each retained `invocation.json` supplies that missing
configuration, its original input path, and the bundled checkpoint/input
hashes. The replay cross-checks those fields against the canonical plan and
the available files. New replays write their own invocation metadata and
record the actual executable's hash; a rebuilt binary is not required to have
the original capture binary's compiler-dependent hash.

## Generated reports and limits

After all selected runs complete and pass validation, the script writes two
reports into the new output directory:

| Report | Meaning |
| --- | --- |
| `bonus-coverage.json` | The selected captures' instruction-address union added to all 26 retained R21/R22 gameplay captures |
| `bonus-physical.json` | Physical Chip RAM observations in the newly executed captures |

A subset receives the same raw validation and reports, with its selected run
order saved in `plan.json`. These two generic reports do not replace the
retained, scenario-specific reverse-engineering reports in `docs`.

Coverage records instruction dispatches, not every operand or successful
completion. A breakpoint observes a pending instruction. The physical
watcher covers its eight established addresses, not the complete game state.
All scheduled experiments remain separate branches from the shared checkpoint.

The retained captures were executed individually with the native runner.
The new orchestration entry point has been checked with `--plan-only` and
`--validate-only` against those captures. A second complete campaign through
this orchestration script is not claimed.
