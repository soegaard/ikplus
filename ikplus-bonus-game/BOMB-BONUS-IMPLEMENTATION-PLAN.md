# IK+ bomb bonus implementation plan

Add the original bomb bonus to the Racket game and connect it to campaign progression. A qualifying campaign will play fights 1 and 2, ball bonus 3, fights 4 and 5, bomb bonus 6, then fights 7 and 8 and ball bonus 9. Bomb turns use the original fighter moves, timed fuses, kicks, explosions, fragments, and scoring.

The implementation baseline is commit `3b56ea0`, `Remove the bounce guide from IK+ bonus play`, inspected on 14 November 2026. The source reference is the R66 Amiga reconstruction. This plan replaces the temporary ball substitution at nominal bomb slots specified in the [ball bonus progression plan](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/BALL-BONUS-PROGRESSION-IMPLEMENTATION-PLAN.md). The existing ball game remains the implementation for nominal ball slots.

## 1 Scope and player behavior

Implement both campaign bombs and independent bomb practice. Keep the current public campaign with one human controlling white. Preserve model support for red-only and two-human campaigns, with red taking the first bonus turn when both qualify. A second player's keyboard bindings remain outside this change.

| Situation | Required behavior |
| --- | --- |
| Qualify after fight 2 | Ball bonus at round 3, then fight 4. |
| Qualify after fight 5 | Bomb bonus at round 6, then fight 7. |
| Subsequent bonus boundaries | Alternate balls and bombs using the existing nominal scheduler. |
| Bomb turn | Move the fighter, kick bombs away, and avoid flying fragments. There is no shield. |
| First accepted kick of a parent bomb | Award 100 points immediately. Kicking does not reset its fuse. |
| First fragment hit | Stop new births, play the directional reaction, drain existing objects, and end that participant's turn. Keep earned points and campaign eligibility. |
| All 32 bombs spawned, spawning complete, no hit, and objects drained | Award 5,000 points once. |
| Two eligible humans | Separate red and white turns at the same bomb difficulty. |
| R in a campaign | Restart round 1 with zero scores and both bonus difficulty indices zero. Preserve selected fight speed and audio/display settings. |
| R in bomb practice | Restart bomb practice with its initial seed and difficulty. |
| Escape | Return to title and invalidate the active session. |
| P and paused N | Pause or advance one logical 50 Hz service, including timed transitions. |

Use arrow keys and Space/Fire through the existing fight input tables. Down without Fire selects move `$05`, the footsweep whose held pose `$20` can kick a bomb. Explain that the player should release and press again to repeat a kick. Holding Down indefinitely stops producing a kick contact strip after the early hold window. Other ordinary moves, including jumps, remain available. Space must remain Fire in bomb practice as well as campaign bombs.

Add `--bomb` for direct practice, `--bomb-difficulty 0..7`, and `--bomb-seed N`. Add O on the title for bomb practice, leaving B for ball practice. A compact title prompt such as `ENTER PLAY  B BALLS  O BOMBS` fits the existing 320-pixel width. Document Space/click campaign entry in the help panel. Do not add E/D/C or K/L shield bindings.

High-score entry, a new renderer, new audio backend, online play, and a complete Amiga interrupt emulator are outside this implementation. Keep the current nearest-neighbor fullscreen presentation, sound-on default, master gain, music continuity, and opt-in diagnostics.

## 2 Source references and precedence

Use the assembly and the maintained contracts together. Earlier investigation reports describe partial progress. R24 establishes a successful 32-bomb turn and supersedes earlier statements that success remained unobserved.

| Subject | Primary reference |
| --- | --- |
| Overall gameplay and state handlers | [bomb-bonus.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/bomb-bonus.md), assembly `$C5AC..$D284`. |
| Scheduler, fuse transitions, partial initialization, arithmetic, ordered scans | [bomb-runtime-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/bomb-runtime-contracts.md) and [its JSON fixtures](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/bomb-runtime-contracts.json). |
| Observed kicks and input hold behavior | [fighter-bomb-probes.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-bomb-probes.md), `$C88A..$C90C`, `$D15A..$D284`. |
| Fragment contact and published versus work geometry | [bomb-contact.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/bomb-contact.md), [published-bomb-mask.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/published-bomb-mask.md) and [mask fixtures](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/published-bomb-mask.json). |
| Births 27 and 28, early explosion, completion, score and exit | [late-bomb-runtime.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/late-bomb-runtime.md) and [runtime observations](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/late-bomb-runtime.json). |
| Foreground pacing and mask publication | [frame-timing.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/frame-timing.md), `$65A0..$663A`. |
| Sprite preparation, drawing and contact footprints | [artwork-preparation.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/artwork-preparation.md), [sprite-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/sprite-contracts.md). |
| Fighter shadows and palette changes | [floor-shadow-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/floor-shadow-contracts.md), [display-copper.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/display-copper.md). |
| Effects, latches, pitch and music | [music-and-sound.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/music-and-sound.md), `$13F6..$16F0`, `$BA5A..$BA8C`, `$CEBE..$CF1A`. |
| Alternation and difficulty advancement | [game-modes-and-round-flow.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/game-modes-and-round-flow.md), `$BBC..$BD8`. |

All hexadecimal addresses are runtime addresses in [source/ikplus.asm](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm). A complete retail image, when used, has origin `$600`, length 362,496 bytes, and SHA-256 `009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`. The local `build/reconstructed.bin` was absent at inspection. The extractor must support the addressed listing, as the existing fight extractor does.

## 3 Existing code to reuse

