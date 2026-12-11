# R27 ordinary-input replay campaign

This campaign executes the first three groups from the R26 investigation plan:
requested scenery, German scene/high-score consumers, and auxiliary text
composition. The runner is the existing native vAmiga 4.3.6 observer. No code,
RAM, register or PC patches are used. No new disk image is required: the
bundled, authenticated checkpoints provide the starting states.

The complete plan is `../phase1-evidence/plan.json`. Its 26 valid captures
include two ineligible zero-time results and an occluded bird frame. A
technically incomplete bird capture is preserved under `../phase1-excluded`,
with its disposition, rather than repaired or counted. Its exact-input retry
is a separate complete capture.

## Inspect without running the emulator

Run these commands from the project root:

```sh
python3 runtime/phase1/replay.py --validate-only
python3 tools/build-phase1-plan.py --check
python3 tools/analyze-phase1-scenery.py --check
python3 tools/analyze-phase1-german.py --check
python3 tools/analyze-phase1-auxiliary.py --check
python3 tools/analyze-phase1-coverage.py --check
python3 tools/analyze-phase1-progress.py --check
```

These commands read evidence; they do not emulate or change the saved captures.
`build-phase1-plan.py` without `--check` regenerates observed replay expectations
from all retained complete captures. Those expectations are explicitly frozen
after exploration, not represented as predictions written before the first run.

The semantic analyzers use raw traces, dispatch counters, source instruction
bytes, snapshots and original text/font data. They do not use the generated
findings as their evidence. Framebuffer observations are human-reviewed images,
not OCR or conclusions inferred solely from coverage counters.

## Run a separate replay

Build the observer using the existing instructions in
[`../coverage/README.md`](../coverage/README.md). Then inspect the full command
plan without running anything:

```sh
python3 runtime/phase1/replay.py \
  --runner runtime/coverage/build/ikplus-trace \
  --output build/phase1-new-replay \
  --plan-only
```

The default requires the exact binary used for the retained R27 measurements:

```text
SHA-256 f840e0258ad4e0848a80417cb602fff6f5f52eca46cbf13fd546c74f3df83bd9
```

A local build, particularly on a different platform, can have a different
binary hash despite using the same retained sources. Use the explicit option
below for a **separate, noncanonical** replay. It records the actual binary
identity and checks the retained observer source hashes. It does not waive
trace, counter, snapshot, framebuffer or gameplay-result comparisons:

```sh
python3 runtime/phase1/replay.py \
  --runner runtime/coverage/build/ikplus-trace \
  --allow-rebuilt-observer \
  --output build/phase1-new-replay
```

This option cannot replace canonical evidence. Matching output from a rebuilt
binary is not a claim that the executable file is byte-identical. A
platform-dependent mismatch is reported, not silently accepted.

To select a group, use `--only`. Required parent captures are added in their
proper order. For example:

```sh
python3 runtime/phase1/replay.py \
  --runner runtime/coverage/build/ikplus-trace \
  --allow-rebuilt-observer \
  --output build/german-token-replay \
  --only german-ignored-branch
```

This first replays the result-name, result-visible and ignored-token captures.
It then loads the newly produced token checkpoint. A missing new parent is an
error; the driver never substitutes the retained old parent. Output directories
must be new. To validate a selected replay later, use the same `--only` with
`--validate-only --output ...` (and rebuilt-observer permission if applicable).

## Input and observation rules

Input scripts contain elapsed nominal frames, raw Amiga keycodes, hold lengths
and within-frame phase, or physical joystick-port actions. They are not ASCII
key events. See the retained input scripts and the runner's original help.

Snapshot restoration resets external joystick positions. The two-human Help
chain therefore reapplies Up on both physical ports at elapsed frame zero.
The snapshot's game state is not edited to compensate. A stopped capture may
legitimately end before a held key's scheduled release; its report distinguishes
this prefix from a fully completed input sequence.

Breakpoints stop **before** dispatch. For example, the first `$1F08` arrival has
zero dispatches there; its successor proves execution. A capture can execute
instructions without completing a whole frame: the German token comparison and
branch execute two instructions while `frames_executed` remains zero.

The generic validator checks complete trace framing, source checkpoint and
input hashes, causal input order, known logical-watch classification, physical
trace consistency, counter profiles, all enabled observer flags, breakpoint
semantics, final snapshots and framebuffer files. Normalized trace fingerprints
ignore only host input/checkpoint paths and summary wall-clock speed fields.
Snapshot comparison ignores only its thumbnail timestamp. Provenance checks
remain in force before paths are normalized.

## Independent replay verification

`replay-verification.json` records independent executions of all 26 canonical
cases. All non-host trace fields, per-PC counter profiles, normalized complete
snapshots, Chip RAM and exact framebuffer files match. These repeat executions
are **not** extra gameplay captures in the coverage union.

The initial full verification passed its immediate checks, but a later read
found its `aux-shadow-arrival` trace incomplete. The four-capture shadow group
was replayed again, with fresh parent dependencies, and the complete group was
used for the final comparison. No trace records were reconstructed. The cause
of the file-retention failure is unestablished. Verification build outputs are
not bundled; their identities and the retry are recorded in the comparison.

With a complete fresh replay, reproduce a comparison using:

```sh
python3 tools/compare-phase1-replay.py --replay build/phase1-new-replay
```

This exact-identity comparison is for the pinned observer. The generic replay
validator also supports explicitly declared rebuilt observers as described
above. `compare-phase1-replay.py --retry PATH` can compare a separately repeated,
dependency-closed group; the main configuration and all input choices must match.

## Regression tests

```sh
python3 tests/test-phase1-replay.py
python3 tests/test-phase1-scenery.py
python3 tests/test-phase1-german.py
python3 tests/test-phase1-auxiliary.py
```

These include deliberate mutations to command identities, input order, request
widths, language selectors, token handling, counter evidence, message gates and
the exact bitmap models. They do not run the emulator or mutate retained files.
