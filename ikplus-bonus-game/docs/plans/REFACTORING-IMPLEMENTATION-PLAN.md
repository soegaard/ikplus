# IK+ subsystem refactoring implementation plan

Refactor `ikplus-bonus-game` so each subsystem has an identifiable owner, Python tools are separate
from the Racket runtime, and every maintained Racket source follows the repository house style.
Every maintained folder must have a `README.md` that explains its subsystem or supporting role and
lists each immediate filename with a useful short description.

This is an implementation handoff, prepared on 18 November 2026. The proposed moves, new modules,
checks, and READMEs below are work to perform. Creating this plan does not implement them.

The checkout is `/Users/soegaard/Dropbox/GitHub/ikplus`. Unless shown as absolute paths, migration
paths and proposed commands are relative to its `ikplus-bonus-game` directory. Keep this plan at
`REFACTORING-IMPLEMENTATION-PLAN.md` until the documentation migration moves it into `docs/plans`.

## 1 Scope and baseline

The inspected working tree has 151 Racket source files and 31 Python source files. `main.rkt` has
3,857 lines. Twenty Python files and four scenery animation modules sit at the game root. Most
features already have folders, but their GUI integration still lives in `main.rkt`. Tests are
inconsistent: audio and title tests sit beside implementation files, while most other subsystems
have a `tests` folder.

Use the current working tree as the baseline, including its uncommitted changes. Those include the
trousers feature, help-card changes, documentation, and the new house style. Do not replace them
with an older committed version or include unrelated `amiga` and `audio-xmas` files in this work.
Record `git status`, the current commit, and hashes of the files being refactored before editing.
If an isolated checkout is used, carry over the relevant uncommitted files explicitly.

The governing style is [house-style.md](/Users/soegaard/Dropbox/GitHub/ikplus/house-style.md).
The inspected integration points include
[main.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt),
[the launcher](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh),
[the legacy validator](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/validate.py), and
[the game README](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/README.md).

Preserve the observable game, command-line options, saved-score schema and location, controller
mapping formats, audio protocol, reference assets, and deterministic model results. Internal source
paths and development-tool commands intentionally change and must be documented. This task does
not implement the proposed two-card help redesign, new gameplay, audio filtering, or a new renderer.

## 2 Target layout

```text
ikplus-bonus-game/
  README.md
  main.rkt
  run-macos.sh
  app/
  game/
  campaign/
  attract/
  title/
  fight/
  bonus/
    ball/
    bomb/
    common/
  highscore/
  scenery/
  input/
    mappings/
  audio/
  graphics/
  christmas/
  diagnostics/
    captures/
      viewers/
  assets/
  docs/
    plans/
    reference/
      previews/
  tests/
  tools/
    python/
      common/
      audio/
      bonus/
      fight/
      highscore/
      title/
      scenery/
      diagnostics/
      validation/
    racket/
```

Every directory shown, and every maintained descendant, gets a README. Put subsystem tests in that
subsystem's `tests` directory. Create additional directories only for actual contents, not empty
placeholders. `tests` at the game root holds cross-subsystem regression fixtures and orchestration
tests. `assets` retains the existing packaged asset organization, with the one mask-file relocation
specified below. Build caches, capture outputs, user data, and other generated working directories
are excluded from the README requirement; document their patterns in the layout checker.

| Folder | Owns | Boundary |
| --- | --- | --- |
| `app` | Options, GUI lifetime, clock, scene coordination, device routing, presentation wiring | The composition layer; it connects subsystems and owns their lifetimes. |
| `game` | Player definitions, service context, pause coordination, shared numeric and random services, shared source tables | Small explicitly named shared facilities; no GUI or scene ownership. |
| `campaign` | Fight-to-bonus progression, rankings, participant order, score handoff | Uses fight and bonus session APIs. |
| `attract` | Title-to-demo-to-Top-50 idle progression | Uses existing scene models without opening windows. |
| `title` | Title animation, credits/help, miniature fighters, player setup | Keeps its own planar renderer and presentation. |
| `fight` | Fighters, AI, moves, contact, scoring, round rules, pause animation, fighter drawing | Supplies the fighter features reused by bombs and high scores. |
| `bonus/ball` | Ball spawn/world rules, shields, ball contacts, recovery, ball scoring and drawing | Uses shared projectile motion and bonus services. |
| `bonus/bomb` | Bomb actors, fuses, kicks, fragments, contacts, scoring and drawing | Uses fight actors and shared bonus services; does not import ball sessions. |
| `bonus/common` | Shared projectile representation/motion, award record and bonus sound arbitration | Does not import either concrete bonus session. |
| `highscore` | Top 50 table, initials, browser, fighter presentation, persistence worker | Retains solo-score policy and existing on-disk format. |
| `scenery` | Background, ambient, water, foam, scheduling and scenery drawing | Preserves ordinary scheduling and isolated capture drivers. |
| `input` | Device polling, mappings, held/consumed keys, logical controls, action translation | No dependency on fight or ball implementation. |
| `audio` | Sample loading, sequencers, MOD player, mixing, playback worker and audio traces | Receives existing audio intents; does not own gameplay. |
| `graphics` | Shared font drawing, asset resources, viewports and scene-independent shadow operations | Receives data to draw; does not import concrete scene sessions. |
| `christmas` | Activation, snow, hat data, lights and baubles | Retains existing optional integration and music selection. |
| `diagnostics` | Debug window, timing, GUI traces and capture/export facilities | Observes snapshots; user actions go through supplied application commands. |
| `tools/python` | Extraction, reference verification, trace analysis and layout checks | Development only; the game never launches Python. |
| `tools/racket` | Smoke runners, controller probe, captures, asset builds and source-style checks | Development entry points using production APIs. |
| `docs` | User guides, architecture, validation instructions, plans and preserved research | Each document has one canonical home. |

Keep scene-specific renderers with their scenes. Do not move fighter composition into `graphics`
merely because another scene uses it. The existing bomb/high-score reuse of fighter machinery is
legitimate and should be listed in those READMEs. Likewise, preserve the small pure
`christmas/hats.rkt` dependency used by fighter rendering; it must not grow a dependency on `app`.

## 3 Dependency rules and shared extractions

Production code must not depend on `main.rkt`, a test module, or `tools`. `main.rkt` is the command
entry point and retains the existing `test-support` export of `launch` as a compatibility boundary.
Model/session modules must remain usable without opening windows, starting audio, or polling SDL.
Existing native and asset loading should retain its explicit startup or lazy-load boundary.

Imports should follow ownership: application modules coordinate feature modules; feature models use
small shared services; shared services do not reach back into application or feature state. Existing
intentional reuse is allowed when it has a specific documented API. Do not introduce a generic
global state hash, global service registry, or a universal scene/plugin framework for this refactor.

Resolve these concrete dependencies during the relevant phases:

1. Split `physics/ikplus-ball-core.rkt`. Move the `ball` representation, low-level integration,
   coordinate accessors and compatible arithmetic into `bonus/common/projectile.rkt`. Keep the
   world, spawn tables, slot ordering, ball difficulty and entropy use in `bonus/ball/world.rkt`.
   Bombs and the dropped shield must keep exactly the same integrator. Preserve struct identity
   by defining the structure once and re-exporting it during migration.
2. Move `bonus-award` out of the ball session into `bonus/common/award.rkt`. Both bonuses and the
   campaign must use that same structure binding. Keep sequence and BCD amount semantics.
3. Move shared sound arbitration into `bonus/common/sound.rkt`; playback remains in `audio`.
   Preserve next-service promotion, delayed cries, and the accepted shield hit's same-service path.
4. Move the shared generator in `title/random.rkt` into `game/random.rkt`. Preserve every seed,
   state transition, supplied-word validation, draw order and alias. Keep fight's bounded-choice
   helper in `fight/random.rkt`. Do not unify the distinct ball/scenery replacement generators.
5. Move `fight/math.rkt` into `game/number.rkt`. Its signed conversions currently assume masked
   inputs; the ball module's signed conversion masks first. Do not merge these just because they
   share a name. Give different preconditions explicit names or keep the projectile-local helper.
