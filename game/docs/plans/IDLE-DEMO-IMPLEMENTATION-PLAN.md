# IK+ idle demo loop implementation plan

Add the original unattended sequence to the Racket game. Let the complete title presentation finish, play one fight with three computer fighters, show the Top 50, and return to a fresh title presentation. Repeat until someone starts a game. Keyboard and controller start actions must work throughout the sequence, including the fight results and the automatically opened Top 50.

The implementation baseline is `38abc6d`, `Add Amiga Top 50 high scores and initials entry`, inspected on 15 November 2026. The target directory is `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game`. This is an implementation plan. The proposed interfaces and files below are work to perform.

## 1 Required player behavior

| Situation | Required behavior |
| --- | --- |
| Normal launch with no input | Complete the existing title, one computer fight and its results, and the Top 50 browser. Return to the beginning of the title and repeat. |
| Enter, Space, or a fresh controller Start or Fire press during the unattended sequence | Start a fresh game with the selected player count. For two or three humans, open the existing assignment screen and assign the initiating device to white. |
| Up or Down during the automatic Top 50 | Browse through the existing row-selection behavior. Preserve the browser's original timeout. |
| Escape or controller Select during the demo fight or automatic Top 50 | Return to a fresh title. Preserve the selected player count. |
| R during the unattended sequence | Restart the loop at the title and reset its deterministic demo seed. Keep the existing five-second recording behavior when tracing is configured. |
| A multiplayer assignment screen is open | Suspend automatic scene changes. Keep the title animation working behind the assignment UI. Canceling setup returns to a fresh title and re-enables the loop. |
| A human campaign, bonus practice, or scenery capture is active | Run the existing activity. The idle loop has no authority to replace it. |
| Manual Top 50 opened with H, Select at the title, or `--high-scores` | Preserve its existing browser controls and timeout. On return to the title, the normal idle sequence becomes eligible again. |
| A real solo campaign enters initials | Preserve qualification, input ownership, acknowledgment, saving, and early-exit behavior. The idle loop resumes only after returning to the title. |

Use title completion as the trigger. The original has a scripted presentation followed by a computer game. Do not add a separate inactivity countdown or reset the presentation on mouse movement or ordinary direction input. Preserve the current title-click start, one-, two-, and three-player selection, and the user's multiplayer rule that all humans continue each round.

Starting during a demo creates a new human game. It does not convert an existing AI fighter into a human or carry over demo scores, difficulty, round number, or bonus state. This follows the original restart behavior while using the port's player selector instead of the Amiga's port-number-based one/two-player choice.

## 2 Original source contracts

Use the R66 source already present in `amiga/ikplus-amiga-source-r66`. Its reference executable SHA-256 is `009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`. No new artwork or sound extraction is needed for this feature.

| Contract | Evidence and consequence |
| --- | --- |
| Title completion enters a new fight | `RunTitlePresentation` clears all human flags, finishes its script, drains 19 foreground visits, restores the scene, and calls `StartFightGame` at `$26E6`. Use `title-finished?`, including the drain. [Title presentation](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/title-presentation.md:45), [completion](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:4099). |
| One demo leads to results and scores | The dispatcher handles mode 1 for fighting, 3 for results, 4 for high scores, and 8 for title. The no-human continuation selects mode 4 and sets the initials selector to `$80`. [Dispatcher](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:1426), [continuation](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:7254). |
| Demo completion retains a short hold | After the continuation decision, the original clears the scene message, sets auxiliary message 0 for 15 services, and draws through a 20-service hold before returning to mode dispatch. Include this transition before opening the browser. [Continuation tail](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:7309). |
| No initials for AI scores | A negative initials selector enters `SortThenBrowseHighScores` directly. It never prepares a candidate. The port's persistent table is already sorted, so reuse its browse-only constructor. [High-score entry](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:13427). |
| The browser is timed and returns to title | Start at zero-based row 49, advance toward row 0, then continue the manual phase until the original display clock expires. Common cleanup selects mode 8. [Browser timing](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/highscore-contracts.md:360), [cleanup](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:13644). |
| Repeated cycles start fresh sessions | The retained neutral-input experiments show repeated mode `1 → 3 → 4 → 8` cycles. Session initialization clears difficulty before the next demo. Do not simulate a campaign that continually advances the round or demo difficulty. [Observed cycles](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/progression-investigation.md:125). |
| Fire can interrupt any no-human mode | The original tests human flags, not just title mode, and requests a fresh game through the restart path. Keep this reachability while using the port's fresh-press and device-assignment rules. [Input and restart](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/keyboard-commands.md:236). |
| Automatic fight entry preserves music | `StartFightGame` clears sampled effects and session data. Music and global options survive the clear. The additional `$0F` effect is requested by `RestartGame`, not by the title's automatic call to `StartFightGame`. [Session setup](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:9765), [restart](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:1369). |

