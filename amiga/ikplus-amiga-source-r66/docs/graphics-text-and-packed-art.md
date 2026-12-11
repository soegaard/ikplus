# Packed artwork, text and shared drawing services

This chapter explains the common graphics code used by the title, fight scene,
score display, bonus games and small scenery objects. It focuses on the memory
layout and the drawing rules. It does not try to rename every stored picture.

## The four-plane screen layout

The main display uses four bitplanes. Within one scanline:

```text
plane 0 starts at row +   0
plane 1 starts at row +  40
plane 2 starts at row +  80
plane 3 starts at row + 120
next scanline starts at row + 160
```

A screen pixel's palette index is made from one bit in each plane. The CPU
painters therefore read or write the same horizontal bits at four addresses.
The words in `PlanarTextColorMasks` are plane-selection masks for palette
indices 0–15. They are not RGB colors; the live palette is controlled
elsewhere.

The shared drawing routines are ordinary 68000 code. Their historical names
may contain “Blit”, but they do not program the Amiga hardware Blitter.

## Preparing stored artwork at startup

Three stored artwork banks each contain 200 rows of 160 bytes:

- the background;
- the small-object sprite sheet; and
- the title graphics sheet.

The stored row order is not the order used by the runtime painters. Each group
of four words contains plane 0, 1, 2 and 3 for one horizontal position. Startup
uses a 160-byte scratch row to rearrange the twenty groups into four 40-byte
plane spans:

```text
stored:   P0 P1 P2 P3   P0 P1 P2 P3   ...
runtime:  twenty P0 words, twenty P1 words,
          twenty P2 words, twenty P3 words
```

This is a word permutation, not decompression. Every word is retained. The
wrapper marks the conversion before calling the three bank converters, so a
second ordinary call is skipped.

The prepared background is then copied to both fixed framebuffers, `$70000`
and `$78000`.

## Preparing the second fighter facing

Fighter artwork uses packet lists rather than one full rectangular bitmap per
pose. Startup builds the opposite-facing data in three steps:

1. copy 96 relative pose pointers, keeping zero entries zero;
2. mirror 96 sets of eight floor-shadow rows; and
3. mirror each nonempty fighter packet list.

A packet header gives a prepared screen offset and a row count. Each live row
contains three source-plane words. Mirroring changes the packet's horizontal
placement, reverses the bits in each plane word and keeps the three plane words
in the same order.

The normal packet offsets are converted in place. The mirrored pointers and
pixels are written to RAM beyond the original loaded file. This generated RAM
is part of runtime preparation, not additional bytes in the executable.

## Three text painters

The program has three related but different text paths.

### HUD glyphs

`DrawHudGlyphBothBuffers` draws an 8×8 glyph into both fixed framebuffers. It
replaces the complete eight-pixel cell:

```text
new plane byte = font row AND selected plane mask
```

A zero font bit therefore clears that screen pixel to palette index zero. This
path is suitable for scores, point pips and fixed HUD cells that must match in
both buffers.

### Scene-message glyphs

`DrawSceneMessageCharacter` uses the five-row font and draws only into the
current drawing buffer. It preserves pixels outside the font shape:

```text
new = (old AND NOT font row) OR (font row AND selected color mask)
```

`SceneMessageDoubleHeight` can paint each source row twice. A blank glyph does
not erase the backing panel; it only advances the text column.

The nearby panel painter first fills a 21-scanline backing with tapered side
columns. The tapered pointer below the panel is a separate sprite.

### Small glyphs

The initials and high-score paths also use the five-row font. They can draw to
both fixed buffers or only to the current buffer. This painter preserves the
old background outside the glyph and can OR an optional edge highlight into
all four planes.

## The shared masked-object painter

The shared CPU painter has two public coordinate entries:

- a pixel-X entry, where X is reduced modulo 512; and
- a coarse-X entry, where one X unit represents two pixels.

Both entries save all general registers, clip the vertical range and align a
16-bit source word across a destination longword. The destination starts four
bytes to the left because a shifted source can affect two adjacent words.

For each row, the painter:

1. reads one word from each of the four source planes;
2. rotates and clips the words to the destination position;
3. ORs the four source planes to form the opacity mask `M`; and
4. writes each destination plane as:

```text
(old AND NOT M) OR sourcePlane
```

Source color zero is transparent. Nonzero source colors replace the old pixel.

A scenery stencil can replace the fixed left/interior/right clipping masks.
Its row step is supplied by the caller. The stencil base at `$1A324`
intentionally overlaps the final bytes of the preceding instruction sequence.

## Restore records and contact capture

A draw can request two independent side effects:

- append a six-byte restore record containing the adjusted destination and
  clipped height; and
- OR the object's opacity into a one-plane contact image.

A draw without a restore record can still capture contact bits.
Drawing during VBlank disables both features.

The restore path rebuilds the same opacity mask from the source artwork and
copies only those pixels from `BackgroundBitmap`:

```text
(old AND NOT M) OR (background AND M)
```

It does not read or update the contact images.

The collision helper uses the same aligned silhouette but tests it against two
separate one-plane buffers. The returned values are accumulated overlap bits,
not pixel counts. Four-plane artwork rows advance by 160 bytes; one-plane
contact rows advance by 40 bytes.

## Important distinctions

Keep these concepts separate when reading the listing:

- stored artwork order versus prepared runtime plane order;
- hardware Blitter operations versus CPU word composition;
- palette indices versus RGB palette values;
- display buffers versus one-plane contact images;
- transparent drawing versus full-cell replacement;
- a restore-list record versus contact-mask capture; and
- pixels generated in RAM versus bytes stored in the retail image.

The lower-level research documents retain detailed register-width and boundary
models. This chapter gives the current reading model used by the source
comments.
