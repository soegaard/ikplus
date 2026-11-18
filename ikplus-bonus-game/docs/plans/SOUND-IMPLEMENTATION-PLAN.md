**IK+ bonus game sound effects implementation plan**

Implement the six original ball/shield sound effects in the Racket/Skia game using the local racket-audio library. Preserve the Amiga sample data, pitch formula, request arbitration, cooldowns, and animation-driven cries. Keep device work outside the GUI eventspace. Complete the post-hit simulation needed for the sounds to occur at the correct gameplay events.

This is an implementation handoff prepared on 13 November 2026. The source behavior below was checked against the local R66 reference and the current game. Playback settings and the mapping of foreground/Copper work onto the game's fixed 50 Hz clock are explicit implementation choices that require the specified tests.

1. **Establish the workspace and baseline.**

   Work in [/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game). The game has moved out of skia-for-racket; the copies under old-files are historical.

   The local audio library is [/Users/soegaard/Dropbox/GitHub/racket-audio](/Users/soegaard/Dropbox/GitHub/racket-audio). Its inspected revision was b1c6e39. Check its current state before changing it. Keep any necessary library correction separate from the game changes.

   At handoff time the ikplus repository reports a modified .gitignore and untracked amiga/ and ikplus-bonus-game/ directories. Preserve that material. Stage only the intended implementation files when making commits; a blanket add would also include the imported research.

   Retain these user preferences throughout:

   - Sound starts on for testing. M and the existing Diagnostics control toggle it. Launch with --mute for silent startup.
   - Use a conservative master gain when enabled; start with 25 percent, separately configurable from the original effect volume.
   - Keep the arrow-key controls and the existing window/fullscreen controls.
   - Diagnostics remains hidden initially. Audio tracing must be opt-in.
   - Restart, pause, window controls, and rendering remain responsive during playback and device failure.

   Read these references before implementing the corresponding subsystem:

   | Reference | Required information |
   | --- | --- |
   | [ball-shield-sound-design.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/ball-shield-sound-design.md) | Six effects, silent actions, cooldowns, reaction cries, pitch, and interruption |
   | [effect-samples.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/effect-samples.md) and [effect-samples.json](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/effect-samples.json) | Exact stored/programmed extents and hashes |
   | [effect-runtime-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/effect-runtime-contracts.md) | Foreground/interrupt request latches, promotion, delayed service, programming-time pitch |
   | [ball-bonus-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/ball-bonus-contracts.md) | Pre-motion contact snapshot, slot order, first/later hits, falling shield, counted objects |
   | [fighter-animation-tables.json](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-animation-tables.json) and [fighter-control-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-control-contracts.md) | Reaction streams, cursor rules, facing, horizontal steps, recovery flag |
   | [fighter-pose-atlas.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-pose-atlas.md) | Packet decoding, full pose origin, mirroring; its diagnostic RGB colors are not the game's palette |
   | [ikplus.asm](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm) | Authoritative instructions and data when a detail needs resolving |

   Useful assembly entry points are RequestSoundEffect ($159A), PromotePendingSoundEffect ($15E6), ProgramAudio3Sample ($1630), BeginBallBonusHitReaction ($B84C), DrainBallBonusAfterHit ($B874), QueueBonusReactionSound ($BA5A), DispatchBonusBall ($BA8E), ReflectBonusObjectAtFloor ($BD3E), ForceFighterMove ($9830), and UpdateFighterAnimation ($98F8). Use addresses as stable anchors.