| Component | Integration work |
| --- | --- |
| [campaign/session.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/campaign/session.rkt) | Dispatch the already typed `ball`/`bomb` handoff. Replace the unconditional `ball-run` choice. Add bomb difficulty and persistent bomb state. |
| [fight/session.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/session.rkt) | Retain the token-guarded award/resume APIs. Both allowed award values, BCD `$01` and `$50`, already fit bombs. |
| [fight/input.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/input.rkt), [fight/animation.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/animation.rkt) | Reuse move maps, hold/release logic, facing changes, movement and reaction streams in an isolated bonus actor context. |
| [fight/bank.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/bank.rkt) | Already contains all 96 pose slots, explosion poses `$49..$51`, their shadows, message `$20`, success message `$15`, fonts and movement/sound tables. |
| [physics/ikplus-ball-core.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-ball-core.rkt) | Separate shared fixed-point motion from ball-only rotation/flashing. The existing `ball-step!` cannot be called unchanged for fragments because it rotates modulo nine. |
| [physics/ikplus-shield-collision.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-shield-collision.rkt) | Reuse the bitplane representation and coordinate reasoning. Its limited pose set and ball-specific row counts are unsuitable as the bomb contact implementation. |
| [physics/ikplus-sound.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-sound.rkt), [fight/sound.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/sound.rkt) | Share latch, delay and pose-table primitives while retaining a bomb-specific event policy and fixed period. |
| [audio/sample-bank.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/sample-bank.rkt), [audio/effects-worker.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/effects-worker.rkt) | All 18 effects are already loaded by the worker. Explosion `$10` and period 358 are already covered by its prepared bank. Preserve the worker/device design. |
| [fight/composite.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/composite.rkt), [fight/hud.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/hud.rkt) | Extract small reusable body/shadow/message helpers. The current `bonus` compositor deliberately omits shadows, so that path needs explicit bomb support. |
| [main.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt), [title/scene-control.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/title/scene-control.rkt) | Add bomb scene/practice routing, display, controls, diagnostics and resource cleanup. Existing `session`, `simulation` and `progress` aliases currently assume a ball session. |

Preserve the unrelated `.gitignore` modification and untracked `amiga/` research tree. Normal play must load packaged assets without requiring the reconstruction, Python, an emulator, or an ADF.

## 4 Module boundaries and state ownership

Add the following modules under `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game`. Names below are proposed paths, not existing implementation.

| New module | Responsibility |
| --- | --- |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/bomb/bank.rkt` | Load and validate bomb tables, prepared masks and indexed fuse art. |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/bomb/state.rkt` | Persistent ten-slot pool, world fields and immutable view/result records. |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/bomb/objects.rkt` | Ordered scan, spawn scheduler, fuse handlers, kick commit and fragment creation/motion. |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/bomb/contact.rkt` | Body/kick bitplanes, publication and old-object silhouette intersection. |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/bomb/actor.rkt` | Isolated fighter context using existing animation and input functions. |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/bomb/sound.rkt` | Bomb event routing, pose/reaction sounds, delayed pair and fixed-period intents. |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/bomb/session.rkt` | One participant's intro, play, reaction, drain, result and two-clock service. |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/bomb/composite.rkt` | Pure indexed presentation using published fighter/blast data and current object drawings. |
| `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/bomb/render.rkt` | Cached raster/Skia images and GPU resource ownership. |

Keep the bomb model free of GUI, device and Skia imports. Use a ten-element vector of persistent slot records. Each slot contains the existing motion payload or an equivalent fixed-point payload, flags, bomb state, fuse phase, wait, explosion cursor, fragment kind, spin phase, and a logical previous-drawing record. Inactive slots remain allocated because some fields survive reuse.

The world owns spawn count, completion and hit latches, scan count, interval/countdown, pattern cursor, wait base, master-tick byte and RNG. The session owns the actor, two sets of contact masks, prepared/published foreground records, pacing counters, effect state, local score and monotonic award sequence. The campaign owns eligibility, cumulative BCD scores, turn order, difficulty indices and the outstanding handoff token.

Use separate `ball-run` and `bomb-run` variants in the campaign rather than forcing their different turn phases into one state machine. Share the participant/award/resume plumbing. Add `campaign-bonus-kind` and `campaign-bomb-difficulty`. `campaign-bonus-session` may return either session type, but every caller must dispatch by kind before accessing it.

Pass the loaded bomb bank into `make-campaign-session` with an explicit `#:bomb-bank` argument and update its GUI/test callers together. Load it once alongside the fight bank, before starting a campaign. A missing or invalid bomb bank must not silently restore the old ball substitution.

Move the small `bonus-award` value record to a neutral module, proposed `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-bonus-events.rkt`, and re-export it from the existing ball session for compatibility. Bomb awards use kinds `kick` and `completion`. Keep the existing ball `turn-summary`; add a separate `bomb-turn-summary` with slot, outcome, spawned, kicks, points and completion flag. Do not report kicks as deflections.

Suggested bomb session API:

```racket
make-bomb-session      ; banks, participant, difficulty, RNG, pool, audio, initial master tick
bomb-step!             ; one logical 50 Hz service and the selected raw controller code
bomb-view              ; immutable display snapshot, no simulation work
bomb-take-awards!      ; drain ordered bonus-award values
bomb-finished?         ; includes the participant's result/failure hold
bomb-result            ; immutable bomb-turn-summary
bomb-abort!            ; clear pending presentation/contact/event state
bomb-diagnostics      ; bounded state snapshot
```

Return an optional existing `effect-intent` from each step. Keep score events independent of playback so coalesced or muted effects cannot lose points.

## 5 Asset extraction

Add `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/extract-retail-bomb.py`, a deterministic `--check` mode, and `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/tools/test-retail-bomb.py`. Package the result in `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/assets/bomb/manifest.json` and `data.bin` in that same directory.

Reuse the numeric listing reader and startup bitmap rearrangement from the [fight extractor](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/extract-retail-fight.py) and [retail data reader](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/tools/retail_data.py). Extract shared helpers into a small importable utility if needed, keeping fight/title extraction byte-identical.

