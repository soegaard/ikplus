# IK+ ball bonus progression implementation plan

Connect the existing ball-and-shield game to the fighting session. A qualifying player completes two fights, plays a ball bonus, and returns to fighting with the bonus points added to the same cumulative score. Keep standalone bonus practice available from the title.

Baseline: `6c3c7f3` (`Add playable three-fighter mode to IK+`), inspected on 14 November 2026, with the R66 Amiga reconstruction. This plan supersedes the fight-only routing policy in section 15 of the [fight implementation plan](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/FIGHT-IMPLEMENTATION-PLAN.md).

**Chosen policy:** the user selected a ball bonus at every scheduled bonus boundary. The Amiga alternates balls and bombs; this release substitutes balls for the bomb slots. Preserve the original scheduler's nominal destination separately from the scene actually played. Advance ball difficulty after every completed ball bonus, including substituted bomb slots.

## 1. Scope and player behavior

Implement automatic fight-to-bonus and bonus-to-fight transitions, participant order, persistent scoring, eight ball-difficulty settings, introductory and success presentations, and reliable restart/exit behavior. Reuse the existing collision, shield, reaction, audio, and rendering systems.

The public entry remains one human controlling white. Support red-only and two-human sessions in the model and tests, since the fighting engine already supports those configurations. A second player's keyboard bindings, bomb gameplay, high-score entry, automatic title demonstrations, and a rewrite of ball physics are outside this change.

| Situation | Required behavior |
| --- | --- |
| Enter, Space, or click on the title; `--fight` | Start a new fighting campaign at round 1, with zero scores and ball difficulty 0. |
| Qualify after fight round 1 | Start fight round 2. |
| Qualify after fight round 2 | Start the ball bonus at cycle/round number 3. |
| Complete that bonus, successfully or after being hit | Start fight round 4. Preserve cumulative scores and surviving human flags. |
| Qualify after fight round 5 | Play another ball bonus at round 6, replacing the nominal bomb bonus. |
| Two humans remain | Red, slot 1, takes a turn first; white, slot 0, follows. Both use the same bonus difficulty. |
| A human has been eliminated or removed for inactivity | Skip that human's bonus turn. Do not revive them. |
| Hit during the bonus | Stop spawning, play the existing reaction, drain the counted balls, then advance automatically. A bonus hit does not eliminate the human from the campaign. |
| B on the title; `--skip-title`; existing capture flags | Preserve standalone practice/capture behavior. These sessions do not update campaign totals or return to fighting. |
| R anywhere in a campaign, including its bonus | Restart the entire campaign: round 1, original seed, current selected fight speed, zero scores, ball difficulty 0. |
| R in standalone practice | Preserve the current practice restart and audio reserve around explicit garbage collection. |
| Escape in a campaign or practice | Return to the title and discard the active session. |
| P | Pause/resume the active campaign phase, including introductions and result holds. |
| Space during a campaign bonus | Ignore Fire. Do not treat a newly pressed Space as pause; use P consistently throughout the campaign. Preserve Space-to-pause in standalone practice. |
| N while paused | Advance one logical 50 Hz service, including any phase transition due on that service. |

Keep the existing arrow-key shield controls. Do not add E/D/C or K/L. Keep fullscreen/windowed behavior, default sound gain, music, and optional diagnostics intact.

## 2. Where the implementation stands