2. **Record the existing integration points before refactoring.**

   | Existing file | Current behavior | Change required |
   | --- | --- | --- |
   | [main.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt:385) | play-retail-effect! chooses one of four WAV tiers and calls GUI play-sound | Replace with commands to an asynchronous effects engine |
   | [main.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt:546) | single-step! applies all contacts, then advances all balls; timer catch-up runs up to five logical ticks | Delegate ordered game simulation to a testable session module; submit audio as one timestamped batch per timer callback |
   | [ikplus-ball-core.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-ball-core.rkt:97) | Ground reflection has no sound hook; world-step! stops after hit; world-finished? treats a hit as immediate completion | Expose ordered stepping primitives and a floor-reflection event; allow post-hit motion and suppress further spawning |
   | [ikplus-shield-collision.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-shield-collision.rkt:153) | Tests also mutate balls and stop handling contacts after a hit; geometry is cached for seven held-shield states | Separate contact measurement from response; support reaction fighter geometry and a detached shield |
   | [ikplus-shield.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-shield.rkt) | Holds a seven-state input selector | Preserve it during play; freeze selection after hit and track detached shield/reaction geometry separately |
   | [ikplus-bonus-score.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-bonus-score.rkt) | Awards deflections and the successful completion bonus | Preserve awards while changing completion semantics; never award survival after a body hit |
   | [ikplus-shadows.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-shadows.rkt:118) | Unsupported fighter poses raise an error | Add original shadow rows for the eight reaction poses |
   | [extract-retail-bonus-sounds.py](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/extract-retail-bonus-sounds.py) and [validate.py](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/validate.py:135) | Three effects, 12 WAV files, full stored extents, tier-based validation | Add a six-effect raw bank and replace validation with exact programmed-length/hash checks |

   Preserve the existing fixed-point arithmetic, contact X gate, shield-first collision priority, scenery, shadows, scoring, and projectile RNG except for source-backed changes needed by this work. Capture a deterministic no-contact physics baseline before rearranging the stepping functions.

3. **Use these module boundaries and contracts.**

   Proposed new files, all beneath the game directory:

   ~~~text
   /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/
     physics/ikplus-sound.rkt
     physics/ikplus-bonus-session.rkt
     physics/ikplus-hit-reaction.rkt
     audio/protocol.rkt
     audio/sample-bank.rkt
     audio/effects-engine.rkt
     audio/effects-worker.rkt
     audio/pcm-backend.rkt
     tools/audio-smoke.rkt
     tools/extract-bonus-reactions.py
     physics/ikplus-sound-tests.rkt
     physics/ikplus-bonus-session-tests.rkt
     physics/ikplus-hit-reaction-tests.rkt
     audio/sample-bank-tests.rkt
     audio/effects-engine-tests.rkt
   ~~~

   The sound model owns cooldowns, foreground and interrupt pending requests, the shared delayed ID/count, and request enablement. It knows nothing about native audio, files, GUI objects, or wall-clock time. Give it an injected trace/event sink, disabled by default.

   Suggested sound operations are make-sound-state, sound-promote!, sound-advance-services!, sound-request!, sound-note-shield!, sound-note-first-hit!, sound-note-later-hit!, sound-note-floor!, sound-note-reaction-pose!, and sound-program. Names may change; preserve these separately testable phases.

   The bonus-session module owns the coordinated world, held shield, detached shield, reaction state, score, sound state, and phase. A session step accepts the current joystick nibble and collision/hit options and returns promoted playback commands plus domain events. Rendering reads its state. Keep scenery outside this module.

   Refactor ball-core into reusable begin-tick, step-one-slot, and spawn operations. Preserve world-step! as the normal four-ball composition used by physics-only callers. Both the wrapper and bonus-session must use the same arithmetic helpers. The floor event must be emitted immediately after Y reflection/negation, before damping flags change the velocity. Correct the related zero-velocity case: the original increments the bounce count only when this reflected velocity is nonzero; the current helper increments it unconditionally.

   protocol.rkt defines place-message-safe values: use prefab structs or lists of serializable values. A play command needs session generation, sequence number, logical tick, effect ID, Paula period, volume 64, and intended monotonic presentation time. Keep native handles and GUI objects entirely inside their owning execution context.

   effects-engine.rkt is the GUI-facing client. Its start, submit-batch, mute/reset, gain, and close operations return promptly without waiting for a worker acknowledgment. Worker status arrives asynchronously as starting, ready, unavailable, or stopped.

   effects-worker.rkt owns the sample bank, prepared PCM, playback cursor, device, and all ao-* calls. pcm-backend.rkt wraps the actual racket-audio calls behind an interface that also admits a fake backend. Tests of the model and client must run without loading native audio libraries.

