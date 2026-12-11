# R32 — actual title, demonstration and difficulty transitions

This directory contains the frozen pre-gameplay
[`protocol-initial.json`](protocol-initial.json), the later
pre-continuation [`continuations.json`](continuations.json), their combined
[`protocol.json`](protocol.json), immutable ordinary-input scripts, observer
identity, and capture/replay code. All eight retained complete captures are
in [`progression-evidence`](../progression-evidence), including the two
24,000-frame no-human difficulty-wrap **misses**. See the
[investigation](../../docs/progression-investigation.md) for findings.

Use the **full R32 project**, not its smaller source-and-tools bundle, for
raw evidence checks, tests or independent replay.

## Read-only checks

From the full extracted project root:

```sh
python3 runtime/progression/replay.py --validate-only
python3 tools/inventory-progression-checkpoints.py --check
python3 tools/build-progression-plan.py --check
python3 tools/analyze-progression-coverage.py --check
python3 tools/analyze-progression-progress.py --check
python3 tools/analyze-progression-runtime.py --check
python3 tests/test-progression-runtime.py
```

The four original hypotheses, four authentic root hashes, chosen physical
input scripts and finite frame limits were fixed before the primary sweep.
The two additional eligible paths were chosen in an amendment after the
four complete trials and before any continuation execution. Outcome
expectations in [`plan.json`](../progression-evidence/plan.json) were then
frozen after all eight captures; they are measurements, not advance
predictions. Validation never changes these files.

## Independent byte-pinned replay

The native vAmiga observer is **identical** to the verified R30/R31 tool,
not rebuilt or replaced for R32:

```text
bytes:  11902824
sha256: ba2564e1635dd38e2b15e24a4ab4dd7c1f21e2ba1fd715f40491ce1f3d2ec22e
```

See the historical [observer build instructions](../coverage/README.md) if
the executable is not already available locally. Run from the extracted
R32 project root, with `/path/to/ikplus-trace` replaced by the exact
binary and an initially empty output directory:

```sh
python3 runtime/progression/replay.py \
  --runner /path/to/ikplus-trace \
  --output build/progression-independent-replay \
  --plan-only
```

Remove `--plan-only` to replay all eight captures. The `--only` option
replays a selected dependency-closed subset; full comparison requires all
eight. Each dependent control resumes its **freshly replayed parent**,
not the retained parent's snapshot. Compare every result:

```sh
python3 tools/compare-progression-replay.py \
  --replay build/progression-independent-replay
```

The saved [independent verification](replay-verification.json) reports
PASS for all eight with zero retries. A deliberately different native
observer can be assessed separately with `--allow-rebuilt-observer`, but
it cannot replace or rewrite canonical R32 evidence.

## Interpretation boundaries

- Breakpoint targets are **pre-dispatch**. A `$BE6` or `$638C` arrival
  alone is not execution. The respective zero-frame controls execute the
  pending instructions and compare *complete* Chip RAM snapshots.
- Zero completed frames can contain executed instructions, but no full
  screen-frame transition. The later 25-frame images are natural visible
  successors, not isolated pixel effects of one/two instructions.
- Physical port 2 is white/slot 0; port 1 is red/slot 1. Restoring a
  checkpoint resets physical joystick state; input log acceptance and
  dispatch profiles are compared in replay.
- Both independent no-human runs hit their 24,000-frame bounds and each
  advances eight real demonstration rounds, yet neither dispatches `$6302`.
  Their observed repeated session reinitialization is a bounded
  explanation, not a universal reachability proof.
- The bonus source checkpoint came from a genuine earlier 80,000-frame
  session. Those **historical** frames are not counted again in R32.
- All checkpoints retain the historical runtime-only three disk-check
  NOPs at `$180A..$180F`. The retail assembly preserves the original call.
- Independent replay, static fixtures and offline regressions add **zero**
  new canonical gameplay coverage.

Source encodings, trace normalization rules, frozen root fingerprints,
full-memory before/after results and aggregate counters are checked by
[`progression-runtime.json`](../../docs/progression-runtime.json) and the
36 additional offline regressions. The complete original PPMs, normalized
machine snapshots, instruction profiles, accepted physical-input logs
and raw traces remain in the full archive.
