# R34 — real fighting-contact award and bounded post-five trials

The complete original-data narrative is in
[`docs/fighting-investigation.md`](../../docs/fighting-investigation.md).
The project preserves the authentic R30 two-human game checkpoint,
the pre-gameplay protocol/frozen identities, the complete six-case first
pass, the separate pre-continuation amendment, two dependent controls,
and a complete independent eight-run replay verification.

No game RAM or CPU state is edited. The historical runtime-only disk-check
NOP patch is inherited from the verified original checkpoint; the
reassembled retail image is unchanged and not distributed. The R34
observer was rebuilt from the same pinned vAmigaWeb source but its binary
hash **differs** from R30/R31. The retained R31 score-white capture was
independently replayed successfully *before* the R34 campaign.

## Offline verification (full archive)

From the extracted project root, with Python 3:

```sh
python3 tools/generate-fighting-inputs.py --check
python3 runtime/fighting/replay.py --validate-only
python3 tools/export-fighting-frame.py --check
python3 tools/analyze-fighting-coverage.py --check
python3 tools/analyze-fighting-runtime.py --check
python3 tests/test-fighting-runtime.py
```

These commands use the retained R34 and all earlier source/runtime evidence.
They **do not** run the emulator. All raw captures are deliberately omitted
from the smaller source-and-tools ZIP, which keeps the readable assembly
and explanatory report. Use the **full** archive for these tests.

## Rebuild and independently replay

The native observer build is documented in
[`runtime/coverage/README.md`](../coverage/README.md).
It uses vAmigaWeb commit
`42bdfa2f70c0f1a34d6bad74a378c021cf04e42a`, with the
`vAmiga-core.patch` from that directory; on Linux use GCC, C++20 and
native zlib. Compare the rebuilt binary identity to
[`frozen-provenance.json`](frozen-provenance.json).

To rerun all eight cases with a separately built **byte-identical**
R34 observer:

```sh
python3 runtime/fighting/replay.py \
  --runner /path/to/ikplus-trace \
  --output build/r34-independent-replay-new
```

The output must be a fresh, nonexistent directory. Each dependent capture
reads its **newly replayed parent**, never the canonical result. The
comparison checks complete normalized trace events, native physical and
instruction files, all serialized machine state except the snapshot
thumbnail timestamp, and the exact framebuffer. Eight successes are
recorded in [`replay-verification.json`](replay-verification.json).
These are confirmation executions, not additional gameplay coverage.

The native runner is not shipped. A freshly compiled observer can be
semantically compatible but have a **different binary checksum**. For a
different build, keep it strictly separate and add
`--allow-rebuilt-observer`: the script checks the pinned source/patch and
still requires exact machine-state, framebuffer and instruction-log replay.
The report distinguishes the new executable from the canonical binary;
it cannot rewrite canonical evidence or increase gameplay coverage.

## Reading the exact boundaries

- `fight-first-commit` breaks **before** `$7B30`; no hit-commit instruction
  has executed at that stop.
- `fight-first-award` starts from that exact snapshot and stops **before**
  `$7D02`, after the authentic hit, BCD score award and point store but
  before the six-pip painter.
- `fight-first-visible` continues 25 ordinary frames; the six pip painters
  dispatch but other game activity may also happen.
- `fight-five-point` is a real 1,025-frame prefix replay with white at five.
- All four 350-frame continuations miss the requested class-two `$7AF4`
  breakpoint. The five-plus-two-to-seven case remains unresolved.

Zero completed video frames can still execute CPU instructions. The
source's signed clamp formula is a **conditional contract**, not a substitute
for a missing runtime witness.
