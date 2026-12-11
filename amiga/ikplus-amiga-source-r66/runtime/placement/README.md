# R30 — bounded crowded-placement campaign

This directory contains the ordinary-input protocol, exact finite input
schedules, capture/replay drivers and independent verification record.
Results and limits are in [the investigation](../../docs/placement-investigation.md).

The full archive is required for evidence validation and native replay. The
source-and-tools copy retains the complete assembly listing, but intentionally
omits the raw runtime/test corpus and large cumulative counter reports.

## Validate retained evidence

From the full project root:

```sh
python3 runtime/placement/replay.py --validate-only
python3 tools/build-placement-plan.py --check
python3 tools/analyze-placement-runtime.py --check
python3 tools/analyze-placement-coverage.py --check
python3 tools/analyze-placement-progress.py --check
python3 tests/test-placement-geometry.py
python3 tests/test-placement-replay.py
python3 tests/test-placement-runtime.py
```

Validation is read-only. The plan builder without `--check` freezes measured
expectations after exploration; those expectations are not presented as
predictions made before running the game.

The original sweep protocol is retained as `protocol-initial.json`.
`continuations.json` declares the two chosen controls before execution and
corrects the provisional publication stop to $663A. The final protocol pins
both documents. No capture used the initial non-instruction address $65E8.

## Build and independently replay

Build from the exact retained sources and patch following
[the coverage runner instructions](../coverage/README.md). R30 explicitly pins
a fresh native rebuild in `observer.json`; its executable hash is different
from the historical R29 hash despite the identical observer sources.

```sh
python3 runtime/placement/replay.py \
  --runner build/native-observer/ikplus-trace \
  --output build/placement-new-replay \
  --plan-only
```

Remove `--plan-only` to execute. The output directory must be new. The pinned
R30 runner is 11,902,824 bytes with SHA-256:

```text
ba2564e1635dd38e2b15e24a4ab4dd7c1f21e2ba1fd715f40491ce1f3d2ec22e
```

Another local rebuild may differ. `--allow-rebuilt-observer` explicitly permits
a different executable only for a separate replay, checks the retained source
identities, and still requires exact deterministic results. It does not replace
canonical evidence or relax trace/state/framebuffer comparisons.

Use `--only placement-close-visible` for a dependency-closed subset. Each child
uses its freshly produced parent snapshot; missing new parents are errors,
not opportunities to substitute retained outputs.

For a complete replay using the pinned R30 observer:

```sh
python3 tools/compare-placement-replay.py \
  --replay build/placement-new-replay
```

The comparison rejects canonical/self/symlink replay aliases and requires the
fresh invocation paths. The checked-in comparison records all 19 cases.
Verification executions are never counted again in gameplay coverage.

## Observation rules

- Restoring a snapshot resets external joystick state. Scripts explicitly
  reapply ordinary controls where appropriate.
- Physical port 2 controls white slot 0; port 1 controls red slot 1.
- Same-frame joystick records describe the state after the whole input batch.
- Breakpoints stop before dispatch. The $80CA arrivals do not prove the
  subsequent wide/narrow branch; their successors do.
- Zero completed frames can still include CPU instructions.
- The final two framebuffers are unlike game states, not a paired pixel test.
- The inherited disk-check bypass in runtime checkpoints is unchanged. Retail
  source assembly still contains the original call.
- The local geometry model and its synthetic fixtures do not produce gameplay
  evidence. Model bounds do not prove universal runtime safety.

Trace normalization removes only host checkpoint/input paths and summary
wall-clock duration/rate. Full snapshot comparison removes only the thumbnail
timestamp. Physical logs and framebuffers are compared exactly. Provenance
checks occur before normalization.

