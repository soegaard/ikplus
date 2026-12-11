# Fighter body drawing, contact masks and restoration

This chapter explains how the game turns a fighter pose into screen pixels. It
also explains how the old pixels are restored and how the bonus games build
one-bit contact images.

This is a fighter-specific path. It is separate from the shared masked-object
painter described in [packed artwork, text and shared drawing
services](graphics-text-and-packed-art.md).

## The foreground order

One foreground fight pass first restores the strips recorded by the previous
pass. It then draws the current fighter poses.

The body order is:

```text
fighter 2
one of fighters 0 and 1
the selected foreground fighter
```

`ForegroundFighterSelector` is reduced to bit 0. It decides which of fighters
0 and 1 is drawn last. Drawing last makes that fighter appear in front where
the two bodies overlap. Fighter 2 is always drawn first.

After a body is drawn, a pose in the range `$24..$2F` can also select visual
hit or score feedback. Those overlays have their own conditions. They are not
part of the body packet and do not decide contact.

## Three fixed body painters

There is one fixed painter for each fighter slot. A four-entry dispatch table
contains the slot-0, slot-1 and slot-2 entries; entry 3 repeats the slot-2
entry because the caller masks its index with 3.

All three painters use the same packet format. They differ in the way the
three stored source planes are mapped to the four screen planes.

| Fighter | Destination planes 0, 1, 2, 3 | Possible nonzero screen indexes |
|---:|---|---|
| 0 | `0, P0, P1, P2` | 2, 4, 6, 8, 10, 12, 14 |
| 1 | `P1, P0, P1, P2` | 2, 5, 7, 8, 10, 13, 15 |
| 2 | `P1, P0, 0, P2` | 1, 2, 3, 8, 9, 10, 11 |

These are planar palette indexes, not RGB values. The live palette and Copper
state determine the displayed colours.

The cleared or duplicated destination planes do not change the opacity mask.
All three fighters use the same source opacity for drawing and optional contact
capture.

## Selecting a pose packet list

The fighter's pose byte indexes one of 96 longword offsets. Facing zero uses
the original pose-pointer table. Any nonzero facing uses the mirrored table
created during startup.

Both kinds of pointer are relative to `$48220`.

A zero pose pointer returns without drawing the body or floor shadow. A nonzero
pointer can name an empty packet list. In that case the packet terminator is
read immediately, but the finish path still draws the floor shadow.

## Packet format

A pose is a list of packets. Each packet starts with:

```text
signed destination offset.W
row count/control.W
```

Each painted row then contains three source words:

```text
P0.W  P1.W  P2.W
```

A zero **whole** count word ends the packet list. For a nonzero packet, the low
seven bits provide the painted height `H`. Known retail packets use heights
from 1 through 74.

The painter has no local check for:

- a pose index above the 96-entry table;
- horizontal or vertical clipping;
- the end of the fixed restoration-list storage.

The callers and stored retail data normally supply the expected domains.

## Horizontal position

Fighter X uses two-pixel units. The body painter derives:

```text
subword phase = 2 * (X AND 7)
```

The phase is therefore one of the even rotations 0, 2, 4, ..., 14.

Before a packet's signed destination offset is added, the screen base is:

```text
DrawFramebufferPtr + $3BFC + ((X AND $F8) >> 2)
```

`$3BFC` is screen row 96 minus four bytes. Starting four bytes to the left
allows a shifted 16-bit source word to affect the two adjacent destination
words.

## Painting one row

For each source row, the painter reads `P0`, `P1` and `P2`, aligns them to the
subword phase and combines them into one opacity value:

```text
M = P0 OR P1 OR P2
```

Each destination plane is written as:

```text
new = (old AND NOT M) OR mapped_source
```

A source pixel with index zero is transparent. A nonzero source pixel replaces
the old screen pixel with the fighter-specific mapped index.

The screen pointer advances by 160 bytes for each row because one interleaved
four-plane scanline occupies 160 bytes.

## Restoration records

Before a nonempty packet is painted, the body painter appends one six-byte
record to the current restoration list:

```text
destination.L
original count/control.W
```

The painter appends the record as stored. It does not add a new terminator and
does not check whether the list is full.

Later, `RestoreFighterBackgrounds` reads these records. A zero destination or a
zero whole count word ends the scan. The restore code then masks the count with
`$7F` and uses that value directly as a `DBF` counter:

```text
restored rows = (stored count AND $7F) + 1
```

For an ordinary positive height `H`, the draw loop paints `H` rows but the
restore loop copies `H+1` rows. The listing records that difference without
assigning an undocumented purpose to it.

The fixed list storage is 360 bytes, enough for sixty six-byte records. The
reader increments and checks its record counter before each read, so it can
process at most 59 records. Every exit clears the complete 360-byte list.

For each restored row, one longword is copied from the clean background into
each of the four screen planes. If the corresponding capture flags are set,
the matching four bytes in the writable one-bit contact images are also
cleared.

## Broad lower-scene restoration

Some presentation paths do not use the small packet records. Instead,
`RestoreLowerSceneBackground` copies complete four-plane rows 117 through 199
from the clean background.

`RestoreLowerSceneBothBuffers` applies that copy to both fixed framebuffers.
`RestoreLowerSceneAndResetLists` then writes an immediate zero record at the
head of each restoration list. It does not clear all 360 bytes of each list.

## One-bit contact images

The bonus games use two kinds of one-bit image:

- the fighter-body image;
- a secondary image used for the ball shield or bomb kick region.

Each image is 320×200 pixels, stored as 200 rows of forty bytes. Two pointers
name the images read by the contact tests, while two separate pointers name
the work images being built for the drawing buffer.

The body painters optionally OR their opacity into the writable fighter image.
The screen destination is converted to a mask address using:

```text
delta = destination - DrawFramebufferPtr
quotient, remainder = delta DIVMOD 160
mask address = FighterMaskWritePtr + 40*quotient + remainder
```

The remainder is kept as a flat byte offset. It is not reduced modulo 40.
After each captured body row, the mask pointer advances by forty bytes.

The read and write pointers are deliberately distinct. A contact test can
therefore use the published image while the next drawing image is being built.

`ClearBonusContactImages` clears two fighter images and two secondary images.
Each image is exactly 8000 bytes:

```text
200 rows * 40 bytes
```

## Important distinctions

Keep these concepts separate:

- a move ID versus a visible pose ID;
- a pose packet versus a full rectangular bitmap;
- screen planes versus one-bit contact images;
- the body opacity mask versus the fighter's displayed colour indexes;
- a restoration record versus collision/contact state;
- the writable work mask versus the published read mask; and
- a floor shadow versus a fighter-body packet.

The pose artwork and packet inventory are described in
[fighter pose artwork](fighter-pose-atlas.md). Floor shadows and visual hit
feedback are described in [fight HUD, feedback, belts and floor
shadows](fight-hud-feedback-and-shadows.md). The normal hit test is described
in [fighter contact, hit reactions and scoring](fighter-contact-and-scoring.md).
