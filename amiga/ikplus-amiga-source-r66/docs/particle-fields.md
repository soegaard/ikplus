# Named title-particle fields, counts and Q6 shifts (R18)

The three title-particle routines now use **ten named constants in eighteen
existing instruction operands**. Six constants describe the word fields in
each record; the others describe its twelve-byte stride, the full and leading
record counts, and the six fractional coordinate bits. The original opcodes,
addressing modes and instruction sizes are preserved.

The complete behavior remains documented in
[title-particle-contracts.md](title-particle-contracts.md). This pass connects
the already established layout to the instructions that use it. The new
[manifest](particle-fields.json), [analyzer](../tools/analyze-particle-fields.py),
[normalizer](../tools/normalize-particle-fields.py) and
[annotation fragment](../disassembly/annotations/particle-fields.cnf) make
that presentation reproducible.

## What the player sees

The title point effect moves points inside the central title region. Each
record remembers the mask and byte displacement of its previous plane-three
pixel. The painter erases that remembered bit, decides whether the record
should move, then steps and draws it. Later title stages restrict movement
to the first 25 records and can retain trails.

The pass retains the exact ordering and arithmetic described by the R11
audit. It adds no visual observation, timing claim or new particle behavior.
In particular, a later record can still erase a pixel drawn by an earlier
record; there is no new background save or pixel-ownership mechanism.

## How the data is represented

The work area at `$312C..$3F3C` contains **300 records of twelve bytes**.
The saved image contains zeros there. The initializer constructs the records
at runtime, using six successive word stores.

| Offset | Bytes | Constant | Meaning |
| ---: | ---: | --- | --- |
| 0 | 2 | `TitleParticleXQ6` | X coordinate in Q6 units |
| 2 | 2 | `TitleParticleYQ6` | Y coordinate in Q6 units |
| 4 | 2 | `TitleParticleVelocityX` | Signed word increment for X |
| 6 | 2 | `TitleParticleVelocityY` | Signed word increment for Y |
| 8 | 2 | `TitleParticlePreviousMask` | Previous sixteen-bit pixel mask |
| 10 | 2 | `TitleParticlePreviousOffset` | Previous byte displacement from `$70078` |

`TitleParticleSize` is 12. `TitleParticleCount` is 300, and
`TitleParticleLeadingCount` is 25. `TitleParticleFractionBits` is 6, so
64 coordinate units equal one pixel.

These are reconstruction constants, separate from runtime-address labels.
The previous offset is a signed word index measured in bytes; the painter
uses it to address a **word** in the framebuffer. It is neither an absolute
pointer nor a copy of the old pixel's color.

### The record base changes between routines

The initializer and painter use A0 as the particle-record pointer. The
redirection routine uses A1 for that purpose. In the direction-table arm,
A0 instead points into a table of velocity pairs. The revised operands
therefore read:

```asm
MOVE.W  (0,A0,D0.W),(TitleParticleVelocityX,A1)
MOVE.W  (2,A0,D0.W),(TitleParticleVelocityY,A1)
LEA     (TitleParticleSize,A1),A1
```

The source's indexed reads at `A0+0` and `A0+2` remain numeric because they
belong to a direction-table pair. Giving them particle-record field names
would obscure the two different representations in this instruction pair.

### Sequential stores and MOVEM keep their original forms

The initializer does not use explicit field displacements. It writes
X, Y, X increment, Y increment, zero mask and zero offset through six
`(A0)+` operands. Each word store advances A0 by two bytes. After the six
stores, A0 points at the next twelve-byte record.

The painter loads all six words with:

```asm
MOVEM.W (A0),D0-D5
```

This load sign-extends each word into its data register. After stepping, the
painter commits only X, Y and the two increments with
`MOVEM.W D0-D3,(A0)`. It then computes and stores the new mask and byte
offset separately:

```asm
MOVE.W  D4,(TitleParticlePreviousMask,A0)
MOVE.W  D1,(TitleParticlePreviousOffset,A0)
LEA     (TitleParticleSize,A0),A0
```

The postincrement and indirect `MOVEM` encodings remain unchanged. The X
and Y constants document the complete layout even though no original
instruction spells those fields as separate displacement operands.

## Counts describe the actual descending loops

The full initializer and painter load D7 with:

```asm
MOVE.W  #TitleParticleCount-1,D7
```

The initial value is still 299. A body-first `DBF` loop therefore visits
records 0 through 299. Both redirection arms similarly use
`#TitleParticleLeadingCount-1`, still 24, to visit exactly records 0 through
24.

The painter identifies its leading group with a descending-counter test:

```asm
CMPI.W  #TitleParticleCount-TitleParticleLeadingCount,D7
```

The expression is 275. At record index `i`, D7 is `299-i`; the comparison
selects the first 25 records when `D7 >= 275`. The subsequent branch and its
signed comparison are unchanged.

The separate **timer** comparison with literal 300 stays a timer comparison.
Its numerical equality with the particle count does not establish a shared
parameter. Other timer thresholds, rejection constants and bounds retain
their established meanings and original operands.

## Q6 conversion stays a word operation

The two coordinate-to-pixel shifts now use
`LSR.W #TitleParticleFractionBits,D0` and the equivalent D1 instruction.
Their encoded shift count is still six. These are logical **word** shifts
after the coordinate stepping and boundary checks; the source does not
replace signed velocity arithmetic with unsigned arithmetic or a different
fixed-point format.

## Evidence and preservation

The analyzer pins the complete loaded-image hash, the retained R11 particle
catalog, and **133 instructions / 452 bytes in three complete bodies**.
It checks the raw displacement extensions, count immediates and encoded
shift counts against the new expressions. It separately records the six
initializer postincrements and both `MOVEM` memory footprints.

The normalizer accepts the original operands or their verified canonical
expressions. It changes only the eighteen selected operands and inserts one
delimited equate block before `ORG $600`. An existing valid block retains
its comments and whitespace. Missing or duplicated instructions, changed
operands, incomplete or altered constants, and reserved-name redefinitions
outside the block fail before writing. Both LF and CRLF files are supported.

After building the complete source, run:

```sh
python3 tools/analyze-particle-fields.py \
  --image build/reconstructed.bin --source source/ikplus.asm \
  --listing build/reconstructed.lst --check
python3 tools/normalize-particle-fields.py source/ikplus.asm \
  --original build/reconstructed.bin --check
```

The optional assembler listing checks all ten constant values. Omitting the
analyzer's `--check` updates only `particle-fields.json`. The normalizer's
`--check` is read-only. Full-source reassembly remains the independent check
that the readable operands emit every original byte. The retained R11 checker
continues to reproduce its original manifest from the transformed listing.
