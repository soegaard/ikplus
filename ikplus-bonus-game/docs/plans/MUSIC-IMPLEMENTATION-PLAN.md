**IK+ original Amiga music implementation plan**

**Port design update, 14 November 2026:** The game now has a separate fifth
software voice for effects. All four music voices continue playing during a
hit, and effects are mixed into both stereo sides. The AUD3 borrowing,
dummy-register, release-state, and fixed-side effect instructions below
describe the earlier hardware-faithful proposal; they are superseded for
the Racket port. The original Amiga source analysis remains valid.

Add the original four-voice Amiga music to the Racket/Skia bonus game using the existing racket-audio PCM output. Reproduce the score, instruments, envelopes, pitch changes, and channel-3 sharing with effects. Preserve same-tick shield sounds and responsive controls. Keep the normal playback reserve small and use upcoming music to cover restart garbage collection.

This is a handoff for the implementation worker, prepared on 14 November 2026. Implement the phases below in order. Start with a standalone renderer and deterministic tests, then integrate the live worker. The product behavior and scheduling choices below are the decisions for this port. Original instruction semantics come from the linked R66 sources. Hardware filtering and cycle-level DMA timing require separate reference validation.

1. **Establish the current baseline and preserve ongoing work.**

   Work in [the current bonus game](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game). The repository is [ikplus](/Users/soegaard/Dropbox/GitHub/ikplus), and the companion library is [racket-audio](/Users/soegaard/Dropbox/GitHub/racket-audio). Historical copies under old-files and skia-for-racket are not implementation targets.

   The inspected IK+ HEAD is aa7b9f6152d7ac456d2363dc349de28aebd79869. There are important uncommitted changes in the game, including same-tick shield promotion and restart silence prefill. Implement against the working tree. The modified top-level .gitignore and untracked amiga directory belong to the existing work and must be preserved. The inspected racket-audio HEAD is 7acb2ccd00db5dc9de12aa2f30d228bbe6b0d1c4, with a clean working tree. Recheck both repositories before editing.

   The earlier [sound effects plan](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/SOUND-IMPLEMENTATION-PLAN.md) describes the original implementation task. Its next-tick shield timing and older integration points have been superseded by the current code. Do not reimplement those older choices.

   Preserve the arrow-key shield controls, physics, contact ordering, scoring, original effects, hidden-by-default Diagnostics, and opt-in traces. Keep sound enabled by default with master gain 0.25. Do not reintroduce E/D/C or K/L controls. Missing audio support must leave the game playable.

   Before editing, save the current test results and a repeatable effects-only trace with the current native libraries. Include shield hits, effect replacement, and repeated R restarts. These are the performance and sound-effect baselines. Do not treat older measurements from another executable as a fresh comparison.

2. **Read these source contracts and use their machine-readable evidence.**

   | Reference | Purpose |
   | --- | --- |
   | [music-and-sound.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/music-and-sound.md) | Overall service order and effects/music sharing |
   | [music-data.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/music-data.md) and [music-data.json](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/music-data.json) | Initial records, lists, referenced events, descriptors, envelopes, sample ranges and hashes |
   | [music-runtime-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/music-runtime-contracts.md) and [music-runtime-contracts.json](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/music-runtime-contracts.json) | Execution order, arithmetic, handback, fixtures, complete-cycle counts and final states |
   | [music-layout.json](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/music-layout.json) | Physical records, including entries outside the loaded sequences |
   | [music-reachability.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/music-reachability.md) | Commands actually reached by the shipped data |
   | [effect-runtime-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/effect-runtime-contracts.md) | AUD3 takeover, programming and release |
   | [ikplus.asm](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm) | Authoritative instructions and raw data |
   | [PCM API documentation](/Users/soegaard/Dropbox/GitHub/racket-audio/scrbl/libao.scrbl) and [resampler implementation](/Users/soegaard/Dropbox/GitHub/racket-audio/resampler.rkt) | Actual available library APIs and buffer ownership |

   Stable assembly anchors are ServiceMusicTick at $133C, EnableMusicPlayback at $13BE, StepAllMusicChannels at $D284, StepMusicChannel at $D308, ZeroMusicEnvelope at $D4C2, and the command table at $D4EE. The four voice records start at $D5D4, $D612, $D650, and $D68E. Audio3StopSample is at $12C6 and StopCompletedAudio3Effect is at $1300.

   The source bundle contains catalogs whose documentation links to analyzer scripts absent from this lean distribution. In particular, do not make implementation or CI depend on the missing analyze-music-runtime-contracts.py or analyze-music-reachability.py. The retained JSON fixtures can be consumed directly. The present layout/field tools are additional cross-checks when their required input image is available.