| Existing component | Current behavior | Required change |
| --- | --- | --- |
| [fight/round.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/round.rkt) | `advance-round!` selects `ball` or `bomb`, then initializes another normal fight anyway. | Stop before normal fighter initialization at a bonus boundary. Separate cycle advancement from ordinary-fight setup. |
| [fight/session.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/session.rkt) | `fight-bonus-pending` exposes a snapshot; the continuation path ignores it. | Emit a typed transition once, suspend fighting, accept bonus awards, and resume without `fight-reset!`. |
| [physics/ikplus-bonus-session.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-bonus-session.rkt) | One independent white-player turn; `bonus-step!` returns an audio intent. | Add explicit turn configuration, presentation-only service, and drainable score events without breaking the existing step return value. |
| [physics/ikplus-ball-core.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-ball-core.rkt) | The ordinary standalone path randomly selects the difficulty-table index on each spawn. A supplied retail-entropy object instead provides its `$8E8` byte. | Add an explicit, validated campaign difficulty and persistent spawn-distance input. |
| [physics/ikplus-bonus-score.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-bonus-score.rkt) | Tracks decimal points for one turn. | Keep this useful turn summary; additionally report individual awards for the campaign ledger. |
| [fight/score.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/score.rkt) | Owns packed-BCD cumulative scores, round scores, and belt calculations. | Reuse its arithmetic for bonus awards; never replace totals with the standalone turn total. |
| [main.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt) | `enter-bonus!` and `enter-fight!` enter from the title; the latter resets the fight. `reset-bonus-session!` also resets scenery. | Add separate campaign transition paths, keep practice routing, and split turn initialization from scene/scenery resets. |
| [fight/composite.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/composite.rkt), [fight/hud.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/hud.rkt) | Already contain the three fighter palette mappings, cumulative-score HUD, and scene-message rendering. | Reuse small shared helpers for participant color, belts, HUD, and the two bonus messages. |

Work in `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game`. The unrelated `.gitignore` modification and untracked `amiga/` tree must be preserved. Do not replace the game with an older ZIP or stage the Amiga research tree as part of implementation.

## 3. Original behavior to preserve

Use the annotated [Amiga source](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm) together with these references. Addresses below are original runtime addresses, not line numbers in the Racket files.

| Contract | Source and evidence |
| --- | --- |
| Clear round-local scores/points, advance the BCD cycle number, configure AI, and select a bonus when the counter becomes exactly 3 | `$623C..$63AC`; [game-modes-and-round-flow.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/game-modes-and-round-flow.md). |
| Alternate nominal ball/bomb destinations and increment fight difficulty, capped at 5, on bonus selection | `$6342..$6392`; the same flow guide and [progression-investigation.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/progression-investigation.md). |
| Visit admitted human slots 1 then 0 | `EnterBonusRound` / `TryBallBonusPlayer`, `$B706`, `$B74A`; [ball-and-shield-bonus.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/ball-and-shield-bonus.md). |
| Reset each admitted turn's speed to `$0080`, gravity to 12, shield state to 3, and count/hit state to zero; retain spawn distance | `$B766..$B7EE`; [ball-bonus-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/ball-bonus-contracts.md) and its JSON. |
| Award 100 points per accepted shield contact; after successful completion award 5,000 | `$BB2E..$BB3E`, `$B80E..$B846`; [ball-completion-investigation.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/ball-completion-investigation.md). |
| Success needs no body hit, completion latched, and zero counted balls; it does not require 64 deflections | `$B7F4..$B80C`; completion investigation and [ball-completion-runtime.json](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/ball-completion-runtime.json). |
| After a hit, drain ball slots 0–3; the loose shield in slot 4 does not keep the turn alive | `$B84C..$B8AA`; ball contracts. |
| Advance ball difficulty modulo 8 once after the entire bonus, then advance the round cycle once | Dispatcher `$0BA4..$0BB4`; ball contracts. |
| Bonus effects, delayed cries, and floor suppression | [ball-shield-sound-design.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/ball-shield-sound-design.md); preserve the port's existing same-tick shield playback. |

The current port uses deterministic replacement random generators and a simplified bonus foreground schedule. This task preserves those boundaries. It does not reproduce the retail RAM-driven random stream, incidental RAM aliases, or every selective-reset detail. In particular, retained X fractions when a projectile slot is reused remain a separate physics-parity task. Do not claim full emulator replay equivalence for the campaign.

## 4. Scheduling and difficulty

The cycle number includes bonuses. Initial session setup counts as the first cycle advance. With a qualifying human throughout, the required trace is:

| Cycle number, decimal | Counter after selection | Nominal destination | Played scene | Fight difficulty after selection | Ball difficulty used |
| ---: | ---: | --- | --- | ---: | ---: |
| 1 | 1 | Fight | Fight | 0 | — |
| 2 | 2 | Fight | Fight | 0 | — |
| 3 | 0 | Ball | Ball bonus | 1 | 0 |
| 4 | 1 | Fight | Fight | 1 | — |
| 5 | 2 | Fight | Fight | 1 | — |
| 6 | 0 | Bomb | Ball bonus | 2 | 1 |
| 7 | 1 | Fight | Fight | 2 | — |
| 8 | 2 | Fight | Fight | 2 | — |
| 9 | 0 | Ball | Ball bonus | 3 | 2 |

