# Recommended reading routes

Each route has a concrete goal and keeps the number of documents small. The
landmarks at the end of a route are exact labels in `source/ikplus.asm`; source
line numbers refer to this release and can change after later editorial work.

## Fifteen-minute orientation

Learn what the package is, how addresses work and where the major systems live.

1. [reference-guide.md](reference-guide.md) — Use the lookup hub and evidence legend.
2. [current-status.md](current-status.md) — Separate exact bytes, code-established meaning and observed behavior.
3. [subsystem-map.md](subsystem-map.md) — See the major foreground, interrupt and data paths.
4. [glossary.md](glossary.md) — Fix the terms that are easy to merge.

**Assembly landmarks**

| Label | Address | Source line |
| --- | ---: | ---: |
| `EnterSupervisorStartup` | `$0017A0` | 2820 |
| `DispatchGameMode` | `$000B38` | 1426 |
| `GameVBlankInterrupt` | `$000F8E` | 1857 |

## Follow one normal fight update

Trace input, animation, drawing, publication, contact and score changes in execution order.

1. [game-modes-and-round-flow.md](game-modes-and-round-flow.md) — Start with the foreground dispatcher and round gate.
2. [fighter-input-and-animation.md](fighter-input-and-animation.md) — Follow human or computer control into a move and pose.
3. [fighter-drawing-and-restoration.md](fighter-drawing-and-restoration.md) — See restoration, pose packets and drawing.
4. [fighting-engine.md](fighting-engine.md) — Read the full pass in order.
5. [fighter-contact-and-scoring.md](fighter-contact-and-scoring.md) — Finish with the post-publication contact pass.

**Assembly landmarks**

| Label | Address | Source line |
| --- | ---: | ---: |
| `StepFightRound` | `$001E4A` | 3553 |
| `UpdateAllFighters` | `$00777E` | 9739 |
| `RestoreAndDrawFighters` | `$00648C` | 7738 |
| `WaitAndSwapFightFrame` | `$0065A6` | 7833 |
| `CheckAllFighterContacts` | `$007666` | 9585 |

## Trace a visible fight frame

Understand how a clean background becomes the displayed four-plane picture.

1. [graphics-text-and-packed-art.md](graphics-text-and-packed-art.md) — Learn the prepared planar layout and shared painters.
2. [fighter-drawing-and-restoration.md](fighter-drawing-and-restoration.md) — Trace fighter restoration and pose drawing.
3. [fight-hud-feedback-and-shadows.md](fight-hud-feedback-and-shadows.md) — Add HUD, overlays, belts and shadows.
4. [startup-interrupts-and-frames.md](startup-interrupts-and-frames.md) — Follow publication and pointer ownership.
5. [copper-display-and-palettes.md](copper-display-and-palettes.md) — See how Copper and palette state complete the display.

**Assembly landmarks**

| Label | Address | Source line |
| --- | ---: | ---: |
| `RestoreAndDrawFighters` | `$00648C` | 7738 |
| `RefreshPublishedFrameHud` | `$00662E` | 7885 |
| `PublishFightFrame` | `$0065C4` | 7856 |
| `RefreshSceneCopperColors` | `$000EC4` | 1782 |

## Follow title and ambient scenery

Trace the title stage machine and the independent water/background event services.

1. [title-animation-and-panels.md](title-animation-and-panels.md) — Follow the title foreground and VBlank stages.
2. [title-scenery-and-bonus.md](title-scenery-and-bonus.md) — Place title, scenery and bonus services in one overview.
3. [water-and-ambient-scenery.md](water-and-ambient-scenery.md) — Trace water rows and all ambient handlers.
4. [messages-and-localization.md](messages-and-localization.md) — Add scene panels and localized text.

**Assembly landmarks**

| Label | Address | Source line |
| --- | ---: | ---: |
| `RunTitlePresentation` | `$0024AC` | 3905 |
| `StepTitlePresentation` | `$002A98` | 4553 |
| `StepWaterAndScenery` | `$018C42` | 23906 |
| `DispatchSceneryEvents` | `$01922C` | 24345 |