3. **Use one audio place with separately testable components.**

   Keep the existing supervisor, place, and PCM device. Extend [effects-engine.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/effects-engine.rkt), [effects-worker.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/effects-worker.rkt), and [protocol.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/protocol.rkt). Their filenames can remain during this change. Preserve existing effect-facing entry points while adding audio controls and restart operations.

   Proposed new files and responsibilities are below. Names can change if the separation and tests remain clear.

   | New file | Responsibility |
   | --- | --- |
   | /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/extract-retail-music.py | Deterministic source/image extraction and validation |
   | /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/music-bank.rkt | Load, validate and compile immutable music assets into addressable data |
   | /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/music-sequencer.rkt | Four original software voice records and ordered register writes |
   | /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/paula-voice.rkt | Register state, DMA/sample cursor, reloads and sample phase |
   | /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/music-mixer.rkt | Advance the audio timeline, arbitrate AUD3, mix and encode PCM |
   | /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/tools/music-smoke.rkt | Offline WAV, solo voices, scripted effects and bounded live playback |
   | /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/tools/test-retail-music.py | Source extraction, symbolic pointer and manifest tests |
   | /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/music-bank-tests.rkt | Asset validation and malformed input |
   | /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/music-sequencer-tests.rkt | Interpreter contracts and full-cycle checks |
   | /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/paula-voice-tests.rkt | Playback phase, reloads and arithmetic |
   | /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/music-mixer-tests.rkt | Mixing, timing, transport and effect handoff |

   The sequencer has no GUI, native library, file-writing, or wall-clock dependency. It accepts a music state and an ordered write sink. The test sink records writes, while the live sink updates the channel model directly without allocating an event list every tick. Provide a stable state snapshot/serialization operation for fixtures.

   The mixer accepts an explicit output-frame interval and writes into a caller-owned buffer. Tests inject effect events at exact frame positions. The worker translates live monotonic deadlines into these positions. All device writes, asset preparation and PCM generation remain outside the GUI eventspace.

4. **Extract a self-contained music bank.**

   Extend [tools/retail_data.py](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/tools/retail_data.py) carefully. Its current number reader handles numeric DC/DS rows only. Music states and lists contain symbolic operands such as MusicBootstrapEvent and MusicChannel0PatternList. A direct call to the existing reader across those rows will fail.

   Add an explicit symbol-resolution facility. Build the required symbol map from maintained source/annotation addresses and verify the selected labels against addressed listing rows. Accept only the literal and symbolic expressions actually needed by the selected data. Reject unresolved symbols, unknown syntax, gaps and overlaps. Do not evaluate assembly expressions as Python. Retain tests proving that the six existing effect extractions remain byte-identical.

   Implement extractor options --source, --catalog, --output, --check, and an alternative --image input. Default to the sibling R66 source and catalogs. With --image, require a 362,496-byte image with SHA-256 009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d. Convert runtime addresses to image offsets by subtracting $600. With --source, record its own hash and verify selected ranges against catalog hashes. Do not claim to have verified the complete executable hash from selected data alone.

   Put runtime assets beneath /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/assets/music/. Use a versioned manifest and a packed binary blob with an explicit list of runtime-address segments and blob offsets. Include the initial states/bootstrap, lists, event records, descriptors, envelopes, sample ranges, ZeroMusicEnvelope, and the four bytes at Audio3StopSample. A compact segmented image avoids packaging executable code merely to retain original addresses.

   Each segment needs its address, byte count, blob offset, role and SHA-256. Record source/catalog hashes, reference-image identity, encoding, PAL sample clock 3,546,895 Hz, and the requested descriptor lengths separately from stored segment lengths. The loader validates hashes, segment bounds, overlaps, pointers and descriptor extents before reporting music ready. It must not open the Amiga research checkout at runtime.

   Preserve bytes at and immediately before odd sample addresses. For a requested range starting at A with N bytes, retain [A & ~1, A + N). This allows both the literal catalog range to be hashed and the aligned hardware fetch to be modeled. Several descriptors contain odd addresses, including $13527, $135A7, $1375F, $141A5 and $14905. Keep literal pointer values in sequencer traces. Apply alignment in the hardware-facing channel layer. WinUAE's AUDxLCL implementation also masks the low address bit. [Paula register implementation](https://raw.githubusercontent.com/tonioni/WinUAE/master/audio.cpp)

   The loaded score must resolve four lists with 1,048 nonzero pointers, 79 distinct referenced pattern entry points, 15 referenced descriptors, 18 referenced envelopes, and 11 referenced sample addresses. Physical regions contain additional unlisted records. Preserve them if extracting a contiguous data segment, but do not add them to the played order. Preserve shared tails and differing lengths at one sample address.

   Completion check for this phase is reproducible extraction, an unchanged six-effect bank, rejection of a corrupted blob or pointer, and successful loading without the source checkout present.