Continue the existing BCD round-number cap at `$99`; bonus scheduling must keep working when that displayed number stops increasing. Use a separate transition serial for identity, not the displayed round number.

Keep three distinct values: fight difficulty 0–5, ball difficulty 0–7, and the user-selected fight speed 0–4. Changing fight speed must not change the 50 Hz bonus physics or its difficulty table. Preserve the source ordering in which AI configuration runs before the bonus-selection difficulty increment.

The policy mapping is explicit: nominal `ball` → played `ball`; nominal `bomb` → played `ball`. Keep toggling the original next-bonus flag. Increment the ball index only after all eligible turns and the final exit hold complete, including after failed turns. Both participants see the same index. R resets it to zero; Escape abandons the session.

## 5. Ownership and module boundaries

Add a small headless coordinator under `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/campaign/`:

| Proposed module | Responsibility |
| --- | --- |
| `campaign/session.rkt` | Own the existing fight instance, route its typed handoffs, sequence bonus turns/holds, apply awards, and resume fighting. No GUI or Skia dependency. |
| `campaign/state.rkt` | Transparent immutable handoff/result/event/view records and the coordinator's state. Keep this small; it may be folded into `session.rkt` if clearer. |
| `campaign/presentation.rkt` | Turn a campaign snapshot into the bonus HUD, participant-colored body art, and message overlay using existing assets/helpers. No simulation updates from rendering. |
| `campaign/tests/` | Progression, award, lifecycle, replay, and presentation fixtures. |

The fight instance remains the sole authority for human flags, all three cumulative BCD scores, fight difficulty, round number, bonus counter, and next nominal bonus kind. The coordinator owns ball difficulty, active turn order, holds, transition identity, and the independent bonus random/spawn-distance carry. A bonus session owns only that turn's objects, shield/reaction state, local score summary, and pending score events.

Do not restore mutable campaign state from the old handoff snapshot after a turn. The snapshot is useful for validation and diagnostics; the live fight totals already contain awards applied during the bonus.

Use these contracts, adapting names consistently if required:

- `make-campaign-session`: receive the loaded fight bank and collision masks, seed, human flags, fight speed, and sound setting. Start the first fight through the existing model.
- `campaign-step!`: accept both raw controller codes and perform exactly one logical service of the active fight, bonus, or hold. Return an optional effect intent, transition metadata, and small trace events. Never run a whole bonus inside this call.
- `campaign-reset!`: reset the whole campaign while preserving current user settings and prepared assets.
- `campaign-view` / `campaign-diagnostics`: immutable display data and bounded diagnostics; no RNG draws or mutation.
- `fight-accept-bonus-award!`: validate the outstanding handoff and participant, then apply one BCD award through fight scoring.
- `fight-resume-after-bonus!`: consume the outstanding handoff exactly once and advance to the next ordinary fight.

Extend the existing `fight-bonus-handoff` with a unique transition token and preserve its nominal kind, eligible slots, score snapshot, round, difficulty, counter, and sound metadata. A generation plus monotonically increasing transition serial is sufficient. Restart changes generation, invalidating old callbacks/results. Do not use a capped round number as the token.

Each bonus run records the token, nominal/played kinds, fixed difficulty, participants in order, active participant, turn serial, last applied award sequence, and completed turn summaries. Each immutable turn summary records participant, hit/success outcome, spawned count, deflections, decimal points earned, and whether the completion award occurred. It is an accounting record, not another score award.

## 6. Refactor fight continuation before adding UI routing

Refactor `advance-round!` into shared cycle selection plus ordinary-fight initialization. Preserve the original clearing order and the current no-human behavior.

1. Clear all round scores, round points, remembered requests, pending awards, and relevant contact/message state on every cycle advance, including one that selects a bonus. Preserve cumulative totals for active human sessions.
2. Reset the fight clock, advance the BCD number, configure AI, increment the bonus counter, and choose the nominal destination.
3. On `fight`, initialize positions, facings, move `$1C`, publication state, markers, and first-attack state as today.
4. On `ball` or `bomb`, enter an explicit `await-bonus` phase and emit the handoff. Do not initialize bow animations or draw random starting positions for a fight that will not happen.
5. Make `prepare-foreground!` and subsequent service calls respect `await-bonus`. No AI, contacts, fight countdown, result repetition, or extra handoff emission may run while suspended.

