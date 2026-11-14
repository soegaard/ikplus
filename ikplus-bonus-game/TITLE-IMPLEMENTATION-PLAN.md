**IK+ Amiga title screen implementation plan**

Add the original animated Amiga title presentation to the current Racket/Skia bonus game. Start on the title, let the player enter the ball-and-shield round immediately, and keep the existing music playing through scene changes. Reproduce the original artwork, particles, credits, production-card puzzle, colored fighter miniatures, and help-panel animation.

This implementation handoff was prepared on 14 November 2026 against the current working tree. It describes work to do; the title has not yet been implemented or tested in the Racket game. Source contracts establish the original operations. The decisions explicitly marked as port behavior define how those operations fit our bonus-only application. Frame-exact equivalence to an arbitrary Amiga recording is not a completion claim: the original has live-memory randomness and independently scheduled foreground/VBlank work.

1. **Preserve the current game and establish the baseline.**

   Implement in [ikplus-bonus-game](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game), inside the [ikplus repository](/Users/soegaard/Dropbox/GitHub/ikplus). Historical versions under old-files and skia-for-racket are not the implementation target. Recheck git status before editing. There are existing modified game/audio files, untracked music modules and assets, and the untracked amiga research directory. Preserve all of them; do not reset the tree or replace it with an older ZIP.

   The current game starts directly in a bonus session in [main.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt). Its fixed simulation step is 20 ms. Its GUI timer runs at 16 ms, coalesces painting, caps accumulated elapsed time at 100 ms, and limits catch-up to five simulation steps. Both renderers call the same scene drawing function at 320×200 and use nearest-neighbor presentation.

   Preserve arrow-key shield controls, collision/scoring/shadow behavior, existing captures, hidden-by-default Diagnostics, and the five-second restart traces. Do not add E/D/C or K/L controls. Keep audio on by default at master gain 0.25. The current audio design is four continuously playing music voices plus an independent, centered effect voice through one racket-audio PCM device. The original four-hardware-channel sharing proposal is superseded for this port.

   Record baseline results for the current physics and audio suites, a direct-start gameplay smoke check, and one windowed/fullscreen pacing comparison. Do not regenerate old reference files as part of establishing the baseline. The title implementation must not alter seeded bonus trajectories or sample scheduling.

2. **Adopt these product behaviors.**

   These are decisions for this port, rather than recovered original behavior.

   | Situation | Behavior |
   | --- | --- |
   | Normal launch | Begin the animated title and start the existing music worker asynchronously. |
   | Enter, Space, or a left click on the title canvas | Start a fresh bonus round immediately, including during the opening particles. Audio readiness must not block the action. |
   | Title reaches its end | Complete the original blank-history drain, then begin another title cycle. Do not automatically begin an unattended bonus round. |
   | R on the title | Restart the presentation with a clean title state; keep the music position. |
   | R during the bonus | Keep the current new-round behavior, including the GC reserve and five-second traces. |
   | Escape during the bonus | Return to a fresh title presentation; discard that bonus round and pending effects. |
   | Escape on the title | Close the application through the existing shutdown path. |
   | P | Pause/resume the active scene and use the existing audio-pause policy. Space remains pause during the bonus. |
   | M / F3 / F1 | Retain master sound, music-only, and Diagnostics toggles in both scenes. |
   | `--skip-title` | Start the bonus directly. This is the stable development and regression-test route. |
   | Existing capture flags or `--ambient KIND` | Start directly in the bonus/capture environment. Preserve the current outputs and exit behavior. |

   Keep the original 320×200 title raster intact. The miniature strips occupy both the top and bottom, so do not paint a new start prompt over those pixels. For interactive title presentation, reserve a separate 16-logical-pixel footer below the raster and center `ENTER OR SPACE TO PLAY` there using the existing 8×8 retail font. Fit the resulting 320×216 presentation envelope without stretching the artwork. The bonus viewport remains 320×200. Reference captures omit this footer. The original help artwork describes the fighting game's controls; do not rewrite it as if it described our shield controls.

   Do not show the bonus HUD, balls, shield, ambient scenery, or selection boxes over the title. Keep FPS hidden on the title until explicitly requested with F, without changing the bonus preference. Diagnostics remains opt-in. Update the window label to identify Title or Bonus and the active renderer.