The source sheet at `$1CA5C` must undergo its documented 32,000-byte startup conversion before sprite offsets are read. In the prepared sheet, one source column has plane words at offsets 0, 40, 80 and 120, with a 160-byte scanline stride. Reading adjacent stored bytes as a finished bomb mask produces incorrect art.

| Asset | Required extraction |
| --- | --- |
| Parent body | Ten one-plane rows from `$22E7C`, 160-byte stride, width 16. |
| Fuses | All 39 pointers at `$CB60`, each referencing 13 rows of four-plane indexed art. Preserve aliases and document the runtime clamp to indices 0..35. |
| Fragments | Four kinds × eight phases × nine one-plane rows from `$1DC94 + $640*(kind&3) + 2*(phase&7)`. |
| Kick strip | One row from prepared `$22DBC`, with its real sparse opacity and color data. Do not replace it with a solid rectangle. |
| Tables | Intervals, first-column data, fuse pointers, explosion pose sequence/sentinel, fragment offsets, X/Y velocity tables, spin steps and hit reaction choices. |
| Shared presentation | Reference the existing fight bank's poses `$49..$51`, shadows, messages `$20`/`$15`, speed table, fonts and palette. Avoid copying the full fighter bank. |

Record source addresses, row layout, decoded dimensions, listing/reference identity, contract hashes, segment hashes and complete blob hash. Validate bounds, record counts, aliases and invalid indices. Include an offline contact sheet of bodies/fuses/fragments and both eligible kick poses.

The scheduler eagerly reads a column byte before choosing scripted versus random input. Keep the ten-byte stored table identity and the audited 26 discarded reads for cursors 6..31 as fixture provenance. A safe Racket scheduler need not read adjacent instruction bytes whose values are discarded, and must not treat them as more scripted columns.

## 6 Fixed point motion and slot lifecycle

Factor an exported motion-only helper out of `ball-step!`. Preserve the ball wrapper's current spin and flashing behavior, public API, and deterministic snapshots. Bomb parents and fragments call only the motion helper. It must retain the original branch order and unsigned position/signed velocity wrapping.

1. Add gravity to signed 8.8 VY, then integrate unsigned 8.8 Y.
2. If integer Y reaches the slot's floor, reflect the integer coordinate while retaining its fraction, negate VY and apply the existing flag-controlled damping.
3. Only on the no-floor-reflection branch, retire when integer Y is at least 104.
4. If Y survives, integrate X. Retire outside integer X 3..182.
5. The bomb adapter clears flags, X integer and bomb state on retirement. Leave other retained fields intact.

Do not substitute delta-time floats or add horizontal damping to kicked bombs. Flags `$13` become `$03` after the first floor reflection's one-time vertical damping. Bit `$04`, the horizontal damping bit, is clear on this normal path.

Use distinct initialization operations with explicit write sets:

- A cold desktop pool starts with deterministic zero storage.
- Turn reset follows `$BA02..$BA58`: clear flags, X integer/fraction, X/Y velocities, Y integer, gravity and shared sprite kind. Retain Y fraction, floor, phase, bounce count and bomb-only fields until their relevant initializer writes them.
- Parent allocation writes both position fractions zero, integer Y/floor 86, zero velocities/gravity, phase/bounces/fuse phase/explosion cursor zero, and flags/state 1. It copies the current wait base.
- Parent allocation clears its reserved fragments' flags and logical saved body drawings. It does not replace those records or erase their other retained fields.
- Fragment initialization overwrites the documented integer coordinates, velocities, flags/state, gravity/floor, kind and phase. It retains position fractions, bounce count and unrelated fields.

Carry the bomb pool between participants and subsequent bomb rounds, applying the appropriate turn/round resets. The port keeps this pool independent of the existing ball world; it does not reproduce arbitrary residual RAM shared with mode 5. This is an explicit desktop boundary. Within bomb play, retained fields and partial resets are part of the contract and require tests.

Keep bounce bookkeeping byte-sized for bomb slots. If factoring the motion helper exposes a historical difference in ball-only bookkeeping, preserve existing ball behavior in its wrapper and test the bomb byte semantics separately.

## 7 Spawn scheduler and fuse state machine

The slot reservations are fixed:

```text
parent 0 reserves 0, 2, 3, 4, 5
parent 1 reserves 1, 6, 7, 8, 9
```

An admitted object service scans slots 0 through 9 in ascending order. Increment the observed active count before each nonzero-flags handler. Dispatch using `state & 7`. After the complete scan, call the spawner only if the hit latch is clear. A hit never aborts the remaining scan.

This order is observable. A retired slot still contributes to that scan's count. Newly created fragments in later slots move during the creation scan. A parent allocated after the scan is not counted, drawn or contact-tested until a later service. Flags, rather than state zero or a missing record, determine vacancy.

The spawner must implement this exact priority:

1. At count 32, set the completion latch and return. The 32nd allocation itself does not set completion.
2. A visible scene message pauses the countdown.
3. Decrement the byte countdown and attempt only on a new value of zero. Incoming zero wraps to 255.
4. Store `max(old-interval, 16) - 8` as both interval and countdown.
5. Prefer the first completely free reservation, then the second. A busy attempt keeps the shortened interval/countdown and consumes no birth or placement random draw.
6. Allocate the parent and increment successful births. Apply the wait-base changes only after copying its initial wait.

| Bomb difficulty | Initial interval in services |
| ---: | ---: |
| 0 | 150 |
| 1 | 120 |
| 2 | 90 |
| 3 | 50 |
| 4 | 50 |
| 5 | 50 |
| 6 | 50 |
| 7 | 25 |

Every turn starts with countdown 25, independently of the interval. The first six successful columns are `8, 7, 6, 12, 13, 14`, producing coarse X `80, 72, 64, 112, 120, 128`. Later columns are `(random-byte & 15) + 3`, then X is `column*8 + 16`.

