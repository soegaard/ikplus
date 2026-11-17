# IK+ Christmas mode implementation plan

Add an original, opt-in Christmas theme to the Racket game. The first release provides XMAS activation, falling snow, Santa hats on full-size characters, lights on the courtyard tree, and baubles in the ball bonus. Movement, collision geometry, scoring, progression, controller ownership, music, and sound effects retain their current behavior.

This is an implementation handoff, not a record of completed work. The inspected baseline is commit `e268919`, `Add Amiga animated pause and shared scenery scheduler`, on 16 November 2026. The game directory is `/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game`. Proposed paths below are relative to that directory unless written as absolute links.

## 1. Player-visible behavior and scope

| Situation | First-release behavior |
| --- | --- |
| Ordinary launch | Christmas mode is off. There is no date-dependent activation. |
| Type XMAS on the title, outside player assignment | Toggle Christmas mode. Show `MERRY KICKMAS` when enabled and `CHRISTMAS OFF` when disabled for 100 serviced ticks. Use the existing pixel font. |
| Enter a game or let the idle demo run | Retain the selected theme through fights, results, both bonuses, Top 50, initials entry, and subsequent title visits. |
| Press R or return to the title | Retain the theme. Restarting a campaign must not turn it off or reseed its snow. |
| Quit and reopen | Start with the theme off unless explicitly launched with the new `--christmas` option. No preference-file or high-score schema change. |
| Active courtyard scene | Show sparse snow and tree lights, behind the characters and text. Apply hats to full-size people. |
| Ball bonus, campaign or practice | Use festive versions of all eight ball designs, with all nine phases. Keep the original fighter, shield and ball collision data. |
| Animated fight pause | All six fighter copies wear hats. Snow and lights continue alongside the existing scenery and music. |
| Full freeze, including controller recovery | Snow and light phases freeze. The existing N single-step advances them once when stepping is allowed. |
| Title presentation | Add snow in empty background pixels and the activation notice. Keep the existing title sequence, timing, music and miniature-fighter silhouettes. |
| Diagnostic scenery hidden | Hide courtyard snow and lights with the scenery; hats and baubles remain visible. |
| Background animation disabled | Hold snow and light animation in place; retain the static decorative art. |

The title's miniature fighters use a separate monochrome capture/history pipeline. Adding hats to those miniature silhouettes is deferred; this release covers full-size fighters, bonus defenders, sign holders, and speaking characters. This scope boundary must be stated in the README and acceptance report.

Also defer hat knock-off physics, gift-wrapped bombs, new visitors, a wreath shield, new music or bell effects, German holiday messages, persistent settings, calendar activation, and a controller-only activation shortcut. Keyboard activation can be followed by normal NES30 play. The CLI option supports direct scene testing and controller sessions without typing the secret every time.

The secret must work without opening Diagnostics. Preserve the current default of hidden diagnostics and overlays, existing audio preferences, and the user's keyboard/controller assignments. Do not reintroduce E/D/C and K/L.

## 2. Relevant current architecture

| Existing code | Why it matters |
| --- | --- |
| [main.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/main.rkt), `input-canvas-mixin`, `keyboard-action!`, `dispatch-scene-action!` | Fresh key edges reach scene actions here. M is already master mute; XMAS must be intercepted before this dispatch. |
| [title/scene-control.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/title/scene-control.rkt) | Existing key mapping, including title play, practice scenes, and global shortcuts. Preserve its behavior outside a recognized secret prefix. |
| `main.rkt`, timer loop, `title-single-step!`, `game-single-step!`, `advance-one!` | The application runs bounded 20 ms services, with at most five catch-up services. Cosmetic animation needs the same accepted service boundaries. |
| `main.rkt`, `draw-fight-backdrop!` and `draw-scene` | Courtyard composition exists in a shared fight path and a separate ball-bonus path. Both need Christmas scenery. |
| [fight/painter.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/painter.rkt) | Full-size body painting, mirroring across the full 80-pixel width, ordered overlapping bodies, and floor shadows. Insert hats into individual body drawing. |
| [fight/composite.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/composite.rkt), [fight/render.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/fight/render.rkt) | Indexed composition, per-scanline colors, and cached CPU/Metal images. Hats require stable colors and costume-aware cache keys. |
| [highscore/composite.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/highscore/composite.rkt), [highscore/render.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/highscore/render.rkt) | The Top 50 changes body/table order depending on its phase. Hats must respect that existing order. |
| [bomb/render.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/bomb/render.rkt) | Own cache and palette, but shared fight compositor. Bomb explosions also occupy fighter-pose slots and must not receive hats. |
| `main.rkt`, `draw-scene` | Ball practice draws separate 80x100 PNGs; campaign bonus draws the fight image. Both paths must use the same hat placement data. |
| [title/render.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/title/render.rkt) | Retains decoded 320x200 CPU pixels even when uploading to Metal. These can supply a background-only snow mask without GPU readback. |
| [scenery/session.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/scenery/session.rkt) | One source-driven event scheduler. Christmas weather and lights must not take an event slot or consume its random values. |
| [physics/ikplus-ball-core.rkt](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/physics/ikplus-ball-core.rkt) | Ball designs are 0..7, phases 0..8, and phase direction follows horizontal velocity. Some states exchange designs 0 and 1. Preserve those selections. |
| `assets/balls_and_head_atlas.png` | Actual dimensions are 144x88: nine 16x11 cells across, eight designs down. The Christmas atlas must match this layout exactly. |

