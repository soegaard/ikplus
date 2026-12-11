# Stored fonts and readable HUD records (R17)

![All 64 eight-row HUD records and 48 five-row scene records, decoded from the original bytes](font-atlas.svg)

The atlas shows **all 112 stored glyph records**. It decodes the row bytes
directly, with bit 7 at the left and the first byte at the top. Colors,
spacing and card borders belong to this diagnostic display; they do not
represent the game's live Copper palette or text placement.

R17 also formats **640 bytes** in the assembly as sixteen color-mask records
and sixty-four HUD glyph records. It gives each record a numeric index and
shows its actual field widths. The existing five-row scene-font formatting
is retained. No new glyph names, code ranges or behavior are inferred.

The reproducible evidence is in [font-layout.json](font-layout.json). The
[atlas renderer](../tools/render-font-atlas.py) checks the reference image,
the retained [R7 text catalog](text-scripts.md) and [R10 painter contracts](text-painter-contracts.md).
The [font formatter](../tools/format-hud-font-data.py) changes only data
representation in the source, preserving all original bytes and meaningful
comments.

## What the player sees

The HUD uses eight-row records for digits, letters and small graphical
elements. Scene messages use a separate five-row font. Records in the two
fonts do not have interchangeable byte codes. The atlas leaves HUD records
identified by numeric ID, including records that look like pieces of larger
graphics and records containing only zeros.

The two painters also treat their background differently. The HUD writes a
complete cell into both fixed framebuffers: source-zero pixels become palette
index zero. The scene painter affects only set source bits in the selected
drawing buffer. An all-zero scene glyph therefore advances the column while
leaving the picture intact. These are the established R10 contracts, not new
visual observations from a running game.

## How the data is represented

All addresses are runtime addresses. Subtract `$600` for file offsets; range
ends below are exclusive.

| Area | Extent | Stored representation | R17 treatment |
| --- | --- | --- | --- |
| `PlanarTextColorMasks` | `$8E1E..$8E9E` | 16 records of four words; 128 bytes | One `DC.W` row per palette index |
| `Font8x8Rows` | `$8E9E..$909E` | 64 records of eight bytes; 512 bytes | One `DC.B` row per glyph |
| `Font8x5Rows` | `$909E..$918E` | 48 records of five bytes; 240 bytes | Existing source formatting retained; all records included in atlas |

The formatter's single span is `$8E1E..$909E`, exactly **640 bytes** and
**80 records**. Its two existing start labels and following scene-font label
already establish the boundaries, so this pass does not add synthetic labels
for each table element.

### Four color-mask words

For palette index `c`, word `p` in the record is `$FFFF` if bit `p` of `c`
is one, and zero otherwise. The four words correspond to planes 0, 1, 2 and 3.
For example, index 5 has words:

```asm
        DC.W    $FFFF,$0000,$FFFF,$0000
```

The HUD loads them through `MOVEM.W`, then ANDs each font row byte with the
appropriate mask before writing its plane byte. These are per-plane bit
masks. The RGB color associated with index 5 is controlled elsewhere by
palette state and is not encoded by these four words.

### Eight row bytes per HUD glyph

The HUD painter masks the requested glyph word with `$3F`, then multiplies
it by eight. Its source address is therefore:

```text
$8E9E + 8 * (requested_glyph & $3F)
```

The stored record for numeric ID `$00` at `$8E9E` becomes:

```asm
        DC.B    $00,$3C,$66,$6E,$76,$66,$3C,$00
```

These are eight successive scanlines. No palette data or row pointers are
embedded in the record. Rendering every bit of every record accounts for
4,096 HUD source-pixel positions.

Thirteen HUD IDs have all-zero rows:

```text
$0A, $0E, $10, $2B, $2F, $30, $31, $36, $37, $38, $3C, $3E, $3F
```

The retained high-score analysis establishes `$0A` as a formatter-selected
blank. The other zero records are displayed and preserved without assigning
them intended names. Numeric IDs also avoid turning a resemblance in the
atlas into an unsupported claim about a caller's use.

### Five-row scene records and the last stored code

The scene font has 48 five-byte records, corresponding to encoded values
`$30..$5F`. Its 1,920 source-pixel positions are shown below the HUD font in
the atlas. The only all-zero scene record is index `$10`, encoded `$40`.

The ordinary scene-script literal gate accepts `$30` through `$5E`, inclusive.
The stored `$5F` record is shown with an asterisk because it lies outside that
gate. Its presence in the font does not prove an ordinary script displays it.
The direct scene painter has a wider raw input domain and no local font-bound
check; the atlas covers the stored allocation, not every address its raw
arithmetic could form. The [text-painter guide](text-painter-contracts.md)
records the retained high-byte and signed-displacement qualifications.

## Evidence and validation

The renderer pins the entire loaded image and the canonical R7/R10 catalogs.
It checks ten consumer instruction blocks, comprising **89 instructions**, for
the glyph masks, base addresses, row counts, palette-mask selection and scene
literal gate. Source data formatting and symbol spelling do not change the
result.

The atlas has **6,016 source-pixel positions**, of which **1,953 are set**.
The checker parses the emitted SVG rectangles back into bytes and compares
every row with the original font. It checks all 112 groups, pixel dimensions,
bounds and duplicates. The SVG was also rendered and visually inspected for
readable labels, complete glyphs and unclipped footnotes.

The source formatter checks every original value and boundary before writing.
It reuses the strict R16 data reader in an isolated module namespace with
font-specific generated comments. Original labels and meaningful comments
retain their byte offsets. Mechanical disassembler data comments are replaced
by record descriptions. A marker at a valid field boundary can split a display row;
a marker inside a two-byte mask scalar is rejected.

After a verified build, reproduce both outputs and check the assembly with:

```sh
python3 tools/render-font-atlas.py \
  --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/format-hud-font-data.py source/ikplus.asm \
  --original build/reconstructed.bin --check
```

Without `--check`, the renderer writes only `font-layout.json` and
`font-atlas.svg`; the formatter updates only the supplied source path. The
guide and [annotation fragment](../disassembly/annotations/font-layout.cnf)
are maintained separately. Full reassembly remains the independent final
check that readable data directives emit exactly the original image.