Start the global fuse-wait base at 48. Births 1..23 copy `48,46,...,4`, then subtract two. Births 24..26 copy 2. Birth 27 also copies 2, then clears the global base. Births 28..32 copy zero. State 1 subsequently reloads the live global base, so its middle wait can differ from its birth wait.

| State | Ordered handler behavior |
| ---: | --- |
| 0, 5, 7 | VBlank no-op. Nonzero flags still count. State 5 retirement belongs to foreground blast preparation. |
| 1 | Test the old body against the published kick mask. Decrement wait as a byte. Zero/negative wrapped result enters state 2 and reloads the current global wait base. Move and logically draw if active. |
| 2 | Test kick first. On `master & 3 = 0`, increment phase as a byte. Signed phase ≥26 enters state 3 when saved wait is nonzero, otherwise explodes. An exploding visit does not move/redraw the parent. |
| 3 | Test kick, decrement wait with the same wrapped-result rule, enter state 4 on zero/negative, then move/draw. |
| 4 | Test kick, increment phase only every fourth master tick, explode when signed new phase >35. Otherwise move/draw. |
| 6 | Test old fragment contact, check activity, move, check activity, update eight-phase spin, logically draw. |

The ordinary long fuse explodes at phase 36; the shortened path at phase 26. A zero wait still consumes one state-1 visit. Input `$80` becomes `$7F` and does not advance the waiting state; do not replace the byte instruction with a comparison of the original signed wait.

Drawing uses `min(fuse-phase & 63, 35)`. That visual clamp must not change the signed state-machine thresholds.

## 8 Fighter control and two clock scheduling

Construct an isolated actor context compatible with the existing animation functions. Do not call `make-fight-session` to obtain one, because that initializes a round, consumes position RNG draws and requests restart audio. Add a narrow constructor/helper with all required animation fields initialized explicitly. The suspended campaign fighters and round state remain untouched.

Initialize the participant at coarse X 120, facing 1, with forced move 0. Nonparticipating actors use the empty pose `$57` and have no threat or AI activity in this desktop context. Translate the active participant's full five-bit controller code with the ordinary map and `facing XOR turn`. Record requests/last requests as required by the existing animation code. Do not use the `#:results? #t` input path, which forces requests to zero.

Keep the actor's idle counter masked with `$0F` at the original foreground stage. Preserve hold/release behavior, pose displacement and side bounds. On first hit, clear recovery, set hit class 1 and force the selected move `$11`/`$12`. Advance the reaction only while its recovery flag is clear. Do not bolt the shield-specific reaction placement or loose shield onto bomb mode.

Separate three notions of a frame:

- **50 Hz service:** master tick, scene holds, delayed audio, scenery and bomb objects.
- **Foreground preparation/publication:** fighter animation, kick-mask generation, central blast cursor, message composition and published mask selection.
- **Display repaint:** read-only projection of the latest model snapshot through CPU or GPU.

The original threshold table is `[1,3,4,5,6,7]`, with publication when the wait counter is strictly greater than the chosen threshold. Bomb play selects speed 1, giving a new foreground publication every four eligible services, 80 ms, for the existing PAL timing assumption. The hit path selects speed 2, normally five services, 100 ms. Fuses and fragments continue at 50 Hz during those waits. Do not apply the user's fight-speed selection to bomb object motion or overwrite their saved setting.

Use the same prepared/published discipline as the fight model:

1. Advance the logical tick/holds and promote the previous pending audio request. Service cooldowns and the delayed pair, then scenery once.
2. Scan bomb objects against the published masks and their old logical drawings. Commit movement, logical object drawings and score events.
3. Prepare foreground work when the foreground machine is ready. Advance actor/reaction, prepare body and kick masks, advance central blasts and compose message data here.
4. Publish the prepared record/masks when the pacing threshold is passed. Perform post-publication pose sounds and outcome checks in source order, then prepare the following foreground pass when allowed.

Choose and document an initial preparation boundary, then assert it in fixtures. The port serializes foreground work between logical services; it does not claim instruction-exact interrupt interleaving. A prepared actor may be ahead of the published silhouette. Neither a GPU callback nor a hidden window may publish model masks, retire a central blast, consume RNG or advance a hold.

Use the campaign tick modulo 256 as the initial bomb master byte. Practice starts with a documented initial byte. Derive fuse/spin tick residues from that byte, independently of actual paints. A campaign-wide audio timestamp still comes from `campaign-tick`, as it does for balls.

## 9 Collision masks and kicking

Maintain published and work versions of two 320×200 one-bit planes, 8,000 bytes each. The first is fighter body opacity, the second the kick strip. Build body masks from the full fight pose bank, including mirrored poses, using origin `2*X - 32`, Y=96. Generate the work masks during foreground preparation and swap them at logical publication.

The kick strip exists only for pose `$20` or `$15` when the signed pose-hold byte is below 3. Its coarse X is:

```text
facing 0: (fighter-X + pose-span - 4) mod 256
other:    (fighter-X + 40 - pose-span + 1) mod 256
```

Read pose span from the existing bank. Pose `$20` has span 36. Draw/capture the real one-row strip at Y=184 through the same coarse-to-pixel correction as the source. Keep its visible pixels as well as its collision opacity.

A parent kick requires nonzero flags, a logical previous body drawing, secondary-mask overlap, and flags bit `$02` clear. Use ten rows of the old dark body, not fuse opacity, the new position, a proximity radius or the current key state. A new parent has no previous drawing and cannot be kicked on its allocation service.

Commit the first kick with flags `$13`, gravity 48, VY `-$0300`, and VX `+$0100` for current live fighter facing 0 or `-$0100` otherwise. Preserve fuse state, phase and wait. Award BCD `$01` once. Keep the already-kicked bit set through bounces. The helper has no extra global-hit gate; do not introduce one that differs from the source's normal drain behavior.