The continuation still occurs only after the existing recovery, result announcement, time awards, and `apply-retention!` path. Construct the participant list from the surviving flags at that point, filtered in order `(1 0)`. Never use standings as turn order or infer eligibility from score.

On bonus completion, validate the token, mark it consumed, and call the cycle advancement once. This changes bonus round 3 to fight round 4; it must not replay round 3, jump to round 5, or invoke retention a second time. Initialize the next fight, clear stale prepared/result frames and award latches, refresh belts, and expose a valid next-fight picture before the GUI switches scenes.

`prepare-fight-model!` currently calls `fight-reset!` on an existing instance. Restrict that path to creating/restarting a campaign. Automatic bonus return must use the new resume API. The same fight object and random-generator state survive the bonus.

## 7. Parameterize the existing bonus without breaking practice

Add optional constructor inputs to `make-world` and `make-bonus-session` for explicit difficulty and initial spawn distance. Continue accepting a deterministic seed/state, and allow a runner-owned sound state to be reused between turns of one bonus.

For compatibility, omitted difficulty keeps the existing standalone behavior. Campaign callers must always supply an integer 0–7. If retail entropy is supplied, explicit difficulty takes precedence; otherwise preserve the existing `$8E8` interpretation. Validate inputs and document this precedence.

For explicit difficulty, use that one index for both the alternating-ball slot threshold and speed fraction cap. Do not consume a random byte to select the index. Keep side/height and artwork selection independent. Preserve all existing contact, bounce, retirement, gravity, and sound rules.

| Ball difficulty | Alternating-ball threshold, physical slot ≥ value | Speed fraction cap | Reachable capped raw speed from the initialized ramp |
| ---: | ---: | --- | --- |
| 0 | 4, so none | `$40` | `$0140` |
| 1 | 3 | `$60` | `$0160` |
| 2 | 3 | `$80` | `$0180` |
| 3 | 4, so none | `$A0` | `$01A0` |
| 4 | 2 | `$C0` | `$01C0` |
| 5 | 1 | `$E0` | `$01E0` |
| 6 | 0, so every slot | `$E0` | `$01E0` |
| 7 | 1 | `$00` | `$0100` |

Retain the original bytewise speed gate, not a generic saturating-add replacement. Each turn starts at raw speed `$0080` and gravity 12. New balls inherit the current values; then speed increases by 8 when permitted, and gravity increases toward 56. Different artwork is not a separate horizontal-speed tier.

Campaign random policy: initialize an independent bonus LCG state from `(fight-seed XOR #x42414C4C) AND #xffffffff`. This is a reproducible desktop choice, not a retail RNG claim. Carry the resulting `world-rng` into the next participant and later bonuses; do not replay the same seed for every turn. Rendering, diagnostics, audio output state, and fight/scenery draws must not alter this stream. Message decorations use a separate generator derived with `#x4D534747`.

Carry the raw spawn-distance accumulator between turns and later bonuses, starting at zero for a new campaign. A source turn reset does not clear it. If it is already at the spawn threshold, the next turn may spawn on its first playing service after the intro. Continue using the existing per-turn clocks; do not claim the original shared master-tick/RAM entropy sequence. Reset object slots, speed, gravity, shield state, contacts, reaction, histories, and local score for each turn.

Avoid unrelated corrections to the default practice stream. Its existing seeded regression should still match `make-world` when no new options are supplied.

## 8. Award bonus points exactly once

Keep `bonus-score` as the decimal turn summary. Add immutable events such as `(bonus-award sequence kind hundreds-bcd)` and `bonus-take-awards!`, which drains the pending events. Keep `bonus-step!` returning its audio intent so existing audio and practice callers remain compatible. The coordinator supplies the active participant and turn token; the physics code must not choose a campaign fighter.

Emit one event for each accepted shield contact, in the existing descending physical-slot scan order, with `kind = deflection` and BCD hundreds `$01`. Emit one `completion` event with BCD hundreds `$50` at the existing successful-completion gate. Multiple contacts in one tick can produce several score events even though the effects voice ultimately plays only one sound.

