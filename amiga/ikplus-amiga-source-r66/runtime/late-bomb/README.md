# Replaying the R24 late bomb investigation

The nine retained captures establish the count-27 wait clear, zero initial and
middle waits, the early-explosion branch, a complete 32-bomb turn and its
5,000-point award. See [the investigation](../../docs/late-bomb-investigation.md)
and [the numeric contracts](../../docs/late-bomb-runtime.md).

## Native build and replay

Build the unchanged R21 native observation runner using
[the coverage runner instructions](../coverage/README.md). This uses a local
checkout of vAmigaWeb at commit `42bdfa2f70c0f1a34d6bad74a378c021cf04e42a`,
core 4.3.6, and the complete observer patch already included in this package.
No R24 core patch is required. The tested toolchain is Linux x86-64 with GCC
and C++20; native macOS compilation has not been tested.

Run these commands from the project root:

```sh
python3 runtime/late-bomb/replay.py \
  --runner runtime/coverage/build/ikplus-trace \
  --output replay-r24
```

The output directory must be new. The script checks each complete normal,
physical and coverage stream, then generates coverage, physical-watch and
semantic snapshot reports. Rebuilt binaries have their own recorded executable
hash; the retained original evidence additionally pins the original runner hash.

Inspect the plan without running or writing files:

```sh
python3 runtime/late-bomb/replay.py --plan-only --output unused-r24
```

To replay only the wait transition and next allocation:

```sh
python3 runtime/late-bomb/replay.py \
  --runner runtime/coverage/build/ikplus-trace \
  --output replay-r24-waits --only zero-initial-wait
```

This includes `late-wait-before` and `late-wait-after` automatically. Each
dependent capture loads its parent's newly generated `final.vasnap`, not the
retained snapshot in the original evidence directory. The input script reapplies
the observed held directions at elapsed frame zero because restoring a snapshot
resets the core's external joystick positions. Subsequent input times are shifted
relative to the continuation's starting frame.

The fresh three-run dependency chain has also been executed and checked during
R24 validation. It is an orchestration check and is not counted a second time in
the canonical nine-capture workload or combined coverage.

## Inspect retained evidence without emulation

```sh
python3 runtime/late-bomb/replay.py --validate-only
python3 tools/analyze-late-bomb-runtime.py --check
python3 tools/analyze-late-bomb-coverage.py --check
python3 tools/compare-planner-chipram.py --check
python3 tools/analyze-published-bomb-mask.py --image build/reconstructed.bin --check
```

The last command uses the byte-exact image produced by the normal reconstruction
pipeline. The published-mask audit reexamines the retained R23 first-hit capture;
it does not claim an additional gameplay segment.

`--validate-only` checks the complete input/capture protocol and the independent
semantic snapshot audit. A selected partial replay can be validated with
`--output replay-r24-waits --validate-only`; its own `plan.json` records the subset.

## Files and scope

| Item | Purpose |
| --- | --- |
| `../late-bomb-evidence/plan.json` | Canonical scenario order, exact input files, stopping conditions and checkpoint dependencies |
| `../late-bomb-evidence/*` | Original complete traces, coverage, physical records, framebuffers, snapshots and invocation metadata |
| `inputs/late-gates.keys` | Frozen ordinary-input sequence for the first late-fuse observations |
| `inputs/after-wait-clear.keys` | Held-input restoration and shifted events for the two authenticated continuations |
| `inputs/success.keys` | Frozen sequence that completes the 32-bomb turn |
| `planner/` | Separate native exploration source, portable CMake target, successful search inputs and build validation |
| `planner-validation/` | Exploratory success snapshot for full chip-RAM comparison with the independent replay |
| `rejected/` | One incomplete first attempt, retained intact and excluded |
| `provenance.json` | Source, native executable, capture and report hashes |
| `source-verification.txt` | Full regeneration and byte-exact assembly result |

All gameplay advancement uses normal joystick events and the game's own code.
The planner tries alternative complete snapshot histories; the retained evidence
uses continuous original-checkpoint replays or explicitly linked continuations.
No game-memory edits or forced PC changes are used to obtain the late branches.

All nine accepted captures are separate experiments, so their summed 29,298
frames include repeated prefixes. The first turn succeeds for player slot 1.
The longer `turn-finish` capture then observes the other player's four-birth
failure before returning to ordinary mode. It does not show two successful turns.

The narrow physical watcher still covers the eight bytes occupied by seven
unresolved fields. It records no transfers in these captures and does not trace
the bonus-object arrays. The full reports preserve this distinction.