3. **Use the reconstructed source and retained contract manifests.**

   The research root is [amiga/ikplus-amiga-source-r66](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66). Read the prose and accompanying JSON together. JSON fixtures supply independent expected values; do not replace them with output generated by the new Racket implementation.

   | Reference | Implementation responsibility |
   | --- | --- |
   | [title-presentation.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/title-presentation.md) and [title-animation-and-panels.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/title-animation-and-panels.md) | Overall sequence, initialization, cooperating title/preview paths |
   | [title-panel-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/title-panel-contracts.md) and its JSON | Exact copying, masked composition, clear bands, palette-group promotion |
   | [title-palette-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/title-palette-contracts.md) and its JSON | Dispatcher publication order, fades, help commands and reset semantics |
   | [title-particle-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/title-particle-contracts.md) and its JSON | All 300 particle records, rejection arithmetic, boundaries and erase order |
   | [title-puzzle-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/title-puzzle-contracts.md) and its JSON | Reveal permutations, strip schedules, color rotation and plane split |
   | [title-replica-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/title-replica-contracts.md) and its JSON | Sampled masks, histories, 22 destinations and final drain |
   | [artwork-preparation.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/artwork-preparation.md) and its JSON | Packed-to-prepared planar conversion |
   | [fighter-ai.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-ai.md), [ai-table-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/ai-table-contracts.md), [ai-runtime-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/ai-runtime-contracts.md) and their JSON | Title fighter target selection, decisions, geometry and random-consumption order |
   | [fighter-control-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-control-contracts.md), [fighter-animation-tables.json](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-animation-tables.json) | Move setup, animation streams, positions and frame flags |
   | [fighter-pose-catalog.json](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-pose-catalog.json), [fighter-painter-contracts.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/fighter-painter-contracts.md) and its JSON | Original pose packets, mirrored offsets and body-opacity mask geometry |
   | [frame-timing.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/frame-timing.md), [random-service.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/random-service.md) and their JSON | Separate clocks, source-order service and limits on deterministic replay |
   | [source/ikplus.asm](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm) | Authoritative instructions and addressed data when a summary is insufficient |

   Stable source anchors include RunTitlePresentation `$24AC`, ServiceTitleVBlank `$120C`, StepTitlePresentation `$2A98`, TitleStageHandlers `$2B02`, ConfigureTickDrivenAiSettings `$2890`, InitializeTitleParticles `$2F1E`, StepAndDrawTitleParticles `$308E`, FadeTitlePaletteTowardTarget `$5720`, and TitleStageAnimateHelpColors `$58E0`.

   This is a lean research bundle. Several linked `analyze-title-*.py` and AI analyzer scripts and raw emulator snapshots are absent. Use the retained contracts, JSON, source and present editorial checks; do not make ordinary builds or CI depend on absent tools or an emulator. Existing reference images have limited scope: `inactive-both-title-render/framebuffer.png` is an early title image; `progress-title-visible/framebuffer.png` shows the subsequent demo fight, despite its name. Do not accept that second image as a title reference.

4. **Introduce a testable title subsystem and a small scene boundary.**

   Keep title simulation independent of GUI, Skia, audio, wall time and the bonus physics. Mutable byte buffers are appropriate for this engine, provided a fixed input sequence gives identical state. Rendering must never advance it.

   Proposed new files, all beneath `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/`:

   | File | Responsibility |
   | --- | --- |
   | `extract-retail-title.py` | Source/image extraction, preparation, manifest and checks |
   | `assets/title/manifest.json`, `assets/title/data.bin` | Self-contained runtime art, masks, tables and provenance |
   | `title/bank.rkt` | Validate and load immutable title data using runtime paths |
   | `title/planar.rkt` | Four-plane addressing, copy/mask/shift primitives, decode to caller-owned RGBA |
   | `title/palette.rkt` | Palette RAM, publication, fade/help state and scanline color events |
   | `title/particles.rkt` | Original particle initialization and ordered point painting |
   | `title/panels.rkt`, `title/puzzle.rkt` | Panel operations and production-card sequence |
   | `title/fighter-preview.rkt` | Three title-only AI/animation records and full-size opacity mask |
   | `title/replicas.rkt` | Half/quarter reductions, mirrored histories and plane copies |
   | `title/random.rkt` | Explicit word/byte random provider and deterministic port provider |
   | `title/model.rkt` | Title initialization, stage dispatch, preview order, final drain and snapshots |
   | `title/render.rkt` | Owned Skia images and CPU/GPU presentation adapter |
   | `title/scene-control.rkt` | Testable mode transitions and context-specific input actions |
   | `title/*-tests.rkt`, `tools/test-retail-title.py` | Source-contract, integration and extraction checks |
   | `tools/title-capture.rkt` | Deterministic offline frames, stage manifest and state trace |

   This separation is a guide, not a demand for one file per tiny helper. Keep source arithmetic and state-machine tests free of native dependencies. Extend main.rkt at `single-step!`, `draw-scene`, `on-char`, `on-event`, `restart!`, the timer's audio submission, `launch`, CLI parsing and `close-window!`. Do not move all existing gameplay code into a new framework first.

   Suggested core interface:

   ```racket
   (make-title-state bank #:seed seed #:layout layout #:particle-start start)
   (title-reset! state)
   (title-step! state)                ; one modeled 50 Hz service
   (title-finished? state)            ; includes completed preview drain
   (title-write-rgba! state pixels)   ; caller owns 320*200*4 bytes
   (title-frame-revision state)       ; changes on pixels OR visible colors
   (title-snapshot state)             ; detached diagnostic/test state
   ```

   Internally expose separate VBlank-service and preview-visit operations for tests. Main uses only the ordinary ordered step. Snapshots are opt-in and are not allocated every live tick. Hold the active mode as an explicit `title` or `bonus` value. An inactive bonus session may exist for asset preparation, but it must receive no ticks, sound events or random draws while the title is active.

