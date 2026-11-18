# IK+ Top 50 implementation plan

Add the Amiga Top 50 display and joystick initials entry to the Racket game. A completed solo campaign should qualify its final score, show the original messages and initials presentation, and return to the title through the original success or rejection sequence. The table should survive application restarts.

The user selected persistent saving and solo scores only for this implementation. The baseline is `f00bc8a`, `Add local multiplayer to IK+`, inspected on 15 November 2026. The proposed modules, commands, and transitions below describe implementation work.

The game directory is `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game`. Proposed paths in the file map are relative to that directory.

## 1 Player behavior and integration choices

| Situation | Required behavior |
| --- | --- |
| A solo campaign reaches its normal match-over ending | Complete the existing match-over announcement, capture the human's final score, and enter the high-score sequence once. |
| The score qualifies | Show the original qualification announcement, enter three initials, show acknowledgment poses, and return to the title. |
| The score fails the comparison | Show the original rejection and practice messages, then browse the Top 50 and return to the title. |
| The original byte-sum gate bypasses qualification | Follow the source's practice-message, sort, and browser path. Section 4 specifies the unusual arithmetic. |
| The player opens scores from the title | Open the browser using H on the keyboard or Select on the controller. Provide a short title hint using the existing font. |
| The application starts with the proposed `--high-scores` option | Open the same browser directly. This supplies a normal entry point for inspection and rendering checks. |
| A two- or three-human campaign finishes a round or returns to the title | Continue through the existing local multiplayer flow. High-score eligibility requires a campaign that started with exactly one human. |
| A player restarts or abandons an unfinished campaign | Handle the existing restart or title request. Eligibility requires the normal solo match-over event. |
| A qualifying player exits initials early | Finalize accepted characters and retain dots for the remaining positions, save that result, and honor the requested destination. |
| The application reopens | Load the saved table. Use the original defaults on the first launch. |

The direct title shortcut, controller browsing, persistence, and early-exit finalization are port behavior. The original successful entry goes directly back to the title after its acknowledgment sequence. The scrolling browser belongs to the browse-only and rejected-score paths. [Original mode flow](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:13427)

An eligible candidate owns the sole human fighter's score and input assignment. The current public solo mode uses white. Use the original roster to identify this player because round resolution can clear live human flags. Model fixtures with a sole red human should use red's score and controller. The original third-place selector is useful evidence for normal elimination, while the port's explicit solo eligibility prevents an AI score or a formerly multiplayer session from entering the table. [Current retention](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/round.rkt:176)

Treat `--high-scores` as an initial scene selection, mutually exclusive with `--fight`, `--bomb`, `--skip-title`, and the capture modes. `--high-scores-file` configures storage independently of the starting scene. Validate these combinations through the existing command-line error path.

## 2 Source contracts and evidence

