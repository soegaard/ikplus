# diagnostics/captures

## Responsibility

Recorded reference showcases, batched PNG export and cancellation/cleanup.

[Parent directory](../README.md) · [Game overview](../../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [ambient.rkt](ambient.rkt) | Records and exports ambient, bird, Pac-Man and leaf-eater showcase frames. |
| [config.rkt](config.rkt) | Defines capture lengths, portable output/viewer paths and immutable frame records. |
| [periscope.rkt](periscope.rkt) | Records and exports the 512-tick periscope showcase with cancellation and cleanup. |
| [session.rkt](session.rkt) | Reports whether a reference capture currently owns the scene service. |
| [viewers/](viewers/README.md) | Standalone HTML viewers copied next to generated capture PNGs and CSV data. |