5. **Extract exact indexed artwork and all required tables.**

   Build on [tools/retail_data.py](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/tools/retail_data.py), which now accepts a symbol map, and the source-label resolution in [extract-retail-music.py](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/extract-retail-music.py). Factor a shared resolver only if it avoids duplication without changing music extraction. Do not assume the older music plan's numeric-only parser limitation still applies. Reject unresolved symbols, gaps, overlaps and unsupported syntax rather than evaluating assembly expressions.

   Provide `--source`, optional `--image`, `--output`, and read-only `--check` modes. The known complete image has 362,496 bytes, origin `$600`, and SHA-256 `009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`. Subtract `$600` from runtime addresses for image offsets. Source extraction records its own source hash and selected-range hashes; it does not prove the whole image hash merely by extracting data.

   Extract TitleGraphicsSheet `$248CA..$2C5CA`, 32,000 bytes. Convert each stored row's 20 groups of four interleaved words into the prepared layout: source word `4*g+p` goes to destination word `20*p+g`, for group 0..19 and plane 0..3. Rows are 160 bytes. Retain indexed bitplanes, not only PNGs with baked colors. Validate raw and prepared hashes from the artwork contracts and never convert an already prepared bank twice.

   Include the prepared first background row at `$2C5CA`. The lower/full credit painters intentionally read past the title sheet's 200th row into that row. A bounds fix that substitutes zeros would change the original output.

   Package the palettes including help-stream prefix/suffix words; particle starting patterns, direction tables and selectors; production-card source tiles/maps/schedules; replica destinations/phases/sizes/mirrors; required AI tables and their documented overlapping bytes; animation streams and boundaries; and original fighter pose masks with their offsets. Preserve the nonnominal move-$57 setup lookup described below. Use catalog ranges rather than inventing array boundaries that remove intentional aliases.

   The pose table has 96 slots and 88 nonzero pointers, including empty lists; the current bonus assets contain only 12 poses. Extract the cataloged body-opacity masks and normal/mirrored anchors needed by title preview, preferably the complete 96-slot catalog for simple validation. Do not recolor or rescale the existing bonus PNGs to fabricate missing moves. Shadows are excluded from the opacity masks.

   Version the manifest. Record source and contract hashes, segment addresses/lengths/offsets/hashes, raw versus prepared format, dimensions, plane order, table element width/sign, supported selectors, and generated-mask identities. Keep an extraction contact sheet as a review artifact, not as the authoritative runtime representation. The game must run with just the packaged assets; it must not open the Amiga source checkout at startup.

   Exit criterion: repeated extraction is byte-identical, `--check` changes nothing, malformed/truncated data is rejected with a useful error, existing music/effect assets are unchanged, and a title bank loads after the research path is made unavailable to the test.

6. **Define arithmetic, time and randomness before animation.**

   Use explicit u8/u16/s8/s16 operations at source storage and comparison boundaries. Racket's unbounded integers do not reproduce word overflow automatically. Preserve arithmetic right shifts, byte-only arithmetic and signed comparisons where the contracts specify them. Runtime asset readers must be bounds-checked; do not emulate arbitrary invalid pointers by indexing Racket vectors out of range.

   The model has a byte master tick, a word stage timer, a word preview-frame counter, fade pacing, help cursors, and exit visits. They are separate values. A cold port entry starts from documented fresh state, including a known master-tick phase. The internal source reset helper retains several counters; test that helper separately rather than accidentally treating it as a full reset.

   Port scheduling decision: one ordinary title step increments the master tick, performs one VBlank title service, then at most one eligible foreground preview visit. During startup, model the initial wait/setup phases explicitly; preview remains stopped until stage 13 signals readiness. After readiness, it advances once per modeled step even if no frame is painted. Keep the service/preview boundary exposed for fixtures. Do not claim this fixed interleaving reproduces every interrupt boundary of the Amiga.

   At VBlank service, preserve the black-palette initialization and the dispatcher's order: increment stage timer, publish colors using the old stage index, consume a pending advance, reset the new stage timer, then execute the selected handler. A handler's palette-RAM writes usually become visible on the next publication. Some particle-stage hardware color writes are immediate and need a separate visible-color path. Stage 32 marks finished; the physical trailing idle pointer is not a normal 33rd executed stage.

   Production randomness decision: use a title-owned deterministic replacement PRNG, shared between its particle and fighter consumers. Define `state = (1664525*state + 1013904223) & $FFFFFFFF`, then return `state >> 16` for a word draw; a byte draw advances once through that word operation and masks its result with `$FF`. These constants match the existing bonus replacement generator, but its byte-selection convention need not be reused. Default seed is `$1988`; default layout A and particle-start selector 0 are explicit port choices. Keep the bonus RNG completely independent. Tests inject supplied random words/bytes and count consumption.

   The original random service reads mutable memory through signed 16-bit indexes. A source image or a seed alone cannot reproduce an arbitrary title playthrough. Do not introduce a partial memory emulator merely to label the title random sequence original. Also do not reuse [ikplus-retail-entropy.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-retail-entropy.rkt) as a verified exact word generator: it exposes only bytes, subtracts the low counter byte where R66 specifies the high byte at `$92E`, and does not publish updated RNG words through its memory reader before the lookups. Leave that independent bonus-helper audit outside this change. A future live-memory/reference provider can implement the title random interface without replacing the title algorithms.

   A rejection loop must not hang the GUI if a test provider or corrupt input never supplies an admissible value. Give initialization a documented generous draw budget; exceeding it reports a title error, rather than silently substituting a vector. Test that failure separately from normal extraction fixtures.

