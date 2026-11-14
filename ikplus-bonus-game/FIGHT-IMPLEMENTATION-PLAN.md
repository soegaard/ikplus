# IK+ three-fighter game implementation plan

Add the playable Amiga fighting screen to our Racket/Skia application. The first release should let one human control the white fighter against the red and blue computer fighters, with the original moves, contact rules, scoring, reactions, HUD, shadows, and round results. Start this mode from the existing title and retain direct access to the ball-and-shield bonus.

Baseline on 14 November 2026 is commit `65030a4` (`Match Amiga title screen timing`) and the R66 Amiga reconstruction. The desktop choices below define how the original fighting rules fit the current application.

## 1. Scope and desktop behavior

Work in [ikplus-bonus-game](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game). Keep the reconstructed source and discoveries in [amiga](/Users/soegaard/Dropbox/GitHub/ikplus/amiga). Historical ZIPs and `old-files` are not implementation targets. Recheck the working tree before editing. At planning time, `.gitignore` has an unrelated modification and `amiga/` is untracked. Preserve both.

The required delivery is a normal fighting mode that continues through successive fight rounds while the player qualifies. It includes post-round recovery, announcements, remaining-time awards, and elimination. Automatic alternation between fights, ball bonuses, and bomb bonuses is a later campaign milestone. The existing ball bonus remains independently playable. High-score entry, a second human's keyboard bindings, and automatic title-to-demo cycling are also later work. Implement the model with three slots and support the original zero-, one-, and two-human configurations in fixtures so those additions do not require rewriting combat.

These are proposed behaviors for this port.

| Action or situation | Behavior |
| --- | --- |
| Normal launch | Keep the current animated title and its recently corrected audio/animation timing. |
| Enter, Space, or left click on the title | Start a new one-human fighting session. |
| B on the title | Start the existing ball-and-shield bonus practice mode. |
| Fight controls | Arrow keys supply the eight directions. Space supplies the joystick Fire modifier. Direction plus Fire selects the alternate move. |
| P during a fight | Pause/resume through the existing desktop pause mechanism. Space is reserved for Fire in this scene. |
| R during fight or results | Start a fresh fighting session with the selected seed and speed, reset scores, and begin a new five-second trace when tracing is enabled. |
| Escape during fight, results, or bonus | Return to the title and discard pending effects from the scene being left. |
| Escape on the title | Close the app through its current shutdown path. |
| Player eliminated | Finish the result sequence, show the final score and restart/return controls. Do not silently restart a match or enter unimplemented initials entry. |
| F1 / F / M / F3 / L | Preserve Diagnostics, FPS, master sound, music, and trace controls. |
| F6–F10 in a fight | Select the five original fight speed indices. Default to index 2, NORMAL. |
| `--fight` | Start directly in fighting mode. |
| `--fight-speed 0..4`, `--fight-seed N` | Reproducible fight configuration. Require speed 0–4 and an unsigned 32-bit seed before starting the GUI. |
| `--skip-title` | Preserve its existing meaning of starting the ball bonus directly. |
| Existing capture/ambient flags | Preserve their current bonus/scenery route. Reject a conflicting explicit `--fight` combination. |

Use the title's existing footer outside its 320×200 artwork to explain the two entry choices. Keep all combat content inside the original 320×200 fight raster. Preserve nearest-neighbor scaling and aspect ratio in both windowed and fullscreen presentation. Do not add E/D/C or K/L shield bindings.

Keep audio enabled by default at the current master gain of 0.25, with four independent music voices and a fifth effect voice. Keep Diagnostics and FPS opt-in. Preserve existing bonus captures, shield controls, restart buffering, and sound behavior.

## 2. Source map and evidence limits

Use the prose, associated JSON manifests, and assembly together. The maintained R66 guides supersede narrower historical interpretations. Do not replace an independent expected result with output from the new implementation.