5. **Port the original interpreter with explicit integer semantics.**

   Represent all 24 fields of each 62-byte voice record and initialize them from the extracted bytes. Use unsigned 16-bit wrap where the assembly writes words, signed byte comparison for the skip gate, and the original cursor rules. The +62 to +60 copy crosses into the following record or bootstrap sentinel. Preserve it for state comparisons while leaving its purpose unresolved.

   For each eligible service, visit voices 0, 1, 2, 3. A bypass word skips all work. Otherwise use the priority below.

   | Entry state | Required action |
   | --- | --- |
   | Remaining duration 0 | Decode until a timed event or command-return ends the call |
   | Remaining duration 1 | Finish first, clear DMA if required by sample mode, decrement, then update pitch/envelope |
   | Other duration with phase 3 | Write loop address/length, set phase 1, decrement, then update pitch/envelope |
   | Other duration/phase | Decrement, then update pitch/envelope |

   A note stores encoded duration minus one, writes its period, performs the mode-specific attack/DMA work and applies its first envelope value. Onset does not run an ordinary pitch-update pass. A rest also consumes its first unit, writes volume zero and selects ZeroMusicEnvelope without automatically clearing DMA, phase, slide or modulation. A new note retains slide delay and modulation countdown according to the original instructions.

   Implement command byte offsets $00, $04, $08, $0C, $10, $14, $18, $1C, $20, $24 and $28. Invalid offsets must fail safely. The shipped score does not reach $00, $18, $24 or $28, but synthetic fixtures should establish their behavior. For the CIA-bit commands, retain a virtual filter-control bit and emit a trace entry. They introduce no OS hardware access.

   Command $00 returns without committing the temporary event cursor. A zero list pointer reloads the saved list start, and the following longword-one trailer is not a repeat counter. Set a generous bounded decoder guard, such as 512 events per service, so malformed assets cannot hang the audio place. The catalog's maximum observed chain is seven event words.

   Apply slide, modulation, then envelope in that order. Slide uses word wrap before unsigned comparisons, with asymmetric equality for addition and subtraction. Envelope $00FF holds the preceding value and cursor. Compute the written volume word as (((envelope * scale) & $FFFF) >> 4) & $7F. Default MusicVolumeScale is 15, yielding music volume words at most 60 for the shipped envelopes. Interpret hardware bit 6 as maximum volume, separately from this written-word calculation.

   Startup uses TimingAdjustment = 0, MusicPlaybackEnabled = 1 and MusicVolumeScale = 15. Implement the skip gate for tests but leave it inactive in the normal port. Startup clears TimingAdjustment and no nonzero producer is established by R66. The optional 5-of-6 gate is not a reason to slow normal music to approximately 41.7 Hz.

   Check one complete cycle plus the next onset against catalog_checks.cycles in music-runtime-contracts.json. Each voice has 22,848 service units in its list cycle and 22,849 modeled calls including the next onset. Compare final_state_hex, timed-event counts and write/path counts. Compare trace hashes only if the original canonical serialization has been established. Equal list lengths do not prove that every mutable field or the PCM waveform repeats from its initial value.