6. Split `title/scene-control.rkt` into `input/keyboard.rkt` for held/consumed-key handling and
   `input/scene-actions.rkt` for keyboard/mouse action mapping. Move initial-scene selection into
   `app/options.rkt`. `input/state.rkt` then imports no title module.
7. Extract the pure boolean-to-joystick encoders from fight and shield input into
   `input/encoding.rkt`. Preserve opposite-direction cancellation and Fire-bit behavior. Keep
   stance transitions in the ball subsystem and context/facing move selection in fight. Update
   `input/actions.rkt` to depend on the encoders, not on those scene implementations.
8. Move the shared manifest reader in `scenery/bank.rkt` to `game/control-tables.rkt`: its packaged
   manifest supplies both pause and scenery tables. Keep `assets/scenery/manifest.json` unchanged.
   Fight pause and scenery each read their named tables through this reader.
9. Split shadow operations so `graphics/shadows.rkt` consumes explicit rows/coordinates and owns
   common clipping/filter/run generation. Put held-pose/reaction lookup in `bonus/ball/shadows.rkt`.
   Keep object baselines distinct: balls use `#x55`, bombs `#x56`. The graphics module must not
   import the ball hit-reaction module.

Do these as small behavior-preserving changes, after their corresponding tests and baseline
snapshots are available. Filename moves and changes to public identifiers must be reviewable
separately. Keep existing external names where needed through explicit `rename-out` or re-exports;
do not keep entire duplicate implementations. Remove temporary path shims once all internal
callers have migrated, except the deliberate root entry-point compatibility boundary.

## 4 Extract the application responsibilities

The following are proposed destination modules, not a requirement to make every file the same
size. Each must expose a focused interface and document state ownership.

| Destination | Responsibility extracted from `main.rkt` |
| --- | --- |
| `app/options.rkt` | Parse/validate CLI options and choose initial mode; define a launch-options record. |
| `app/launch.rkt` | Implement the existing `launch` signature, construct components, connect callbacks and start them. |
| `app/lifecycle.rkt` | Startup rollback and ordered, idempotent shutdown of timers, captures, input, score store, audio and graphics. |
| `app/window.rkt` | Main frame/canvas classes, fullscreen/focus integration and event forwarding. |
| `app/input.rkt` | Route one sampled device snapshot to assigned players, setup, recovery and the current scene. |
| `app/clock.rkt` | Accumulation, catch-up limits, reset revisions and timing calculations, independent of GUI widgets. |
| `app/service.rkt` | Timer callback and existing 50 Hz operation order, including audio submission and repaint requests. |
| `app/scenes.rkt` | Current scene/session ownership, enter/leave/restart actions and transition generations. |
| `app/audio.rkt` | Application mute/music/theme/pause/restart policy and communication with the existing effects engine. |
| `app/scores.rkt` | Connect score-store results to score-browser/initials sessions, including close completion. |
| `app/presenter.rkt` | Select the current scene renderer, handle raster/GPU presentation and frame inspection. |
| `graphics/assets.rkt` | Art-set paths, CPU image loading, GPU upload, partial-upload cleanup and disposal. |
| `graphics/font.rkt` | Retail glyph lookup and atlas text drawing. |
| `graphics/viewport.rkt` | Logical-to-window scaling and inverse mouse coordinates, including taller Christmas titles. |
| `scenery/render.rkt` | Courtyard, background effects, ambient actors, water and foam composition. |
| `bonus/ball/render.rkt` | Ball/shield/fighter drawing and existing bonus HUD, using shared drawing facilities. |
| `diagnostics/window.rkt` | Diagnostics frame, labels and buttons. |
| `diagnostics/timing.rkt` | Frame-gap ring and statistics; optional timing snapshots. |
| `diagnostics/trace-session.rkt` | R-triggered recording, five-second save, unique filenames, explicit L-save and close-save. |
| `diagnostics/captures/session.rkt` | Capture lifetime, export batches, cancellation and completion/error reporting. |
| `diagnostics/captures/periscope.rkt` | Periscope frame records, CSV data, recorded drawing and PNG export inputs. |
| `diagnostics/captures/ambient.rkt` | Ambient/bird/Pac-Man/leaf frame records, CSV data and recorded drawing. |

Move `gui-event-trace.rkt` to `diagnostics/event-trace.rkt`. Retain `audio/audio-trace.rkt` in audio
because its trace fields describe the audio protocol. Move the five HTML viewers into
`diagnostics/captures/viewers`. Continue copying a viewer into its capture output where the current
exporter does so, so relative `frame-0001.png` references work.

Extract leaf helpers before orchestration. A constructor may return focused callbacks over its
private state. Do not move the entire `launch` body into one new file or export all its former
variables. Diagnostics should accept immutable/read-only observations and explicit commands;
renderers should receive the current published frame/data and their owned resources. Build
diagnostic snapshots only when needed, preserving the current refresh throttling.

Scene changes should have one owner. Preserve the existing transition revision/generation checks
around a catch-up batch so an old callback cannot continue stepping a new session or submit stale
audio after a restart/bonus participant change. Keep command dispatch order and the distinction
between scene entry, campaign progression, and practice restart explicit.

Native resources stay on their current owning thread/place. Skia images and GPU contexts stay with
the GUI/presenter, the SDL backend keeps its existing polling ownership, and playback remains in
its existing audio place. Do not add queues, places, runtime contracts or per-service allocations
solely to make the new modules fit together.

## 5 Python and development tools

All maintained `.py` files under the game must end up below `tools/python`. Do not leave Python
forwarding scripts at the old root or in runtime subsystems. The inventory appendix assigns every
current script to a destination and changes Python module filenames to underscores for normal
imports. Preserve each existing option, default output, error, and verification strength unless a
documented command relocation requires a change.

Add `tools/python/run.py` as the command dispatcher. It should expose `--list`, print useful help,
map documented command names to tool `main` functions, forward arguments, and return their exit
status. Keep command names such as `extract-retail-water` and `test-retail-music` recognizable.
Put explicit `__init__.py` files in the tool packages. Running the dispatcher by path makes the
`tools/python` directory available for package imports; do not require installation of the game as
a Python package or add Python package files outside this tools tree.

Proposed commands, after implementation:

```sh
python3 tools/python/run.py --list
python3 tools/python/run.py extract-retail-scenery --check
python3 tools/python/run.py extract-retail-fight --check
python3 tools/python/run.py test-retail-music
python3 tools/python/run.py validate
python3 tools/python/run.py analyze-gui-events windowed-events.csv fullscreen-events.csv
python3 tools/python/run.py check-layout
python3 tools/python/run.py check-readmes
```

`common/paths.py` owns game/repository/asset roots derived from its own file location, and source
locations/defaults used by the tools. Preserve explicit `--source`, `--image`, `--output` and
positional path overrides. Relative user-supplied paths continue to resolve against the invocation
directory; packaged defaults resolve against the game root. Confirm commands work from the game
directory, repository root and an unrelated temporary directory using an absolute dispatcher path.

Replace the existing scattered `sys.path` mutations and `runpy`/`importlib` loading of hyphenated
scripts with package imports. Move the common addressed-data reader to `common/retail_data.py` and
the shared fight-listing reader/opcode overlays to `common/listing.py` so highscore and bomb
extractors need not execute another CLI script just to read source bytes. Ensure imports do not
write outputs or run a CLI. Keep hashing, palette interpretation and source-address rules intact.

Keep the current Python dependencies; record the actual prerequisites in `tools/python/README.md`.
Asset checks should use `--check` or temporary output directories. New reference outputs should
not silently overwrite known-good assets while testing a path change.

Do not assume all extractors already implement `--check` or `--output`. For example, the current
water extractor accepts `--retail-image` and writes its prepared outputs. For a tool without a
nonwriting mode, verify regeneration in an isolated copy of its asset tree or add an explicit
output override while preserving its normal default. Document which procedure applies to each tool.

Move existing Racket development tools into `tools/racket`, retaining their recognizable filenames.
Move `physics/demo.rkt` there as `ball-demo.rkt`. Update their relative imports and runtime paths,
including dynamic access to the root `test-support` module. Apply house style to these files too.

## 6 Assets and documentation migration

