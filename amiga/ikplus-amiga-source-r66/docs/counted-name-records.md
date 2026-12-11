# Loaded counted-name records (R10)

The loaded image contains **131 structured counted-name records** in
`[$57E1A,$58DF4)`. R10 presents their original link-like fields, values,
metadata, counted names and alignment bytes as readable DATA directives.
The structure supports a record interpretation, but the producer, metadata
meanings and relationship of the stored values to IK+ code addresses remain
unproven. **None of the stored names is assigned to a game routine.**

The evidence is the original pinned image, the
[reproducible manifest](counted-name-records.json), and the
[formatter/extractor](../tools/format-counted-name-records.py). The
[annotation fragment](../disassembly/annotations/counted-name-records.cnf)
adds only `LoadedCountedNameRecords` at `$57E1A` and
`LoadedCountedNameTail` at `$58DF4`; it declares no CODE range.

## What the player sees

These loaded bytes occupy part of `MirroredFighterShadowRows`, whose
destination begins at `$579A0`. Startup overwrites that bank with mirrored
floor-shadow rows before normal shadow painting uses it. Consequently the
loaded names are not initialized shadow pixels or evidence of text shown
to the player. The startup writes and their bounds are documented in
[artwork-preparation.md](artwork-preparation.md).

This change improves the preserved source listing. It changes neither the
loaded bytes nor the startup transformation.

## How the data is represented

The complete record span has **4,058 bytes**. Its first ten bytes are zero;
the first nonzero byte is at `$57E24`. Counting those preceding zeros is
necessary to recover the first record's complete observed header.

| Offset within a record | Width | Observed field |
| --- | ---: | --- |
| `+0` | 4 bytes | First big-endian link-like longword |
| `+4` | 4 bytes | Second big-endian link-like longword |
| `+8` | 4 bytes | Big-endian stored value; no game-address interpretation is substituted |
| `+12..+21` | 10 bytes | Opaque metadata, preserved byte for byte |
| `+22` | 1 byte | Observed counted-payload length `n` |
| `+23..+22+n` | `n` bytes | Exact counted name bytes |
| Following the payload | 0 or 1 byte | Original alignment byte, when required to reach an even record size |

The next record begins after `round_up_to_even(23+n)` bytes. All 131
records parse consecutively under that rule, ending exactly at `$58DF4`.
The manifest stores each complete record's raw bytes and hash, each field,
the exact payload bytes and the separate alignment bytes.

Across the records there are **986 counted payload bytes** and **59
alignment bytes**. Of those alignment bytes, **42 are nonzero**. They are
not normalized to zero or appended to the visible name. For example, a
printable byte after a counted name can belong to alignment rather than
the name itself.

### The first name is exactly fifteen bytes

At `$57E30`, the count byte is `$0F`. The payload at `$57E31` is:

```text
45 4E 43 4F 44 45 53 45 43 54 4F 52 5F 53 54
 E  N  C  O  D  E  S  E  C  T  O  R  _  S  T
```

Those are all fifteen bytes of `ENCODESECTOR_ST`; there is no counted NUL
or inferred terminator. The current 131 payloads contain zero NUL bytes,
and their lengths range from 3 to 15. The formatter nevertheless works
from the byte count and raw payload, not a string-length or terminator
assumption. It quotes plain letters, digits and underscore; other payload
bytes would remain numeric `DC.B` operands.

### Metadata patterns are observations, not a decoded type system

For 130 records, bytes `+12..+14` are `$40,$01,$FF`. Their stored values are
nondecreasing from `$5B0` through `$146C`; `MYOTHER` and `MYNMI` share value
`$E7C`. The sole different triple is `$40,$02,$FF` in the `SYSBASE` record,
whose value is 4. Byte `+15` varies, while `+16..+21` are six zeros in every
record.

These regularities are retained in the manifest. They do not establish
flag meanings, an assembler/debugger format, a producer, or the provenance
of this data. The source emits all ten metadata bytes literally.

## Evidence for linked counted-name records

The two link-like fields contain **157 nonzero values**, all distinct.
Subtracting **`$249AD0`** from them places **104** exactly on the starts of
other included records. The remaining **53** fall after the included
record range under that same interpretation.

