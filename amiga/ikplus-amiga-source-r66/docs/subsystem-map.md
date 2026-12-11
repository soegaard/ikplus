# Subsystem map

The source is stored in address order, but the game is easier to read as a set
of cooperating foreground, interrupt, drawing and data services. Each entry
below gives a small set of verified landmarks rather than claiming that every
nearby label is a separate subroutine.

## Overview

| Subsystem | Main responsibility | Primary guide |
| --- | --- | --- |
| [Startup, machine ownership and interrupts](#startup-machine) | Takes control of the machine, separates cold and warm startup, prepares persistent data, installs interrupt paths and enters the foreground dispatcher. | [startup-interrupts-and-frames.md](startup-interrupts-and-frames.md) |
| [Display publication, Copper programs and palettes](#display-copper) | Chooses physical framebuffers, publishes completed frames, selects Copper programs and patches scene or title colors. | [copper-display-and-palettes.md](copper-display-and-palettes.md) |
| [Foreground modes, fight passes and round flow](#mode-round) | Dispatches the active foreground mode, runs one normal fight pass, advances rounds and selects results or bonus modes. | [game-modes-and-round-flow.md](game-modes-and-round-flow.md) |
| [Keyboard, joystick and pause control](#input-pause) | Samples the physical inputs, translates joystick directions into move requests, handles global key commands and enters or leaves pause mode. | [keyboard-input-and-pause.md](keyboard-input-and-pause.md) |
| [Human control, computer choice and animation](#fighter-control) | Chooses fighter moves from human or computer control and advances the parallel animation streams that select poses, motion and frame flags. | [fighter-input-and-animation.md](fighter-input-and-animation.md) |
| [Fighter drawing, restoration and frame pacing](#fighter-rendering) | Restores old fighter areas, decodes pose packets, draws each fighter with its plane mapping and waits before publishing the completed fight frame. | [fighter-drawing-and-restoration.md](fighter-drawing-and-restoration.md) |
| [Fighter contact, reactions and scoring](#contact-scoring) | Tests attack poses against target contact shapes, selects the hit class and updates round points and packed-BCD score through separate paths. | [fighter-contact-and-scoring.md](fighter-contact-and-scoring.md) |
| [Fight HUD, feedback, belts and shadows](#fight-presentation) | Draws the fight status around decisions made by the control and contact systems: clocks, markers, floating awards, belt colors and floor shadows. | [fight-hud-feedback-and-shadows.md](fight-hud-feedback-and-shadows.md) |
| [Round results, continuation and high scores](#round-highscore) | Selects result messages, decides continuation, inserts qualifying scores, sorts six parallel arrays and presents the high-score browser. | [round-results-and-highscores.md](round-results-and-highscores.md) |
| [Messages, text bytecode and localization](#messages-localization) | Renders auxiliary overlays and scene-message bytecode, chooses panel placement and speaker presentation, and selects English or German pointer tables. | [messages-and-localization.md](messages-and-localization.md) |
| [Title preview, particles, puzzle and panels](#title) | Runs the foreground title presentation and its VBlank stage machine, including miniature fighters, particles, the production-card puzzle, credits and help. | [title-animation-and-panels.md](title-animation-and-panels.md) |
| [Water and ambient scenery](#water-scenery) | Updates the water rows and selects or advances ambient events such as birds, spider, crawler, fish, leaves, visitor and periscope. | [water-and-ambient-scenery.md](water-and-ambient-scenery.md) |
| [Ball-and-shield bonus](#ball-shield) | Runs each player turn, advances split 8.8 ball motion, updates the seven-state shield, tests shield before body contact and publishes bonus frames. | [ball-and-shield-bonus.md](ball-and-shield-bonus.md) |
| [Bomb bonus](#bomb) | Reserves object groups, spawns bombs, advances fuse states, detects kicks, draws explosions and turns parent bombs into four moving fragments. | [bomb-bonus.md](bomb-bonus.md) |
| [Sampled effects and music](#audio) | Queues sampled effects for audio channel 3, promotes requests across interrupt phases and advances four table-driven music voices. | [music-and-sound.md](music-and-sound.md) |
| [Packed art, planar painters and text](#graphics-text) | Converts packed artwork, paints four-plane rows, combines scene messages with fight frames, draws small glyphs and restores masked sprite backgrounds. | [graphics-text-and-packed-art.md](graphics-text-and-packed-art.md) |
| [Shared waits, randomness and low-level utilities](#shared-services) | Provides polling waits, bounded random values, bit reversal, fixed row clears and background restoration used by otherwise separate systems. | [shared-low-level-utilities.md](shared-low-level-utilities.md) |

<a id="startup-machine"></a>
## Startup, machine ownership and interrupts

Takes control of the machine, separates cold and warm startup, prepares persistent data, installs interrupt paths and enters the foreground dispatcher.

**What the player sees:** The program starts, prepares its graphics, enables the display and begins servicing frames.

**Guides:** [startup-interrupts-and-frames.md](startup-interrupts-and-frames.md), [cold-startup-and-data-preparation.md](cold-startup-and-data-preparation.md), [machine-ownership.md](machine-ownership.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| supervisor entry | `EnterSupervisorStartup` | `$0017A0` | 2820 |
| cold-only mirrored art | `ColdStartupBuildMirroredArt` | `$001810` | 2870 |
| cold-only packed-art conversion | `ColdStartupConvertPackedArt` | `$00181C` | 2873 |
| shared VBlank handler | `GameVBlankInterrupt` | `$000F8E` | 1857 |
| foreground handoff | `EnterModeDispatchAfterStartup` | `$000B0E` | 1392 |

<a id="display-copper"></a>
## Display publication, Copper programs and palettes

Chooses physical framebuffers, publishes completed frames, selects Copper programs and patches scene or title colors.

**What the player sees:** Finished pictures become visible and palette bands change at specific raster positions.

**Guides:** [copper-display-and-palettes.md](copper-display-and-palettes.md), [startup-interrupts-and-frames.md](startup-interrupts-and-frames.md), [display-copper.md](display-copper.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| scene color refresh | `RefreshSceneCopperColors` | `$000EC4` | 1782 |
| Copper interrupt service | `GameCopperInterrupt` | `$001228` | 2151 |
| fight-frame publication | `PublishFightFrame` | `$0065C4` | 7856 |
| next drawing allocation | `SelectNextDrawFramebuffer` | `$0065F6` | 7871 |
| published allocation | `SelectPublishedFramebuffer` | `$006608` | 7877 |
| title-wipe list selection | `SelectTitleWipeCopper` | `$002CB8` | 4732 |

<a id="mode-round"></a>
## Foreground modes, fight passes and round flow

Dispatches the active foreground mode, runs one normal fight pass, advances rounds and selects results or bonus modes.

**What the player sees:** The game moves between title, fighting, results, high scores and the two bonus games.

**Guides:** [game-modes-and-round-flow.md](game-modes-and-round-flow.md), [fighting-engine.md](fighting-engine.md), [round-results-and-highscores.md](round-results-and-highscores.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| foreground dispatcher | `DispatchGameMode` | `$000B38` | 1426 |
| normal fight pass | `StepFightRound` | `$001E4A` | 3553 |
| round-cycle transition | `AdvanceRoundCycle` | `$00623C` | 7465 |
| bonus-mode selection | `SelectNextBonusMode` | `$006342` | 7577 |
| results-mode gate | `CheckRoundResultsMode` | `$000B62` | 1435 |

<a id="input-pause"></a>
## Keyboard, joystick and pause control

Samples the physical inputs, translates joystick directions into move requests, handles global key commands and enters or leaves pause mode.

**What the player sees:** Players control fighters, toggle options, start games and pause or resume play.

**Guides:** [keyboard-input-and-pause.md](keyboard-input-and-pause.md), [input-sampling.md](input-sampling.md), [keyboard-commands.md](keyboard-commands.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| physical polling | `PollKeyboardAndJoysticks` | `$001A48` | 3069 |
| global keyboard commands | `ServiceKeyboardCommands` | `$00667A` | 7936 |
| joystick translation | `TranslatePlayerJoystickCommands` | `$006D24` | 8671 |
| pause request | `CheckPauseRequest` | `$00615A` | 7332 |
| pause foreground service | `RunPauseMode` | `$005B42` | 6691 |

<a id="fighter-control"></a>
## Human control, computer choice and animation

Chooses fighter moves from human or computer control and advances the parallel animation streams that select poses, motion and frame flags.

**What the player sees:** Fighters walk, attack, recover and react through table-driven move sequences.

**Guides:** [fighter-input-and-animation.md](fighter-input-and-animation.md), [fighter-ai.md](fighter-ai.md), [fighter-control-contracts.md](fighter-control-contracts.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| three-fighter update | `UpdateAllFighters` | `$00777E` | 9739 |
| human move sample | `SampleHumanMoveInput` | `$006D4E` | 8691 |
| computer control | `UpdateComputerFighterControl` | `$006FF0` | 8962 |
| computer move commit | `StartComputerSelectedMove` | `$00727E` | 9243 |
| animation-stream update | `UpdateFighterAnimation` | `$0098F8` | 12646 |

<a id="fighter-rendering"></a>
## Fighter drawing, restoration and frame pacing

Restores old fighter areas, decodes pose packets, draws each fighter with its plane mapping and waits before publishing the completed fight frame.

**What the player sees:** The three fighters appear in their selected poses without leaving stale body pixels behind.

**Guides:** [fighter-drawing-and-restoration.md](fighter-drawing-and-restoration.md), [graphics-text-and-packed-art.md](graphics-text-and-packed-art.md), [fighter-painter-contracts.md](fighter-painter-contracts.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| restore-and-draw pass | `RestoreAndDrawFighters` | `$00648C` | 7738 |
| fighter slot 0 painter | `DrawFighterSlot0` | `$0093C8` | 12005 |
| fighter slot 1 painter | `DrawFighterSlot1` | `$0094C8` | 12156 |
| fighter slot 2 painter | `DrawFighterSlot2` | `$0095CE` | 12277 |
| fight pacing and publication | `WaitAndSwapFightFrame` | `$0065A6` | 7833 |

<a id="contact-scoring"></a>
## Fighter contact, reactions and scoring

Tests attack poses against target contact shapes, selects the hit class and updates round points and packed-BCD score through separate paths.

**What the player sees:** Accepted blows trigger reactions, pips, sound and numerical score awards.

**Guides:** [fighter-contact-and-scoring.md](fighter-contact-and-scoring.md), [fighter-contact-contracts.md](fighter-contact-contracts.md), [fighting-engine.md](fighting-engine.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| all-pairs contact pass | `CheckAllFighterContacts` | `$007666` | 9585 |
| one attack test | `ResolveFighterAttackContact` | `$0078D2` | 9939 |
| hit-class selection | `SelectContactHitClass` | `$007AA2` | 10105 |
| round-point award | `AddRoundPointsAndDrawPips` | `$007CCC` | 10352 |
| numerical-score award | `AwardScoreAndDrawDigits` | `$007D44` | 10421 |

<a id="fight-presentation"></a>
## Fight HUD, feedback, belts and shadows

Draws the fight status around decisions made by the control and contact systems: clocks, markers, floating awards, belt colors and floor shadows.

**What the player sees:** The HUD, score feedback, belt colors and shadows track the current fight.

**Guides:** [fight-hud-feedback-and-shadows.md](fight-hud-feedback-and-shadows.md), [graphics-text-and-packed-art.md](graphics-text-and-packed-art.md), [floor-shadow-contracts.md](floor-shadow-contracts.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| published-frame HUD refresh | `RefreshPublishedFrameHud` | `$00662E` | 7885 |
| round status text | `DrawRoundStatusHud` | `$006AD8` | 8441 |
| floating award image | `DrawFloatingHitAward` | `$009290` | 11870 |
| belt-color update | `UpdateFighterBeltColors` | `$00A938` | 14248 |
| one fighter shadow | `DrawFighterFloorShadow` | `$00AF7E` | 14879 |

<a id="round-highscore"></a>
## Round results, continuation and high scores

Selects result messages, decides continuation, inserts qualifying scores, sorts six parallel arrays and presents the high-score browser.

**What the player sees:** The game announces results, asks for continuation and accepts initials for qualifying scores.

**Guides:** [round-results-and-highscores.md](round-results-and-highscores.md), [text-highscores.md](text-highscores.md), [highscore-contracts.md](highscore-contracts.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| result-message selection | `SelectRoundResultMessage` | `$005E04` | 6967 |
| high-score mode entry | `ProcessHighScoreEntry` | `$00A110` | 13427 |
| six-array sort | `SortHighScoreRows` | `$00AD16` | 14576 |
| high-score browser | `BrowseHighScoreTable` | `$00A32C` | 13661 |
| visible-row drawing | `DrawVisibleHighScoreRows` | `$00AB94` | 14458 |

<a id="messages-localization"></a>
## Messages, text bytecode and localization

Renders auxiliary overlays and scene-message bytecode, chooses panel placement and speaker presentation, and selects English or German pointer tables.

**What the player sees:** Bordered speech panels, short overlays and localized text appear over the scene.

**Guides:** [messages-and-localization.md](messages-and-localization.md), [text-scripts.md](text-scripts.md), [text-painter-contracts.md](text-painter-contracts.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| auxiliary overlay | `DrawAuxiliaryMessage` | `$001F1C` | 3639 |
| scene bytecode interpreter | `InterpretSceneMessage` | `$008A2E` | 11235 |
| panel painter | `DrawSceneMessagePanel` | `$008CA8` | 11480 |
| speaker painter | `DrawMessageSpeaker` | `$008194` | 10878 |
| scene glyph painter | `DrawSceneMessageCharacter` | `$008C2A` | 11406 |

<a id="title"></a>
## Title preview, particles, puzzle and panels

Runs the foreground title presentation and its VBlank stage machine, including miniature fighters, particles, the production-card puzzle, credits and help.

**What the player sees:** The title sequence changes from fighter preview to particles, logo, puzzle, credits and help panels.

**Guides:** [title-animation-and-panels.md](title-animation-and-panels.md), [title-scenery-and-bonus.md](title-scenery-and-bonus.md), [title-presentation.md](title-presentation.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| foreground title service | `RunTitlePresentation` | `$0024AC` | 3905 |
| VBlank stage dispatcher | `StepTitlePresentation` | `$002A98` | 4553 |
| miniature fighters | `DrawTitleFighterReplicas` | `$00280A` | 4237 |
| particle initialization | `TitleStageInitializeParticles` | `$002B8C` | 4652 |
| puzzle initialization | `TitleStageInitializePuzzle` | `$005136` | 5512 |
| help panel | `TitleStageDrawHelpPanel` | `$005712` | 6106 |

<a id="water-scenery"></a>
## Water and ambient scenery

Updates the water rows and selects or advances ambient events such as birds, spider, crawler, fish, leaves, visitor and periscope.

**What the player sees:** The shore, foam, reflection and small background events continue behind the main scene.

**Guides:** [water-and-ambient-scenery.md](water-and-ambient-scenery.md), [scenery-control.md](scenery-control.md), [water-runtime-contracts.md](water-runtime-contracts.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| combined water/scenery service | `StepWaterAndScenery` | `$018C42` | 23906 |
| water phase update | `AnimateWaterPhases` | `$018C7E` | 23928 |
| ambient event selection | `DispatchSceneryEvents` | `$01922C` | 24345 |
| bird event | `AnimateFlyingBirds` | `$0193E6` | 24517 |
| spider event | `AnimateHangingSpider` | `$0196A2` | 24864 |
| leaf event | `AnimateFallingLeaves` | `$019CE4` | 25430 |

<a id="ball-shield"></a>
## Ball-and-shield bonus

Runs each player turn, advances split 8.8 ball motion, updates the seven-state shield, tests shield before body contact and publishes bonus frames.

**What the player sees:** The player deflects incoming balls with a movable shield until success or a body hit.

**Guides:** [ball-and-shield-bonus.md](ball-and-shield-bonus.md), [ball-shield-sound-design.md](ball-shield-sound-design.md), [ball-bonus-contracts.md](ball-bonus-contracts.md), [collision-contracts.md](collision-contracts.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| bonus-round entry | `EnterBonusRound` | `$00B706` | 15491 |
| foreground frame service | `ServiceBonusFrame` | `$00B93E` | 15684 |
| ball dispatcher | `DispatchBonusBall` | `$00BA8E` | 15813 |
| collision pass | `CheckBonusCollisions` | `$00C32C` | 16689 |
| shield state machine | `SelectShieldPose` | `$00C3EC` | 16764 |
| bonus-frame publication | `PublishBallBonusFrame` | `$00B968` | 15699 |

<a id="bomb"></a>
## Bomb bonus

Reserves object groups, spawns bombs, advances fuse states, detects kicks, draws explosions and turns parent bombs into four moving fragments.

**What the player sees:** The player kicks timed bombs away while explosions and fragments cross the scene.

**Guides:** [bomb-bonus.md](bomb-bonus.md), [bomb-runtime-contracts.md](bomb-runtime-contracts.md), [bomb-contact.md](bomb-contact.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| bomb-round entry | `EnterBombBonusRound` | `$00C5AC` | 16952 |
| foreground frame service | `ServiceBombBonusFrame` | `$00C82E` | 17154 |
| ten-slot object dispatcher | `ServiceBombBonusObjects` | `$00C930` | 17253 |
| spawn service | `SpawnBombWhenReady` | `$00C99E` | 17308 |
| fragment update | `StepBombFragment` | `$00CDDA` | 17702 |
| frame-object drawing | `DrawBombBonusFrameObjects` | `$00C852` | 17164 |

<a id="audio"></a>
## Sampled effects and music

Queues sampled effects for audio channel 3, promotes requests across interrupt phases and advances four table-driven music voices.

**What the player sees:** Attacks, reactions and bonus events trigger samples while the music continues independently.

**Guides:** [music-and-sound.md](music-and-sound.md), [ball-shield-sound-design.md](ball-shield-sound-design.md), [audio-interrupts.md](audio-interrupts.md), [effect-samples.md](effect-samples.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| foreground effect request | `RequestSoundEffect` | `$00159A` | 2600 |
| request promotion | `PromotePendingSoundEffect` | `$0015E6` | 2641 |
| sample programming | `ProgramAudio3Sample` | `$00162C` | 2671 |
| VBlank music gate | `ServiceMusicTick` | `$00133C` | 2262 |
| four-voice step | `StepAllMusicChannels` | `$00D284` | 18152 |
| one music voice | `StepMusicChannel` | `$00D308` | 18199 |

<a id="graphics-text"></a>
## Packed art, planar painters and text

Converts packed artwork, paints four-plane rows, combines scene messages with fight frames, draws small glyphs and restores masked sprite backgrounds.

**What the player sees:** Background art, fighters, text and masked objects are composed into the interleaved planar framebuffers.

**Guides:** [graphics-text-and-packed-art.md](graphics-text-and-packed-art.md), [artwork-preparation.md](artwork-preparation.md), [text-painter-contracts.md](text-painter-contracts.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| packed-art conversion | `ConvertPackedWordsToScanlinePlanes` | `$001BF8` | 3300 |
| four-plane byte painter | `PaintPlanarByteRows` | `$008D72` | 11554 |
| fight frame with message | `DrawFightFrameWithMessage` | `$001EA2` | 3588 |
| small glyph painter | `DrawSmallGlyphCurrentBuffer` | `$00A5E8` | 13905 |
| pixel-X restoration wrapper | `RestoreSpriteBackgroundAtPixelX` | `$01BCA8` | 26835 |

<a id="shared-services"></a>
## Shared waits, randomness and low-level utilities

Provides polling waits, bounded random values, bit reversal, fixed row clears and background restoration used by otherwise separate systems.

**What the player sees:** These helpers have no independent scene; they support timing, drawing and table-driven choices.

**Guides:** [shared-low-level-utilities.md](shared-low-level-utilities.md), [randomness-and-unresolved-state.md](randomness-and-unresolved-state.md), [random-service.md](random-service.md).

| Role | Label | Address | Source line |
| --- | --- | ---: | ---: |
| VBlank-count wait | `WaitVBlankTicks` | `$00773C` | 9687 |
| raster-range wait | `WaitForRasterRange` | `$00775C` | 9717 |
| retail random byte | `RetailRandomByte` | `$00785C` | 9847 |
| sixteen-bit reversal | `ReverseWordBits` | `$001E10` | 3511 |
| scenery strip restoration | `RestoreSceneryStrip` | `$019B92` | 25320 |
| forty-byte row clear | `ClearFortyByteRows` | `$009722` | 12437 |