Fragment contact uses nine rows of its previous kind/phase silhouette and the first published body plane. On the first overlap, set the global hit latch, select reaction from `(sign-bit(VX-integer) XOR current-facing) & 1`, negate VY and VX, and continue that slot's ordinary motion in the same scan. Later overlaps cause no additional hit reaction or reversal. The central blast, fuse and parent body do not independently hit the fighter.

Logical previous-drawing records replace saved framebuffer pointers for contact eligibility. Update them whenever the model performs its logical drawing stage, even if the UI never paints. Preserve the documented clearing/setting order. Visual clipping and contact tests must use the raw helper's respective X/Y normalization, fixed edge masks and 9/10-row counts. Do not copy the ball module's special contact gate or row-count assumptions.

Keep the collision plane version separate from the current actor fields used by reaction/kick direction. The retained R24 checkpoint proves this matters: published body pose `$0C`, current/work pose `$3B`, X=134, facing=1, and fragment slot 6 produce first-mask overlap `$00001800`. Add this as an independent geometry fixture; do not assert a universal one-tick mask delay.

## 10 Fragments and central explosions

An exploding parent creates four fragments when the other parent's flags are zero, otherwise three. An active central blast still has nonzero flags and therefore limits the other parent to three fragments. Use the reserved slots without a new allocation search.

For each fragment, consume one random byte for X adjustment and then one for Y velocity. Index each sixteen-word table with `(byte & $1E)/2`. The first fragment reads the parent's original integer X before the parent is aligned with `AND $F8`. Later fragments use the aligned value plus offsets `0,4,4`; Y offsets are `-2,+2,-2,+2`, modulo 256. Example: parent X=83 produces X values `83,80,84,84` and leaves the parent at 80.

Set flags 1, state 6, gravity 24, floor 116, spin phase 7 and graphic kind equal to fragment ordinal. Preserve the target slot's position fractions and bounce count. Add the X adjustment to the inherited velocity halves separately, without carrying the fractional addition into the integer byte. The synthetic `$0120 + $FFF0` fixture must produce `$0010`. Normal kicked parents have a zero velocity fraction, so this quirk does not imply a visible fault on that ordinary path.

Use the extracted Y table exactly, including duplicates, rather than a uniform float interval. Fragment spin uses these signed rows indexed by `slot & 3`, with column `master & 3`:

```text
0:  0, +1, 0, +1
1:  0, -1, 0, -1
2:  0,  0, 0, +1
3:  0, -1, 0,  0
```

Spin wraps modulo eight. A newly created later slot can change its initial phase before its first drawing. Do not require a bounce at floor 116: the shared no-floor branch can retire a fragment at Y≥104 first.

After creating fragments, the parent enters state 5 with flags still active. Foreground preparation visits active state-5 parents in order 0,1. It uses pose IDs `$49..$51` and then `$FF`. Select the pose using the old cursor, increment the stored byte, and request sound `$10` at cursor zero. A sentinel retires flags/state and clears the cursor.

Place the blast using the source's computed fighter coordinate `(parent-X - 8) mod 256`. The admission range 16..151 applies to that computed coordinate, not directly to parent X. Use fighter slot 2's palette mapping and facing zero. Exclude blast body opacity from fighter contact capture. Add a separate immutable blast drawing record rather than borrowing the suspended campaign's blue fighter. Include the source explosion pose shadows where nonempty.

## 11 Turn phases, holds and outcomes

Let the bomb session own its complete participant lifecycle. The campaign should not also run the existing ball intro/success holds around it.

| Phase | Work and exit |
| --- | --- |
| Intro | Reset the turn, set the player marker to 20, show message `$20`, and hold 150 services. Foreground fighter input/animation can run. Object service and spawning remain disabled. Clear the message and enable objects when the foreground intro call completes. |
| Playing | Service both clocks. After a completed foreground publication, first test hit, then spawning-complete and observed active count zero. |
| Hit drain | Force the chosen reaction once. Stop input and births. Continue existing fuse/fragment services and central-blast preparation. Reproduce the drain loop's hold-3 request and speed-2 publication pacing, advancing reaction once per drain iteration while not in recovery. |
| Failed turn hold | When a completed scan reports no active objects and the foreground drain observes it, disable spawn drawing and hold 75 services. Then report the failed turn finished. |
| Success | Emit the single completion award before showing message `$15` with BCD number `$50`. Hold 100 services through the foreground service, then clear the message and finish the participant. There is no ball-style extra 50-service success-clear hold. |
| Final round exit | After the last admitted participant, the campaign holds 40 services, clears bonus presentation/masks, services one cleanup tick and resumes the suspended fight once. |

The 150/100/3/75/40/1 values come from `$C690`, `$C6DC`, `$C744`, `$C75E`, `$C77E` and `$C7B4`. Scene holds decrement at 50 Hz; a foreground function waiting for publication can observe expiry on a later eligible publication. Tests must distinguish the hold reaching zero from that publication completing. Do not translate the source's blocking loops into GUI-thread loops or sleeps.

Start each new hold on the following logical service. Keep the state-machine pump bounded. Completion uses the count accumulated by the ordered scan, rather than a convenient recount of final flags. A final fragment retiring during a scan normally keeps that scan nonzero. The final birth does not itself finish the turn. A hit takes priority over success on a shared boundary.

Preserve audio service during result/exit holds and between human turns. Freeze the completed actor at the appropriate terminal view. Failure requires object drainage, not an additional wait for every possible fighter animation frame. Campaign play returns automatically; standalone practice retains its final result until R or Escape.

## 12 Scoring, difficulty and random state

Emit a sequenced `kick` award of BCD `$01` at accepted contact and a `completion` award of BCD `$50` at the successful outcome gate. Drain awards on every service, including the service that changes phase. Apply them through `fight-accept-bonus-award!` with the live handoff token and participant. Never add the accumulated local total a second time.