Keep the current asset bytes and existing asset filenames. Move
`physics/retail-ball-masks.json` to `assets/bonus/ball/retail-ball-masks.json`, update its consumers and
extractor default, and verify its checksum. Give `assets/bonus` and `assets/bonus/ball` READMEs.
Do not change asset-bank manifests just because code moved, or rename the three MODs.

Racket packaged resources use `define-runtime-path` or the equivalent already used by the module.
Audit every relative asset/source path after its owner moves. Special cases include
`audio/effects-engine.rkt`'s dynamic worker, the audio worker test's self-loaded place entry,
`input/controller.rkt`'s dynamic SDL loader, SDL mapping files, audio tests reading R66 reference
contracts, and smoke tools dynamically importing `main.rkt`'s test-support submodule.

Move all `*-IMPLEMENTATION-PLAN.md` documents into `docs/plans`, including the untracked pause/
scenery plan and this plan. Retain their titles and historical intent; label old paths in historical
plans as historical and link to the migration map rather than silently rewriting history. Current
operational instructions and active implementation handoffs must use the final paths.

Move `CONTROLLERS.md` to `docs/controllers.md`. Move `physics/ANNOTATED.md` and
`physics/retail-ball-disassembly.asm` into `docs/reference`. Move the six root preview/comparison
PNGs into `docs/reference/previews`, and update the preview generators' documented defaults.
Retain `assets/bomb/contact-sheet.svg` as packaged reference material for this refactor.

Reduce the game-root README to launch instructions, current controls, subsystem navigation,
validation entry points and a complete list of root files. Preserve its substantive historical
analysis under appropriate `docs/reference` documents instead of deleting it. Introduce
`docs/architecture.md`, `docs/validation.md` and `docs/tool-migration.md`. The last file maps every
old tool command to its new command. Keep a root `Validation` section so the house-style link
continues to work. Make the repository-root README link to the game and its architecture guide.

## 7 README requirements for every maintained folder

A folder README is part of the implementation, not a final optional documentation pass. Create or
update it in the same change that establishes the folder's contents. Include the following:

1. The subsystem name and one paragraph explaining its responsibility. Supporting folders should
   say which subsystem they support and whether they hold tests, assets, tools or reference data.
2. The main entry points, important state/resource ownership, and dependencies where applicable.
3. A **Files** table with one row per immediate maintained file. Link the exact basename and give
   a short, specific description. Include the README itself, fixtures, manifests, package
   initializers and reference binaries; do not group several files behind a wildcard.
4. A **Subfolders** table linking each maintained immediate subfolder to its README and explaining
   its role. A parent need not repeat every descendant filename because the child README lists it.
5. Relevant test/tool commands and prerequisites. Note native, controller or original-source
   requirements so a headless check does not unexpectedly open a game or need the NES30.
6. Asset folders additionally explain provenance, formats, generators and consuming subsystems.
   Test fixture folders explain how recordings were obtained and when they may be regenerated.

Example intended for `scenery/README.md` after migration:

```markdown
# Scenery subsystem

Implements the courtyard animation scheduler and background, ambient, water and foam effects.
The application services it with the existing master clock and draws its published views.

## Files

| File | Purpose |
| --- | --- |
| [README.md](README.md) | Describes this subsystem, its files and checks. |
| [session.rkt](session.rkt) | Selects and services the single ordinary scenery event. |
| [background.rkt](background.rkt) | Advances leaf and periscope animation state and capture views. |
| [ambient.rkt](ambient.rkt) | Advances fish, spiders, birds, crawlers and visitor animations. |
| [water.rkt](water.rkt) | Advances the sun reflection and shoreline displacement phases. |
| [foam.rkt](foam.rkt) | Builds foam updates from the original byte displacement tables. |
| [render.rkt](render.rkt) | Composes scenery layers in their established drawing order. |

## Subfolders

| Folder | Purpose |
| --- | --- |
| [tests](tests/README.md) | Checks scheduling, draw order and pause-mode gates. |
```

Use relative links inside the actual repository READMEs so they work in another checkout. Ensure
filenames are case-correct and sort file rows consistently. Document aliases and migration shims
as such while they exist, and remove their rows when the shims are removed.

Add `tools/python/validation/check_readmes.py`. Discover maintained folders from version-controlled
files plus nonignored files in the working tree, so newly added files are checked before staging.
Every included directory must have a README with valid Files/Subfolders tables. Check missing or
duplicate rows, nonexistent file links, empty descriptions, missing child READMEs, and stale rows.
Do not automatically generate vague descriptions and treat that as finished documentation. A
human review must confirm each description matches the file's actual responsibility.

Exclude only explicitly documented generated locations and operating-system metadata, such as
`compiled`, `__pycache__`, `.DS_Store`, capture outputs and transient logs. An asset is not exempt
merely because a generator originally produced it: maintained packaged assets still need rows.
Do not create READMEs in users' saved-score or capture-output directories.

## 8 House style across every Racket file

The acceptance scope is every maintained `.rkt` below the game root, including helpers, tests,
fixtures, examples, tools and submodules. Existing code is not grandfathered for this task.

For each file:

- Put a `;;;` module heading and a useful `;;` description before imports. Group related code
  with `;;;` section headings when that improves navigation.
- Use focused imports and explicit exports. Retain the current module language unless there is a
  concrete reason to change it; the tutorial advice to use `#lang racket` does not require
  converting existing `racket/base` modules.
- Give every top-level function and constant a `; name : ...` contract comment and a `;   ...`
  purpose sentence, with a blank line above the block. Document optional/keyword arguments,
  multiple values, sentinels, callback expectations and side effects where relevant.
- Cover `define-values`, runtime paths, macros, FFI structures and definitions in submodules
  appropriately.
  Document each manually defined binding or group. Automatically generated structure accessors
  are covered by the structure's field documentation. Local helpers need explanations where
  semantics are non-obvious; they do not need invented public APIs.
- Explain each structure's fields immediately after its definition, including units, ownership,
  mutability, legal phases, ordering and lifetime invariants. Preserve existing source commentary
  when relocating it into the required format.
- Use descriptive kebab-case names, `?` predicates and `->` conversions. Keep mutator naming
  consistent. Clarify units such as `tick`, milliseconds, raw 8.8 coordinates and published frames.
  If a public legacy name such as `PAL-HZ` must remain, define a styled internal binding and
  explicitly document/re-export the compatibility spelling.
- Use spaces and DrRacket-compatible indentation, with source lines no longer than 102
  characters. Wrap argument lists, explanatory prose and table formatting without changing data.
  Re-express an unusually long literal losslessly when required, and check its value/checksum.
- Keep verified Amiga addresses/tables beside the behavior they justify. Label approximations and
  intentional desktop behavior; do not invent source citations while adding comments.

Contract comments describe actual behavior; they are not instructions to add runtime
`define/contract` wrappers. In particular, avoid adding checks or allocations to the simulation
or audio path as a formatting side effect. Keep mechanical reformatting separate from semantic
renaming or helper extraction so reviewers can distinguish them.

Add `tools/racket/check-house-style.rkt` using source locations and the Racket reader, without
executing arbitrary module top-level code. It should inventory every file, report tabs/long lines,
check required heading and documentation blocks, and recognize module/submodule definitions.
Use small checker fixtures in `tools/racket/tests` covering multiline definitions, strings,
commented-out forms, `define-values`, structures and `module+ test`. The checker catches omissions;
manual review checks accurate contracts, useful descriptions and idiomatic indentation.

Keep a per-file review ledger in `docs/refactoring-inventory.json` with original path, final path(s),
subsystem, migration status, style review, README coverage and validation evidence. A file split
maps to multiple destinations; a deletion must identify where its behavior/tests moved. A complete
refactor has no unexplained file omissions or unresolved style exceptions.

## 9 Validation strategy

### Establish the baseline first

Use `/Users/soegaard/Dropbox/GitHub/racket/racket/bin/racket` and its sibling `raco`, with
`PLTCOLLECTS` constructed like `run-macos.sh`: a temporary collection directory linking the local
Skia and racket-audio checkouts, followed by the existing/default collection paths. Verify the
actual executable/version and required native libraries. Do not accidentally use another Racket
installation from `PATH`.

