# tools/python/scenery

## Responsibility

Original scenery extraction and explicit offline preview generation.

[Parent directory](../README.md) · [Game overview](../../../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [__init__.py](__init__.py) | Declares the offline Python package; importing it performs no work. |
| [extract_background_animations.py](extract_background_animations.py) | Extract leaf/periscope pixels and apply original blit stencils. |
| [extract_retail_ambient.py](extract_retail_ambient.py) | Extract pixel-exact fish/bird/crawler/spider/visitor art and metadata. |
| [extract_retail_foam.py](extract_retail_foam.py) | Extract water/foam displacement tables and associated data. |
| [extract_retail_periscope_mask.py](extract_retail_periscope_mask.py) | Recover the original periscope stencil from the retail image. |
| [extract_retail_scenery.py](extract_retail_scenery.py) | Package the shared scenery and animated-pause control tables. |
| [extract_retail_water.py](extract_retail_water.py) | Recover original reflection and shoreline animation tables. |
| [make_ambient_preview.py](make_ambient_preview.py) | Render ambient/Pac-Man reference sheets. |
| [make_fish_pillar_comparison.py](make_fish_pillar_comparison.py) | Reproduce fish/pillar masking comparisons. |
| [make_periscope_comparison.py](make_periscope_comparison.py) | Compare periscope frames/locations between preserved variants. |
| [make_scenery_preview.py](make_scenery_preview.py) | Render water and masked-periscope scenery preview. |
