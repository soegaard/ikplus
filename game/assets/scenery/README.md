# assets/scenery

## Responsibility

Offline extraction reference and provenance for original scenery and pause tables.

[Parent directory](../README.md) · [Game overview](../../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [manifest.json](manifest.json) | Extracted tables, source addresses and hashes checked against embedded Racket constants; not loaded by gameplay. |

Runtime values live beside their consumers in [scenery](../../scenery/README.md)
and [fight/pause.rkt](../../fight/pause.rkt). Extraction-only tables remain here.
`python3 tools/python/run.py validate` checks the consumed values and conversions;
`python3 tools/python/run.py extract-retail-scenery --check` additionally compares
this entire file with the R66 source reconstruction. Run both from the game root.