The original dispatcher also calls `AdvanceRoundCycle` after high-score cleanup before dispatching the title. That transient update does not start another visible demo or bonus. The title's subsequent session initialization clears it. Keep the visible sequence above without running the port's campaign award or bonus machinery for that transient step.

The original random generator retains shared state across sessions. The port already substitutes private deterministic streams for reads from live Amiga memory. Continue that approach and let successive demo seeds evolve as specified in section 5. Do not claim instruction-identical AI movement or replace the random generator as part of this feature. [Original random state](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:9837), [current generator](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/title/random.rkt).

## 3 Existing implementation and timing

Most of the scene models and rendering already exist.

| Current location | Reuse or change |
| --- | --- |
| [Title model](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/title/model.rkt) | Reuse the stage sequence, five-service preview interval, and 19-visit exit drain. Preserve the title timing that the user already tested. |
| [Title stepping in main](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt:1190) | It currently resets a finished title. Replace this normal unattended reset with entry into the demo. Retain repeat behavior while multiplayer setup is open. |
| [Fight session](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/session.rkt) and [round rules](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/round.rkt) | Already support `#:humans '(0 0 0)` with retail rules, all three AI fighters, scoring, clock expiry, and demo messages. Change demo completion from a generic `'title` request to a distinct event after its missing continuation hold. |
| [Fight HUD](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/hud.rkt:66) | Already prints `DEMO` when all human flags are zero. Reuse this and the normal fighter, shadow, scenery, and result rendering. |
| [High-score session](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/highscore/session.rkt) | Reuse `make-highscore-browser`, the row scroll, sign holder, animated fighters, and timed `'title` completion. |
| [High-score entry in main](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt:1474) | Browse-only entry currently creates a fresh zero-human fight and resets scenery. Add a path that takes the completed demo presentation and preserves scenery. |
| [Controller dispatch](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt:713) and [input actions](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/actions.rkt) | Add attract-specific actions before the match/browser dispatchers. An unattended scene must not use a stale campaign assignment or pause when an unused controller disconnects. |
| [Timer callback](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt:3188) | Keep its 50 Hz simulation service, 100 ms catch-up bound, and maximum five steps per callback. Extend its transition guard to cover every attract boundary. |

A read-only baseline probe of the existing models produced these reference values. They describe this port at the baseline, before the proposed changes.

| Fixture | Result |
| --- | --- |
| Default title, no rendering | 2,866 services, or 57.32 simulated seconds, including 19 exit visits. |
| Muted zero-human fight, seed `$1988`, speed 2 | `recover` at service 1,580, `announce` at 1,680, `final-hold` at 1,830, and `demo-finished` at 1,880. Current completion requests `'title`. |
| Browser given a copy of that completed fight | Starts with master byte 8 after masking. Returns `'title` after 1,276 more services, with five wraps and row 0 displayed. |

Use these to detect accidental model changes, with the expected adjustment for the added demo-exit hold and suppressed restart effect. Sound programming consumes random values, so a sound-enabled replay need not share the muted fixture's contact timeline.

