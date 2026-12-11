# Targeted native replay for R22

This directory replays the nine R22 investigations using the existing native
vAmiga runner in [`../coverage`](../coverage/README.md). The driver, coverage
hook, physical watcher and emulator patch are unchanged. R22 adds input
schedules, checkpoint selection, a replay entry point and analysis of the new
captures.

Every scenario restores an existing gameplay checkpoint and delivers keyboard
or joystick actions through the emulator's device interfaces. None installs a
synthetic program or edits game RAM, CPU registers or instruction bytes.
The supplied checkpoints retain the uploaded disk's established startup
variant: three NOPs at `$180A..$180F` replace the reference image's disk-check
call. Replaying these scenarios does not restore that reference call.

The retained evidence is in [`../targeted-evidence`](../targeted-evidence), and
its [`plan.json`](../targeted-evidence/plan.json) defines the canonical run
order. That order measures accumulated coverage across separate branches; it
does not describe a single continuous game. Only `browser-entry` and
`browser-manual` form a new checkpoint chain.

## Build the unchanged native runner

The demonstrated native environment is Linux x86-64, GCC 13.3, C++20, CMake and
zlib. The core is vAmiga 4.3.6 from
[vAmigaWeb](https://github.com/vAmigaWeb/vAmigaWeb), pinned to commit
`42bdfa2f70c0f1a34d6bad74a378c021cf04e42a`. Use the complete patch already
supplied under `runtime/coverage`; no second patch is required for R22.

From the project root, with a fresh vendor checkout:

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

An existing checkout with this exact patch can be selected through
`VAMIGA_SOURCE_DIR`. A native macOS build has not been verified; the documented
build selects GCC because the fork's Clang branch includes Emscripten-specific
flags. See the [coverage runner documentation](../coverage/README.md) for
instrumentation and build details.

## Plan or replay the nine scenarios

Run these commands from the project root:

```sh
python3 runtime/targeted/replay.py --output replay-r22 --plan-only
python3 runtime/targeted/replay.py --output replay-r22
```

The default executable is `runtime/coverage/build/ikplus-trace`. To use the
same build elsewhere:

```sh
python3 runtime/targeted/replay.py --runner /absolute/path/to/ikplus-trace --output replay-r22
```

`--plan-only` reads the retained run headers and summaries, checks the bundled
input files and independent starting checkpoints, and prints the selected
commands and dependencies. It does not require a built runner, create an
output directory or run emulation. A dependent checkpoint is marked as a future
output rather than required to exist before its predecessor runs.

An actual replay requires a new output directory and refuses any existing path,
including an empty directory. It writes `plan.json`, then the exact command and
console log for each run. If a process or validation fails, it stops and leaves
that evidence available for inspection. Use another new directory for a retry.

To replay selected investigations:

```sh
python3 runtime/targeted/replay.py --output replay-fighters --only fighter-hold-walk bomb-kick-pulses
python3 runtime/targeted/replay.py --output replay-browser --only browser-manual --plan-only
python3 runtime/targeted/replay.py --output replay-browser --only browser-manual
```

Selecting `browser-manual` always includes `browser-entry` first. The manual
run uses **the newly produced** `browser-entry/final.vasnap` in the chosen
output directory. It does not substitute the retained R22 browser snapshot.
Selection is reordered into the canonical campaign order and duplicate names
are removed.

## Checkpoints, inputs and stopping conditions

All runs use `--physical-watch`, `--coverage` and `--sample-every 25`. Ordinary
logical watches remain enabled by the existing driver's default. The three
auxiliary/help runs additionally use `--break-at 0x6960 --resume-breakpoints`.
Those stops record the pending instruction and resume the same run.

| Scenario | Starting state | Frame limit | Input and stopping condition |
|---|---|---:|---|
| `title-start` | `checkpoints/ikplus-unpacked-entry.vAmiga` | 1,400 | Scheduled F1 from `title-start.keys` |
| `auxiliary-arch` | `checkpoints/human-fight.vasnap` | 650 | ARCH; record and resume the `$6960` breakpoint |
| `two-player-help` | `checkpoints/human-fight.vasnap` | 900 | F2, then Help; record and resume `$6960` |
| `auxiliary-warning-reset` | `checkpoints/human-fight.vasnap` | 1,800 | FUCK twice (raw keys `$23, $16, $33, $27`); record and resume `$6960` |
| `fighter-hold-walk` | `checkpoints/human-fight.vasnap` | 1,500 | Hold, release and walk through physical port 2 |
| `bomb-kick-pulses` | `checkpoints/bomb-entry.vasnap` | 2,000 | The retained two-port movement and kick pulse schedule |
| `browser-entry` | `checkpoints/startup-3000.vasnap` | 6,000 maximum | No input; stop before the instruction at `$A3B4` |
| `browser-manual` | New `browser-entry/final.vasnap` | 1,450 | Three scheduled Down/Up/Down arrow-key holds |
| `initials-timeout` | `coverage-evidence/score-qualify/final.vasnap` | 3,200 | Clear controls, hold Right briefly, release and wait |

Checkpoint paths in this table are relative to `runtime`. Input files are
under this directory's [`inputs`](inputs), with the scenario name as their
filename. `browser-entry` has no input file. The exact raw keys, nominal hold
durations, phases and joystick actions are preserved in those schedules.

The frame limits and input counts are read from each retained capture's start
record, cross-checked with its summary, and combined with the canonical
checkpoint map. The recorded browser-entry run reached `$A3B4` after 1,927
frames, so the original nine captures comprise 14,827 emulated frames in total.
That total is a sum of workloads across branches. Browser entry has a 6,000
frame maximum, not a hard-coded 1,927-frame stopping time.

The initials scenario starts from the retained R21 qualification checkpoint.
It does not rerun the R21 score campaign. Device restoration resets external
joystick positions, so the supplied controller scripts keep their explicit
elapsed-frame-zero actions.

## Validation and reports

After every native process exits, the script uses the retained coverage and
physical analyzers to validate the raw capture. It also checks the requested
configuration and requires:

- Complete ordinary and physical JSONL streams with matching summary records.
- A completed, non-fixture coverage document with valid ordered addresses,
  counts, frame interval and dispatch-counter partition.
- Physical records with no reported loss or I/O failure, complete sequences,
  correct target mappings and matching counters.
- Ordinary watches, dispatch logging and coverage enabled throughout the
  declared run configuration; state samples at each 25-frame interval.
- The declared keyboard and joystick delivery counts, with unique records for
  every scheduled input; no unexpected stops.
- The expected breakpoint address and pre-dispatch semantics where applicable.
  Browser entry must stop at `$A3B4`; other runs must reach their frame limits.
- A nonempty final snapshot and framebuffer from every newly executed run.

The browser predecessor must pass these checks before its snapshot is used.
After all nine runs succeed, the script executes four analysis commands and
writes these reports into the new output directory:

| Report | Analysis |
|---|---|
| `targeted-coverage.json` | New address coverage compared with all 17 retained R21 gameplay runs |
| `targeted-runtime.json` | Detailed targeted runtime contracts and terminal state |
| `fighter-bomb-probes.json` | Fighter hold/walk and bomb-kick evidence |
| `targeted-physical.json` | Physical Chip RAM accesses across the nine new captures |

A subset gets the same per-capture validation, but the full campaign reports
are skipped. To produce all reports, run all nine scenarios into a new output
directory.

These validators retain the underlying measurement limits: dispatch coverage
means an instruction began executing; it does not establish every branch
outcome, operand, argument or call edge. A breakpoint records an instruction
before dispatch. The physical watcher covers its established eight addresses,
not all gameplay fields.

## Inspect the retained evidence without replaying

From the project root:

```sh
python3 tools/analyze-targeted-coverage.py --check
python3 tools/analyze-targeted-runtime.py --check
python3 tools/analyze-fighter-bomb-probes.py --check
python3 tools/analyze-physical-runtime.py --evidence-dir runtime/targeted-evidence --output docs/targeted-physical.json --check
```

The capture source profile, checkpoint/input mapping and source verification
are recorded alongside this replay entry point in `provenance.json` and
`source-verification.txt`. The underlying native files remain the R21 coverage
runner with atomic physical-log publication.

The nine original runs were executed individually. For this replay entry point,
the plan, dependency selection and validation against the retained raw captures
were checked without running another emulator campaign. A complete end-to-end
execution through this new orchestration script has not been claimed.
