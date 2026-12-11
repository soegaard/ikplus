# Fighter pose atlas and packet catalog (R5)

The [numbered SVG atlas](fighter-pose-atlas.svg) decodes **all 96 slots** in
`FighterPoseOffsets` at `$48220`. It shows the original orientation at a
common scale and position, preserving the source pixels. Of the 88 nonzero
pointers, **85 contain artwork and three point to empty packet lists**.
The final eight slots are zero pointers. The atlas labels all eleven blanks
explicitly.

![All 96 IK+ fighter pose-table slots](fighter-pose-atlas.svg)

The [machine-readable catalog](fighter-pose-catalog.json) records every
slot's pointer, complete packet boundaries, converted coordinates, pixel
counts, source color histogram, hashes and uses in the 41 normal move
streams. Its values come from the original reference image and the
[animation manifest](fighter-animation-tables.json). The descriptive source
labels are maintained in
[pose-catalog.cnf](../disassembly/annotations/pose-catalog.cnf).

## Reading the atlas

Every card gives the decimal pose ID, its hexadecimal equivalent and the
runtime address of the **unconverted packet list**. The same address holds
the prepared normal list after startup has changed its offset headers.
The pictures use a common 80-pixel width and show local rows 16 through 95
at 2× integer scale. The unused rows 0 through 15 are omitted equally from
every card; poses are not independently recentered or stretched. The faint
vertical guide marks local X=32. `px` counts nontransparent source pixels;
`moves` counts distinct normal move IDs that reference the pose.

### Coordinates and orientation

The full decoded raster is **80×96 source pixels**, with X increasing
rightward and Y downward. Across these packets, the first occupied packet
row is 22 and the end is 96 exclusive. Each stored strip is 16 pixels wide.
The normal CPU painter places the local raster using:

```text
screen_x = 2 * FighterXPositions[slot] - 32 + local_x
screen_y = 96 + local_y
```

These equations follow the `$3BFC = 96*160-4` drawing base, the coarse-X
alignment and the prepared packet offset in `DrawFighterSlot0` at `$93C8`.
They describe geometry; they do not assign a contact-box origin or a new
physics coordinate system. The row-96 line is the common lower boundary
of the packet rasters, not a separately rendered floor.

The atlas shows the table selected when the fighter's facing byte is zero.
It does not assume that every body pose visibly faces the same way.
The generated mirrored artwork reflects local X as `79-X` and retains Y.
Shadows, floating awards, reaction overlays and the background are drawn
through other paths and are outside these pictures.

### Source colors and live colors

Each pixel is an index `P0 + 2*P1 + 4*P2`; bit 15 is the leftmost pixel in
each source word. Index 0 is transparent because opacity is the OR of all
three words. The atlas uses explicitly chosen **diagnostic RGB colors** to
make these source indices visible. They do not claim to reproduce a live
Copper palette. Only indices 1–6 occur in this packet bank; index 7 is unused.

The three painters map source planes into different four-plane screen
indices. These values specify a palette **index**, not its RGB color:

| Source index | Atlas RGB | Fighter 0 screen index | Fighter 1 | Fighter 2 |
| ---: | --- | ---: | ---: | ---: |
| 0 | transparent | 0 | 0 | 0 |
| 1 | #f1dbb4 | 2 | 2 | 2 |
| 2 | #e6edf3 | 4 | 5 | 1 |
| 3 | #9bacc2 | 6 | 7 | 3 |
| 4 | #202a38 | 8 | 8 | 8 |
| 5 | #bc7c4a | 10 | 10 | 10 |
| 6 | #6b493c | 12 | 13 | 9 |
| 7 | #d748ba | 14 | 15 | 11 |

The zero row is only the formal plane mapping: transparent source pixels
preserve the existing destination instead of painting palette index 0.
Actual RGB colors depend on the selected screen palette and Copper state.

## Reconstructing the packet lists

The table contains 96 big-endian longwords. A nonzero entry is relative to
`$48220`; it is not an absolute pointer. All 88 nonzero entries are distinct.
Their lists are contiguous from **`$4A1A0` through `$57810` exclusive**,
immediately after the separate shadow-row bank. The 85 drawable lists
contain **316 packets and 8,880 stored strip rows**.

A nonempty packet consists of a two-byte destination word, a two-byte
count/control word, then three big-endian pixel words for each row. The low
seven count bits give the row count. Every count/control word in this
reference has its high bits clear. A four-byte header with count zero ends
the list. The next packet starts exactly `4 + 6*row_count` bytes later.

