# Startup artwork preparation and register contracts

R10 traces how the loaded artwork becomes the layout used by the painters.
It follows three 32,000-byte bank conversions, both fighter facings, the
background shadow-plane clear, and initialization of both fixed screens.
The evidence is the preserved instructions in
[ikplus.asm](../source/ikplus.asm), the
[annotation fragment](../disassembly/annotations/artwork-preparation.cnf),
and the reproducible [manifest](artwork-preparation.json).

These are static byte checks and bounded instruction/data models. They do
not report an emulator run, hardware timing, or a newly observed screen.
All addresses are runtime addresses; subtract `$600` for file offsets.
Ranges below exclude their end address unless stated otherwise.

## What the player sees

The prepared scene, title cards and small sprites use four bitplanes. Each
fighter pose can be selected in either facing, with its original colors
and a reflected floor shadow. Startup prepares this reusable artwork before
the normal display and interrupt tail is enabled. The normal painters and
restoration routines then consume the prepared memory layout.

## Two distinct guards

The cold-start entry at `$AC0` clears `StartupInitializedSignature` at
`$64C`. The startup comparison at `$17EA..$17F2` skips the cold work when
that longword equals `$01010202`. The skipped work includes the mirror
builder call at `$1810` and the packed-art wrapper call at `$181C`.

`ConvertPackedArtOnce` at `$1BCA` separately tests `ArtConversionDone`, a
word at `$1BC8` that is zero in the loaded image. Any nonzero word returns
immediately. On the converting path it writes `$FFFF` **before** calling
the three bank converters. `BuildMirroredFighterGraphics` at `$1CF6` has
no local done flag.

The manifest checks eight local signature/flag examples. They establish
branch choices, without demonstrating interrupted initialization or an
ordinary repeat-start path. Deliberate repeat models below explain why the
guards matter; they are not reports of a reproduced game bug.

## Four interleaved words become four scanline planes

| Bank | Loaded range | Bytes |
| --- | --- | ---: |
| `BackgroundBitmap` | `$2C5CA..$342CA` | 32,000 |
| `FishLeftSpriteStrip` and the rest of its sprite sheet | `$1CA5C..$2475C` | 32,000 |
| `TitleGraphicsSheet` | `$248CA..$2C5CA` | 32,000 |

`ConvertPackedWordsToScanlinePlanes` at `$1BF8` processes 200 rows of 160
bytes. Each stored row contains twenty groups of four words. In a group,
the words supply planes 0, 1, 2 and 3 for sixteen adjacent pixels.

For group `g` and plane `p`, the permutation of word indices is:

```text
source word 4*g + p  ->  prepared word 20*p + g
g = 0..19; p = 0..3
```

The routine scatters all eighty words into shared scratch
`$1C36..$1CD6`, then copies that complete row back to its original address.
No source word is overwritten before its row has been buffered. The model
implements the literal scratch loop, compares it with the index formula,
and applies an inverse permutation to recover every original bank byte.
It checks all 48,000 words across the three banks.

The pixel values survive; their ordering changes. Applying the same
permutation a second time does change each prepared bank. The manifest
records stored, once-converted and twice-converted hashes, together with
the exact permutation cycles. This operation rearranges words and does
not decompress an image.

| Register | Return from the row converter |
| --- | --- |
| A0, A5 | Input bank address + 32,000 |
| A1, A4 | Scratch address + 160 |
| A2 | Scratch address + 80 |
| A3 | Scratch address + 120 |
| D6.W, D7.W | `$FFFF`; incoming upper halves survive |
| D0–D5, A6 | Unchanged |

The actual banks are word aligned and do not overlap scratch. The helper
does not allocate storage or establish those preconditions itself.

## Building the opposite fighter facing

The mirror builder has three consecutive jobs:

| Content | Original range | Generated range | Transformation |
| --- | --- | --- | --- |
| 96 relative pose pointers | `$48220..$483A0` | `$57820..$579A0` | Keep zero, otherwise add `$F600` |
| 768 five-word shadow rows | `$483A0..$4A1A0` | `$579A0..$597A0` | Reverse word order and bits within each word |
| 88 nonzero packet lists | `$4A1A0..$57810` | `$597A0..$66E10` | Convert placement, reflect column and reverse plane words |

Both pointer tables resolve their relative values against `$48220`.
The eight absent pose slots, `$58..$5F`, stay zero. The generated table is
not a set of offsets relative to its own address.

For each shadow row, the first source word is written at destination byte
offset 8, then the next at 6, 4, 2 and 0. Each word is also bit reversed.
This produces an 80-pixel horizontal reflection while retaining the
original shadow storage.

The 88 packet lists contain 316 live headers and 8,880 rows. For every
header, the builder converts and stores the **normal offset first**, then
reads and masks the count with `$7F`. A zero masked count terminates the
list and emits a zero-offset/zero-count mirrored terminator. The normal
count word is not rewritten. All actual live counts are 1–74 with their
high bits clear; all 88 actual terminators are zero/zero.

This order matters for arbitrary inputs: the header offset is modified
even on the terminating iteration. Across all 65,536 possible count words,
512 have a zero low-seven-bit count. The startup test differs from the
body painters' initial whole-word count test, documented in
[fighter-painter-contracts.md](fighter-painter-contracts.md).

Each live row has three plane words. They are independently bit reversed;
their plane order remains unchanged. Header placement supplies the column
reflection. In total, the builder performs 404 normal-offset writes and
30,480 word reversals: 3,840 for shadows and 26,640 for packet pixels.
The original pixel words, shadows and pointer table are retained.