| Responsibility | Primary local references |
| --- | --- |
| Foreground order and mode transitions | [fighting-engine.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighting-engine.md), [game-modes-and-round-flow.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/game-modes-and-round-flow.md) |
| Clocks, publication, timer gates | [frame-timing.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/frame-timing.md) and its JSON |
| Human input and animation interpreter | [fighter-input-and-animation.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-input-and-animation.md), [fighter-control-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-control-contracts.md), [input-sampling.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/input-sampling.md) and their manifests |
| Computer control | [fighter-ai.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-ai.md), [ai-table-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/ai-table-contracts.md), [ai-runtime-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/ai-runtime-contracts.md) and their JSON |
| Contact, reactions, points and score | [fighter-contact-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-contact-contracts.md), [fighter-contact-and-scoring.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-contact-and-scoring.md), [fighter-contact-tables.json](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-contact-tables.json) |
| Sprite decoding and painting | [fighter-pose-atlas.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-pose-atlas.md), [fighter-pose-catalog.json](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-pose-catalog.json), [fighter-painter-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-painter-contracts.md) and its JSON |
| HUD, belts, feedback and shadows | [fight-hud-feedback-and-shadows.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fight-hud-feedback-and-shadows.md), [floor-shadow-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/floor-shadow-contracts.md), [text-painter-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/text-painter-contracts.md) and their JSON |
| Results and next-round state | [round-results.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/round-results.md), [round-outcome-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/round-outcome-contracts.md), [round-result-tables.json](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/round-result-tables.json) |
| Effects and randomness | [music-and-sound.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/music-and-sound.md), [effect-samples.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/effect-samples.md), [effect-runtime-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/effect-runtime-contracts.md), [random-service.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/random-service.md) |
| Observed contact witnesses | [fighting-runtime.json](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighting-runtime.json), [special-contact-runtime.json](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/special-contact-runtime.json), [special-contact-investigation.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/special-contact-investigation.md) |

The source is [source/ikplus.asm](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm). Useful entry points are `StepFightRound` `$1E4A`, `FightRoundContinues` `$6200`, `UpdateAllFighters` `$777E`, `RestoreAndDrawFighters` `$648C`, `WaitAndSwapFightFrame` `$65A6`, `CheckAllFighterContacts` `$7666`, and `ResolveFightRound` `$5D12`.

R66 retains compact manifests. Some original emulator snapshots and screenshots belong to the separate R35 archive and are not bundled. Check that a fixture exists before promising a replay. Static exhaustive cases, supplied-entry contracts, and actual machine witnesses are different evidence classes. The R35 evidence establishes an AI five-plus-two transition to seven stored points and six visible pips. It does not establish a human-at-five recording or saturation from a value above seven. See [current-status.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/current-status.md).

## 3. Module boundaries

Keep the fight model independent of GUI, Skia, the audio device, and wall-clock time. Add these modules under a new `fight/` directory in the game repository. Names are proposed implementation paths relative to that directory.

| Module | Responsibility |
| --- | --- |
| `bank.rkt` | Validate and expose immutable extracted tables and pose metadata. |
| `math.rkt` | Explicit byte/word wrapping, signed interpretation, packed-BCD arithmetic. |
| `state.rkt` | Session, fighter, round, feedback, and presented-frame records. |
| `random.rkt` | Injected random provider and deterministic production generator. |
| `input.rkt` | Five-bit controller normalization and all four retail move maps. |
| `animation.rkt` | Complete move interpreter, holding, reversal, turns and movement bounds. |
| `ai.rkt` | Original target and move selection. |
| `contact.rkt` | Ordered directed contacts and reaction setup. |
| `score.rkt` | Point counts, BCD awards, duplicate-award latch and belt rank. |
| `round.rkt` | Round setup, termination, results, time awards and continuation. |
| `sound.rkt` | Pose selection, immediate/delayed latches, fight pitch selection. |
| `session.rkt` | Deterministic 50 Hz service and foreground/publication state machine. |
| `render.rkt`, `hud.rkt` | CPU/GPU drawing from presentation state without advancing gameplay. |
| `tests/` | Source-derived unit, transition, replay and rendering checks. |

Expose a small session API along these lines.

```racket
(make-fight-session bank #:seed seed #:humans human-flags #:speed speed)
(fight-service-step! session controller-snapshot)
(fight-presented-frame session)
(fight-session-diagnostics session)
(fight-reset! session)
```

The step result should contain typed sound intents, model trace events, and any scene-transition request. A presentation record must not retain mutable fighter objects that preparation of the next frame will change. Keep ordinary source bytes explicit where their signed or wrapping behavior matters. Do not require a general 68000 emulator or a full RAM image for normal play.

The existing [title/fighter-preview.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/title/fighter-preview.rkt) contains useful AI-only animation and geometry work. Its fighter record and interpreter omit human holding, full reaction/contact state, and round control. Implement the complete engine separately first. Share a helper only after source fixtures demonstrate equivalent behavior and existing title captures remain unchanged. The title's preview clock remains independently configured.

## 4. Extract a complete fight data bank

Add `extract-retail-fight.py` in the game root and `tools/test-retail-fight.py`. Generate a checked `assets/fight/` bank with a versioned manifest, original addresses, byte counts, hashes, index domains, and the R66 reference-image fingerprint. Runtime loading must use packaged assets and must not require the research directory, Python, or an assembler.