Classify every existing test as model, presentation, native GUI/device, or development tool before
running a recursive suite. Several tests and smoke runners have side effects or need native
dependencies. Run the safe model suite, relevant extraction checks and read-only asset checks;
record results and failures. The legacy Python validator contains literal source/whitespace
assertions, including the exact adjacency of diagnostics refresh and repaint calls. Do not assume
it passes today or that a later formatting failure implies a gameplay regression.

Capture deterministic reference results from the current implementation for fixed seeds and
recorded input: model states, score/phase transitions, intended audio events and published logical
frames. Reuse existing replay fixtures and presentation tests. Add focused characterization
coverage only for extraction-sensitive behavior missing from them. Store portable fixtures under
`tests/fixtures` with their own README and recorded generation commands.

### Replace checks that depend on source layout

Inventory each legacy source-snippet assertion before changing the associated code. Record its
intent and replacement in `docs/validation.md`. Keep independent byte/asset checks and source
address oracles. Replace formatting/placement assertions with behavioral tests at the extracted
API: font glyph output, collision offsets, defaults, diagnostics throttling, timer order, restart
generation, capture cancellation or complete frame output. Replace delimiter counting with actual
Racket reader/compiler checks. A validated table may be exported through a test-support module or
a test-only data dump rather than parsed with a whitespace-dependent regular expression.

Do not make a failing validator pass by deleting its coverage. Do not rewrite baseline fixtures
from the new implementation without explaining a deliberate behavior change, which normally
belongs outside this refactor.

### Required comparisons

| Area | Evidence after its migration |
| --- | --- |
| Source and assets | All modules read/compile with the selected Racket; packaged asset hashes unchanged apart from paths; imports and dynamic paths resolve from any invocation directory. |
| Fight | Existing model/replay/multiplayer/pause tests; same seeded publications, contact results, scoring, trousers animation and speed gates. |
| Ball and bomb | Same trajectories, wraparound, shield/bomb collisions, hit recovery, awarded BCD values, completion/drain order and shadow runs. |
| Campaign | Solo qualification, all-human multiplayer continuation, ball/bomb alternation, participant order, score transfer and restart. |
| Input | Recorded NES30 events, A/B Fire edges, release gates, assignment/recovery and no keyboard leakage into another player's bonus turn. |
| Title and idle loop | Same title timing/stages, first-note alignment, credits/help, setup, demo/Top-50 cycle and interruption behavior. |
| High scores | Initials entry/browser behavior, solo-only submission, temporary score-file save/reload, asynchronous close completion. |
| Scenery and Christmas | Same scheduler gates/random draws, pause behavior, water/foam layers, seasonal activation, hats/baubles and unchanged three-MOD playlist behavior. |
| Audio | Existing worker/mixer/MOD tests, same generated PCM under the same backend, music continuity and effects timing; restart silence/GC handshake preserved. |
| Rendering | Logical 320x200 raster outputs and title-height variants match; both raster and Metal paths preserve nearest-neighbor presentation and resource cleanup. |
| Diagnostics and captures | Hidden startup, 250 ms label throttling, R recording plus automatic five-second save, L save, valid CSV schema, cancellation and complete exports. |
| Documentation | Every maintained folder README accounts for all immediate files/children, links resolve and documented commands match dispatcher/runner help. |

Do not claim GPU/native validation from pure model tests. Run bounded native smoke checks separately.
Capture completion checks must verify actual counts: periscope 512, ambient/birds 1,024, Pac-Man
256 and leaf-eater 768, with valid first/last PNGs, CSV rows and viewer links. Run the full capture
matrix after the capture extraction, not after every comment edit.

Measure frame intervals, callback costs and audio underrun/restart behavior with the same renderer,
window mode, diagnostics visibility and tracing settings as the baseline. Compare fixed workloads
and investigate sustained regressions or added allocations; do not use an arbitrary absolute FPS
threshold as the only pass condition.

Add an explicit Racket test runner at `tools/racket/run-tests.rkt` with `--model`, `--presentation`
and `--native` groups, ensuring all existing tests are accounted for. It must run embedded
`module+ test` tests as well as standalone tests, avoid launching example/CLI files accidentally,
return failure on any failed test, and report native prerequisites/skips honestly.

Honor existing native opt-in gates explicitly. For example, `input/tests/native-tests.rkt` only
executes its SDL virtual-controller case with `IKPLUS_TEST_SDL3=1`. The native runner must enable
the appropriate gate or report the case as skipped; loading the file successfully is not evidence
that the native assertions ran. The virtual-controller test checks mappings/hotplug without a
physical NES30, while the final manual device check covers the actual USB controller.

Give new extraction-sensitive tests explicit owners: `app/tests/options-tests.rkt` for CLI
compatibility, `app/tests/clock-tests.rkt` for catch-up/reset boundaries,
`app/tests/lifecycle-tests.rkt` for partial startup and close,
`input/tests/encoding-tests.rkt` for all direction/Fire combinations,
`bonus/common/tests/projectile-tests.rkt` for motion/wraparound,
`graphics/tests/shadow-tests.rkt` and `graphics/tests/font-tests.rkt` for drawing helpers, and
`diagnostics/tests/trace-session-tests.rkt` for recording/autosave/cancel behavior. Extend existing
tests when they already cover the behavior instead of duplicating their assertions. File moves
alone do not justify new mirror-image tests.

After those entry points exist, the standard development checks are:

```sh
python3 tools/python/run.py check-layout
python3 tools/python/run.py check-readmes
python3 tools/python/run.py validate
racket tools/racket/check-house-style.rkt
racket tools/racket/run-tests.rkt --model
racket tools/racket/run-tests.rkt --presentation
```

Here `racket` means the selected development executable with the launcher's collection environment.
Native runs are a separate explicit command and use a temporary high-score path. Update the game
README and `docs/validation.md` with the concrete environment setup and native commands.

## 10 Ordered implementation phases

### Phase 0 Baseline and inventory

Record the current worktree and exact runtime, create the migration ledger, classify tests, record
baseline results and collect missing deterministic extraction fixtures. Preserve known failures
with their exact command and cause. Inventory all current runtime paths and every source-sensitive
assertion. The phase is complete when every current source/asset/document has an owner and no
existing behavior depends on an unidentified path or launch side effect.

### Phase 1 Python isolation and documentation scaffolding

Create the Python packages, dispatcher and shared path/reader helpers. Move all 31 existing Python
files, update internal imports, source/asset lookups and documented commands. Introduce the layout
and README checkers. Move the developer Racket tools and their imports. Create their folder
READMEs and tool migration guide. Re-run Python checks before any runtime restructuring so import
and path failures can be diagnosed independently. Then relocate plans/reference material and add
folder READMEs for existing runtime/test/asset folders, based on their actual contents.

Exit gate: no Python remains outside `tools/python`; tools work from three working directories;
asset regeneration into temporary locations is reproducible; current README inventories are exact.

### Phase 2 Scenery consolidation and shared services

Move four root scenery modules into `scenery`; update scheduler imports, tests, capture callers,
runtime paths and validators. Extract shared random, numeric, control-table and input facilities
as described in section 3, one at a time. Maintain current public names with explicit aliases
where useful. Apply house style to the resulting files and update their READMEs/ledger.

Exit gate: scenery replays and pause scheduling match; input no longer imports title/fight/ball
implementations; random streams and numeric edge cases retain their distinct behavior.

### Phase 3 Bonus subsystem separation

Create `bonus/ball`, `bonus/bomb` and `bonus/common`. First relocate intact modules/tests with import
fixes. In separate changes extract projectile motion, awards, shared sound and shadow geometry.
Move the candidate mask data and document the ball reference files' new locations. Update campaign,
bomb, input, tools and tests. Move audio/title tests into their own `tests` folders.

Exit gate: no production imports from the old `physics` or `bomb` paths; bombs do not import ball
session state; all ball/bomb/campaign tests and asset-path checks pass with baseline results.

### Phase 4 Drawing and diagnostics extraction

Extract font/viewport/art-set helpers, scenery drawing and ball drawing. Move GUI tracing, timing,
diagnostics widgets and capture/export logic into the specified modules. Keep the timer/service
and scene control in place while these helpers migrate. Introduce narrowly scoped snapshots and
commands for diagnostics. Preserve CPU/GPU ownership and asynchronous export batch sizes.

