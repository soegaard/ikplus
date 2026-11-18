# input

## Responsibility

Keyboard/controller observations, edge consumption, multiplayer assignments and action encoding.

[Parent directory](../README.md) · [Game overview](../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [actions.rkt](actions.rkt) | Map controller button edges to scene actions and logical game codes. |
| [controller.rkt](controller.rkt) | Device samples, polling interface and lazy native driver loading. |
| [encoding.rkt](encoding.rkt) | Encodes direction and Fire booleans into the original fight byte and shield nibble. |
| [keyboard.rkt](keyboard.rkt) | Tracks held and consumed keyboard keys without depending on a scene implementation. |
| [players.rkt](players.rkt) | Per-player device ownership, input sampling and recovery. |
| [profiles.rkt](profiles.rkt) | Button masks, supported profiles and controller mapping policy. |
| [scene-actions.rkt](scene-actions.rkt) | Maps keys and clicks to scene commands while respecting pause and capture state. |
| [sdl3.rkt](sdl3.rkt) | SDL3 FFI, discovery, polling and NES30 mapping loading. |
| [state.rkt](state.rkt) | Held controls, consumption, focus, release gates and connection generations. |
| [mappings/](mappings/README.md) | Measured SDL3 controller mappings; the NES30 profile is limited to the verified USB GUID. |
| [tests/](tests/README.md) | Regression checks for the input subsystem; production code is in the parent folder. |
