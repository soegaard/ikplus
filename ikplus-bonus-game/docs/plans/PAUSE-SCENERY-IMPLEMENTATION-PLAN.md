# IK+ animated pause and scenery scheduling implementation plan

Add the Amiga animated fight pause and replace the two independent scenery schedules with the original single-event dispatcher. A deliberate pause during a fight should show the six dancing fighter copies while music and scenery continue. Scenery should obey the original selection gates, request priorities, clocks, and event lifetimes throughout fights, bonuses, and high scores.

The baseline is `c08ec4e`, `Add the Amiga idle demo loop`, inspected on 16 November 2026. This is an implementation handoff. Proposed modules and interfaces below still need to be written. The game directory is `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game`. New module paths in this document are relative to that directory.

## 1 Player behavior

| Situation | Required behavior |
| --- | --- |
| P, controller Start, or the Pause button during an active human fight | Request the animated pause at the next fight publication boundary. Combat and the round clock stop. Three fighters perform the original script and each has a second drawn copy. |
| P, Start, or fresh Fire during the animated pause | Resume after the original pause cooldown permits it. Restore each fighter's saved position and facing, clear requests, and force idle as the original does. |
| S during the animated pause | Toggle pause pose effects. They start disabled on every entry. Music remains governed by M and F3. S is a desktop binding because P already means pause/resume. |
| Pause during a result announcement, ball bonus, bomb bonus, title, player assignment, or Top 50 | Keep the existing full freeze, including audio. These scenes do not enter the Amiga fight-pause routine. |
| Controller loss or focus loss where current human-play policy requires a pause | Freeze the current state immediately. Do not replace it with dancing fighters or reset the player's move. Recovery still requires release, reassignment if necessary, and explicit resume. |
| Controller loss during an animated human pause | Freeze that animation in place. The first explicit resume after recovery returns to the animation. A later resume action exits it. One button edge performs one action. |
| P during the computer fight in the idle loop | Run the same animated pause while the fight is active. Enter, Space, Start, and A/B still start a human game from every attract phase, including this pause. P returns to the demo. |
| R or Escape during any pause state | Keep the current restart/title behavior. Cancel the pause and its saved state so it cannot restore fighters into a newer session. |
| N | Step only a fully frozen model, as today. It does not add an extra service to an animation already running. Do not permit stepping past a missing-controller recovery gate. |

Retain F6–F10 for fight speed, F1 for hidden-by-default Diagnostics, M for master mute, and F3 for music. A/B are one logical Fire action, requiring both to be released before another fresh Fire. Preserve keyboard/controller ownership in multiplayer. Do not reintroduce E/D/C and K/L.

Normal scenery admits one current event. Water continues during eligible services even when no new event can be selected. Ball and bomb modes, and an enabled initials border, block new selection while preserving pending requests. An already selected event continues through its own handler. Title entry cancels the current event and title services do not advance scenery.

Keep the user-approved multiplayer rules, solo-only high scores, saved score table, separate fifth effects voice, and existing music startup timing. Audio filtering, other keyboard Easter eggs, German text, and a general controller remapping UI remain separate tasks.

## 2 Original behavior and source locations