## Understand both bonus games

Compare shared object storage with the different ball/shield and bomb state machines.

1. [runtime-state-layout.md](runtime-state-layout.md) — Start with the shared ten-slot arrays and bomb-only extensions.
2. [ball-and-shield-bonus.md](ball-and-shield-bonus.md) — Trace ball spawning, motion and shield/body contact.
3. [ball-shield-sound-design.md](ball-shield-sound-design.md) — Read how contact, cooldowns, pitch and AUD3 ownership become audible feedback.
4. [bomb-bonus.md](bomb-bonus.md) — Trace reservations, fuse states, kicks and fragments.
5. [shared-low-level-utilities.md](shared-low-level-utilities.md) — Check split 8.8 helpers and contact-image utilities.

**Assembly landmarks**

| Label | Address | Source line |
| --- | ---: | ---: |
| `EnterBonusRound` | `$00B706` | 15491 |
| `DispatchBonusBall` | `$00BA8E` | 15813 |
| `EnterBombBonusRound` | `$00C5AC` | 16952 |
| `ServiceBombBonusObjects` | `$00C930` | 17253 |

## Audit a table or data layout

Find exact storage, selector domains, markers, units and naming limits before interpreting bytes.

1. [data-layout-index.md](data-layout-index.md) — Locate the physical range and representation.
2. [static-tables-and-assets.md](static-tables-and-assets.md) — Check stored count, logical count and marker rules.
3. [naming-and-uncertainty.md](naming-and-uncertainty.md) — Check whether a name states storage, producer or purpose.
4. [source-index.json](source-index.json) — Use the machine-readable symbol and transfer inventory.
5. [source/ikplus.asm](../source/ikplus.asm) — Inspect the exact instruction or data bytes in address order.

**Assembly landmarks**

| Label | Address | Source line |
| --- | ---: | ---: |
| `SessionStateBlock` | `$000650` | 373 |
| `FighterMoveStartOffsets` | `$009E0A` | 13140 |
| `EffectSampleData` | `$0343CA` | 35063 |
| `MusicChannel0State` | `$00D5D4` | 18572 |

## Verify the reconstruction boundary

Check what is reproduced by source-only validation and what remains in the separate evidence archive.

1. [README.md](../README.md) — Use the assembly and source-check commands.
2. [navigation-and-final-reference.md](navigation-and-final-reference.md) — Read the scope of the navigation pass.
3. [whole-listing-technical-copyedit.md](whole-listing-technical-copyedit.md) — Confirm the maintained prose contract.
4. [evidence-baseline.json](evidence-baseline.json) — Identify the separate historical debug/evidence archive.
5. [editorial-verification.json](editorial-verification.json) — Read the current release result.

**Assembly landmarks**

| Label | Address | Source line |
| --- | ---: | ---: |
| `EnterSupervisorStartup` | `$0017A0` | 2820 |
| `GameVBlankInterrupt` | `$000F8E` | 1857 |

## Understand the ball/shield sound design

Separate request provenance, perceptual interpretation, playback arbitration and the external listening evidence.

1. [music-and-sound.md](music-and-sound.md) — Start with latches, Copper staging, AUD3 ownership and music redirection.
2. [effect-samples.md](effect-samples.md) — Check exact sample extents and request provenance.
3. [ball-shield-sound-design.md](ball-shield-sound-design.md) — Follow the human-facing event grammar of the ball/shield bonus.
4. [ball-shield-audio-evidence.json](ball-shield-audio-evidence.json) — Check the separate listening package identity and evidence limits.

**Assembly landmarks**

| Label | Address | Source line |
| --- | ---: | ---: |
| `RequestSoundEffect` | `$00159A` | 2600 |
| `ProgramAudio3Sample` | `$00162C` | 2671 |
| `DispatchBonusBall` | `$00BA8E` | 15813 |
| `QueueBonusReactionSound` | `$00BA5A` | 15790 |