7. **Implement the complete stage sequence.**

   Use a named handler vector indexed exactly as below. The values in the timing column are source counter conditions, not promises about an observed video's duration. Preserve each handler's entry-tick, advance-request and fade-completion semantics instead of converting the table into approximate second-based tweens.

   | Stage | Address | Operation / condition |
   | ---: | --- | --- |
   | 0 | `$2B86` | Idle; foreground setup requests initial advancement |
   | 1 | `$2B8C` | Initialize particle raster/color state |
   | 2 | `$2BA4` | Particles, moving Copper band and timed colors; finish after signed tick 450 |
   | 3 | `$4E20` | Short five-tick point stage |
   | 4 | `$4E56` | Point accent fade |
   | 5 | `$4E8A` | Fade points to black |
   | 6 | `$4E9E` | Clear the 320×200 display |
   | 7 | `$4ED8` | Copy logo |
   | 8 | `$4EE6` | Mask upper credits |
   | 9 | `$4EF4` | Mask lower credits |
   | 10 | `$4F22` | First logo/credit fade |
   | 11 | `$4F52` | Second fade |
   | 12 | `$4F82` | Third fade |
   | 13 | `$4FB2` | Preview palette; signal preview ready |
   | 14 | `$4FD0` | Hold to counter 300 |
   | 15 | `$5002` | Red credit fade |
   | 16 | `$5032` | Hide credits through palette changes |
   | 17 | `$5062` | Full credits, clear bands, promote nonzero colors to upper group |
   | 18 | `$5082` | Hold 50 |
   | 19 | `$5094` | Fade credits out |
   | 20 | `$50C2` | Center fill and upper palette clear |
   | 21 | `$5104` | Hold 20 |
   | 22 | `$5136` | Initialize puzzle |
   | 23 | `$5206` | Reveal 60 tiles |
   | 24 | `$53CA` | Execute strip schedule |
   | 25 | `$55A4` | Color cycle until signed counter reaches 200 |
   | 26 | `$55DE` | Initialize two 80-service split passes |
   | 27 | `$55F6` | Split selected planes out, then in |
   | 28 | `$50C2` | Center fill again |
   | 29 | `$50A4` | Hold 50; reset help cursor and rotation state |
   | 30 | `$5712` | Copy help artwork |
   | 31 | `$58E0` | Interpret help palette stream |

   On ordinary completion, preserve the 18 blank capture/draw visits and the 19th exit visit, which does not capture, draw replicas, or increment the preview frame. Return a completion event to scene control. Scene control starts the next title cycle; the model does not call bonus initialization or recursively restart itself.

8. **Port the particle raster and the scanline palette.**

   Represent 300 records with x/y, dx/dy, previous bit mask and previous byte offset. Positions/velocities use six fractional bits. Extract the four starting-pattern pointers; selectors 0 and 3 share a pattern. Preserve the source initializer's distribution and random rejection order.

   The velocity candidate uses low eight bits and word sign to form -256..255. It is filtered by the source OR-magnitude and signed low-word-product tests, then arithmetic-shifted right once. This is not vector normalization or a random angle with constant speed.

   Position bounds are `$1540 <= x < $3980` and `$0B40 <= y < $2580`. On a failed coordinate, the source negates velocity and adds it to the failed position, cancelling back to the old coordinate. Do not reflect overshoot into the rectangle.

   Every record first erases its previous pixel in plane 3. Before signed stage tick 300, all 300 move. At 300..389 only the first 25 move; the remaining old pixels are erased. From 390 the first 25 restore their old bits before moving, leaving trails. Preserve ordered writes: two particles sharing a bit can erase each other. A reference-counted pixel set would produce different pictures.

   Preserve the stage wrapper's return before the tick-300 redirection gate when its raster-increment branch runs. Keep direct COLOR13 and upper-palette writes distinct from changes waiting in palette RAM. The moving band has nine effective WAIT positions, offset plus `$35..$3D`; the first target's earlier `$34` write is overwritten. Extract the Copper events and derive visible scanline coordinates from the title display-window setup. Test the mapping and clipping at the top/bottom; do not borrow the bonus scenery palette or guess an offset from a scaled video.

   Render 12-bit RGB with nibble ×17 while retaining complete stored palette words for commands. Model per-scanline color changes, including their persistence after each WAIT, rather than treating the band as a rectangular transparent overlay. Cycle-level beam timing remains outside the port's claim.

