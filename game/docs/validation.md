# Validation

Run the commands below from `game/`. `tools/run-racket.sh` sets up the local
development Racket and collections for these checks. The reference run used
Racket CS 9.3.0.8-2026-09-23-f50aa3eeb3 and the local Skia/racket-audio checkouts.
Python asset checks require Pillow; the maintenance checks use the standard library.

```sh
./tools/run-racket.sh tools/racket/check-house-style.rkt
./tools/run-racket.sh tools/racket/run-tests.rkt --model
./tools/run-racket.sh tools/racket/run-tests.rkt --presentation
python3 tools/python/run.py check-layout
python3 tools/python/run.py check-readmes
python3 tools/python/run.py test-maintenance
python3 tools/python/run.py validate
```

The explicit suite inventory is [suites.json](../tests/suites.json). Model tests
include original embedded tests, pure replays, temporary score stores and fake
worker/device drivers. Presentation tests exercise offscreen logical images.
Native checks open windows/devices; they are a separate opt-in group:

```sh
./tools/run-racket.sh tools/racket/run-tests.rkt --native
./tools/run-racket.sh tools/racket/pause-scenery-smoke.rkt --native metal
./tools/run-racket.sh tools/racket/music-restart-smoke.rkt --count 5
python3 tools/python/run.py test-captures
```

The native runner sets `IKPLUS_TEST_SDL3=1`, so the SDL virtual-controller case
actually executes. It does not claim a new physical NES30 test. Existing recorded
NES30 fixtures cover assignments, Fire edges, releases and disconnects. Windows
and Linux native behavior requires testing on those platforms.

The audio workflow installs the published native package on macOS, Linux and
Windows and exercises both libsoxr resampling and a libao WAV write. It sets
`IKPLUS_TEST_NATIVE_AUDIO=1` for `raco test audio/tests/sample-bank-tests.rkt`
from this directory. Use `racket tools/racket/audio-smoke.rkt --live` after
installing the audio libraries for a check on a machine with an output device.

## Module composition checks

The application now uses ordinary module constructors and explicit callback wiring.
`app/tests/actions-tests.rkt` verifies that restart consumes held input before scene
replacement, that a failed input boundary stops replacement, and that commands
reach the owning component. `diagnostics/tests/timing-tests.rkt` checks independent
clock and measurement histories as well as the existing bounded-ring behavior.
`app/tests/lifecycle-tests.rkt` exercises real startup rollback and two simultaneously
open windows, including closing one while the other continues rendering.

Run the model, presentation and native groups above after changing the wiring.
The historical refactor results below describe the earlier subsystem extraction;
they are not measurements of this constructor conversion.

The constructor conversion passed 733 model checks, 20 offscreen presentation
checks and 11 native macOS checks, plus the Metal pause/resume/shutdown smoke test.
Compilation, house style, layout, README inventory and Python maintenance checks
also passed. Native controller coverage used SDL virtual devices; no new physical
NES30 or Windows/Linux trial was performed for this change.

## Baseline and replacement checks

The saved pre-refactor tree had one failure among 475 Racket checks: a controller
Fire assertion expected no action during pause. The implemented animated pause
returns `pause-fire`; the expectation now reflects that existing behavior.
The old Python validator also failed at an exact whitespace/adjacency assertion.
The saved native idle-loop suite had four failures because it used P as a full
freeze after animated pause was introduced. Native replay now uses an explicit
test freeze, and synthetic key events explicitly activate their window.

Formatting is checked with the Racket reader, not delimiter counting. Source
assertions removed from the old validator are recorded in
[legacy-validation-assertions.json](legacy-validation-assertions.json). Their
coverage is assigned below; independent numeric, mask, palette and binary hashes
remain in the Python validator.

