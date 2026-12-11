# R28 — round ties and participant retention

This campaign uses the unchanged native vAmiga observer, authentic checkpoints,
and ordinary physical keyboard/controller inputs. No game RAM, registers, PC,
code, scores or request-history fields are patched. AI is not frozen.

The [scope record](protocol.json) covers the fourth group in the R26 plan.
There are **31 complete canonical captures**: 19 inactivity/continuation captures
and 12 before/after captures for six bounded tie trials. All complete misses
are included. There are no excluded R28 technical attempts.

The [investigation report](../../docs/rounds-investigation.md) distinguishes new
runtime evidence from the ranking and result contracts already established in
R11. High-score boundary cases remain a later investigation.

## Validate the retained evidence

Run these commands from the project root:

```sh
python3 runtime/rounds/replay.py --validate-only
python3 tools/build-rounds-plan.py --check
python3 tools/analyze-round-inactivity.py --check docs/round-inactivity.json
python3 tools/analyze-round-ties.py --check
python3 tools/analyze-rounds-coverage.py --check
python3 tools/analyze-rounds-progress.py --check
```

Validation is read-only and does not run the emulator. The plan builder without
`--check` freezes observed expectations from all complete captures. These are
after-exploration expectations, not predictions claimed to predate the runs.
Any incomplete capture causes validation to fail; its records must not be
reconstructed or silently dropped.

## Independently replay

Build the observer from the retained source and patch using
[`../coverage/README.md`](../coverage/README.md). The exact binary used for R28
has this SHA-256:

```text
f840e0258ad4e0848a80417cb602fff6f5f52eca46cbf13fd546c74f3df83bd9
```

Inspect the command plan without creating files or starting the emulator:

```sh
python3 runtime/rounds/replay.py \
  --runner runtime/coverage/build/ikplus-trace \
  --output build/rounds-new-replay \
  --plan-only
```

Remove `--plan-only` to execute with the pinned binary. A rebuilt native binary,
especially on another platform, may have a different hash. Explicitly allow
that only for a separate noncanonical replay:

```sh
python3 runtime/rounds/replay.py \
  --runner runtime/coverage/build/ikplus-trace \
  --allow-rebuilt-observer \
  --output build/rounds-new-replay
```

The explicit option checks the retained observer source hashes and records the
new executable identity. It does **not** relax the trace, memory-access log,
counter, machine-state or framebuffer comparisons. A cross-platform mismatch
is reported, not silently accepted. Output directories must be new.

Select a bounded subset with `--only`, for example:

```sh
python3 runtime/rounds/replay.py \
  --runner runtime/coverage/build/ikplus-trace \
  --allow-rebuilt-observer \
  --output build/rounds-second-player \
  --only inactive-p1-retained
```

Required parents are replayed first. Each dependent capture consumes the newly
produced parent snapshot. The driver rejects a missing dependency, a retained
parent masquerading as a root, and path aliases that could bypass this rule.
To validate a subset later, keep the same `--only` and use
`--validate-only --output ...`; retain `--allow-rebuilt-observer` if applicable.

## Observation and input contracts

- Physical script port 2 controls fighter slot 0 (white); port 1 controls
  slot 1 (red). Slot 2 is computer-controlled in these sessions.
- Snapshot restoration resets external joystick positions. The continuation
  scripts explicitly reapply the intended ordinary controls where needed.
- Same-frame joystick actions are applied as a batch. Each resulting event
  record describes the final state after that whole batch, not an intermediate
  state between its actions.
- The inactivity decision uses remembered nonzero translated moves. A neutral
  current joystick is not enough to infer an empty request history.
- F10, raw key `$59`, selects slower foreground pacing. F6 selects the fastest
  of these five thresholds. Neither is an AI freeze.
- Down and Up+Left can select attacks. The tie trials are classified from their
  actual point/round-score keys, not from an assumption that a movement name is
  harmless or that equal pips imply equal complete keys.
- Breakpoints stop before the requested instruction dispatches. A successor
  capture is needed to prove the store or call actually executed. A zero-frame
  continuation may execute many instructions without finishing a full frame.

## What a replay match means

The validator checks complete trace framing and chronology, physical inputs,
observer switches, breakpoint/watchpoint semantics, checkpoint/input identity,
per-address dispatch profiles, normalized complete snapshots, Chip RAM and
exact framebuffer files. Both physical observation files are independently
validated and their exact hashes are frozen in the plan.

Logical-trace normalization removes only host input/checkpoint paths and the
wall-clock duration/rate. Snapshot normalization removes only its thumbnail
timestamp. Provenance is checked before normalization. Physical logs have no
such host-only exclusions.

All 31 retained cases were independently executed with fresh parent dependencies.
The compact [comparison record](replay-verification.json) records their
identities and comparisons. Verification executions are not extra entries in
the gameplay coverage union, and their temporary build outputs are not bundled.

The initial full replay passed all immediate checks. A later integrity scan
found its `inactive-both-message/trace.jsonl` missing the final summary record;
the other 30 verification captures and all 31 canonical captures were complete.
The cause is not established. That output was preserved without repair, and
the seven-capture both-idle dependency chain was executed again in a separate
directory. The comparison record identifies the incomplete verification file
and uses the complete retry for that chain. It does not reconstruct the missing
record or count the retry as additional gameplay evidence.

For a full fresh replay with the pinned observer, reproduce that comparison:

```sh
python3 tools/compare-rounds-replay.py --replay build/rounds-new-replay
```

For an explicitly selected, separately executed dependency-closed retry,
the comparison additionally accepts `--retry build/rounds-verification-retry`.
It records validation failures in the superseded verification outputs.

This comparison command requires the pinned observer. Explicitly rebuilt
observers remain supported by the generic replay validator above.

## Offline regressions

```sh
python3 tests/test-rounds-replay.py
python3 tests/test-round-inactivity.py
python3 tests/test-round-ties.py
```

The tests mutate only in-memory or disposable copies. They neither change
retained evidence nor run the emulator. Protocol tests include missing or
reordered events, disabled observers, invalid inputs, erased dependencies,
path-alias attempts and altered physical-log identities. The topic tests
check the source contracts and actual before/after machine-state evidence.
