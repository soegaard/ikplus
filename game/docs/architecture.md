# Subsystem architecture

The desktop application links one private instance of each application component.
The models still run at 50 Hz, and the timer, input and painting callbacks remain
on the same GUI eventspace. The audio place, score-store worker and trace receiver
retain their existing lifetimes. This reorganization adds no service queues,
render threads, or audio buffering.

## Dependency direction

`main.rkt` delegates CLI parsing to `app/command-line.rkt` and retains its
`test-support` launch export. `app/launch.rkt` composes the scene models, rendering,
input, audio and diagnostics. Model modules do not import the application.

| Layer | Responsibility and dependencies |
| --- | --- |
| `game/` | Integer/BCD operations, independent random streams, player rules, service context and timing constants. |
| `input/` | Device discovery, held/consumed input, assignments and scene commands. Boolean encoding no longer imports fight or ball models. |
| `fight/`, `title/`, `highscore/`, `attract/`, `campaign/` | Scene models and their existing explicit service/publication APIs. Campaign imports both bonus models. |
| `bonus/common/` | Projectile coordinates/motion, sound requests and award records shared by ball and bomb. Never imports either bonus. |
| `bonus/ball/`, `bonus/bomb/` | Each bonus’s rules, tables, contacts and presentation. Ball world/session retain compatibility re-exports of shared records. |
| `scenery/`, `christmas/` | Original scheduler and seasonal state; drawing stays separate from model service. |
| `audio/` | Sample/music/MOD interpretation, mixing, the worker protocol and libao/libsoxr bindings. No application dependency. |
| `graphics/` | Image ownership, integer viewport geometry, retail font and scene-independent shadow runs. Ball fighter-pose lookup lives in `bonus/ball/shadows.rkt`. |
| `app/`, `diagnostics/` | GUI coordination, render adapters, optional diagnostics and captures. |
| `tools/` | Development executables and offline Python packages. Runtime modules never import these tools. |

The courtyard and ball render adapters (`scenery/render.rkt` and
`bonus/ball/render.rkt`) receive model/art queries and drawing operations through
constructor arguments. They import no application module. All module dependencies
are ordinary `require`s; runtime callback relationships are wired separately.

## Application ownership

Each application component exports a constructor and an immutable record of
procedures. The constructor owns its mutable lexical state. Calling it twice
creates independent state; requiring its module does not create a game instance.
For example, `make-game-clock` returns a `game-clock` record whose `reset-clock!`
operation closes over that clock's accumulator and revision. State queries return
current values, not snapshots captured during construction.

`app/launch.rkt` supplies configuration values and individually named callbacks
through keyword arguments. It passes an existing component's operation directly.
When a dependency is constructed later, it passes a fixed-arity forwarding lambda
that reads the later record when called. The lambdas must remain dormant during
construction. This permits callback cycles, such as input requesting a scene
transition that then consumes input, without cyclic module imports.

Only after all records exist does `launch` invoke `start-game!` to acquire native
resources and start callbacks. No global component registry, shared state hash,
unit/signature layer or custom state-alias macro is involved. Cross-component
reads/writes are explicit calls; setters are exposed only where another component
actually needs them. Commands such as ball selection, fight-speed changes,
scenery visibility and renderer retirement are implemented by their state owner.
`app/actions.rkt` coordinates user commands and ensures input is consumed before
the scene-specific restart.

The component records and forwarding closures are allocated once per launch.
The timer, model service, audio worker protocol and repaint cadence retain their
existing order. This changes application composition, not the threading model.