4. **Build a verified six-effect sample bank.**

   | ID | Runtime programmed start | Stored bytes | Bytes to play | Trigger |
   | --- | --- | ---: | ---: | --- |
   | $03 | $375A0 | 3864 | 3864 | Eligible floor reflection or later body contact |
   | $0B | $3FA78 | 2718 | 2716 | Shield contact by graphic kind 7 |
   | $0D | $40F40 | 6064 | 6064 | Reaction pose $2E |
   | $0E | $426F0 | 5150 | 5148 | Reaction pose $2A |
   | $0F | $43B0E | 6034 | 6032 | Other shield contacts |
   | $11 | $47928 | 2256 | 2256 | First body contact |

   Store six canonical signed 8-bit PCM files, named by numeric ID, under assets/sounds/pcm/. Their total programmed payload is 26,080 bytes. Write a versioned manifest with ID, source start/end, stored length, programmed length, stored/programmed SHA-256, sample encoding, load-address convention, and source provenance.

   The R66 source package is the available extraction input. No unpacked reference image was found in the inspected repository directories, and the current extractor's default image path is unsuitable after the move. Extend the extractor to accept --source pointing to the assembly and --catalog pointing to effect-samples.json. Decode the relevant numeric DC.B/DC.W/DC.L data at the annotated runtime addresses, respecting big-endian order and rejecting gaps, overlaps, or unsupported expressions in selected ranges. Verify every output against programmed_sha256 in the catalog.

   Retain an optional --image input for a matching reference image. Validate its 362,496-byte length and SHA-256 009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d. File offsets are runtime addresses minus $600. Do not take an address from a runtime table and use it directly as a file offset.

   Match the hardware length calculation:

   ~~~text
   length_words = (((end_offset - start_offset) & 0xffff) >> 1) & 0x7ffe
   programmed_bytes = 2 * length_words
   ~~~

   In this bank it rounds stored lengths down to a multiple of four. In particular, trim two bytes from $0B, $0E, and $0F. The existing WAV files retain the extra bytes for $0B/$0F.

   Convert signed PCM to signed 16-bit without normalization: interpret byte values 128..255 as negative, then multiply by 256. Preserve zeros as silence. Keep effect IDs canonical; the historical filename head is not a reason to rename other variants or alter their sound selection.

   At programming time compute:

   ~~~text
   period = (420 - 2 * current_spawn_count + (master_tick & 7)) & 0xffff
   source_rate = 3546895 / period
   output_rate = 48000
   ~~~

   Use the current global spawn count, including changes since the request was made. Ball age, speed, direction, and shield row do not change pitch or gain. The legal initialized count range 0..64 produces periods 292..427. Prepare/cache every (effect ID, period) PCM variant in the worker before reporting ready; reuse them across restarts.

   Use racket-audio/resampler with signed 16-bit input/output, an explicit quality setting, and dithering disabled. Its source-rate argument must preserve the fractional PAL-clock/period ratio; verify that behavior in the backend spike. Drain the resampler and verify output duration within one output frame of the intended duration, trimming/padding only the conversion boundary when required. A synthetic impulse/tone fixture should catch startup delay and off-by-one lengths.

   The baseline conversion uses resampling without an added Amiga analog-filter model. Keep the raw samples so filtering can be added independently later. The audio worker applies the user master gain separately from the original fixed volume 64.

