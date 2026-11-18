# tools/python/common

## Responsibility

Shared project paths, R66 byte/listing readers, palette recovery and tool inventory helpers.

[Parent directory](../README.md) · [Game overview](../../../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [__init__.py](__init__.py) | Declares the offline Python package; importing it performs no work. |
| [inventory.py](inventory.py) | Lists maintained files and explicitly excludes caches/capture output. |
| [listing.py](listing.py) | Reads verified R66 table/opcode windows and decodes packed planar data. |
| [paths.py](paths.py) | Finds game, asset, tool and R66 source roots independently of cwd. |
| [racket.py](racket.py) | Locates the selected Racket and reads evaluated runtime tables. |
| [recover_retail_colors.py](recover_retail_colors.py) | Recover retail Copper palettes and recolor extracted artwork. |
| [retail_data.py](retail_data.py) | Read addressed numeric data from the R66 source listing. |