Reuse [tools/retail_data.py](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/tools/retail_data.py) for addressed data. The [title extractor](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/extract-retail-title.py) already reads pinned opcode bytes for specific alias windows. Extend that approach only for windows justified by fight contracts. Fail on gaps, overlaps, unknown operands, wrong counts, and hash mismatches.

Export the following as source data, with no hand-transcribed approximations.

- Four 32-byte input maps, movement bounds, AI selectors and overlapping lookup windows.
- Forty-two animation boundary bytes for 41 ordinary moves, the 243 used pose/displacement/flag entries, and their distinct padding or alias bytes.
- The 96 pose-pointer slots, original indexed pixels, packet metadata and mirrored geometry.
- All 96 eight-row fighter-shadow masks, with pose metadata preserving the painter's null/empty control-flow distinction.
- Ten attack records, target-pose mapping, all 36 six-lane target shapes, reaction descriptors, point/BCD/award/recovery tables, and contact cursor tables.
- Round setup/outcome tables, message data, HUD graphics, speed badges, hit overlays, floating awards, belt names/colors, and the required small-font artwork.
- The 17-pose sound matrix and the sampled effects described in section 11.

The pose bank has 85 nonempty pictures, three nonzero pointers to empty lists, and eight null pointers. Preserve all 96 identities. The full body raster is 80×96 source pixels. Decode source indices `P0 + 2*P1 + 4*P2`, with index zero transparent. The existing title opacity bank cannot supply the three fighters' colors.

Mirror about the full 80-pixel raster, not a tightly cropped visible bounding box. If atlas cells are cropped for efficiency, retain exact local offsets. Check converted packet offsets against the pose catalog and retain packet overwrite order. A nonzero empty list and a null pointer can differ in whether later painter work such as a shadow executes.

Acceptance for this step is deterministic regeneration, catalog/hash agreement, all slot classifications, and an exported contact sheet showing white/red/blue versions in both facings. Compare source indices and coordinates before judging RGB colors. The research atlas deliberately uses diagnostic RGB colors.

## 5. Implement clocks, initialization and publication

The fight has two principal clocks. The active service runs at 50 Hz. A foreground pass prepares its drawing, then waits before publishing it and resolving contact. Under adjustment zero, the source threshold is strictly exceeded.

| Speed index | Threshold | First permitted service count | Nominal interval at 50 Hz |
| ---: | ---: | ---: | ---: |
| 0 | 1 | 2 | 40 ms |
| 1 | 3 | 4 | 80 ms |
| 2, NORMAL | 4 | 5 | 100 ms |
| 3 | 5 | 6 | 120 ms |
| 4 | 6 | 7 | 140 ms |

These are ideal logical intervals, not measured frame rates. The source table also contains a sixth threshold, and the index is byte-sized speed plus timing adjustment. Keep the desktop adjustment at its established default zero. Read speed again while waiting so a speed change affects a pending pass. Do not interpret adjustment as a proven PAL/NTSC switch.

Model foreground execution explicitly as preparation, waiting, publication/contact, and result phases. Preserve this source order.

1. Test whether the round continues.
2. Translate the latest sampled human controls.
3. Visit fighters 0, 1, 2, running computer control then animation for each slot.
4. Prepare bodies, feedback and shadows for the next displayed frame.
5. Wait until the source publication threshold is exceeded while 50 Hz services continue.
6. Publish the prepared body/feedback frame and increment/reset the corresponding publication counters.
7. Resolve fighter contacts, then select changed-pose sounds.
8. Begin the next foreground pass, or enter results when its opening gate ends the round.

A contact can initialize a reaction move without replacing the currently displayed pose. Preparing the next frame must not leak its new poses into the published frame. Conversely, score/HUD updates made by contact or service routines must be reflected at their corresponding source stage. Do not freeze the entire HUD until the next body animation. Maintain an explicit presentation state or equivalent software framebuffer writes and test this distinction.

Within a 50 Hz service, preserve the relevant order of master tick/scene hold, pending-effect promotion, visible palette publication, input sampling, active counters and feedback, delayed sounds/scenery/HUD blinking, and the mode-gated fight clock. Only then resume an eligible foreground continuation in the desktop scheduler. Music keeps its existing worker-owned service clock and must not also be advanced by the GUI. Record this interleave in a trace fixture.

The desktop does not emulate a raster-beam wait or partially published pointer stores. Publish completed scene data atomically, incrementing the publication counter at the source-equivalent entry before the swap. This defines deterministic port scheduling without claiming instruction-timed emulation.

Initialization must follow normal round setup, not title-preview setup. Establish three slots with source X bases 36, 80, 120 plus the source random offset 0..3 in the correct draw order. Use source facing and human flags, clear the documented transient state, and force move `$1C` for the opening bow. The title's forced move `$57` is a different initialization path.

