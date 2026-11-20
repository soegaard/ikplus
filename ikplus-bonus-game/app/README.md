# app

## Responsibility

Desktop application composition, callbacks, state ownership and native resource lifetimes.

[Parent directory](../README.md) · [Game overview](../README.md)

The modules below export constructors returning records of procedures. Each window gets independent component state. Keyword arguments declare the configuration and callbacks each constructor uses; `launch.rkt` wires them before starting native resources. See [architecture](../docs/architecture.md) for startup, shutdown and event ordering.

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [actions.rkt](actions.rkt) | Coordinates user commands and consumes input before restarting a scene. |
| [audio.rkt](audio.rkt) | Owns the audio engine and coordinates sound, music and pause state with the GUI. |
| [clock.rkt](clock.rkt) | Owns the elapsed-time accumulator and revision used to discard stale catch-up work. |
| [command-line.rkt](command-line.rkt) | Schedules the parsed launch command on the GUI eventspace. |
| [input.rkt](input.rkt) | Routes keyboard and controller edges to the active scene and assigned human player. |
| [launch.rkt](launch.rkt) | Constructs per-window components and starts native resources after wiring their callbacks. |
| [lifecycle.rkt](lifecycle.rkt) | Retires input, timers, audio and rendering resources in dependency order on shutdown. |
| [options.rkt](options.rkt) | Parses and validates launch arguments without creating windows or audio devices. |
| [pause.rkt](pause.rkt) | Coordinates whole-window freezes, animated fight pause, single stepping and resume gates. |
| [presenter.rkt](presenter.rkt) | Composites logical frames and presents them through raster or GPU surfaces. |
| [scenery.rkt](scenery.rkt) | Adapts scenery service contexts, previews and scene resets to the application. |
| [scenes.rkt](scenes.rkt) | Owns active scene state, campaign transitions, restart and title/setup selection. |
| [scores.rkt](scores.rkt) | Coordinates the asynchronous score store with scene entry, submission and shutdown. |
| [service.rkt](service.rkt) | Services controller input, 50 Hz scene steps and frame requests in their original order. |
| [startup.rkt](startup.rkt) | Opens resources in order, starts the timer and rolls back a failed startup. |
| [theme.rkt](theme.rkt) | Coordinates XMAS activation, seasonal assets and title/scene presentation. |
| [window.rkt](window.rkt) | Creates the native game window and connects its keyboard, focus and close callbacks. |
| [tests/](tests/README.md) | Regression checks for the app subsystem; production code is in the parent folder. |