9. **Port panel operations, fades and the help stream.**

   Use the prepared four-plane framebuffer layout `160*y + 40*plane + byte-x`. Title panel destinations are already final screen coordinates. Do not apply the bonus fighter/projectile X-minus-32 convention to them.

   | Panel | Prepared source | Screen destination / extent | Copy rule |
   | --- | --- | --- | --- |
   | Logo | Left half, y 0..120 | x 80..239, y 40..160 | 121 rows; opaque, including color zero |
   | Help | Right half, y 0..119 | x 80..239, y 40..159 | 120 rows; opaque |
   | Upper credits | Left half, y 120..160 | x 80..239, y 62..102 | 41 rows; zero is transparent |
   | Lower credits | Left half, y 160..199, then background row 0 | x 80..239, y 102..142 | 41 rows; zero is transparent |
   | Full credits | Left half, y 120..199, then background row 0 | x 80..239, y 62..142 | 81 copied rows; subsequent clear bands matter |

   The upper and lower copies share destination row 102. Full credits then clear y40..61 and y141..162, retaining 79 copied rows. Palette promotion sets plane 3 to the OR of all four planes: color zero stays zero; other colors become `old OR 8`. The center fill loads a 20-byte pattern from palette storage. Its loaded initial value is zero, but use the modeled source bytes rather than baking in a universal zero-fill shortcut.

   Cold setup additionally copies the logo and clears its high plane over 120 rows. That is not identical to the later 121-row logo copy. Include it in initial-frame fixtures.

   Fade all 16 entries by independently moving each RGB nibble one step toward its target. Preserve the high nibble and the original four-bit pacing counter/signed interval gate. Completion is requested on a later admitted pass with no differing components, not the pass that changes the last component. Test visible publication separately from RAM state.

   The help animation is an eight-word sliding palette window over entries 8..15. Include seven preceding zero words, the 154 consumed words, and distinguish the eight stored trailing zeros that are not consumed. Decode high-nibble rotation commands exactly: `$EEEE` requests 14 eight-step cycles, `$4EEE` requests four; terminal `$3000` sets a count but the cursor boundary finishes before those rotations occur. Test exact delays and full-word rotation, not just the visible low 12 bits.

10. **Port the production-card puzzle as bitplane operations.**

    The card has 60 tiles in a 10×6 grid, each 16×13 pixels and 104 bytes, at screen x80..239/y61..138. Reveal one tile per executed reveal service. Preserve the extracted destination strides 7, 37, 13 and 17 and the selected source map. Map B repeats source ID 30 and omits 10; those tiles have equal bitmap words. Do not repair the table into a permutation.

    Implement layout A and B, with A as the normal port default. The original selector is distinct from the language flag and is reread during calls. Tests may supply selector changes; ordinary interactive use keeps it stable for a cycle. Expose selection to the offline tool rather than adding a player menu.

    Strip movement shifts one pixel each service: 16 services for a horizontal move, 13 for a vertical move, including the receiving neighbor. A has 14 scheduled moves, B has 15. Expected movement visits are 203 and 216 respectively, followed by one terminal visit. The literal AND-by-zero gates introduce no extra throttle. Keep carries independent between rows and planes.

    Rotate palette entries 9..15 only on the specified master-tick phase, with old entry 15 becoming 9. Two split passes each take 80 services. Horizontal motion occurs on each service, vertical motion only when the master tick's low bit is set. Pass 1 moves plane 1 horizontally out and plane 0 vertically out; pass 2 moves planes 3 and 2 inward. The split touches 79 rows y61..139, has a shared middle-row access, and the second vertical pass reads but does not clear/write its extra boundary row. Test nonzero boundary sentinels so off-by-one errors cannot hide behind an initially black image.

