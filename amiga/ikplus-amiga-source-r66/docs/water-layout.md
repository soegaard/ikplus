# Readable water tables (R17)

R17 displays **952 bytes of established water data** using the widths and
record boundaries used by their consumers. The source now shows byte wave
tables, twelve-byte shape rows, four-longword reflection records, parallel
shoreline arrays, foam offset words and byte drift steps directly.

This is a representation pass over the exact tables already audited in
[water-runtime-contracts.md](water-runtime-contracts.md). It introduces no
new routine, pointer table or semantic label. The R12 runtime catalog remains
the evidence for phase arithmetic, painting operations and service ordering.

The reproducible layout is in [water-layout.json](water-layout.json), with
[analyze-water-layout.py](../tools/analyze-water-layout.py),
[format-water-data.py](../tools/format-water-data.py) and the
[annotation overlay](../disassembly/annotations/water-layout.cnf).

## What the player sees

The sun's reflection changes shape by row. Shoreline points and small foam
marks use related phase masks at different positions. Different row seeds,
the oscillation table and the drift corrections create related but offset
changes across the water.

The new formatting makes those data choices visible in the listing. It does
not alter update timing, drawing rules, colors, table values or the number
of bytes emitted. The existing runtime guide distinguishes the direct phase
parity gate from the surrounding interrupt-service gates; no measured frame
rate is assigned here.

## The five source spans

Addresses are runtime addresses. The loaded image begins at `$600`; range
ends in this table are exclusive.

| Extent | Bytes | Established representation |
| --- | ---: | --- |
| `$18A04..$18A1E` | 26 | Phase seed bytes |
| `$18A60..$18C42` | 482 | Oscillation, masks, row bases, shape rows and reflection records |
| `$18D56..$18DC2` | 108 | Eighteen destination longwords and eighteen mask-index words |
| `$18E04..$18F44` | 320 | Three foam tables containing 64, 32 and 64 words |
| `$19190..$191A0` | 16 | Byte drift additions |
| **Total** | **952** | Thirteen original tables, displayed in 102 canonical data rows |

CPU instruction addresses and encodings remain unchanged. Framebuffer-relative
offsets stay numeric data; they are not reclassified as CPU code pointers.

## Byte tables and the twenty-one-row view

`WaterInitialPhases` physically holds 26 bytes. Initialization at `$18A1E`
sets the DBF counter to 20 and copies indices 20 down to 0, so it consumes
21 bytes. The source now separates those seeds from the **five stored tail
bytes at `$18A19..$18A1D`**.

The 32-byte oscillation table at `$18A60` produces values 0..11. The nine
low-bit masks at `$18A80` and nine high-bit masks at `$18A89` are displayed as
byte arrays. Each array represents zero through eight set bits. They are
bit reversals of one another; their data is unchanged.

The consumed first 21 bytes of `WaterLookupRowOffsets` equal `12 * row`.
The remaining **three stored bytes at `$18AA7..$18AA9`** are shown separately.
`WaterRowShapeVariants` is displayed as **22 rows of twelve bytes**, one
row per line. The first 21 rows are within the established phase consumer;
the final **twelve-byte row at `$18BA6..$18BB1`** is retained as a stored tail.
The largest ordinary shape index is 251: row 20's offset 240 plus oscillation
value 11.

These three tails total 20 bytes. “Stored tail” means outside the particular
bounded consumer just described. It does not establish that arbitrary
computed accesses or unknown code can never read those bytes.

## Reflection records

`ReflectionMaskPatterns` at `$18BB2` contains **nine 16-byte records**. Each
record is now one `DC.L` row with four values in their exact order:

1. Plane 2, left longword.
2. Plane 2, right longword.
3. Plane 3, left longword.
4. Plane 3, right longword.

The consumer at `$18D14` through `$18D26` copies these values to the two
adjacent longwords in each of those planes. The separate plane-0 and plane-1
writes, row stride and final stencil remain documented in the runtime guide.
The values shown here are bit patterns, not addresses or a complete palette.

## Parallel shoreline tables

The source preserves the two physical arrays. Each destination at `$18D56`
is shown as its own longword row; each corresponding index at `$18D9E` is
shown as a word row. Both rows carry the same site number, 0..17, so their
relationship can be read without mentally splitting packed longwords.

Destination comments give the plane-0 row and byte column implied by the
160-byte row stride and 40-byte plane stride. Index comments identify the
primary or secondary mask row. The first ten sites select the primary array;
the other eight select the adjacent secondary array.

The consumer reads the destination longword at `$18DDC` and the word index
at `$18DE0`. The original 18-entry traversal and its drawing operations are
unchanged. The two arrays have not been rearranged into interleaved records.

## Foam and drift widths

The foam tables contain **160 words in total**. Displaying their actual word
width makes each candidate flat byte offset visible. All stored words are
nonnegative under signed-word interpretation. The paired painter uses both
the stored offset and its `NEG.W` result with separate fixed framebuffer
anchors; that relationship does not turn the stored table into signed X/Y
coordinate pairs.

The sixteen entries at `$19190` are **bytes**. Drift selects one byte, adds
it to a phase and reduces the result modulo 32. Values such as `$1F` therefore
act as minus one modulo 32. They remain encoded byte values in the source,
without inventing a word table or changing their arithmetic interpretation.

## Reproduction and preservation

After building the source with [verify.py](../tools/verify.py), run:

```sh
python3 tools/analyze-water-layout.py \
  --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/format-water-data.py source/ikplus.asm \
  --original build/reconstructed.bin --check
```

The analyzer pins the full reference image and the retained R12 catalog.
It checks **265 instructions in the seven core and four supporting spans**,
all 38 literal opcode anchors, the 13 table byte ranges and their widths.
It then independently reconstructs the displayed rows, stored-tail boundaries,
reflection field order and shoreline pairings. Omitting its `--check` updates
only the layout JSON.

The formatter accepts supported numeric/symbol data expressions, checks every
emitted value against the original image, and checks all label positions and
span boundaries before writing. Labels and meaningful comments retain their
byte offsets. Mechanical disassembler data comments become record comments.
A meaningful marker inside a scalar field is rejected, and changed bytes,
unsupported expressions or missing boundaries fail before the single write.

Normal repeated formatting is idempotent; `--check` is read-only. Both LF and
CRLF source line endings are preserved. Full assembly and whole-image byte
comparison remain the final independent preservation check. This work does
not include an emulator run, a new observed screen sequence or timing capture.