Browser timing is clock-based, not a new fixed 25-second delay. It masks the master tick to its low nibble, counts byte wraps, and tests completion on frame-publication visits. The automatic loop has a four-wrap exit if it has not reached row 0; reaching row 0 or accepting a browse direction enters the five-wrap check. Preserve that existing model. At ordinary speed the visible browser lasts about 25.6 simulated seconds. Wall time can be longer when the application drops excess catch-up time.

## 4 Ownership and scene coordination

Add `attract/session.rkt` as a small coordinator independent of GUI, Skia, SDL, audio output, and file storage. Keep the existing rendered scene symbols `title`, `fight`, and `highscores`. Track the unattended sequence separately so the same renderer can serve a human fight and a demo without confusing their input or completion paths.

The coordinator needs four phases, an integer generation, a completed-cycle count, and the next demo seed.

| Coordinator phase | Rendered scene | Owner |
| --- | --- | --- |
| `inactive` | Existing scene | Human campaign, practice, manual scores, initials, setup, or a failed automatic entry. |
| `title` | `title` | The complete unattended title presentation. |
| `demo` | `fight` | A standalone zero-human `fight-state`. There is no campaign. |
| `scores` | `highscores` | A browse-only score session and, briefly if necessary, its pending demo presentation. |

Provide operations to activate a fresh title, accept an expected completion, cancel the loop, and restart it with the configured seed. A completion must include the generation captured by its caller. Wrong-phase, stale, and repeated completions do nothing. Return explicit transition commands to the application; the coordinator must not open windows, read files, or start audio.

Suggested semantic events are `title-complete`, `demo-complete`, and `scores-complete`. Suggested commands are `begin-demo`, `begin-score-browser`, and `begin-title`. Increment the generation on cancellation, restart, and each accepted boundary. Tests should drive this coordinator through the same public operations that `main.rkt` uses.

During `demo`, `fight` points to the standalone demo model and `campaign` remains `#f`. During `scores`, the high-score session owns a copied presentation. The demo never owns `match-sources`, a recovery slot, a bonus handoff, or a score candidate. Factor common fight-bank and renderer loading out of `prepare-fight-model!`; do not call that campaign-creating helper to start a demo.

All manual activity cancels automatic ownership before disposing of scene state. Returning to the title explicitly reactivates it, except when an automatic-entry failure has suspended the loop. Opening multiplayer setup makes the coordinator inactive until setup is canceled or a game starts. Do not infer ownership from `campaign = #f`, because practice and manual browsing also satisfy that condition.

## 5 Implement the three automatic transitions

### Title to computer fight

After `title-step!`, test `title-finished?` and the coordinator phase. Emit the completion once the 19th exit visit has occurred. Do not start a demo at script completion while replicas are still draining, and do not wait for a paint callback.

Prepare a fresh standalone fight with `#:humans '(0 0 0)`, `#:rules 'retail`, the selected fight speed, the next demo seed, and the current sound preference. Preserve the normal first-round initialization, including the bow, round 1, zero scores, and difficulty 1 produced by the existing no-human setup. Use neutral codes `#(15 15 15)` on every service.

Add a narrowly scoped constructor/reset option such as `#:restart-effect?`, defaulting to the current behavior. Disable the automatic `$0F` restart request for this entry. Human restart behavior must retain its current effect. Automatic demo entry clears old effects through the existing engine generation mechanism, without restarting music.

Reset scenery on entry from the title, release the title renderer's scene resources, and reuse `draw-fight-scene`. Add the demo branch before the general practice branch in `game-single-step!`. Feed `fight-service-step!` the existing scenery-service callback exactly once per service and deliver its sound intents through the existing audio path.

### Computer fight to Top 50

Keep normal fight-end conditions and existing recovery/result phases. In the demo branch of `after-publication!`, replace the immediate terminal request with a `demo-exit` phase. Clear the main message, set the original auxiliary values, and hold for 20 services using existing publication pacing. On completion, enter `demo-finished` and emit a distinct `fight-demo-finished` event once through `fight-step-scene-request`.