11. **Implement the actual title fighter preview.**

    This is the largest dependency and a required milestone for the full title. The original does not store a looping miniature-fighter sprite sheet. It runs three computer-controlled fighters, captures their body masks, and reuses delayed versions. A static sprite or hand-authored pose loop is acceptable only as a temporary development stub, not as completion of this plan.

    Port the title-reachable subset of target/geometry selection, AI decisions, move initialization, animation and mask drawing. Do not implement the ordinary match scheduler, contact/scoring passes, awards, high scores or human fighting controls. The title foreground loop does not call an ordinary combat/contact pass. Preserve decisions and state dependencies reachable through its three update/draw visits.

    Before writing the controller, make an explicit field/call inventory from startup and RunTitlePresentation: initial coarse X positions/facings, human-control flags, round points, requests, active moves, cursors, threat/hold/idle flags and recovery fields. Some entry state comes from earlier initialization, so reading only RunTitlePresentation is insufficient. Record source-established initialization and any port-owned cold defaults in the extracted manifest/tests. Never take these values from the current bonus shield fighter.

    Initialize slots in order 2, 1, 0. The retained D0 detail means forced active moves are 0, `$57`, `$57`, while all visible poses are blank `$57`. Move `$57` reads the adjacent stream bytes at `$9E61/$9E62`, producing start cursor 23 and end 5. Reproduce this established setup using the extracted alias bytes; do not expand the nominal move table with guessed definitions or reject the valid title setup as corrupt.

    On each preview visit, clear 3,520 mask bytes (88 rows), configure tick-driven AI, then update slots 2,1,0 in that order. Global difficulty and initiative are 5; tick bit 3 chooses target bias 6/0, and bit 6 chooses response 1/5. The port's stable tick within a visit is intentional. Each later slot observes earlier slots' updates. AI outputs are move IDs, not pose IDs. Preserve geometry, signed point comparisons, threshold equality, branch order and random-call order using the AI contracts.

    The animation engine uses 42 move boundaries for 41 nominal moves, 243 used frame entries, and three parallel streams for pose, signed X step and flags. Preserve facing changes, cursor transitions, idle selection, edge constraints and retained flags. Use injected draws to test idle variation and the documented move-$28 table overlap without requiring the live-memory RNG. Keep word/byte aliases needed by normal title entry; reject unsupported corrupted input outside those documented paths.

    Produce the shared one-bit mask as the union of body opacity from eligible slots. Use the painter's actual packet offsets, coarse-X/facing transforms and mask origin `$67FA0`. Full-body pixels, shadows and hit-feedback drawings are not automatically part of this mask. Establish any state side effects needed by preview, but do not spend work drawing invisible full-size fighters into a second gameplay scene. No title-preview effects should be sent to the bonus effect channel.

12. **Implement histories and all 22 miniature copies.**

    Half-size capture is exactly `half(x,y)=mask(2*x+1,2*y)`, yielding 160×40 bits/800 bytes. Quarter capture is `quarter(x,y)=mask(4*x+3,4*y)`, yielding 80×20 bits/200 bytes. Use point selection; generic image scaling and averaging are incorrect. Mirror the whole row, reversing both word order and bits.

    Allocate 16 slots each for large/small, normal/reflected histories: 32,000 useful bytes total. Preserve the source's initialization counts in tests, including its four-byte over-clear in a padded fixture, without performing an out-of-bounds write into a Racket buffer. Reuse these buffers across title cycles.

    Enable capture for slot 0 at preview frame 0, slot 1 at 16, slot 2 at 32; after the early groups all are enabled. This gates mask inclusion, not AI/animation updates. On each visit capture the current slot, derive quarter/mirrored masks, copy replicas, then increment the preview counter. The selected slot is `(preview-frame + phase-byte) & 15`. Positive phases 3/4 represent ages 13/12 after current capture, not future frames.

    Decode the 22 destination addresses into x/y/plane once when loading assets and validate the decoded values against the manifest. Copy into one destination plane by replacement including zeros. Alpha-compositing silhouettes over the title would fail to erase old masks and would lose the intended multi-plane color overlap. Preserve table order where destinations overlap. Use the existing contract capture, blit, whole-replica and drain fixtures.

13. **Render the indexed state through supported Skia APIs.**

    Keep the 32,000-byte four-plane framebuffer authoritative. Maintain a reusable 256,000-byte RGBA staging array and a palette lookup by visible scanline. Decode only when a renderer needs a new frame revision; a palette-only change must invalidate the rendered image. After several catch-up steps, decode/upload the latest frame once rather than uploading intermediate unseen frames.

    The current Skia library provides [rgba-bytes->image](/Users/soegaard/Dropbox/GitHub/skia-for-racket/private/core.rkt:6408) and [gpu-upload-image](/Users/soegaard/Dropbox/GitHub/skia-for-racket/private/gpu-images.rkt:90). Start with those actual supported operations. `rgba-bytes->image` copies the staging bytes into an owned immutable image; GPU upload happens only inside the active GPU render callback. Cache by revision and GPU context. Retire replaced CPU/GPU images explicitly with `skia-close!` using the library's ownership rules. Close the remaining resources on window shutdown and invalidate GPU caches after context recreation.

    Do not assume a mutable texture-upload API exists. [raster-buffer->image](/Users/soegaard/Dropbox/GitHub/skia-for-racket/raster-buffers.rkt:629) currently makes two copies, so it is not an automatic zero-copy optimization. A full native RGBA transfer at 50 Hz is 12.8 MB/s before copies and overhead; measure its cost rather than describing it as free. If this baseline misses the callback budget, profile decode, native image creation and upload separately before proposing a narrowly scoped Skia API improvement. Such an improvement is a follow-up to a measured bottleneck, not a prerequisite assumed by the plan.

    CPU and GPU renderers consume the same indexed/palette result, and keep the current nearest-neighbor viewport policy. GPU mode still uses GPU composition/presentation, while original bitplane transformations run on the CPU. No GPU readback, PNG encoding, source parsing, per-pixel Skia draw calls, or creation of thousands of tiny images belongs in the live callback. The offscreen title renderer produces exactly 320×200; the interactive footer is added only in presentation.