The coordinator drains and applies all score events on the same logical service, including the service that finishes a turn. It tracks the last applied sequence for that turn. Duplicate delivery is a no-op, and late events from an obsolete restart generation are discarded. A mismatched current-generation token, participant, or out-of-order gap is a diagnostic error. Paints and result summaries cannot award points.

The fight scoring adapter sets pending score, clears the duplicate-award latch for this accepted event, and calls the existing `award-score!` for the selected fighter. Clear shared pending fields afterward. Do not call `award-points!`: shield hits earn score, not fighting pips. Preserve the low BCD byte of the total and the existing four-digit hundreds-prefix wrap behavior. Update the live HUD and belt palette after each award.

Keep accepting legitimate shield awards while the failed turn drains, if the existing collision model produces them. The first body hit removes only the eligibility for the 5,000-point completion award. It does not erase earlier deflections or freeze the ledger prematurely.

Do not add the accumulated decimal turn total again on turn completion. The result should reconcile to `100 × deflections + (5000 if survival-awarded else 0)`. A perfect 64-deflection turn earns 11,400 points. Success with fewer deflections still earns the 5,000 completion award when the actual completion gate is satisfied.

Independent fixture from R25: before the completion call, totals `(0, #x006400, #x004700)` and slot-1 round-score hundreds `$0064`; afterward totals `(0, #x011400, #x004700)` and round-score hundreds `$0114`. Keep this literal expected result in tests. The next cycle clears the bonus round score and pips while preserving cumulative totals.

## 9. Bonus turn and presentation state machine

Keep the existing low-level turn phases (`playing`, `recovering`, `draining`, `finished`). Add outer campaign phases for introductions and transitions. All durations below count logical 50 Hz services, not paint callbacks or sleeps.

| Outer phase | Work and exit condition |
| --- | --- |
| `bonus-intro` | Initialize one eligible turn, blink its player marker, show retail message `$16`, and hold for 100 services, 2 seconds. Shield preview/input and audio service may run; contacts, object motion, spawning, and scoring are disabled. |
| `bonus-play` | Run the existing `bonus-step!`, drain awards, and inspect `bonus-finished?`. A hit starts the existing recovery/drain path, not an immediate scene change. |
| `bonus-success` | The terminal service has already applied the one completion award. Show message `$15` with `MessageNumberBcd = $50` for 100 services. Do not award on entering or painting this phase. |
| `bonus-success-clear` | Remove the success message and hold for 50 services, 1 second. Then select the next participant. |
| Next participant | After failure, advance as soon as the counted balls have drained. After success, advance after its two holds. Reset turn-local state and start that participant's 100-service intro. |
| `bonus-exit` | After the final participant, retain the final presentation for 40 services, 0.8 seconds. Clear bonus objects/contacts/overlays for one cleanup service, then increment ball difficulty and resume the fight cycle once. |

The 100/100/50/40/1 constants come from `$B7D0`, `$B822`, `$B83A`, `$B8C4`, and `$B8EE`. The port redraws complete frames; do not emulate the Amiga's two buffer-clearing calls as extra duplicate gameplay ticks. These are logical holds based on source constants, not a claim of instruction-exact foreground publication timing.

Add a presentation-only bonus service that shares audio promotion/delay handling and shield preview code with the normal service, without calling object stepping, spawning, collision handling, or award generation. Use it during introductions and post-turn holds. During post-hit terminal holds, retain the final reaction pose; do not require the loose shield or reaction animation to finish before advancing.

Continue the effects model through holds so a pending body-hit request or delayed cry can finish. Reuse its sound state across the red/white turn boundary. Music continues independently. No extra failure confirmation button or indefinite `BONUS OVER - R` state belongs in campaign play.

Count each newly entered hold starting on the following service; test the exact boundary. Perform at most one timed phase transition per service. If an empty eligible-player list is encountered, produce a bounded diagnostic/skip result and resume safely; normal elimination paths should never dispatch a human bonus with nobody eligible.

## 10. GUI, rendering, and input integration

Introduce explicit session context, such as `campaign` versus `practice`, in addition to visible scene `title` / `fight` / `bonus`. The visible bonus scene alone is insufficient for deciding R, Space, terminal text, scoring, or return behavior.

