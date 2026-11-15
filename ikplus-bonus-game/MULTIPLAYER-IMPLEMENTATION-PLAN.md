# IK+ implementation plan for one to three human players

Add local play with one, two, or three humans, using the existing three fighters, SDL3 input, and ball and bomb bonuses. The user has chosen to keep every human playing every round in two- and three-player games. One-player mode retains the current campaign rules.

The implementation baseline is `c34be4b` (`Add SDL3 controller support to IK+`), inspected on 15 November 2026. This document specifies future implementation; the proposed options and interfaces below do not exist yet.

## 1 Player behaviour

| Selection | White fighter | Red fighter | Blue fighter | Round progression |
| --- | --- | --- | --- | --- |
| 1 player | Human P1 | Computer | Computer | Existing campaign qualification and elimination |
| 2 players | Human P1 | Human P2 | Computer | All humans remain for subsequent rounds |
| 3 players | Human P1 | Human P2 | Human P3 | All humans remain for subsequent rounds |

Keep these identities throughout a session. Ranking never changes fighter colours, device assignments, or score ownership. A computer victory in two-player mode does not eliminate either human.

Support one keyboard player plus controllers, or controllers for everyone. Thus two humans need two controllers or a keyboard and one controller; three humans need three controllers or a keyboard and two controllers. Solo play retains the existing keyboard/controller combination. Multiplayer gives each source exactly one owner: a controller assigned to P2 must not also drive P1, and the keyboard must not drive two fighters.

Keep arrows and Space for keyboard gameplay, and D-pad plus either NES30 A/B for controller gameplay. Do not add E/D/C or K/L bindings. Multiple keyboard layouts, network play, shared-controller turns during fights, and joining an active fight are outside this implementation.

Keep the current six-point/clock fight ending, animation and collision rules, fight speed, music, effects, and 50 Hz simulation. Multiplayer repeats rounds until players return to the title or restart; it does not introduce a separate tournament win condition. R restarts the whole session with the same roster and assignments, resetting scores and progression as it does today.

## 2 Constraints established by the current code and Amiga analysis

| Location | Constraint to address |
| --- | --- |
| [main.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt) | Owns one `game-input` and one controller, creates the default one-human campaign, and passes `(vector code #x0f)` to `campaign-step!`. |
| [input/controller.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/controller.rkt) | Owns one selected handle, one connection generation, and one latest sample. Its GUID preference cannot distinguish identical controllers. |
| [input/sdl3.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/sdl3.rkt) | Each driver owns SDL initialization and shutdown. Creating three independent current facades would duplicate subsystem ownership and polling. |
| [fight/input.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/input.rkt) | Translates only slots 0 and 1. `slot XOR 1` would access slot 3 for a blue human. |
| [fight/session.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/session.rkt) | Rejects a human blue fighter; publishes two belt colours; ticks two human markers; creates bonus participants from `(1 0)` and a two-entry award sequence vector. |
| [fight/round.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/round.rkt) | Uses retail result tables, two-player inactivity checks, and explicitly clears slot 2's human flag during retention. |
| [fight/score.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/score.rkt) and [fight/composite.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/composite.rkt) | Belt lookup and palette replacement support only white and red. The extracted belt segment ends before a third colour table. |
| [fight/hud.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/hud.rkt) | Points and scores already cover three fighters; active-player markers and belt messages cover two. |
| [campaign/session.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/campaign/session.rkt) | Already routes bonus input and awards by participant slot. It can be extended without replacing either bonus simulation. |
| [bomb/actor.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/bomb/actor.rkt) and [bomb/render.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/bomb/render.rkt) | The actor's initial human flags assume white/red. Rendering uses slot 2 for explosion artwork as well as the blue fighter, and bomb palette index 1 is changed to red. |

The reconstruction documents only one or two humans. In particular, [round outcome contracts](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/round-outcome-contracts.md) explains that the retail result groups have seven entries for ranked human masks 0–6. Three humans produce mask 7: this aliases the following group and, with a three-way tie, reads beyond the outcome table. Three-human results must not use this lookup.

The [human control contracts](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-control-contracts.md) also specify an ordered context-map predicate for slots 0 and 1. Preserve those existing semantics; the blue player's corresponding rule is an explicit extension. Keep original extracted assets and reconstruction evidence unchanged.

## 3 Session configuration and model contracts

Add a small pure module, `game/players.rkt`, for player count, fixed slot/colour metadata, rule selection, and validation. Keep configuration separate from live controller handles and from the retail model's mutable human flags.