14. **Connect input and scenes without disrupting music or restart handling.**

    Route every key and Diagnostics action through the active scene. Return an action from a small testable input/transition layer, then execute GUI/audio operations in main.rkt. Disable or relabel bonus-only Diagnostics buttons during the title instead of letting them mutate a hidden bonus session. N may advance one title tick when paused; S and bonus debug deflection do nothing there. Preserve the existing bonus bindings.

    On title-to-bonus, initialize a fresh session and scenery, clear obsolete pending effects, reset accumulated wall time, and change the scene atomically. On bonus-to-title, clear pending effects and stop bonus stepping, then reset/reuse title buffers. Enter the destination scene unpaused and synchronize the audio-pause flag. Carry audio gains/mute/music preferences and diagnostic visibility across modes. Do not recreate the window, renderer, PCM device or music sequencer.

    Handle a held transition key deliberately. Keep a consumed-key latch until its release, or equivalent suppression; simply emptying the held-key hash on Space-start lets key repeat immediately pause the new bonus round. Clear stale shield directions and mouse-selection state. Losing focus must release keys as it does now. Title clicks start once and must not also select a ball.

    Reuse [effects-reset!](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/audio/effects-engine.rkt:58) to discard effects while preserving music. Do not call the worker close/start pair for a scene change. Keep normal scene transitions free of explicit full GC. Reuse preallocated title buffers on automatic loops and R-title. If a transition truly needs an explicit collection, use the established bounded music-prefill protocol and wait for its reserve to return to normal before enabling bonus hits. Preserve the current R-bonus path, including its timeout behavior and five-second trace start after the restart hold.

    Title initialization must not wait for music preparation, and silent mode or a failed audio worker must leave all scene controls usable. Music keeps its current score position across title loops, Enter, Escape and R. M and F3 remain independent. Do not enqueue a new effect for the start button without a separate design decision.

    Add `#:skip-title?` to launch rather than another positional argument. Existing capture options and `--ambient` override the normal title start. Leave their validation and renderer defaults intact. Use the current [run-macos.sh](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh) so both local collections and the correct Racket executable are selected.

15. **Keep scheduling bounded and make failures observable.**

    Retain the existing 50 Hz accumulator and bounded catch-up policy. Rendering may skip intermediate images; accepted simulation steps must still advance particles, palettes, AI and histories in order. A long stall may discard elapsed time under the current cap. Record that explicitly; do not make up missed stages from wall time or run an unbounded loop to catch up. Title pause freezes the port model entirely, while the original handler-freeze behavior remains a separate contract-test concern.

    Reset the accumulator on mode changes, pause/resume and restart. Keep diagnostics updates throttled. Extend opt-in tracing with scene, title stage/tick, preview frame, frame revision, title-step time and decode/upload time. Preserve existing CSV consumers: add compatible fields or a separate title sidecar rather than changing positional meanings. R-title may start a five-second title trace when tracing is enabled; R-bonus keeps its current semantics. Log a scene-change marker when a recording crosses scenes.

    Reject invalid title assets before starting animation. Report a visible concise error with a route to start the bonus game, or fall back to direct bonus startup with a clear terminal message. Do not freeze a window or silently show an incomplete title. A title-stage exception must stop that presentation cleanly without trapping the user in dead controls. Keep diagnostics about source addresses out of normal player prompts.