Keep master tick, active-service counter, publication counter, scene hold, fight time, and fight-second divider separate. Preserve byte wrapping. Recovery service must decrement the primary hit timer first, and only decrement secondary recovery when the primary was already zero at entry. Thus `1/1` becomes `0/1`, then `0/0`.

Initialize time to BCD `$30` and divider 25, reload the divider with 50 after a decrement, and gate the clock on normal fight mode and slot 0 not being in move `$1C`. The zero-time grace and point threshold belong to the foreground continuation test. A bounded timer fixture with no bow/pause/points must reach time 0/divider 20 at service 1505 and end eligibility at 1506 with divider 19. Actual round termination is observed at the next foreground check.

## 6. Human controls and the full animation interpreter

Represent requested move, active move, animation cursor, next cursor, visible pose, X, facing, current/previous flags, hold counter, held-since-start latch, reverse state, turn latch, threat, and recovery separately. A pose ID is not a move ID or a contact-shape ID.

Normalize keyboard state to the retail five-bit controller code. Direction bits 0–3 are active-low Up/Down/Left/Right and Fire is active-high bit 4. Neutral is `$0F`, Fire alone is `$1F`. As a desktop policy, cancel simultaneous opposite directions on each axis. Independently test every raw map index against the extracted 32-byte tables.

The standard controls, relative to the fighter's facing, are as follows.

| Direction | Without Fire | With Fire |
| --- | --- | --- |
| Up | `$01` Jump up | `$09` Flying kick |
| Up + Forward | `$02` Face punch | `$0A` Head butt |
| Forward | `$03` Walk forward | `$0B` Stomach kick |
| Down + Forward | `$04` Shin kick | `$0C` Face kick |
| Down | `$05` Footsweep | `$0D` Reverse footsweep |
| Down + Back | `$06` Stomach punch | `$0E` Reverse back kick |
| Back | `$07` Walk backward | `$0F` Back flip |
| Up + Back | `$08` Reverse punch | `$10` Double head-kick |

Neutral requests move zero. Ordinary map selection uses facing XOR the turn latch. The context maps use facing alone and have a precise nearby-threat gate. Preserve the asymmetric fighter-2 fallback and the first opponent's threat flag. Context move `$14` has no confirmed original name.

Port the interpreter from its contracts, including these observable distinctions.

- An animation entry supplies pose, signed X delta, and flags. Flags control drawing priority, turns, reversibility, human holding, transitions, recovery and AI threat.
- The first held entry applies displacement once. Subsequent holds do not keep moving the fighter. Ordinary hold counts stop at 120.
- Once held-since-start is cleared, merely returning to the same request does not restore it.
- Early hold paths can bypass later flag effects. Reverse paths retain some flags and do not undo facing changes automatically.
- Idle selection, recovery exits and forced reactions have different reset/preservation rules.
- X is a wrapped coarse coordinate. Use the source facing-dependent extent calculation, correction order and final fallback. Do not substitute a generic rectangular screen clamp.
- Non-nominal move aliases must use the validated data windows. Never silently clamp a returned move to `$28` or substitute idle.

On focus loss, clear held directions and Fire. On scene entry, consume still-held start keys until their physical release, extending the existing repeat-suppression mechanism. This prevents the Space press that leaves the title from unintentionally holding Fire in the fight.

Acceptance requires scripted press/hold/release cases for all sixteen moves in both facings, context-map cases, interrupted holds, turns, reversals, boundaries and recovery. Check exact pose/X/flag sequences rather than only their final picture.

## 7. Computer fighters and randomness

Port target selection and both response/proactive paths from the AI contracts. Reuse proven arithmetic from the title preview where appropriate, but do not copy its presentation-only configuration into normal rounds.

Round AI configuration indexes overrides with `RoundNumberBcd & 7`. Target selection depends on human configuration, signed round-point bytes, target hit state and overlapping tables. It does not choose the nearest fighter. Target and geometry are refreshed before the active-move transition gate.

Preserve response prerequisites, restricted-response fallback, signed selectors, initiative gates, distance-row choices, and random draw order. The bounded choice routine tries the same random byte masked with 31 and then 15 before drawing again. Modulo selection would change both distributions and subsequent decisions.

The move `$28` response path can read adjacent instruction bytes and return values above the nominal 41-move range. This is a documented source behavior. Inventory the complete read windows needed by every emitted selector, use explicit checked access into preserved bytes, and add fixtures for the known cases. Follow the resulting reads through animation, frame spans, target shapes and rendering as well as AI selection. Retain clamps that the original actually performs, including its forward-pose clamp. If further unsupported state is reached, report its selector and provenance as an implementation failure rather than hiding it with a fallback. Close this work before claiming complete AI behavior.