Do not reinterpret all `'title` requests as demo completion. The human inactivity route also uses `'title`. Keep `fight-match-over` and its solo qualification unchanged. If `campaign/session.rkt` receives a demo-completion event in a zero-human model fixture, propagate it as a non-qualifying completion; never turn it into `campaign-match-over`.

At the application boundary, use `copy-fight-presentation` before releasing the demo reference. Pass this owned copy to `make-highscore-browser`. This carries the ending positions, facing, scores, master tick, speed, and private random state into the existing sign-holder and two-fighter browser setup. Do not recreate a blank fight for this route. Preserve live scenery across this transition.

Extend score-scene entry with an explicit origin, for example `manual`, `campaign`, or `attract`, and an optional browser presentation. Keep a pending presentation tagged with the attract generation if the asynchronous score store has not supplied its first table yet. Clear that pending value on every exit. A late load may refresh the cached table but cannot reopen a scene or replace a human game.

Use the existing in-memory sorted table. This route must never construct an `initials-entry`, call candidate qualification, create a score ID, or submit a `score-attempt`. An earlier legitimate save may still finish in the background. Automatic browsing itself must not change the stored table or its revision.

### Top 50 to title

Step the existing browser with neutral Fire and the chosen browse direction. Let its own timeout produce `'title`. Handle that completion according to the origin: only `attract` completes a demo cycle. Dispose of the score presentation and its pending handoff, reset the title model, consume held input, and activate the next title generation.

For repeatable variation, use `fight-seed` for the first demo and take the private RNG state from the completed browser presentation as the next demo seed. Record it before disposal. This is a port adaptation of the original persistent RNG. It gives successive fights variation without wall-clock seeding or changes to human campaign replay. R resets the loop to the configured starting seed. An interrupted cycle does not count as completed and does not advance this seed policy.

## 6 Keyboard, controllers, and multiplayer setup

Centralize the start path in a helper such as `start-selected-game! source`, shared by title and attract input. Remove the current title-only restriction from the underlying start operation in a controlled way. It must cancel the attract generation, clear pending demo/browser state, consume the initiating input, and either create a fresh solo campaign or open the existing multiplayer setup.

For multiplayer, use `make-player-setup` with the initiating source, just as title confirmation currently does. Retain the selected count. The next device joins the next empty slot through the existing workflow. In particular, NES30 starting a two-player game assigns white to the NES30 and lets the keyboard join red. Do not reuse previous assignments automatically.

| Input during `demo` or attract `scores` | Action |
| --- | --- |
| Enter, Space, controller Start, controller A or B mapped to Fire | Start the selected human game or its assignment screen. This also works while the loop is manually paused. |
| Escape or controller Select | Return to title. On the title, preserve the existing Escape/Select meanings. |
| P | Pause or resume the automatic sequence and audio. |
| N while paused | Advance one service through the same coordinator, including boundary handling. |
| R | Restart at title and reset the loop seed. |
| Up or Down in attract `scores` | Feed the existing browser scroll input. |
| Other directions in the demo | Leave all fighters under AI control. |
| M, F3, F, F1, L | Preserve the sound, music, FPS, diagnostics, and trace commands. |
| F6 through F10 or B in the demo fight | Preserve the existing fight speed and belt-report actions without granting human control. |

Handle attract actions before `service-match-controllers!`, `service-score-controller!`, and ordinary scene-specific keyboard dispatch. Accept fresh edges from any ready connected controller, not only `solo-pad` from an earlier session. Resolve a controller batch once against its starting phase; give return-to-title priority over start, and break equal-priority ties by SDL instance ID as the current multiplayer dispatcher does. After one accepted transition, discard the remaining scene actions from that batch.

For automatic score browsing, use the keyboard direction if it is nonneutral; otherwise use the first ready controller with a nonneutral direction in instance-ID order. Opposing directions on a device cancel, as they do in `read-controls`. Input used for browsing does not assign a device to a fighter.