| Component | Owned state and responsibilities |
| --- | --- |
| `app/clock.rkt` | Previous monotonic time, elapsed remainder and revision; restart invalidates accumulated catch-up. |
| `app/scenes.rkt` | Title/fight/bonus/demo selection, scene instances, campaign, restart and multiplayer setup. |
| `app/actions.rkt` | User command dispatch and restart input-before-scene ordering. |
| `app/input.rkt` | Controller owner, observed input and human device assignments. |
| `app/pause.rkt` | Full-freeze reasons, animated-pause coordination, stepping and resume gates. |
| `app/audio.rkt` | Audio engine, sound/music enablement and pause synchronization. |
| `app/scores.rkt` | Asynchronous score-store updates, submission generations and close handoff. |
| `app/scenery.rkt`, `app/theme.rkt` | Scenery worlds and seasonal state/art. |
| `app/presenter.rkt` | CPU/GPU images, surfaces, composed frame drawing and scene-specific FPS toggles. |
| `app/window.rkt` | Native window/canvas, focus, keyboard and mouse callback adapters. |
| `app/service.rkt` | GUI timer and original input → simulation → audio → repaint ordering. |
| `app/lifecycle.rkt` | Failure/close gates and ordered shutdown. |
| `diagnostics/` | Bounded timing ring, trace session/save timer and the hidden diagnostics window. |
| `diagnostics/captures/` | Capture records, export surfaces/timers and cancellation. |

`app/startup.rkt` loads art, initializes scene models, opens the windows and input,
then creates and starts the timer. On failure it closes acquired resources. GPU
images and surfaces close before their presenter/context. CPU image loading also
rolls back a partial load. Normal close completes any pending high-score write
before retiring the window. Native tests use temporary score files.

The launch entry preserves existing positional/keyword arguments. Test-only
`#:inspect-frame` reads pixels inside the render callback; `#:test-controls`
publishes the full-freeze procedure to bounded native checks. Neither hook is
used by normal CLI startup. They let tests observe behavior without reading or
evaluating source fragments.

## Paths and tools

Runtime resources use module-relative runtime paths. Worker modules, binary
banks, masks, MODs and viewer templates remain independent of the invocation
directory. User-selected output paths retain their normal command-line meaning.
Prepared asset bytes remain unchanged. The ball mask JSON moved into
`assets/bonus/ball/`; source reconstructions stay in the repository’s `amiga/`.

Every Python file is under `tools/python/`. Use `python3 tools/python/run.py
--list` from the game root (or use the dispatcher’s absolute path from elsewhere).
Cross-tool imports are ordinary package imports; `common/listing.py` owns the
shared R66 reader and planar helpers. Imports do not generate output files.
Python validation reads numeric tables through `tools/racket/validation-data.rkt`
rather than parsing Racket source text. Set `IKPLUS_RACKET` when the selected
Racket is not the sibling development checkout or on PATH.

`run.rkt` at the repository root resolves the installed Skia collection and optional
checkout overrides before loading the game. It links the core and adapters
from a Skia 0.80 checkout into the same `skia` collection.
`tools/run-racket.sh` uses separate `PLTCOLLECTS` roots for the two Skia package
directories so child validation processes resolve the same imports. It accepts
`--raco` for compilation and testing.
Set `IKPLUS_RACKET` and `IKPLUS_SKIA` for nonstandard locations.

The audio place uses the bindings in `audio/` and searches for libao and
libsoxr in Racket's normal foreign-library directories. On Linux natipkg
builds, it also searches the installed bundle directly. The root
`install-audio.rkt` installs the platform bundle from the published
racket-audio native library distribution.

## Source and documentation maintenance

[House style](../../house-style.md) applies to every maintained Racket file,
including component constructors, tests, tools and test submodules. Comment contracts describe
values; they do not introduce runtime contract checks. `any/c` denotes a value
forwarded without narrowing its protocol, especially callbacks and private state
accessors. Optional arguments are bracketed, keyword names remain explicit and
multiple return values use `(values ...)`. Native SDL typedef spellings and the
public `PAL-HZ` compatibility alias are retained intentionally.

Each maintained folder’s README explains its role and lists every immediate file
and child folder. The checkers exclude compiled files, Python caches, OS metadata,
generated capture directories and root diagnostic CSV/log files. Packaged assets
are included even when originally generated. Do not place READMEs in captures or
user high-score directories. Add new tests to `tests/suites.json` and keep the
[per-file migration ledger](refactoring-inventory.json) with the refactor evidence.