Represent the selected human roster as an immutable three-element vector. Store source assignments in the input layer, keyed by fighter slot. A session records both its initial roster and its rules:

- `retail`: the existing one-player public mode and existing zero-/two-human model fixtures. Preserve the current allowed masks and behaviour.
- `local`: public two- and three-player modes, with initial masks `(1 1 0)` or `(1 1 1)`. Human flags remain fixed for the session.

Add a `#:rules` keyword to the fight and campaign constructors, defaulting to `retail` for existing callers. The UI passes the chosen mask and rules explicitly. The bomb actor remains an animation context; construct its flags from its actual participant slot rather than forcing it through campaign roster validation.

All new UI-to-model input uses exactly three controller bytes in white/red/blue order. Neutral is `#x0f`; each code must be an integer from 0 through 31. Computer slots receive neutral input and retain AI control. For compatibility, allow existing two-byte model calls only when slot 2 is computer-controlled, normalizing once at the public stepping boundary. Reject a two-byte input for a blue human. Keep the inner translator on a three-byte contract.

Do not replace every literal 2 in the game. Some describe two bomb parents, directions, palettes, or drawing order rather than human-player capacity.

## 4 One SDL service for all controllers

Refactor the controller facade into a pool that owns one native driver and a handle table keyed by connected instance ID. The pool enumerates all devices and reads mapped controllers, including unassigned candidates needed by the join screen. Raw unmapped devices remain visible in diagnostics but cannot join gameplay.