`BuildMirroredFighterGraphics` at `$1CF6` calls
`ConvertFighterPacketOffset` at `$1E2A` before painting is possible. For a
stored unsigned destination word `u`, its conversion is:

```text
row, remainder = divmod(u, 160)
prepared_offset = row * 160 + (remainder >> 2)
local_y = prepared_offset // 160
local_x = 8 * (prepared_offset % 160)
```

For example, pose 0's first packet has stored offset `$1CC0`. It converts
to the same word: row 46, byte column 0, or local `(0,46)`. Its next packet
has stored offset `$1B88`, which converts to `$1B82`: row 44, byte column 2,
or local `(16,44)`. The six bytes of each row supply the 16 source pixels.
An all-zero pixel leaves earlier/background pixels unchanged; later opaque
pixels overwrite earlier pixels according to packet order.

The converter changes normal offset headers **in place**. The atlas reads
the original file and applies this conversion once while decoding. The
reference has no pointer aliases, so no packet header is converted twice
through a duplicated table entry. The JSON retains both the stored and
prepared word for every packet.

Startup also builds a second table at `$57820`, adding `$F600` to each
nonzero relative entry. **Both tables still use `$48220` as their base.**
`MirrorFighterPacketOffset` at `$1DF4` replaces byte column `c` by `8-c`;
`ReverseWordBits` at `$1E10` reverses each of the three pixel words. This
reverses the five 16-pixel columns and the pixels within each column.
The mirror checks reconstruct these operations and compare them with the
horizontal reflection of the complete 80×96 raster.

The generated mirror packet bank extends to `$66E10`, beyond the loaded
image's end at `$58E00`. Its initialized bytes cannot be obtained by reading
the same addresses from the original unpacked file. The catalog records
the generated addresses and hashes of the prepared/mirrored lists without
changing the input image or claiming a new game execution.

## Blanks, reuse and apparent duplicates

| Slots | Representation | Rendering result |
| --- | --- | --- |
| `$00..$54` / 0–84 | Distinct nonzero pointers to drawable lists | 85 nonempty pictures |
| `$55..$57` / 85–87 | Distinct pointers to zero-count headers at `$57804`, `$57808`, `$5780C` | Empty lists; no source pixels |
| `$58..$5F` / 88–95 | Zero table entries | Painter returns without reading packets |

All 85 drawable rasters are distinct, both as source-index pictures and as
opacity-only silhouettes. Similar-looking frames are therefore retained as
separate poses. The three empty lists share an empty visual result but
have separate addresses; the eight absent pointers have different control
flow. No slot is discarded or silently merged.

The 41 normal move streams reference **67 distinct poses**. The following
18 drawable slots do not occur in those streams:

`$18, $23, $3F, $46, $47, $48, $49, $4A, $4B, $4C, $4D, $4E, $4F, $50, $51, $52, $53, $54`

R6 traces selectors for all eighteen in [special-poses.md](special-poses.md):
the shield bonus, high-score sign, message speakers and central bomb
explosion. Thus all 85 drawable poses have an identified normal-stream or
special selection path. This does not prove that every selector executes
in every game session. None of the three empty lists or eight zero pointers
occurs in the 243 checked normal animation entries.

The decoded pictures also explain why this table should not be described
as 96 ordinary fighting stances. Pose `$3F` visibly includes a fighter
holding a **“TOP 50 SCORES”** sign. Slots `$46..$48` and `$52..$54` contain
small standing figures, with different shirt pixels. Slots `$49..$51`
contain the expanding and dispersing central bomb explosion. The R6
selector trace establishes these roles separately from the pixel decoding;
its guide also explains the temporary fighter-slot substitutions and
separate hit overlays. The catalog keeps numeric labels for every slot.

## Move-to-pose cross-reference

Each row below follows one slice of `FighterPoseStream` at `$9E34`. The
displayed pose sequence preserves repeats and ordering; all pose IDs here
are hexadecimal. The stream index interval has an exclusive end. The JSON
also records every occurrence in the reverse direction, with the move ID,
frame within the move, global stream index, original address, signed X
delta and frame flags.

The existing engine analysis establishes moves `$03` and `$07` as the
opposing walking sequences from their displacement and input-map behavior.
This atlas retains numeric names for other moves and for all individual
poses. One silhouette does not establish an attack's name, damage, target
height, timing or role in every sequence that reuses it.

