# Title panels: fixed rectangles, transparency and boundary rows

R14 follows the complete title-panel helpers at `$5974..$5B30`, the
full-screen clear at `$4E9E`, and the center fill at `$50C2`. The names in
the assembly already identified the logo, credits and controls panel.
This pass gives their exact source windows, destination rectangles,
ordered writes and return contracts.

The [assembly](../source/ikplus.asm),
[annotation fragment](../disassembly/annotations/title-panel-contracts.cnf),
[machine-readable manifest](title-panel-contracts.json) and
[analyzer](../tools/analyze-title-panel-contracts.py) preserve the evidence.
The [title overview](title-presentation.md) supplies the larger stage
sequence. [Artwork preparation](artwork-preparation.md) explains the
startup conversion these helpers require.

## What the player sees

The title places the logo, credit lettering and keyboard-controls artwork
in a 160-pixel-wide central area. Some operations replace every pixel;
the two masked credit entries preserve the previous picture wherever the
source color is zero. A later operation promotes nonzero credit pixels
to the upper half of the sixteen-color palette.

The exact boundary rows matter when reproducing these effects. The logo
copies one more row than the help panel. The two masked credit panels
share one row. The full credit copy is followed by a lower clearing band
that erases its last two copied rows. These facts follow from the original
address arithmetic and inclusive `DBF` loops; no loop counts are corrected.

All panel helpers write fixed addresses in the **`$70000` framebuffer**.
They do not consult `DisplayFramebufferPtr` or `DrawFramebufferPtr`, and
they leave the `$78000` framebuffer alone. The foreground title setup
selects `$70000` for display at `$24CA`, but that caller relationship is
separate from the helpers' hardcoded destination contract.

## How the data is represented

Startup converts the title and background banks into 200 scanlines of
160 bytes each. A scanline contains four 40-byte bitplane spans. For plane
`p`, byte column `b` and row `y`, the address is:

```text
bank + 160*y + 40*p + b
```

Each audited panel spans twenty bytes per plane: 160 pixels. Five
longwords cover that width. Plane bits combine into a four-bit color index;
the live Copper palette determines the displayed color.

The converted title sheet occupies `$248CA..$2C5CA`, end exclusive.
The converted background begins immediately at `$2C5CA`. The helpers do
not enforce that boundary: the lower and full credit loops read one row
from the next bank.

| Runtime source | Window after startup conversion |
| --- | --- |
| `$248CA`, `TitleGraphicsSheet` | Left half, X 0–159, starting at title row 0 |
| `$248DE`, `TitleHelpPanelBitmap` | Right half, X 160–319, starting at title row 0 |
| `$293CA`, `TitleCreditsBitmap` | Left half, starting at title row 120 |
| `$2ACCA`, `TitleLowerCreditsBitmap` | Left half, starting at title row 160 |
| `$2C5CA`, `BackgroundBitmap` | Background row 0, also the next row after title row 199 |

The manifest records both stored and converted bank hashes. A raw loaded
image cannot be treated as already converted scanline-plane artwork.

## Fixed screen anchors and exact rectangles

The source retains IRA's external equates for addresses outside the loaded
image. The instruction comments now explain their coordinates:

| Address | Coordinate or boundary in the `$70000` screen |
| --- | --- |
| `$7190A` | X 80, Y 40: logo, help and center-fill anchor |
| `$726CA` | X 80, Y 62: upper/full credits and promotion anchor |
| `$73FCA` | X 80, Y 102: lower masked-credit anchor |
| `$7582A` | X 80, Y 141: lower clear-band anchor |
| `$77D00` | One byte past the complete 32,000-byte screen |

All rectangles below include both listed row endpoints. Copies and masks
touch X 80–239 in four destination planes, except promotion, which writes
only plane 3.

| Entry | Source rows | Destination rows | Actual row count | Framebuffer write bytes |
| --- | --- | --- | ---: | ---: |
| `CopyTitleLogoPanel`, `$5974` | Title 0–120, left half | 40–160 | 121 | 9,680 |
| `MaskTitleUpperCredits`, `$59BE` | Title 120–160 | 62–102 | 41 | 3,280 |
| `MaskTitleLowerCredits`, `$59D2` | Title 160–199, then background 0 | 102–142 | 41 | 3,280 |
| `CopyTitleCreditsPanel`, `$5A3E`, copy phase | Title 120–199, then background 0 | 62–142 | 81 | 6,480 |
| Same helper, upper clear | Zero longwords | 40–61 | 22 | 1,760 |
| Same helper, lower clear | Zero longwords | 141–162 | 22 | 1,760 |
| `PromoteTitleCreditPixelsToHighPalette`, `$5AC6` | Current destination planes | 62–142 | 81 | 1,620 |
| `CopyTitleHelpPanel`, `$5AF2` | Title 0–119, right half | 40–159 | 120 | 9,600 |
| `TitleStageClearCenterPanel`, `$50C2`, bitmap phase | Repeated twenty-byte pattern | 40–159 | 120 | 9,600 |

