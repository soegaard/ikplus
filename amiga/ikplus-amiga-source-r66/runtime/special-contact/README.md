# R35 — reproducible contact-shape and class-two award evidence

Start with [the investigation](../../docs/special-contact-investigation.md).
The complete archive retains all eleven initial captures, nine selected
controls, fixed input files, before-execution protocol and exact snapshots.
The four geometry-seven phase misses are retained; their turn prerequisite
did not complete. There is no hidden successful geometry-seven run.

## Offline checks (complete archive)

These commands read the retained evidence and do not run the emulator:

```sh
python3 tools/build-special-contact-plan.py --check
python3 runtime/special-contact/replay.py --validate-only
python3 tools/export-special-contact-frames.py --check
python3 tools/analyze-special-contact-runtime.py --check
python3 tools/analyze-special-contact-coverage.py --check
python3 tests/test-special-contact-model.py
python3 tests/test-special-contact-runtime.py
python3 tools/analyze-special-contact-preservation.py --check
```

The smaller download deliberately omits raw captures and offline test
scripts. Its complete assembly listing still assembles with the documented
vasm/Amiga-includes setup; it does not contain synthetic substitute evidence.

## Independent native replay

The observer build is described in [the retained instructions](../coverage/README.md).
R35 uses the unchanged R34 binary of the pinned vAmigaWeb 4.3.6 sources:

```text
core commit: 42bdfa2f70c0f1a34d6bad74a378c021cf04e42a
binary bytes: 11902824
binary SHA-256: 149bfddecf7b45bb12ec841b61e0f1c277c73f67664d377ef1d7e87409f28a98
```

For another replay, choose both a new output directory and a new report:

```sh
python3 runtime/special-contact/replay.py \
  --runner /path/to/ikplus-trace \
  --output build/r35-independent-replay-new \
  --report build/r35-independent-replay-new-report.json
```

The canonical report is already present, so the default command refuses to
overwrite it. A differently compiled observer requires the explicit
`--allow-rebuilt-observer` option and pinned-source validation; it must still
pass exact replay comparisons in its separate new report. A replay cannot
replace canonical captures or increase gameplay counts.

Dependent replay cases consume **newly replayed parents**, never canonical
results substituted for those dependencies. Only host paths, performance
timing and snapshot-thumbnail timestamps are normalized. All machine data,
physical logs and framebuffer pixels remain subject to exact comparison.

## Original capture safety

`prepare-special-contact.py`, `capture.py`, `common.py`, their inputs and
all historical starting snapshots are pinned by `frozen-provenance.json`.
They were written before the first capture. Do not edit them to force a
different result. Existing input files, captures, plans and reports refuse
overwriting; a new experimental campaign belongs in a separately named
stage with its own protocol.

The original capture workflow was:

```sh
python3 tools/prepare-special-contact.py
python3 runtime/special-contact/capture.py
python3 tools/prepare-special-contact.py --controls
python3 runtime/special-contact/capture.py --controls
python3 tools/build-special-contact-plan.py
python3 tools/export-special-contact-frames.py
```

These are historical reproduction instructions, not commands to run over
the completed release. The raw input parser supports normal keyboard and
joystick events only; there are no game RAM/PC/register/RNG/pose edits or AI
freezes. Runtime checkpoints inherit the earlier documented disk-check
bypass, while the recreated retail assembly remains unchanged.

## Read the boundaries literally

- Pre-`$7AF4`: D0.B is the zero class-selection flag, **not** class two yet.
- Pre-`$7B30`: the human control has D0.W=2, before target hit commit.
- Pre-`$7CF0`: the AI has five points and the addend is two.
- Pre-`$7CFC`: points are already seven, because the add has executed.
- Pre-`$7D02`: the idempotent seven-store has dispatched; pip drawing has
  **not** dispatched yet.
- A 25-frame successor paints six pips and may change other gameplay state.
- Shape-zero and retained-shape windows establish geometry 0 and 6,
  respectively; neither is a geometry-seven witness.
- The two human zero-frame controls reassert their frozen physical input.
  They are not described as unchanged-controller continuations.

No independent retail disk/boot verification is claimed by this stage.
