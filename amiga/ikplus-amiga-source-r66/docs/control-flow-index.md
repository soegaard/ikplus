# Computed transfers and direct jumps

Generated from the final [assembly listing](../source/ikplus.asm) and the independently extracted [dispatch manifest](dispatch-tables.json). See [dispatch-tables.md](dispatch-tables.md) for selector arithmetic and range limitations.

The decoded image has **7 computed transfers**: **5 JSR** sites and **2 JMP** sites. Six stored tables contain **68 pointer slots**; the high-score border instead loads one of two callback addresses directly.

A stored or assigned target is a static candidate, not proof that every input selects it in normal play. In particular, title slot 32 is outside ordinary stage progression, and the music-command gate does not independently prove table bounds or four-byte alignment. No caller ownership or function end is inferred from label proximity.

## Audited computed sites

| Site | Instruction | Selection source | Stored slots | Distinct targets |
| --- | --- | --- | ---: | ---: |
| `$002AFE` | `JSR (A0)` | `TitleStageHandlers` | 33 | 31 |
| `$005458` | `JSR (A0)` | `TitlePuzzleShiftHandlers` | 4 | 4 |
| `$00938E` | `JSR (A0)` | `FighterPainterDispatchTable` | 4 | 3 |
| `$00A5CC` | `JSR (A6)` | Two immediate callback assignments | 0 | 2 |
| `$00C974` | `JSR (A0)` | `BombObjectStateHandlers` | 8 | 6 |
| `$00D4EC` | `JMP (A4)` | `MusicCommandJumpTable` | 11 | 11 |
| `$01922A` | `JMP (A0)` | `SceneryHandlerPointers` | 8 | 8 |

Every candidate below starts at a decoded instruction and has a maintained semantic label whose assembled address is checked by [verify.py](../tools/verify.py).

### $002AFE: TitleStageHandlers

| Target | Label |
| --- | --- |
| `$002B86` | `TitleStageIdle` |
| `$002B8C` | `TitleStageInitializeParticles` |
| `$002BA4` | `TitleStageAnimateParticles` |
| `$004E20` | `TitleStageFinishParticleMotion` |
| `$004E56` | `TitleStageFadeParticleAccent` |
| `$004E8A` | `TitleStageFadeParticlesToBlack` |
| `$004E9E` | `TitleStageClearScreen` |
| `$004ED8` | `TitleStageDrawLogo` |
| `$004EE6` | `TitleStageDrawUpperCredits` |
| `$004EF4` | `TitleStageDrawLowerCredits` |
| `$004F22` | `TitleStageFadeLogoPalette1` |
| `$004F52` | `TitleStageFadeLogoPalette2` |
| `$004F82` | `TitleStageFadeLogoPalette3` |
| `$004FB2` | `TitleStageRevealFighterPreview` |
| `$004FD0` | `TitleStageHold300Ticks` |
| `$005002` | `TitleStageFadeCreditsRed` |
| `$005032` | `TitleStageHideCredits` |
| `$005062` | `TitleStageIsolateCredits` |
| `$005082` | `TitleStageHold50Ticks` |
| `$005094` | `TitleStageFadeCreditsOut` |
| `$0050C2` | `TitleStageClearCenterPanel` |
| `$005104` | `TitleStageHold20Ticks` |
| `$005136` | `TitleStageInitializePuzzle` |
| `$005206` | `TitleStageRevealPuzzleTiles` |
| `$0053CA` | `TitleStageSlidePuzzleStrips` |
| `$0055A4` | `TitleStageHoldPuzzle200Ticks` |
| `$0055DE` | `TitleStageInitializeCardSplit` |
| `$0055F6` | `TitleStageSplitCard` |
| `$0050A4` | `TitleStagePrepareHelpColors` |
| `$005712` | `TitleStageDrawHelpPanel` |
| `$0058E0` | `TitleStageAnimateHelpColors` |

### $005458: TitlePuzzleShiftHandlers

| Target | Label |
| --- | --- |
| `$005470` | `ShiftTitlePuzzleStripRight` |
| `$005552` | `ShiftTitlePuzzleStripDown` |
| `$0054B4` | `ShiftTitlePuzzleStripLeft` |
| `$005504` | `ShiftTitlePuzzleStripUp` |

### $00938E: FighterPainterDispatchTable

| Target | Label |
| --- | --- |
| `$0093C8` | `DrawFighterSlot0` |
| `$0094C8` | `DrawFighterSlot1` |
| `$0095CE` | `DrawFighterSlot2` |

### $00A5CC: high-score border callback

| Target | Label |
| --- | --- |
| `$01BCA8` | `RestoreSpriteBackgroundAtPixelX` |
| `$01BAFE` | `DrawBonusSpriteAndShield` |

### $00C974: BombObjectStateHandlers

| Target | Label |
| --- | --- |
| `$00C92E` | `BombObjectNoOp` |
| `$00CB1C` | `StepBombInitialFuseWait` |
| `$00CBFC` | `StepBombEarlyFuse` |
| `$00CC66` | `StepBombMiddleFuseWait` |
| `$00CCA4` | `StepBombLateFuse` |
| `$00CDDA` | `StepBombFragment` |

