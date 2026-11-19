# scenery

## Responsibility

Original ambient scheduler and water, foam, leaf, periscope and creature animation.

[Parent directory](../README.md) · [Game overview](../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [ambient.rkt](ambient.rkt) | Fish, spiders, birds, crawlers, visitors and their recorded views. |
| [background.rkt](background.rkt) | Leaf and periscope animation state, original scripts and showcase views. |
| [foam.rkt](foam.rkt) | Foam byte updates, documented retail offset vectors and indexed backdrop access. |
| [render.rkt](render.rkt) | Draws courtyard layers and recorded scenery views through explicit application interfaces. |
| [session.rkt](session.rkt) | Single-event scenery selection, random draw order and mode gates. |
| [water.rkt](water.rkt) | Water state and documented retail phase, shape, mask and shoreline vectors. |
| [tests/](tests/README.md) | Regression checks for the scenery subsystem; production code is in the parent folder. |

## Water and foam table formats

`water.rkt` and `foam.rkt` embed their fixed lookup tables as immutable Racket
vectors. Each definition documents its element type, dimensions, units, indexing
and original Amiga address. Water copies its initial phases into mutable state
for each world; the lookup vectors themselves never change.

Water maps each of 21 row phases through a 32-entry oscillation table and a
21-by-12 shape table to one of nine reflection variants. The same variant selects
two eight-pixel masks, with low bits growing from the right and high bits from
the left. Eighteen shoreline sites pair framebuffer offsets with indices into
the live low/high mask arrays. Foam uses three vectors of 64, 32 and 64 byte
displacements; these are offsets in the original 160-byte-per-row planar layout,
not pixel coordinates. The source comments include conversion examples.

The JSON files [retail_water_tables.json](../assets/retail_water_tables.json) and
[retail_foam_tables.json](../assets/retail_foam_tables.json) remain extraction
references for the [Python scenery tools](../tools/python/scenery/README.md).
They support offline atlas rebuilding and previews; neither is loaded by the
game. The water atlas and foam backdrop/palette remain external graphics assets.
`python3 tools/python/run.py validate`, run from the game root, compares all
twelve embedded tables with those references as well as checking the artwork.

The reconstructed source documents the original widths and consumed ranges in
[water-layout.md](../../amiga/ikplus-amiga-source-r66/docs/water-layout.md), and
the animation and painting rules in
[water-runtime-contracts.md](../../amiga/ikplus-amiga-source-r66/docs/water-runtime-contracts.md).