For production, use a fight-owned instance of the deterministic generator already used by the title, with the default seed `$1988`. Preserve its word/byte convention. Tests can supply random values and verify consumption. Keep title, fight and existing scenery/bonus generators independent so entering a scene or changing paint frequency does not perturb the fight stream. Share the fight stream between its model consumers, including effect pitch, in a documented service order.

This is a port decision. The Amiga random service reads mutable memory, so the same seed does not reproduce an arbitrary video or original machine session. Do not claim the current `ikplus-retail-entropy.rkt` helper is a complete substitute for R66's word-level service. Use source-supplied draws to validate algorithms independently of the production generator.

Acceptance requires fixtures for every target-control configuration, ties and fallback, threat and initiative paths, difficulty overrides, random rejection, and alias reads. Add a bounded seeded three-AI soak through the model test harness to expose invalid indexes and nonterminating rejection loops.

## 8. Contact, reactions and scoring

Implement the normal fight's anchor/lane contact rules. The existing bonus shield/body pixel intersections are a separate system and must not determine ordinary fighter hits.

At contact-pass start, snapshot the three pose-hold counters and clear attacker hit-this-pass flags. With no hits, directed pairs are visited in order `2→0, 2→1, 1→0, 1→2, 0→1, 0→2`. Successful contact rewrites the cursor before its common decrement. Preserve that table, rather than running a generic all-pairs loop. The bounded ordinary contract permits at most two commits in a pass.

Recognize attacks from the ten visible poses. Test the saved attacker hold count and the target's live hit class. There is no corresponding attacker-hit-class rejection. A forced reaction can change live state during this pass while the saved hold and current pose still govern a later pair.

Resolve the target pose through its contact shape, including both special shape substitutions. Visit enabled lanes in source order, skip negative anchors, and accept only the first passing lane. Use byte arithmetic throughout. For anchor offset `o`, facing zero gives `u8(X+o)` and mirrored facing gives `u8(X+40-o)`. Apply the four source facing-pair delta formulas and accept both interval endpoints, zero and width.

Geometry 1 or 6 selects contact class 2, otherwise class 1. The class controls round-point increment. Numeric score, floating-award artwork, recovery and reaction descriptor come from independent tables. A two-point hit does not universally double the score. Preserve the documented visual/numeric award distinctions.

Commit side effects in source order, including target feedback coordinates, recovery wait, pending awards, duplicate-award latch, attacker flag, BCD score, round points, and forced reaction. Keep the current visible pose until the animation interpreter loads the reaction. Preserve the optional burst bit separately from the reaction move ID.

Use explicit packed-BCD arithmetic for the three-byte total and two-byte round score, including the source carry/extend preconditions. Round points are binary bytes. The source permits seven stored points, draws six pip cells, and ends a round when its next continuation test sees at least six in the ordinary signed domain. Belt rank derives from the total-score prefix with the original signed comparison behavior.

Acceptance must include independent one-point and two-point witnesses, exact-width contact, misses at the adjacent endpoint, held-pose suppression, mutual-contact cursor behavior, target immunity, delayed recovery, BCD carry, the duplicate-award latch, and `5+2→7` with six visible pips.

## 9. Rendering the three fighters and fight HUD

Reuse the existing scenery, water, foam and ambient modules. Extract their update/composition helpers from `main.rkt` only as needed to share them between fight and bonus. Keep capture/showcase state separate from ordinary scenery state. Scene entry must apply a documented reset policy without restarting ambient animations on every fight publication.

For an uncropped body raster, source placement is exact.

```text
screen_x = 2 * fighter_x - 32 + local_x
screen_y = 96 + local_y
```

Vertical movement is already contained in the pose artwork. Do not add a second jump/gravity simulation. Preserve the 32-pixel horizontal correction and full-width mirroring.

Map each source index to a screen palette index before converting through the appropriate live palette band.

| Source index | White slot 0 | Red slot 1 | Blue slot 2 |
| ---: | ---: | ---: | ---: |
| 1 | 2 | 2 | 2 |
| 2 | 4 | 5 | 1 |
| 3 | 6 | 7 | 3 |
| 4 | 8 | 8 | 8 |
| 5 | 10 | 10 | 10 |
| 6 | 12 | 13 | 9 |
| 7 | 14 | 15 | 11 |

Index zero preserves the destination. Source index seven is unused in the decoded body bank, but retain its formal mapping. Use live Copper-derived colors and dynamic belt colors, not the diagnostic atlas palette or a generic recolor of the white PNG.