The local summary reconciles to `100*kicks + (5000 if completed else 0)`. At most one kick is awarded per parent, so 32 kicks plus survival is 8,200 points. Explosions, dodges and fragments award nothing. A failed turn retains kicks already earned and can still deliver a source-admitted kick while draining. Bonus points do not create fight pips.

Use the existing duplicate/out-of-order/stale-token rules. A result summary is accounting only. Refresh cumulative HUD scores and belts after each accepted award, preserving all other players' totals.

Track separate ball and bomb indices, each 0..7. Advance only the kind just completed, once after all eligible turns and the exit hold, on both success and failure. Both participants receive the same index. A skipped empty bonus does not advance it. Restart resets both indices; the first bomb round at cycle 6 uses bomb difficulty 0. Ball difficulty remains 1 throughout that bomb round and is used for the next ball round at cycle 9.

Use a persistent independent bomb RNG seeded by `(campaign-seed XOR #x424F4D42) & #xffffffff`, following the existing deterministic desktop approach. Supply it to object and actor operations and allow a test byte/word source. Keep message decoration RNG separate. Do not reseed at every participant or bomb round. Record the draw order and final state in replay diagnostics. Rendering, mute, music, diagnostics and device timing must not consume this stream. The source's live-memory RNG is not reproduced by this seed policy, so original emulator frame counts are not expected golden values for an arbitrary desktop run.

Keep the existing ball RNG and spawn-distance carry unchanged while bombs run. Resume the original fight object with its own saved RNG and user-selected speed. Do not replace it with the isolated bomb actor context.

## 13 Audio integration

Keep racket-audio, the current audio place, native PCM queue and four music voices plus one effects voice. There is no need for a sixth voice or another worker. All bomb-mode effects use Paula period `$0166` = 358 and volume 64 before the current gain. They do not use the ball spawn-count pitch ramp or consume the fight pitch RNG draws.

| Event | Required request behavior |
| --- | --- |
| First foreground central-blast preparation | Request `$10` once, before advancing cursor zero. |
| First fragment/body hit | Put `$11` in the service latch, set the shared delayed ID to `$11` with delay 3, and set impact cooldown 50. |
| Later fragment overlap | No new hit sound/reversal from the contact helper. |
| Moving object's floor reflection | Reuse the original `$03` cooldown/zero-velocity gates in the shared motion path. A resting parent must not continuously request bounce audio. |
| Fighter pose changes | Apply the existing movement/reaction tables with current frame flags/hit class after publication. |
| Drain reaction poses `$2E`/`$2A` | Apply `QueueBonusReactionSound` at its actual drain-loop stage, replacing the shared delayed pair with `$0D`/`$0E`, delay 3. |
| Accepted bomb kick | Award points and change motion. The kick-commit code has no separate clang request; movement sounds come from the fighter pose tables. |

Use one shared delayed pair and foreground/service latches for the bomb run. A later qualifying request can overwrite a pending one. Dispatch movement/reaction tables without creating an unrelated fight sound service that competes for the device. Extract the table-selection part of the existing dispatcher if useful, with callbacks into the bomb latch state.

Preserve the source's next-service promotion rule for bomb requests. Do not invoke the ball-only same-tick shield promotion helper. Keep that intentional low-latency shield behavior unchanged for ball play. Trace request, delay, overwrite, promotion and device submission separately so future latency changes can be evaluated.

The prepared sound bank already covers period 358 for explosion `$10` and the other effects. Add an explicit test for every effect emitted by a bomb replay. Do not add sample loading or resampling at collisions. Retain audio generation invalidation on scene exit/restart, same-run continuity between participants, music continuity and the existing restart reserve where explicit GC is used.

## 14 Rendering, palette and shadows

Render a complete 320×200 scene through the current CPU and GPU presenters. Use the existing scenery services and assets. The bomb compositor combines published foreground actor/blasts with the latest logical VBlank object drawings. A newly allocated parent is invisible until its first logical draw. Expose a revision for object changes so the image cache updates even when the foreground publication counter has not changed.

Parent bodies and fragments are opaque color-zero silhouettes, clearing all four planes under their masks. Palette index zero is therefore visible black for those masks; it must not be treated as transparent. Fuses use their four-plane nonzero indexed colors. Keep body, fuse and fragment opacity distinct from collision-mask ownership.

Use the participant's white/red body mapping and current belt colors. Central explosions use slot 2's mapping with the bomb-mode lower-scene COLOR01 override `$E00`, applied from the existing Copper boundary at logical row 115. Keep the override local to the bomb view/cache key. Leaving bombs must restore the next scene's normal palette without stale red pixels.

Draw fighter and explosion shadows from the full pose shadow bank, mirrored as needed. Combine their plane-zero contributions and apply the original floor-edge filter once per logical foreground composition. Do not use the limited shield-pose helper for arbitrary bomb movement poses, and do not double-filter combined shadow bits.

Parent floor marks use the bomb entry `RestoreAndDrawBonusShadow`, whose baseline is `$B6`, giving height `$56 - Yinteger`; the existing ball helper uses `$55 - Yinteger`. At resting bomb Y=86 the mark must be present. Both use the eight-row height window and integer X. Preserve the distinction between a stationary mark being drawn and a moving mark needing a saved restoration pointer. Fragments do not acquire invented floor shadows.

Compose the separately serviced parent marks with the foreground floor presentation using an explicit, tested layer policy. Rebuilding full frames removes the need for destructive framebuffer restoration, but it must not leave old marks, suppress stationary marks, change their placement or shift the actor's shadow with the bomb mark. Use the established floor palette/bitplane behavior rather than a generic translucent ellipse.