The source pose catalog has 96 entries, 85 drawable. Poses `$49..$51` are nine bomb explosion images; `$3F` holds the Top 50 sign; `$46..$48` and `$52..$54` are speaking characters. See [special-poses.md](/Users/soegaard/Dropbox/GitHub/ikplus/amiga/ikplus-amiga-source-r66/docs/special-poses.md). Do not assume every drawable pose is a fighter's head, or substitute move IDs for pose IDs.

## 3. New modules and data

Keep the new feature in a small `christmas/` directory. Avoid putting its state into fight, campaign, or original scenery models.

| Proposed file | Responsibility |
| --- | --- |
| `christmas/activation.rkt` | Pure XMAS prefix recognizer with caller-supplied timestamps and explicit consumed/pass/toggle outcomes. |
| `christmas/state.rkt` | Application-lifetime enable flag, style revision, cosmetic clock, seed, notice lifetime, and immutable display view. No GUI, SDL, Skia, audio or gameplay RNG dependency. |
| `christmas/assets.rkt` | Load and validate the new art schema, per-pose hat placements, fixed palette, light positions, and bauble layout. |
| `christmas/hats.rkt` | Pure lookup and pixel emission for a hat patch at a published pose, origin and facing. Shared by indexed composition and practice rendering. |
| `christmas/render.rkt` | Skia snow/lights/static-accent rendering and cached CPU/GPU resources for practice hats and baubles. |
| `fight/palette-indices.rkt` | Centralize existing extended indices and new hat colors so painter, HUD and palette generation agree without circular imports. |
| `assets/christmas/art.rktd`, `assets/christmas/manifest.json` | Authored pixel data, anchors, bulb coordinates, palettes, provenance and schema/version information. |
| `assets/christmas/baubles.png`, optional generated hat atlas | Derived assets built from the authored data. Do not overwrite original PNGs or retail banks. |
| `tools/build-christmas-assets.rkt` | Deterministic builder and `--check` validation. Builds separate Christmas assets only. |
| `tools/christmas-contact-sheet.rkt` | Pose/facing contact sheets, a 72-cell bauble sheet, and native-resolution scene previews. |
| `tools/christmas-smoke.rkt` | Bounded headless integration checks and explicit raster/Metal window modes. |
| `christmas/tests/` | Activation, model, asset, presentation and integration tests at the real boundaries described below. |

Treat new art as original project content, with provenance such as `original IK+ port Christmas artwork`. Keep retail source hashes and extraction outputs unchanged. Commit authored source data along with generated assets so another worker can reproduce them.

## 4. Mode ownership and lifecycle

Create one Christmas state alongside the application's other launch-level state. Suggested operations are `make-christmas-state`, `christmas-set-enabled!`, `christmas-step!`, `christmas-view`, and `christmas-reset-prefix!` on the separate recognizer. Final names can follow repository conventions, but preserve these ownership rules:

1. A fresh process starts disabled; `#:christmas?` on `launch` and `--christmas` explicitly enable it.
2. Enabling creates a reproducible set of snow parameters from a dedicated fixed seed, resets the cosmetic animation to tick zero, increments a style revision, and starts the notice. Disabling increments the style revision and starts the off notice.
3. R, scene changes, bonus participant changes, score browsing and attract transitions retain the enabled flag and running cosmetic phase. They clear any incomplete activation prefix.
4. Paint callbacks only read the current view. They never step particles, change bulb phases, consume random values, or change the enabled flag.
5. A full freeze stops the cosmetic clock. Animated fight pause continues it. Existing permitted single-step advances it once.
6. Background-animation disable holds the weather/light clock. Notice lifetime can use its own accepted-service countdown so a notice can expire while background animation is disabled.
7. Loading assets, recreating a Metal context, changing window size and opening Diagnostics do not step this state.

Factor a small application-service wrapper around the existing title/game branch so both the timer's catch-up loop and manual single-step use it. Preserve the return value carrying the existing sound intent. Advance Christmas once for each actually executed service, including a service that crosses a scene boundary. Do not advance it for dropped catch-up time, paint notifications, controller polls, startup audio waits, or callbacks that only update labels.

Do not attach Christmas stepping to `scenery-service-step!`: title services do not use that path, and capture sessions intentionally route scenery differently. The existing scheduler's event ID, request queue, clocks, seed, and random-call count must remain identical with Christmas on and off.

## 5. XMAS input handling

Recognition is available only on the actual title presentation while the main game canvas has focus, outside player assignment and recovery UI. It is unavailable during fights, bonuses, Top 50, and initials entry.

Use a case-insensitive sequence of fresh letter-down edges: X, M, A, S. Allow Shift for uppercase. Do not recognize Control/Alt/Meta-modified letters or pasted text. Ignore releases and key-repeat edges for recognition; releases must still reach the normal input-state bookkeeping. Modifier-only events must not break an otherwise valid shifted sequence.

Use a two-second maximum gap between accepted letters, measured with a supplied monotonic timestamp. The GUI supplies its clock; unit tests supply exact times. A timeout silently drops the prefix. Expire it on the next event as well as any optional maintenance call, so a frozen title does not permit a stale prefix indefinitely.

Routing order:

1. Keep the existing release handling and `player-input-press-key!` freshness test.
2. Check eligibility and send the fresh key to the recognizer before `keyboard-action!`.
3. Consume an accepted prefix letter. In particular, M inside XM must not toggle sound.
4. A completed sequence toggles once, clears the prefix, updates the notice and requests a frame. It does not restart title/music, reset scenery, collect garbage, or start a campaign.
5. A mismatching key clears the prefix and goes through normal dispatch in the same event. If that key is X, treat it as a new prefix instead.
6. Consumed prefix letters are never replayed later. For example, XM followed by a timeout must not cause a delayed mute.
7. A standalone M still mutes. Enter, Space, Escape, R, F1 and title player selection retain their normal actions if used during an incomplete sequence.

Reset the prefix on focus loss, any scene/assignment boundary, controller or mouse start, restart, and close. Do not clear controller assignments or manufacture Fire/Start edges. A held final S cannot toggle repeatedly; all four letters need fresh edges again.

Draw the centered notice in the 320x200 title image area, immediately above the existing player-selector footer. Reserve a small opaque strip only while the notice is present, avoid the 16-pixel selector area, and let player-setup/recovery UI take priority. Check all title stages visually. Use only glyphs supported by `retail-character-index`.

The secret need not become a title menu item. Document it in the README and show a simple `Christmas: on/off` line in Diagnostics. Add one optional trace event per toggle; do not log each snowflake or service.

## 6. Snow design and stepping

Use sparse, opaque pixel snow: start with 48 flakes in two depth groups. Most are single pixels; a small minority can use two-pixel shapes. Use restrained white and pale blue-gray shades from a fixed pixel palette, with no blur, gradients or smooth circles.

Generate each flake's starting X/Y, drift, fall rate and sway phase once from an independent cosmetic PRNG. Prefer a deterministic function of `(initial parameters, weather tick)` for subsequent positions. A suitable implementation uses sixteenth-pixel integer positions, horizontal wrapping, vertical wrapping over a 200-pixel domain, and a small integer sway table. Round only at final native-pixel placement.

Initial target speeds are roughly 8–20 pixels per second, with horizontal drift slower than descent. Make constants easy to tune after viewing at native size and fullscreen. Keep the count and memory bounded; there is no accumulation simulation, collision, variable-rate spawning, or shared call to Racket's ambient `random`.

Courtyard rules:

- Clip snow to the native scene and exclude HUD rows 0..15 and floor-shadow rows 192..199.
- Draw after the complete existing backdrop/ambient pass and before characters, balls, shields, score tables and messages.
- Snow may cross the tree and sky but must not obscure a fighter, bomb fuse, ball, shield edge, initials cursor or HUD glyph.
- Optional fixed one-pixel snow caps on selected branch/stone tops belong to the authored decorative overlay. Keep them sparse, outside the floor-shadow strip and outside animated water areas. They do not grow over time.

On the title, show snow only in empty black background pixels. Extend `title/render.rkt` to expose a reusable background eligibility mask derived from its already-decoded CPU pixels. Compute/update that mask only when the title image revision changes, or when first needed after activation. Require a small clear neighborhood around a flake so it does not fill black holes in letters or trim text edges. No GPU readback is needed. Draw title snow after the title image and before selectors/notices; leave the original title renderer cache independent of the snow clock.

## 7. Santa-hat artwork and pose coverage

Create new red/white pixel-art hats. Use a small dark-red shade and gray trim shadow for readability on red fighters and light backgrounds. Retain recognizable faces and the white/red/blue uniform colors. The first release has attached hats with no separate physics, wobble timer or detached objects.

Author explicit placement data keyed by the original visible pose ID. Do not locate the head by taking the topmost opaque pixel: in kicks, flips and knockdowns that can be a foot or hand.

Each of the 96 pose entries must have either:

- a patch/hat variant, local top-left position, and any pose-specific occlusion clipping; or
- an explicit `none` with a reason, such as explosion, empty pose, or completely hidden head.

Use canonical unmirrored fighter-local coordinates, with the existing body origin at screen Y=96. The fight bank has 80x96 raster data; practice PNGs have 80x100 padding. The same anchors must work for both. Allow a small signed local offset if a hat needs to extend beyond the stored body bounds; clip at scene boundaries rather than silently clipping to the body raster.

For facing reversal, mirror each resulting local pixel using `79 - local-x`, including the patch's width. Mirror the complete authored patch/occlusion treatment, not just the anchor. Do not use cropped-body width or a pose-dependent bounding box as the mirror axis.

Required coverage:

- All normal full-size fighter poses, including bows, jumps, inverted flips, hit reactions and prone poses.
- Shield poses `$18`, `$23`, `$22`, `$3A`, both facings, plus all bonus hit-reaction poses.
- The Top 50 sign holder `$3F` and the regular/alternate speaker pose sets.
- All six animated-pause bodies through their existing ordered draw list.
- No hats on explosion poses `$49..$51`, empty/zero-pointer entries, signs themselves, balls or fragments.

Place the hat during each person's body painting, before later bodies or foreground overlays. Use per-pose clipped patches where a raised arm belongs in front of the hat. Preserve the existing body order so a nearer fighter naturally covers a farther fighter's hat. Do not draw all hats in a final overlay pass.

Hats are visual additions: original body pixels, contact shapes, collision masks, ball/shield coverage, fighter bounds used by AI, and floor shadows remain unchanged. A decorative hat tip is not a new hit target. Validate this with a boundary collision fixture rather than relying only on an untouched-file check.

Generate contact sheets with original body, hat overlay, and combined result for both facings. Inspect every mapped pose at native scale and enlarged nearest-neighbor scale. Include overlapping fighters, sign-holder/table order, speaker/decoration order, and floor-clipped knockdowns. Placement review is a required implementation step.

## 8. Hat renderer integration and palette safety

The indexed renderer already uses indices 16/17 for the third human's uniform/belt and 18 for local text. Reserve fixed additional indices 19..22 for Christmas red, dark red, white and trim gray. Centralize these definitions and total palette width; remove the assumption that `local-ink-index + 1` is the whole palette size.

For the new entries, return the same RGB on every scanline. Do not reuse changing belt colors, the Top 50 border colors, or lower-scene bomb palette slots. With Christmas disabled, the resulting visible RGBA bytes must remain identical despite the larger unused lookup table.

Add an optional costume argument, defaulting to false, through:

1. `fight-renderer-image!` → `compose-fight-indices!` → `make-fight-painters!`.
2. `highscore-renderer-image!` → both branches of `compose-highscore-indices!` → the same painter.
3. `bomb-renderer-image!` → `compose-fight-indices!` and its palette/cache.
4. The campaign ball presentation's existing fight renderer.