These are write footprints, not counts of bytes whose values necessarily
change. Replacing zero with zero still issues a store.

## Logo and help: replacement copies with different heights

The logo helper starts `D7.W` at 120. Its loop runs 121 times. Each
iteration loads five longwords from one source plane with `MOVEM.L`, then
stores them in the corresponding destination plane, proceeding through
planes 0, 1, 2 and 3. Both cursors advance by 160 bytes per row.

The help helper starts `D7.W` at 119 and uses five longword groups per row.
Within a group it copies planes 0–3, then advances the horizontal source
and destination cursors by four. After five groups, an additional
140-byte adjustment completes the 160-byte row stride.

Both operations replace all four source bits, including color zero.
Neither uses transparency, the scenery stencil, clipping, or a restoration
list. Their ordering differs, but source and destination are disjoint for
these initialized entries.

The logo reaches destination Y 160. The center fill and help copy stop at
Y 159. That extra logo row is outside those two local operations. This
does not prove that it remains visible through the actual title sequence:
intervening stages have their own writes.

## Masked credits: one transparent color and a repeated boundary

For each 32-pixel block, `MaskTitleCreditRows` first forms:

```text
opacity = source_plane0 OR source_plane1 OR source_plane2 OR source_plane3
```

It then stores each destination plane as:

```text
(old_destination_plane AND NOT opacity) OR source_plane
```

In color-index terms, source color zero retains the old destination color;
every nonzero source color replaces all four destination bits. It is not
an OR-only overlay, and there is no separately stored opacity plane.

Both named entry points set `D7.W=40` before entering the common tail, so
each draws 41 rows. The upper entry's final row and the lower entry's first
row use the same source address `$2ACCA` and destination address `$73FCA`.
Applying the same mask twice is idempotent. Under unchanged source and no
intervening writer, upper followed by lower equals a single 81-row masked
composite. The pair issues 6,560 framebuffer write bytes while covering
6,480 distinct bytes.

The lower entry's final source row begins at `$2C5CA`. Startup converts
that background bank separately, so the audit supplies **prepared
background row zero** for this read. The modeled write is real even when
the particular source row is blank or its palette hides the result.

The shared tail does not validate its incoming cursors or `D7.W`. The
documented 41-row bound comes from its two named callers. The audit does
not establish arbitrary direct entry with a raw row count as an ordinary
game path.

## Full credits: the lower clear overwrites two copied rows

`CopyTitleCreditsPanel` first replaces all four planes of an 81-row
rectangle. It then sets up two independent clear cursors and writes
twenty zero bytes per plane for 22 rows in each band.

The resulting row ownership is:

| Destination rows | Final local result |
| --- | --- |
| 40–61 | Upper clear band |
| 62–140 | Seventy-nine retained copied rows |
| 141–142 | Copied first, then overwritten by the lower clear |
| 143–162 | Remaining lower clear band |

Within each 32-pixel group, four top-band plane stores precede four
lower-band plane stores. The entire copy finishes before any clear-band
store begins. The helper issues **2,500 longword stores / 10,000 operational
bytes**. Its union is **9,840 distinct framebuffer bytes**, because 160
copied bytes are subsequently cleared.

The copied row from background-bank row zero is one of the two erased
rows. This distinguishes a source read and temporary write from the final
contents left by the complete helper.

## Promotion and the enclosing credit stage

The promotion helper reads planes 0–2, ORs their bits together, and ORs
that result into the existing plane 3. It writes only plane 3 over the
81-row credit rectangle. The complete color mapping is:

```text
0 -> 0
nonzero_color -> nonzero_color OR 8
```

Thus colors 1–7 become 9–15, color 8 stays 8, and colors 9–15 retain their
indices. Lower-plane bits never change. The helper itself neither reads
nor writes a palette.

`TitleStageIsolateCredits` at `$5062` performs four ordered steps:

1. Copy the full credits and clear the two bands.
2. Copy all sixteen words of `TitleIsolatedCreditPalette` to
   `TitleCurrentPalette`.
3. Promote the credit pixels by changing plane 3.
4. Write one to `TitleStageAdvanceRequested`.

The lower clear has already zeroed Y 141–142 before promotion, so those
rows remain zero in the supplied complete-stage fixtures. This stage
updates palette memory; Copper publication and visible timing belong to
the surrounding dispatcher.

## Two different clearing implementations

### Full screen: literal zero register stores

`TitleStageClearScreen` starts A4 at `$77D00`, clears D0–D6 and A0–A2, and
executes four predecrement `MOVEM.L` groups per loop. Each group stores ten
longwords, giving 160 bytes per loop. `D7.W=199` admits 200 loops, clearing
exactly `[$70000,$77D00)` in descending longword address order. It then
requests stage advancement. No framebuffer pointer field is read.

