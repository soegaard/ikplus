# graphics

## Responsibility

Shared image banks, font painting, logical viewport geometry and pure shadow projections.

[Parent directory](../README.md) · [Game overview](../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [assets.rkt](assets.rkt) | Loads, uploads and closes shared image banks, including partial-load cleanup. |
| [drawing.rkt](drawing.rkt) | Draws indexed floor-shadow runs and converts raw fixed-point coordinates. |
| [font.rkt](font.rkt) | Maps supported characters to the original 8x8 atlas and draws nearest-sampled text. |
| [geometry.rkt](geometry.rkt) | Defines the logical game image dimensions. |
| [shadows.rkt](shadows.rkt) | Converts packed shadow rows to runs and projects projectile shadows without scene imports. |
| [viewport.rkt](viewport.rkt) | Calculates centered logical-image scaling for the game and taller title panels. |
| [tests/](tests/README.md) | Regression checks for the graphics subsystem; production code is in the parent folder. |