The `body!` painter can emit the hat immediately after the body raster, using the same pose, origin and facing. Suppress non-person poses via the explicit asset classification. The speaker path must receive hats as well as the normal fighter loop. Do not add the costume to `fight-display`, fighter state or simulation snapshots.

For ball practice, draw the same hat patch immediately after the standalone fighter PNG and before the balls/shield, using `fighter-placement` and the full 80-pixel transform. A cached hat atlas can supply this Skia draw. Keep the indexed and Skia renderings pixel-identical for identical pose/origin/facing inputs.

Include enabled/style revision in fight, high-score and bomb cache keys. Do not include the snow/light clock in those keys: weather animation should not force a new full fighter image upload at 50 Hz. Toggling on and off must invalidate costume output even if the gameplay picture is otherwise unchanged.

## 9. Tree lights

Author approximately 24–32 bulb positions on the existing tree's visible branches at native 320x200 coordinates. Inspect `assets/game_background.png` directly when selecting positions. Keep bulbs off the sun, torii, water, text bands and floor strip. A subtle fixed dark wire or small branch accents may connect them if useful at native scale.

Use red, green, yellow and warm white with one-pixel cores and, sparingly, a second highlight pixel. Keep lights crisp and opaque. Twinkle four staggered groups through a small dim/bright table, advancing about every 25 weather ticks. This produces a slow two-second cycle rather than rapid whole-tree flashes.

Draw lights as part of the backdrop, above the static tree but before existing moving ambient creatures and leaves. Snow follows the existing ambient pass. Keep original water, foam, reflections, restoration patches and ambient ordering intact; split the existing backdrop helper only as needed to insert these passes.

Use the same tree-light drawing helper from `draw-fight-backdrop!` and the scenery portion of ball `draw-scene`. That covers normal fights, animated pause, results, both bonuses and Top 50. Do not create a Christmas event ID or alter source event priorities. Static bulbs and phase lookup should require no random draws after initialization.

## 10. Ball-to-bauble asset mapping

Create a second 144x88 atlas with the exact same 8-design by 9-phase layout and 16x11 cells. Continue to select frames using the existing `sprite` and `phase` values and the existing screen transform.

Use the current design identities to preserve recognition: blue/red, red/white, red/dark, blue/yellow, white/black, white/gray, blue/navy, and the rolling-head design. Give them distinct stripes, bands or small ornament patterns. Treat the last design as a Santa-face bauble inside its existing silhouette. Keep every design recognizable throughout its nine-phase cycle.

For each cell, copy the original per-pixel alpha coverage exactly, including internal transparent pixels and partially occupied edge columns. Change color/pattern pixels only within that coverage. A cap/hook motif must fit inside the existing opaque shape; there is no protruding hanger. Do not make all silhouettes uniformly circular or fill the rolling head's transparent gaps.

Keep unchanged:

- Ball type/design numbers, special 0/1 swaps, phase count and phase direction.
- Spawn schedule, speed, gravity, bounce rules, deflection, score and hit reactions.
- The 16x11 origin, half-pixel placement behavior, contact masks and floor shadows.

The art builder must check all 72 cells and compare their decoded alpha bytes with the original atlas. Do not regenerate physics masks from festive art. The existing collision research limitations are separate from this feature.

Switch only the atlas used in `draw-scene`. Both campaign and practice pass through this ball-drawing block. Diagnostic trails, selection boxes and labels remain governed by their existing options. Add a side-by-side sheet of all normal/festive designs and phases to review color identity, rotation continuity and contrast against the courtyard.

## 11. Composition and native resources

Courtyard composition should be:

1. Original background plus authored static accents/tree lights at their appropriate backdrop position.
2. Existing water/foam/reflection and ambient passes in their current relative order.
3. Snow.
4. Existing shadows and scene character image, with hats embedded in each person's ordered draw.
5. Existing bonus balls/baubles, shield, foreground effects, HUD and scene overlays in their current order.

The bullet list describes insertion points; it is not permission to reorder original restoration or shadow operations. Test fight, ball practice and campaign separately because their current pipelines differ. Top 50 must retain its existing blue-fighter/table ordering.

Keep a clearly owned Christmas resource bundle separate from the immutable original art. Load/validate CPU metadata once. Create optional Skia images once and upload GPU textures only inside the active context, following `upload-art-set`'s partial-failure cleanup pattern. Retain CPU originals for raster use and context recreation.

