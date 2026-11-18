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
| `audio/` | Sample/music/MOD interpretation, mixing, the worker protocol and racket-audio backend. No application dependency. |
| `graphics/` | Image ownership, integer viewport geometry, retail font and scene-independent shadow runs. Ball fighter-pose lookup lives in `bonus/ball/shadows.rkt`. |
| `app/`, `diagnostics/` | GUI coordination, render adapters, optional diagnostics and captures. |
| `tools/` | Development executables and offline Python packages. Runtime modules never import these tools. |

The courtyard and ball render adapters (`scenery/render.rkt` and
`bonus/ball/render.rkt`) import only the application’s interface declarations and
state-alias macro. They are components linked by `app/launch.rkt`, not model
modules. They cannot construct an application or import its concrete services.
The layout checker enforces this explicit exception and rejects reverse model
imports. There are no cyclic Racket module dependencies.

## Application ownership

Racket units express the existing callback dependencies without putting mutable
state in a global hash or rebuilding it every frame. Each unit owns its mutable
bindings. `app/interfaces.rkt` declares the operations used by other components.
A `define-state-link` alias expands into the owner’s getter or setter; it does not
copy a value. Lexical parameters and local definitions still shadow it normally.
The units are linked once per window. This is the plan’s component construction
boundary implemented with Racket’s standard unit/signature facility.

| Component | Owned state and responsibilities |
| --- | --- |
| `app/clock.rkt` | Previous monotonic time, elapsed remainder and revision; restart invalidates accumulated catch-up. |
| `app/scenes.rkt` | Title/fight/bonus/demo selection, scene instances, campaign, restart and multiplayer setup. |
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

`run-macos.sh` and `tools/run-racket.sh` share the same environment construction.
The latter accepts `--raco` for compilation/testing. Override `IKPLUS_RACKET`,
`IKPLUS_SKIA` and `IKPLUS_AUDIO` for nonstandard development locations.

## Source and documentation maintenance

[House style](../../house-style.md) applies to every maintained Racket file,
including tests, tools, units and test submodules. Comment contracts describe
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