Route title play and `--fight` through a campaign instance. Keep B, `--skip-title`, ambient showcases, and captures on the existing practice path. Split `reset-bonus-session!` so a campaign turn can replace turn-local model/history state without resetting scenery or the whole campaign. Install each new turn through one helper that updates the `session`, `simulation`, and `progress` aliases together, or replace those aliases with accessors to the active session. Diagnostics, painting, and input must never retain a previous participant's objects.

On automatic fight-to-bonus entry:

1. Consume the typed handoff once and choose the actual ball route.
2. Clear effects from the fight and stale fight preparation/contact state.
3. Install the campaign turn and its intro view.
4. Consume held arrows and Space until key release, reset the timer accumulator, and request a frame.

On bonus-to-fight return, finish all pending score events before calling the guarded resume API. Clear the bonus masks/history/selection, install the prepared next-fight view, clear held controls, reset the accumulator, and request a frame. Do not call the title-only entry helpers.

Also consume held arrows and Space between human turns, even though the visible scene remains `bonus`. This prevents the outgoing participant's held direction from selecting the incoming participant's shield pose. Respect application focus-loss input clearing.

Use the active participant's slot to color the bonus fighter. The existing bonus PNG set is white-only; it cannot represent a red turn just by changing a label. Reuse the indexed pose data and slot mappings already in the fight bank, including the current belt colors and scanline palette. Cache the resulting body images/overlays by pose, facing, participant, and belt state. Recoloring must not change collision-mask opacity or placement. Reuse the current shield/ball art and existing bonus shadow behavior.

Use the cumulative three-slot HUD during campaign bonuses, with cleared fight pips, the campaign round number, and an active participant marker. Show `BONUS` in the time-status area and blank the numeric countdown during the bonus; this is an explicit desktop presentation choice. Keep the practice HUD and its local score display unchanged. Do not show the old campaign-inappropriate `BONUS OVER - R` prompt.

The packaged fight bank already includes message records 21 (`$15`) and 22 (`$16`), scene font, pointer/speaker art, and all relevant fighter poses. Reuse the message renderer; extract only the small speaker/layout helpers that need explicit bodies and a presentation RNG instead of a mutable fight state. Do not fabricate a temporary fight session merely to draw a message, or mutate the suspended fighter poses to place the bonus defender.

Keep nearest-neighbor scaling at 320×200 through the existing CPU and GPU paths. Repeated rendering must not change phase, countdown, score, participant, random state, or sound requests. Preload/cache needed assets before automatic transitions; a transition should not decode PNGs or create an audio worker. Reuse the existing GPU-context ownership/close rules for cached images. Campaign bonuses inherit the campaign's optional FPS preference, initially off, rather than the practice scene's current default.

Preserve scenery continuity across automatic fight/bonus transitions and between participant turns. Service scenery exactly once per logical campaign tick, including holds: the fight service already accepts a scenery callback, so do not also step it in an outer wrapper on that same tick. New-campaign restart and title entry retain their existing scenery reset policy. Keep the existing scenery scheduler behavior; original suppression of new ambient events in bonuses is a separate fidelity change.

Gate practice-only actions in both key and button handlers: next-spawn fast-forward, injected deflection, collision disable, and fighter-hit disable must not alter a scored campaign. Pause and single-step remain available; overlays and scenery visibility can remain observational controls. Restore normal collisions when starting a campaign even if practice had them disabled.

## 11. Audio, pacing, errors, and diagnostics

Keep racket-audio, its existing worker/place design, four independent music voices, and the fifth effects voice. Preserve same-tick shield audio and the current late-effect/catch-up policy. Score events must all be processed even when old audio intents are coalesced or muted.

Automatic scene transitions use the ordinary `effects-reset!` path to retire obsolete effects, without restarting music. Do not reset effects between participants; their shared bonus sound service continues through the intro. Restart or Escape invalidates pending turn events and sound requests through the new session generation.

Do not run `collect-garbage` at automatic transitions. Keep prepared banks/renderers alive across the campaign. The explicit practice restart still uses its established prefill before a full GC. Campaign R should retain the existing lightweight fight restart behavior; if implementation introduces an explicit full GC there, it must use the existing audio reserve and resume gate.