Follow painter priority. Fighter 2 is drawn first, with fighters 0 and 1 ordered by the source foreground-selection state. Body, shadow and reaction overlays have their own source sequence. Keep opacity masks available for reference comparisons, while normal combat remains table based.

Extend shadow assets to all poses. Clear plane 0 in floor rows 192–199, combine fighter masks in that plane, then apply the outward filter once to the combined floor data. Preserve the other three planes and map the resulting indices through the floor palette. The current bonus renderer approximates shadows with a `#333333` paint over the predominant floor color. A reference fight compositor must verify actual plane composition and overlapping shadows. Generalizing shared helpers must preserve existing bonus output unless a separately justified correction is made.

Reproduce the retail fight HUD rather than the current bonus heading. Include each fighter's six pips and score, human markers, round number, time/status, speed badge and belt display where the source draws them. Use extracted small-font and HUD art as required. Time below six flashes from the publication counter, while a retail pause label uses master-tick bit 4. The first release's desktop pause freezes gameplay consistently with the current application and is a deliberate difference from Amiga mode-6 service gates.

Implement reaction marks, floating awards and optional hit bursts with their separate selectors and timers. Advance visual phases at the source draw/preparation stage. Painting the same presented frame twice must not advance a mark, random stream, counter or sound.

Build a small indexed CPU reference compositor for controlled tests. The production raster and GPU paths should consume the same presentation description. Cache source art and GPU resources, use nearest-neighbor sampling, and update belt-dependent art only when needed. Do not precompute every pose at every possible belt rank or decode sprites on a paint callback. Follow the current GPU-context ownership and cleanup conventions.

Acceptance requires comparisons at the logical raster resolution for all three palettes, both facings, boundary placement, overlaps, empty/null poses, all shadow poses, awards, belts and HUD states. Then inspect windowed and fullscreen output for stretching, incorrect origins and missing resources.

## 10. Results and successive fight rounds

Represent results as tick-driven substates, such as recovery hold, announcement hold, time award, continuation and match over. Do not put a wait loop or sleep in a GUI callback.

Port stable ranking by round points, high round-score byte and low round-score byte, with initialized slot order preserved on ties. Capture the ranked-human mask before inactivity handling. Select the 28-byte outcome table using its tie offset and ranked mask. The result's message and continuation mask are separate values. Do not replace the table with “only the winner continues.”

Apply source recovery normalization, the 100-service-tick recovery hold, and difficulty-dependent announcement holds `200,150,125,100,100,100`. Continue the appropriate animation/services during those substates, without new combat contacts. Preserve pose-sound suppression when its source condition applies.

Port the inactivity gates and remembered translated-request history. Preserve the signed round/score comparisons and the distinction between saved ranked flags and current human flags. Handle the resulting return-to-title and elimination transitions explicitly.

On eligible paths, award 100 points per remaining displayed time unit to `standings[0]`, with the original gates and final setup-only zero-time visit. Keep time-award iterations paced through the foreground mechanism. Do not award tied fighters automatically or add another hit award accidentally.

For continuation, update human flags in rank order, clear round-local points/scores/requests and reaction state as specified, preserve cumulative scores, increment the BCD round number, configure AI, and initialize the next bow. Represent source-selected destinations as explicit results of the progression function.

For this first release, a desktop fight-only progression policy continues normal fights at bonus boundaries. Document that policy in the README. It is not the original full campaign. Keep the source round-cycle calculation and the presentation routing policy separate so later ball/bomb dispatch can replace the policy without altering the combat engine.

Tests must cover all thirteen weak orderings of three standings with the supported human configurations, stable ties, all reachable outcome entries, time-award gates, inactivity, continuation, elimination and successive rounds. Supplied two-human states belong in these tests even though a second keyboard is outside the first UI delivery.

## 11. Extend the existing audio system

Keep [audio/effects-engine.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/effects-engine.rkt), its worker/place, `racket-audio`, and the independent music/effect mixing design. The fight model selects intents. The worker plays prepared PCM. GUI rendering never triggers a sound.

The current [sample bank](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/sample-bank.rkt) accepts only bonus IDs `$03,$0B,$0D,$0E,$0F,$11`. Extend extraction and validation to all 18 accepted IDs `$00..$11`, retaining exact programmed lengths and hashes. ID `$0A` has sample bytes but no identified request producer. Including it does not justify inventing a use.

Reuse the programmed-byte rule that rounds the stored extent down to the hardware-programmed multiple of four. Preserve the existing six samples byte-for-byte. Generalize the extractor and manifest readers coherently, keeping the current extraction command usable or documenting a compatible wrapper.