Retain the neutral/release gates in `input/players.rkt` and `input/state.rkt`. Holding A through the title-to-demo boundary, key repeat, reconnecting with Start held, or returning focus with Fire held must not start a game. Consume held controls at every boundary so the start press cannot become the first attack or accept an initial later. On attract focus loss, retain keyboard press tracking until release instead of clearing it and treating repeat events as new presses. This must cover Enter as well as Space and directions.

Treat unattended scenes as having no required controller. Disconnecting the NES30 must not pause the demo or open device recovery. Let the loop continue when the window loses focus, with input disarmed until focus and release are restored. Guard both `note-game-activation!` and the canvas `on-focus` score branch, which currently pause high scores on focus loss. Human games and initials retain their existing focus and disconnect behavior. A manual P pause remains paused after focus returns.

## 7 Timing, audio, and resource lifetime

Use the existing GUI timer and model clocks. No new timer thread, sleep, recursive scene loop, or drawing-driven advance is needed. Manual pause suspends timer-driven progression. An explicit N step may complete a scene and initialize its successor, which remains paused. While multiplayer setup owns input, the setup background may replay the title script without activating a demo.

Generalize `same-turn?` in the timer to check the captured `clock-revision` for every scene, alongside the campaign revision and attract generation. It currently applies the clock check only to high scores. Every boundary and same-scene restart must reset the clock. Stop the current catch-up batch after a transition, including `fight` demo to `fight` human play, so leftover elapsed time cannot advance the new model. Render the destination's initialized frame and continue its simulation on a later callback.

Preserve the existing audio place, low-latency submission, effect generation checks, and music mixer. `effects-reset!` already clears the effect voice while retaining music. Do not recreate the worker or restart the tune at every title or browser. The initial music-to-particle synchronization applies at application startup; returning from Top 50 must not wait for a new `music-started` event that will never arrive.

Audit code that currently assumes `fight` implies `campaign`. In particular, `trace-fight-event!` uses `campaign-tick` for audio events, `toggle-sounds!` only updates campaign or practice models, and pause blinking uses the campaign clock. Give the standalone demo the fight tick, its own sound-model enable state, and the correct pause display. Drop old demo effects when leaving it while preserving the campaign's existing bonus sound handoff behavior.

Reuse immutable banks and the fight renderer object. Release scene surfaces through their existing close methods on transition and app close, on the GUI thread that owns them. Do not force garbage collection at automatic boundaries. Keep automatic score loads asynchronous and avoid disk I/O in the 50 Hz service.

If the score file is missing, corrupt, or unreadable, retain the store's existing default/backup recovery and display its reported error without stopping the timed browser. If required art or model preparation fails, return to a usable title and suspend automatic retry for that failure until an explicit R retry. A late store reply must not resurrect a canceled cycle. Preserve the existing startup fallback if the title itself cannot load. Close must cancel the coordinator and pending browser first, then use the current audio, controller, renderer, and legitimate score-save shutdown path.

## 8 Files and implementation order

| File | Work |
| --- | --- |
| New `attract/session.rkt` | Phase, generation, cycle, seed, and explicit automatic transition decisions. |
| New `attract/tests/flow-tests.rkt` | State transitions, cancellation, duplicate completions, manual activity, and setup suspension. |
| New `attract/tests/integration-tests.rkt` | Real title/fight/browser sequence, shared transition adapters, seeded repetition, ownership, and table invariants. |
| [fight/session.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/session.rkt) | Typed demo completion, the 20-service exit phase, and a constructor/reset option for the restart effect. |
| [campaign/session.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/campaign/session.rkt) | Explicit non-qualifying handling of the typed event for zero-human model callers. |
| [main.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt) | Coordinator, standalone demo ownership, loading helpers, input priority, browser handoff, audio/timing guards, cleanup, and diagnostics. |
| [input/actions.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/actions.rkt) and [title/scene-control.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/title/scene-control.rkt) | Testable semantic attract actions, preserving ordinary gameplay and manual browser mappings. |
| [Fight model tests](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/tests/model-tests.rkt), [high-score tests](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/highscore/tests/model-tests.rkt), and [input tests](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/tests/multiplayer-tests.rkt) | Boundary timing, browser ownership, fresh presses, multiple devices, and unchanged human behavior. |
| New `tools/attract-smoke.rkt` | Bounded replay and transition recording using production coordination code, with a native presentation mode. Use temporary score storage. |
| [README.md](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/README.md) and [CONTROLLERS.md](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/CONTROLLERS.md) | Describe the automatic sequence, interruption controls, and the distinction between automatic and manual score browsing. |