For the first implementation, rebuild the clean floor, add the published fighter/blast shadows and filter those once, then merge the latest parent floor marks without filtering them again. Draw the published foreground bodies and the latest parent/fragment drawings over the scene, followed by message/HUD overlays. Treat this deterministic composition as the port's presentation policy and compare overlapping-object snapshots with available original captures before changing it to imitate asynchronous buffer artifacts.

Reuse the campaign three-player HUD with cleared pips, cumulative scores, round number and active participant marker. Reuse `BONUS` status and messages `$20` and `$15`. Bomb practice uses a local score and kick count, and a readable terminal result. Default traces, collision masks, object outlines, FPS and the debug window remain off for new bomb play. Keep the removed brown bounce-guide line absent.

Rendering must not update the actor, central cursor, hit latch, sound queues or score. Preload and validate banks before gameplay. Keep Skia resources on their owning GUI/context thread and close them on context loss, return to title and application shutdown.

## 15 Campaign and GUI integration

Change the campaign mapping from nominal `bomb` → played `ball` to nominal `bomb` → played `bomb`. Leave the existing round selector, retention rules, time awards and handoff identity intact. Keep nominal and played kinds in summaries and traces; they should now agree.

On entry, construct/install the correct run once, clear prior scene effects through the current generation mechanism, consume held controls until release, reset the GUI time accumulator and request a repaint. Between red and white, consume held arrows and Space and increment the campaign revision even though the visible scene kind stays the same. On return, apply remaining awards before the guarded `fight-resume-after-bonus!`, clear masks/drawings and install the already prepared next-fight view.

Add an explicit visible `bomb` scene. Keep existing `bonus` as the ball scene to avoid silently passing a bomb session through ball-only accessors. Audit these areas of `main.rkt` together:

- Initial scene selection, title actions, direct CLI entry and conflicting options.
- Game stepping, campaign transitions, session installation and diagnostics refresh.
- Sound toggles, pause synchronization, five-second R-triggered trace sessions and auto-save.
- Raster/GPU scene dispatch, viewport/cache invalidation and resource cleanup.
- Key handling, button callbacks, object inspection and error/restart paths.

Reject `--bomb` combined with `--fight`, `--skip-title`, ambient previews or scenery capture flags. Reject bomb-specific tuning options without direct bomb practice. Campaign bombs always use the campaign seed policy and difficulty progression.

Keep practice-only collision overrides, spawn fast-forward and injected deflections out of campaign bombs. Existing ball diagnostic controls must be hidden/disabled for bombs unless explicitly implemented for ten-slot data. In particular, do not index a four-ball vector from a selected bomb fragment slot. Basic bomb diagnostics should show phase, participant, difficulty, master tick, foreground counter, births, observed count, live flags count, wait base, countdown/interval, selected slot state/position/velocity/fuse and mask generation. Label the two active counts distinctly.

Update the positional campaign trace producer and `trace-campaign-event!` consumer together when adding both difficulty indices. Include the played kind explicitly and keep the existing log analyzers compatible or version the record. In the audio trace, extend `trace-spawn-count` to accept scene `bomb`; it currently records births only for scene `bonus`. Use a bomb-aware trace callback rather than reading `bonus-session-tick` from a bomb session. Retain the existing throttled UI updates and bounded trace storage.

Preserve the timer's maximum five catch-up services and existing time-drop policy. Do not skip individual object handlers or fast-forward fuse phases to catch wall time. Break the catch-up batch when generation, scene or participant revision changes. A hidden/minimized window may skip paints, but logical services, mask publication and object drain must still progress.

Restart and Escape must work during every bomb phase, especially hit drain, central explosion and transition holds. No whole-turn loop, filesystem export, image decode, resampling or synchronous device operation belongs in a GUI callback. Missing assets should produce a bounded, recoverable game error with R/Escape still available.

## 16 Validation fixtures

Add tests under `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/bomb/tests/`. Use the independent R66 JSON tables/observations for expected values, not expectations calculated by the new implementation's own helpers.

| Area | Required checks |
| --- | --- |
| Asset bank | Startup conversion, hashes, 39 pointer entries and aliases, 36 reachable fuse indices, 32 fragment images, one-row kick strip, all nine explosion poses and corrupt-input failures. |
| Scheduler | All eight initial intervals, first countdown 25, zero wrap, message/completion priority, all 1,024 occupancy masks, busy-attempt interval change, first six columns and random draw counts. |
| Fuse | Birth-27 copies 2 before base clear, birth-28 copies 0, live middle-wait reload, wait `$00/$01/$80/$81/$FF`, all four tick residues, phases 26/35/36, kick on explosion visit, and unchanged fuse after kicking. |
| Ordered scan | Post-scan parent uncounted/undrawn, newly created later fragments serviced immediately, final retirement still counted, both parents exploding to three fragments each, hit suppressing only the later spawn call. |
| Partial writes | Sentinel-filled fragment fields survive initialization where required, parent alignment side effect, turn reset clears X fraction but retains Y fraction, retirement clears only its documented fields. |
| Motion | Shared ball regression unchanged, signed 8.8 wrap, floor-before-Y-retirement ordering, ±1.0 kick VX, one-time Y damping, bytewise fragment addition and eight-phase spin. |
| Kick contacts | Both poses/facings, hold 2 versus 3, sparse strip holes, first-draw gate, repeated overlap awarding once, old rather than new geometry, clipping at both edges and fuse-only overlap producing no kick. |
| Fragment hits | Published/work mask distinction, R24 `$00001800` overlap fixture, one admitted hit/reversal, direction-dependent reaction, gravity after reversal, no blast/fuse/body damage and no collision capture from explosion art. |
| Foreground clock | Four-service normal and five-service hit cadence, no mask/cursor change from extra paints, publication-gated outcomes, zero-hold versus return boundary, source hold-3 drain loop and 75-service failure hold. |
| Completion | 32nd birth alone insufficient, next scheduler completion latch, final observed count drain, hit priority, +5000 once, previously earned kicks retained and no score from result rendering. |
| Sound | Fixed period 358 for every bomb request, first blast once, immediate/delayed `$11`, pose and cry overwrite order, silent resting parents, one effects voice, mute/device changes leave gameplay/RNG unchanged. |
| Presentation | Body/fuse alignment, dark masks opaque, nine blast poses, slot-2 palette and row-115 override, red/white bodies, full-pose shadows, resting/moving bomb marks, terminal messages and no brown guide. |

