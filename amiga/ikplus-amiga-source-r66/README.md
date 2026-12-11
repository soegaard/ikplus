# International Karate Plus — annotated Amiga 68000 source

This package contains a readable, byte-preserving reconstruction of the
unpacked Amiga *International Karate Plus* program. The complete program and
stored data are in **[source/ikplus.asm](source/ikplus.asm)**. Names and
explanations are reconstructed; this is not recovered author source.

**Source edition:** R66 — 10 November 2026, 22:19 CET  
**`source/ikplus.asm` SHA-256:** `0c5ffe2b9b9e9338105b836083e682f9dc2b8a12a07f75623a4ca1e574ef667f`

## Start here

The main entry point is the **[reference and navigation guide](docs/reference-guide.md)**.
It explains the evidence levels and links the final reference material:

- **[Reading routes](docs/reading-routes.md)** gives eight short paths for
  orientation, fight updates, display publication, title/scenery, both bonus
  games, data auditing, release verification, and sound design.
- **[Ball/shield bonus sound design](docs/ball-shield-sound-design.md)**
  explains how contact, cooldowns, pitch and AUD3 ownership become audible
  feedback.
- **[Subsystem map](docs/subsystem-map.md)** connects 17 major subsystems to 92
  exact source landmarks and their detailed chapters.
- **[Glossary](docs/glossary.md)** defines 51 terms and states which nearby
  concepts must remain separate.
- **[Data-layout index](docs/data-layout-index.md)** combines 12 important
  physical ranges with the 31 cataloged static tables.
- **[Landmark index](docs/landmark-index.tsv)** is a machine-readable table of
  labels, addresses, source lines, roles, and primary guides.

The source stays in original address order. The navigation layer supplies a
logical reading order without moving code or data. The older
**[reader's guide](docs/readers-guide.md)** remains a compact orientation page.
For exhaustive lookup, use the [address map](docs/address-map.md),
[subroutine index](docs/subroutine-index.md),
[control-flow index](docs/control-flow-index.md), and
[symbol index](docs/symbol-index.tsv).

## What R66 changes

R66 incorporates the human/audio analysis of the ball-and-shield bonus into the
maintained reference. The new
[ball/shield bonus sound design](docs/ball-shield-sound-design.md) chapter
separates code-established request behavior from perceptual descriptions of the
six extracted samples used by that mode.

The chapter documents:

- silent shield control and silent successful completion;
- ordinary `$0F` shield clangs and kind-7 `$0B` bonks;
- throttled `$03` floor bounces;
- the first-hit `$11` thwack followed by directional `$0D/$0E` reactions;
- the predictably silent first landing of the falling shield;
- later post-failure contacts becoming generic bonks;
- the mode-5 pitch rise and temporary removal of music voice 3 from AUD3;
- the exact limits caused by overwriteable request latches.

The separate 27-member listening package is not copied into this source
archive. Its identity is recorded in
[docs/ball-shield-audio-evidence.json](docs/ball-shield-audio-evidence.json):

```text
filename: ikplus-ball-shield-audio-analysis.zip
bytes:    1,191,064
SHA-256:  c507a655d75e615a7e607b0abf48d6d601925bdf3ee63d7bf4c53afb20446ee7
```

The navigation layer now has eight reading routes and links the new chapter
from both the ball/shield and audio subsystems. R66 repeats the native assembly
check after changing only the source-edition comment line. The output remains
exactly 362,496 bytes with SHA-256:

```text
009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d
```

R66 changes reader documentation, navigation metadata, validation tools, tests,
release metadata, and the source-edition line in generated front matter. It
does **not** change an instruction, operand, maintained label value, stored game
byte, inline address comment, code/data boundary, or any of the 1,873
maintained body-comment anchors. The non-comment identity remains:

```text
39240 lines
38c39291a032d07e3993230bdf9c1663217833e707a0c3d2e73e0b3126e260dc
```

Exact R65 front matter, navigation metadata, native records, and release
reports are preserved under
[docs/research-history](docs/research-history/). No emulator capture or raw
audio file is added to this archive.

## Source identity

The listing represents a **362,496-byte unpacked image** loaded at `$00000600`.
The maintained inventory has 2,685 runtime-address names, 39 local assembly
constants, and ten selected include constants. A named address can be an
internal stage or data item; it is not automatically a callable subroutine.
Read [current status and limits](docs/current-status.md) before treating a
reconstructed name as proof of the original author's intent.

## Assemble and check

Use Python 3, vasm's Motorola-syntax 68000 assembler (`vasmm68k_mot`), and an
external checkout of `meithecatte/amiga-includes`. The established include
revision is:

```text
899280c5bf164b439f0c025fb9fd5886bc83ccb5
```

Run the complete source and native assembly check:

```sh
python3 tools/check-source.py \
  --assembler /path/to/vasmm68k_mot \
  --include-dir /path/to/amiga-includes/Include
```

This check assembles the complete image, verifies its length and SHA-256, and
checks maintained label and constant values from the assembler listing. It does
not require emulator snapshots or raw traces.

To run only the explicit weaker static tier:

```sh
python3 tools/check-source.py --static-only
```

To invoke the assembler directly:

```sh
vasmm68k_mot -no-opt -Fbin \
  -I/path/to/amiga-includes/Include \
  -o ikplus-reassembled.bin source/ikplus.asm
```

The output is an unpacked program image, not a bootable ADF.
`tools/verify.py` accepts `--original /path/to/unpacked-ikplus.bin` for a direct
byte comparison with an independently supplied original. The R66 validation
did not receive such a file; it established the exact known length-and-hash
identity instead.

## Source regeneration and historical evidence

The shipped assembly is complete. IRA and a retail image are required only to
regenerate it from an independently supplied unpacked program:

```sh
python3 tools/regenerate.py \
  --original /path/to/unpacked-ikplus.bin \
  --ira /path/to/ira \
  --assembler /path/to/vasmm68k_mot \
  --include-dir /path/to/amiga-includes/Include
```

The source package deliberately omits raw machine snapshots, ADF files, capture
streams, and large evidence-dependent fixtures. The unchanged **R35 full
archive** remains the historical debug/evidence package. Its identity and
contents are recorded in [docs/evidence-baseline.json](docs/evidence-baseline.json)
and [README-RESEARCH-HISTORY-R35.md](README-RESEARCH-HISTORY-R35.md).
The source package adds no emulator capture and does not rerun the historical
replay suite.

See [README-SOURCE-BUNDLE.txt](README-SOURCE-BUNDLE.txt) for the exact package
boundary.
