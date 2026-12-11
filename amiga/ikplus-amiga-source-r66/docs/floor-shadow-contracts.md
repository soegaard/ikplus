# Floor shadows: clearing, composition and outward pixel shifts

R14 follows all instructions from the shadow-clear entries at `$AF44` through
the end of `FilterFloorShadowEdges` at `$B706`. The largest new result is an
exact explanation of the long unrolled filter: it shifts nested left and right
parts of the bottom shadow rows outward, repeating the inner boundary pixel
of each part. It operates on bit positions and leaves a central band unchanged.

The [assembly](../source/ikplus.asm),
[annotation fragment](../disassembly/annotations/floor-shadow-contracts.cnf),
[manifest](floor-shadow-contracts.json) and
[analyzer](../tools/analyze-floor-shadow-contracts.py) preserve the evidence.
All addresses are Amiga runtime addresses; subtract `$600` for a loaded-image
byte offset. Names are descriptive reconstruction names.

The earlier [fighter-painter audit](fighter-painter-contracts.md) established
the body-to-shadow calls, caller coordinates and stored artwork population.
The [artwork-preparation audit](artwork-preparation.md) established startup's
mirror construction and background-plane clear. This pass retains those
results, executes the complete shadow entries, and adds the filter's exact
pixel maps, access order and register contracts.

## What the player sees

Each fighter can add an eight-row floor-shadow mask below its body. Its shape
depends on the current pose and facing. Painting combines shadow bits already
present in the destination. A separate clear removes the previous drawing
buffer's bottom plane-zero contents, and a separate filter reshapes the sides
of the accumulated shadow image.

The filter's outermost displacement increases toward the bottom: one pixel
in row 193, then three, five, six, seven, eight and nine pixels through row 199.
The effect is spatial. The routine contains no local timing or mode test, and
another executed call applies the deformation again to its current input.
These statements follow from pixel reconstruction, not a new game capture or
measurement of frame timing.

## Three different operations and their footprints

| Entry or operation | Input | Memory contract |
|---|---|---|
| `$AF44`, `ClearBackgroundShadowPlane` | Fixed base `$2C5CA` | Select background, call the shared clear, return |
| `$AF52`, `ClearDrawingShadowPlane` | One read of `DrawFramebufferPtr` | Fall through to the same clear |
| `$AF56`, `ClearBitmapShadowPlane` | A0 bitmap base | Clear 40 bytes in each of rows 192–199: 80 longword stores, 320 distinct bytes |
| `$AF7E`, `DrawFighterFloorShadow` | Pose/facing arguments plus A5 anchor and D7 phase | Eight rows; ten word OR operations per row access six adjacent words: 80 word stores, 96 distinct bytes |
| `$B00A`, `FilterFloorShadowEdges` | Two separate reads of `DrawFramebufferPtr` | 372 word stores across 118 distinct words: 236 distinct bytes in the supplied fixed-buffer cases |

The clear and filter use four-plane interleaved bitmap addresses: 40 bytes per
plane, 160 bytes per scanline. Their fixed offsets select plane zero. The clear
touches rows 192–199; the filter starts at row 193. The painter instead accepts
an already computed anchor and has no clipping check. Arbitrary anchors can
make its flat six-word footprint cross a plane or scanline boundary.

All zero-word painter and filter operations still perform their encoded
memory accesses. A zero contribution does not remove a read or store from
the instruction trace.

## How the shadow artwork is represented

The normal bank is `$483A0..$4A1A0`: **96 slots of 80 bytes**, each containing
eight rows of five big-endian words. A row is 80 one-bit pixels. Seventy-five
slots have nonzero bits. Ten otherwise drawable body poses have empty shadow
artwork: `$16`, `$17`, `$1F`, `$29`, `$42..$45`, `$49` and `$4A`.

Startup constructs the mirror at `$579A0..$597A0` by reversing each row's word
order and reversing every word's bits. Equivalently, each prepared 80-bit row
is the horizontal reverse of the original row. The manifest includes hashes
for both banks and each pose. The mirror hash describes prepared runtime
memory; it does not reinterpret loaded bytes at those addresses as a ready
mirror bank.

### Pose, facing and mode selection

The first instruction compares the `GameMode` byte with 8. Equality returns
before normalizing the arguments, selecting a bank, reading artwork or
writing the destination. All general registers are retained on that path.

