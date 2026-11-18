# game

## Responsibility

Scene-independent numeric rules, timing, player definitions and service context.

[Parent directory](../README.md) · [Game overview](../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [control-tables.rkt](control-tables.rkt) | Reads shared original control tables without depending on fight or scenery state. |
| [number.rkt](number.rkt) | Implements byte/word wrapping and packed-BCD arithmetic. |
| [pause-control.rkt](pause-control.rkt) | Coordinate full freezes and explicit resume requirements. |
| [players.rkt](players.rkt) | Player-count rules, roster/color definitions and input-code validation. |
| [random.rkt](random.rkt) | Implements the original 16-bit random recurrence; consumers retain their own streams. |
| [service-context.rkt](service-context.rkt) | Published master byte, original mode and border-gate context. |
| [timing.rkt](timing.rkt) | Defines 50 Hz service intervals and title/audio synchronization delays. |
| [tests/](tests/README.md) | Regression checks for the game subsystem; production code is in the parent folder. |