Exit gate: raster baselines and Metal smoke checks match, hidden diagnostics stay inexpensive,
tracing retains its schema/lifecycle, all five export modes complete, and cancellation/close work.

### Phase 5 Application extraction

Extract CLI options and tests, then windows/presenter/lifecycle, then input/audio/score adapters,
then scene ownership and the timer/service loop. Preserve `launch`'s arguments and return value
for existing test-support callers. Remove obsolete root code after each consumer has migrated.
`main.rkt` should finish as a readable launcher and test-support export; its size follows that
responsibility rather than a numerical line-count target.

Exit gate: all scene entry paths and CLI defaults work, repeated restart/close cannot execute stale
callbacks, controller ownership and score persistence remain correct, and runtime modules do not
depend on the root launcher or development tooling.

### Phase 6 Complete the style and README audit

Audit every remaining Racket file, including unchanged subsystems and every test/tool/submodule.
Complete comments, field explanations, naming and formatting in bounded changes. Read contract
comments against implementations rather than filling them with generic types. Update all Files
tables after final moves, remove temporary shims and stale operational commands, and reconcile the
migration ledger against the actual file tree.

Exit gate: source/style and README checks cover the complete tree, every source has a recorded
manual review, and there are no unresolved file inventories or undocumented compatibility aliases.

### Phase 7 Integration and handoff

Run the complete classified suite, asset verification, module compilation and documentation checks.
Run bounded raster/Metal, audio/restart and capture checks. Perform a short native acceptance run
covering the title/idle loop, fights, both practice bonuses, two-player NES30/keyboard bonus turns,
Top 50, animated pause and Christmas mode. Use a separate score file. Report which native/device
checks were performed and any prerequisites still unavailable.

Finish with the final tree, old/new command guide, verification results and any explicitly retained
limitations. Keep the user's unrelated working-tree changes out of refactoring commits. Suggested
commit units follow the phases, splitting large phases by subsystem; never mix a move, a broad
style sweep and gameplay changes in one commit.

## 11 Definition of done

- All current Racket and Python sources are accounted for in the migration ledger, including
  split modules and tests. Newly introduced modules have owners and checks too.
- Every maintained folder has a README explaining its role and listing each immediate filename
  with a linked, specific description, plus links/descriptions for child folders.
- All Python is under `tools/python`; production Racket has no Python execution or tool dependency.
- Every maintained Racket file satisfies the written house style and has completed manual review.
- `main.rkt` is the entry point; application coordination and subsystem implementations live in
  their designated modules. There are no new module cycles or reverse dependencies from models
  into GUI composition.
- Existing command-line gameplay options, saved data, timing, audio, inputs, assets and reference
  behavior are preserved. Development command relocations are fully documented.
- All migrated tests retain their assertions or documented equivalent behavioral coverage;
  checks that require missing native hardware/source data are reported separately from passes.
- No stale generated compiled modules are required for startup. Clean-cache compilation and
  alternate-working-directory checks succeed using the selected Racket and collection paths.
- The game-root README links to the architecture, validation and tool migration guides. The
  repository house-style validation link still resolves.

## 12 Current source migration inventory

The following tables account for the 151 existing Racket files and 31 existing Python files in the
inspected working tree. Destination names are planned. A split explicitly lists its new owners;
unchanged paths still require house-style review and README coverage. Descriptions are starting
points for the corresponding folder README rows and must be checked against the final contents.

### Racket files