Keep the timer's bounded catch-up behavior. Break a catch-up batch on campaign transition identity changes as well as visible scene changes: red-to-white is still `bonus`, and a restart can still be `fight`. Do not spend the old phase's remaining catch-up budget advancing a new participant or freshly restarted campaign. Reset wall-clock accumulation once at the boundary. A normal bonus subphase hold can continue within a batch when the participant/session identity is unchanged.

Reuse the existing five-second R-triggered GUI/audio recording. Include campaign generation, logical tick, nominal/played destination, round, ball difficulty, active participant, phase, award sequence, and totals in compact transition/award events. Do not print every tick or add expensive per-frame label formatting. Automatic transitions must not silently end a recording; inspect `finish-scene-change!`, which currently clears restart-trace flags.

On a model or renderer error, use the existing error display/logging path with R, Escape, and Close still responsive. Do not silently drop a failed handoff and continue fighting with lost scores. Audio device failure remains nonfatal to gameplay.

## 12. Verification fixtures and acceptance tests

Run the current affected suites as a baseline. Add independent expected results from the source/constants above; do not generate expected progression or scores by invoking the same new helper under test.

### A. Round selection and return

- Assert the exact rounds 1–9 trace in section 4, including nominal bomb → actual ball at round 6.
- A bonus selection performs no ordinary-fight position draws or bow initialization. Compare random consumption around the boundary.
- Recovery, time awards, inactivity decisions, and retention complete before the handoff. Eliminated humans are skipped; no-human/demo and match-over paths remain unchanged.
- Repeated `fight-service-step!` calls while awaiting the bonus do not advance gameplay or emit another handoff.
- Returning consumes the token once, retains totals/human flags/fight speed, clears round-local state, restores the 30-second fight clock, and advances exactly once.
- Repeat across the BCD round-number cap `$99`; transition identities remain unique and bonuses still occur.

### B. Participants and lifecycle

- Human configurations `(1 0 0)`, `(0 1 0)`, `(1 1 0)` yield turns `(0)`, `(1)`, `(1 0)`; slot 2 never participates.
- Cover white-only success/failure and two-human success/failure permutations. Both turns have the same difficulty and separately reset ramps.
- A hit does not remove human eligibility. Draining continues after the hit, and finalization does not wait for the loose shield.
- Intro, success, clear, exit, and cleanup holds have exact lengths. A zero-distance first turn has no spawn during the intro; its first spawn is on playing service 89 at speed `$0080`.
- Inherited spawn distance at or above 44 permits a spawn on the next turn's first playing service. Pending audio can advance during holds without spawning or scoring.
- Restart and Escape from every outer phase invalidate old handoffs and awards. R from a campaign bonus returns to fight round 1; practice R stays in practice.

### C. Score and belt integrity

- One accepted deflection adds 100 to exactly one participant, with no fighting pip. Multiple accepted contacts in one tick all count.
- Repeated contact for the same ball, repeated draining of events, repeated paints, and repeated completion requests cannot duplicate awards.
- Reproduce the independent R25 `6400 → 11400` fixture exactly, including round-score hundreds and unchanged other slots.
- Success with fewer than 64 deflections still awards 5,000 when the actual gate is met. A hit with 64 spawns awards no completion points.
- Preserve awards earned before a hit and any valid deflections during drainage. Reconcile the turn summary without adding it again.
- Test BCD carries, `$999900 + 100 → $000000`, preservation of the low two digits, and crossing at least one belt threshold. Returning to fighting displays the new score and belt.

### D. Difficulty and deterministic input

- Test all eight literal threshold/cap rows, and `7 → 0` after a whole bonus. Two players do not advance the index twice.
- At difficulty 0, the first capped speed applies to ball 25 and the first capped gravity to ball 45, matching the R25 analysis.
- A different sprite kind does not replace the spawn-order speed ramp. A fixed difficulty does not draw a random gate index.
- Persist the bonus LCG and spawn distance between turns/bonuses; R restores the initial deterministic campaign state.
- The omitted-options practice path retains its existing seeded world/session equivalence test.

### E. Rendering and controls

- Independent logical-frame fixtures cover white and red intros, both facings, a belt change, success message `$15`, failed-turn drainage, and the resumed fight.
- Verify palette indices and body alpha against the existing fight bank, rather than blessing images generated solely by the new campaign renderer.
- Render the same immutable snapshot through raster and Metal and compare the logical image. Inspect fullscreen and windowed composition, HUD clipping, and absence of leftover balls/messages in the next fight.
- Arrows/Space held through entry, participant change, and return remain consumed until release. Campaign Space never pauses the bonus; practice Space still does.
- Practice collision toggles and debug buttons cannot contaminate a later campaign. Capture exports remain on their practice route.