| Move | Stream indices | Pose IDs in stored order |
| --- | --- | --- |
| $00 / 0 | 0..2 | 00 00 |
| $01 / 1 | 2..8 | 05 16 17 16 05 00 |
| $02 / 2 | 8..12 | 0F 14 0F 00 |
| $03 / 3 | 12..18 | 01 02 03 3B 0C 00 |
| $04 / 4 | 18..22 | 0D 15 0D 00 |
| $05 / 5 | 22..26 | 21 20 21 00 |
| $06 / 6 | 26..30 | 11 12 11 00 |
| $07 / 7 | 30..36 | 0C 3B 03 02 01 00 |
| $08 / 8 | 36..41 | 3A 0F 14 0F 00 |
| $09 / 9 | 41..48 | 05 16 45 45 17 05 00 |
| $0A / 10 | 48..52 | 19 1B 1A 00 |
| $0B / 11 | 52..58 | 0D 07 0E 07 0D 00 |
| $0C / 12 | 58..64 | 0D 06 10 06 0D 00 |
| $0D / 13 | 64..69 | 3A 21 20 21 00 |
| $0E / 14 | 69..77 | 3C 3D 3E 10 10 06 0D 00 |
| $0F / 15 | 77..88 | 1D 1E 1F 08 09 0A 0B 04 1C 05 00 |
| $10 / 16 | 88..95 | 41 42 43 44 42 41 00 |
| $11 / 17 | 95..102 | 2C 2D 2E 2F 2F 2F 2F |
| $12 / 18 | 102..109 | 28 29 2A 2B 2B 2B 2B |
| $13 / 19 | 109..117 | 24 24 25 26 27 27 27 27 |
| $14 / 20 | 117..121 | 13 13 13 13 |
| $15 / 21 | 121..123 | 3A 3A |
| $16 / 22 | 123..127 | 3A 0F 14 0F |
| $17 / 23 | 127..135 | 07 0E 07 0D 06 10 06 07 |
| $18 / 24 | 135..136 | 00 |
| $19 / 25 | 136..139 | 3A 3A 00 |
| $1A / 26 | 139..144 | 01 02 03 3B 0C |
| $1B / 27 | 144..149 | 0C 3B 03 02 01 |
| $1C / 28 | 149..163 | 30 30 30 30 30 31 31 31 31 31 30 30 30 30 |
| $1D / 29 | 163..164 | 01 |
| $1E / 30 | 164..166 | 01 00 |
| $1F / 31 | 166..174 | 28 29 2A 2B 2B 2B 2B 2B |
| $20 / 32 | 174..189 | 00 32 33 33 33 40 40 40 40 40 40 40 40 40 00 |
| $21 / 33 | 189..194 | 16 17 16 05 00 |
| $22 / 34 | 194..202 | 21 20 21 20 11 12 11 00 |
| $23 / 35 | 202..210 | 36 37 22 22 22 22 22 00 |
| $24 / 36 | 210..220 | 39 38 36 37 22 22 22 22 22 00 |
| $25 / 37 | 220..229 | 35 35 34 22 22 22 22 22 00 |
| $26 / 38 | 229..233 | 2C 2D 2E 2F |
| $27 / 39 | 233..237 | 28 29 2A 2B |
| $28 / 40 | 237..243 | 16 45 45 17 05 00 |

## Slot directory

Every packet end below includes the four-byte terminator and is exclusive.
The last column lists distinct move IDs, in hexadecimal. A dash means no
reference from the 41 normal move streams.