Use a single `SDL_UpdateGamepads` call per input-service pass, then read every open handle into one batch. SDL provides manual polling specifically for applications without its event loop. Keep the existing Racket GUI/native-thread lifecycle, optional dependency loading, NES30 mapping, macOS IOKit default, and shutdown discipline. [SDL manual gamepad updates](https://wiki.libsdl.org/SDL3/SDL_UpdateGamepads)

Maintain the current roughly 16 ms polling cadence and throttled discovery interval. Continue polling during pauses, setup, title lead-in, and restart holds. Rendering never polls devices. Avoid a controller thread/place or a second SDL initialization. Close each owned handle once and close the native driver once, including partial startup failures.

Each observation carries instance ID, connection generation, sample sequence, observation time, profile, and buttons. SDL instance IDs identify live connections and change after reconnecting; they must not be saved as permanent identities. Keep GUIDs as mapping/type information, not ownership keys. Two identical NES30s must be assignable independently. [SDL connection identity](https://wiki.libsdl.org/SDL3/SDL_JoystickID)

Preserve the standalone diagnostic through a small single-device view over the pool, or update it to use the same pool API. Do not leave a second independent lifecycle implementation. Extend its display to show devices simultaneously and the slot assigned to each.

## 5 Source assignment and input isolation

Separate physical-source state from player state. Keep keyboard state once, retain one armed/consumed-button state per controller connection, and resolve these through a pure assignment table into three logical controls snapshots.

Preserve the current protections independently for every source: neutral before arming, press edges, rejection of stale generations/sequences, focus gating, and consumed controls blocked until physically released. Releasing P1's buttons cannot affect P2; consuming one player's input cannot consume another player's newly pressed controls except at an intentional global scene boundary.

Solo may merge keyboard and its assigned pad as today, cancelling opposite directions. Multiplayer does not merge one source across players. Unassigned controllers cannot move fighters or invoke pause, restart, or return-to-title during play. Keyboard management commands such as P, R, Escape, and F1 remain available even when all gameplay slots use controllers.

Collect all action edges before dispatch. Evaluate them against the same pre-dispatch scene and pause state, then perform at most one global transition per service pass. Use this priority: focus/device-loss pause, valid return-to-title from an already paused session, then Start pause/resume. Two simultaneous Start presses toggle pause once. Select while running plus Start in the same batch only pauses; it must not exploit the newly paused state to leave the game.

Clear/consume all relevant source controls at title-to-game, restart, pause/resume, fight-to-bonus, bonus participant changes, and return-to-fight. During a catch-up burst, derive controls again after a scene transition so a pre-transition snapshot cannot leak into the next scene. Gameplay still uses the latest collected snapshot for ordinary consecutive model steps.

## 6 Title selection and joining

Add a compact title selector showing `1 PLAYER`, `2 PLAYERS`, or `3 PLAYERS`. Default to one; retain the selection when returning to the title during the process lifetime. Left/right or D-pad changes the selection on fresh presses. Existing Enter, Space, controller A/B, Start, and mouse activation confirm it. F1 remains Diagnostics.

Confirming one player keeps the current immediate start. If a pad initiated the start, assign that pad to white; keyboard remains its fallback. Starting with the keyboard keeps the existing first-eligible-pad solo behaviour.

Confirming two or three opens an in-game setup panel with white/red/blue rows. Show `KEYBOARD`, the assigned controller name, `PRESS A OR START TO JOIN`, or `COMPUTER` as appropriate. Assign the initiating source to P1; a mouse start assigns the keyboard. Other controllers join the next empty human slot with a fresh A/B or Start press. The keyboard can join with Enter/Space when it is unassigned. Already assigned sources cannot occupy another slot.

When all required humans have sources, a subsequent Enter from the assigned keyboard or Start from an assigned pad launches the fight. The press that fills the final vacancy must only join, not also launch. A/B on an already joined pad does not launch or leave. Select may release that pad's slot during setup; provide a mouse-accessible Clear action too. Escape cancels setup. After clearing P1, the next joining source fills P1 before later vacancies.

Setup is an input/UI state outside the combat simulation. Render it through the common logical scene path for raster and GPU; keep the title animation running behind it. Gameplay and campaign clocks begin only when the roster is complete. Consume setup controls before starting the opening bow.

With missing SDL or insufficient devices, leave vacancies visible and provide a route back to the player-count selector. Never silently start a requested three-human game with a computer replacing a missing player.

Add `--players 1|2|3`, default 1, and the matching launch keyword. `--fight --players 2` or `3` enters setup before fighting. Practice/capture options remain one-participant operations; reject their combination with `--players 2` or `3` with a clear argument error. Reject multiplayer with `--controller off`, since this release has only one keyboard source.

Keep `--controller-guid` as an eligibility filter, not a seat identifier: in multiplayer it filters candidate pads by mapping GUID, after which joining assigns individual connections. Mixed-model setups normally omit it. Keep `--controller-mappings` unchanged.

## 7 Fighting and multiplayer round results

Translate all human slots and continue to run AI only for computer slots. Preserve animation order, contact iteration, sound arbitration, and RNG use in the existing retail path.

Replace the unsafe opponent expression in human input with explicit ordered pairs: slot 0 uses `(1 2)`, slot 1 uses `(0 2)`, and slot 2 uses `(0 1)`. Apply the current hold/threat/facing/distance context-map predicate to those pairs. This preserves white/red behaviour and gives blue a deterministic extension using the same move maps, including facing XOR turn for ordinary input.

Keep original starting positions and three position-random draws. Local games use the existing two-human starting-facing row, including for three humans; do not derive an extra row from player count. AI selection for two local humans remains the existing two-human case. With three humans, no fighter invokes AI.

Add `fight/rules.rkt` with a pure local-result resolver. Branch before any retail outcome-table access, including announcement, retention, inactivity, and time-award gating. Local results use the existing ranking key: round points, then round score. Keep stable slot order for displaying exact ties, but identify all tied first-place fighters as winners of a draw rather than giving white a unique victory through sort order.

Use these local rules:

- A unique first-ranked fighter gets a winner announcement and the existing remaining-time score award. A computer can receive that award in two-player mode.
- A tie for first gets a draw announcement and no remaining-time award. Do not give the stable-sort first entry a tie-breaking advantage.
- A lower-place tie does not prevent a unique first-place award.
- Preserve all initial human flags. Skip the retail inactivity warnings/removal and match-over elimination path.
- Continue through recovery for 100 service ticks, the existing difficulty-indexed announcement hold, final hold for 50 ticks, and continuation for 20 ticks. A unique winner with remaining time also uses the existing 50-tick time-intro and time-award loop before final hold. First-place ties skip the time-intro/award phases. Round points reset; total scores and belt ranks accumulate.

Represent the local result explicitly in presentation data. Render it using existing fonts and colour names; do not invent numeric Amiga message IDs or feed tagged local results to `bank-bytes` message lookups. Keep retail result IDs, speaker preparation, holds, and time-award details unchanged under `retail` rules. Test the local phase order and reuse of those timing values.

## 8 Ball and bomb turns for every human

Retain the existing progression schedule: two fights followed by a bonus, alternating ball and bomb. The numbered cycle reaches ball at round 3 and bomb at round 6. In local mode, every joined human receives one turn regardless of fight placing or inactivity; computer fighters do not receive a bonus turn.

Use white, red, blue order in local mode, omitting computer slots. Preserve the existing red-then-white order in the retail two-human model. Keep one frozen participant list for each bonus handoff so a reconnect cannot duplicate, remove, or reorder a turn.

Expand bonus award sequence storage to three slots. Continue validating handoff token, participant, sequence number, and allowed award value before crediting that fighter. Duplicate/stale awards remain rejected. A turn failure ends only that turn and never removes a local human.

Route only `codes[campaign-participant]` into the live bonus; inactive players cannot move the shield or bomb actor. Start from any assigned player can still pause. Show the active player's number/colour during the existing timed intro and in the HUD marker, and consume held gameplay controls at each change of participant.

Keep current per-bonus RNG, spawn-distance and reused bomb-slot behaviour across turns. All turns in one bonus use the same difficulty, but are not promised identical projectile sequences. Increment that bonus type's difficulty once after every participant finishes. Clear previous drawings/trails and preserve the existing audio generation rules during handoff.

Update bomb actor initialization for slot 2. Ball presentation already accepts an actor slot; verify the blue body, shield, shadows, score, and turn banner together. Restart or title exit during any participant's turn must invalidate the whole old handoff, stop old effects, and prevent later callbacks from awarding into the new session.

## 9 HUD and fighter colours

Retain the existing three score/point groups. Add a human/active-turn marker for blue, with a clear distinction from the existing inactive `player-2` sprite. Use the unused corresponding third-group marker area after checking the native 320 by 200 layout; do not place it over the level/time display. Include player numbers and colours in setup and disconnect notices so colour alone is not required.

Tick marker state for all actual human slots. Extend belt-information display to include P3. Compute the blue player's rank from the same score thresholds, and use the existing white-player rank colour sequence as the explicit new blue belt sequence. Keep white/red source tables untouched; never index a nonexistent third table.

Give blue's human artwork a per-fighter colour treatment in the compositor, preserving normal painter order, occlusion, and shadows. This must not globally recolour shared palette index 9. In bomb mode it must also preserve the blue actor's gi despite the global index-1 fuse colour change. Distinguish player bodies from explosion/speaker artwork: a blast currently uses `fight-body` slot 2 and must not receive P3's belt or player styling. A small style/provenance buffer alongside the indexed pixels is an appropriate implementation; later draws must replace that information when they cover a styled pixel.

Keep raster and GPU output on the shared composer. Include the third belt colour, player markers, local result, and setup state in relevant cache invalidation. Reuse the original assets; no regenerated source bank is required. Check the ball bonus's floor/shadow path specifically so the previously fixed brown line does not return.

## 10 Disconnects and global controls

When any assigned controller is lost during a session, neutralize its source immediately and pause the whole session without toggling an already paused game. Show the affected player, for example `P2 RED DISCONNECTED`. Losing an unassigned controller does not pause. Focus loss consumes every source and requires fresh input after return.

Keep ownership stable for controllers that remain connected. Reconnection does not auto-resume or guess ownership from GUID. In the paused recovery panel, select a missing slot with keyboard/mouse; if only one is missing, select it automatically. After neutral arming, a fresh Start on an unassigned replacement controller claims that selected slot. Consume that press and require a later fresh Start/P to resume. This also works when two identical controllers reconnect in the opposite order.

Allow the keyboard to replace a missing source only if it is unassigned. Multiplayer cannot resume with a missing human source, and cannot silently substitute AI. Offer return to the title to change the roster. Preserve solo keyboard fallback after an unplug.

Any assigned player may pause/resume, subject to these recovery conditions. Select returns to the title only from an already paused session. Escape remains the keyboard fallback. R remains a keyboard/global restart command and retains assignments; there is no new controller restart chord. Normal local losses cannot disable R or the UI buttons.

## 11 Implementation sequence

| Step | Work | Exit condition |
| --- | --- | --- |
| 1 | Add `game/players.rkt`, roster validation, explicit rules, and three-code boundary normalization. | Existing retail replays remain identical; malformed rosters/inputs fail clearly. |
| 2 | Refactor `input/controller.rkt` around one native pool; preserve/update the diagnostic and fake backend. | Three independent virtual devices can be observed, disconnected, and closed without duplicated SDL lifecycle calls. |
| 3 | Add `input/players.rkt` for assignments and adapt `input/state.rkt` and `input/actions.rkt` for independent sources and batched actions. | Mixed keyboard/pad inputs, identical GUIDs, release gates, and simultaneous Start/Select behave deterministically. |
| 4 | Generalize human translation, round rules, belt data, markers, and bonus award capacity in fight modules. | Three humans fight through every result/tie case without table overreads or elimination. |
| 5 | Extend campaign participants and bomb actor/rendering; implement blue player styling and local result presentation. | All humans complete separate ball and bomb turns, retain scores, and return to the next fight. |
| 6 | Add `title/player-setup.rkt` for pure setup transitions and `title/player-setup-render.rkt` for presentation; wire main, CLI, timer input, pause recovery, and both renderers. | A user can choose, assign, play, restart, and recover 1/2/3-player sessions without diagnostics. |
| 7 | Extend diagnostics/traces and documentation, then run regression and physical multiplayer acceptance. | Ready for user testing, with virtual and physical coverage reported separately. |

Keep `main.rkt` as integration glue. Avoid growing a second controller policy or round policy inside its callbacks. Each step should leave a runnable one-player game.

Update controller setup documentation for the new supported modes and assignment workflow. Preserve unrelated local edits and reconstruction files.

## 12 Verification and acceptance

Use the sibling development Racket and the same Skia/racket-audio collection setup as [run-macos.sh](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh). Keep pure rules/input/model tests runnable without SDL, a GUI, or audio output. Extend existing suites instead of replacing retail expectations with local-mode expectations.

| Area | Required checks |
| --- | --- |
| Solo regression | Existing controller fixture, keyboard equivalence, fight/campaign replays, result/retention tests, both bonuses, and title controls. Compare model events/RNG, not just final score. |
| Roster and ownership | 1/2/3 choices; keyboard plus pads; all pads; CPU neutrality; one source cannot claim two slots; already assigned/extra pads cannot control another player. |
| Native lifecycle | Three virtual SDL devices, at least two sharing a GUID; one initialization/update/shutdown owner; unplug/reconnect produces new IDs; partial open failures; close twice; SDL disabled/unavailable. |
| Translation | All 32 codes, both facings, hold/threat/distance gates, and each human slot. Verify blue never indexes slot 3 and never receives AI requests. |
| Results | All 13 weak orderings of three ranking keys under local two-/three-human modes. Test first-place ties, lower ties, all ties, computer wins, idle humans, zero time, and six-point endings. No mask-7 access to retail result data. |
| Campaign | Run through numbered round 9 to cover ball, bomb, and another ball. Test two and three participant turns, input ownership, scoring, stale/duplicate awards, failure/success, and one difficulty advance per complete bonus. |
| Boundaries | Holds through setup, final join, Start, title/fight changes, participant changes, pause/resume, R and catch-up bursts. Opposite source releases and stale samples cannot cross players. |
| Recovery | Disconnect each assigned pad while holding direction/Fire; two simultaneous losses; identical pads returning in reverse order; unassigned loss; focus changes; keyboard takeover only if free. Require explicit resume. |
| Presentation | Raster/Metal parity for blue human, all belt ranks, all player markers, result ties, setup and recovery overlays. Check blue in both bonuses, explosion colours, source layering, shadows, and no brown line. |
| Performance and sound | Compare 1 versus 3 connected pads with diagnostics hidden. Preserve frame cadence, bounded discovery, responsive controls and restart, and the existing absence of audible stutter. |

Extend the existing opt-in trace with player slot, connection ID/generation, source assignment, and all three input codes. Trace global actions once per input-service pass and tick controls per model tick. Keep logs bounded and disk writes outside gameplay; update the CSV analyzer for any added columns while preserving old-trace readability. The existing R-triggered five-second capture is sufficient for comparative input/frame-pacing runs.

For physical acceptance, first verify the known NES30 plus keyboard in a two-player game. Then test three players using either two physical pads plus keyboard or three physical pads. Exercise simultaneous movement/Fire, every colour's ball and bomb turn, pause, restart, and unplug/reconnect in fullscreen with sound. Virtual SDL tests cover routing and lifecycle but do not establish real three-controller USB compatibility; if only the NES30 is available, report that hardware gap explicitly.

Proposed launch checks after implementation:

```sh
./run-macos.sh --renderer gpu --backend metal --fullscreen --players 1
./run-macos.sh --renderer gpu --backend metal --fullscreen --players 2
./run-macos.sh --renderer gpu --backend metal --fullscreen --players 3
```

Completion means the selected number of humans can join and remain in control for repeated fights and both bonus types, with correct scores, independent inputs, and recoverable device loss, while the existing solo campaign still passes its regression replays.