16. **Build offline captures and independent checks.**

    `tools/title-capture.rkt` should accept seed, layout, particle-start selector, step limit and output directory, run the same model without a GUI timer or audio device, and export only after each requested state is reached. By default write representative frames, a contact sheet and a JSON manifest with state, palette/frame hashes and source identity. Full PNG sequences are an explicit option and are streamed rather than accumulated as thousands of decoded images. A bounded limit reports incomplete execution instead of hanging forever.

    Required checkpoints include cold setup; particle ticks 299/300 and 389/390; completion around 450; each panel boundary; each fade completion; first preview captures 0/15/16/31/32; puzzle reveal 0/1/59/60; the end of each strip schedule; split pass boundary 79/80 and 159/160; help rotations and end; and drain visits 18/19. Identify checkpoints by model state as well as total tick, since layout and counter entry affect their location.

    Use three kinds of evidence and label them separately: retained R66 contract fixtures, new deterministic port snapshots, and any actual Amiga screenshot/recording with known provenance. A screenshot generated by the port can detect later regressions but cannot validate its first implementation by itself. Compare final colors only when the source/reference palette and scanline state are known. Do not infer geometry from a possibly stretched video.

    | Test area | Required checks |
    | --- | --- |
    | Extraction | Raw/prepared hashes; boundary row; aliases; 96 pose slots; malformed segments; reproducibility |
    | Planar primitives | Masked zero preservation, opaque zero copying, plane-only replacement, promotion, carries and sentinel boundaries |
    | Dispatcher/palette | Old-stage publication, delayed RAM colors versus immediate writes, fade completion pass, help prefix/commands/end |
    | Particles | Supplied draw rejection/order, legal-boundary response, timer thresholds, overlapping erases and trails |
    | Puzzle | Both maps/schedules, 203/216 movement visits plus terminal, phase-dependent rotation and exact split boundaries |
    | Fighter preview | Source initialization including `$57`, all four tick-bit settings, AI branch/random order, move/pose separation and mask anchors |
    | Replicas | Single-pixel decimation, whole-row mirror, all 22 copies, history ages, progressive capture and final drain |
    | Scene/input | Title skip/reentry, repeated R, held Space/Enter/Escape, focus loss, Diagnostics routing, capture bypass |
    | Audio | Same worker/device across transitions, continuous four music voices, cleared stale effect generation, mute/F3 behavior, no steady-state reserve increase |
    | Scheduling | Equal model state for equal step/input sequences with different paint frequency; bounded backlog; no bonus ticks while on title |

    Keep original physics/audio regressions running. Source-contract tests should exercise meaningful edge cases, not merely assert that a function repeats its own implementation. Run the pure suites with the matching raco at `/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco`; use the existing local collections environment for native/rendering checks. Extend [validate.py](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/validate.py) to validate the packaged title bank without requiring the source checkout or rewriting assets.

17. **Complete milestones in this order and verify the integrated result.**

    | Milestone | Deliverable and completion gate |
    | --- | --- |
    | A — Assets and core | Deterministic extractor, checked bank, planar/palette primitives, independent contract tests |
    | B — Presentation script | All 32 executable stages, particles/puzzle/help, offline checkpoint captures; preview may be temporarily stubbed but the limitation is explicit |
    | C — Fighter preview | Title-reachable AI/animation, original pose masks, all 22 histories/copies, verified drain; remove the stub |
    | D — Application integration | Title default, direct-start flag, input routing, footer, CPU/GPU rendering, continuous existing music, capture compatibility |
    | E — Acceptance | Source fixtures, regressions, visual review, windowed/fullscreen pacing and audio transition checks; documentation and known fidelity limits |

    For manual acceptance, launch windowed and fullscreen with Metal, and also launch the raster renderer. The following are intended commands after implementation, not flags already available today:

    ```sh
    /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh --renderer gpu --backend metal
    /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh --renderer gpu --backend metal --fullscreen
    /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh --renderer raster --mute
    /Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh --renderer gpu --backend metal --skip-title
    ```

    Let at least two full title cycles finish. Inspect all major visual phases, including miniature color overlaps and help colors. Start the bonus during opening particles, puzzle movement and the final drain. Repeatedly return with Escape and restart with R. Check arrows, pause, resize, minimize/restore, fullscreen changes, focus, Diagnostics close/reopen, and window close during audio startup or a scene change. Repeat a representative existing capture and verify its expected frame count/output.

    Measure title-step, decode and upload durations separately with Diagnostics hidden. Target a comfortable margin below 20 ms for ordinary tick-plus-frame work on the development Mac; record p50/p95/max rather than asserting a universal hardware guarantee. Compare with the baseline, investigate sustained backlog, and show that retained CPU/GPU image counts and memory stop growing across loops. Rendering skipped during an induced stall must not lose history captures for steps that did execute. There must be no synchronous export work in GUI callbacks.

    Listen through repeated scene transitions and R restarts with sound on, and inspect existing audio metrics for underruns and unexpected reserve growth. A start action may discard an already submitted effect only at the existing device-buffer boundary; it must not restart the song or insert a new long queue during ordinary play. Preserve the separately tested fifth effect voice and same-tick shield sound behavior.

    Update [README.md](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/README.md) with title behavior, keys, `--skip-title`, capture bypass, extraction and test commands. Put any newly established original-game findings under the existing amiga research organization, separately from port decisions. The final handoff should identify changed files, exact checks run, captured comparison artifacts, measured timing/audio results and remaining fidelity limitations. Do not claim the full title complete while miniature fighters, a stage, or one renderer is still a placeholder. Commit only if requested.
