# IK+ controller support implementation plan

Add SDL3 controller input to IK+, beginning with an 8BitDo NES30 connected by USB to the current Apple Silicon Mac. The first deliverable is a controller diagnostic that proves detection, button mapping, and compatibility with Racket's GUI event loop. Then connect the controller to the title, fights, ball practice, bomb practice, and campaign progression through shared logical input.

The implementation baseline is commit `ab6db5e`, `Fix bomb bonus timing, contacts, rendering, and FPS`, inspected on 15 November 2026. This is a plan for subsequent implementation. The NES30's actual USB identity, firmware mode, and input mapping must be measured in the diagnostic; no particular device GUID or physical button index has been established yet.

## 1 Scope and player behavior

Support one assigned controller for the existing white human player. Keep keyboard controls usable alongside it. Preserve the campaign model's existing two-controller vector, with the second entry neutral in the public one-player game. Adding a second human, a controller configuration screen, Bluetooth validation, analog-stick controls, rumble, and controller firmware updates are later work. Audio filter implementation remains postponed.

Use SDL3 for controller input. Keep Racket responsible for windows and GUI dispatch, Skia responsible for presentation, and racket-audio responsible for sound. Both raster and GPU modes must use the same input service.

| Control | Title | Fight or bomb game | Ball bonus or ball practice |
| --- | --- | --- | --- |
| D-pad | No new title navigation | Original eight-direction movement and move selection | Original eight-direction shield input |
| Physical A | Start campaign | Hold Fire | No gameplay action |
| Physical B | Start campaign | Alternate Fire, enabled in the initial NES30 profile | No gameplay action |
| Start | Start campaign, including from a paused title | Pause or resume | Pause or resume |
| Select | No action | Return to title only if already paused when pressed | Return to title only if already paused when pressed |

Starting a campaign consumes the triggering press. A held A, B, or Start must not immediately attack or pause the new fight. Start and Select act once per press, with no repeat while held. Select pressed during active play does nothing; holding it and then pressing Start must only pause.

These are logical actions, not synthesized keyboard events. In particular, keyboard Space currently pauses independent ball practice. Controller Fire must not inherit that behavior. Keep the existing keyboard bindings, including R, P, Escape, B/O on the title, and opt-in diagnostics. Do not add the previously rejected E/D/C or K/L bindings.

## 2 Existing integration points

| Existing file | Relevant behavior and intended use |
| --- | --- |
| [main.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt) | Owns keyboard state, scene changes, pause/restart, the 16 ms GUI timer, and 20 ms model steps. Currently reads keys separately in campaign play and both practice paths. Replace those reads with a common logical controls snapshot. |
| [title/scene-control.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/title/scene-control.rkt) | Maps keys to scene actions and suppresses held keys until release. Retain keyboard semantics and share action dispatch with controller actions. |
| [fight/input.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/input.rkt) | `fight-controller-code` converts directions and Fire to the original mixed-polarity controller byte. Reuse it unchanged. |
| [physics/ikplus-shield.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-shield.rkt) | `joystick-nibble` converts directions into the original shield input. Reuse its opposite-direction cancellation and transition tables. |
| [campaign/session.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/campaign/session.rkt) | Already accepts the two controller bytes and routes them to the current fight or bonus participant. Keep device concerns outside this module. |
| [run-macos.sh](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh) | Selects the sibling Racket and prepares Skia/racket-audio collection links. Preserve that interpreter and collection setup when documenting controller tools. |
| [input-sampling.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/input-sampling.md) | Establishes the Amiga input contract: direction bits are active-low; Fire is active-high. Neutral is `#x0f`, and neutral with Fire is `#x1f`. |

The current GUI timer runs approximately every 16 ms and services the simulation in 20 ms steps, with at most five catch-up steps in a callback. Input collection must continue when paused, during the title's audio lead-in, and during restart delays. Rendering callbacks must not collect input or operate controller handles.

## 3 SDL3 dependency and native thread validation