The extractor derives the strongest alignment candidate by comparing every
nonzero link with every included record start. This bias has 104 matches;
the next candidate has 34. The bias is therefore supported by the layout,
rather than selected from a single convenient example.

The locally mapped links also satisfy an ordering rule:

* The first link leads to a lower key.
* The second link leads to a higher key.
* Keys compare **counted byte length first, then the counted bytes**.

All 104 immediate links satisfy that rule. The audit additionally checks
246 locally reachable ancestor/descendant relationships against the
ancestor's bound and finds no cycles in the included graph. Ordinary
alphabetical ordering alone would be insufficient; the leading length is
part of the supported ordering.

This is strong evidence for a fragment of counted-name records with
binary-tree-like links. The 53 outside targets are not inspected or
reconstructed. The candidate bias relates the **link fields to record
positions**; it is not a demonstrated relocation of the separate stored
value fields into IK+ code.

## Why the names do not become executable symbols

The names and complete nonzero link longwords have no other occurrences in
the loaded image outside this record span. More importantly, treating the
stored values directly as current runtime addresses does not identify the
named functions. Two byte-pinned counterexamples are:

| Stored name | Stored value | Actual instruction at that current image address |
| --- | --- | --- |
| `SCANKEY` | `$F9E` | `CLR.W CopperAudioPhase`, inside VBlank service |
| `CLEARSCREEN` | `$11F6` | `MOVE.B #$32,FightSecondCountdown.W` |

The first stored value, `$5B0`, is below the image's `$600` load origin.
Neither the record order nor the link bias establishes a consistent
alternative address mapping. These observations prevent a direct naming
claim; they do not prove that no historical relationship could exist.

The formatter therefore keeps every link and stored value numeric. It
creates no label named after a counted payload and makes no new executable
entry claim. The original load bytes remain distinct from the runtime
shadow data that startup generates in the same storage.

## The final twelve bytes remain outside the parse

`LoadedCountedNameTail` marks `[$58DF4,$58E00)`, exactly twelve bytes:

```text
00 00 00 00 08 46 43 4F 4C 4E 4F 33
```

They comprise four zeros, `$08` and the seven bytes `FCOLNO3`. The complete
record parse ends before them. No missing byte, terminator or additional
record is synthesized. The formatter verifies these twelve bytes against
the image and leaves their existing directives, labels and following
source text unchanged.

## Reproduction and pipeline usage

Generate the source with the two data labels from
`counted-name-records.cnf` before running the formatter. The normal pipeline
command follows the other table formatters' positional-source convention:

```sh
python3 tools/format-counted-name-records.py source/ikplus.asm --original build/reconstructed.bin
```

`--image` is an alias of `--original`. Both require the known 362,496-byte
image with SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.

To verify the manifest and structural evidence without modifying files:

```sh
python3 tools/format-counted-name-records.py --image build/reconstructed.bin --check
```

Supplying the source to `--check` also checks its record bytes, final tail,
labels/banners and canonical formatting. A byte-valid source that still
needs formatting is reported without being written:

```sh
python3 tools/format-counted-name-records.py source/ikplus.asm --original build/reconstructed.bin --check
```

To regenerate only the deterministic manifest directly from the pinned
image, omit the source argument:

```sh
python3 tools/format-counted-name-records.py --image build/reconstructed.bin --write-manifest
```

Before any source write, the tool derives and verifies the image evidence,
compares the full manifest, parses the existing source's literal `DC`/`DS`
bytes, and checks both bounded regions against the original image. It
retains every standalone comment/banner and label at its original address,
splitting emitted data rows if a retained marker falls within a field.
It then reparses its output, checks bytes and retained markers, verifies
that all source labels and surrounding text survive, and checks a second
formatting pass for idempotence. Only then can it write the source.

Temporary-copy validation also exercised an interior label at an odd data
address, a preserved interior banner, quoted/numeric byte round-trips, and
rejection before writing for altered record bytes, unsupported expressions,
altered tail bytes and an altered manifest. The final source passed the
project's assembly and whole-image byte comparison as well as this tool's
read-only source check. These checks establish preservation and the stated
local structure; they do not identify the original producer or recover
author routine names.