Close every Christmas GPU image on context replacement and all CPU/GPU images on window close. Toggling may keep a bounded set of reusable textures for the window's lifetime; it must not accumulate one set per toggle. No image generation, PNG decode, full-screen weather texture upload, or asset-file read in steady-state paint or service loops.

Use the existing 320x200 logical surface and one nearest-neighbor presentation upscale. The title still uses its existing 216-pixel presentation height including selectors. No new OS window, worker thread, audio callback, eventspace or timer is required.

## 12. Captures, diagnostics and CLI

Add `#:christmas? [#f]` to the test-support `launch` API and `--christmas` to normal CLI parsing. This is an explicit development/user convenience, not a default change.

The original periscope, ambient, bird, Pac-Man and leaf-eater capture workflows must continue to export original art. Reject CLI combinations of `--christmas` with those capture flags or isolated `--ambient` previews, with a clear argument error. If a diagnostic capture is started interactively while the theme is enabled, temporarily suppress Christmas drawing and hold its weather clock for that capture's lifetime, retaining the preference for ordinary play afterward.

Use the new Christmas contact-sheet/smoke tools for festive captures. Do not write Christmas images into existing original-reference capture directories. Preserve all existing debug overlay defaults and the R-triggered trace behavior.

Diagnostics can report the theme flag, style revision and weather tick in the existing throttled update. Optional GUI traces should record a toggle and identify whether the run is themed, without adding per-frame formatted diagnostic strings. Do not change the real high-score store during testing.

## 13. Verification requirements

### Input and lifecycle

- XMAS and shifted XMAS toggle exactly once; releases/repeats do not toggle.
- M alone still mutes; M in a valid prefix does not. An abandoned prefix never mutes later.
- Timeout, wrong key, repeated X, held final S, modifier chords and focus loss behave as specified.
- Enter/Space/R/Escape and controller start during a prefix retain their existing actions and clear it.
- Typing the same letters during a fight, player setup or initials entry does not enable the mode or consume controls that those screens need.
- Theme persists through R, title return, a complete idle cycle, human campaign transitions and multiplayer bonus turns; a new launch defaults off.

### Simulation invariance

Run paired deterministic replays with identical gameplay seeds, inputs and sound settings, one themed and one normal. Compare published fighter state, contact/score events, ball/bomb motion, bonus completion, progression, audio intents, and scenery RNG/event traces. Exercise the real integration adapters so the test can catch an accidental extra service or shared RNG use.

Run dense versus sparse/repeated painting at the same accepted service counts. Weather/light positions must match, and model state must not change during painting. Test animated pause, safety freeze, N step, background-animation disable and dropped catch-up time separately.

### Artwork and rendering

- Every pose has an explicit hat decision; explosions/empty poses emit no hat pixels.
- Verify known left/right anchors, upside-down and prone examples, negative offsets, full-width mirroring, and scene clipping with independently chosen expected pixels.
- Check hat overlap behind another body, raised-arm clipping, Top 50 table order, speakers, and all six pause copies.
- Compare practice and campaign hat positions for the same shield/reaction poses.
- Check all 72 bauble cells for exact alpha equality and valid atlas coordinates.
- Verify stable hat colors for all player slots and representative white, green and black belts, including bomb palettes and lower scanlines.
- Compare Christmas-off full RGBA output against existing fixtures; do not bless changed normal images.
- Compare deterministic Christmas raster/Metal pixels at native resolution. Test same-frame toggling to expose stale caches and a recreated GPU context to expose stale resources.
- Snow stays behind gameplay objects and clear of HUD/initials; title snow respects its eligibility mask and footer.

### Native and performance checks

Use bounded native smoke runs modeled on `tools/pause-scenery-smoke.rkt` and `attract/tests/window-tests.rkt`: the actual `test-support` launch, real key-down/up events through the canvas, fake controller fixtures where appropriate, temporary score files, and guaranteed window cleanup. Cover both raster and Metal.

Measure a fixed 30-second baseline and themed run with the same renderer/scenario. Compare timer/render p95 and maximum durations, catch-up bursts, allocation/resource growth and existing audio underrun diagnostics. Target no additional missed 20 ms service budget attributable to theme work and approximately 1 ms or less added p95 rendering cost on the test Mac. Report measurements rather than claiming the target without a run. Do not modify frame pacing or audio buffering to conceal an expensive theme.

