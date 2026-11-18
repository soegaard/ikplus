# tools/python/bonus

## Responsibility

Bonus masks, reaction/bomb artwork and independent collision/arithmetic oracles.

[Parent directory](../README.md) · [Game overview](../../../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [__init__.py](__init__.py) | Declares the offline Python package; importing it performs no work. |
| [extract_ball_masks.py](extract_ball_masks.py) | Extract reference ball opacity masks from the original image. |
| [extract_bonus_reactions.py](extract_bonus_reactions.py) | Extract fighter reaction moves, poses and shadow data. |
| [extract_retail_bomb.py](extract_retail_bomb.py) | Package bomb tables and prepared indexed artwork from R66. |
| [make_bomb_contact_sheet.py](make_bomb_contact_sheet.py) | Render indexed bomb art and kick poses into a contact sheet. |
| [make_collision_masks.py](make_collision_masks.py) | Build provisional collision masks from maintained sprite artwork. |
| [test_retail_bomb.py](test_retail_bomb.py) | Verify bomb data against independent R66 fixtures. |
| [verify_math.py](verify_math.py) | Independent 68000 arithmetic and binary-table checks; replace text delimiter checks. |
| [verify_retail_collision_buffers.py](verify_retail_collision_buffers.py) | Independent oracle for original collision-buffer construction. |
