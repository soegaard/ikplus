# Named geometry operands in shared sprite code (R18)

The shared CPU sprite routines now use **72 named geometry operands in
72 existing instructions**. Four constants distinguish distances between
display planes, complete display rows, collision-mask rows and scenery-stencil
rows. Every original instruction still has the same four bytes.

The [operand inventory](planar-operands.json) identifies each changed
instruction, its original and canonical operands, the decoded extension word
and the register's established role. [analyze-planar-operands.py](../tools/analyze-planar-operands.py)
checks that inventory, while [normalize-planar-operands.py](../tools/normalize-planar-operands.py)
performs the presentation change. The [annotation fragment](../disassembly/annotations/planar-operands.cnf)
places the main distinctions beside the assembly.

## What the player sees

These helpers paint small objects, restore selected background pixels and
test occupancy masks. They serve the balls, shield, bombs, HUD elements and
other callers already documented in the [shared sprite guide](sprite-contracts.md).
Opaque source pixels replace the destination color; source color zero leaves
the destination intact. A separate capture path can also contribute the
object's silhouette to a one-bit contact image.

The new operands make it easier to follow which image a loop is advancing.
They preserve the existing painting order, clipping, collision results and
restoration behavior. The routines use ordinary CPU instructions; the names
do not imply that they program the Amiga hardware Blitter.

## Four byte distances

| Constant | Value | Meaning in the selected instructions |
| --- | ---: | --- |
| `PlanarPlaneBytes` | 40 | Distance from one plane to the next within a four-plane scanline |
| `PlanarRowBytes` | 160 | Distance to the next four-plane scanline |
| `CollisionMaskRowBytes` | 40 | Distance to the next row of a one-plane occupancy image |
| `SceneryStencilRowBytes` | 40 | Row multiplier used to calculate the initial stencil address |

These are byte distances, not runtime addresses or newly identified routines.
Three constants have the same numeric value but describe different uses of
memory. The source keeps those roles distinct.

The display and prepared sprite artwork have four planes per scanline.
Plane 0 starts at offset zero, followed by planes 1, 2 and 3 at offsets
40, 80 and 120. The next scanline begins at offset 160. For example:

```asm
MOVE.W  (PlanarPlaneBytes,A0),D1
MOVE.W  (PlanarPlaneBytes*2,A0),D2
MOVE.W  (PlanarPlaneBytes*3,A0),D3
LEA     (PlanarRowBytes,A0),A0
```

The original indirect access `(A0)` to plane zero stays indirect. It does not
gain an unnecessary zero-displacement extension. The products in the other
operands still assemble as the original signed 16-bit displacements.

## The selected register roles

The checked span is `$1BAFE..$1C18E`, containing **508 instructions and
1,680 bytes** across nine existing helper regions. Addresses are runtime
addresses with origin `$600`; the end is exclusive.

| Helper or stage | Relevant pointer roles |
| --- | --- |
| `ComposeMaskedPixels` | A0 reads four source planes; A1 updates four destination planes; optional A6 updates one contact plane |
| `RestoreMaskedBackgroundRows` | A0 supplies the four-plane opacity; A1 is the destination; A2 supplies clean background planes |
| Collision-mask accumulation | A0 still reads four source planes; A1 and A2 read separate one-plane occupancy images |
| `ClearSpriteSilhouette` | A0 supplies one source word per prepared-artwork row; A1 clears corresponding bits in all four destination planes |
| Background OR helpers | A0 supplies one source word; A1/A2 are display/background; the contact variant also advances one-plane images through A3/A4 |

The supplied or prepared pointer roles are the ones established by the public
wrappers and the retained R8 contracts. They are not assumptions about an
arbitrary external jump into an internal instruction.

The single-source-word helpers still advance A0 by **160 bytes**, because
their source is laid out in the prepared planar artwork. Reading only its
first plane does not make successive source rows forty bytes apart.

In contrast, the collision loop advances A1 and A2 by forty bytes while A0
advances by 160:

```asm
LEA     (CollisionMaskRowBytes,A1),A1
LEA     (CollisionMaskRowBytes,A2),A2
LEA     (PlanarRowBytes,A0),A0
```