| Current file | Destination | Responsibility |
| --- | --- | --- |
| `ambient-animations.rkt` | `scenery/ambient.rkt` | Fish, spiders, birds, crawlers, visitors and their recorded views. |
| `attract/scenes.rkt` | `attract/scenes.rkt` | Adapters that service title, computer fight and high-score attract scenes. |
| `attract/session.rkt` | `attract/session.rkt` | Idle-loop phases, delays, generations and interruption state. |
| `attract/tests/flow-tests.rkt` | `attract/tests/flow-tests.rkt` | Idle-loop phase, timeout and interruption tests. |
| `attract/tests/integration-tests.rkt` | `attract/tests/integration-tests.rkt` | Idle-loop integration with title/fight/high-score models. |
| `attract/tests/window-tests.rkt` | `attract/tests/window-tests.rkt` | Native GUI integration and bounded idle-loop lifecycle tests. |
| `audio/audio-trace.rkt` | `audio/audio-trace.rkt` | Audio request, promotion and submission trace records. |
| `audio/effects-engine-tests.rkt` | `audio/tests/effects-engine-tests.rkt` | Audio worker protocol, generations and lifecycle using a self-loaded fake place. |
| `audio/effects-engine.rkt` | `audio/effects-engine.rkt` | Application-side audio worker lifecycle, generations and requests. |
| `audio/effects-worker.rkt` | `audio/effects-worker.rkt` | Audio-place service loop, playback and Christmas MOD loading. |
| `audio/mod-player-tests.rkt` | `audio/tests/mod-player-tests.rkt` | MOD parsing, playback commands, loops and mixer regressions. |
| `audio/mod-player.rkt` | `audio/mod-player.rkt` | MOD parsing, tracker sequencing and sample playback state. |
| `audio/music-bank-tests.rkt` | `audio/tests/music-bank-tests.rkt` | Original music bank integrity and loading failure checks. |
| `audio/music-bank.rkt` | `audio/music-bank.rkt` | Load and access the packaged original IK+ music image. |
| `audio/music-mixer-tests.rkt` | `audio/tests/music-mixer-tests.rkt` | Music/effects mixing, gains and player state checks. |
| `audio/music-mixer.rkt` | `audio/music-mixer.rkt` | Combine the original/MOD music players with the effects voice. |
| `audio/music-sequencer-tests.rkt` | `audio/tests/music-sequencer-tests.rkt` | Original score sequencing against R66 runtime reference contracts. |
| `audio/music-sequencer.rkt` | `audio/music-sequencer.rkt` | Interpret the original IK+ score and its 50 Hz service commands. |
| `audio/paula-voice-tests.rkt` | `audio/tests/paula-voice-tests.rkt` | Voice sample positions, periods and register behavior. |
| `audio/paula-voice.rkt` | `audio/paula-voice.rkt` | Software sample voice with Paula-style period and register behavior. |
| `audio/pcm-backend.rkt` | `audio/pcm-backend.rkt` | Open/write/prime/close the racket-audio PCM device backend. |
| `audio/protocol.rkt` | `audio/protocol.rkt` | Shared audio intent and worker-message data definitions. |
| `audio/sample-bank-tests.rkt` | `audio/tests/sample-bank-tests.rkt` | Effect bank validation, resampling and backend fixtures. |
| `audio/sample-bank.rkt` | `audio/sample-bank.rkt` | Load, verify and prepare original effect sample banks. |
| `background-animations.rkt` | `scenery/background.rkt` | Leaf and periscope animation state, original scripts and showcase views. |
| `bomb/actor.rkt` | `bonus/bomb/actor.rkt` | Bonus fighter adapter using fight animation and input rules. |
| `bomb/bank.rkt` | `bonus/bomb/bank.rkt` | Load original bomb tables and indexed artwork. |
| `bomb/contact.rkt` | `bonus/bomb/contact.rkt` | Published fighter and kick-mask contacts for bombs/fragments. |
| `bomb/render.rkt` | `bonus/bomb/render.rkt` | Draw bombs, fuses, fragments, blasts, fighter and bonus HUD. |
| `bomb/session.rkt` | `bonus/bomb/session.rkt` | Bomb spawning, motion, contact order, awards and turn completion. |
| `bomb/tests/bomb-tests.rkt` | `bonus/bomb/tests/bomb-tests.rkt` | Bomb session phases, spawning, fuses, awards and completion. |
| `bomb/tests/contact-tests.rkt` | `bonus/bomb/tests/contact-tests.rkt` | Bomb/kick/fighter contact geometry regressions. |
| `bomb/tests/presentation-tests.rkt` | `bonus/bomb/tests/presentation-tests.rkt` | Bomb pixels, shadows and palette presentation checks. |
| `bomb/tests/ui-tests.rkt` | `bonus/bomb/tests/ui-tests.rkt` | Bonus startup/control integration through the native game entry point. |
| `campaign/presentation.rkt` | `campaign/presentation.rkt` | Build campaign bonus bodies, messages and HUD presentation data. |
| `campaign/session.rkt` | `campaign/session.rkt` | Campaign rounds, qualification, scores and per-human bonus turns. |
| `campaign/tests/bomb-tests.rkt` | `campaign/tests/bomb-tests.rkt` | Bomb difficulty, campaign scheduling and score handoff. |
| `campaign/tests/fixtures.rkt` | `campaign/tests/fixtures.rkt` | Reusable deterministic campaign sessions and phase-driving helpers. |
| `campaign/tests/multiplayer-tests.rkt` | `campaign/tests/multiplayer-tests.rkt` | All-human continuation, bonus participant order and score ownership. |
| `campaign/tests/presentation-tests.rkt` | `campaign/tests/presentation-tests.rkt` | Campaign bonus fighter/message/HUD presentation. |
| `campaign/tests/progression-tests.rkt` | `campaign/tests/progression-tests.rkt` | Fight qualification and automatic bonus transitions. |
| `campaign/tests/replay-tests.rkt` | `campaign/tests/replay-tests.rkt` | Recorded/reproducible campaign service sequences. |
| `christmas/activation.rkt` | `christmas/activation.rkt` | Recognize the XMAS activation sequence and reset partial input. |
| `christmas/assets.rkt` | `christmas/assets.rkt` | Load seasonal art, hat patches and tree-light data. |
| `christmas/hats.rkt` | `christmas/hats.rkt` | Pure hat patch placement, mirroring and palette inks. |
| `christmas/render.rkt` | `christmas/render.rkt` | Draw snow, lights and seasonal visual replacements. |
| `christmas/state.rkt` | `christmas/state.rkt` | Seasonal enablement and deterministic animation state. |
| `christmas/tests/model-tests.rkt` | `christmas/tests/model-tests.rkt` | XMAS activation and seasonal model behavior. |
| `christmas/tests/presentation-tests.rkt` | `christmas/tests/presentation-tests.rkt` | Hat/bauble/light/snow placement and rendered output. |
| `christmas/tests/replay-tests.rkt` | `christmas/tests/replay-tests.rkt` | Deterministic seasonal input and state replays. |
| `fight/ai.rkt` | `fight/ai.rkt` | Computer opponent choice and move selection. |
| `fight/animation.rkt` | `fight/animation.rkt` | Original fighter move/pose interpreter and displacement. |
| `fight/bank.rkt` | `fight/bank.rkt` | Original fighter art, move tables and addressed data access. |
| `fight/composite.rkt` | `fight/composite.rkt` | Compose fighter frames and build their raster-dependent palette. |
| `fight/contact.rkt` | `fight/contact.rkt` | Resolve fighter contact and attacks. |
| `fight/hud.rkt` | `fight/hud.rkt` | Fight HUD, belt display, glyphs and scene messages. |
| `fight/input.rkt` | `fight/input.rkt + input/encoding.rkt` | Facing/context-sensitive move translation; extract only the boolean control encoder. |
| `fight/math.rkt` | `game/number.rkt` | Byte/word interpretation and packed-BCD arithmetic with documented preconditions. |
| `fight/messages.rkt` | `fight/messages.rkt` | Speaker/message state and published text placement. |
| `fight/painter.rkt` | `fight/painter.rkt` | Indexed fighter/sprite drawing and combined floor-shadow filtering. |
| `fight/palette-indices.rkt` | `fight/palette-indices.rkt` | Named extra palette indices used by fighter composition. |
| `fight/pause.rkt` | `fight/pause.rkt` | Original animated pause script, saved positions and six-body presentation. |
| `fight/random.rkt` | `fight/random.rkt` | Fight-specific bounded random selection over the shared word generator. |
| `fight/render.rkt` | `fight/render.rkt` | Cache composed fighter images and present raster/GPU resources. |
| `fight/round.rkt` | `fight/round.rkt` | Round clock, phase changes, results and continuation rules. |
| `fight/rules.rkt` | `fight/rules.rkt` | Ranking and local multiplayer result calculation. |
| `fight/score.rkt` | `fight/score.rkt` | Score/point awards and belt rank/color/name conversion. |
| `fight/session.rkt` | `fight/session.rkt` | 50 Hz fight service, published frames and fight-level commands. |
| `fight/sound.rkt` | `fight/sound.rkt` | Fight sound requests, priority and promotion. |
| `fight/state.rkt` | `fight/state.rkt` | Fighter, round, state and published-display structures. |
| `fight/tests/model-tests.rkt` | `fight/tests/model-tests.rkt` | Fight model, moves, scoring and trousers regressions. |
| `fight/tests/multiplayer-tests.rkt` | `fight/tests/multiplayer-tests.rkt` | Local human roster, ranking and continuation rules. |
| `fight/tests/pause-tests.rkt` | `fight/tests/pause-tests.rkt` | Animated pause publication, cooldown, restoration and safety-freeze behavior. |
| `fight/tests/player-replay-tests.rkt` | `fight/tests/player-replay-tests.rkt` | Deterministic multi-player control and fight replays. |
| `fight/tests/presentation-tests.rkt` | `fight/tests/presentation-tests.rkt` | Fighter/HUD/palette composition and presentation output. |
| `foam-animations.rkt` | `scenery/foam.rkt` | Foam byte updates and prepared indexed background data. |
| `game/pause-control.rkt` | `game/pause-control.rkt` | Coordinate full freezes and explicit resume requirements. |
| `game/players.rkt` | `game/players.rkt` | Player-count rules, roster/color definitions and input-code validation. |
| `game/service-context.rkt` | `game/service-context.rkt` | Published master byte, original mode and border-gate context. |
| `game/tests/pause-control-tests.rkt` | `game/tests/pause-control-tests.rkt` | Full-freeze reasons and explicit resume gating. |
| `gui-event-trace.rkt` | `diagnostics/event-trace.rkt` | Bounded GUI-event tracing, log collection and CSV output. |
| `highscore/bank.rkt` | `highscore/bank.rkt` | Load original high-score tables and border artwork. |
| `highscore/composite.rkt` | `highscore/composite.rkt` | Compose the Top 50 and its moving colored border. |
| `highscore/fighters.rkt` | `highscore/fighters.rkt` | Fighter placement/animation for browsing and initials entry. |
| `highscore/render.rkt` | `highscore/render.rkt` | Present high-score composition with the shared fighter renderer. |
| `highscore/session.rkt` | `highscore/session.rkt` | Browser scrolling, initials input, timeout and finalization. |
| `highscore/store.rkt` | `highscore/store.rkt` | Asynchronous high-score persistence and completion messages. |
| `highscore/table.rkt` | `highscore/table.rkt` | Default table, candidate qualification and score insertion. |
| `highscore/tests/campaign-tests.rkt` | `highscore/tests/campaign-tests.rkt` | Solo campaign completion and high-score eligibility handoff. |
| `highscore/tests/model-tests.rkt` | `highscore/tests/model-tests.rkt` | Table insertion, browser and joystick initials entry. |
| `highscore/tests/presentation-tests.rkt` | `highscore/tests/presentation-tests.rkt` | Table text, border colors and fighter drawing. |
| `highscore/tests/store-tests.rkt` | `highscore/tests/store-tests.rkt` | Persistence, invalid data and asynchronous save/close behavior. |
| `input/actions.rkt` | `input/actions.rkt` | Map controller button edges to scene actions and logical game codes. |
| `input/controller.rkt` | `input/controller.rkt` | Device samples, polling interface and lazy native driver loading. |
| `input/players.rkt` | `input/players.rkt` | Per-player device ownership, input sampling and recovery. |
| `input/profiles.rkt` | `input/profiles.rkt` | Button masks, supported profiles and controller mapping policy. |
| `input/sdl3.rkt` | `input/sdl3.rkt` | SDL3 FFI, discovery, polling and NES30 mapping loading. |
| `input/state.rkt` | `input/state.rkt` | Held controls, consumption, focus, release gates and connection generations. |
| `input/tests/controller-tests.rkt` | `input/tests/controller-tests.rkt` | Controller abstraction, device selection and lifecycle. |
| `input/tests/fixtures.rkt` | `input/tests/fixtures.rkt` | Fake devices and reusable input event fixtures. |
| `input/tests/multiplayer-tests.rkt` | `input/tests/multiplayer-tests.rkt` | Device-to-player ownership and recovery/reassignment. |
| `input/tests/native-tests.rkt` | `input/tests/native-tests.rkt` | Native SDL/mapping checks using the recorded NES30 fixture. |
| `input/tests/replay-tests.rkt` | `input/tests/replay-tests.rkt` | Controller replay behavior and action routing. |
| `input/tests/state-tests.rkt` | `input/tests/state-tests.rkt` | Held/consumed controls, fresh edges, focus and release gates. |
| `main.rkt` | `main.rkt` | CLI entry and compatibility launch export; extract application, drawing and diagnostics as listed in section 4. |
| `physics/demo.rkt` | `tools/racket/ball-demo.rkt` | Command-line demonstration of deterministic ball motion. |
| `physics/ikplus-ball-core.rkt` | `bonus/ball/world.rkt + bonus/common/projectile.rkt` | Split generic projectile motion from ball-specific world/spawn rules. |
| `physics/ikplus-ball-masks.rkt` | `bonus/ball/masks.rkt` | Load candidate ball opacity masks and perform mask-related geometry checks. |
| `physics/ikplus-ball-tests.rkt` | `bonus/ball/tests/ball-tests.rkt` | Ball trajectories, spawns, wrapping and reference entropy behavior. |
| `physics/ikplus-bonus-score-tests.rkt` | `bonus/ball/tests/score-tests.rkt` | Deflection and successful-completion score awards. |
| `physics/ikplus-bonus-score.rkt` | `bonus/ball/score.rkt` | Ball deflection/completion scoring state. |
| `physics/ikplus-bonus-session-tests.rkt` | `bonus/ball/tests/session-tests.rkt` | Ball session phases, object order, contact and recovery. |
| `physics/ikplus-bonus-session.rkt` | `bonus/ball/session.rkt + bonus/common/award.rkt` | Ball bonus service ordering, reactions and completion; extract shared award type. |
| `physics/ikplus-hit-reaction-tests.rkt` | `bonus/ball/tests/hit-reaction-tests.rkt` | Reaction poses, placements and floor-shadow rows. |
| `physics/ikplus-hit-reaction.rkt` | `bonus/ball/hit-reaction.rkt` | Original hit-reaction animation, placement and reaction shadow rows. |
| `physics/ikplus-retail-entropy.rkt` | `bonus/ball/retail-entropy.rkt` | Reference RAM-based entropy and original ball-spawn choices. |
| `physics/ikplus-shadows.rkt` | `graphics/shadows.rkt + bonus/ball/shadows.rkt` | Split common shadow geometry from ball fighter pose/reaction lookup. |
| `physics/ikplus-shield-collision.rkt` | `bonus/ball/collision.rkt` | Published fighter/shield collision planes and ordered contacts. |
| `physics/ikplus-shield-tests.rkt` | `bonus/ball/tests/shield-tests.rkt` | Shield transitions, placement and collision plane regressions. |
| `physics/ikplus-shield.rkt` | `bonus/ball/shield.rkt + input/encoding.rkt` | Shield stance machine and fighter/shield placement; extract joystick encoding. |
| `physics/ikplus-sound-tests.rkt` | `bonus/common/tests/sound-tests.rkt` | Bonus sound priority, delays and same-service shield promotion. |
| `physics/ikplus-sound.rkt` | `bonus/common/sound.rkt` | Shared bonus sound latches, cooldowns, delayed cries and shield-hit promotion. |
| `scenery/bank.rkt` | `game/control-tables.rkt` | Reader for the packaged pause/scenery control-table manifest. |
| `scenery/session.rkt` | `scenery/session.rkt` | Single-event scenery selection, random draw order and mode gates. |
| `scenery/tests/scheduler-tests.rkt` | `scenery/tests/scheduler-tests.rkt` | Scenery priority, gates, random draw order and active-event lifetime. |
| `title/bank.rkt` | `title/bank.rkt` | Original title art, tables, poses and integrity metadata. |
| `title/fighter-preview.rkt` | `title/fighter-preview.rkt` | Title miniature fighter animation and original placement. |
| `title/model.rkt` | `title/model.rkt` | Title-stage timing and model state. |
| `title/palette.rkt` | `title/palette.rkt` | Title palette streams and publication. |
| `title/panels.rkt` | `title/panels.rkt` | Title logo, credit panels and source panel operations. |
| `title/particles.rkt` | `title/particles.rkt` | Title particle paths and wipe state. |
| `title/planar.rkt` | `title/planar.rkt` | Original title planar bitmap storage and drawing primitives. |
| `title/player-setup-render.rkt` | `title/player-setup-render.rkt` | Draw player-count selection, device joining and recovery prompts. |
| `title/player-setup.rkt` | `title/player-setup.rkt` | Multiplayer join/confirm/clear setup model. |
| `title/puzzle.rkt` | `title/puzzle.rkt` | Production-card puzzle reveal and tile movement. |
| `title/random.rkt` | `game/random.rkt` | Shared deterministic/supplied-word generator currently named for title use. |
| `title/render.rkt` | `title/render.rkt` | Title image presentation and the current help/Christmas credit overlays. |
| `title/replicas.rkt` | `title/replicas.rkt` | Retain/draw title fighter replicas. |
| `title/scene-control.rkt` | `input/keyboard.rkt + input/scene-actions.rkt + app/options.rkt` | Split held-key state, scene action translation and initial scene selection. |
| `title/title-tests.rkt` | `title/tests/title-tests.rkt` | Title stages, assets, planar drawing, animation and controls. |
| `tools/attract-smoke.rkt` | `tools/racket/attract-smoke.rkt` | Bounded deterministic/native idle-loop smoke runs. |
| `tools/audio-smoke.rkt` | `tools/racket/audio-smoke.rkt` | Effect playback/device probe and PCM/WAV smoke output. |
| `tools/build-christmas-assets.rkt` | `tools/racket/build-christmas-assets.rkt` | Build seasonal art from the maintained source manifest. |
| `tools/christmas-contact-sheet.rkt` | `tools/racket/christmas-contact-sheet.rkt` | Draw a reference sheet for seasonal sprite placement. |
| `tools/christmas-smoke.rkt` | `tools/racket/christmas-smoke.rkt` | Seasonal replay and bounded native input/render checks. |
| `tools/controller-test.rkt` | `tools/racket/controller-test.rkt` | Interactive controller probe and saved event recording. |
| `tools/music-restart-smoke.rkt` | `tools/racket/music-restart-smoke.rkt` | Exercise audio/music continuity through repeated restarts. |
| `tools/music-smoke.rkt` | `tools/racket/music-smoke.rkt` | Render/probe the original score and individual music voices. |
| `tools/pause-scenery-smoke.rkt` | `tools/racket/pause-scenery-smoke.rkt` | Bounded animated-pause and scenery native checks. |
| `tools/title-capture.rkt` | `tools/racket/title-capture.rkt` | Capture title animation reference frames. |
| `water-animations.rkt` | `scenery/water.rkt` | Sun-reflection and shoreline displacement state. |