For other mode bytes, the helper applies `ANDI.W #$FF` to D0 and D1. These
instructions keep the low argument byte while retaining the register's high
word. `MULU #80,D0` then replaces D0.L with the unsigned slot offset. Its
largest raw-byte result is 20,400, so the following signed D0.W index is still
nonnegative.

The low facing byte selects normal data when zero and prepared mirrored data
when nonzero. It is not restricted locally to values zero and one. Likewise,
the pose selector admits all byte values even though the declared bank has
96 slots. The raw-selector checks stop before artwork reads outside those
slots; they do not claim that such indices are valid ordinary animation poses.

## The painter's two sets of word stores

Every row clears D0–D4 with `MOVEQ #0`, then reads its five source words. The
clears establish full zero extension before the 32-bit rotations. Each
`ROR.L D7,Dn` uses the low six bits of D7 as its count. The body painters supply
the even phases `0,2,...,14`; the helper itself retains 68000 rotation behavior
for other count classes.

The first five `OR.W` instructions merge the rotated low words into destination
words 0–4. The five `SWAP` instructions exchange each register's halves; the
second five ORs merge the spill words into destination words 1–5. The two
contributions to each overlapping destination word accumulate through OR.
For caller-produced phases this is the 80-bit row shifted right within a
96-bit local footprint, combined with existing destination bits.

The first destination is `A5+$3C00`, and each subsequent row advances by 160
bytes. D6.W is set to seven, giving eight body-first loop iterations. There
is no opacity-based background clear, restoration-list append, or collision
mask store in this helper.

### Caller coordinates and flat addresses

The fixed body painters establish:

```text
phase = 2*(X & 7)
A5 = DrawFramebufferPtr + $3BFC + ((X & $F8) >> 2)
first_shadow_destination = A5 + $3C00
```

`$3BFC` is `96*160-4`. The shadow destination therefore begins at nominal row
192 with the same four-byte left correction used by the body. The six-word
footprint is an actual sequence of addresses, with no local boundary check.
The manifest supplies complete traces for all 256 raw X bytes and gives
representative crossing addresses. These are local coordinate contracts;
ordinary game positioning remains subject to its separate control rules.

## The filter: ordered prefixes and mirrored suffixes

The left pass samples `DrawFramebufferPtr` at `$B00A` and starts from that
base plus 30,898: row 193, byte 18. Negative word displacements address a
prefix of the row. At each prefix boundary, it performs:

1. Read the rightmost word into D0.W.
2. Shift D0.W right logically once, putting the original low bit into X.
3. `ROXL.W` that same memory word, then each preceding word toward byte zero.

The rightmost pixel is consequently repeated. At the pixel-list level a
prefix `[a,b,c,d]` becomes `[b,c,d,d]`: one position toward the left edge,
with the inner boundary retained. Each new chain seeds X afresh, so it does
not inherit carry from the preceding chain or the caller.

The right pass uses `ASR` on the leftmost word of a suffix, then `ROXR.W`
through each later word. Arithmetic shift repeats that word's high bit at
the inner boundary. A suffix `[a,b,c,d]` becomes `[a,a,b,c]`. Its width and
ordering mirror the corresponding left prefix.

| Bitmap row | Ordered prefix/suffix widths in pixels | Number of shifts at the outermost pixel | Untouched central band |
|---:|---|---:|---|
| 192 | None | 0 | All 320 pixels |
| 193 | 112 | 1 | X 112–207, 96 pixels |
| 194 | 128, 64, 16 | 3 | X 128–191, 64 pixels |
| 195 | 128, 96, 64, 32, 16 | 5 | X 128–191, 64 pixels |
| 196 | 144, 112, 80, 48, 32, 16 | 6 | X 144–175, 32 pixels |
| 197 | 144, 128, 96, 80, 48, 32, 16 | 7 | X 144–175, 32 pixels |
| 198 | 144, 128, 112, 80, 64, 48, 32, 16 | 8 | X 144–175, 32 pixels |
| 199 | 144, 128, 112, 96, 80, 64, 48, 32, 16 | 9 | X 144–175, 32 pixels |

Widths are applied in the listed order to the results of earlier operations.
For example, row 194 first shifts its full 128-pixel prefix, then its 64-pixel
prefix, then its 16-pixel prefix. Replacing that sequence with independent
reads of the original row would produce a different image at the boundaries.