5. **Implement the exact game-level sound rules and an explicit clock mapping.**

   Requests use two overwriteable pending slots, foreground and interrupt. Mask the ID with $1F, reject values at least $12, and reject new requests when disabled. Rejection leaves earlier requests intact. Promotion selects foreground first, otherwise interrupt; it clears only the selected pending flag and retains the unselected request. Keep a promoted intent separate from the later command that fixes its pitch.

   There is one effects voice. A new programmed sound replaces the current one. Do not assign priorities such as cry-over-hit or shield-over-floor across different objects. The original scan's final retained request decides.

   Apply these event rules:

   | Event | Request and state change |
   | --- | --- |
   | Shield contact | Interrupt request $0B for kind 7, otherwise $0F; set deflection cooldown to 30 |
   | First body contact | Interrupt request $11; set both cooldowns to 50 |
   | Later body contact | Interrupt request $03; no new first-hit cooldown assignment |
   | Floor reflection | Only if the reflected, pre-damping vertical velocity is nonzero and both cooldowns are zero: set impact cooldown to 10 and request $03 |
   | Foreground reaction pose $2E | Set shared delayed ID to $0D and reload delayed count to 3 |
   | Foreground reaction pose $2A | Set shared delayed ID to $0E and reload delayed count to 3 |
   | Other reaction pose | Leave the shared delayed pair unchanged |

   Direct shield/body requests ignore cooldown checks. Their associated physical transitions and cooldown writes happen even when sound output is disabled. Repeated qualifying reaction-service calls reload 3; do not add a pose-change gate. Delayed expiry decrements a positive counter, requests its stored ID only on the 1-to-0 transition, and retains the ID afterward.

   Use the following fixed-clock integration order:

   ~~~text
   Each eligible 50 Hz application tick:
     increment an explicit master-tick byte modulo 256
     promote requests left by earlier work
     decrement positive deflection and impact cooldowns
     advance delayed count; expiry writes the interrupt request slot
     snapshot all four balls' contacts against published target geometry
     update physical slot 4 (detached shield), with no contact/count contribution
     for ball slots 3, 2, 1, 0:
       count an active slot before it can retire
       resolve saved shield/body contact unless flags contain $02
       advance motion; emit any floor request at the reflection point
       advance sprite phase
     run the spawner, unless hit or spawning has otherwise ended
     program this tick's previously promoted intent using current count/tick
     service the foreground fighter/shield presentation state once
     queue any qualifying reaction pose; publish geometry for the next tick
   ~~~

   This deliberately models one foreground service and one audio programming opportunity per logical tick. Original Copper/foreground interrupt interleavings are not cycle-emulated. Keep promotion and programming separate so later timing evidence can refine the mapping without rewriting request rules.

   Initialize published geometry before the first tick. For the normal held shield, input selection updates the geometry for the next publication. Record the resulting one-tick input/contact convention in the tests. Do not recompute contacts after each object's response: all four contacts refer to the same pre-motion snapshot.

   The master tick advances independently of rendering and continues during the finished screen so delayed requests and playback can finish. During the game's explicit pause, logical sound services pause. Reset the logical tick to zero on R for repeatable captures; this is the standalone game's restart convention. Do not add audio RNG calls or change the existing projectile RNG to implement pitch jitter.

   Test the pipeline with named ticks. A collision in tick T requests a sound after promotion, so its earliest programmed command is T+1. If foreground service queues delay 3 after tick T, services at T+1/T+2/T+3 produce counts 2/1/0; absent overwrites, the cry is promoted/programmed at T+4. A reload moves that schedule. A collision later in T+3 may overwrite the expired cry.

   Silent actions remain silent: entering the bonus, changing shield direction/row, ordinary score bookkeeping, successful completion, and the injected debug deflection. Sounds for music, fighting mode, or scenery are outside this effects pass.