### $00D4EC: MusicCommandJumpTable

| Target | Label |
| --- | --- |
| `$00D51A` | `MusicCommandReturn` |
| `$00D536` | `MusicCommandSelectInstrument` |
| `$00D566` | `MusicCommandAdvancePattern` |
| `$00D580` | `MusicCommandSetEnvelope` |
| `$00D588` | `MusicCommandSetPeriodSlide` |
| `$00D594` | `MusicCommandSetPitchModulation` |
| `$00D5AA` | `MusicCommandClearPeriodSlide` |
| `$00D5B2` | `MusicCommandClearPitchModulation` |
| `$00D49A` | `MusicCommandRest` |
| `$00D51E` | `MusicCommandClearCiaBit1` |
| `$00D52A` | `MusicCommandSetCiaBit1` |

### $01922A: SceneryHandlerPointers

| Target | Label |
| --- | --- |
| `$01922C` | `DispatchSceneryEvents` |
| `$0193E6` | `AnimateFlyingBirds` |
| `$0196A2` | `AnimateHangingSpider` |
| `$01992C` | `AnimateTinyCrawler` |
| `$019A04` | `AnimateJumpingFish` |
| `$019CE4` | `AnimateFallingLeaves` |
| `$019ED8` | `AnimatePacmanVisitor` |
| `$01A182` | `AnimatePeriscope` |

## Direct JMP inventory

There are **130 direct JMP instructions** to **87 distinct decoded addresses**. These include internal branches and tail entries, so they are not counted as independent subroutines. All sites, encodings and target addresses are in [jump-sites.tsv](jump-sites.tsv) and [source-index.json](source-index.json).

## Other ways execution changes address

The seven-site inventory covers decoded computed JSR/JMP opcodes. It does not claim to enumerate interrupt vectors, RTS/RTE stacks, conditional branches or self-modifying behavior. R7's separate [exception/return audit](exception-transfers.md) and [manifest](exception-transfers.json) record vector installation, masking, synthesized frames, patched return PCs and specific writes to executable storage. The delayed round-result return rewrite is also explained in [round-results.md](round-results.md). Unproven external entries are retained in [residual-code.md](residual-code.md), [residual-print.md](residual-print.md) and the R7 drive-line audit. [Copper programs](display-copper.md) are decoded separately as non-CPU data. R8's [sprite contracts](sprite-contracts.md), [ball-bonus contracts](ball-bonus-contracts.md), [score contracts](highscore-contracts.md) and [random service](random-service.md) explain internal stages without counting them as additional call targets. R9 extends this with [fighter control](fighter-control-contracts.md), [fighter painters](fighter-painter-contracts.md), [music runtime](music-runtime-contracts.md) and [frame timing](frame-timing.md). R10 adds [input sampling](input-sampling.md), [fighter contacts](fighter-contact-contracts.md), [text painters](text-painter-contracts.md) and [artwork preparation](artwork-preparation.md). The [loaded counted names](counted-name-records.md) remain data; their values are not established game routine addresses. R11 adds [AI runtime](ai-runtime-contracts.md), [bomb runtime](bomb-runtime-contracts.md), [title particles](title-particle-contracts.md) and [round outcomes](round-outcome-contracts.md), with exact internal stages, signed domains and local return contracts. R12 adds [effect runtime](effect-runtime-contracts.md), [title puzzles](title-puzzle-contracts.md), [water runtime](water-runtime-contracts.md) and [scenery events](scenery-event-contracts.md), with exact stored scripts, ordered updates and bounded write footprints. R13 adds [birds](bird-runtime-contracts.md), [spiders, crawlers and fish](creature-runtime-contracts.md), [leaves and the visitor](leaf-visitor-contracts.md), and [scenery reset](scenery-reset-contracts.md), tracing local movement, restoration, two-buffer writes and retained state. R14 adds [title miniatures](title-replica-contracts.md), [palette/help state](title-palette-contracts.md), [panel painters](title-panel-contracts.md), and [floor shadows](floor-shadow-contracts.md), checking sampled pixels, ordered state reads, boundary rows and complete filter chains. R15's [complete automatic-label audit](label-audit.md) accounts for all 325 R14 automatic labels, assigning 261 internal instruction names and 54 data names, removing three artificial address anchors and retaining seven unresolved data fields. These are local naming decisions, with no new callable routine count. R16 adds a [code-boundary inventory](code-boundaries.md), [low-state access audit](unresolved-low-state.md), [scenery-state access audit](unresolved-scenery-state.md), and [physical music layout](music-layout.md). It establishes no new CPU routine and retains all seven unresolved fields. R17 adds [named music field offsets](music-fields.md), [readable water records](water-layout.md), [font records and atlas](font-layout.md), and [ordered display-enable/startup contracts](machine-ownership.md). R18 names [particle field/count operands](particle-fields.md), [planar geometry operands](planar-operands.md), and [audio control bits and data addresses](effect-operands.md). The [assembly constants](assembly-constants.md) are kept separate from runtime addresses and include-defined hardware bits.