No native-resource count should grow across repeated on/off toggles or scene cycles. Inspect fullscreen and windowed nearest-neighbor scaling. Manual acceptance includes keyboard plus NES30, a two-player fight-to-ball transition, every shield row/side, a knockdown, animated pause, bomb explosions, Top 50 and one full idle cycle. Ask the user for visual feedback only after the five requested features are implemented and the checks pass.

## 14. Implementation sequence

| Milestone | Deliverable | Exit condition |
| --- | --- | --- |
| 1 | Christmas state, pure recognizer, CLI/launch flag, title notice | XMAS works through the actual input dispatcher; M/restarts/scene boundaries remain correct. |
| 2 | Original artwork data and builder | Complete pose classification, inspected hat sheets, 72 alpha-compatible bauble cells, and authored tree positions. |
| 3 | Shared hat painting, palette indices and cache integration | Correct people/poses/facings in fight, pause, Top 50, bomb and both ball paths; no hats on explosions. |
| 4 | Snow clock, title background mask and tree lights | One cosmetic update per service, correct freeze behavior, all courtyard paths covered, no scheduler/RNG changes. |
| 5 | Ball atlas selection and capture isolation | Campaign/practice baubles work with unchanged contacts; original capture workflows remain original. |
| 6 | Regression, native checks, screenshots and README | Full acceptance matrix and measured performance results; no normal-mode pixel or behavior regressions. |

Prefer small reviewable changes in this order. Do not implement the deferred holiday features while doing this work. The title miniature limitation is explicit; an undocumented missing hat on a full-size pose is not an acceptable shortcut.

## 15. Commands and handoff checklist

Use the sibling development Racket and matching raco:

- `/Users/soegaard/Dropbox/GitHub/racket/racket/bin/racket`
- `/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco`

Follow [run-macos.sh](/Users/soegaard/Dropbox/GitHub/ikplus/ikplus-bonus-game/run-macos.sh) for `PLTCOLLECTS`: create a temporary collection directory with `skia` and `racket-audio` links to the sibling checkouts, prepend it while preserving default collections, and clean it up afterward. Do not use an unrelated installed Racket. Native GUI commands require the environment's normal GUI permission.

After implementing the proposed tools/tests, run from the game directory with that collection environment:

```sh
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/racket tools/build-christmas-assets.rkt --check
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco test christmas/tests
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco test title/title-tests.rkt fight/tests campaign/tests highscore/tests bomb/tests input/tests game/tests scenery/tests
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/raco test physics/ikplus-ball-tests.rkt physics/ikplus-shield-tests.rkt physics/ikplus-bonus-session-tests.rkt physics/ikplus-hit-reaction-tests.rkt
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/racket tools/christmas-smoke.rkt --headless
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/racket tools/christmas-smoke.rkt --native raster
/Users/soegaard/Dropbox/GitHub/racket/racket/bin/racket tools/christmas-smoke.rkt --native metal
```

The headless smoke must include the paired theme-on/off model replay, lifecycle transitions, and sparse-paint checks; a standalone snow simulation is insufficient. The native modes must exercise input dispatch, resource loading and actual presentation. Add the optional Metal presentation test flag consistently with existing tests where needed.

Useful manual launches once the option exists:

```sh
./run-macos.sh --renderer gpu --backend metal --fullscreen
./run-macos.sh --christmas --fight --renderer gpu --backend metal --fullscreen
./run-macos.sh --christmas --skip-title --renderer gpu --backend metal --fullscreen
./run-macos.sh --christmas --fight --players 2 --renderer gpu --backend metal --fullscreen
./run-macos.sh --christmas --bomb --renderer raster
```

Use the first launch to test actual XMAS activation. Sound stays governed by existing flags; no holiday audio is introduced. Use a temporary `--high-scores-file` for automated/replay checks that can reach initials entry.

Before editing or committing, recheck Git status. At planning time `.gitignore` is modified, `amiga/` is untracked, and `PAUSE-SCENERY-IMPLEMENTATION-PLAN.md` is untracked. Preserve that unrelated work. This plan and future Christmas files should be staged explicitly when a commit is requested.

Completion requires a reversible secret toggle, visible snow/lights, correctly placed full-size Santa hats, and all bauble variants in both ball modes, with normal-mode visual parity and gameplay invariance demonstrated. The implementation report must name tests actually run, link representative screenshots/contact sheets, record performance observations and any remaining limitations, and leave the game ready for a fullscreen user check.