6. **Complete the post-hit simulation and its presentation dependencies.**

   Use phases playing, recovering, draining, and finished. Keep the player-hit latch as a separate fact. A hit disables spawning and held-shield selection, while existing objects continue. Once the reaction sets its recovery flag, retain the final pose and continue draining balls.

   Preserve the four-ball vector and model slot 4 separately in the session. This avoids treating the shield as a fifth spawned/scored ball. Initialize its position, view, flags, and retained fixed-point fields from the original shield state. During held play it follows the selected pose. On the first hit set gravity to 36/256, floor integer to 127, Y velocity to -64/256, and X velocity to +64/256 for facing 0 or -64/256 for facing 1. Slot 4 has already been visited, so its falling motion first applies next tick.

   First-hit response also sets the colliding ball's Y velocity to zero and flags to $13. The sign bit of its X velocity XOR fighter facing selects index 0 or 1 of [$11, $12]. Save the hit-time fighter origin/facing and force that move. Later unhandled body contacts negate that ball's Y velocity, set flags to $13, and request $03 without relaunching the shield or restarting the reaction.

   Shield contact continues to win over body contact for a single ball, including against a detached shield. Both handled paths set flag $02, which suppresses further contact for that projectile's remaining lifetime. Remove the current global player-hit guard from contact collection/dispatch.

   The two original reaction streams are:

   | Move | Pose IDs, hexadecimal | Signed coarse-X deltas | Frame flags |
   | --- | --- | --- | --- |
   | $11 | 2C, 2D, 2E, 2F, 2F, 2F, 2F | 4, -2, 8, 4, 0, 0, 0 | 0, 0, 0, 0, 0, 0, $20 |
   | $12 | 28, 29, 2A, 2B, 2B, 2B, 2B | -6, -10, -4, -5, -1, 0, 0 | 0, 0, 0, 0, 0, 0, $20 |

   Load these from verified extracted tables. Implement the applicable cursor, facing, signed movement, byte wrapping, and position-bound rules from UpdateFighterAnimation. ForceFighterMove initializes cursors without replacing the visible pose; an animation-service call loads the next entry. In the proposed foreground phase, force the selected move and then perform the first update, matching the source's immediate entry into the drain loop. Subsequent foreground phases advance one entry until recovery is set. QueueBonusReactionSound runs after the animation visit, including a visit where animation has stopped.

   Extract the eight additional fighter poses, decimal 40..47, from the original packet data. Match the existing fighter palette, full sprite origin/padding, and mirroring convention. The source atlas's illustrative colors must not become runtime art. Verify a known existing pose through the same decoder before trusting the new ones.

   Extend CPU/GPU artwork loading and cleanup, visible-alpha masks, and fighter shadow tables for these poses. Use the same reaction origin and mirror transform for drawing, shadows, and collision masks. Preserve the existing #333333 shadow rendering. No shield shadow is introduced by this work.

   The cached seven held-pose collision screens cannot represent moving reaction art. Add a geometry-based screen builder with reusable buffers and a dirty-geometry key. Rebuild only when fighter pose/origin/facing or shield position/view changes. Keep 320x200 one-bit screens, the 12-row projectile test, and the original X eligibility gate. Extend mask extraction and its independent verifier for new poses without reclassifying visible-alpha masks as emulator RAM captures.

   Completion uses the original pre-motion count of ball slots 0..3. A ball retiring this tick remains counted until the next scan; the shield never contributes. End draining when that count reaches zero, even if a reaction or shield could otherwise continue. Do not require the cry to finish before reporting the result. Continue the sound services after gameplay finishes so pending/current audio is not cut off by that UI transition.

   The floor crossing calculation in the sound-design notes assumes the object is still active. The shared physics code at $BE5C retires the shield when its integer Y reaches 104 without a floor reflection. With zero initial Y fraction the normal shield retires silently after 22, 29, or 34 updates for starts at Y=74, 53, or 32. Test all seven starting poses. If an object reaches the floor in one update, apply the reflection test before the retirement check.