Use the R66 source and its retained manifests as the implementation references. The reference image SHA-256 is `009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.

| Source | Implementation responsibility |
| --- | --- |
| [High-score contracts](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/highscore-contracts.md) and [machine-readable cases](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/highscore-contracts.json) | Defaults, BCD scores, qualification, stable ordering, viewport selection, input, clocks, and belt lookup. |
| [Assembly](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:13427) at `$A110..$ADCE` | Complete mode flow, holds, browser animation, border, small glyphs, and publication order. |
| [Special poses](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/special-poses.md:167) | Sign holder `$3F`, initials poses `$30/$31`, empty pose `$57`, and fighter overlap. |
| [Text and high scores](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/text-highscores.md) and [text painter contracts](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/text-painter-contracts.md) | Font indices, text positions, edge pixels, and masked painting. |
| [Sprite contracts](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/sprite-contracts.md) | The border's three-row masked sprites, clipping, and blitter X correction. |
| [Runtime entry evidence](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/highscore-runtime.json) | The recorded 8,900-point qualification and saved `AEX` initials. |
| [Candidate evidence](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/highscore-candidates.json) and [presentation evidence](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/highscore-presentation.json) | Score ownership, the 2,000-point rejection, visible messages, and both browser layer orders. |
| [Fighter beneath rows](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/runtime/highscore-evidence/layer-under-visible/framebuffer.png) and [fighter over rows](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/runtime/highscore-evidence/layer-over-visible/framebuffer.png) | Visual references for layout, colors, sign placement, and overlap. |

The bottom candidate viewport and unusual numeric gates have static contract evidence. Identify their tests as source-derived fixtures. The retained ordinary-play evidence establishes the specific recorded routes. For pixel comparisons, normalize the emulator capture's game area to its logical raster using its capture geometry.

## 3 File map and reuse

| Proposed file or existing location | Work |
| --- | --- |
| `extract-retail-highscores.py` | Extract and verify the small amount of additional original data through the existing listing reader. Support generation and `--check`. |
| `assets/highscore/manifest.json` and `assets/highscore/data.bin` | Package defaults, headings, initials cell offsets, and border artwork with source addresses and hashes. |
| `highscore/bank.rkt` | Validate and load that package using runtime-relative paths. |
| `highscore/table.rkt` | Implement immutable table operations, qualification results, candidate identity, initials updates, and visible windows. |
| `highscore/session.rkt` | Implement the scene phases, clocks, initials loop, browser state, and explicit completion events. |
| `highscore/fighters.rkt` | Adapt the existing fighter state, AI, and animation routines to the original high-score presentation. |
| `highscore/composite.rkt` and `highscore/render.rkt` | Compose the original indexed display and supply the existing raster and GPU presentation paths. |
| `highscore/store.rkt` | Load, validate, and save the persistent table through a serialized background worker. |
| `highscore/tests/` and `tools/test-retail-highscores.py` | Cover the source contracts, persistence failures, ownership, phase transitions, and rendered output. |
| [Fight session](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/session.rkt) | Emit one typed completion request after the existing match-over hold. |
| [Campaign session](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/campaign/session.rkt) | Attach eligibility, final score ownership, and campaign generation to the completion handoff. |
| [Input actions](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/actions.rkt), [player input](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/players.rkt), and [scene controls](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/title/scene-control.rkt) | Add browser actions and route initials through the eligible player's input. |
| [Main application](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt) | Own the table store, enter and leave the scene, service its model, render it, handle recovery, and complete pending saves on close. |

Reuse `fight/bank.rkt` for all 96 fighter poses, shadows, the `scene_font`, palette, scene messages 18–20, and belt data. Reuse `fight/score.rkt` for belt rank and name, `fight/math.rkt` for byte and BCD operations, and `fight/ai.rkt` and `fight/animation.rkt` for browser fighters. Reuse `tools/retail_data.py` and the validated reader in `extract-retail-fight.py` for extraction. [Current extraction](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/extract-retail-fight.py:125)

The nested body and shadow painters in `fight/composite.rkt` need a small reusable interface because the high-score scene inserts rows between fighter draws. Extract those operations into `fight/painter.rkt`, then keep `compose-fight-indices!` as the current caller-facing entry. Expose the existing glyph painter from `fight/hud.rkt` with the font, outline, and masked-paint behavior the score display needs. Verify the existing fight and bonus images through their normal renderers after this refactoring. [Current compositor](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/composite.rkt)

## 4 Table and qualification model

Represent all 51 source rows. Each row contains the two BCD score bytes, three glyph indices, and the candidate marker. Give persisted entries a stable ID for save retries and concurrent application instances. Candidate markers and scene ownership are transient model state.

Initialize the table from the extracted seed. Visible ranks 1–50 start at 10,000, 9,900, and successive 100-point decrements down to 5,100. The workspace row holds 5,000. Preserve the original initials, including dots and the split message beginning `WHY`, `NOT`, `TRY`. The initializer consumes exactly 153 seed bytes. [Defaults](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/highscore-contracts.md:34)

Keep score arithmetic in the representation already used by the game. For a three-byte total, extract the first two bytes as a BCD value in hundreds. Display those digits followed by two zeros. A four-digit BCD value wraps as the existing score code specifies. Belt lookup uses its existing signed-word comparison, including the rank-zero result for score words with bit 15 set. [Score implementation](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/score.rkt)

Implement preparation in this order.

1. Clear the visible candidate markers, replace the workspace score, and mark the workspace candidate.
2. Test `(high + low) & 255`. A zero result takes the source bypass path and retains the workspace initials.
3. Otherwise set candidate initials to three dot glyphs and require the score to exceed visible row 49 strictly.
4. Sort all 51 rows descending by high byte and low byte. Preserve the order of equal rows and move each row's fields together.
5. Recover the candidate by identity and marker. Entry is possible only for a located row in 0–49 whose qualification gate passed.
6. Return the resulting table, candidate row, and an explicit result such as `qualified`, `rejected`, or `byte-sum-bypass`.

Both rejection paths perform the source's common sort. In particular, the documented 679,900-point byte-sum case can enter the visible table with retained workspace initials while skipping entry. Preserve and test that behavior. A stable Racket sort can implement the ordering contract. [Qualification and ordering](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/highscore-contracts.md:237)

Suggested model operations are `make-default-highscore-table`, `prepare-highscore-candidate`, `finish-highscore-candidate`, and `highscore-visible-rows`. Return new values from these operations so a renderer, save request, or test can retain a consistent snapshot.

| Candidate row | First visible row | Selected line |
| --- | --- | --- |
| 0–5 | 0 | Candidate row |
| 6–44 | Candidate row | 0 |
| 45–49 | 45 | Candidate row minus 45 |

Draw up to six rows, stopping at row 49. The bottom candidate window has five entries. Browser starts of 46–49 show progressively fewer rows. [Viewport contract](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/highscore-contracts.md:322)

## 5 Campaign completion and scene ownership

Add a typed `fight-highscore-request` emitted when `fight/session.rkt` finishes its existing `match-over` phase. Keep the terminal phase observable as `finished` for current model callers, and use the existing consumed `scene-request` field to deliver the request once.

The campaign should produce a handoff containing a unique attempt token, campaign generation, original human slot, final total BCD, master tick, fight speed, and final presentation snapshot. Gate eligibility on `retail` rules and exactly one original human. Capture the total after all result and remaining-time awards have completed. Ball and bomb awards are already incorporated into the fighter total through the campaign's existing award path. [Campaign awards and transitions](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/campaign/session.rkt)

At the GUI boundary, create the high-score session before disposing of the campaign's mutable state. Give presentation animation an owned copy of the required fighters, round settings, counters, and RNG state. Use explicit copies for mutable members. The immutable candidate score and input owner remain fixed throughout the scene.

Route high-score stepping before the general campaign branch in `game-single-step!`, and route high-score drawing before `draw-live-scene`'s campaign fallback. Add a scene revision increment at entry, exit, and candidate finalization. The timer's bounded catch-up loop must stop when that revision changes, including a restart or exit that leaves the scene symbol the same.

Consume held controls at every scene boundary. Deduplicate completion using the handoff token and generation. A late store result may finish an already-requested save, while its UI update is accepted only by the matching active scene revision.

## 6 Scene phases and original timing

Use the existing 50 Hz simulation service. Model waits as state and counters advanced by that service. Keep rendering calls free of model advancement. Carry an eight-bit master tick and wrap counter, plus the separate direction-repeat and frame-publication counters.

| Phase | Work and exit condition |
| --- | --- |
| `qualify-message` | Show scene message `$12` for the source's 200-service hold, then place the candidate and enter initials. |
| `reject-message` | Show `$13` for 200 services, then enter `practice-message`. |
| `practice-message` | Show `$14` for 150 services, then sort and start browsing. The byte-sum bypass begins here. |
| `initials` | Draw the candidate viewport, animate the border, and poll the initials state machine. |
| `acknowledge` | Draw pose `$31`, apply the display-clock restart, and wait 40 ticks. |
| `after-entry` | Draw pose `$30`, restart the display clock, wait 100 ticks, then continue until that clock's signed wrap count reaches two. |
| `browse-auto` | Start at row 49, update the two animated fighters, publish a frame, then decrement the first row while the original automatic-scroll conditions hold. |
| `browse-manual` | Apply bounded Up/Down navigation on publication and finish at the original signed wrap threshold of five. |
| `done` | Produce one return-to-title event and release presentation resources. |

The post-entry two-wrap wait uses the clock already reset before the 100-tick hold. Those 100 ticks count toward that wait. The source calls `RestartHighScoreDisplayClock` at `$A2A0` and `$A2BE`, then tests wraps at `$A2E6`. Transcribe that ordering explicitly. [Success sequence](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:13597)

`BeginHighScoreDisplay` masks the master tick to 0–15 and clears wraps. Browser fighter updates and row scrolling follow `WaitAndSwapFightFrame`, using the existing speed table and its strict `elapsed > threshold` publication condition. At normal speed that is five eligible services per ordinary publication. Blink and border updates use their own 50 Hz service work. This distinction prevents fighter motion and scrolling from running five times too quickly. [Publication routine](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:7833)

Represent the source's initial frame-counter values and prepare/publish order in the model. For automated checks, compare tick, phase, viewport, and publication sequences. Source holds describe eligible services, and actual elapsed time can include GUI stalls or pause.

Desktop pause, focus loss, and controller recovery suspend the high-score scene clocks. On resume, reset the host accumulator and require released controls. This port behavior gives a disconnected player time to reconnect without losing their initials timeout.

## 7 Joystick initials entry

The model should accept the existing five-bit Amiga controller code. Its direction nibble is active-low, and bit 4 indicates Fire pressed. Select the code for the eligible human, independent of standings, fighter colors, and high-score rank.

Initialize `selected-glyph` to A (`$11`), `accepted-glyphs` to three dots (`$0C`), character index to zero, and repeat/wrap counters to zero. Sample the current Fire state into the previous state on entry.

Poll in the original order.

1. Test signed wraps against 10. A reached timeout finishes before processing a new press.
2. A released-to-pressed Fire transition accepts exactly one character.
3. Held Fire suppresses direction changes and further acceptance.
4. Released Fire arms the next press. When the signed repeat byte is at least five, clear it and examine horizontal bits.
5. A clear bit 2 decrements the selection. Otherwise a clear bit 3 increments it. Neutral also consumes a ready repeat opportunity.
6. Draw the blink selection and wait for the next simulated service.

Cycle through blank (`$10`) and A–Z (`$11..$2A`). Blank decremented becomes Z, and Z incremented becomes blank. The pure model preserves the source's decrement priority when both horizontal bits are clear. Desktop keyboard and controller input continue through the existing opposing-direction normalization in `input/state.rkt`.

Acceptance stores the glyph, resets selection to A, clears repeat, and masks the master tick to 0–7. The first two acceptances advance the character position and mask wraps to 0–3. The third acceptance finishes before those last two operations. Blink color is 4 for master phases 0–23 and 8 for 24–31.

Timeout commits only the accepted buffer. For example, accepting A and timing out while selecting Z in the second position stores `A..`. Preserve the distinction between the source's final paint glyph and saved initials. After a third acceptance, the final paint uses the reset selection A, while the saved third character comes from the buffer. The following full display redraw uses the saved row. [Initials contract](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/highscore-contracts.md:379)

A stable uninterrupted timeout example takes `2560 - initial-master` ticks after wraps are cleared. Acceptance and display-clock masks alter that sequence, so implement the byte operations directly. Tests should cover signed repeat values around 127/128 as well as the ordinary five-tick cadence.

## 8 Desktop controls and recovery

| Context | Keyboard | NES30 |
| --- | --- | --- |
| Open Top 50 from the title's player-count screen | H | Select |
| Change an initial | Left / Right | D-pad Left / Right |
| Accept an initial | Space | A or B as the combined Fire state |
| Browse rows | Up / Down | D-pad Up / Down |
| Finish browsing | Enter, Space, or Escape | Fire or Select |
| Pause and resume | P | Start |
| Exit initials early | Escape | Select while paused |
| Restart from a score scene | R finalizes any active entry and starts a new solo campaign | Return through the title and use Start |

Keep title browsing available only when the multiplayer join screen is inactive, because Select already clears a seat during setup. Handle the new `highscores` title action explicitly in `service-title-controllers!`, whose current fallback changes player count.

Solo initials use the existing solo keyboard plus selected-controller convention. A/B form one logical Fire button. Pressing B while A remains held must not accept another letter. Other connected controllers cannot accept initials for that player.

For direct browsing, retain the source that opened the screen. Keyboard Escape remains available. Add controller Up/Down browsing as a port adaptation using held state at the publication cadence, with release stopping movement. Treat manual directional input as the transition out of automatic scrolling.

Polling and Start/Select handling remain active during a pause. On unplug, freeze entry clocks and show the existing recovery feedback. Reuse connection generations and neutral arming before a fresh Start resumes. Keyboard fallback follows the existing solo rules. Input suppression, focus loss, and device replacement must never count as a physical Fire release followed by a new press. [Input ownership and consumption](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/players.rkt) · [Controller arming](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/input/state.rkt)

## 9 Original display and animation

Compose at 320×200 with nearest-neighbor presentation through the current viewport. Use the original background, palette by scanline, small font, floor, shadows, and HUD conventions. Retain the terminal solo HUD for its message sequence, and construct the original browser HUD after clearing presentation human flags.

The score headings start at cell `$028A`, or x=80, y=128. The first row uses base `$02B1`, with subsequent rows advancing 40 text cells, or eight scanlines. These positions use the source's five-row font within eight-scanline cells.

| Field | First-row position |
| --- | --- |
| Two-digit rank | x=80, y=136 |
| Three initials | x=128, y=136 |
| Eight-glyph belt name | x=168, y=136 |
| Six score digits | x=240, y=136 |

Extract the 28 English heading bytes at `$AB32` and render the first 27 as the source does. Apply heading color 4, row color 9, leading-zero blanking with small-font glyph `$10`, and the original glyph-edge treatment. The final score digit is always zero. Font blank and dot indices must retain their distinct meanings. [Row painter](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:14426)

For initials, place the qualifying fighter at coarse X=20, facing zero, pose `$30`, and hide the other figures with `$57`. For browsing, place white's TOP 50 sign pose `$3F` at coarse X=18, facing zero. The existing body mapping converts coarse X with `2*x - 32`.

Reproduce the browser setup's retained move argument. Slot 2 initially receives move zero, while slots 1 and 0 receive `$57` and then blank visible poses. Only slots 1 and 2 receive continuing browser animation updates. Set the source's points `[0,1,1]`, target bias 6, response difficulty 2, and initiative difficulty 5. Use the current AI and animation primitives with presentation-owned state. Browser stepping performs the source's presentation updates independently of fight round resolution and score awards.

Preserve the distinction between the presentation human flags and the cached human count inherited from the terminal fight. R29 records cleared flags with the count still equal to one, which affects AI target selection. Direct title browsing should construct a deterministic zero-human presentation state at the selected speed, then apply the browser setup. [Recorded rejection state](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/highscore-investigation.md)

Choose the fighter-2 layer bit once at browser entry from the presentation RNG. Draw fighter 1, then fighter 0. For one bit value draw fighter 2, filter the combined shadows, and draw score rows. For the other draw rows, fighter 2, and then filter shadows. Keep this ordering visible in the compositor interface and test both branches. [Browser drawing order](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:13774)

Implement the initials border from `$A4D0..$A5D4`. Each active service advances phase by two modulo 64. A phase wrap decrements the pattern modulo eight. There are twelve pieces, comprising four across the top, two down the right, four across the bottom, and two up the left. Each uses three rows of masked artwork selected from `$22A9C + 2*((pattern + piece-index) & 7)`.

Derive the border coordinates, source strides, mask, clipping, and screen X correction from `VisitHighScoreBorderPieces` and the existing sprite contracts. Package the eight decoded variants and their masks. Track the border independently of slower fighter publication. Recompose or restore its old pixels on every relevant update so it cannot leave trails. [Border routine](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/source/ikplus.asm:13808)

Cache presentation images by display revision and GPU context. Reuse indexed and RGBA buffers, close replaced Skia images, and rebuild resources on context changes. Exits must release the border and text overlays so subsequent fight and bonus scenes cannot inherit them.

## 10 Persistent storage

Use a versioned JSON document at `(build-path (find-system-path 'pref-dir) "ikplus" "top50-v1.json")`. On this Mac that resolves beneath `/Users/soegaard/Library/Preferences/ikplus`. Add `--high-scores-file PATH` to override the location for tests and alternate profiles. Create the directory when a save is needed.

Store a schema identifier, revision, and 51 ordered rows. Each row stores a stable entry ID, the two score bytes, and exactly three glyph indices. Include the workspace so subsequent rejected or byte-sum-bypass candidates have the same retained-state behavior across launches. Recreate candidate markers and UI state in memory.

Validate row count, field types, unique IDs, valid BCD nibbles, descending ordering, and allowed initials glyphs. Default seeds and generated entries use the same representation. Derive belt names from score at display time. This first save format has version 1, with an explicit error for an unsupported schema.

Perform disk work in one background Racket worker, with immutable messages and completions returned to the eventspace. Begin loading while the title initializes. A browser request that arrives first may show a brief loading status while the timer and input remain responsive. Store failures supply the usable in-memory table and an explicit diagnostic result.

Commit after the third acceptance, timeout, or explicit early exit. For rejection and bypass, commit the source's completed table operation after its common sort. A window-close request during an active qualified entry finalizes the accepted buffer, queues its commit, and completes orderly shutdown when the worker acknowledges success or a reported failure.

Use `call-with-file-lock/timeout` for each read-modify-write transaction and `call-with-atomic-output-file` for replacement. Both are available in the project's Racket checkout. Keep a last-good backup, and exercise replacement failures on supported platforms. The backup supports recovery when the primary file is missing or invalid. [Racket filesystem implementation](/Users/soegaard/Dropbox/GitHub/racket/racket/collects/racket/file.rkt:562) · [Lock API](/Users/soegaard/Dropbox/GitHub/racket/pkgs/racket-doc/scribblings/reference/filesystem.scrbl:1775)

A commit message carries the attempt ID, original score bytes, accepted initials, and qualification outcome. Under the lock, load the latest valid table and apply the candidate operation to it. Update an already-present matching ID idempotently. This avoids replacing another running instance's saved rows with a stale whole-table snapshot. Preserve the current disk order of equal scores. Return the authoritative table and rank to the caller. If an intervening score has displaced the candidate, report that result and display the refreshed table.

Retry a failed transaction with the same attempt ID. Keep failed saves pending in memory and report the path and error in Diagnostics and the terminal. Show a compact score-save failure status when the affected score screen is visible. A malformed primary can be preserved under a distinct recovery filename before a replacement is written. An unsupported newer schema should produce an explicit compatibility error and in-memory operation until the user chooses a compatible file path.

On shutdown, coordinate worker completion through callbacks or events. The GUI must keep servicing events while a bounded file-lock retry is in progress. A storage completion from an earlier scene cannot reopen that scene or reset a current game.

## 11 Frame pacing, scenery, and audio

Add the high-score scene to both raster and Metal dispatch, window naming, Diagnostics, pause handling, FPS selection, and resource cleanup. Keep `scene = 'highscores` explicit so existing bonus fallback branches cannot run accidentally.

Advance the scenery on the appropriate high-score service path and preserve the background across the terminal fight transition. Initials and border work run at 50 Hz, while browser body publication uses the fight pacing threshold. Consume each sampled Fire transition once even if a timer callback processes several simulation steps.

Music continues through messages, initials, and browsing using the existing audio worker. At the scene boundary, retire stale fight effects through the existing generation mechanism. Derive any high-score presentation effect requests from the original call sites and route them through the existing sound service. File loading and saving have their own worker and never execute inside rendering or the audio callback.

Extend the opt-in event trace with candidate submission, qualification result, initials acceptance, phase change, browser viewport, save result, and scene exit. Include the attempt ID, owner slot, and relevant controller generation. These fields support regression diagnosis without adding per-tick terminal output.

## 12 Implementation order

| Step | Deliverable | Completion check |
| --- | --- | --- |
| 1 | Extract the missing tables and border art. Record source addresses and hashes. | Regeneration and `--check` agree, including all 51 default rows and eight border variants. |
| 2 | Implement pure table operations and the initials state machine. | Source cases pass for ties, byte gates, viewport boundaries, Fire edges, timing masks, and timeout placeholders. |
| 3 | Refactor the reusable fighter and glyph painting operations. | Existing fight and bonus rendering tests pass through their normal compositors. |
| 4 | Implement high-score composition, border animation, and browser fighters. | Native-size output matches the source layout and both documented overlap orders. |
| 5 | Implement the complete nonblocking scene model. | Success, rejection, bypass, browse-only, pause, and early-exit routes all terminate correctly. |
| 6 | Implement and test the persistent store worker. | Saves survive reopening, retries are idempotent, and failure/concurrency cases preserve a valid table. |
| 7 | Connect normal solo completion and the title shortcuts. | One natural match-over produces one score attempt, with the correct final total and input owner. |
| 8 | Exercise raster, Metal, keyboard, and the USB NES30. | Confirm entry, browsing, release gates, recovery, saving, and returning to play. |
| 9 | Update the README and controller reference with controls, eligibility, file location, and launch options. | A reader can reach and test both the browser and initials flow from the documented entry points. |

## 13 Automated verification

Use tests that compare independently specified outcomes and existing source fixtures. Keep generated defaults and expected results grounded in the retained manifests.

| Area | Required cases |
| --- | --- |
| Defaults and storage representation | Every default score and initial, visible rank 50 at 5,100, workspace at 5,000, glyph blank/dot distinction, save/load round-trip. |
| Qualification | Candidates 0, 5,000, 5,100, 5,200, 8,900, and 10,000. Existing equal scores stay first. The 679,900 case skips entry and carries workspace initials. Check all documented byte-sum cases. |
| Viewports | All 50 candidate row mappings, boundaries 5/6 and 44/45, and browser starts 45–49. |
| Initials | Held Fire at entry, combined A/B, release/repress, direction while Fire is held, neutral repeat consumption, blank/Z wrapping, third-glyph storage, `A..` timeout, and timeout preceding a simultaneous press. |
| Clocks | Repeat at 4/5 and 127/128, blink at 23/24/31/0, master overflow, acceptance masks, post-entry holds sharing the two-wrap clock, and browse thresholds four/five. |
| Batch independence | Equal model results with one service per callback or batches of up to five. Additional render reads cannot alter letters, animation, or saved rows. |
| Ownership and lifecycle | Sole-white and sole-red model candidates, final bonus/time awards included, original human flags used, one-shot completion, stale generation rejected, and a restarted scene receiving a late save reply. |
| Eligibility | Natural solo completion submits. Local two/three-human campaigns, practice, captures, demo models, and unfinished campaign abandonment follow their specified routes. |
| Persistence failures | Missing file, malformed data, unsupported version, recovery backup, unwritable path, lock timeout, failed replacement, duplicate request, two instances committing, and close during save. Use temporary directories. |
| Rendering | Row positions, small-font masks and outlines, sign/acknowledgment poses, both layer orders, first/last ranks, all border patterns, and disappearance of overlays on scene exit. |
| Recovery | Focus loss and reconnect during initials, neutral rearming, keyboard fallback, preserved accepted buffer, and suspended timeout. |

Import the available 8,900/`AEX` and rejection observations as regression fixtures. Use the recorded snapshot checkpoints and input order for the claims they support. Full CPU-trace equivalence requires the corresponding observer and capture data.

Run the project tests with `/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco` and the collection setup used by `run-macos.sh`. The setup requires a temporary collection directory containing `skia` and `racket-audio` symlinks and a `PLTCOLLECTS` value with its default-search tail preserved. [Development launcher](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh)

From the game directory, the implementation should support these checks after that environment is established.

```sh
python3 extract-retail-highscores.py --check
python3 tools/test-retail-highscores.py
python3 tools/test-retail-fight.py

/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco test \
  highscore/tests/*-tests.rkt \
  fight/tests/*-tests.rkt campaign/tests/*-tests.rkt \
  input/tests/*-tests.rkt title/title-tests.rkt \
  bomb/tests/*-tests.rkt \
  physics/ikplus-ball-tests.rkt physics/ikplus-shield-tests.rkt

IKPLUS_TEST_METAL=1 /Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco test \
  highscore/tests/presentation-tests.rkt \
  fight/tests/presentation-tests.rkt campaign/tests/presentation-tests.rkt \
  bomb/tests/presentation-tests.rkt
```

Run `input/tests/native-tests.rkt` with `IKPLUS_TEST_SDL3=1` to check the native SDL path using its virtual devices. Follow that with the physical NES30 acceptance below. Device-free tests should use the existing controller fixtures. Keep test tables isolated from the user's saved Top 50.

## 14 Manual acceptance and handoff

Start the direct browser in fullscreen using the existing launcher and the proposed options.

```sh
./run-macos.sh --high-scores --renderer gpu --backend metal --fullscreen \
  --high-scores-file /private/tmp/ikplus-top50-acceptance.json
```

Check the original defaults, the sign holder, moving fighters, automatic scrolling, Up/Down browsing, and return to title. Repeat on the raster renderer. Confirm that the bottom window shows only the remaining valid rows.

Exercise initials through an automated integration fixture that drives the real solo-completion transition, followed by a normal solo game. Use the NES30 to select and accept distinct letters, including a blank. Hold Fire across a transition and press A then B without releasing A. Verify one acceptance for each release-to-press cycle.

Test one timeout after a single accepted letter, one unplug/reconnect, and one early exit. Close and relaunch against the same temporary save file and verify the score, exact initials, ordering, and belt. Confirm that rejected scores still reach the browser and accepted scores follow the acknowledgment route back to title.

Play a two-human keyboard/NES30 campaign through both bonuses and return to the title. Its scores should follow the selected solo-only eligibility rule. Check that the bomb red marks and ball brown guide line remain absent after visiting the high-score display, since the shared painter is involved.

The implementation handoff should name the resulting commit, changed modules, test commands and results, screenshots of initials and both browser layers, the tested save path, and any source behavior whose visual or timing validation remains pending. Completion requires verification through the normal solo ending as well as the direct browser entry.