### Center panel: a runtime pattern borrowed from palette storage

`TitleStageClearCenterPanel` loads five longwords—twenty bytes—from
`TitleBlackPalette` at `$2A1A`. It writes that same pattern into each plane
of the 120-row center rectangle. It then reloads the first sixteen bytes
and stores them at `$2A6A`, replacing current palette entries 8–15, before
requesting advancement.

The stored palette bytes are zero, giving the expected clear. The routine
does not construct zeros. With supplied nonzero bytes in that runtime
source, it repeats a horizontal bit pattern in all four planes, producing
color indices 0 and 15. The synthetic fixtures exercise this dependency
without claiming that ordinary play mutates the black palette.

The complete center stage writes 9,600 framebuffer bytes, sixteen palette
bytes and the two-byte advance word. The complete full-screen stage writes
32,000 framebuffer bytes and that advance word.

## Registers and flags

These helpers do not wrap themselves in a general-register save/restore.
Unlisted registers are retained. Every word-sized counter assignment and
`DBF` operation retains the incoming high word; the enclosing isolation
stage has its own preceding full-register palette loads.

| Entry | Principal return values |
| --- | --- |
| Full-screen clear | D0–D6=0; D7.W=`$FFFF`; A0–A2=0; A4=`$70000` |
| Center fill | D0–D4 contain the five pattern longwords; D7.W=`$FFFF`; A4=`$7640A` |
| Logo | D0–D4 contain the final source plane's five longwords; D7.W=`$FFFF`; A0=`$2946A`; A1=`$764AA` |
| Upper masked credits | D0 is the complemented final opacity; D1 is the final plane-3 result; D6.W=D7.W=`$FFFF`; A0=`$2AD6A`; A1=`$7406A` |
| Lower masked credits | Same D0/D1/counters contract; A0=`$2C66A`; A1=`$7596A` |
| Full credits | D0=0; D6.W=D7.W=`$FFFF`; A0=`$726CA`; A1=`$765EA` |
| Promotion | D0 is the final OR of source planes 0–2; D6.W=D7.W=`$FFFF`; A0=`$7596A`; A1 retained |
| Help | D0–D5 retained; D6.W=D7.W=`$FFFF`; A0=`$7640A`; A1=`$293DE` |

X is retained throughout this audited code. The logo returns N=0, Z=0,
V=0, C=0 from its initial `MOVE.W #120,D7`, because `MOVEM`, `LEA` and
`DBF` do not alter those flags. Full credits return N=0, Z=1, V=0, C=0
after zero stores. Masked credits, promotion and help return N/Z from their
final stored longword, with V/C cleared. The self-advancing clear stages
and stage wrappers finish with `MOVE.W #1` and return N/Z/V/C all zero.

The isolation wrapper's full palette loads overwrite D0–D7 before
promotion overwrites D0 and the low words of D6/D7. Its detailed resulting
registers and ordered stores are retained in the complete-entry traces.
JSR/RTS use a balanced abstract return stack in the model; physical stack
traffic and A7 changes are outside that abstraction.

## Reproduction and evidence limits

```sh
python3 tools/analyze-title-panel-contracts.py \
  --image /path/to/unpacked-ikplus.bin \
  --source source/ikplus.asm --check
```

The checker pins the full reference image and independently decodes all
**144 primary instructions / 568 bytes**, plus **21 supporting instructions
/ 110 bytes**. Every covered source instruction must have the correct
address, opcode bytes, mnemonic and boundary. An extra instruction inside
a covered opcode is rejected. Symbol names never drive execution.

A restricted literal-opcode evaluator is compared with a separately
expressed planar pixel/rectangle contract for **thirteen complete entries
under eight fixtures: 104 complete-entry comparisons**. These compare the
whole supplied memory, general registers, flags and every ordered write.
All primary instruction addresses execute in that set. Four fixtures use
converted retail artwork and four use synthetic artwork; framebuffer
patterns differ, both framebuffer-pointer selections occur, incoming high
register words vary, and nonzero black-palette patterns are included.

The masked compositor additionally executes all **256 source/destination
color pairs** through its actual 32-pixel instruction block. Promotion
executes all **sixteen old color indices** through its literal block.
Four paired-credit compositions and four copy-then-promote compositions
check the overlapping row and erased-boundary consequences.

The manifest records representative trace hashes, exact footprint counts,
rectangle recipes, range-summary hashes, first/last intervals and final
registers. Its compact interval summaries avoid repeating hundreds of
identical row patterns; the checker still compares every byte and store.

These are local memory and pixel-index contracts under the stated inputs.
They do not simulate concurrent writers, Copper scanout, DMA, bus cycles,
prefetch, interrupts or elapsed display time. The work includes no new
retail unpack, emulator capture or observed title-screen defect.
