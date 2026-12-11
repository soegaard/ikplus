# Final reference and navigation guide

This page is the main lookup point for the annotated source edition. It
connects the logical subsystem guides to exact source labels, physical data
ranges and the separate evidence boundary. The assembly remains in original
address order; these indexes do not move or reinterpret its bytes.

## Choose the kind of lookup

| Need | Use |
| --- | --- |
| A term or a distinction | [Glossary](glossary.md) |
| A program subsystem | [Subsystem map](subsystem-map.md) |
| A memory range or representation | [Data-layout index](data-layout-index.md) |
| A guided path through several chapters | [Reading routes](reading-routes.md) |
| Exact labels, addresses and source lines | [Landmark index](landmark-index.tsv) |
| Every maintained runtime-address name | [Symbol index](symbol-index.tsv) |
| Calls, jumps and computed dispatch | [Control-flow index](control-flow-index.md) |
| Stored table counts and marker rules | [Static table catalog](static-tables-and-assets.md) |

## Evidence legend

The documentation uses five different strengths of statement:

1. **Exact storage:** bytes, addresses, instruction encodings, table sizes and
   symbol values reproduced by the source edition.
2. **Code-established behavior:** reads, writes, selector arithmetic and control
   flow demonstrated by the maintained listing.
3. **Perceptual interpretation:** a listening-based description of extracted
   audio, explicitly not an original filename or code-established identity.
4. **Observed runtime behavior:** effects recorded by retained emulator
   experiments in the separate R35 evidence baseline.
5. **Unresolved:** an address, access width or producer is known, but a narrower
   gameplay purpose is not established.

A reconstructed label is a navigation aid. It is not proof of the original
author's name or intent, and a labelled instruction is not automatically an
independent callable routine.

## Reference size

- 17 subsystem entries
- 92 subsystem landmark rows covering 92 distinct labels
- 51 glossary terms
- 43 physical layout rows, including 31 static-table entries
- 8 representation summaries
- 8 recommended reading routes
- 2685 maintained runtime-address names in the full symbol index

## Subsystem summary

| Subsystem | Player-visible result | Primary guide | First landmark |
| --- | --- | --- | --- |
| [Startup, machine ownership and interrupts](subsystem-map.md#startup-machine) | The program starts, prepares its graphics, enables the display and begins servicing frames. | [startup-interrupts-and-frames.md](startup-interrupts-and-frames.md) | `EnterSupervisorStartup` at `$0017A0` |
| [Display publication, Copper programs and palettes](subsystem-map.md#display-copper) | Finished pictures become visible and palette bands change at specific raster positions. | [copper-display-and-palettes.md](copper-display-and-palettes.md) | `RefreshSceneCopperColors` at `$000EC4` |
| [Foreground modes, fight passes and round flow](subsystem-map.md#mode-round) | The game moves between title, fighting, results, high scores and the two bonus games. | [game-modes-and-round-flow.md](game-modes-and-round-flow.md) | `DispatchGameMode` at `$000B38` |
| [Keyboard, joystick and pause control](subsystem-map.md#input-pause) | Players control fighters, toggle options, start games and pause or resume play. | [keyboard-input-and-pause.md](keyboard-input-and-pause.md) | `PollKeyboardAndJoysticks` at `$001A48` |
| [Human control, computer choice and animation](subsystem-map.md#fighter-control) | Fighters walk, attack, recover and react through table-driven move sequences. | [fighter-input-and-animation.md](fighter-input-and-animation.md) | `UpdateAllFighters` at `$00777E` |
| [Fighter drawing, restoration and frame pacing](subsystem-map.md#fighter-rendering) | The three fighters appear in their selected poses without leaving stale body pixels behind. | [fighter-drawing-and-restoration.md](fighter-drawing-and-restoration.md) | `RestoreAndDrawFighters` at `$00648C` |
| [Fighter contact, reactions and scoring](subsystem-map.md#contact-scoring) | Accepted blows trigger reactions, pips, sound and numerical score awards. | [fighter-contact-and-scoring.md](fighter-contact-and-scoring.md) | `CheckAllFighterContacts` at `$007666` |
| [Fight HUD, feedback, belts and shadows](subsystem-map.md#fight-presentation) | The HUD, score feedback, belt colors and shadows track the current fight. | [fight-hud-feedback-and-shadows.md](fight-hud-feedback-and-shadows.md) | `RefreshPublishedFrameHud` at `$00662E` |
| [Round results, continuation and high scores](subsystem-map.md#round-highscore) | The game announces results, asks for continuation and accepts initials for qualifying scores. | [round-results-and-highscores.md](round-results-and-highscores.md) | `SelectRoundResultMessage` at `$005E04` |
| [Messages, text bytecode and localization](subsystem-map.md#messages-localization) | Bordered speech panels, short overlays and localized text appear over the scene. | [messages-and-localization.md](messages-and-localization.md) | `DrawAuxiliaryMessage` at `$001F1C` |
| [Title preview, particles, puzzle and panels](subsystem-map.md#title) | The title sequence changes from fighter preview to particles, logo, puzzle, credits and help panels. | [title-animation-and-panels.md](title-animation-and-panels.md) | `RunTitlePresentation` at `$0024AC` |
| [Water and ambient scenery](subsystem-map.md#water-scenery) | The shore, foam, reflection and small background events continue behind the main scene. | [water-and-ambient-scenery.md](water-and-ambient-scenery.md) | `StepWaterAndScenery` at `$018C42` |
| [Ball-and-shield bonus](subsystem-map.md#ball-shield) | The player deflects incoming balls with a movable shield until success or a body hit. | [ball-and-shield-bonus.md](ball-and-shield-bonus.md) | `EnterBonusRound` at `$00B706` |
| [Bomb bonus](subsystem-map.md#bomb) | The player kicks timed bombs away while explosions and fragments cross the scene. | [bomb-bonus.md](bomb-bonus.md) | `EnterBombBonusRound` at `$00C5AC` |
| [Sampled effects and music](subsystem-map.md#audio) | Attacks, reactions and bonus events trigger samples while the music continues independently. | [music-and-sound.md](music-and-sound.md) | `RequestSoundEffect` at `$00159A` |
| [Packed art, planar painters and text](subsystem-map.md#graphics-text) | Background art, fighters, text and masked objects are composed into the interleaved planar framebuffers. | [graphics-text-and-packed-art.md](graphics-text-and-packed-art.md) | `ConvertPackedWordsToScanlinePlanes` at `$001BF8` |
| [Shared waits, randomness and low-level utilities](subsystem-map.md#shared-services) | These helpers have no independent scene; they support timing, drawing and table-driven choices. | [shared-low-level-utilities.md](shared-low-level-utilities.md) | `WaitVBlankTicks` at `$00773C` |

## Machine-readable companions

[navigation-reference.json](navigation-reference.json) is the maintained
authority for the glossary, subsystem landmarks, curated layouts and reading
routes. [source-index.json](source-index.json) remains the full symbol and
control-transfer inventory. [static-table-catalog.json](static-table-catalog.json)
remains the authority for the 31 cataloged static table groups.

The generated documents are checked against those files, the source listing and
the exact line at which each landmark is defined.