The complete generated bank is 62,960 bytes, with SHA-256:

```text
cffeb122cbbe613d6479ec7bb4828d95701f36584d4e06914d341ac9a8311378
```

All normal/prepared and mirrored per-list hashes match the retained
[pose catalog](fighter-pose-catalog.json). An independent reconstruction
using separate transform code also matched all 176 per-list hashes, all
three prepared bank hashes, and the complete generated-bank hash.

The loaded image ends at `$58E00`, while generated output ends at
`$66E10`. The latter is a RAM write extent, not an assertion that the
executable file contains those bytes. The loaded 5,600-byte prefix of the
mirror area contains 2,387 nonzero bytes, starting at `$57E24`. Its pointer
table is zero; later shadow destination storage contains the
[counted-name records](counted-name-records.md), which startup overwrites.

## Three small arithmetic helpers

### ReverseWordBits — `$1E10`

Sixteen `ROXR.W D0` / `ROXL.W D1` iterations transfer source bits through
X into a cleared accumulator. The returned D0.W is the reversed word for
either incoming X value. D0's upper word survives, and returned X is zero.
The final word move makes N/Z describe the reversed word and clears V/C.

The save/restore uses `MOVEM.W`. D1 and D2 retain their low words, but each
full register returns as the sign extension of its saved low word. Their
incoming upper halves are not preserved. This follows the Motorola
[M68000 Programmer's Reference Manual](https://www.nxp.com/docs/en/reference-manual/M68000PRM.pdf),
MOVEM, printed pages 4-128–4-129. MOVEM does not change the condition codes.
The analyzer checks all 65,536 source words with both incoming X states
and varied saved-register fixtures: 131,072 bit-reversal cases.

### ConvertFighterPacketOffset — `$1E2A`

`ANDI.L #$FFFF,D0` establishes an unsigned-word input domain. With
`q,r = divmod(D0.W,160)`, the result is `160*q + floor(r/4)`, ranging from
0 through 65,463. All 65,536 inputs map to 16,384 results, four inputs
per result. Actual stored columns 0, 8, 16, 24 and 32 become prepared byte
columns 0, 2, 4, 6 and 8. D0's upper word is zero; D1–D4 are saved and
restored as full longwords.

### MirrorFighterPacketOffset — `$1DF4`

The local `ANDI.W #$FFFF,D0` leaves the upper word intact. `DIVU` therefore
divides the **full D0.L** by 160. Actual prepared offsets are zero-extended
and have byte columns 0, 2, 4, 6 or 8. For those inputs the helper retains
the row and maps column `r` to `8-r`.

For arbitrary inputs the instruction widths matter. The multiplication
creates a longword row base, but the following subtraction and addition
affect only its low word. Word wrap does not borrow from or carry into the
stored high word. The model specifies results only when the quotient fits
16 bits, meaning unsigned D0.L is below `$A00000`; it does not assign a
numeric continuation after DIVU overflow.

| Input D0.L | Quotient | Remainder | Returned D0.L |
| --- | ---: | ---: | --- |
| `$00000020` | 0 | 32 | `$0000FFE8` |
| `$00010020` | 409 | 128 | `$0000FF28` |

Only D1.W is saved and restored. Full D1 returns as
`(quotient << 16) | entry_D1.W`. N/Z describe the restored D1.W, V/C clear,
and X retains the carry from the preceding word addition. The manifest
checks the entire zero-extended word domain plus explicit nonzero-upper
examples; it does not generalize the normal caller contract to all inputs.

## Deliberately applying mirror preparation again

The first call changes normal packet offsets in place. A deliberate second
local call therefore converts those already prepared offsets again:
230 of the 316 live offsets change, and 130 normal and 130 mirrored
offsets become odd. The original pixel words remain unchanged, so the
generated pixel words and shadows are the same. These finite data results
explain the precondition that original headers have not already been
converted. They do not prove a second call occurs during ordinary play.

## Clearing the floor and copying both backgrounds

`ClearBackgroundShadowPlane` at `$AF44` reaches the loop at `$AF60` that
clears forty bytes of plane zero, then skips the other 120 bytes in the
row. Eight iterations clear plane zero in rows 192–199: 320 bytes total.
For the actual converted background, 99 bytes change. Other planes and
rows are retained. Cold startup performs this after conversion and before
the two-screen copy.

`CopyBackgroundToBothScreens` at `$1CD6` copies 16,000 words. For each
word it first reads A0 and stores through A1 at `$78000`; it then reads
the same A0 again, stores through A2 at `$70000`, and advances A0.
The return cursors are A0=`$342CA`, A1=`$7FD00`, A2=`$77D00`.
D0.W is `$FFFF` with its incoming upper word retained; D1–D7/A3–A6 are
unchanged. The helper does not allocate memory, exchange framebuffer
pointers or clear collision masks.

Both modeled screens equal the converted and cleared 32,000-byte
background, whose SHA-256 is:

```text
16f331af435e26d29e30e430d37d8825182f87c43a662dcbd41a0709e9b464cc
```

## Reproduce the checks

```sh
python3 tools/analyze-artwork-preparation.py \
  --image /path/to/unpacked-ikplus.bin \
  --source source/ikplus.asm --check
```

Without `--check`, the tool regenerates only its JSON manifest. The input
must have the project's exact 362,496-byte length and reference SHA-256.
It checks 133 contiguous core instructions / 480 bytes, 34 support
instructions / 142 bytes, twelve literal opcode blocks and eighteen
decoded calls. Those byte anchors connect the finite models to the
preserved implementation; the models remain separate from live execution.