Use the retained mask hashes and complete 8,000-byte masks where feasible. The known published pose `$0C` and work pose `$3B` differ in 152 pixel bits; merely checking that both have nonempty bounds would miss the important contract.

Add campaign tests for rounds 1..13, independent modulo-eight difficulty cycles, red-only/white-only/two-human turns, skipped/eliminated players, successful and failed bomb turns, score preservation, no fight pips, BCD carry/wrap, duplicate awards and invalidated handoffs. Check the same fight object/RNG/speed survives each bonus. Update the replay that currently expects another ball game and another 200 points at round 6; retain its first ball-round assertions.

Add a deterministic controller-only replay through fight → ball → fight → bomb → fight, with real collision checks and assertions on kicks/hit/return. Keep separate synthetic fixtures for hard-to-reach boundaries. Run all eight bomb settings through 32 natural scheduler births and object drainage in a clearly labeled no-contact lifecycle fixture; that fixture verifies completion mechanics, not a human survival claim. Include at least one full surviving replay with actual controller input and collisions enabled before declaring the mode faithful in play.

Compare raster and Metal output for the same immutable snapshots. Test repeated painting, no painting and different paint frequencies against identical model snapshots and award/audio traces. Give every headless replay a bounded service budget and useful state diagnostics on timeout; never let a failed test or practice helper spin forever.

## 17 Implementation sequence

1. **Extract and validate assets.** Produce the compact bomb bank, loader, contact sheet and independent extraction tests. Verify existing fight/title banks remain unchanged.
2. **Separate shared motion.** Factor the motion-only helper and run existing ball/shield/reaction tests before adding bomb handlers. Preserve the ball wrapper's deterministic results.
3. **Implement the ten-slot model.** Add selective resets, scheduler, fuse handlers, fragments, retirement and supplied random draws. Pass source-derived arithmetic and ordered-scan fixtures.
4. **Add the isolated actor and clocks.** Reuse fight moves, implement prepared/published masks and foreground pacing, then verify hold/release, pose progression and the R24 geometry fixture.
5. **Complete contacts, turn phases and audio.** Add kick awards, first-hit behavior, central blast, holds, drain/completion, fixed-period sound and delayed/pose arbitration. Validate full headless turns.
6. **Render direct practice.** Add the pure compositor, shadows/palette, renderer, `--bomb`, title O, controls and diagnostics. Check raster/Metal and restart during active explosions and failure.
7. **Connect campaign routing.** Add bomb runs/difficulty and reuse the existing award/resume gate. Replace the temporary ball substitution, extend summaries/traces and update controller replays.
8. **Verify the complete experience and document it.** Exercise fullscreen/windowed sound-on play, repeated R, pause/step, Escape, both bonus types and progression after a bomb. Update the [README](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/README.md) with controls, alternation, direct practice, asset rebuild and test commands.

Each stage should leave existing title, fight and ball tests passing. Avoid simultaneously replacing the ball collision model, audio worker or scenery scheduler. New code should not require importing the untracked research tree at runtime.

## 18 Verification commands and completion criteria

Use the matching development binaries, `/Users/soegaard/Dropbox/GitHub/racket/racket/bin/racket` and `/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco`. Match the `PLTCOLLECTS` setup in [run-macos.sh](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh), with temporary `skia` and `racket-audio` collection links and a trailing default-collections entry. Do not substitute an unrelated installed Racket.

After implementation, run these from the game directory with those collections configured:

```sh
python3 /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/extract-retail-bomb.py --check
python3 /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/tools/test-retail-bomb.py
python3 /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/tools/test-retail-fight.py
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco make /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco test bomb/tests/*-tests.rkt campaign/tests/*-tests.rkt fight/tests/*-tests.rkt physics/*-tests.rkt title/title-tests.rkt audio/*-tests.rkt
IKPLUS_TEST_METAL=1 /Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco test bomb/tests/presentation-tests.rkt campaign/tests/presentation-tests.rkt fight/tests/presentation-tests.rkt
IKPLUS_TEST_NATIVE_AUDIO=1 /Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco test audio/sample-bank-tests.rkt
```

The bomb paths/options in this section are deliverables of the plan. Proposed manual launches are:

```sh
/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh --bomb --renderer gpu --backend metal --fullscreen
/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh --bomb --renderer raster
/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh --fight --renderer gpu --backend metal --fullscreen
```

Completion requires all of the following:

- Campaign round 6 actually plays bombs and resumes fight 7 with exactly the points earned; round 9 plays balls at its independently advanced difficulty.
- Source-based kick, fuse, fragment, published-mask and partial-reset tests pass, and both successful and failed turns reach a bounded terminal/continuation state.
- Bomb practice is directly accessible, retains results, and restarts reliably without held-input leakage.
- CPU and GPU agree on the validated snapshots, including opaque black fragments, explosion colors, moving fighter shadows and parent floor marks.
- Sound uses the original samples at period 358, music continues, and repeated restart/scene changes introduce no new stutter or audio-worker churn.
- GUI controls remain responsive after a hit and during drain, even with diagnostics hidden, paints suppressed or catch-up active.
- Existing title timing, ball controls/physics, same-tick shield audio, campaign score handling and the brown-line fix remain intact.
- The final implementation report identifies any remaining fidelity deviations and distinguishes source fixtures, desktop deterministic replays and observed manual play.
