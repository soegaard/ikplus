# IK+ for Racket and Skia

## Responsibility

This directory contains the playable Amiga-inspired IK+: title and idle demo,
one to three human fighters, alternating ball/bomb bonuses, persistent Top 50,
controller support and Christmas mode. It is the runtime project; the original
Amiga reconstruction lives separately in the repository’s `amiga/` directory.

## Launch

```sh
./run-macos.sh --fullscreen
./run-macos.sh --fight --players 2 --fullscreen
./run-macos.sh --bomb --fullscreen
./run-macos.sh --christmas --fullscreen
```

The launcher selects the sibling development Racket and local Skia/racket-audio
collections. Sound and music start on. Add `--mute`, `--controller off`, or
`--renderer raster` when needed. Use `./run-macos.sh --help` for all flags.
Resource paths also work when the launcher is invoked by absolute path elsewhere.

The launcher finds the `skia` collection in the Skia checkout's `skia-lib/`
directory. `IKPLUS_SKIA` may name either the checkout or the collection directory;
older checkouts with `main.rkt` at their root also work. It automatically rebuilds
stale bytecode for the selected Racket version.

Enter/Space or controller Start/A/B begins play. Arrows/D-pad give directions;
Space or A/B is Fire. B/O on the title opens ball/bomb practice, H opens the Top 50,
R restarts, and Escape returns to the title. P/Start requests animated fight pause;
other scenes fully freeze. Type XMAS on the title to toggle Christmas mode.

See [gameplay](docs/gameplay.md), [controller setup](docs/controllers.md),
[architecture](docs/architecture.md) and [house style](../house-style.md).

## Validation

```sh
./tools/run-racket.sh tools/racket/run-tests.rkt --model
./tools/run-racket.sh tools/racket/run-tests.rkt --presentation
./tools/run-racket.sh tools/racket/check-house-style.rkt
python3 tools/python/run.py check-layout
python3 tools/python/run.py check-readmes
```

[Validation details](docs/validation.md) describe native checks, Pillow/source
requirements, capture verification and the recorded refactor evidence.

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [main.rkt](main.rkt) | Runs the desktop command line and preserves the test-support launch entry point. |
| [run-macos.sh](run-macos.sh) | Launches main.rkt through the shared local development environment. |
| [app/](app/README.md) | Desktop application composition, callbacks, state ownership and native resource lifetimes. |
| [assets/](assets/README.md) | Prepared runtime artwork, lookup banks, original samples and Christmas MODs; no extraction code. |
| [attract/](attract/README.md) | Idle title, computer fight and Top 50 transitions, including generation-safe interruption. |
| [audio/](audio/README.md) | Original effects/music and MOD playback, mixing, audio worker protocol and PCM backend. |
| [bonus/](bonus/README.md) | Bonus game implementations and the small primitives shared by them. |
| [campaign/](campaign/README.md) | Fight progression and per-human ball/bomb turns, qualification and score transfer. |
| [christmas/](christmas/README.md) | XMAS activation, deterministic seasonal state, hats, snow, lights and baubles. |
| [diagnostics/](diagnostics/README.md) | Optional event traces, bounded timing statistics and throttled diagnostic controls. |
| [docs/](docs/README.md) | Current gameplay, controller, architecture and validation guides plus migration evidence. |
| [fight/](fight/README.md) | Three-fighter combat, original animation/AI/contact rules, scoring and frame publication. |
| [game/](game/README.md) | Scene-independent numeric rules, timing, player definitions and service context. |
| [graphics/](graphics/README.md) | Shared image banks, font painting, logical viewport geometry and pure shadow projections. |
| [highscore/](highscore/README.md) | Original Top 50 presentation, initials entry and asynchronous persistent score storage. |
| [input/](input/README.md) | Keyboard/controller observations, edge consumption, multiplayer assignments and action encoding. |
| [scenery/](scenery/README.md) | Original ambient scheduler and water, foam, leaf, periscope and creature animation. |
| [tests/](tests/README.md) | Explicit test-suite classification and portable regression evidence. |
| [title/](title/README.md) | Title-stage animation, planar composition, credits/help cards and multiplayer player setup. |
| [tools/](tools/README.md) | Development launch environment and separate Racket/Python tool collections. |