| Pose dec / hex | Packet start..end | Packets | Opaque pixels | Normal move IDs |
| --- | --- | ---: | ---: | --- |
| 0 / $00 | $4A1A0..$4A4CA | 5 | 1149 | 00 01 02 03 04 05 06 07 08 09 0A 0B 0C 0D 0E 0F 10 18 19 1E 20 21 22 23 24 25 28 |
| 1 / $01 | $4A4CA..$4A7FC | 4 | 1145 | 03 07 1A 1B 1D 1E |
| 2 / $02 | $4A7FC..$4AAB8 | 3 | 1071 | 03 07 1A 1B |
| 3 / $03 | $4AAB8..$4AD7A | 3 | 1027 | 03 07 1A 1B |
| 4 / $04 | $4AD7A..$4AFE6 | 4 | 880 | 0F |
| 5 / $05 | $4AFE6..$4B26C | 3 | 1001 | 01 09 0F 21 28 |
| 6 / $06 | $4B26C..$4B544 | 4 | 1099 | 0C 0E 17 |
| 7 / $07 | $4B544..$4B822 | 4 | 1138 | 0B 17 |
| 8 / $08 | $4B822..$4BA6E | 5 | 787 | 0F |
| 9 / $09 | $4BA6E..$4BCC8 | 4 | 769 | 0F |
| 10 / $0A | $4BCC8..$4C016 | 2 | 751 | 0F |
| 11 / $0B | $4C016..$4C23E | 5 | 738 | 0F |
| 12 / $0C | $4C23E..$4C4F4 | 3 | 1052 | 03 07 1A 1B |
| 13 / $0D | $4C4F4..$4C7E0 | 3 | 934 | 04 0B 0C 0E 17 |
| 14 / $0E | $4C7E0..$4CB2E | 5 | 1236 | 0B 17 |
| 15 / $0F | $4CB2E..$4CE08 | 3 | 962 | 02 08 16 |
| 16 / $10 | $4CE08..$4D176 | 4 | 1275 | 0C 0E 17 |
| 17 / $11 | $4D176..$4D342 | 3 | 803 | 06 22 |
| 18 / $12 | $4D342..$4D57E | 4 | 902 | 06 22 |
| 19 / $13 | $4D57E..$4D8DA | 4 | 1098 | 14 |
| 20 / $14 | $4D8DA..$4DC06 | 4 | 1034 | 02 08 16 |
| 21 / $15 | $4DC06..$4DED2 | 4 | 1019 | 04 |
| 22 / $16 | $4DED2..$4E144 | 4 | 899 | 01 09 21 28 |
| 23 / $17 | $4E144..$4E39E | 4 | 883 | 01 09 21 28 |
| 24 / $18 | $4E39E..$4E6F4 | 4 | 1275 | — |
| 25 / $19 | $4E6F4..$4E9DE | 4 | 1103 | 0A |
| 26 / $1A | $4E9DE..$4ED0A | 4 | 1109 | 0A |
| 27 / $1B | $4ED0A..$4EFDC | 4 | 1031 | 0A |
| 28 / $1C | $4EFDC..$4F1DE | 3 | 682 | 0F |
| 29 / $1D | $4F1DE..$4F410 | 3 | 717 | 0F |
| 30 / $1E | $4F410..$4F6AC | 4 | 827 | 0F |
| 31 / $1F | $4F6AC..$4F8F4 | 4 | 772 | 0F |
| 32 / $20 | $4F8F4..$4FB10 | 5 | 910 | 05 0D 22 |
| 33 / $21 | $4FB10..$4FD54 | 3 | 867 | 05 0D 22 |
| 34 / $22 | $4FD54..$4FF92 | 3 | 986 | 23 24 25 |
| 35 / $23 | $4FF92..$5029A | 4 | 1224 | — |
| 36 / $24 | $5029A..$50520 | 3 | 974 | 13 |
| 37 / $25 | $50520..$50798 | 4 | 1013 | 13 |
| 38 / $26 | $50798..$509FE | 4 | 1010 | 13 |
| 39 / $27 | $509FE..$50C58 | 4 | 1048 | 13 |
| 40 / $28 | $50C58..$50EE2 | 4 | 1031 | 12 1F 27 |
| 41 / $29 | $50EE2..$5111C | 5 | 957 | 12 1F 27 |
| 42 / $2A | $5111C..$5131A | 5 | 891 | 12 1F 27 |
| 43 / $2B | $5131A..$51464 | 5 | 654 | 12 1F 27 |
| 44 / $2C | $51464..$517A4 | 3 | 1136 | 11 26 |
| 45 / $2D | $517A4..$51A70 | 4 | 996 | 11 26 |
| 46 / $2E | $51A70..$51CA4 | 5 | 856 | 11 26 |
| 47 / $2F | $51CA4..$51DE8 | 5 | 670 | 11 26 |
| 48 / $30 | $51DE8..$51F4A | 2 | 632 | 1C |
| 49 / $31 | $51F4A..$520E2 | 2 | 576 | 1C |
| 50 / $32 | $520E2..$523EA | 4 | 1171 | 20 |
| 51 / $33 | $523EA..$52704 | 4 | 1273 | 20 |
| 52 / $34 | $52704..$5297A | 5 | 961 | 25 |
| 53 / $35 | $5297A..$52AFA | 5 | 716 | 25 |
| 54 / $36 | $52AFA..$52D60 | 4 | 1028 | 23 24 |
| 55 / $37 | $52D60..$52F9E | 3 | 937 | 23 24 |
| 56 / $38 | $52F9E..$531CE | 4 | 948 | 24 |
| 57 / $39 | $531CE..$53338 | 4 | 750 | 24 |
| 58 / $3A | $53338..$53652 | 4 | 1130 | 08 0D 15 16 19 |
| 59 / $3B | $53652..$53914 | 3 | 1016 | 03 07 1A 1B |
| 60 / $3C | $53914..$53C22 | 4 | 1146 | 0E |
| 61 / $3D | $53C22..$53EEC | 5 | 1044 | 0E |
| 62 / $3E | $53EEC..$54200 | 4 | 1105 | 0E |
| 63 / $3F | $54200..$5472C | 6 | 2217 | — |
| 64 / $40 | $5472C..$54A6A | 4 | 1315 | 20 |
| 65 / $41 | $54A6A..$54D7A | 3 | 1127 | 10 |
| 66 / $42 | $54D7A..$550A4 | 5 | 1141 | 10 |
| 67 / $43 | $550A4..$55356 | 5 | 1123 | 10 |
| 68 / $44 | $55356..$55644 | 5 | 1156 | 10 |
| 69 / $45 | $55644..$558BA | 5 | 1013 | 09 28 |
| 70 / $46 | $558BA..$55ADC | 2 | 776 | — |
| 71 / $47 | $55ADC..$55CFE | 2 | 775 | — |
| 72 / $48 | $55CFE..$55F20 | 2 | 775 | — |
| 73 / $49 | $55F20..$55FBA | 3 | 155 | — |
| 74 / $4A | $55FBA..$56138 | 3 | 387 | — |
| 75 / $4B | $56138..$5632E | 3 | 716 | — |
| 76 / $4C | $5632E..$5654E | 3 | 765 | — |
| 77 / $4D | $5654E..$56792 | 3 | 787 | — |
| 78 / $4E | $56792..$569FA | 3 | 580 | — |
| 79 / $4F | $569FA..$56C74 | 3 | 522 | — |
| 80 / $50 | $56C74..$56F06 | 3 | 370 | — |
| 81 / $51 | $56F06..$5719E | 3 | 269 | — |
| 82 / $52 | $5719E..$573C0 | 2 | 774 | — |
| 83 / $53 | $573C0..$575E2 | 2 | 773 | — |
| 84 / $54 | $575E2..$57804 | 2 | 773 | — |
| 85 / $55 | $57804..$57808 (empty) | 0 | 0 | — |
| 86 / $56 | $57808..$5780C (empty) | 0 | 0 | — |
| 87 / $57 | $5780C..$57810 (empty) | 0 | 0 | — |
| 88 / $58 | zero pointer | 0 | 0 | — |
| 89 / $59 | zero pointer | 0 | 0 | — |
| 90 / $5A | zero pointer | 0 | 0 | — |
| 91 / $5B | zero pointer | 0 | 0 | — |
| 92 / $5C | zero pointer | 0 | 0 | — |
| 93 / $5D | zero pointer | 0 | 0 | — |
| 94 / $5E | zero pointer | 0 | 0 | — |
| 95 / $5F | zero pointer | 0 | 0 | — |