Use the published [Racket sdl3 package](https://pkgs.racket-lang.org/package/sdl3), accessed through a small project adapter. Prefer its individual raw modules for initialization, gamepads, joysticks, hints, and required types/constants. The inspected bindings include manual updates, state queries, device enumeration, and mapping functions. Avoid an umbrella import that unnecessarily loads image, font, audio, or rendering bindings. See the [raw gamepad bindings](https://github.com/rmckayfleming/racket-sdl3/blob/master/raw/gamepad.rkt) and [library loader](https://github.com/rmckayfleming/racket-sdl3/blob/master/private/syntax.rkt).

The selected SDL3 release must provide the used APIs from SDL 3.2.0 or later. Record the tested SDL version, Racket version/architecture, package source revision/checksum, and native library path in the diagnostic report and setup documentation. Use the matching Racket's `raco` for package installation. On this Mac, the native library must support ARM64. The old Intel-only libstem binary is not part of this implementation.

Make dependency loading optional at runtime: disabled controllers, pure model tests, and keyboard fallback must work without either the Racket SDL3 package or its native library. Catch dependency/loading/initialization failures at the adapter boundary, report the reason once, and return a disabled backend. Avoid import-time device initialization.

Before gameplay integration, build a small Racket GUI harness using the same eventspace arrangement as the game. Initialize only `SDL_INIT_GAMEPAD`; SDL initializes its joystick/event dependencies automatically. Create no SDL window and initialize neither SDL video nor SDL audio. [SDL initialization reference](https://wiki.libsdl.org/SDL3/SDL_Init)

SDL initialization belongs on the native main thread. Verify the actual thread from the GUI callback with `SDL_IsMainThread`, adding a minimal FFI binding if the package does not expose it. On Apple platforms this means the thread that entered native `main`, not merely a Racket thread named the GUI handler. The local Racket Cocoa backend checks this at module instantiation, but the harness must verify the actual lifecycle call sites. [SDL main-thread definition](https://wiki.libsdl.org/SDL3/SDL_IsMainThread)

Keep initialization, device ownership, polling, and shutdown serialized through the game GUI eventspace in the initial implementation. Do not add a controller place or audio-worker dependency. If the main-thread check fails, fix native dispatch in an isolated lifecycle bridge and validate it in the harness before integrating the game. Do not suppress the check or move initialization into an arbitrary worker. Any bridge must avoid calling back into Racket from a foreign thread or blocking the GUI while waiting for work queued to that same native thread.

Verify missing-symbol behavior, SDL3 boolean conversion, unsigned 32-bit instance IDs, and the ABI for GUID structures passed or returned by value. The inspected package uses an array FFI type for GUID returns; test that against the selected SDL headers rather than assuming the declaration is correct. Keep any required compatibility bindings narrow and inside the adapter. Free SDL-allocated arrays and mapping strings with `SDL_free`; do not free borrowed strings or the borrowed joystick behind an open gamepad. [Enumeration ownership](https://wiki.libsdl.org/SDL3/SDL_GetJoysticks), [mapping string ownership](https://wiki.libsdl.org/SDL3/SDL_GetGamepadMapping)

Acceptance for this phase: a Racket GUI window stays responsive while controller state updates; initialization and cleanup run on the correct thread; the program opens and closes repeatedly without native crashes; and no SDL window or audio device appears.

## 4 First milestone NES30 diagnostic and verified mapping

Add a small diagnostic runnable independently of game assets and audio. It should show raw joystick data alongside normalized gamepad controls, refreshing displayed values at no more than 10 Hz while sampling at the game timer's cadence. Provide a `--list` mode for dependency/device information and a `--record PATH` mode for a bounded inspection recording. Retain an interactive display because visual confirmation of diagonals and button labels is essential.

Enumerate raw joysticks as well as mapped gamepads. An NES30 that appears as a joystick but lacks an SDL mapping is different from a controller that the OS has not exposed. Display:

- SDL and Racket versions, process architecture, and native-main-thread result.
- Device name, vendor/product IDs, GUID, current instance ID, and reported connection type.
- Raw axis, hat, and button counts and changing values.
- Whether SDL considers the device a gamepad and its effective mapping string.
- Normalized directions, Fire, Start, Select, and the physical labels confirmed by the user.
- Update duration, disconnect/reconnect status, and the latest sample sequence.

Follow this physical test sequence with the user's NES30 over USB:

1. Record its current startup/firmware mode and detection result. If a mode change is needed, use the instructions appropriate to that firmware; do not update firmware as part of controller support. The [NES30/FC30 manufacturer manual](https://download.8bitdo.com/Manual/Controller/N30%2BF30/N30%2BF30_Manual_V4.pdf) describes different operating modes, including macOS and USB operation.
2. Observe neutral, all four cardinal directions, and all four diagonals. Release between observations and confirm neutral returns.
3. Press physical A, B, Start, and Select individually. Check remaining buttons without assigning game actions to them.
4. Hold a diagonal together with A, then with B. Confirm Fire does not replace a direction.
5. Unplug while holding a direction or Fire. Reconnect, including a trial with a button held. Confirm a new connection is detected without a stuck state.
6. Repeat while a Racket GUI window is focused, unfocused, in fullscreen, and after a pause/restart in the eventual integration harness.

SDL3's face-button enums describe positions such as South and East; these are not reliable substitutes for a controller's printed A/B labels. Establish the NES30 label-to-position mapping from observation. Keep the SDL hardware mapping and the IK+ action profile separate: the first maps raw hats/axes/buttons to standardized controls, and the second assigns Fire/Start/Select. [SDL button conventions](https://wiki.libsdl.org/SDL3/SDL_GamepadButton)

Use SDL's existing mapping when it passes the sequence. If mapping is absent or wrong, generate a device- and platform-specific mapping from the observed GUID and controls, load it with `SDL_AddGamepadMapping`, reopen/reconcile the device, and rerun the sequence. Mapping syntax supports buttons, axes, and hats; do not hardcode a global assumption such as “axis 0 is horizontal” in the game. A digital D-pad exposed as axes must ultimately yield the same four direction booleans. [SDL mapping API](https://wiki.libsdl.org/SDL3/SDL_AddGamepadMapping)

Save a compact fixture containing the observed identity, effective mapping, firmware mode if known, raw observations, normalized states, and expected logical controls. Include only a verified NES30 mapping override in the repository. Keep connection logs and unique serial numbers out of committed fixtures unless needed and deliberately selected. Do not claim hardware support based solely on synthetic tests.

## 5 Module boundaries and proposed files

Keep input policy testable without SDL, a window, Skia, or audio. Use this flow:

```text
keyboard events                 SDL3 state polling
       |                               |
keyboard source                 controller profile
       |                               |
       +------ logical input state ----+
                       |
          scene actions and tick controls
                       |
         existing fight and shield encoders
                       |
            existing game simulations
```

| Proposed file | Responsibility |
| --- | --- |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/state.rkt` | Pure logical controls, independent source state, press edges, consumption until release, focus/connection arming, and deterministic merging. |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/actions.rkt` | Pure controller-to-scene action rules, simultaneous-action priority, and adapters to the existing Amiga input encoders. |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/controller.rkt` | Backend lifecycle facade, lazy loading, device selection, normalized snapshots, and disabled/fake backends. |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/sdl3.rkt` | Native SDL ownership, enumeration, state reads, mappings, error handling, and explicit cleanup. |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/profiles.rkt` | Mapping from standardized controller controls to IK+ actions, including the measured NES30 physical A/B labels. |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/mappings/nes30.txt` | Only a verified SDL mapping override, if the built-in mapping needs correction. |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/tools/controller-test.rkt` | Device listing, interactive diagnostic, and bounded observation recording; reuse the production adapter. |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/tests/` | Pure state/action tests, fake backend lifecycle tests, model integration/replays, and the recorded NES30 fixture. |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/CONTROLLERS.md` | Setup with the matching Racket, measured NES30 mode/mapping, launch commands, troubleshooting, and platform validation results. |

Suggested adapter operations are `open-controller`, `controller-poll!`, `controller-status`, and `controller-close!`. A poll returns an immutable snapshot containing connection generation, instance ID, monotonic observation time, sequence number, profile identity, and held standardized controls. Retain the individual physical contributors to an action, including the two face buttons that can produce Fire. Apply consumption to those contributors before merging them into a logical action; otherwise a blocked A would incorrectly suppress a fresh B press. Status contains readable device and error information. Native pointers stay inside the SDL adapter.

The pure layer exposes operations equivalent to setting keyboard/controller source state, consuming held controls, applying focus/connection changes, taking one-shot scene actions, and reading current tick controls. Exact names may follow local conventions; retain these responsibility boundaries.

## 6 Polling and resource lifecycle

Use SDL's documented manual polling mode: disable gamepad events and joystick events, manually update device state, and query held controls. Do not introduce a second application event loop with `SDL_WaitEvent` or unconditional `SDL_PollEvent` calls. SDL explicitly supports state queries with manual [gamepad updates](https://wiki.libsdl.org/SDL3/SDL_SetGamepadEventsEnabled) and [joystick updates](https://wiki.libsdl.org/SDL3/SDL_SetJoystickEventsEnabled). `SDL_PumpEvents` has its own main-thread requirement and can process native window events; it is not the default integration path. [Event pump reference](https://wiki.libsdl.org/SDL3/SDL_PumpEvents)

Choose one update call per service pass that covers the required state in the selected SDL version; verify raw-joystick discovery as well as mapped gamepads. Do not accidentally update twice through nested wrappers. Poll immediately before reading the controller state in the GUI timer. Verify that disabled input events do not cause an accumulating unused event queue during extended connect/disconnect trials; handle any remaining SDL event types explicitly without replacing Racket's event pump.

Refresh the device list at startup and approximately every 250 ms, including while no device is connected. Check the assigned handle's connection state on every poll. A missing controller must never block startup or hold the eventspace waiting for hardware. Reconcile asynchronous discovery rather than declaring that no controller exists because the first enumeration was empty.

Initial device-selection policy:

- `auto` assigns the first usable mapped controller, ordered by current instance ID. Report the chosen device in Diagnostics. Opening another controller must not steal an existing assignment.
- An optional GUID selector restricts eligible devices to that profile. A GUID identifies a device type/mapping, not a unique physical unit. If multiple matching units are present, use the documented initial order; multi-player assignment is outside this release.
- After an assigned device disappears, retain its expected profile and accept a matching replacement/reconnection. Do not silently switch to an unrelated connected pad in the middle of a campaign.
- A reconnect uses a new instance ID and connection generation. Discard old snapshots and close retired handles exactly once. [SDL instance ID lifetime](https://wiki.libsdl.org/SDL3/SDL_JoystickID)

No general analog-stick mapping is needed for this milestone. If the NES30 exposes its digital D-pad as axes, normalize only the observed mapping and reject impossible opposite directions at the logical layer. Future stick support can add calibrated thresholds/hysteresis independently.

The input adapter is the only SDL client in the present game. It owns SDL startup/shutdown for this process. On shutdown, stop further polls, mark the backend closed, clear logical state, close owned gamepad/diagnostic joystick handles, release outstanding allocated buffers, and call SDL shutdown on the lifecycle owner thread. Repeated close calls are harmless. A gamepad's borrowed joystick must not be separately closed. Do not rely on Racket finalizers to call thread-sensitive shutdown functions. If another SDL client is introduced later, replace this exclusive ownership with a shared runtime manager. [SDL shutdown rules](https://wiki.libsdl.org/SDL3/SDL_QuitSubSystem)

Controller failures must leave the render and audio systems running. Degrade to keyboard input, clear controller state, and pause active play when failure removes an assigned controller. A missing dependency is not the same as an ordinary unplug; do not retry library loading every frame.

## 7 Logical input and action rules

Store keyboard and controller contributions independently. A controller release must not release a key that is still held, and a keyboard release must not release a controller button. Merge each held direction/Fire with logical OR, then cancel opposing directions on the same axis. Left plus Right yields no horizontal direction; Up plus Down yields no vertical direction. Other-axis input remains valid. This matches the existing encoding helpers.

Keep Fire as a held input, not a one-shot “attack” command. The original fight tables choose moves from direction, Fire, facing, and game context. The controller layer must not invent attack buttons, repeat kicks automatically, or change the bomb footsweep hold/release rule. Releasing the D-pad produces neutral input; the shield's existing state machine decides whether its pose changes.

Calculate Start/Select/title-confirm edges from successive actual observations. Repeated identical snapshots cannot repeat an action. A new focus-loss, disconnection, or backend-failure transition takes priority over all menu edges in the same service: suppress input, ensure the game is paused, and discard that service's menu requests. This must never become a pause followed by an accidental unpause. Otherwise, derive actions from the scene and pause state at the beginning of that service:

1. A valid Select press while already paused requests title and consumes other simultaneous menu presses.
2. Otherwise, Start requests one start/pause/resume action appropriate to the entry scene.
3. Otherwise, a Fire edge on the title requests campaign start.

Do not reinterpret the rest of a button batch after an action changes scene or pause state. A plus Start on the title starts once. Start plus Select during active play pauses once and does not immediately return to the title. Controller buttons do not close the application.

Every scene change, next bonus participant, restart, and pause/resume boundary consumes currently held gameplay controls and triggering menu buttons until physical release. Track consumption per source/control, so release of one device cannot rearm another. Keep the existing keyboard scene-control tests; consolidate duplicate held-state bookkeeping rather than maintaining two competing keyboard hashes.

On initial attachment, reconnection, and controller focus regain, require a real neutral observation before accepting fresh controller presses. Treat synthetic neutral values emitted while disconnected/unfocused as output suppression, not proof of physical release. This prevents a held Start at plug-in from starting/resuming a game, and prevents held Fire from producing an unintended action after a scene change.

## 8 Game integration and timing

Extract the existing `on-char` action `case` into a shared game action dispatcher. The keyboard continues to ask `scene-key-action` what to do; the controller requests the same internal actions through its own scene rules. Debug keys remain keyboard-only. All paths call the existing scene transition, pause, restart, and close functions.

At the beginning of each existing GUI timer callback, before the branch that skips simulation while paused:

1. Update/reconcile controller state and device connection status.
2. Update the pure input state and identify one-shot menu actions.
3. Apply any new focus/disconnection pause request and discard competing menu requests; otherwise dispatch the permitted menu action once.
4. Continue the existing timer logic using the resulting scene/pause state and clock revision.

Move the timer's `now` capture or recompute it after any action that resets the clock, so an old timestamp cannot create a negative gap or phantom catch-up. Preserve `clock-revision` and the current scene/participant guards.

For each logical 20 ms step, read current merged controls and pass them through the existing encoders:

- Campaign: `fight-controller-code`, then `(vector player-one-code #x0f)` into `campaign-step!`.
- Ball practice: `joystick-nibble` into `bonus-step!`.
- Bomb practice: `fight-controller-code` into `bomb-step!`.
- Manual N stepping: use the same logical state reader and scene lifecycle. Never add a second, keyboard-only model entry point.

Poll native controller state once per GUI callback, not once per render and not five times during a catch-up burst. Catch-up steps use the latest held state, matching the current keyboard sampling approach; a one-shot menu action is dispatched only once. This is sampled input, not a claim of preserving sub-poll taps or reconstructing historical hardware state. If a scene changes inside a burst, the existing guard stops the burst and input consumption applies before the next scene's step.

Reuse the existing timer while paused and during startup/restart holds so Start can resume play. Do not tie controller service to `unless paused?`. R must continue resetting the game and traces without closing/reopening the controller or resetting the music worker. Controller input must not bypass the restart silence/GC preparation.

Capture/export modes force controllers off. They remain deterministic, do not need SDL, and cannot be interrupted by a controller button. Normal gameplay remains at 50 Hz regardless of controller poll cadence.

## 9 Focus loss and disconnection

Track whether the game frame is active through the frame's activation hook. Keep the canvas's keyboard focus handling. Gamepad eligibility should not depend on a canvas retaining keyboard focus after a button click, but another application or the separate Diagnostics window becoming active must suppress gameplay input.

SDL cannot infer the focus of a Racket-owned window in the same way it can an SDL window. Validate input delivery with no SDL video window. If the SDL backend needs `SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS` to receive state reliably, enable it only at the input collection layer and enforce the game-frame activation gate before any action or gameplay state is accepted. Background collection must never mean background gameplay. [SDL background-input hint](https://wiki.libsdl.org/SDL3/SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS)

When an assigned controller disconnects, or the game loses activation during active play while a controller is assigned, immediately suppress its controls and pause the active fight/bonus through the existing pause path. Do not toggle an already paused game back to running. With no controller assigned, retain the existing keyboard-only focus behavior. Focus regain or reconnection does not auto-resume; after release/neutral, the user explicitly presses Start or keyboard P. Keyboard P may resume after an unplug even without a replacement controller, allowing keyboard fallback.

For disconnects, show a compact paused-state notice such as `CONTROLLER DISCONNECTED` with a short resume hint. Keep device identifiers and mapping details in Diagnostics, not the normal HUD. Once the user resumes with keyboard or controller, clear the notice. Ensure the notice is composed identically in raster and GPU paths and invalidates any affected cached image. Ordinary input must not add permanent overlays.

Distinguish initial absence from loss: starting the game with no controller must neither pause nor show a disconnection banner. On the title, loss suppresses input but does not close the application or start a campaign. Fullscreen activation transitions must remain recoverable with fresh input.

## 10 Configuration and documentation

Add these options to the game and matching launch keyword arguments:

| Option | Behavior |
| --- | --- |
| `--controller auto` | Default. Try SDL3, attach an eligible controller when available, and retain keyboard fallback. |
| `--controller off` | Do not load SDL3 or open devices. |
| `--controller-guid GUID` | Restrict assignment to the measured profile. Validate syntax and reject combination with `off`. |
| `--controller-mappings PATH` | Load explicit local SDL mappings after built-in/project defaults, so deliberate user overrides win. |

Resolve project-owned mapping paths with `define-runtime-path`. No absolute developer-machine path belongs in runtime loading. Validate options before GUI startup. Report a missing explicitly requested mapping file as an actionable command-line error; missing optional project overrides are harmless. The diagnostic must share the same selection/mapping behavior.

Use a data-defined action profile so physical A/B aliases can be changed without editing simulation code. A full remapping UI is deferred. Document the selected profile and verified NES30 mode. Do not assume that a macOS USB mapping also identifies the device in Bluetooth, XInput, or another operating system.

Add controller status to the existing throttled Diagnostics refresh: backend status, chosen device, normalized controls, poll timing, connection generation, and blocked-until-neutral state. Update title/help text with the supported controller actions without adding controller prompts for unavailable buttons.

Document installation of the SDL3 native runtime and Racket package with the matching interpreter. Do not silently install software from the game launcher. Keep `run-macos.sh` as the game launcher and add a small diagnostic launcher or a documented command that reuses the same interpreter; the standalone diagnostic should need neither Skia nor racket-audio collection links.

## 11 Automated verification

Write meaningful tests against the public input contract and existing simulations. Pure tests use fake backend snapshots and run without SDL, a controller, GUI, or audio device.

| Test group | Required coverage |
| --- | --- |
| Encoding | All independent direction/Fire combinations reproduce `fight-controller-code`; shield inputs reproduce `joystick-nibble`; neutral is `#x0f`; diagonals survive; opposite directions cancel. |
| Source independence | Keyboard and controller can hold the same action; either releasing leaves the other active; opposing sources cancel one axis without corrupting the other. |
| Physical profile | Recorded NES30 neutral/cardinals/diagonals/A/B/Start/Select normalize as observed; unknown device indices are not treated as NES30 controls. |
| Scene actions | Title start, one pause per Start press, resume while paused, Select only from an already paused scene, simultaneous buttons, disconnect/focus-loss priority over menu edges, and Fire doing nothing in ball practice. |
| Consumption | Start/Fire held across title-to-fight, fight-to-bonus, bonus-to-fight, R, pause, and participant changes remain suppressed until release. Test the two Fire aliases independently. |
| Device lifecycle | No device at launch; late connection; repeated enumeration; stable assignment; unplug while held; changed instance ID on reconnect; held-at-connect arming; non-selected device removal; close twice. |
| Focus | Unfocused input has no effect; suppressed output does not falsely count as physical release; regain requires neutral and does not auto-resume. |
| Failure handling | Missing package/library/symbol; initialization or open failure; invalid mapping; stale snapshot generation; backend error during play. Keyboard fallback and shutdown still work. |
| Timer integration | Polling while paused/startup-held, zero-step callbacks, one-shot actions in a five-step catch-up burst, clock resets during dispatch, manual N, and disabled capture modes. |

Add model integration tests that feed the same logical input sequence through the keyboard and fake-controller sources and compare simulation results for a fight, shield movement, and a bomb footsweep/release sequence. Reuse the existing campaign replay to verify fight-to-ball and fight-to-bomb progression with the new input adapter. Do not change move tables, physics, score expectations, or replay seeds to make input tests pass.

The implementation worker should run the new input tests plus the existing title, fight model/player replay, campaign progression/bomb/replay, shield, bonus-session, and bomb tests. Run GPU presentation tests when available if changing pause notices or title/help rendering. Compile the game with the matching Racket and verify `--controller off` in an environment where SDL3 is unavailable.

Example future test command after the proposed test directory exists:

```sh
cd /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco test \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/tests \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/title/title-tests.rkt \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/tests/model-tests.rkt \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/tests/player-replay-tests.rkt \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/campaign/tests/progression-tests.rkt \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/campaign/tests/bomb-tests.rkt \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/campaign/tests/replay-tests.rkt \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-shield-tests.rkt \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-bonus-session-tests.rkt \
  /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/bomb/tests
```

Set `PLTCOLLECTS` using the existing launcher convention when a selected test needs local Skia/racket-audio. Use a temporary collection root containing links to the sibling checkouts and preserve the trailing default search path. Do not accidentally run the system `raco` against modules compiled for another Racket.

## 12 Hardware acceptance and performance

Use the NES30 over USB for the release acceptance. Test normal gameplay with sound on, Diagnostics initially hidden, in windowed and fullscreen modes. Complete:

1. Launch with no controller, connect it later, and start from the title using a fresh A or Start press.
2. Exercise all eight fight directions with and without Fire, then check both fighter facings.
3. In ball practice and a campaign ball bonus, verify all shield directions and that A/B never pause the game.
4. In bomb practice and campaign bombs, move, jump, footsweep, release, and kick again. Confirm input timing has not changed the original hold behavior.
5. Pause/resume in every scene. Hold Start for several seconds; it must toggle only once.
6. Hold Fire or a direction during scene progression and R. Confirm that the next scene waits for release before accepting the held control.
7. Unplug during a diagonal+Fire, then reconnect with buttons held. Verify one pause, no stuck movement, no automatic resume, and successful keyboard fallback.
8. Switch applications, use Diagnostics controls, and enter/leave native fullscreen. Confirm focus gating and recovery without dead controls.
9. Restart repeatedly with sound on, then close the window. Check for errors, native crashes, controller-handle leaks, and audio underrun regressions.

Add bounded opt-in input measurements to the existing GUI trace: update/read duration, enumeration/open duration, accepted logical controls at model ticks, and connection/focus/scene-consumption changes. Avoid per-poll printing or updating widgets at 50/60 Hz.

Compare otherwise equivalent `--controller off` and enabled runs using the existing R-triggered five-second trace. Measure normal connected-state polling separately from attach/open operations. An initial engineering target is steady-state poll/read p95 below 1 ms on this Mac, with no recurring controller-induced callback approaching the 20 ms simulation interval. Investigate breaches rather than treating this as a proven device guarantee. If attach/open stalls the GUI, resolve backend scheduling before release; do not hide the stall by changing simulation speed or disabling catch-up guards.

Report software observation-to-tick delay separately from USB/device latency. Polling on the existing GUI timer avoids adding another queued 50 Hz input stage, but it is not a promise of zero latency. Actual physical-to-screen latency needs a different measurement.

Windows and Linux use the same logical layer and SDL adapter, but platform support must be reported as verified only after native-library loading, device enumeration, polling, disconnection, and GUI lifecycle tests there. A successful Mac run does not validate the NES30's other firmware modes or transports.

## 13 Implementation order and completion criteria

| Milestone | Deliverable and exit criterion |
| --- | --- |
| 1 Dependency and GUI proof | Compatible SDL3/package loading, correct native thread, polling in a Racket GUI harness, and clean shutdown. No gameplay changes yet. |
| 2 NES30 diagnostic | Interactive tool, actual USB observations, confirmed A/B/Start/Select and all directions, reconnect proof, and verified mapping fixture. |
| 3 Logical input | Pure source merging, held-state consumption, arming, scene actions, and fake backend tests pass. |
| 4 Production SDL adapter | Optional loading, owned resources, periodic discovery, stable assignment, error fallback, and lifecycle tests. Reuse the diagnostic backend. |
| 5 All-scene integration | Shared action dispatcher and model input path work for title, fights, both practices, and campaign transitions, including pause/restart/focus. |
| 6 Configuration and feedback | CLI options, compact disconnect feedback, throttled Diagnostics, help text, and setup documentation. |
| 7 Acceptance | Existing regression suites pass; actual NES30 windowed/fullscreen play and failure recovery pass; timing and audio comparisons show no material regression. |

Keep these as reviewable commits or equivalent checkpoints. Do not mix controller implementation with the postponed audio filter or unrelated gameplay changes. Hardware-dependent validation can wait for the user to operate the controller while independent pure tests and integration work proceed, but the NES30 milestone must retain an explicit pending result until those observations exist.

Controller support is complete when the user can launch IK+, start and play the campaign, operate both bonus games, pause/resume, recover from unplugging, and close the application using the verified NES30 USB setup without requiring Diagnostics or breaking the existing keyboard controls. The implementation report should identify the tested library/package versions, measured device mode/mapping, tests run, and any platform validation still outstanding.
