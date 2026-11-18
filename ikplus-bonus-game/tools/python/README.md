# tools/python

## Responsibility

Offline extraction, asset verification, previews and trace analysis, invoked through run.py.

[Parent directory](../README.md) · [Game overview](../../README.md)

Use `python3 tools/python/run.py --list` from the game root. Pass a command followed by its arguments. Asset/image commands require Pillow; source extraction also requires R66 under the repository’s `amiga/`.

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [run.py](run.py) | Lists and dispatches named Python commands through normal package modules. |
| [audio/](audio/README.md) | Extraction and independent checks for original effect and music sample banks. |
| [bonus/](bonus/README.md) | Bonus masks, reaction/bomb artwork and independent collision/arithmetic oracles. |
| [common/](common/README.md) | Shared project paths, R66 byte/listing readers, palette recovery and tool inventory helpers. |
| [diagnostics/](diagnostics/README.md) | Read-only GUI-event CSV analysis; no runtime dependency. |
| [fight/](fight/README.md) | Original combat tables/art extraction and independent bank checks. |
| [highscore/](highscore/README.md) | Original Top 50 tables/border extraction and independent bank checks. |
| [scenery/](scenery/README.md) | Original scenery extraction and explicit offline preview generation. |
| [title/](title/README.md) | Original title-bank extraction and deterministic validation. |
| [validation/](validation/README.md) | Asset, layout, README and full native capture verification commands. |