| Previous source-layout check | Behavioral replacement |
| --- | --- |
| Literal shield vectors and periscope/ambient/Pac-Man tables | Evaluated private vectors from `validation-data.rkt`, independently compared to R66/extractor tables; existing shield/scenery model tests. |
| Embedded water and foam vectors | All twelve evaluated tables from `validation-data.rkt` compared with the retained extraction JSON, including every shape row and duplicate offset; existing water/foam model tests and atlas/palette checks. |
| Embedded scenery and pause tables | Evaluated constants compared with the retained scenery JSON, including candidate-array slices, signed word decoding and +32-pixel placement; extraction provenance hashes and existing scenery/pause replays. |
| Embedded hit-reaction data | Both seven-step move streams, eight pose spans and 64 shadow rows compared with `reactions.json`; PNG raster hashes, full pose/placement sequences and existing shadow checks. |
| Collision snippets, bitplane sizes, -32 X, shield priority | Ball/shield/contact suites and 108,864 packed intersections plus 16,128 reaction intersections against the independent pixel oracle. |
| Font function/upload spelling and HUD text | Byte/glyph atlas oracle, `graphics/tests/presentation-tests.rkt`, scene pixel tests and native bomb FPS toggle. |
| CLI defaults/capture renderer selection | `app/tests/options-tests.rkt` and complete native capture matrix. |
| Gap ring/p95/reset literals | `diagnostics/tests/timing-tests.rkt`; actual bounded ring capacity and pause/reset behavior. |
| Trace record/ring/overwrite/shutdown snippets | Embedded `diagnostics/event-trace.rkt` tests and native restart/automatic five-second CSV save. |
| Timer callback order/restart GC snippets | Unchanged extracted callback bodies, clock revision tests, existing audio worker reset tests and native pause/restart checks. |
| Scenery integration, preview flags, atlas lifecycle and capture snippets | Embedded scenery tests, scheduler replays, native raster/Metal smoke and complete PNG/CSV/viewer exports. |
| Bomb FPS callback extracted from `main.rkt` | `bonus/bomb/tests/ui-tests.rkt` reads actual rendered pixels; campaign HUD/round selection remains covered by campaign presentation tests. |
| Hand-counted delimiters | Reader-based house-style/dependency inventory and actual Racket compilation. |

Reference source extraction checks (requires the repository’s R66 reconstruction):

```sh
python3 tools/python/run.py test-retail-fight
python3 tools/python/run.py test-retail-bomb
python3 tools/python/run.py test-retail-music
python3 tools/python/run.py test-retail-title
python3 tools/python/run.py test-retail-highscores
python3 tools/python/run.py extract-retail-scenery --check
```

Run `--help` on the dispatcher or an extraction command for its input/output
options. Use `--check` to compare prepared banks without rewriting them. Preview
commands explicitly regenerate their files under `docs/reference/previews/`.

## Refactor evidence

The detailed results are recorded in [refactoring-results.json](refactoring-results.json).
Prepared assets are compared byte-for-byte with the saved pre-refactor tree,
including the relocated mask JSON. Reader-datum hashes verify that the formatting
pass preserves expressions and literal strings. Existing model/replay fixtures
remain unchanged.

All five actual native raster exports completed: periscopes 512, ambient 1,024,
birds 1,024, Pac-Man 256 and leaf-eater 768. The checker decodes every PNG,
checks every frame number in the CSV, and verifies the copied viewer’s links.
Generated outputs remain in ignored capture folders and are not packaged as assets.

The native idle-loop checks cover human takeover, multiplayer assignment,
late score-store completions, focus/disconnect behavior, restart auto-save and
closing while work is pending. The native bomb check exercises the real F-key
callback. Pure tests alone are not evidence of GPU or audio device behavior;
those results are recorded separately.

The completed automated run passed 723 model checks and 20 offscreen presentation checks.
The native macOS checks passed idle-loop transitions (7 cases), bomb FPS toggling,
SDL virtual-device input and startup rollback/repeated close. Raster and Metal
pause windows both opened, received controls and closed.

Matched five-second windowed fight traces used seed `#x1988`, speed 2, hidden
Diagnostics, sound off and controller input off. Mean render intervals were
20.415 → 20.088 ms for raster and 20.131 → 20.070 ms for Metal. These short runs
show no sustained pacing regression; they are not a claim of a speed improvement.
The raw summary is included in `refactoring-results.json`.

Both the saved baseline and refactored audio accepted five live pre-GC restart
reserves at zero gain. The largest refactored reservation preparation was 1.735 ms;
the largest observed GC pause was 60.634 ms. This smoke check verifies the reserve
handshake and continued worker readiness, not a measured native underrun count.
No new physical NES30 trial was performed during this refactor.