Implement in this order.

1. Add coordinator tests and the typed fight completion. Pin the missing demo-exit hold and the restart-effect distinction with source-derived tests.
2. Extract shared fight asset preparation and connect title completion to a standalone demo. Confirm the `DEMO` HUD, zero-human roster, and ordinary results.
3. Connect the demo's copied presentation to automatic score browsing and its timeout to title. Add origin and generation guards before wiring asynchronous loading.
4. Add start/return actions, multiplayer setup, focus handling, and disconnect behavior. Exercise same-scene demo-to-human transitions through the production dispatcher.
5. Finish audio, diagnostics, failure cleanup, and inspection entry points. Run the regression and native checks below, then update the user documentation.

Keep transition preparation and completion decisions in reusable functions outside `launch`'s nested closures. Supply GUI/resource actions as callbacks where necessary. The integration harness must exercise the same coordinator, model preparation, and handoff adapters used by the application. A native smoke driver may observe scene changes through a test-support interface, but must not implement a second version of the loop or inject completion in place of normal model stepping.

## 9 Inspection and diagnostics

Add `--demo` as a direct entry into the unattended computer fight. Its next destinations remain Top 50 and title. It is mutually exclusive with `--fight`, `--high-scores`, `--bomb`, `--skip-title`, and scenery capture/preview starts. `--players` still selects the human game to start when the demo is interrupted; it does not change the demo's zero-human roster. Reuse `--fight-speed` and `--fight-seed`.

Normal launch remains title-first. Keep `tools/title-capture.rkt` a standalone title capture unaffected by application scene sequencing.

Include the attract phase, generation, completed cycles, and demo seed in diagnostics. With an active trace, emit one event for each boundary, completion, cancel, start, and preparation failure. Include the source device for a user start. Avoid per-render console output.

The current R-triggered GUI trace automatically stops after five seconds, which cannot record a full loop. Preserve that established behavior. Have `tools/attract-smoke.rkt` collect a bounded, low-volume transition log spanning its requested cycles, and use that for end-to-end verification. Record phase, generation, cycle, simulation tick, seed, and start source, with a finite service cap in headless mode and a wall-clock cap in native mode. A five-second R trace remains useful for local pacing around one transition.

## 10 Automated verification

