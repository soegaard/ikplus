IK+ AMIGA SOURCE R66 — SOURCE / REFERENCE EDITION
=================================================

Release time: 10 November 2026, 22:19 CET

This archive is the lean source and reference package. It contains the complete
annotated assembly listing, annotation inputs, source tools, regression tests,
reader documentation, compact evidence summaries, and selected explanatory
images. It does not contain raw emulator snapshots, ADF images, raw trace
streams, external toolchains, or audio files from the separate listening lab.

START HERE
----------

1. docs/reference-guide.md
2. docs/reading-routes.md
3. docs/subsystem-map.md
4. docs/glossary.md
5. docs/data-layout-index.md
6. docs/ball-shield-sound-design.md
7. docs/ball-shield-audio-evidence.json
8. docs/native-build-and-final-validation.md
9. source/ikplus.asm

The generated reference layer is controlled by:

  docs/navigation-reference.json
  tools/build-navigation-reference.py
  tools/validate-navigation-reference.py

BALL/SHIELD HUMAN-AUDIO PASS
----------------------------

R66 adds a maintained interpretation of the six effects used in the
ball-and-shield bonus. It separates exact request behavior from listening-based
terms such as metallic clang, comic bonk, body thwack and groan. It documents
silent shield movement, contact priority, cooldown-based bounce suppression,
the two-stage hit reaction, the silent first shield landing, pitch escalation,
AUD3 music thinning and request overwrites.

The separate listening package remains external:

  filename: ikplus-ball-shield-audio-analysis.zip
  bytes:    1,191,064
  members:  27
  SHA-256:  c507a655d75e615a7e607b0abf48d6d601925bdf3ee63d7bf4c53afb20446ee7

Its WAV variants are formula-based simulations, not emulator captures. Exact
member identities and evidence limits are in
`docs/ball-shield-audio-evidence.json`. This R66 source archive bundles zero WAV
files and no HTML listener.

NATIVE BUILD RESULT
-------------------

The R66 source was assembled natively. The result is:

  bytes:   362,496
  origin:  $00000600
  SHA-256: 009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d

The assembler listing reproduced:

  maintained runtime-address names: 2,685 / 2,685
  local assembly constants:           39 / 39
  selected include constants:          10 / 10

The build uses the same pinned VASM 1.8k and `amiga-includes` revision recorded
in `docs/native-toolchain.json`. External binaries and include files are not
redistributed.

No independent retail binary was passed to the R66 run. The result therefore
establishes the exact known length-and-hash identity, not a second direct
comparison against a separately supplied original file.

PRESERVATION BOUNDARY
---------------------

R66 changes reader documentation, navigation metadata, validation tools, tests,
release metadata, and the source-edition line in generated front matter. It
does not change an instruction, operand, maintained label value, stored game
byte, inline address comment, code/data boundary, or maintained body-comment
anchor.

Maintained source non-comment identity:

  lines:   39,240
  SHA-256: 38c39291a032d07e3993230bdf9c1663217833e707a0c3d2e73e0b3126e260dc

Current source file:

  bytes:   2,170,037
  SHA-256: 0c5ffe2b9b9e9338105b836083e682f9dc2b8a12a07f75623a4ca1e574ef667f

Exact R65 front matter, navigation authority, native records and release reports
are under `docs/research-history/`.

CHECKING THE SOURCE
-------------------

Full source and assembly check:

  python3 tools/check-source.py \
    --assembler /path/to/vasmm68k_mot \
    --include-dir /path/to/amiga-includes/Include

Static-only check, which explicitly omits native assembly:

  python3 tools/check-source.py --static-only

The full check verifies image bytes, maintained symbol values, source models,
navigation, the R66 audio-reference boundary, release records, and all
source-only regression suites. The static check is useful for reading and
editing but does not establish a newly assembled image.

HISTORICAL DEBUG ARTIFACTS
--------------------------

The separate R35 full archive remains the debug/evidence baseline:

  filename: ikplus-amiga-source-r35.zip
  bytes:    430,637,221
  SHA-256:  b24f376b69293d8a000680b6115f888eea24e4beb17b7d4cae8ddf88a489ca76

It contains successful and failed captures, vAmiga snapshots, physical-input
recordings, observers, compact reports, and regression fixtures. R66 references
that archive but does not duplicate it or add a new emulator capture.
