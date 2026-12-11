# R25 shield completion: replay and checks

This directory contains the frozen ordinary-joystick schedule, capture recipe,
replay validator, toolchain provenance, and separate search planner. The six
canonical continuous replays are in `../ball-completion-evidence/`. Every one
starts from the original `../checkpoints/shield-entry.vasnap`, not a planner
checkpoint, and runs the game's own code and collision logic without game RAM,
register or PC edits.

See [the investigation](../../docs/ball-completion-investigation.md) for the
measured completion and score results. All commands below are run from the
project root.

## Validate retained evidence without an emulator

```sh
python3 runtime/ball-completion/replay.py --validate-only
python3 tools/analyze-ball-completion-runtime.py --check
python3 tools/analyze-ball-completion-coverage.py --check
python3 tools/compare-ball-planner-chipram.py --check
python3 tools/analyze-physical-runtime.py --evidence-dir runtime/ball-completion-evidence --output docs/ball-completion-physical.json --check
python3 tests/test-ball-completion-replay.py --fixture tests/fixtures/ball-replay
python3 tests/test-ball-completion-runtime.py
```

The wrapper validates the planned checkpoint and delivered input prefix,
ordered frame/stop records, counts, and capture completeness. The separate
semantic audit decodes the actual final snapshots, source operands and data
tables, dispatch counts, score bytes, and before/after effects. Mutation tests
exercise rejection paths on temporary copies; they are not gameplay evidence.
The delivered test run passes 49 replay-validation tests and 60 semantic tests,
109 in total; `test-results.txt` records that run. The bundled replay fixture
allows those tests to run offline.

## Run a new independent replay

Build the native observer using [the coverage runner instructions](../coverage/README.md).
Use the pinned vAmigaWeb commit `42bdfa2f70c0f1a34d6bad74a378c021cf04e42a`
and the existing unchanged core patch. `toolchain.json` records the exact Linux
compiler and source identities used here; a native macOS build is not claimed.

First inspect the commands without running the emulator or writing output:

```sh
python3 runtime/ball-completion/replay.py --runner /absolute/path/to/ikplus-trace --output runtime/ball-replay-local --plan-only
```

Then execute all six separate runs into a new directory:

```sh
python3 runtime/ball-completion/replay.py --runner /absolute/path/to/ikplus-trace --output runtime/ball-replay-local
python3 runtime/ball-completion/replay.py --output runtime/ball-replay-local --validate-only
```

The output directory must not already exist. Use `--only success-ready` to
replay just the success-gate capture. `--plan` can select an explicitly supplied
recipe; the default is the retained canonical plan. Each role has a 7,000-frame
upper bound and an earlier non-resuming terminal breakpoint.

The canonical semantic report pins the retained observer binary as well as its
sources and input. A differently compiled local executable belongs in a new
output directory; its output is not automatically a replacement for the pinned
evidence. Each invocation records the actual runner hash. Absolute paths in old
command/provenance records describe the original run, not paths to copy into
your commands.

## Files and evidence boundary

- `inputs/success.keys`: frozen input, SHA-256
  `3bde9e31d107bfb1bbc0c5a55a75a568d987391cb05781918e0fdb0dad9d57d0`.
- `capture-plan.json`: six terminal roles and the authenticated original start.
- `replay.py`: fail-closed plan, invocation, raw-trace and input-prefix checks.
- `planner/`: complete separate planner source, build instructions and search
  provenance. Its `solution.keys` is identical to the replay input.
- `planner-validation/`: frozen candidate snapshot and search-state metadata,
  used only to compare against the independent success replay.
- `toolchain.json` and `observer-equivalence.json`: rebuilt-tool identities and
  baseline comparison record. The underlying rebuilt-observer captures are
  retained under `validation/startup-control` and `validation/shield-visible-control`;
  these controls are excluded from the 58 gameplay-coverage captures.
- `test-results.txt`: results from the 109 offline validator tests.
- `source-verification.txt`: final source regeneration/reassembly verification.

The candidate search reaches frame 3,065 with 64 births, no hit and an empty
four-ball pool. Independent continuous replay, not the search alone, validates
that outcome and the later award. All 2,097,152 Chip RAM bytes match at the
success gate; equality outside Chip RAM is not claimed. Search branches,
partial attempts and validator fixtures are excluded from coverage totals.

The longest canonical replay continues through the second human's failed
two-ball turn and back to ordinary game mode. Do not interpret its terminal
state as the first successful turn's state or as success for both players.