### F. Timing, audio, and complete-session regression

- Compare single-tick stepping with permitted catch-up batches and several paint schedules. All model state, awards, and RNG states agree for the same logical inputs.
- Test a catch-up batch that crosses fight → bonus, participant → participant, and bonus → fight. No stale effect or old-budget step reaches the new session/turn.
- Confirm same-tick shield audio, delayed cries through holds, music continuity, mute/unmute, pause/resume, and no new forced GC at an automatic transition.
- Record one normal controller-only replay that qualifies through the first two fights, enters the bonus, and returns to fighting. Keep its literal input schedule and seed. Fixtures that inject scores or prepare a boundary are useful unit tests, but are not this end-to-end replay.
- Run a bounded deterministic campaign soak through at least two bonus boundaries and a separate model exercise across all eight ball difficulties, failing with a useful phase trace on a step-budget overrun. Do not use unbounded GUI loops.
- Manually check automatic return after an ordinary failed bonus, a success-path fixture, R during intro/drain/exit, and Close with audio active. A window merely opening is not evidence that these transitions work.

Use the matching local Racket installation and collection links as in [run-macos.sh](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh). The system `raco` may target another installation. Set `PLTCOLLECTS` to a temporary directory containing `skia` and `racket-audio` links, with a trailing colon to retain standard collections.

After the new test files exist, from `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game`:

```sh
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco test \
  campaign/tests/*.rkt fight/tests/*.rkt physics/*-tests.rkt \
  title/title-tests.rkt audio/*-tests.rkt

IKPLUS_TEST_METAL=1 /Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco test \
  fight/tests/presentation-tests.rkt campaign/tests/presentation-tests.rkt

./run-macos.sh --fight --renderer raster
./run-macos.sh --fight --renderer gpu --backend metal --fullscreen
./run-macos.sh --fight --gui-events campaign-events.csv --audio-trace campaign-audio.csv
./run-macos.sh --skip-title --renderer gpu --backend metal
./run-macos.sh --renderer gpu --backend metal --fullscreen
```

These are implementation-time validation commands, not checks claimed to have run for this plan. Use fresh compatible compiled artifacts if another Racket version left stale `.zo` files; do not change source just to mask a cache mismatch. Run the existing asset validators if shared extraction/bank code changes.

## 13. Ordered implementation milestones

1. **Baseline and transition contract.** Record the working tree and current test results. Add scheduler/return fixtures and separate cycle selection from normal fighter setup. Emit a stable, once-only bonus handoff and suspend correctly.
2. **Bonus inputs and score events.** Add explicit difficulty, persistent spawn distance/RNG carry, reusable bonus sound state, and drainable individual awards. Preserve standalone defaults and pass the new scoring/difficulty fixtures.
3. **Headless campaign runner.** Implement participant order, introductory/success/exit holds, immediate award transfer, difficulty advancement, reset/abort, and guarded return to the same fight session. Pass the complete headless progression matrix before wiring the GUI.
4. **Campaign presentation.** Add participant-colored body art, cumulative-score HUD, retail intro/success messages, and live belt updates. Verify independent snapshots and raster/Metal agreement without changing practice captures.
5. **Application routing and lifecycle.** Connect title/CLI campaign entry and automatic transitions. Separate practice controls, consume held input, preserve scenery/music, guard catch-up boundaries, and integrate bounded diagnostics/traces.
6. **Playable verification and documentation.** Complete the controller replay, bounded campaign soak, manual/audio checks, and affected regression suites. Update README to describe two fights between ball bonuses, ball substitution for bomb slots, cumulative scoring, and campaign R behavior. Link this plan and record actual test evidence and remaining fidelity limits.

The feature is complete when a qualified player naturally enters the bonus after the second fight, earns points in the existing ball/shield game, automatically returns to fight round 4 with the correct total and eligibility, and later plays a ball bonus at the nominal bomb boundary. Restart, pause, Escape, audio, rendering, and standalone practice must all remain responsive and consistent across that full loop.