The two occupancy buffers are tested independently. Their equal row sizes
do not turn them into two planes of the four-plane artwork.

## Flat display offsets become contact offsets

Three paths convert an adjusted display address to an offset in a one-plane
contact image. The instructions first mask the flat address with `$7FFE`,
divide it by the four-plane scanline size, and then multiply the quotient by
the contact row size. They add the original division remainder afterward.

Using `o = adjusted_destination & $7FFE`, the retained calculation is:

```text
contact_offset = CollisionMaskRowBytes * floor(o / PlanarRowBytes)
               + (o % PlanarRowBytes)
```

The source now exposes the two distinct sizes directly:

```asm
DIVU    #PlanarRowBytes,D5
MOVE.L  D5,D1
MULU    #CollisionMaskRowBytes,D5
SWAP    D1
ADD.W   D1,D5
```

The original instruction widths and quotient/remainder order are preserved.
In particular, the remainder is not restricted to the forty bytes of one
display plane. This is the existing flat-address calculation, including its
edge cases; it is not replaced by a simplified screen-X/screen-Y conversion.

## Stencil origin and dynamic advancement

The nonzero-A5 paths calculate their initial stencil address with a forty-byte
row multiplier after subtracting 16 from Y. Those two multipliers now read
`#SceneryStencilRowBytes`.

The per-row operation remains **`ADDA.L A5,A4`** at `$1BC46` and `$1BEAE`.
A5 is caller supplied. The demonstrated scenery callers use 40, but the helper
does not enforce that value or replace the dynamic increment with a constant.
The fixed clipping path uses A5=0. Both the original selector behavior and the
overlapping stencil base at `$1A324` remain as documented in the R8 guide.

## Exact rewrite inventory

| Use | Instructions |
| --- | ---: |
| Plane-component displacements, 40/80/120 | 39 |
| Four-plane row advances, 160 | 14 |
| One-plane contact-row advances, 40 | 5 |
| Display-row multipliers, 160 | 6 |
| Flat display-offset divisors, 160 | 3 |
| Contact-row multipliers, 40 | 3 |
| Initial stencil-row multipliers, 40 | 2 |
| **Total** | **72** |

There are **58 displacement operands and fourteen immediate operands**.
Selection is by explicit instruction address and proven register role. Other
occurrences of the same numbers, clipping limits, coordinates, pixel masks,
restoration fields and dynamic strides are outside the rewrite inventory.

The original two-byte or four-byte memory operations are also retained.
Naming the plane distance does not reduce longword reads or writes at a
clipped edge. The [R8 footprint discussion](sprite-contracts.md) and
[R7 collision height contract](collision-contracts.md) still apply.

## Preservation and reproduction

After building the source, run:

```sh
python3 tools/analyze-planar-operands.py \
  --image build/reconstructed.bin --source source/ikplus.asm \
  --listing build/reconstructed.lst --check
python3 tools/normalize-planar-operands.py source/ikplus.asm \
  --original build/reconstructed.bin --check
```

The analyzer pins the complete image, the retained R8 catalog and all 508
instruction boundaries. A separate small decoder reads the selected raw
opcodes and extension words directly; it checks immediate versus displacement
form, access width, base register, mnemonic and numeric value. It does not use
the general effective-address decoder from the earlier field audits. The
optional listing check compares all four constants with vasm's symbol values.

The normalizer accepts each original numeric token or its exact supported
symbolic expression. It rewrites only that token. Opcode comments, meaningful
comments, labels and unrelated operands retain their text; LF and CRLF are
supported. A valid existing equate block retains its comments and whitespace.
Reserved names used as leading identifiers outside that block are rejected,
including `SET`, `FEQU`, `RS` and bare-label forms.

Missing or repeated instructions, changed values, unsupported expressions,
incorrect constants and malformed block boundaries fail before writing.
Normal repeated formatting is idempotent; `--check` is read-only. Independent
full-source assembly preserves every reference byte, and the retained R8
checker reproduces its catalog. This pass adds no code range, pointer range,
runtime-address label, emulator run or live display observation.