7. **Implement and measure the PCM backend before relying on it.**

   Use the direct PCM interface in [libao.rkt](/Users/soegaard/Dropbox/GitHub/racket-audio/libao.rkt). ao-open-pcm opens a device, ao-write-pcm! submits a complete PCM block, ao-close-pcm! releases it, and ao-pcm-prime-ms reports the startup buffer requirement.

   Require racket-audio/libao and racket-audio/resampler only in the worker/backend. Start the worker asynchronously when sound is enabled, prepare its bank, open the device, then report ready. Requests that occur during startup expire without playback. Retain prepared PCM and the device across rounds and ordinary mute toggles. Handle failed opens and thrown exceptions.

   Use 48 kHz, 16-bit mono, and 10 ms blocks (480 output frames). The worker schedules a continuous Core Audio stream with roughly 20–30 ms of native data ahead, including silence between effects. The direct API adds no software staging queue. Stereo fallback duplicates the mono samples. Keep effect playback single-voice.

   The inspected [async implementation](/Users/soegaard/Dropbox/GitHub/racket-audio/libao-async-ffi-racket.rkt:202) needs focused verification:

   - Its default staging duration is 350 ms.
   - needed-bytes takes the maximum of the configured block size and the submitted buffer size. Submitting an entire effect can create a long native playback call.
   - add retains a current staging element. A first full block and a final partial block need explicit coverage in the smoke test.
   - The playback thread can wait 150 ms on an empty queue while holding the clear mutex, then sleep another 50 ms.
   - Clearing queued data cannot retract a buffer already handed to the native device.
   - ao-close waits for its playback thread, so it must never run in a GUI callback.

   Test a single effect after idle, a sample shorter than one block, the final partial block, repeated replacements, clear while idle/playing, and shutdown while paused. If the library cannot flush/start/interrupt short PCM promptly, make a minimal, separately tested correction in racket-audio. Suitable corrections include an explicit staging flush or low-latency submission path, and removing blocking queue waits from the clear lock. Avoid reaching into private library structs from game code.

   Use a measured adapter contract: ordered small-block submission, bounded lookahead, replace/clear, gain, and close. Do not assume the async suffix means the call is immediate. A fake backend must be able to simulate slow initialization, a stalled device, and open/play/close failure.

   Playback commands carry a presentation generation and sequence number. Restart, mute, pause, capture entry, and close invalidate obsolete playback by changing that generation. Also give each worker instance its own identity: accept ready/error status only from the current worker. A restart during warm-up must still accept that same worker's eventual ready notification, while rejecting old playback commands. Replacing or closing a worker invalidates its status replies. Preserve the logical sound state according to the control rules below, independently of the presentation generation.

   For normal timer catch-up, run every logical sound step and record every request/promotion, then submit one batch. Derive intended presentation times from the current callback's monotonic time, remaining accumulator, and each tick's position in that batch. Rebase this mapping when the existing 100 ms catch-up cap discards wall time.

   Before feeding PCM, drain available control/batch messages. Apply commands in order and retain the voice that should currently be active. Advance its sample cursor by elapsed presentation time; if its end is already past, discard it. This prevents a delayed GUI callback from producing a rapid audible burst of stale effects. New replacement commands stop the previous voice; do not mix voices or replay a backlog.

   Treat software enqueue time, first native submission, and acoustic onset as different measurements. Target no more than 20 ms of software lookahead and, once ready, a p95 command-to-first-native-submission delay of at most 20 ms under an idle-device test. The deliberate logical one-tick delay is additional. Measure physical onset if a loopback recording is available; do not infer it from ao-play returning.

   Report backend failure once, asynchronously, and leave the game playable with audio marked unavailable. Do not retry or emit log output on every simulation tick.

8. **Wire controls and diagnostics with explicit behavior.**

   | Action | Sound model | Playback |
   | --- | --- | --- |
   | Startup | Enabled unless --mute is supplied, with empty requests and zero cooldowns | Warm up asynchronously with the game running |
   | M on | Enable requests; clear any old pending/delayed request | Start/warm if needed; play subsequent events after ready |
   | M off | Disable requests and clear pending/delayed request; preserve cooldown values and gameplay | Invalidate presentation generation and flush/stop the current voice |
   | R | New session, zero sound state/tick, resume play; retain user's sound/gain preference | New presentation generation; discard old play commands; retain the current worker and its warm-up/readiness state |
   | Pause | Freeze logical services and retain requests/cooldowns | Stop current voice and flush; resume accepts future events without replaying its old tail |
   | N single step while paused | Advance one full logical tick, including sound rules | Suppress live output |
   | S advance to spawn | Execute all required logical steps | Suppress live output and invalidate old presentation timing |
   | Capture/export | Keep deterministic logical behavior if the game is stepped | Suppress live output; do not create a backlog |
   | Close/render failure | Stop generating commands | Send shutdown; close in worker with bounded background cleanup |

   A supervisor outside the GUI eventspace should enforce the shutdown deadline, report a stalled worker once, and use Racket's supported place/custodian shutdown facilities if normal closure does not complete. Do not wait for device closure inside close-window! or interrupt the renderer's own resource cleanup.

   Clear old pending/delayed requests on mute transitions intentionally for predictable desktop controls. The original option only gates new requests; preserve that distinction in model tests and document this convenience behavior at the client/session boundary.

   Add optional --audio-trace PATH, with no changes to the default HUD. A bounded in-memory trace should record logical tick, event ordinal, source slot/context, effect ID, request/rejection/overwrite/promotion, cooldowns, delayed count, spawn count at programming, period, and generation. Worker events add receipt, stale-drop, replacement, and submission timestamps. Keep these phases distinct.

   Save traces outside the 50 Hz callback, use non-overwriting filenames, and let R begin a fresh session. Reuse the existing five-second trace-session workflow where practical; keep the existing --gui-events CSV format usable by its analyzer. Audio tracing must not introduce per-tick file I/O or synchronous worker queries.

