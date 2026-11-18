# tools/racket

## Responsibility

Racket-native test runners, checkers, captures and bounded device/window probes.

[Parent directory](../README.md) · [Game overview](../../README.md)

Run commands from the game root through `./tools/run-racket.sh`. Device/window probes are explicit executables; the test runner does not discover and execute them as ordinary tests.

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [attract-smoke.rkt](attract-smoke.rkt) | Bounded deterministic/native idle-loop smoke runs. |
| [audio-smoke.rkt](audio-smoke.rkt) | Effect playback/device probe and PCM/WAV smoke output. |
| [ball-demo.rkt](ball-demo.rkt) | Command-line demonstration of deterministic ball motion. |
| [build-christmas-assets.rkt](build-christmas-assets.rkt) | Build seasonal art from the maintained source manifest. |
| [check-house-style.rkt](check-house-style.rkt) | Reads Racket source locations and reports missing documentation or formatting violations. |
| [christmas-contact-sheet.rkt](christmas-contact-sheet.rkt) | Draw a reference sheet for seasonal sprite placement. |
| [christmas-smoke.rkt](christmas-smoke.rkt) | Seasonal replay and bounded native input/render checks. |
| [controller-test.rkt](controller-test.rkt) | Interactive controller probe and saved event recording. |
| [module-inventory.rkt](module-inventory.rkt) | Reads relative module dependencies for layout validation without executing modules. |
| [music-restart-smoke.rkt](music-restart-smoke.rkt) | Exercise audio/music continuity through repeated restarts. |
| [music-smoke.rkt](music-smoke.rkt) | Render/probe the original score and individual music voices. |
| [pause-scenery-smoke.rkt](pause-scenery-smoke.rkt) | Bounded animated-pause and scenery native checks. |
| [run-tests.rkt](run-tests.rkt) | Runs explicitly classified model, presentation or native tests with the selected Racket. |
| [title-capture.rkt](title-capture.rkt) | Capture title animation reference frames. |
| [validation-data.rkt](validation-data.rkt) | Exports evaluated private lookup tables for independent Python asset oracles. |
| [tests/](tests/README.md) | Regression checks for the tools/racket subsystem; production code is in the parent folder. |