Fight-mode pitch is `314 + (random-byte & 63) + (next-random-byte & 15)`, in the range 314–392, at volume 64. It is not the bonus spawn-count formula. Keep the PAL sample clock and existing resampler. Prepare required sample/period combinations off the GUI path and outside the live PCM write loop. Measure cold preparation time and memory after expanding the bank. Preserve the title's first-audible-music synchronization and startup deadline.

Port changed-pose dispatch in slot order 2, 1, 0. Store each previous-pose byte according to the source enabled gate, even when a changed pose selects no effect. Select contact, reaction or movement rows with their correct precedence. The last nonnegative immediate choice wins. A separately overwritten delayed pair may come from another fighter.

Keep foreground and service request latches, foreground promotion priority, and delayed-countdown semantics. Fight pose selection happens after contact/publication, and an ordinary request becomes eligible at the later promotion stage. Preserve that order in the model. The existing same-tick shield optimization remains bonus-specific.

Resolve pitch/random draws and latch timing deterministically in the fight service model. Do not let worker readiness, buffer refills or GPU callback timing consume gameplay randomness. Do not reproduce duplicate hardware register programming as duplicate audible effects. Document the chosen single desktop programming boundary in audio traces.

The existing `effect-intent` already carries ID, explicit period and volume. Keep that playback protocol initially, supplying zero in its legacy `spawn-count` field for fight intents. Add scene/source information to trace metadata and display that field as inapplicable for fighting. The worker must use the supplied period and must not recompute it from the legacy field.

For fight replay stability, master mute can suppress output while the new fight model continues its virtual sound-selection/pitch path. Treat that explicitly as desktop behavior, preserve the bonus's existing mute contract, and flush obsolete output when muting or changing scenes. Tests should still exercise the source effects-disabled selection gate directly.

Retain the current normal queue depth, generation/sequence replacement, stale-effect cancellation, and restart reserve. If a restart invokes GC, prepare the reserve first and resume with normal queue depth afterward. Do not add an effect thread per fighter, block the GUI on device writes, or grow the normal queue to mask a regression.

Acceptance requires sample identity, pitch boundaries, simultaneous pose priority, delayed replacement, source-enabled gates, result sounds, no repeated unchanged-pose sounds, and uninterrupted music through title/fight/bonus transitions. Measure traces and listen to repeated R restarts with sound on. A quiet run alone does not establish absence of underruns or GC.

## 12. Integrate scenes without reviving UI stalls

Replace two-scene assumptions in [main.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt) and [title/scene-control.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/title/scene-control.rkt) with explicit title/fight/bonus dispatch. Keep results as a fight substate. Audit every `not title` branch, especially stepping, rendering, restart, audio enable, tracing, diagnostics panels and capture cleanup.

Share only application lifecycle plumbing. Keep bonus-specific buttons disabled outside the bonus. Give the fight diagnostics its own values for service tick, foreground phase, published frame, requested/active move, pose, facing, hold/recovery, contacts and scores. Keep these computations throttled when diagnostics is visible and absent from the normal hot path when hidden.

Retain the existing 20 ms logical step, bounded elapsed-time accumulator and maximum five catch-up steps. Painting may be coalesced. Every logical step that is executed must run its complete combat services in order. If a long stall causes elapsed wall time beyond the existing cap to be discarded, record that separately from dropped paints. Do not skip arbitrary contact passes to make the renderer catch up.

Use the existing monotonic deadlines for audio submission. In a catch-up batch, preserve the model's complete request/replacement history while emitting only playback that remains relevant under the established worker policy. Reset timing at pause, restart and scene changes so time spent in loading or GC does not become a combat burst.

Load/validate assets once and reuse them across restarts. Never synchronously regenerate assets or wait for a result hold on the GUI thread. Preserve close handling and native fullscreen transitions. Error reporting must leave the app responsive and identify the failed phase rather than leave a dead game screen.

Extend the existing five-second traces with fight phase/publication/contact information. Do not add per-tick terminal printing in ordinary play. Capture a windowed and fullscreen comparison with Diagnostics hidden after the final integrated changes.

## 13. Verification and completion criteria

Use independent source fixtures and controlled state transitions. Avoid tests that merely reproduce the implementation's own formulas. Keep three layers of verification.

| Layer | Required evidence |
| --- | --- |
| Data and pure model | Extraction hashes, map/stream identity, timer contracts, input/AI/contact/reaction/result fixtures, seeded deterministic replay. |
| Presentation | Indexed reference comparisons, CPU/GPU logical-frame agreement, repeated-paint invariance, windowed/fullscreen visual checks. |
| Integrated application | Title entry, movement and attacks, two opponents, hits and awards, round continuation and elimination, sound/music, pause/restart/escape/close, responsive controls and bounded traces. |