6. **Implement the Paula playback layer and deterministic PCM rendering.**

   A software music voice and a hardware playback channel are different states. The channel needs programmed location/length/period/volume, current fetch position, remaining data, DMA state, held sample, and fractional sample timing. A register write must not reconstruct all of these fields from the music record.

   Preserve the current playback cursor across period changes. Keep programmed reload location/length separate from the currently playing block. A phase-3 software service writes future loop parameters. The actual sample boundary determines when reload uses them. Enabling DMA on an already enabled channel must not unconditionally restart its sample. Define start/stop/reload behavior against the hardware reference and retain synthetic fixtures for the chosen rendering model. [Audio hardware reference](https://www.theflatnet.de/pub/cbm/amiga/AmigaDevDocs/hard_5.html)

   Use signed 8-bit sample values with original amplitudes and a period-controlled clock. The initial renderer can integrate each held sample over an output-frame interval rather than rounding a new source index independently for every block. This preserves phase and avoids block-boundary discontinuities. It is a digital sample renderer, with analog filter matching handled separately.

   Use an integer clock accumulator. For example, express time in units of 1/48,000 of a Paula clock. One 48 kHz output frame spans 3,546,895 such units, while a sample period spans period * 48,000 units. Retain the countdown between writes and blocks. This avoids cumulative rounding drift and allocation of arbitrary rational values in the hot loop. A later period write changes subsequent timing without resetting the sample address or discarding the current countdown.

   Split rendering at music services, effect starts/ends, sample transitions and explicit controls. Support arbitrary caller block lengths so splitting one interval into 1, 127, 480 or 960-frame pieces produces the same PCM and state. Do not assume a service always falls exactly between worker blocks.

   Invalid pointers and impossible unsupported states must produce a controlled music failure, never an out-of-bounds read or an infinite loop. DMA-off channels produce no contribution in this port. Verify special values such as zero length and period behavior using hardware evidence before claiming general Paula emulation. The original stop sequence's period 1 is harmless while DMA is disabled and must not trigger a renderer division by zero or a runaway loop.

   Keep hardware timing refinements and analog filtering behind the channel/rendering boundary. Before enabling any filter, establish the intended machine/filter state and compare with a reference capture. In particular, Audio3StopSample contains $80808080, not zero-valued PCM. Preserve those bytes and test the subsequent DMA behavior. Any DC-blocking or low-pass stage must be explicit and maintain filter history across blocks. Do not silently replace this sample with zeros or filter each note independently.

7. **Keep the existing effects and implement channel-3 ownership.**

   Preserve [sample-bank.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/sample-bank.rkt), its 816 prepared libsoxr conversions, exact effect periods, original volumes, effect replacement and lateness handling. The game model remains responsible for choosing effects. The music sequencer must not generate bonus effects or reschedule a same-tick shield sound onto the following tick.

   The existing prepared effect PCM can supply channel 3 while an effect is active. Retain a matching hardware register model for takeover and release so the music renderer sees the same channel state when ownership changes. This preserves the established effects' PCM while adding music. Full Copper/interrupt cycle emulation is outside this integration.

   On an accepted effect start, replace the prior effect, clear/overwrite channel-3 playback state as required by takeover, and mark it owned by effects before a coincident music service. Continue servicing software music voice 3. Redirect its address, length, period and volume writes to the dummy register state. Its DMA set/clear masks are $8200 and $0000 while borrowed, so they do not change channel 3. Voices 0 through 2 continue normally.

   When the prepared clip ends, release ownership at that exact output-frame boundary. Mirror the original stop state: AUD3 DMA off, period 1, location $12C6, length one word, and retained volume. Abort/reset follows a documented equivalent stop boundary. Do not restore the music dummy register values, saved pre-effect sample position or a parallel music PCM stem. Subsequent music instructions decide when the channel becomes audible again.

   A phase-1 continuation may write only volume and leave DMA off. A phase-3 continuation can program loop data without enabling DMA. A later note can enable DMA without reloading a direct-mode descriptor. These cases are the reason a simple fade-out/fade-in of the fourth soundtrack stem is insufficient.

   The port uses exhaustion of its verified effect clip as the release boundary. Record that this preserves the current effects' duration and does not emulate every original Copper/AUD3 interrupt interleaving. Test effects beginning and ending before onset, during attack, during loop, at note finish, and during rest. A borrowed voice's software sequence must match an unborrowed voice under the same service calls.

8. **Mix stereo with predictable gain and one output device.**

   Update [pcm-backend.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/pcm-backend.rkt) to request stereo first. It currently requests mono and duplicates mono frames only as a fallback, which cannot carry the four voices' stereo separation. If stereo fails and mono opens, explicitly downmix the stereo result by averaging left/right. Report the actual channel count.

   Use the conventional hardware pairing of voices 0 and 3 on one side and 1 and 2 on the other. Verify the left/right assignment with a solo-channel reference and the corrected hardware-manual page before locking the stereo fixture. Some online transcriptions reverse the labels. The intended default is 0/3 left and 1/2 right. Effects therefore use channel 3's fixed side, independent of ball position. This deliberately changes the present centered effects output. [Corrected stereo assignment](https://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/node00D9.html)

   Mix with wide accumulators. Convert music samples to signed 16-bit scale, apply their emulated volume, then the separate user music gain. Apply the existing effect gain/volume convention to the effect contribution. Add the two channels on each stereo side, apply master gain once, round and saturate to signed 16-bit. Default master gain 0.25 and music gain 1 leave headroom even with two full-scale voices on one side. Preserve the current per-effect amplitude on its output side at the default gain. At high user gains, count clipping and saturate rather than wrapping. Do not normalize individual samples or notes.

   The live block is 480 stereo frames, 1,920 bytes, representing 10 ms. Reuse output buffers and bounded working storage. Expose block-render time and clipped-frame counts only through opt-in diagnostics. Do not add a second libao stream for music or route it through the library's general queued music player.

   Keep the existing ao-open-pcm, ao-write-pcm!, ao-close-pcm!, ao-pcm-driver and ao-pcm-prime-ms API. The current resampler wrapper has no exposed variable-rate setter or caller-supplied output-buffer API. Do not design around either capability. No companion-library change is required for the initial renderer. Keep any later library work isolated and justified by measurements.

9. **Extend the protocol without losing effects or restart barriers.**

   Keep place messages serializable. Native handles, channels' mutable playback state, asset buffers and mixer state remain owned by the audio place. The GUI publishes desired controls and effect intents through the existing supervisor.

   | State/message field | Required rule |
   | --- | --- |
   | Control revision | Monotonic identifier for master mute/gain, music enable/gain, pause and capture state |
   | Effect generation | Increment on round reset/clear, independent of the song's sequence state |
   | Effect sequence | Deduplicate commands within and across control updates |
   | Latest effect command | Retain when changing an unrelated gain or music option |
   | Music transport | Persist enable state and position across effect resets |
   | Restart request ID and phase | Preserve until explicitly acknowledged, completed or cancelled |
   | Worker status | Report device readiness, music availability and failures separately |
   | Output trace | Carry intended frame, native submission time and generation/request ID where applicable |

   Ordinary configuration remains coalesced with at most one unacknowledged desired-state message. A restart barrier must survive later volume/trace updates. Implement it as retained desired state or a separately bounded control transaction, never as an optional field that an unrelated publish silently clears. Deduplicate acknowledgments and ignore stale generations/request IDs.

   Add operations equivalent to audio-configure!, audio-prepare-restart!, audio-after-restart-gc! and audio-cancel-restart!. Keep ordinary calls nonblocking. Return completion events or reports through the supervisor so the GUI can arrange queue-callback work. No audio-place callback may directly touch a GUI object.

   A malformed music bank or sequencer fault should disable music and report it once while preserving the existing effects path when usable. A device failure disables output and leaves gameplay running. Close during loading, reserve preparation or a blocked write must remain bounded using the existing shutdown supervision.

10. **Use an audio timeline with a small normal playback reserve.**

   Maintain separate output-frame, active-music-frame and music-service counters. A frame sent as pause silence advances the output clock but not music phase. Ordinary master mute can still advance the music timeline. A music service occurs before the first sample of its interval, every 960 active frames at 48 kHz. The app's fixed 50 Hz convention is a deliberate port timing choice, not a measured cycle-exact PAL VBlank rate.

   Keep deadline pacing from the existing worker, including native startup priming. On macOS, the device has 180 ms capacity but normal playback should remain near the existing 20–30 ms estimated reserve. Capacity is not an instruction to keep 180 ms queued. Begin the song at its initial state after startup priming, and define that first music frame as frame zero.

   Convert an accepted effect's monotonic due time to the earliest still-renderable output frame, splitting a block if the deadline falls inside it. Keep the existing policy that lateness up to 30 ms preserves the transient and a substantial stall skips the expired prefix or discards an already expired clip. Never insert another 20 ms wait for a music tick. Trace late-event adjustments explicitly.

   Once a music block has been committed to libao it cannot be rewritten to insert a later-arriving hit. Limit ahead-of-time work to the normal small reserve and account for that reserve in latency reports. The current backend does not expose actual speaker time or precise hardware queue occupancy. Keep submitted-through/depth calculations labeled as estimates. Measure command-to-submit timing separately from physical output latency.

   Bound control-message draining so a flood cannot starve PCM production. Do not catch up by submitting a large backlog of obsolete audio. If a stall exhausts the reserve, report a suspected starvation/timing discontinuity and resume from the next unsubmitted musical frame with normal pacing. Do not claim a starvation count from estimates alone. Racket GC can stop the feeder despite its separate place, so this design does not promise immunity to arbitrary collections during play.

   On other libao drivers, prime-ms = 0 does not mean unlimited safe prefill. Preserve backend-specific pacing and test continuous music even when no effect is active. Do not apply macOS queue assumptions to Windows or Linux without measurement.

11. **Replace restart silence with an acknowledged music reserve.**

   R must preserve the song while clearing old-round effects. Implement an explicit GUI restart transaction with states running, preparing-reserve, collecting, draining-reserve, and running again. Store a monotonically increasing request ID. Repeated R presses while one transaction is pending should coalesce into that pending restart, rather than allocating multiple rounds or stacking reserves.

   Use this sequence.

   1. Mark simulation advancement suspended for restart, while allowing the window to repaint and process controls. Increment the effect generation and clear pending/active effects. If tracing is enabled, create the new trace session now so it can retain reserve/GC/drain events. Request reserve preparation with the current request ID and a short deadline.
   2. The worker verifies the request is still current. On a capable macOS stream, render upcoming music using the same live sequencer/channel state and fill the native queue to approximately 160 ms, bounded below device capacity. Use zeros only for routes that are actually muted. Do not mix old-round effects into the reserve.
   3. Acknowledge preparation only after the native write has accepted those frames. Include the request ID, estimated submitted-through time and whether coverage was available. Rendering the reserve advances the music state exactly once. The acknowledgement must not merely mean that a request was received.
   4. In the matching GUI callback, build/reset the round state and run the explicit full collect-garbage. This puts the reserve before the restart's substantial allocations and collection. Preserve the current audio assets and place. If preparation times out, follow a bounded fallback and report that the restart lacked coverage.
   5. After collection, send the matching completion phase. Keep simulation suspended while excess queued music drains. The worker continues pacing music, and reports normal depth once the estimate is back at the normal threshold, approximately 30 ms, with no reserve write outstanding.
   6. In the matching GUI callback, reset the gameplay timing origin and timing diagnostics, arm trace autosave for five seconds of the new round, and resume simulation. Retain the trace's restart prelude. Music continues at its current position. New shield events now encounter normal queue depth.

   The GUI must not sleep while waiting for the reserve to drain. Schedule the next phase through events and callbacks. The full GC itself can still pause GUI execution. The reserve protects audio during that known pause.

   Define cancel/timeout/close handling for every phase. A stale prepared/drained reply must not run GC, reset clocks or restart gameplay after a newer state or close. Pause during restart should be retained as the desired final paused state. A mute request should zero future frames promptly, but already accepted reserve PCM can remain audible until consumed. Document that bounded tail. The backend currently has no operation to remove accepted PCM.

   Prefer the existing 100 ms reserve-preparation deadline and bounded shutdown behavior as initial values, then measure. Use a bounded drain deadline based on the reserve/capacity plus a margin. If a timed-out reserve write may still be in flight, invalidate the transaction, disable output and shut down that worker through bounded supervision before accepting new effects there. A timeout must not silently leave a large late reserve ahead of new hits. Resume the game even if audio shutdown is still pending. Do not fill successive reserves or reopen the device repeatedly in an automatic retry loop.

   Platforms without a verified prefill capability should acknowledge that coverage is unavailable and proceed through a bounded restart. Report those tests separately. Do not silently grow the steady-state queue to compensate.

12. **Implement the player-facing controls and lifecycle.**

   | Action | Required behavior |
   | --- | --- |
   | Normal launch | Master enabled, music enabled, master gain 0.25, music gain 1, Diagnostics hidden |
   | --mute | Start silently and defer live device startup until audio is first enabled |
   | M | Master mute/unmute, clear active effects and gate new effect output using the existing sound-model control; an already started music timeline continues silently |
   | F3 and a Diagnostics music control | Disable/enable music independently of effects |
   | Music disabled | Freeze sequencer service and disable music-owned channel DMA while preserving sequence records; effects keep using AUD3 |
   | Music enabled again | Resume retained sequence state through normal writes, without reconstructing the initial song or forcibly replaying a saved sample |
   | P/Space | Clear effects and freeze music service/sample phase after the control boundary; resume retained music position |
   | R | Restart round through the reserve transaction, preserving music position |
   | Finished bonus screen | Let music and outstanding effects continue |
   | Capture or manual stepping | Suppress live output; freeze music for deterministic capture/stepping, restore prior desired transport afterward |
   | Window close | Cancel restart transactions, shut down output and close the device once |

   If audio starts for the first time after --mute, start the music at its initial state. If a worker already exists, M preserves its song position. This is an explicit standalone-game convention. Music-off behavior follows retained sequence state; pause preserves the renderer's position for debugging.

   Add --no-music and --music-gain, validating music gain in 0..1. Retain --audio-gain and --mute. F3 is available in the inspected key map, but recheck before binding it. Update [main.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt) so master audio, music preference and capture suppression are separate values. The existing sounds? flag is currently doing effects-specific work and cannot alone represent the new controls.

   Suppress music in every existing capture entry point, not only initial command-line capture. Resume on exit without replaying queued capture-time effects. Start the engine when music is enabled even if no ball has spawned. Keep new implementation counters in Diagnostics or opt-in traces, with no new gameplay overlay.

13. **Build an offline renderer before live integration.**

   The proposed music-smoke tool should accept --wav, --seconds or --ticks, --solo 0..3, --trace, --effect-script and --live. Reject conflicting duration/output modes and refuse accidental output overwrite. A scripted effect file provides output-frame positions, IDs, periods and volumes so handoff tests are independent of GUI timing.

   Use the same bank, sequencer, channel renderer and mixer as the live worker. Offline mode advances explicit frame counts as fast as possible. It must not wait on timers or create a GUI window. It can use racket-audio's WAV PCM sink for file output, while pure renderer tests use a memory/fake sink and load no native libraries.

   Produce a 30-second stereo WAV, four short solo excerpts, a trace through the first full list cycle plus next onset, and several short effect-handoff excerpts. Stream output and traces so a full-cycle check does not require retaining an entire soundtrack in memory. Add an offset/seek option only if needed for comparison, implemented by deterministically advancing state rather than inventing a fresh state at a pattern pointer.

   Compare the standalone result with a controlled original-game or trustworthy emulator capture. Record game region, service cadence, filter configuration, stereo routing, speed controls and music start state. Compare note/event timing and pitch before using waveform differences to judge filters. The source bundle's catalogs are interpreter evidence, not an independently recorded soundtrack. If an external capture is unavailable, complete the deterministic checks and report the remaining fidelity comparison explicitly.

14. **Use this validation matrix.**

   | Layer | Required checks |
   | --- | --- |
   | Extraction | All counts/hashes, symbolic pointers, big-endian rows, shared tails, odd-address guard bytes, damaged manifests, no change to six effect samples |
   | Interpreter | All commands, initial bootstrap, bypass, skip/enable ordering, durations 0/1/2, finish-before-loop, 16-bit slide wrap/equality, retained modulation delays, envelope hold/rescale, rests, cursor commitment, command guard |
   | Catalog replay | Each voice through 22,849 calls, final 62-byte state, timed counts, write/path counts, borrowed voice-3 state equivalence; continue beyond a wrap without reinitializing |
   | Channel playback | Signed samples, zero sample, aligned fetches, current/reload separation, phase-preserving pitch, volume interpretation, DMA transitions, safe stop state, invalid pointer handling |
   | Mixer | Stereo impulses/solo channels, exact gain, high-gain saturation, mono fallback, block-partition invariance, service and effect boundaries inside a block |
   | Ownership | Effect replacement, expired effect, takeover/return at attack/loop/rest/onset/finish, no automatic sample restore, unaffected voices 0–2 |
   | Protocol | Revisions/generations, coalesced gain plus effect, retained restart request, duplicate/stale acknowledgments, close/loading/device failures, bounded message draining |
   | Restart | Nonzero upcoming music in reserve, acknowledgement after write, advance exactly once, no simulation before normal depth, repeated R, mute/pause/close races, timeout fallback |
   | Gameplay regression | Existing physics, collision, score, sound, recovery, shadow, and same-tick shield tests |
   | Live | Music-only, effects-only and mixed playback, finished screen, pause/unmute, window/fullscreen transitions, ordinary GC and repeated restart GC |

   Extend [effects-engine-tests.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/effects-engine-tests.rkt) instead of discarding its fake-device failure coverage. Its restart fixture currently requires a zero-filled reserve. Retain that expectation for muted/no-music playback and add a known music waveform for the music-enabled case. Inject a clock and observable queue-depth model so restart ordering tests do not depend on long sleeps or fragile wall-clock thresholds.

   With matching settings on the same host, compare effects-only and mixed command-to-first-submit distributions. The target is no additional music-tick delay and no more than one 10 ms block of scheduling regression at p95. Trace software stages rather than equating submission with speaker output. Separately measure or clearly leave unmeasured the physical output latency.

   Measure each 10 ms block's rendering work separately from libao write blocking. Initial engineering targets are p95 below 2 ms and p99 below 5 ms on the development Mac after warm-up, with no sustained deadline misses. These are acceptance targets to measure, not existing results. Record allocations and GC activity over at least two score cycles using bounded traces. Warm assets once and confirm R does not prepare the 816 effects again or accumulate music/worker state.

   Repeat at least 20 R restarts with music audible and native underrun instrumentation when available. Require no restart-window underruns within the measured reserve coverage and no audible music gaps introduced by silence padding. Also run a collection longer than the reserve in a controlled test to verify a bounded, reported failure rather than claiming impossible protection. If only estimated queue timing is available, report estimated starvation separately from a native underrun count.

   Establish macOS behavior first. Windows/Linux output uses racket-audio's platform drivers, but their buffer/GC behavior remains a separate validation task. Do not describe those platforms as tested after only a macOS run.

15. **Use the matching Racket and a fresh collection setup.**

   The current development executables are /Users/soegaard/Dropbox/GitHub/racket/racket/bin/racket and /Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco. For checks from a fresh shell, use an isolated collections directory rather than depending on a temporary path from a previous chat.

   ~~~sh
   cd /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game
   ikplus_music_collects=$(mktemp -d /private/tmp/ikplus-music-collects.XXXXXX)
   ln -s /Users/soegaard/Dropbox/GitHub/skia-for-racket "$ikplus_music_collects/skia"
   ln -s /Users/soegaard/Dropbox/GitHub/racket-audio "$ikplus_music_collects/racket-audio"
   export PLTCOLLECTS="$ikplus_music_collects:"
   ikplus_racket=/Users/soegaard/Dropbox/GitHub/racket/racket/bin/racket
   ikplus_raco=/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco
   ~~~

   Once the proposed files/options exist, run these checks. The existing installed package dependencies are described in the current game README. Rebuild dependent modules after changing exports to avoid stale compiled linklets.

   ~~~sh
   python3 /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/tools/test-retail-music.py
   python3 /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/extract-retail-music.py --check
   "$ikplus_raco" make /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt
   "$ikplus_raco" test \
     /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/music-bank-tests.rkt \
     /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/music-sequencer-tests.rkt \
     /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/paula-voice-tests.rkt \
     /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/music-mixer-tests.rkt \
     /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/effects-engine-tests.rkt
   IKPLUS_TEST_NATIVE_AUDIO=1 "$ikplus_raco" test /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/sample-bank-tests.rkt
   "$ikplus_raco" test \
     /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-ball-tests.rkt \
     /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-shield-tests.rkt \
     /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-bonus-score-tests.rkt \
     /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-sound-tests.rkt \
     /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-hit-reaction-tests.rkt \
     /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-bonus-session-tests.rkt \
     /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-shadows.rkt
   "$ikplus_racket" /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/tools/music-smoke.rkt --wav /private/tmp/ikplus-music.wav --seconds 30
   /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh --renderer gpu --backend metal --audio-gain 0.25
   ~~~

   Keep the collections directory while any dependent process is running. When finished, unlink its two explicitly created symlinks and remove that empty directory. Large WAVs and live trace captures belong in a temporary/output directory, not in committed assets. Retain small deterministic fixtures and written comparison results in the repository.

16. **Deliver in reviewable phases with explicit completion gates.**

   | Phase | Deliverable | Gate before the next phase |
   | --- | --- | --- |
   | A | Extracted assets, loader and pure sequencer | Catalog bytes and complete-cycle state/count checks pass; effects extraction unchanged |
   | B | Channel renderer, mixer and standalone WAV tool | Block-invariant rendering, sample/loop tests, solo excerpts and documented reference comparison |
   | C | Shared worker, stereo backend and channel-3 integration | Existing effect timing preserved, fake-device/protocol/handoff tests pass |
   | D | Restart transaction, controls and capture integration | Upcoming-music reserve, normal-depth resume, timeout/race tests and live restart checks pass |
   | E | Documentation and performance evidence | New controls, output behavior, measured timings, platform coverage and fidelity limits recorded |

   Update the top of [README.md](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/README.md), the relevant current help/Diagnostics text, and asset validation. Keep original-game discoveries under [amiga](/Users/soegaard/Dropbox/GitHub/ikplus/amiga). Keep port design and implementation results in the bonus-game directory. Avoid rewriting historical stage notes as part of this task.

   The implementation is ready for user listening when it plays the complete original score, effects correctly borrow channel 3, R preserves the music through the measured GC interval, and gameplay stays responsive with the normal playback reserve. Report reference-capture or hardware-filter gaps precisely if they remain. Do not call catalog agreement a cycle-accurate hardware comparison.

   Summarize changed files, passed checks, measured latency/GC behavior and remaining fidelity/platform limits. Keep companion-library changes separate if any prove necessary. If a commit is requested, stage only the intended files and preserve unrelated existing changes. Do not include the imported Amiga tree or top-level .gitignore incidentally.