| Area | Required checks |
| --- | --- |
| Title completion | No demo before the full title and its exit drain. Exactly one demo after completion. Existing title snapshots and timing stay unchanged. Setup suppresses the transition, and cancel resets the title. |
| Natural demo end | Run real zero-human fights with neutral controls over multiple seeds and all five speeds. Verify point-limit or clock termination, recovery, demo announcement, final hold, the new 20-service exit, and exactly one typed completion. No bonus handoff or match-over candidate appears. |
| Handoff | The browser receives a copied ending presentation with the expected master tick, speed, RNG, and surviving fighter positions. Mutating browser animation does not mutate the retained demo fixture. Scenery advances once per service across the boundary. |
| Browser | Start at row 49, reach row 0, keep the existing publication/wrap rules, and return to title once. The sign pose and two-fighter animation remain correct. No qualification message, initials, or moving initials border appears on the browse-only path. |
| Input | Start at title completion, during fighting/results, while paused, during score loading, during browsing, and on its timeout boundary. Test held inputs, A/B overlap, key repeat, focus regain, controller replacement, and simultaneous controller edges. One command creates one fresh human session. |
| Multiplayer | Starting from an attract scene with NES30 and `--players 2` opens setup with NES30 as white; keyboard joins red. No automatic transition escapes setup. Verify all-human retention and device-exclusive automatic bonus turns. |
| Generation | Duplicate/stale model completions and score-store callbacks cannot replace a human scene, restart a closed app, or advance a new cycle. A catch-up batch stops even when both old and new scene symbols are `fight`. |
| Persistence | With a temporary populated score file, run several cycles and compare table rows, stored revision, file bytes, and submission count. They remain unchanged. An already-pending legitimate human save can finish and be shown without being resubmitted. |
| Audio | Automatic fight entry does not request the human restart effect. Normal fight effects still play. Music position continues across all boundaries. Test M/F3, pause, unavailable audio, and stale effect intents. |
| Failure handling | Delayed store load, corrupt score file, asset-load failure, close during loading, and controller disconnect leave the UI usable. A failed automatic preparation cannot retry every tick. |

Use fixed seeds for reproducibility and finite service caps to expose hangs. Derive expected boundaries from model conditions and the source holds, rather than using host-time sleeps. Run at least ten complete headless cycles with varying demo seeds, no rendering, and sparse rendering/snapshot reads. Scene order and deterministic state must agree for the same inputs and sound settings.

Run existing suites affected by the wiring: title, fight, campaign, highscore, input, and audio. Use the matching local Racket/raco with the collection setup used by `run-macos.sh`. If needed, make temporary collection links for `skia` and `racket-audio` and retain the trailing empty `PLTCOLLECTS` entry for default collections. A representative command after those collections are configured is:

```sh
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco test \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/attract/tests \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/title/title-tests.rkt \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/tests \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/campaign/tests \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/highscore/tests \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/tests \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio
```

Use the existing opt-in `IKPLUS_TEST_SDL3=1` virtual-controller tests and `IKPLUS_TEST_METAL=1` renderer checks on this Mac. Validate logical raster/Metal parity for a demo frame and the inherited browser presentation. Do not regenerate unrelated asset banks or replace the recently corrected high-score border.

## 11 Native acceptance checks

Launch the normal application with the existing local-collections wrapper and no diagnostics window:

```sh
/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh \
  --renderer gpu --backend metal --fullscreen --controller auto
```

Leave it untouched for two complete loops. Confirm that the title finishes naturally, the fight shows `DEMO`, the referee completes the result sequence, Top 50 scrolls and animates, and the title starts again. Verify sound continuity and responsive controls. Repeat one loop with the raster renderer and one with audio disabled.

Use the proposed `--demo` option to test interruption without waiting through the title:

```sh
/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh \
  --renderer gpu --backend metal --fullscreen --controller auto \
  --demo --players 2
```

Start with NES30, join red with the keyboard, and confirm a fresh two-player fight. Play through the automatically scheduled bonuses and check that each turn still has its assigned device. Separately test Start/Fire from automatic Top 50, Select/Escape back to title, unplug/reconnect without freezing the unattended loop, and manual H browsing with its original exit controls.

Use temporary `--high-scores-file` storage for automated/native fixtures that can create human scores. Compare it before and after an unattended run. During a longer native soak, confirm that scene resources and worker counts do not grow per cycle and that no discarded scene continues to receive input or submit effects.

## 12 Completion criteria

The work is complete when normal unattended launch repeats `title → computer fight and results → Top 50 → title`, with original model timing and no background mutation of scores or human progression. Fresh keyboard and NES30 start presses work from every attract phase, multiplayer setup retains correct assignments, and returning from human play restores the loop. The automated boundary tests and native fullscreen/raster checks must pass, with the results and any remaining source-fidelity limitations recorded in the implementation handoff.