9. **Implement in these reviewable milestones.**

   | Milestone | Deliverable | Exit check |
   | --- | --- | --- |
   | A. Playback feasibility | Small audio-smoke tool and backend adapter, initially using an existing sample; any necessary isolated racket-audio fix | First/short/last blocks play; replacement and clear are bounded; GUI/client work never waits for native operations |
   | B. Canonical assets | Six PCM files, manifest/extractor, sample conversion/cache, revised asset validation | All six hashes and programmed lengths match R66; every legal period has a correct duration |
   | C. Sound model | Deterministic request/cooldown/delay/programming module and tests | Exact event fixtures, overwrite cases, request gating, and 520 count/tick-residue pitch combinations pass |
   | D. Ordered simulation | Contact snapshot, per-slot contact/motion integration, session module, current three effects wired through worker | Existing no-contact physics baseline and collision oracle pass; scoring and normal shield controls work |
   | E. Hit/drain completion | Detached shield, eight reaction poses, masks/shadows, move streams, later hits and delayed cries | Both reactions, first shield landing, post-hit arbitration, and correct completion are covered |
   | F. Controls and delivery | M/R/pause/capture lifecycle, async errors, trace option, README launch/dependency documentation | Automated suite plus windowed/fullscreen/manual lifecycle checks pass; timings and fidelity boundary are recorded |

   Each milestone should leave the game launchable. The first three effects are an intermediate checkpoint. Completion of the task requires all six effects and their recovery/drain integration. Music playback and cycle-accurate Copper/Paula emulation can be separate work.

10. **Use these acceptance tests, including independent expected results.**

    In physics/ikplus-sound-tests.rkt:

    - Verify period values for all 65 spawn counts and eight tick residues, including n=0: 420..427, n=1: 418..425, n=64: 292..299. Change count after requesting and before programming; expect the new count.
    - Verify foreground priority, retention of the unselected interrupt request, last-writer wins within either context, masked IDs, rejected IDs, disabled-request retention, and the no-new-request case.
    - Queue after tick T and verify promotion timing T+1. Queue delayed count 3 after T and verify expiry T+3/programming T+4. Reload on a repeated qualifying pose and verify postponement.
    - Decrement cooldowns before new collisions: a counter of 1 becomes 0 and allows that tick's floor request; a newly assigned 10/30/50 is not decremented again in the assigning tick.
    - Verify direct shield/body sounds still request with nonzero cooldowns. Verify zero reflected velocity never requests a floor sound; test before damping so small nonzero velocities are not lost.
    - Model a first hit from slot 3 followed by a later body contact from slot 2 in the same scan: $03 replaces $11. Model delayed expiry followed by shield contact: the shield request wins.
    - Verify ordinary shield selection, entry, score award, completion, and debug-only deflection do not emit extra sounds.

    In session/reaction tests:

    - Use injected contact snapshots, avoiding dependence on alpha-mask approximations for scheduling tests.
    - Verify contacts are sampled once before movement; shield wins over body for the same ball; slots are processed 4,3,2,1,0 with contact then physics per ball.
    - Verify hit flags/cooldowns, stopped spawning, continuing world ticks, and continuing contacts for previously unhandled balls.
    - Exercise both X-velocity signs and both facings. Expect move $11 when sign XOR facing is zero and $12 when it is one.
    - Verify all seven entries of each reaction stream, original signed movement, terminal recovery flag, cry pose, and repeated-service behavior.
    - Verify falling-shield launch is first integrated next tick, its retirement is silent for all seven starting poses, and it does not delay ball-count completion.
    - Verify a ball retiring this tick remains counted until the next pass; no survival award follows a hit; deflection awards remain 100 and successful survival remains 5000.
    - Extend the collision verifier to dynamic fighter/shield geometry. Confirm new art, masks, and shadows share coordinates for both facings; existing poses remain unchanged.
    - Verify deterministic gameplay state and RNG results are identical with audio enabled, disabled, or a failed fake backend.

    In sample/backend/client tests:

    - Check hashes, exact signed conversion including -128/0/127, trimmed lengths, manifest uniqueness, and all prepared PCM durations.
    - Use a fake backend to assert one voice, small block sizes, bounded queueing, generation rejection, stale-command sample skipping, partial tails, and resource closure.
    - Simulate slow open/play/clear/close without blocking a client callback. Verify restart during warm-up accepts the current worker's ready reply and rejects old play commands. Verify close/replacement during warm-up rejects the retired worker's replies and releases its resources.
    - Repeated M/R/pause/resume cycles produce no old audio, no extra workers/devices, and no unbounded queue/memory growth.

    For the macOS smoke check, launch windowed and fullscreen with Diagnostics hidden. Enable sound with M. Exercise every effect with a deterministic diagnostic scenario or the smoke tool; rely on injected events for rare overlaps rather than hoping random play reaches them. Confirm later sounds cut off long clangs/cries and late-round pitch is higher.

    Compare audio-on/off GUI traces for matching deterministic inputs, using several five-second sessions. Record p95/max timer callback time, render gaps, catch-up bursts, and worker submission delays. The added GUI-side audio work should be below 1 ms p95 on this machine; investigate a reproducible regression rather than claiming success from a listener's impression alone. Verify R, buttons, pause, and close after a hit and during a deliberately stalled fake device.