## Reproduce and verify

The generator uses only the Python standard library and accepts the known
unpacked reference or the byte-identical reconstruction. From the project
root, run:

```sh
python3 tools/render-fighter-pose-atlas.py --image build/reconstructed.bin
python3 tools/render-fighter-pose-atlas.py --image build/reconstructed.bin --check
```

The first command writes this guide, the SVG, JSON catalog and data-only
annotation fragment. `--check` recomputes them and requires exact text
equality without modifying any output. `--output-dir`,
`--animation-manifest` and `--annotations-output` can select other paths.
The generator rejects an input with the wrong length or SHA-256:

```text
009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d
```

Validation covers all 96 entries, all packet bounds, exact list endings,
the 243 move entries against the binary, and all mirrored rasters. A separate
implementation of `DrawFighterSlot0`'s `ROR.L`, `SWAP`, mask-and-OR operations
and four-plane scanline layout matches the direct raster for all 85
drawable poses at all eight coarse-X alignments: **680 comparisons**.
The SVG is built from integer pixel runs with crisp edges and has no linked
images, scripts or external fonts.

This verifies a static reconstruction of the packet data and painter
geometry. It does not reproduce gameplay timing, live palette changes,
collision decisions, sound or the additional overlay renderers. The
assembly and whole-image preservation gates remain in
[verification.txt](verification.txt); the underlying engine contracts are
explained in [fighting-engine.md](fighting-engine.md).