Use the R66 reconstruction with image SHA-256 `009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.

| Source | Implementation responsibility |
| --- | --- |
| [Pause assembly](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:6679), `$5B30..$5CC8` | Three anchors, thirteen requested moves, initialization, stagger, script cursors, animation order, optional sounds, and exit restoration. |
| [Pause drawing](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:7756), `$64C8..$652E` | Six ordered body draws and one combined shadow filter. |
| [Pause acceptance](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:7332), `$615A..$619C` | A 25-active-service cooldown, original Space binding, and Fire exit only in mode 6. |
| [Fight publication order](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:3550) and [frame timing](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/frame-timing.md) | Publication, contact, pose sounds, then pause entry. Active timers and scenery continue in mode 6; the fight-clock gate does not. |
| [Scenery selection contracts](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/scenery-event-contracts.md) and adjacent JSON | Single event, priority, random-call order, placement, deferred handler entry, and periscope scripts. |
| [Scenery reset contracts](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/scenery-reset-contracts.md) and adjacent JSON | Selective reset, retained fields, request clearing, and landed-leaf history. |
| [Title entry](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:3905), `$24B6` | Clear the event byte without replacing the entire scenery world. |
| [Bird contracts](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/bird-runtime-contracts.md), [creature contracts](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/creature-runtime-contracts.md), and [leaf and visitor contracts](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/leaf-visitor-contracts.md) | Handler initialization, timing, signed arithmetic, retained state, terminal visits, and restoration. |
| [Water contracts](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/water-runtime-contracts.md) and [water layout](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/water-layout.md) | Restoration before water, master-byte parity, shoreline/foam/reflection order, drift, and deterministic foam relocation. |
| [Random service](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/random-service.md) | Source random draws come from mutable Amiga memory. Retain explicit supplied-random fixtures and document the port's replacement stream. |

Several analyzers linked by the research documents are absent from this lean bundle. Use the retained contracts, JSON, and pinned assembly bytes. Do not make the implementation or CI depend on an unavailable analyzer. The contracts establish instruction behavior and supplied-input traces, rather than a complete emulator recording.

## 3 Current code and proposed file boundaries

The current [pause handling](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt:1382) uses one `paused?` Boolean to stop every model and pause audio. The GUI separately blinks the pause label. The fight service already separates 50 Hz counters from prepared/published frames and owns the needed animation and sound state.

The current [scenery service](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt:1162) steps background and ambient worlds independently, then water and foam. The ambient scheduler selects every 157 services. The background scheduler independently selects leaves/periscopes. Neither receives the source game mode or initials-border state. Foam uses invented random samples and fixed phase seeds. These production scheduling paths must be replaced, rather than wrapped in another timer.

| File or group | Work |
| --- | --- |
| `fight/pause.rkt`, new | Pure pause choreography, saved positions/facings, cursors, entry/exit requests, and ordered drawing descriptions. |
| [fight/session.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/session.rkt), [fight/state.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/state.rkt), [fight/sound.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/sound.rkt) | Integrate mode 6 into service and publication, cooldowns, optional pose-sound dispatch, and typed pause events. |
| [fight/painter.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/painter.rkt), [fight/composite.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/composite.rkt), [fight/render.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/render.rkt) | Six copies, source drawing order, shadows, cache identity, and pause HUD. Reuse current indexed art. |
| `game/pause-control.rkt`, new | Desktop manual pause versus full freeze, pending commands, and recovery nesting. Keep GUI widgets out of this state model. |
| `game/service-context.rkt`, new | Small immutable context carrying post-increment master byte, original mode, and border-enable state to scenery. |
| `scenery/bank.rkt`, `scenery/session.rkt`, `scenery/events.rkt`, new | Packaged control tables, one event dispatcher, persistent shared fields, requests, supplied random input, and event handlers. |
| `scenery/view.rkt`, new | Immutable display description and adapters to the existing art and masks. Rendering must not advance the model. |
| [water-animations.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/water-animations.rkt), [foam-animations.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/foam-animations.rkt) | Accept the real service master and current water phases. Remove the production foam RNG and fixed phase seeds. |
| [background-animations.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/background-animations.rkt), [ambient-animations.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/ambient-animations.rkt) | Retain capture/showcase APIs and reusable geometry. Ordinary gameplay must stop calling their old automatic schedulers. |
| [main.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt), [campaign/session.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/campaign/session.rkt), [attract/scenes.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/attract/scenes.rkt), [highscore/session.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/highscore/session.rkt) | Mode/clock adapters, lifecycle ownership, one scenery callback per eligible service, controls, audio, and transitions. |
| [title/model.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/title/model.rkt), [bomb/session.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/bomb/session.rkt), [physics/ikplus-bonus-session.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-bonus-session.rkt) | Explicit master-byte initialization/handoffs and supplied-master support. Place bonus scenery callbacks inside their service boundaries without changing physics-frame counters. |
| [title/scene-control.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/title/scene-control.rkt), [input/actions.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/actions.rkt), [input/players.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/players.rkt) | Pause actions, fresh Fire exit, S binding, and existing multiplayer ownership/recovery. |
| [extract-retail-fight.py](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/extract-retail-fight.py), new `extract-retail-scenery.py` | Verified pause data and scenery control bank. Reuse `tools/retail_data.py`. |
| New tests and `tools/pause-scenery-smoke.rkt` | Source fixtures, model integration, native rendering, controller actions, and bounded unattended checks. |

Keep the unrelated root `.gitignore` change and untracked `amiga/` research files outside this feature's commits. Recheck the working tree before implementation.

## 4 Extract data and establish fixtures

Extend the fight bank with the three bytes at `$5B30`, the thirteen script bytes at `$5B33`, and provenance for the six drawing offsets encoded at `$64DA`, `$64F8`, and `$6516`. Check the two padding bytes separately. Preserve the distinction between a requested move and a visible pose.

The scenery bank should include the four basic event IDs, X/Y/color/limit arrays, bird direction/endpoints/banks, extended selector, fish sites/repeats, leaf sites/drift, visitor paths, periscope scripts and destinations, water seeds and the necessary initial shared-state values. Reuse already checked water/foam tables where they are complete. Store original addresses, lengths, hashes, index domains, and a schema version. Fail on source gaps or inconsistent copies of a table.

The corrected fish contract, for example, lists site Y values that differ from some constants in `ambient-animations.rkt`. Validate all copied constants against the current R66 contracts. If corrected coordinates invalidate a pre-masked atlas cell, regenerate that affected bank and its mask fixtures together. A scheduler fix must not reuse a cell masked for a different destination.

Package the bank under `assets/scenery/`. Runtime play must not require Python, the research checkout, or an Amiga disk image. Missing/corrupt banks need a useful startup error through the existing responsive error path.

Before integration, create small independent expected traces from the source contracts for both pause stagger branches, selection priorities, retained requests, each event's first and terminal visits, and water/foam boundaries. Expected results must not be generated by calling the new Racket implementation. Preserve original instruction anchors so fixture provenance is reviewable.

## 5 Separate animated pause from full freeze

Introduce explicit state for `running`, `animated-pause`, and `frozen`, with pending pause/resume commands. A full freeze records its reason and the underlying mode. It can suspend either normal play or an animated pause. Controller recovery can block resume independently of a manual freeze.

Keep the fight's round phase separate from its pause substate. The campaign must not interpret an animated pause as a completed fight, a bonus handoff, or a fresh campaign. Expose predicates such as `fight-pause-active?`, `model-frozen?`, and `user-paused?` with one meaning each. The last predicate includes animated pause for Select-to-title and button labels, but must not be used to suppress all timers or music.

Audit every current `paused?` consumer in `main.rkt`, including the GUI timer, audio synchronization, controller dispatch, focus callbacks, stepping, Diagnostics, render keys, restart completion, score loading, and `paused-frame`. Animated pause advances normally on the existing 20 ms model service. Full freeze suspends it. Existing capture/restart/loading gates retain their own purposes.

Queue manual fight pause for the publication boundary after contact and pose-sound selection, before preparing the next combat frame. If results have already taken ownership, use the normal frozen-results behavior rather than forcing mode 6. On a final scoring hit, reproduce the source ordering: a pause accepted after that publication can precede the next round-completion check.

Accept at most one pending toggle. A command received while the cooldown is positive is ignored and requires a new input edge later; it must not become a delayed toggle when the cooldown expires. Load the cooldown with 25 on both accepted entry and accepted exit. Keep this counter in the fight service so it also prevents immediate re-entry after resuming. Fresh-edge input is a desktop policy that preserves existing controller release requirements.

A safety freeze is immediate and bypasses this publication wait. Cancel a still-pending manual entry when safety recovery takes over. Preserve an already active choreography. Require fresh input after focus/reconnection, and never automatically resume because a device appeared.

Increment a pause/control revision when commands take effect. Add it to the GUI catch-up batch's existing scene, campaign, attract, audio-generation, and clock-revision guards. A reset or pause transition must not execute leftover catch-up work against another state.

## 6 Implement the original pause choreography

### Entry

Accept entry only from the active fight phase. Save X and facing for slots 2, 1, 0. Set slot 0/1/2 coarse X to 76/56/36, clear visible poses, request the first script move, and call the existing force-move operation with move zero. Clear all three script cursors and facings. Do not clear human flags, scores, hit/recovery state, or the whole sound state unless the original entry writes them.

Start pause pose effects disabled. Draw one byte from the fight's existing random stream and mask with one. For zero, update slot 0 twice and slot 1 once before the first ordinary pause pass. For one, skip these extra updates. Do not reseed or replace this with an arbitrary visual offset.

The requested-move script is:

~~~text
16 16 16 16 00 04 0C 17 04 00 22 0A 16
~~~

Values above are hexadecimal move IDs. Extract and verify them rather than maintaining another manually copied runtime table.

### Foreground preparation and publication

For each pause pass, first visit slots 2, 1, 0 and inspect frame flag `$10`. At a transition, use that slot's cursor to request/force its script entry, clear its request, increment the cursor, and wrap after entry 12. Then separately advance animations in order 2, 1, 0. Do not call human move translation, AI decisions, contact resolution, round outcomes, or bonus progression.

Preserve the ordinary animation interpreter, including human holding/reversal behavior. Three-human mode is a port extension, so add a fixture proving the third human's script progresses without silently changing the roster to AI.

Use the existing prepare/wait/publish pattern. With adjustment zero, speed indices 0–4 publish after 2, 4, 5, 6, or 7 eligible services. Re-read speed during a wait. Preserve byte wrapping and strict `wait > threshold`. Rendering and GPU presentation do not advance scripts.

The 50 Hz pause service advances master, active/pacing counters, cooldown, award/recovery timers, delayed effects, scenery, and HUD marker timing. It does not advance fight time/divider, auxiliary-message countdown, contacts, points, or campaign progress. Recovery must retain its two-stage decrement rule: hit/wait `1/1` becomes `0/1`, then `0/0`.

### Drawing

Prepare six immutable body records in this exact order:

| Draw | Fighter slot | Coarse X |
| ---: | ---: | --- |
| 1 | 2 | Its animated X |
| 2 | 2 | `(X + 104) & 255` |
| 3 | 1 | Its animated X |
| 4 | 1 | `(X + 68) & 255` |
| 5 | 0 | Its animated X |
| 6 | 0 | `(X + 30) & 255` |

These are duplicate drawings of three animated fighters, not six independently controlled fighters. Preserve full-raster mirroring, source placement `2*X - 32`, slot colors, current belts, and the human blue palette extension. Combine the six shadows and filter once. Do not draw the normal result speaker or auxiliary message in this frame path. Use the existing PAUSE HUD with the serviced master tick for its blink.

The original body wrapper can advance hit-mark phases on each draw. Prepare those side effects in six-draw order, including two visits to a slot where applicable, rather than simply cloning a record after one update. Actual Skia drawing remains pure. Repeated painting of one snapshot must leave all state, random draws, and sound requests unchanged.

Use a pause revision and publication counter in renderer cache identity. A normal and paused picture with the same counter must not reuse a stale image. Clean up all six copies on exit without carrying duplicate shadows into normal combat.

### Exit

After a published pause frame, accept a pending fresh exit only when the 25-service cooldown is zero, then reload it to 25. Restore saved X/facing, force move zero and clear requests in source order. Discard prepared pause drawing and prepare the next ordinary fight frame. Retain current scores, round time/divider, and the feedback timers that advanced during pause. Do not restore the old animation cursors or undo recovery.

A full freeze resumes its exact suspended state instead. Restart, Escape, close, and human takeover cancel the pause record without restoring it into a replacement fight. Generation checks must also cover failure and delayed callbacks.

## 7 Pause audio and input

Keep using the existing racket-audio worker and fifth effect voice. Animated pause must not call the worker's full-pause operation. Music continues at its current position, with no restart note, new device, resampling job, or extra queue reserve.

When pause pose effects are enabled, invoke `dispatch-pose-sounds!` once per published frame for the three original slots, after publication. Do not invoke it six times for the copies. Preserve the shared immediate/delayed effect priority and next-service promotion. Turning the pause option off stops new pose dispatches; it does not invent a source-side flush of already queued/delayed effects or rewrite previous-pose state. Master mute and a safety freeze retain their existing worker behavior.

Map P, Start, and the Pause/Resume button to the same control operation. Space and controller A/B can exit an animated human pause as fresh Fire. Consume that exit until physical release so it cannot also attack. During multiplayer, accept controller actions only from assigned human devices. Preserve the established solo keyboard fallback. Unassigned devices must not resume a human match.

Attract takeover retains priority over pause exit: Start/Fire in a paused demo begins the selected human session, including player assignment. Select/Escape returns to title. A held A/B or repeat P must not produce an immediate exit after entry. The cooldown uses active services, stops during a full freeze, and cannot delay R, Escape, or close.

S and a Diagnostics checkbox control pause pose effects only while the choreography exists. The button label and help should distinguish an animated pause from a fully frozen recovery state. Do not add permanent gameplay overlays or expose internal counters on the game screen.

## 8 One scenery world and its lifetime

Make one scenery session own the current event byte, scenery tick, shared basic coordinates/frame/motion/color, site/crawler counters, fish timer/initialization, bird bank, four request words, extended initialization/X/Y, visitor path/frame, periscope script/cursor/hold/body/wake, water/foam state, previous drawing footprints, and the sixteen landed-leaf slots and cursor.

Use widths and signed tests from the source. Keep an event's persistent state separate from its current visible mark. Finishing an event does not mean every shared field is zeroed. A fresh struct with default fields on every selection would lose fish timing, visitor path progression, and other retained behavior.

Give the scenery session one deterministic replacement random stream with injectable source words, reusing the existing random helper's byte convention. Default its seed to `$1988`; optionally expose `--scenery-seed` for reproducible diagnostics. All scenery selectors and handlers share this stream in source call order. Keep it separate from fight/title/bonus random streams, preserving the port's existing subsystem isolation. Matching draws validates the scheduler, but an equal seed does not recreate the Amiga's memory-driven randomness. Foam consumes no random draws.

| Boundary | Required scenery handling |
| --- | --- |
| Initial application session | Initialize from loaded source field values, then apply the source's selective reset and water initialization. |
| Ordinary fight round, pause entry/exit, or result phase | Preserve the same scenery session. |
| Fight to bonus, between human bonus turns, bonus to fight | Preserve session and pending requests. Change the supplied mode gate. |
| Fight to Top 50 and its internal phases | Preserve session. Supply the actual border-enable state, including its initial enabled value zero in the animation counter. |
| Enter title | Clear the current event as `$24B6` does. Stop scenery services while in title. Preserve the other state fields unless a separate original writer applies. |
| Automatic title to demo, or ordinary start after title | Resume the preserved scenery session. Do not create an independent demo scheduler. |
| Explicit desktop R restart or direct practice launch | Keep a documented fresh, reproducible scenery reset as a desktop convention. Do not treat this as proof that Amiga F1/F2 performs a cold reset. |
| Enter or leave an export/showcase | Use a separate capture session. Preserve production state and require fresh controls on return. |

Model selective reset separately from creating a new session. The reset keeps the scenery tick, some frame/motion fields, fish timing, periscope body/wake values, water masks, and landed-leaf cursor. It clears requests, the current event, and remembered addresses. Cover those distinctions with nonzero initial-state fixtures.

Track display clearing separately from logical field reset. Title screen reconstruction and a fresh backdrop can erase visible marks while retaining source history fields. Do not resurrect leaves by redrawing every retained address after a title transition. Ordinary crawler cleanup must still erase only the covered parts of landed leaves.

## 9 Reproduce selection and request handling

Each eligible service increments `SceneryTick` modulo 256, then dispatches `event & 7`. Event zero selects a new event. The new handler first runs on the next dispatch, including for explicit requests. A terminating handler does not select a replacement in the same service.

Only the event-zero scheduler applies the bonus and border gates. Return without consuming requests or randomness in modes 5/7 or with an enabled high-score border. Do not insert this test around every active handler, and do not blanket-cancel an active spider or periscope at a bonus boundary.

| Selection route | Random bytes consumed | Result |
| --- | ---: | --- |
| Blocked by mode/border | 0 | Remain idle; retain requests. |
| Visitor request | 0 | Clear only visitor request; select event 6. |
| Periscope request | 0 | Clear only periscope request; select event 7. |
| Fish request | 1 | Prepare basic choice `$18`; retain request until fish initialization. |
| Bird request | 2 | Choose site and bank; retain request until the bird reaches its endpoint. |
| Ordinary tick gate fails | 1 | Consume the first draw, then remain idle. |
| Ordinary basic selection | 3 | Discarded draw, decision/group/site draw, bird-bank draw. |
| Ordinary extended selection | 3 | Discarded draw, decision draw, fresh extended-table draw. |

Priority is visitor, periscope, fish, birds. Requests raised during an active event wait; they do not interrupt it. The ordinary tick gate is `(tick & $FD) == 0` on the already incremented byte, admitting 0 and 2. A decision byte below `$80` selects a basic group/site. Otherwise a fresh draw selects the sixteen-byte extended table, containing thirteen leaves, one visitor, and two periscopes. These are table weights, not measured event-frequency percentages.

Basic selection resets only its documented shared fields. Crawler placement uses the old cursor plus 16 before normalizing the next cursor. Every basic group consumes the bird-bank draw: bit 6 set selects bank zero; otherwise use `40*(sample & 3)`. This happens even when the chosen event is not birds.

Expose `scenery-request!` for the four source request types. Existing diagnostic request buttons should use it during ordinary scenes. Direct force APIs remain available only to isolated capture/test sessions. The full typed-key-history Easter-egg system is outside this milestone.

## 10 Bring event handlers onto the shared clocks

Preserve the existing verified art and masks, but replace timing and initialization shortcuts where they violate the scheduler contract.

| Event | Required behavior and regression checks |
| --- | --- |
| Birds | Movement/drawing gate uses scenery tick low two bits. Advance coarse X by direction, end before drawing the exact endpoint, clear the bird request there, and use X low bits for wing phase. Preserve the selected 0/40/80/120 bank and color/site mapping. |
| Spider | First gate on scenery tick low two bits. For master 0–63, keep frame and conditionally toggle motion bit 0 using signed water row-17 phase. For master 64–255, perform the source ascent/descent update. Preserve repeated toggles, limits, terminal cleanup, and the retained thread. A simple up/down loop is insufficient. |
| Crawler | Gate phase movement and endpoint checks on scenery tick; retain draws on the other eligible calls. Preserve four painted rows and five cleanup rows, twelve phases, coarse-X movement, and site cursor progression. Verify partial landed-leaf erasure. |
| Fish | First random byte chooses period 3/4. A single second byte jointly chooses site, direction, and repeat eligibility. Retain the incoming frame tick, clear the request on initialization, and service the timer immediately. Respect signed tests, the phase-six X change, repeat count, fixed Y, and no paint on restart/completion visits. |
| Leaf | Initialization consumes one site draw and falls through. Each visit consumes drift; odd master values also advance Y and consume a new landing-threshold draw. Keep wrapped signed-X correction, original site offsets, the 108–112 threshold mapping, and the sixteen-slot landed ring. |
| Visitor | Retain the four-path cursor between activations. Initialization uses no random bytes. Advance frame and X under the original even-master gates, omit the terminal endpoint drawing, then increment/mask the path for next time. |
| Periscope | Initialize on its first handler visit, choosing script before location with two draws. Retain high-bit token holds, cursor advancement on master phase zero, FE one-row body, FF early termination, immediate first wake advance, and subsequent six-call wake cadence. |

For the atomic desktop service, supply the same master byte to the visitor's two source reads. Keep fixtures capable of supplying distinct samples to document that source distinction, without inventing intra-service interrupts in production.

Periscope high-bit tokens decoded at master phases 0/1/2/3 can occupy 11/22/33/44 calls before the next token. Test all eight scripts and all four initial phases. Do not replace that behavior with a uniform ten-tick timer.

The existing fish atlas uses location, direction, cycle, and pose to recover the pre-masked rectangle. A retained fish frame tick or non-drawing boundary must not desynchronize its selected cell from the actual X. Apply the same coordinate-to-mask check to birds, periscopes, and visitors. Reject unsupported bank indices with context instead of silently clamping them into unrelated art.

## 11 Water and rendering order

One scenery service performs these operations in order:

1. Restore the old fish, crawler, and periscope footprints according to the incoming event and saved-address gates.
2. On an even supplied master byte, advance water phases and generate masks/reflection choices, then apply any drift correction.
3. Prepare shoreline writes, foam writes, and sun-reflection writes in that order.
4. Increment scenery tick and dispatch one handler.

Keep water's generated masks from before drift correction while foam relocation can read the corrected phase bytes. Pass the master byte explicitly to water and foam. Do not derive it from a private local tick that resets whenever a scenery module is recreated.

Replace foam's current random byte with the supplied master and its fixed `phase-seeds` with live water phases. Port the eight documented formulas from `$18F44..$1918E`, including eight-bit rotations and wrapping. Initialize offset words 6 and 7 to 32. Write each old location first; only a zero byte selects a new offset for the next call. This must consume zero random samples and leave source RNG ordering unchanged.

Provide an immutable scenery view containing water choices, ordered foam patches, the current event's visible description, and persistent leaf/thread data. A view read, a skipped paint, or a second raster/Metal draw must not change state. The ordinary scene renderer consumes only this view; capture renderers consume their isolated session views.

Reuse indexed masks and nearest-neighbor art. Keep restoration, partial leaf erasure, clipping, and scenery stencil decisions in logical coordinates. Correct composition where shoreline, foam, and reflection overlap. Full Amiga display-pointer interleaving and mutable dual-framebuffer aliases are outside this milestone; use the existing atomic desktop frame convention and state this limit when comparing captures.

## 12 Supply mode and master information at the correct boundary

Replace the no-argument production scenery closure with one receiving a `service-context`. Move callbacks into the model service boundaries where necessary. A GUI wrapper calling scenery before a model increments its master can otherwise supply the wrong parity or enable a new event one service too early.

| Owning phase | Original mode supplied | Selection behavior |
| --- | ---: | --- |
| Human fight or computer demonstration | 1 | Normal scheduler. |
| Fight results | 3 | Normal scheduler. |
| Match-over and Top 50 | 4 | Normal scheduler unless the actual initials border is enabled. |
| Ball intro/play/drain/holds | 5 | Block new selection; service active event and water. |
| Animated fight pause | 6 | Normal scheduler; continue music and active timers. |
| Bomb intro/play/drain/holds | 7 | Block new selection; service active event and water. |
| Title and title-backed player assignment | 8 | No scenery services. Clear active event on title entry. |
| Full freeze, restart reserve, capture suspension, unavailable scene | No service | Retain scenery without accumulating catch-up debt. |

The border gate is an explicit logical enable flag. A border counter equal to zero can already be enabled. Conversely, ordinary Top 50 browsing is not blocked merely because the scene is called high scores. Export the relevant flag from the high-score model and test setup, initials, acknowledgment, and browser boundaries independently.

Keep monotonic trace ticks separate from the wrapped master byte. During a campaign, add a master byte owned by the campaign coordinator and advance it exactly once per service. Supply it to the fight/bonus models rather than allowing both parent and child to increment it. Add a defaulted supplied-master parameter for standalone/headless uses; without an external owner, each model advances its own byte. Give the ball session an explicit master input/state without changing its physics-frame counter or existing shield-sound promotion.

Carry the current master across automatic fight/bonus/score handoffs. Preserve the high-score model's intentional master masking; its current byte, not elapsed session ticks, becomes the scenery input. Expose title master read/initialization at automatic handoffs so entry/exit does not accidentally reseed scenery phase. Human restart retains the source restart's master clear, while desktop R continues its documented fresh-start policy. Pin these boundaries against the source writers at `$AF4`, `$19D8`, `$A45A`, and `$A860` before changing adapters.

In the fight service, scenery belongs after feedback and delayed-sound service and before HUD blinking and foreground continuation. In high scores, call it after the master/active-counter work and before border animation/foreground entry. Bonus callbacks must occur once during each eligible intro, active, drain, and final hold, including services that change participant or scene. Remove the old outer callbacks to avoid double service. Preserve the publication/contact ordering and source model counters unrelated to scenery.

The campaign/attract headless adapters must use the same context/lifecycle helpers as the GUI. Automatic title, demo, Top 50, and title cycles should exercise the production scheduler in the smoke replay. Loading the score table or switching GPU resources must not advance scenery or accept stale pause commands.

## 13 Captures and diagnostics

Keep periscope, ambient, bird, Pac-Man, and leaf-eater export modes available. Their simultaneous multi-panel actors intentionally bypass the normal one-event limit. Put this policy in an isolated showcase driver, rather than a conditional that permits extra production events. Preserve complete exports, unique output directories, cancellation, and the existing frame counts unless a source-timing correction requires a documented versioned capture change.

Add a headless `tools/pause-scenery-smoke.rkt` replay with deterministic scripted requests, both pause stagger branches, scene changes, and sparse rendering. Add a native option for raster and Metal that opens the actual game window, records transitions, and closes cleanly. Use temporary high-score files. Reuse the existing `test-support` launch entry and test controller adapter instead of introducing a second GUI event loop.

Diagnostics should show pause mode/reason, cooldown, script cursors, pose-effects setting, scenery event/tick, supplied master/mode/border flag, pending requests, and random-draw count. Keep updates at the existing throttled interval. Add opt-in trace events for pause requested/entered/resumed/cancelled, scenery selection/initialization/completion, blocked requests, and scene handoffs. Avoid formatting or writing a detailed event every paint. Preserve R's five-second recording and L's early save.

## 14 Verification

| Area | Required checks |
| --- | --- |
| Extraction | Source hash and opcode anchors; bank schemas and all table boundaries; deterministic regeneration; affected atlas coordinates and masks. |
| Pause entry | Both supplied random-bit branches, source slot order and saved values, all supported human rosters, pending prepared frame, entry after a scoring hit. |
| Pause choreography | Independent pose/X/facing/cursor trace through script wrap; all five speeds; speed change during wait; six-copy draw order; no AI/contact/score/clock advance. |
| Pause service | Cooldown 25 to zero, reload on entry/exit, ignored commands during cooldown, no duplicate pending toggle, byte wrap, recovery `1/1`, delayed sounds, marker blink, unchanged round/divider/aux countdown. |
| Pause exit | Restore only specified fields, force idle, consume Fire, no stale prepared frame; R/Escape/close/error during entry, animation, and exit. |
| Full freeze | Exact state preservation, freeze while already dancing, no unpause on reconnect, missing-source gate, one action per edge, no accumulated catch-up. |
| Audio | Music cursor continues in animated pause; S starts disabled; one pose dispatch per publication; inherited pending effects; mute/F3; no new reserve or device; render-only calls emit no sound. |
| Selection | Every request combination, priority and consumption point, all 256 tick values, both blocked modes and border states, next-dispatch initialization, no replacement on completion tick, exact supplied-random draw counts. |
| Basic initialization | All 32 choices, every ordinary crawler cursor, weighted bird banks, fish shared-bit selection, retained fish timing, all stored site/color values. |
| Handler lifetimes | All event types, four master phases for periscopes, all visitor paths, bird endpoints, fish restart/completion gaps, spider water-phase direction changes, leaf thresholds/ring wrap. |
| Water and foam | Odd/even master starts, master discontinuities, drift wrap, all eight relocation formulas, initial offsets including 32, old-write-before-new-position, no RNG calls, overlap composition. |
| Scene lifecycle | Preserve one session across rounds/bonuses/turns; active event survives a new selection gate; pending requests survive; border counter zero; title event cancellation; explicit R reset; capture isolation. |
| Rendering | 320×200 indexed reference, six copies and shadows at both facings, all slot/belt colors, retained thread and partial leaves, no resurrection after backdrop clear, raster versus Metal readback. |
| Device integration | NES30 Start, A/B release/exit, keyboard fallback, white controller/red keyboard ownership, assigned versus unassigned controllers, unplug/reconnect/focus while dancing, attract takeover. |
| Timing and persistence | One scenery call per eligible service, zero on full freeze, no double service on handoffs, repeated paints leave traces unchanged, ten idle cycles leave score-file bytes unchanged. |

Run focused new tests first, then the affected existing title, fight, campaign, bonus, high-score, input, attract, and audio suites. Expand fixture coverage when a failure or changed semantic boundary requires it. Do not regenerate expected outputs just to match changed code. Existing deterministic campaign replays should remain unchanged except for deliberately corrected master-phase behavior or the new pause actions; explain each changed expected trace.

Use `/Users/soegaard/Dropbox/GitHub/racket/racket/bin/racket` and the matching `raco`. Follow [run-macos.sh](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh) for collections: a temporary collection directory contains `skia` pointing to the sibling `skia-for-racket` checkout and `racket-audio` pointing to its sibling checkout. Prepend that directory to `PLTCOLLECTS`, preserving its trailing empty entry when no previous value exists so standard collections remain available. Do not use an unrelated system Racket.

The following are target checks after the new files exist:

~~~sh
python3 extract-retail-fight.py --check
python3 extract-retail-scenery.py --check
python3 tools/test-retail-pause-scenery.py
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco test fight/tests/pause-tests.rkt game/tests/pause-control-tests.rkt scenery/tests
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/racket tools/pause-scenery-smoke.rkt --headless
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/racket tools/attract-smoke.rkt --cycles 10
IKPLUS_TEST_METAL=1 /Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco test fight/tests/presentation-tests.rkt scenery/tests/presentation-tests.rkt
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/racket tools/pause-scenery-smoke.rkt --native metal --fullscreen --sound
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/racket tools/pause-scenery-smoke.rkt --native raster
~~~

Preserve the existing fight extractor's `--check` behavior and give the scenery extractor the same non-mutating check mode. Extraction and fixture generation are separate commands. Native checks may need desktop permission, but the normal model suite must not require a window, SDL device, or sound device.

For manual acceptance, launch a fullscreen human fight with sound, pause during movement and immediately after a hit, inspect all six fighters, enable/disable pause effects, change speed, and resume. Repeat with keyboard plus NES30 and with a controller unplug while dancing. Check a demo takeover and a full fight/ball/fight/bomb progression. Confirm scenery selection is blocked in bonuses while water continues. Use a scripted active-event boundary to inspect continuation into a bonus; waiting randomly is not a reliable test. Inspect initials with a temporary qualifying score and confirm the real saved table is untouched.

Compare a controlled original-game or emulator recording for choreography and event timing when available, recording speed, roster, initial state, and random inputs. Report deterministic source-fixture agreement separately from an actual captured-game comparison. The port still uses atomic frames and replacement randomness.

## 15 Delivery sequence

| Step | Deliverable | Completion gate |
| ---: | --- | --- |
| 1 | Source fixtures, pause bank extension, scenery bank | Independent expectations and deterministic extraction pass. |
| 2 | Pure pause choreography and full-freeze control model | Entry, both stagger branches, scripted loop, cooldown, exit, recovery, and cancellation pass without GUI changes. |
| 3 | Shared scenery dispatcher and event adapters | All gates, priorities, random-call counts, initialization and termination traces pass. |
| 4 | Water/foam inputs, immutable scenery view, lifecycle helpers | Correct service order, mask/phase boundary, retained fields, title clearing, and capture isolation pass. |
| 5 | Fight publication integration and six-copy renderer | No combat during pause; correct resume state; raster and Metal show identical logical output. |
| 6 | GUI, controller, audio, campaign and attract integration | Existing controls, ownership, safety recovery, five-second logs, and automatic transitions work through the actual window. |
| 7 | Regression suite, native smoke, documentation | Bounded replays and manual cases pass; remaining capture limits and intentional desktop choices are recorded. |

Update [README.md](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/README.md) and [CONTROLLERS.md](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/CONTROLLERS.md) with the new pause behavior, S binding, original idle-reset behavior on resume, full-freeze recovery behavior, and scenery/capture distinction. Keep historical stage notes but clearly supersede their current scheduler and foam limitations.

The work is complete when the animated pause runs responsively with uninterrupted music, resumes with the specified Amiga behavior, and coexists with safe controller recovery; normal gameplay uses one source-driven scenery schedule with correct mode/border gates and clocks; existing bonuses, Top 50, multiplayer ownership, idle loop, exports, and restart audio remain functional. Report actual test results and visual observations. Do not commit unrelated files or claim implementation completion from model-only checks.
