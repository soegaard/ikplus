# Collision-mask entry and height contracts (R7 correction)

The ball/shield/fighter intersection tests **eleven rows before clipping**,
not twelve. Earlier reconstruction comments counted the final `DBF` loop
without accounting for the preceding decrement. R7 corrects those comments;
the original instructions and image bytes remain unchanged.

The evidence is the caller at `$C32C` and the complete helper at
`$1BDBA..$1BEF0` in [ikplus.asm](../source/ikplus.asm). The additional names and
comments are maintained in [collision-contracts.cnf](../disassembly/annotations/collision-contracts.cnf).
All addresses below are runtime addresses; range ends are exclusive.

## Follow the row count through the call

| Address | Instruction or effect | Consequence |
| --- | --- | --- |
| `$C34A` | `MOVE.W #11,D6` | The four-slot ball collision loop requests eleven rows. |
| `$C3C0` | `JSR IntersectCollisionBitplanes` | The sole decoded direct call to this entry. |
| `$1BDBA` | Save D0–D7/A0–A6 | The caller's height survives each return and subsequent slot. |
| `$1BDE0..$1BDFE` | Mask Y to eight bits; reject Y ≥ 200; limit height if Y+height ≥ 201 | A bottom-edge case can reduce the requested row count. |
| `$1BE00` | `SUBQ.W #1,D6` | Eleven becomes the loop counter ten. |
| `$1BE9A..$1BECE` | Body followed by `DBF D6` | Counter ten executes eleven bodies. |

After the entry's eight-bit Y mask, and provided horizontal clipping does
not reject the test, the established height of 11 gives eleven iterations
for Y values 0..189. Values 190..199 perform `200-Y` iterations, and Y ≥ 200 returns
without entering the loop. This follows the exact comparison at `$1BDF2`:
the sum 200 does not need clipping because eleven rows starting at 189 end
at row 199. The fixed-mask path can also return at `$1BE3E/$1BE56` before
entering the row loop; for example, pixel X=0 is rejected regardless of
that otherwise valid Y/height combination.

This entry expects a positive height on its demonstrated path. It has no
general zero-height check before decrementing D6. The reconstruction does
not claim that an arbitrary caller can pass zero safely.

## Two coordinate entry points

The normal entry at `$1BDBA` accepts pixel X. It masks that value to nine bits,
keeps `X & 15` as the longword rotation, and shifts X right once for the
shared address calculation.

The alternate entry at `$1BDCE`, now named
`IntersectCollisionBitplanesCoarseX`, accepts an eight-bit coarse X. It uses
`2*(X & 7)` for the rotation and enters the same calculation without the
initial halving. Thus one coarse unit corresponds to two pixels. The normal
entry branches over this alternate prologue. No caller to the alternate
entry was identified in this pass; naming its argument contract does not
establish its use during ordinary play.

## Source pixels and mask rows

Each iteration reads one 16-bit word from each of four source planes at
offsets 0, 40, 80 and 120. OR combines those words into an opacity mask;
`SWAP` and `ROR.L` position it in a longword. The clipping/stencil path
restricts that silhouette before it is intersected separately with the
fighter and shield occupancy buffers.

The source pointer advances **160 bytes** per row. The two collision-buffer
pointers each advance **40 bytes**, because each occupancy bitmap is a
single 320-pixel bitplane. The source's four-plane representation therefore
does not imply four separate collision tests.

The normal caller supplies `A5=0`, selecting the fixed edge masks. The
helper also has a path for nonzero A5 that advances through a scene stencil;
the existence of that branch does not establish that the demonstrated ball
call uses it.

## Return values and preservation

The two accumulated longword masks are returned independently:

- **D0:** source pixels overlapping fighter occupancy.
- **D1:** source pixels overlapping shield occupancy.

Zero means no overlap for that buffer. These are accumulated bit patterns,
not normalized Boolean values or collision-coordinate lists.

On the no-contact/early-exit path, the helper restores the entire saved
register set, then overwrites D0 and D1 with zero. On the contact path,
`$1BEE6/$1BEE8` discard the saved D0/D1 slots into D2 before restoring D2–D7
and A0–A6. That preserves the newly computed D0/D1 results while restoring
the other registers, including the caller's D6=11.

The caller tests both results and records separate per-object hit flags.
Subsequent bonus behavior decides which result has priority; the mask helper
itself reports both. The ordinary fighter-to-fighter contact engine uses
different pose/anchor tables, as explained in [fighting-engine.md](fighting-engine.md).

The related painter and restoration contracts are in
[shared-runtime.md](shared-runtime.md). Scenery-strip cleanup uses its own
raw `DBF` counter convention; this correction does not change that separate
`D6+1` row contract.