Particularly important regressions are listed below.

- NORMAL fight publication has the correct five-service threshold while the fight clock and recovery still run at 50 Hz.
- Different paint schedules produce identical combat state and random consumption for the same logical input log. Catch-up batches match individual logical steps.
- A hit changes reaction state after publication and does not display the next reaction pose prematurely.
- Snapshot hold counts and live target hit classes produce the source's ordered contact results.
- A genuine `5+2` witness yields seven stored points, six pips and round termination at the next gate.
- Results and R remain responsive, including during reaction recovery, announcement holds and time awards.
- Shadows combine correctly across three moving fighters. Dynamic belts do not recolor the background or other fighters.
- Repeated paints do not produce extra sounds. Mute, pause and scene changes do not replay stale effects.
- The corrected title opening and miniature speed, standalone bonus, source-colored scenery and existing capture paths retain their baseline behavior.

Run the current physics, title and audio suites as a baseline before implementation, then run the affected suites with the new fight tests after integration. Use the matching local Racket and collection links, as [run-macos.sh](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh) does. The system `raco` may belong to another installation.

For example, the worker can create temporary `skia` and `racket-audio` collection links, set `PLTCOLLECTS` to that directory with its trailing colon, and run `/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco test` over the new fight tests and existing `*-tests.rkt` files. Clean up only those temporary links afterward.

After the planned CLI options exist, smoke-test using the launcher from the game directory.

```sh
./run-macos.sh --fight --renderer raster
./run-macos.sh --fight --renderer gpu --backend metal --fullscreen
./run-macos.sh --fight --gui-events fight-windowed.csv --audio-trace fight-audio.csv
./run-macos.sh --skip-title --renderer gpu --backend metal
./run-macos.sh --renderer gpu --backend metal --fullscreen
```

Record actual test counts and trace findings in the implementation handoff. Do not infer audio latency, frame pacing or GC behavior from whether the game merely opened. Where an external R35 capture is unavailable, name the missing evidence and use the available contract fixture without calling it an emulator replay.

## 14. Ordered implementation milestones

Complete these in order, keeping each milestone independently reviewable.

1. **Baseline and assets.** Record current test results, add validated extraction and the complete fight bank, and produce the palette/pose contact sheet.
2. **Static fighting screen.** Render three correctly placed colored fighters with full shadows and HUD through both renderers. Add a developer-only `--fight` route while the title still enters the existing bonus.
3. **Clocks and human animation.** Implement initialization, publication state, normalized input and the full move interpreter. Demonstrate exact scripted move sequences and the NORMAL threshold.
4. **Computer opponents.** Add round-configured AI and deterministic draws, including overlapping data windows. Pass decision fixtures and a bounded model soak.
5. **Playable combat.** Add ordered contact, reactions, points, BCD score and feedback. Pass independent one-/two-point witnesses and observe normal play against two opponents.
6. **Results and progression.** Add recovery/announcement/time-award substates, qualification and match-over. Exercise multiple rounds and restart during every phase.
7. **Complete effects.** Extend the sample bank and pose dispatcher, preserve music and restart buffering, and verify request traces plus audible playback.
8. **Player entry and final regression pass.** Switch title entry to fighting, add B for bonus practice and the documented CLI/control help, finish diagnostics, and run the integrated verification matrix. Update README with the fight-only progression boundary.

The first implementation is complete only after milestone 8. Milestone 2 is an artwork checkpoint, not the finished fighting game. Do not replace the default title action with an incomplete mode along the way.

## 15. Campaign follow-up boundary

Keep a typed handoff ready for future campaign work, carrying human slots, cumulative BCD scores, round number, difficulty, bonus counter, next bonus kind and relevant sound/scene state. The current bonus-session constructor only accepts its own masks, seed and sound flag, so a real campaign adapter needs explicit participant/difficulty/score inputs and a result returned to the campaign. Do not overwrite the fight's cumulative score with a standalone bonus total or award it twice.

The original round-cycle counter advances on setup as well as later rounds. Reproduce its actual initialization and trigger trace before describing it as every third completed fight. Original bonuses alternate ball and bomb modes. Full campaign integration therefore needs the bomb mode or an explicitly chosen alternative policy. It must not quietly substitute another ball round and label that retail progression.

A later campaign milestone can replace the fight-only routing policy, integrate ball scoring and participant order, implement the bomb bonus, add local two-player bindings and high-score entry, and connect the original attract/demo cycle. None of those dependencies prevents completing the normal three-fighter game specified above.
