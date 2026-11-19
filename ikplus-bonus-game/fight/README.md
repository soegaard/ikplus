# fight

## Responsibility

Three-fighter combat, original animation/AI/contact rules, scoring and frame publication.

[Parent directory](../README.md) · [Game overview](../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [ai.rkt](ai.rkt) | Computer opponent choice and move selection. |
| [animation.rkt](animation.rkt) | Original fighter move/pose interpreter and displacement. |
| [bank.rkt](bank.rkt) | Original fighter art, move tables and addressed data access. |
| [composite.rkt](composite.rkt) | Compose fighter frames and build their raster-dependent palette. |
| [contact.rkt](contact.rkt) | Resolve fighter contact and attacks. |
| [hud.rkt](hud.rkt) | Fight HUD, belt display, glyphs and scene messages. |
| [input.rkt](input.rkt) | Facing/context-sensitive move translation; extract only the boolean control encoder. |
| [messages.rkt](messages.rkt) | Speaker/message state and published text placement. |
| [painter.rkt](painter.rkt) | Indexed fighter/sprite drawing and combined floor-shadow filtering. |
| [palette-indices.rkt](palette-indices.rkt) | Named extra palette indices used by fighter composition. |
| [pause.rkt](pause.rkt) | Embedded pause anchors/choreography, saved positions and six-body presentation. |
| [random.rkt](random.rkt) | Fight-specific bounded random selection over the shared word generator. |
| [render.rkt](render.rkt) | Cache composed fighter images and present raster/GPU resources. |
| [round.rkt](round.rkt) | Round clock, phase changes, results and continuation rules. |
| [rules.rkt](rules.rkt) | Ranking and local multiplayer result calculation. |
| [score.rkt](score.rkt) | Score/point awards and belt rank/color/name conversion. |
| [session.rkt](session.rkt) | 50 Hz fight service, published frames and fight-level commands. |
| [sound.rkt](sound.rkt) | Fight sound requests, priority and promotion. |
| [state.rkt](state.rkt) | Fighter, round, state and published-display structures. |
| [tests/](tests/README.md) | Regression checks for the fight subsystem; production code is in the parent folder. |

## Pause tables

`pause.rkt` embeds three starting anchors and thirteen move IDs as immutable
vectors, with their original addresses, indexing and units documented beside them.
The anchors use two-pixel units. Each dancer advances its choreography cursor at
an interruptible animation frame, then wraps at the end of the move list.
[The scenery manifest](../assets/scenery/manifest.json) retains the extracted
bytes and hashes for offline validation; pausing does not load that JSON file.
