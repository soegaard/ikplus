# R31 — ordinary contact-shape and point-saturation campaign

This directory retains the original bounded protocol, a separately dated
pre-continuation amendment, exact generated physical inputs, the unchanged
observer identity, capture/replay code, and independent replay results.
See [the investigation](../../docs/contact-investigation.md) for the actual
successful one-byte store and limits of the negative trials.

Use the **full R31 archive** for evidence validation or replay. The small
source-and-tools bundle intentionally omits all raw captures and tests.

## Read-only validation of retained evidence

From the extracted full project root:

```sh
python3 runtime/contact/replay.py --validate-only
python3 tools/generate-contact-inputs.py --check
python3 tools/build-contact-plan.py --check
python3 tools/analyze-contact-coverage.py --check
python3 tools/analyze-contact-progress.py --check
python3 tools/analyze-contact-runtime.py --check
python3 tests/test-contact-runtime.py
```

The first 15 trials each restore the genuine R30 two-human root checkpoint.
The three continuations were declared after the entire bounded sweep but
before they were executed. `protocol-initial.json` is the immutable
pre-sweep record; `continuations.json` selects the first existing script that
had reached the desired opcode; `protocol.json` pins both schedule records.
The plan's outcome identities were frozen *after* exploration. Running the
input generator without `--check` intentionally refuses to overwrite the
original input files.

## Replay using the unchanged observer

Rebuild the R30 native observer following
[the retained coverage instructions](../coverage/README.md). The byte-pinned
R31 observer is the exact R30 binary (not a new rebuild):

```text
bytes: 11902824
sha256: ba2564e1635dd38e2b15e24a4ab4dd7c1f21e2ba1fd715f40491ce1f3d2ec22e
```

From the R31 full project root, replace `/path/to/ikplus-trace` with that
native observer's location and use a **new, empty** replay directory:

```sh
python3 runtime/contact/replay.py \
  --runner /path/to/ikplus-trace \
  --output build/contact-independent-replay \
  --plan-only
```

Remove `--plan-only` to execute all 18 independent captures. One can use
`--only contact-shape23-visible` for its full dependency-closed subset, but
the complete comparator requires all 18. Dependent runs use **new replayed
parent snapshots** and reject missing/retained-parent substitutions.

Then check every raw result against the canonical retained captures:

```sh
python3 tools/compare-contact-replay.py \
  --replay build/contact-independent-replay
```

The saved comparator output is
[`replay-verification.json`](replay-verification.json); it records a complete
PASS with no verification retry. `--allow-rebuilt-observer` permits a
non-byte-identical observer only for a *separate* comparison while checking
the unchanged retained observer sources. It cannot alter canonical evidence.

## Interpretation and limitations

- A stopped breakpoint has **not** dispatched its target instruction. The
  `$790A` arrival is separate from the two-opcode `$790A`/`$790E` store.
- Physical joystick port 2 controls white/slot 0, port 1 red/slot 1.
  Restoring a snapshot resets the external joystick state.
- Same-frame input rows record the state after that frame's full action batch.
- Zero completed frames may still dispatch CPU instructions.
- `$835` is the **contact-shape index**, not a scored-point byte. The subsequent
  25-frame image is not a before/after pixel comparison of that one store.
- The shape-$13 phase misses and five→six scoring progression do not establish
  a shape-$13 geometry-seven branch or a five-plus-two seven-point award.
- Runtime checkpoints inherit the unchanged R30 disk-check NOPs; reconstructed
  retail assembly preserves the original disk-check call.
- Independent replay is verification. It does not add 18 more cases to the
  cumulative gameplay coverage union.

Only input/checkpoint host paths and summary timing are normalized in trace
comparison; only thumbnail timestamps are normalized in machine snapshots.
Source-runner provenance and the exact physical/framebuffer contents remain
required.