There are 39 chains in each half. The left half uses 186 `ROXL.W` operations.
The right half uses 39 arithmetic word shifts and 147 `ROXR.W` operations.
Thus the preserved source contains **333 memory rotates**, but the complete
filter performs **372 word writes**. Its 411 word reads include the 39 extra
left seed reads. Two additional longword reads fetch the drawing pointers.

The manifest records every chain's instruction address and word offsets,
and maps each of the 320 output pixels in every row 192–199 to its input pixel.
The maps are horizontally symmetric when both passes address the same image.

### The two pointer reads are distinct

At `$B3FC`, the right pass reads `DrawFramebufferPtr` again. It does not reuse
the left pass's original pointer. With supplied values `$70000` then `$78000`,
the left part is changed in the first buffer and the right part in the second.
The opposite pair reverses those destinations. All four fixed-buffer pairs
are included in the bounded checks.

A stable pointer makes the two halves a single symmetric transformation of
one framebuffer. Treating pointer stability as an assumption is necessary:
this local routine does not enforce it. The supplied unequal-pointer traces
do not establish that a corresponding live interrupt race occurs.

## Registers and flags

| Path | Result |
|---|---|
| Shared clear | D0.L=0; D1 high word retained, low word `$FFFF`; A0=selected base+32,000; other general registers and X retained; N/Z/V/C=`0,1,0,0` |
| Mode-8 painter return | All general registers and X retained; N/Z/V/C=`0,1,0,0` from the comparison |
| Admitted painter | D0–D4 contain swapped rotated words from the last source row; D6 high word retained, low word `$FFFF`; A0=selected source+80; A1=first destination+1,280 |
| Painter preservation | D5, D7 and A2–A6 retained in full; X retained; N/Z/V/C come from the final destination-word OR |
| Filter | D0 high word retained; low word is the final left seed shifted right logically; A0=second sampled base+31,860; D1–D7 and A1–A6 retained |
| Filter flags | The final arithmetic shift at `$B700` determines X/N/Z/V/C; its outgoing low bit becomes X and C, V is zero, and N/Z describe the shifted word |

The routines do not define a uniform Boolean return value. Their caller's
body-painter preservation contract remains separate from these local entries.

## Reproduction and bounded evidence

```sh
python3 tools/analyze-floor-shadow-contracts.py \
  --image /path/to/unpacked-ikplus.bin \
  --source source/ikplus.asm --check
```

The checker pins the full reference image and three complete primary spans:
**532 instructions / 1,986 bytes**. It independently decodes their restricted
opcode subset and checks every covered source mnemonic, byte sequence and
instruction boundary, rejecting extra interior instructions. A further 22
literal instructions, totaling 90 bytes, establish caller coordinates,
pose/facing loads, shadow calls and the clear wrapper relationship.

The instruction evaluator is compared with separately expressed field and
pixel-list models. The principal domains are:

| Check | Supplied cases |
|---|---:|
| Complete background/drawing/direct clear entries | 24 |
| Raw pose/facing selection prefixes, stopping before artwork reads | 65,536 |
| Complete stored-pose paints: 96 poses × two facings × eight caller phases | 1,536 |
| Complete paints at caller-derived raw X anchors | 256 |
| Mode-byte entry decisions and complete admitted paints | 256 |
| Single-row input basis: 80 source bits × 64 raw rotate counts | 5,120 |
| Complete filter: zero plus all 2,560 individual floor pixels | 2,561 |
| Complete filter with dense sentinels and all four pointer pairs | 64 |
| Consecutive applications to a supplied image | 32 |

Full-entry comparisons include all supplied memory, general registers and
flags. Unrelated rows, other planes, the other buffer and surrounding data
remain part of those comparisons. The basis checks isolate every floor input
bit; they do not enumerate all combinations of 2,560 bits. The dense fixtures
and repeated applications add different supplied states and call ordering.

Mirror preparation is the established 80-bit row reversal. The raw selection
prefix checks intentionally stop before invalid artwork dereferences. Odd or
out-of-supplied-memory accesses are rejected instead of simulating bus/address
exceptions. `JSR` and `RTS` use an abstract balanced return stack. Hardware
timing, asynchronous writes, palette visibility and physical stack traffic
remain outside these local models.