### Python files

All destinations in this table are beneath `tools/python`.

| Current file | Destination | Responsibility |
| --- | --- | --- |
| `analyze_gui_events.py` | `diagnostics/analyze_gui_events.py` | Summarize GUI CSV callback intervals, delays and slow handlers. |
| `extract-background-animations.py` | `scenery/extract_background_animations.py` | Extract leaf/periscope pixels and apply original blit stencils. |
| `extract-retail-ambient.py` | `scenery/extract_retail_ambient.py` | Extract pixel-exact fish/bird/crawler/spider/visitor art and metadata. |
| `extract-retail-bomb.py` | `bonus/extract_retail_bomb.py` | Package bomb tables and prepared indexed artwork from R66. |
| `extract-retail-bonus-sounds.py` | `audio/extract_retail_bonus_sounds.py` | Extract exact Paula sample ranges for bonus and fight effects. |
| `extract-retail-fight.py` | `fight/extract_retail_fight.py` | Package fighter art and game tables; move shared source reading to common/listing.py. |
| `extract-retail-foam.py` | `scenery/extract_retail_foam.py` | Extract water/foam displacement tables and associated data. |
| `extract-retail-highscores.py` | `highscore/extract_retail_highscores.py` | Package Top 50 artwork, defaults and runtime tables. |
| `extract-retail-music.py` | `audio/extract_retail_music.py` | Build and verify the sparse original IK+ score image. |
| `extract-retail-periscope-mask.py` | `scenery/extract_retail_periscope_mask.py` | Recover the original periscope stencil from the retail image. |
| `extract-retail-scenery.py` | `scenery/extract_retail_scenery.py` | Package the shared scenery and animated-pause control tables. |
| `extract-retail-title.py` | `title/extract_retail_title.py` | Extract title planar art, original tables and fighter opacity. |
| `extract-retail-water.py` | `scenery/extract_retail_water.py` | Recover original reflection and shoreline animation tables. |
| `make-ambient-preview.py` | `scenery/make_ambient_preview.py` | Render ambient/Pac-Man reference sheets. |
| `make-collision-masks.py` | `bonus/make_collision_masks.py` | Build provisional collision masks from maintained sprite artwork. |
| `make-fish-pillar-comparison.py` | `scenery/make_fish_pillar_comparison.py` | Reproduce fish/pillar masking comparisons. |
| `make-periscope-comparison.py` | `scenery/make_periscope_comparison.py` | Compare periscope frames/locations between preserved variants. |
| `make-scenery-preview.py` | `scenery/make_scenery_preview.py` | Render water and masked-periscope scenery preview. |
| `physics/extract_ball_masks.py` | `bonus/extract_ball_masks.py` | Extract reference ball opacity masks from the original image. |
| `physics/verify_math.py` | `bonus/verify_math.py` | Independent 68000 arithmetic and binary-table checks; replace text delimiter checks. |
| `physics/verify_retail_collision_buffers.py` | `bonus/verify_retail_collision_buffers.py` | Independent oracle for original collision-buffer construction. |
| `recover_retail_colors.py` | `common/recover_retail_colors.py` | Recover retail Copper palettes and recolor extracted artwork. |
| `tools/extract-bonus-reactions.py` | `bonus/extract_bonus_reactions.py` | Extract fighter reaction moves, poses and shadow data. |
| `tools/make-bomb-contact-sheet.py` | `bonus/make_bomb_contact_sheet.py` | Render indexed bomb art and kick poses into a contact sheet. |
| `tools/retail_data.py` | `common/retail_data.py` | Read addressed numeric data from the R66 source listing. |
| `tools/test-retail-bomb.py` | `bonus/test_retail_bomb.py` | Verify bomb data against independent R66 fixtures. |
| `tools/test-retail-fight.py` | `fight/test_retail_fight.py` | Verify fighter data extraction and source address domains. |
| `tools/test-retail-highscores.py` | `highscore/test_retail_highscores.py` | Verify Top 50 data against original contracts and captures. |
| `tools/test-retail-music.py` | `audio/test_retail_music.py` | Verify deterministic score extraction and sample data. |
| `tools/test-retail-title.py` | `title/test_retail_title.py` | Verify repeatable title extraction and corruption detection. |
| `validate.py` | `validation/validate.py` | Coordinate packaged-data checks; migrate source-layout assertions to behavior tests. |

