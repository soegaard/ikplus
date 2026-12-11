# R29 — high-score source, rejection and presentation

This campaign uses the unchanged local native vAmiga observer, authentic
checkpoints, and ordinary physical controller inputs. It does not edit game
RAM, registers, the program counter, code, scores, table rows, candidate
markers, random state or AI behavior.

The [protocol](protocol.json) covers the fifth group in the R26 plan. The
finite [bottom-row schedules](bottom-attempts.json) were recorded before the
earning trials. Both files have identities pinned in the final replay plan.
All complete attempts, including misses, are retained.

Start with [the investigation](../../docs/highscore-investigation.md) for
results and limits. Successful qualification and low-score rejection are
different paths: initials completion returns toward the title; rejection
continues into the common high-score browser.

## Validate without running the emulator

Run these commands from the full project's root:

```sh
python3 runtime/highscore/replay.py --validate-only
python3 tools/build-highscore-plan.py --check
python3 tools/analyze-highscore-candidates.py --check
python3 tools/analyze-highscore-presentation.py --check docs/highscore-presentation.json
python3 tools/analyze-highscore-coverage.py --check
python3 tools/analyze-highscore-progress.py --check
```

Validation is read-only. The plan builder without `--check` freezes measured
expectations from all complete captures after exploration. Those expectations
are not predictions claimed to predate execution. A missing trace footer,
unrecorded dependency or altered input identity is an error, not a record to
reconstruct or silently omit.

The smaller source-and-tools download omits the runtime corpus. It can assemble
and verify the source, but these evidence checks require the full archive.

## Independently replay

Build the observer from the retained source and patch using
[`../coverage/README.md`](../coverage/README.md). The unchanged binary used in
this campaign has SHA-256:

```text
f840e0258ad4e0848a80417cb602fff6f5f52eca46cbf13fd546c74f3df83bd9
```

Inspect the command plan without creating files or starting the emulator:

```sh
python3 runtime/highscore/replay.py \
  --runner runtime/coverage/build/ikplus-trace \
  --output build/highscore-new-replay \
  --plan-only
```

Remove `--plan-only` to execute with the pinned binary. Output directories must
be new. To select a smaller workload, add, for example,
`--only reject-up-browser-visible`. Required parents are automatically
included and executed first. Each dependent capture uses the newly replayed
parent snapshot, never a retained parent in place of a missing replay result.

A rebuilt native binary, especially on another platform, may have a different
hash. Permit that explicitly only for a separate noncanonical replay:

```sh
python3 runtime/highscore/replay.py \
  --runner runtime/coverage/build/ikplus-trace \
  --allow-rebuilt-observer \
  --output build/highscore-new-replay
```

The option checks the retained observer source hashes and records the new
executable identity. It does not relax trace, physical-access, counter,
machine-state or framebuffer comparisons. A mismatch is reported rather than
silently accepted. To validate a selected replay later, use
`--validate-only --output ...` with the same `--only` selection and, if
applicable, `--allow-rebuilt-observer`.

For a full fresh replay with the pinned observer, create the comparison record:

```sh
python3 tools/compare-highscore-replay.py --replay build/highscore-new-replay
```

This compares every canonical scenario. The optional `--retry` accepts a
separately executed, dependency-closed verification group and records any
incomplete superseded verification output. It never repairs missing records.
Explicitly rebuilt observers remain supported by the generic replay validator,
not by this pinned-observer comparison command.

## Input and observation contracts

- Physical port 2 controls white fighter slot 0; physical port 1 controls red
  slot 1. Fighter slot 2 is computer-controlled in these sessions.
- Restoring a snapshot resets external joystick positions. Scripts explicitly
  reapply the intended ordinary controls where necessary. This does not edit
  the game's remembered requests or other RAM.
- Same-frame joystick actions form one batch. Each event's resulting state is
  the state after the complete batch, not after an intermediate action.
- Fire stays released during the rejection/browser continuations. Once human
  flags are cleared, an ordinary fire input can restart a game and therefore
  change the route being measured.
- A breakpoint stops before its instruction executes. A separate successor
  proves the corresponding store, comparison or drawing call. Zero completed
  frames does not imply zero executed instructions.
- A selected draw-order bit, actual drawing calls, buffer publication and a
  fully scanned visible framebuffer are separate observations. The report
  does not infer visible overlap from the bit alone.
- The inherited runtime disk-check bypass at `$180A..$180F` remains unchanged.
  The readable assembly retains and verifies the original retail call.

## What an exact match means

The validator checks trace framing and chronology, physical input events,
observer settings, breakpoint/watchpoint semantics, checkpoint and input
identity, complete per-address dispatch profiles, normalized full decoded
snapshots, every Chip RAM byte and exact framebuffer files. The two physical
observation files are validated independently and compared byte-for-byte.

Logical-trace normalization removes only host input/checkpoint paths and
wall-clock duration/rate. Snapshot normalization removes only its thumbnail
timestamp. Provenance is checked separately before those comparisons.

The [independent comparison](replay-verification.json) records the actual
verification results. Verification executions are not additional gameplay
coverage. Temporary build outputs are not bundled, except for the unchanged
incomplete diagnostic trace and its separate summary described in
[`../highscore-verification-diagnostics/README.md`](../highscore-verification-diagnostics/README.md).

## Offline regressions

```sh
python3 tests/test-highscore-replay.py
python3 tests/test-highscore-candidates.py
python3 tests/test-highscore-presentation.py
```

The tests use in-memory or disposable copies. They do not modify retained
evidence or run the emulator. Generic keyboard-validator tests use an explicitly
identified retained R28 trace as a read-only unit fixture; that fixture is not
an R29 gameplay capture or an extra entry in its coverage union.