11. **Use the matching Racket runtime and collections setup.**

    The checked local executables are:

    ~~~text
    /Users/soegaard/Dropbox/GitHub/racket/racket/bin/racket
    /Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco
    ~~~

    Keep the development Skia and racket-audio collections available without moving either repository. A temporary collection root with both symlinks and a trailing colon in PLTCOLLECTS preserves ordinary collection lookup:

    ~~~sh
    IKPLUS_GAME=/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game
    IKPLUS_RACKET=/Users/soegaard/Dropbox/GitHub/racket/racket/bin/racket
    IKPLUS_RACO=/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco
    IKPLUS_COLLECTS="$(mktemp -d /private/tmp/ikplus-audio-collects.XXXXXX)"
    ln -s /Users/soegaard/Dropbox/GitHub/skia-for-racket "$IKPLUS_COLLECTS/skia"
    ln -s /Users/soegaard/Dropbox/GitHub/racket-audio "$IKPLUS_COLLECTS/racket-audio"
    export PLTCOLLECTS="$IKPLUS_COLLECTS:"
    cd "$IKPLUS_GAME"
    "$IKPLUS_RACKET" --version
    ~~~

    Check package requirements and native loading with this runtime. The selected backend needs libao and the chosen resampler needs libsoxr, plus the Racket packages required by those modules. A symlink supplies collection resolution; it does not install missing Racket/native dependencies. Keep native requires lazy enough that a muted game and the device-free tests can still run without them.

    After the new files exist, run:

    ~~~sh
    "$IKPLUS_RACO" test \
      physics/ikplus-ball-tests.rkt \
      physics/ikplus-shield-tests.rkt \
      physics/ikplus-bonus-score-tests.rkt \
      physics/ikplus-shadows.rkt \
      physics/ikplus-sound-tests.rkt \
      physics/ikplus-bonus-session-tests.rkt \
      physics/ikplus-hit-reaction-tests.rkt \
      audio/sample-bank-tests.rkt \
      audio/effects-engine-tests.rkt
    python3 physics/verify_retail_collision_buffers.py
    python3 validate.py
    ~~~

    Existing Python validation uses Pillow and includes some source-text assertions. Update assertions made obsolete by the intentional audio/session refactor while retaining their behavioral coverage; do not treat a delimiter/text check as a replacement for Racket tests.

    Use the existing launch flags for manual verification:

    ~~~sh
    "$IKPLUS_RACKET" main.rkt --renderer gpu --backend metal \
      --gui-events windowed-audio-events.csv
    "$IKPLUS_RACKET" main.rkt --renderer gpu --backend metal --fullscreen \
      --gui-events fullscreen-audio-events.csv
    ~~~

    Run those GUI sessions one at a time and retain the collection root until they exit. Add --audio-trace with distinct output filenames. Use --mute for an audio-off baseline.

    The implementation handoff is complete when all milestones are done, the game and any racket-audio changes are identified separately, the tests and real-device measurements are recorded, and remaining fidelity limits are stated precisely. Report native submission measurements separately from any actual acoustic measurement. Include a reproducible launch command and the six-effect diagnostic scenario in the updated README.