### Supporting files and new infrastructure

| Current file or category | Destination | Responsibility |
| --- | --- | --- |
| `run-macos.sh` | Unchanged path | Launch with the matching development Racket and local collections. |
| `README.md` | Unchanged path, reorganized content | Launch/controls/subsystem navigation and inventory of root files. |
| `CONTROLLERS.md` | `docs/controllers.md` | SDL3/NES30 setup, mappings and diagnostic instructions. |
| Every `*-IMPLEMENTATION-PLAN.md` | `docs/plans`, same basename | Preserved feature plans plus this active refactoring handoff. |
| `physics/ANNOTATED.md` | `docs/reference/ANNOTATED.md` | Original ball arithmetic and source-address commentary. |
| `physics/retail-ball-disassembly.asm` | `docs/reference/retail-ball-disassembly.asm` | Annotated reference assembly, retained without semantic edits. |
| `physics/retail-ball-masks.json` | `assets/bonus/ball/retail-ball-masks.json` | Candidate/reference masks consumed by the ball tooling/model. |
| `ambient-viewer.html` | `diagnostics/captures/viewers/ambient-viewer.html` | Browse exported ambient frames. |
| `bird-viewer.html` | `diagnostics/captures/viewers/bird-viewer.html` | Browse exported bird frames. |
| `leaf-viewer.html` | `diagnostics/captures/viewers/leaf-viewer.html` | Browse exported leaf-eater frames. |
| `pacman-viewer.html` | `diagnostics/captures/viewers/pacman-viewer.html` | Browse exported Pac-Man frames. |
| `periscope-viewer.html` | `diagnostics/captures/viewers/periscope-viewer.html` | Browse exported periscope frames. |
| `ambient-preview-2x.png` | `docs/reference/previews/ambient-preview-2x.png` | Ambient reference sheet. |
| `fish-pillar-mask-comparison.png` | `docs/reference/previews/fish-pillar-mask-comparison.png` | Original/fixed fish occlusion comparison. |
| `pacman-preview-2x.png` | `docs/reference/previews/pacman-preview-2x.png` | Pac-Man cameo reference sheet. |
| `periscope-mask-comparison.png` | `docs/reference/previews/periscope-mask-comparison.png` | Periscope stencil comparison. |
| `periscope-stage18-vs-stage19.png` | `docs/reference/previews/periscope-stage18-vs-stage19.png` | Preserved stage comparison image. |
| `scenery-preview-3x.png` | `docs/reference/previews/scenery-preview-3x.png` | Courtyard scenery reference image. |
| Existing `assets/**`, except the newly relocated mask file | Existing paths | Runtime/reference art, tables, manifests, PCM, WAV and MOD files; add individual README rows. |
| `input/mappings/nes30.txt` | Unchanged path | Maintained SDL NES30 mappings; document format and loader. |
| `input/tests/fixtures/nes30-usb.json` | Unchanged path | Recorded USB events; document capture provenance and replay consumers. |
| New `tools/python/run.py` | Same path | Registry/dispatcher for documented Python tool commands. |
| New `tools/python/common/paths.py` | Same path | Central game/repository/assets/source path defaults. |
| New `tools/python/common/listing.py` | Same path | Shared listing reader and verified opcode overlays extracted from the fight tool. |
| New Python package `__init__.py` files | Each tools package | Define tool package boundaries without side effects. |
| New `tools/python/validation/check_layout.py` | Same path | Verify file ownership, Python placement, maintained-folder rules and documented dependency constraints. |
| New `tools/python/validation/check_readmes.py` | Same path | Verify filename rows, descriptions, child links and complete README coverage. |
| New `tools/python/validation/tests/test_checks.py` | Same path | Exercise inventory exclusions and missing/stale README row detection in temporary fixtures. |
| New `tools/racket/check-house-style.rkt` | Same path | Reader-aware mechanical source documentation/style checks. |
| New `tools/racket/tests/style-tests.rkt` | Same path | Exercise style checker recognition with valid and deliberately invalid source strings. |
| New `tools/racket/run-tests.rkt` | Same path | Explicit model/presentation/native test groups and aggregate failure reporting. |
| New `docs/refactoring-inventory.json` | Same path | Track every source move/split, review status and verification result. |
| New `docs/architecture.md` | Same path | Subsystem boundaries, dependencies and resource ownership. |
| New `docs/validation.md` | Same path | Runtime setup, test groups, baseline evidence and replacement validation coverage. |
| New `docs/tool-migration.md` | Same path | Old/new development commands and output locations. |
| New focused tests and replay fixtures | Owning subsystem `tests` or root `tests/fixtures` | Preserve extraction-sensitive behavior missing from existing coverage. |
| New `README.md` files | Every maintained folder | Responsibility, complete immediate-file inventory, subfolders, ownership and checks. |

Additional Racket modules introduced by the splits in section 3 and application extraction in
section 4 must be added to the ledger and to their folder READMEs before the corresponding phase
is complete. Keep generated negative style/layout test samples in strings or temporary directories,
so deliberately invalid examples do not become exceptions to the maintained-source rules.
