# Control-label audit: startup, rounds, title, pause, input and HUD

R15 examines **all 90 automatic instruction labels below `$7900`** in the
R14 listing. Each now has a descriptive name grounded in the existing
instructions and references. They are internal gates, loops, joins, stages
and returns; none is promoted to a newly identified independent callable
routine. All existing named entries and every instruction byte are retained.

The maintained names and comments are in
[label-audit-control.cnf](../disassembly/annotations/label-audit-control.cnf).
The [manifest](label-audit-control.json) records every old label, runtime
address, new name, category, explanation, exact instruction anchor and limit.
The complete assembly is [ikplus.asm](../source/ikplus.asm). Subtract `$600`
from a runtime address to obtain an offset in the reference image.

## What these names clarify

### Startup and mode dispatch

The remaining startup labels are a shared restart-state join, the tail
that enters mode dispatch, and a fourteen-vector write loop. The mode
chain now reads directly as checks for results, pause, high scores, shield
bonus, bomb bonus and title. The mode-one fighting path was already named.
An unmatched mode retains its original NOP and repeats the dispatcher.

`CallTitlePresentationFromModeDispatch` at `$0BE0` deserves a reference
qualification. The `LEA` at `$5EB4` addresses **this JSR plus two**, locating
an extension word in the instruction. The manifest records that as an
address-taking reference. It is not an ordinary call or branch into `$0BE2`.
The established [exception-transfer audit](exception-transfers.md) documents
that surrounding rewritten-return path.

The VBlank restart names likewise preserve the distinction between the
non-title join and the following service-flag clear. The latter precedes
replacement of A7 and a synthetic exception frame ending in `RTE`, rather
than an ordinary subroutine return. The post-HUD-blink join retains its two
NOPs before bonus-object services. See [program services](program-services.md)
and [frame timing](frame-timing.md) for the enclosing contracts.

### Fight-frame and title ordering

A continuing fight updates its fighters, selects one of the two drawing
paths, publishes the frame, and then evaluates contacts, pose sounds and
pause acceptance. The new common-join names make that order visible at
the call sites without changing the previously established pacing contract.

The auxiliary-text path first clears word `$062E`. It draws text only when
the timer is **signed greater than 20**. Color code `$0F` draws text and
then filters shadows; other codes set `$062E` to `$FFFF`, filter shadows
first and draw text afterward. Both join at frame publication. The numeric
code is deliberately preserved: this test alone does not establish a
permanent RGB meaning for palette entry 15.

The remaining title-particle stages distinguish the raster gate, later
redirection/palette work, palette publication and final return. When the
raster-increment arm succeeds, it returns before the timer-300 redirection
check. Otherwise the signed 300/390 thresholds select the later work and
palette. The signed greater-than-450 gate requests advancement before any
particle painting on that call. The [particle guide](title-particle-contracts.md)
and [title presentation](title-presentation.md) retain the complete context.

Nine title-puzzle/card labels are shared return points. In particular,
`ReturnTitlePuzzleStripStage` is also the target of the branch immediately
after `ANDI.W #0`; that unmodified pair cannot take the conditional branch.
A symbolic reference therefore does not by itself establish a feasible
incoming path. The existing [puzzle contracts](title-puzzle-contracts.md)
cover the shift footprints, counters and schedule assumptions.

### Pause and next-round state

The pause labels expose three separate activities: save/install temporary
fighter positions and facings; advance each admitted move-script cursor;
and update all three animations. The script-selector loop tests frame flag
`$10`, while its cursor cycles through the thirteen stored script bytes.
The exit path restores X/facing and forces active move zero. It does not
restore the preceding animation cursor or the entire pre-pause fighter state.

Round-cycle names distinguish per-round counter clearing, inactive-marker
checks, the first-two-human-flag presence test, the nine-byte demo total-score
clear, clock setup, AI configuration, bonus selection and ordinary-fight
initialization. The whole-byte next-bonus test occurs before its normalized
bit is toggled. [Round results](round-results.md) and
[round-outcome contracts](round-outcome-contracts.md) describe those enclosing
sequences and their input domains.

Human-player counting and mask formation use different tests. The loop at
`$63DC` increments `HumanPlayerCount` for **any nonzero flag byte**. Its join
at `$63E8` uses `ROXR.W` and `ROXL.B` to append **only bit zero** to the mask.
Ordinary 0/1 flags make these views agree; a supplied raw flag of 2 increases
the count but contributes a zero mask bit. The new names preserve this local
instruction distinction without claiming that ordinary setup produces such
nonbinary flags.

### Keyboard, HUD and pair geometry

The speed-key scan has five entries and runs from index four down to zero.
Other names expose the second scene-accent key, the CIA toggle's software/
hardware polarity, the two gray words, message-speaker pose bias, and the
one-human start test after the two-human key is rejected. These remain
within the earlier gates documented in [keyboard commands](keyboard-commands.md).

HUD names identify the pause-color selection, the fixed five-character
status loop, the two time digits, and the shared bodies used by different
badge or active/inactive marker entries. The status loop uses a count,
not a string terminator. Marker blinking visits only slots one and zero.
The badge and marker joins retain the source/geometry selected by their
existing entry paths. See [text painters](text-painter-contracts.md) for
pixel and buffer contracts.

The ordinary human-move map selects its mirrored table from **facing XOR
turn-input flags**. The separate context-map path uses facing alone. The
pair-geometry stages make wrapped X offsets and the subsequent packing
explicit: normal/mirrored reference offsets are +12/+28; the signed wrapped
byte difference supplies the leading geometry bit; the original ORs append
unmasked facing bytes. Binary facings give geometry 0..7. The signed-byte
magnitude is then quartered; difference `$80` retains magnitude byte `$80`
and gives quarter-distance 32. These are the existing contracts from
[fighter control](fighter-control-contracts.md) and
[AI tables](ai-table-contracts.md), now easier to follow in the assembly.

## Complete reviewed inventory

`Old label` means its R14 spelling. Automatic names may change when IRA
regenerates a listing, so the runtime address is the stable identity.
The `Role` column summarizes an internal location, not an independent
function boundary or an unconditional reachability claim.

| Runtime address | Old label | New descriptive label | Role |
| --- | --- | --- | --- |
| `$000AEA` | `LAB_0149` | `ResetRestartRoundState` | join: Join after the optional title background restore; set mode zero, clear command delay and the master tick, choose speed two, and start a fight. |
| `$000B0E` | `LAB_014A` | `EnterModeDispatchAfterStartup` | internal stage: Shared NOP/JMP tail enters DispatchGameMode after the title-entry wrapper or RestartGame. |
| `$000B22` | `LAB_014C` | `WriteNextRestartExceptionVector` | loop: Store the RestartGame address in fourteen consecutive longword vectors beginning at address $000008. |
| `$000B62` | `LAB_014E` | `CheckRoundResultsMode` | gate: After mode one is rejected, compare mode three and call ResolveFightRound when equal. |
| `$000B76` | `LAB_014F` | `CheckPauseMode` | gate: Compare mode six and call RunPauseMode when equal. |
| `$000B86` | `LAB_0150` | `CheckHighScoreMode` | gate: Compare mode four; when equal, process high-score entry and advance the round cycle. |
| `$000B9C` | `LAB_0151` | `CheckShieldBonusMode` | gate: Compare mode five; on equality run the shield bonus, increment and mask its difficulty index, then advance the round cycle. |
| `$000BBC` | `LAB_0152` | `CheckBombBonusMode` | gate: Compare mode seven; on equality run the bomb bonus, increment and mask its difficulty index, then advance the round cycle. |
| `$000BDA` | `LAB_0153` | `CheckTitleMode` | gate: Compare mode eight and enter the title call only on equality. |
| `$000BE0` | `LAB_0154` | `CallTitlePresentationFromModeDispatch` | internal stage: Execute the title-presentation JSR selected by mode eight, then repeat mode dispatch. |
| `$000BEA` | `LAB_0155` | `RepeatAfterUnmatchedGameMode` | join: Preserve the NOP reached when none of the recognized mode values matches, then fall through to the common dispatch repeat. |
| `$00108A` | `LAB_0178` | `JoinNonTitleVBlankRestart` | join: Non-title restart requests branch to this NOP and then join the service-flag clear before the synthetic restart frame. |
| `$00108C` | `LAB_0179` | `ClearVBlankServiceForRestart` | internal stage: Clear InVBlankService before replacing A7 and building the synthetic exception frame for RestartGame. |
| `$00113E` | `LAB_0184` | `AdvanceBonusImpactCooldown` | gate: Test the impact-sound cooldown and decrement it only when nonzero, after the deflection-sound cooldown stage. |
| `$0011A8` | `LAB_0189` | `JoinVBlankAfterHudBlink` | join: Join the paths that run or skip BlinkPlayerHudMarkers, retaining two NOPs before the bonus-object services. |
| `$001838` | `LAB_01D1` | `ClearNextStartupColorRegister` | loop: Clear sixteen consecutive color words beginning at COLOR00 during cold startup. |
| `$001E5C` | `LAB_0206` | `UpdateContinuingFightRound` | internal stage: Run fighter input/AI/animation only after FightRoundContinues returns nonzero, then choose the drawing path by the auxiliary-message timer. |
| `$001E74` | `LAB_0207` | `DrawFightFrameWithoutAuxiliaryText` | internal stage: For a zero auxiliary-message timer, restore/draw fighters, filter shadows, and wait/publish the fight frame. |
| `$001E86` | `LAB_0208` | `EvaluateContactsAfterFightFrame` | join: Both drawing paths join to evaluate contacts, dispatch pose sounds, and check the pause request after frame publication. |
| `$001EA0` | `LAB_0209` | `ReturnFightRoundStep` | return: Shared RTS after the finished-round path or the normal draw/contact/pause path. |
| `$001EC8` | `LAB_020B` | `UpdateResultSceneMessageInFrame` | internal stage: Update the scene message when the current mode is three or four before proceeding to auxiliary text. |
| `$001ECE` | `LAB_020C` | `GateAuxiliaryMessageInFightFrame` | gate: Clear the word at $062E, then admit auxiliary text only when its timer is signed greater than twenty; its color code selects text/shadow order. |
| `$001F08` | `LAB_020D` | `DrawColor15AuxiliaryBeforeShadows` | internal stage: For auxiliary color code $0F, draw the text before falling through to the shadow filter. |
| `$001F0E` | `LAB_020E` | `FilterShadowsAfterAuxiliaryGate` | join: Filter shadows after color-$0F auxiliary text, or directly when the signed auxiliary timer gate rejects drawing. |
| `$001F14` | `LAB_020F` | `PublishFightFrameWithMessage` | join: Both text/shadow orders join at WaitAndSwapFightFrame before the helper returns. |
| `$002BF0` | `LAB_027B` | `GateTitleParticleRasterAdvance` | gate: After the color-ramp stage, test master-bit zero and the signed raster offset; an admitted raster increment returns before the later particle work. |
| `$002C0C` | `LAB_027C` | `GateTitleLateParticleWork` | gate: When the raster-increment arm does not return, test signed stage ticks against 300 and redirect leading particles only on equality. |
| `$002C20` | `LAB_027D` | `SelectTitleLateParticlePalette` | internal stage: Load late palette A, replacing it with palette B when the signed stage timer is at least 390. |
| `$002C3A` | `LAB_027E` | `PublishTitleUpperParticlePalette` | join: Store the selected four longwords to upper palette entries 8..15 and hardware COLOR08..COLOR15. |
| `$002C4C` | `LAB_027F` | `FinishTitleParticleStage` | internal stage: Set the stage-advance request when the initial signed tick comparison is greater than 450. |
| `$002C52` | `LAB_0280` | `ReturnTitleParticleStage` | return: Common RTS for raster-progress, early/late palette and stage-completion paths. |
| `$004E34` | `LAB_02BA` | `ReturnTitleParticleFinishStage` | return: Return after the final particle call and the signed five-tick advance-request test. |
| `$00546E` | `LAB_0306` | `ReturnTitlePuzzleStripStage` | return: Shared strip-stage RTS for schedule exhaustion, an unfinished move, or completion bookkeeping. |
| `$0054B2` | `LAB_030C` | `ReturnTitlePuzzleRightStep` | return: Return after a rightward pixel step and its sixteen-step move-finished test. |
| `$005502` | `LAB_0312` | `ReturnTitlePuzzleLeftStep` | return: Return after a leftward pixel step and its sixteen-step move-finished test. |
| `$005550` | `LAB_0317` | `ReturnTitlePuzzleUpStep` | return: Return after an upward pixel step and its thirteen-step move-finished test. |
| `$0055A2` | `LAB_031B` | `ReturnTitlePuzzleDownStep` | return: Return after a downward pixel step and its thirteen-step move-finished test. |
| `$0055BA` | `LAB_031D` | `ReturnTitlePuzzleHoldStage` | return: Return after palette cycling and the signed 200-tick hold comparison. |
| `$0055D8` | `LAB_0320` | `ReturnTitlePuzzleColorCycle` | return: Return after skipping or executing the whole-word palette rotation according to the master's low two bits. |
| `$00562C` | `LAB_0327` | `ReturnTitleCardSplitStage` | return: Return after decrementing the visit counter, with pass-reset and final advance work only when their counters reach zero. |
| `$0056A8` | `LAB_032B` | `ReturnTitleCardHorizontalShift` | return: Common RTS after either horizontal split-plane loop finishes. |
| `$005B6E` | `LAB_0369` | `PrepareNextPauseFighter` | loop: For slots two through zero, save X and facing, install the pause X anchor, clear the visible pose, seed the first requested move, and force active move zero. |
| `$005BE8` | `LAB_036B` | `CheckNextPauseMoveBoundary` | loop: Visit slots two through zero; frame flag $10 admits loading and forcing a move from that slot's thirteen-byte pause sequence. |
| `$005C42` | `LAB_036C` | `AdvancePauseScriptSlot` | loop: DBF joins skipped or advanced sequence paths and moves to the next pause-script slot. |
| `$005C4E` | `LAB_036D` | `AnimateNextPauseFighter` | loop: Load the current slot from SequenceFighterSlot, update animation, decrement that byte, and repeat while nonnegative. |
| `$005C78` | `LAB_036E` | `CheckPauseExitAfterFrame` | gate: After drawing, publication and optional pose sounds, test pause acceptance; rejection repeats the pause-script loop. |
| `$005C9C` | `LAB_0370` | `RestoreNextPausedFighter` | loop: For slots two through zero, force move zero, clear the requested move and restore saved X/facing before returning to fighting mode. |
| `$005E8E` | `LAB_0388` | `AdvancePostRoundResetSlot` | loop: Advance the three-slot reset loop after either retaining zero recovery wait or replacing a nonzero wait with $78. |
| `$0060EC` | `LAB_039F` | `PrepareNextRankedHumanFlag` | loop: Clear the index word and reload standings/human-array pointers for the next rank in the continuation-mask loop. |
| `$00623A` | `LAB_03B1` | `ReturnRoundContinuationResult` | return: Common RTS returns word one for continuation or word zero for completion, with the Z result from the selected MOVE/CLR path. |
| `$00625A` | `LAB_03B3` | `ClearNextRoundFighterCounters` | loop: Clear one slot's round score, point count and last request, clear pending awards, redraw its HUD values, then move to the next slot. |
| `$0062BE` | `LAB_03B4` | `CheckSecondInactivePlayerMarker` | gate: Select player slot one and draw its inactive marker only when the second human flag is zero. |
| `$0062D0` | `LAB_03B5` | `CheckRoundHumanPresence` | gate: OR the first two human flags and enter demo-round resets only when both are zero. |
| `$0062EA` | `LAB_03B7` | `ClearNextDemoTotalScoreByte` | loop: Clear nine consecutive total-score bytes with a descending index from eight through zero. |
| `$006308` | `LAB_03B8` | `InitializeNextRoundClock` | join: Join human/demo paths, load the second countdown with $19 and time with BCD $30, then increment the round number below $99. |
| `$00632E` | `LAB_03B9` | `ConfigureAiBeforeBonusCheck` | internal stage: Configure round AI, increment rounds-since-bonus, and select the bonus path only when the new byte equals three. |
| `$006356` | `LAB_03BB` | `CommitNextBonusMode` | join: Store selected mode five or seven, clear fighter hit fields, toggle the normalized next-bonus flag and raise/cap difficulty. |
| `$006394` | `LAB_03BC` | `PrepareOrdinaryNextFight` | internal stage: For a round that does not select the bonus path, initialize fighters, clear all bonus masks, clear recent key state and reset the first-attack slot. |
| `$0063AA` | `LAB_03BD` | `ReturnRoundCycleAdvance` | return: Preserve the common NOP/RTS tail after ordinary-fight setup or bonus selection. |
| `$0063DC` | `LAB_03C3` | `CountNextHumanFlag` | loop: Read the next human-control byte, increment the player count if the whole byte is nonzero, and continue to low-bit mask packing. |
| `$0063E8` | `LAB_03C4` | `PackNextHumanFlagLowBit` | join: ROXR.W moves the loaded flag's bit zero into X; ROXL.B appends it to the accumulated player mask before the next slot. |
| `$006444` | `LAB_03C6` | `StoreInitialFighterFacing` | join: Store the facing selected from the solo or two-human table, then continue with the random initial-X offset. |
| `$006564` | `LAB_03CC` | `PublishSingleFightFrame` | join: Join paths with or without an auxiliary-message draw and call WaitAndSwapFightFrame once before returning. |
| `$00657C` | `LAB_03CE` | `DrawHeldFrameWithoutAuxiliaryText` | internal stage: For a zero auxiliary timer, restore/draw fighters, update the scene message, filter shadows and publish a held frame. |
| `$006598` | `LAB_03CF` | `CheckSceneHoldAfterFrame` | gate: Test the scene-hold byte after the frame and repeat while it remains nonzero. |
| `$00671A` | `LAB_03E7` | `ScanNextFightSpeedKey` | loop: Compare the current key with the speed-key table from index four down through zero and select the matching index. |
| `$006750` | `LAB_03EB` | `CheckAlternateSceneAccentKey` | gate: After rejecting raw key $66, accept raw key $09 as a second route to the same scene-accent cycling stage. |
| `$006792` | `LAB_03EF` | `SetKeyboardCiaToggleAndClearBit1` | internal stage: For a zero software toggle word, store one and clear CIAA port-A bit one, then consume the command. |
| `$006830` | `LAB_03F7` | `StoreToggledLateRasterGray` | join: Store the selected $0333 or $0444 word to LateRasterColor15 and consume the key. |
| `$006904` | `LAB_0401` | `StoreMessageSpeakerPoseBias` | join: Store bias $0C when the previous bias is zero, otherwise zero, then consume the key. |
| `$0069F8` | `LAB_040B` | `CheckOneHumanStartKey` | gate: After rejecting raw start key $3C, test raw key $3B before the joystick-start fallback. |
| `$006B5E` | `LAB_041C` | `SelectHumanOrDemoStatusText` | join: After choosing the normal or German time text, use color six for human play or replace it with DEMO text and color three when both human flags are zero. |
| `$006B7A` | `LAB_041D` | `SetNormalStatusTextColumn` | join: Set the non-pause status-text starting column to 32 and join the shared five-character loop. |
| `$006B80` | `LAB_041E` | `SelectBlinkingPauseStatusText` | internal stage: For mode six, use master-tick bit four to select one of two pause colors, choose the pause text, and start at column 32. |
| `$006B9C` | `LAB_041F` | `BeginFiveCharacterStatusText` | join: Clear the text index before drawing exactly five status characters from the selected source. |
| `$006B9E` | `LAB_0420` | `DrawNextStatusTextCharacter` | loop: Read the selected byte, subtract $30 for the HUD font code, draw it to both buffers, and advance character and column indexes. |
| `$006BE8` | `LAB_0423` | `DrawRoundTimeDigits` | join: After normal or warning-color selection, draw the high and low BCD time nibbles at HUD columns 38 and 39. |
| `$006C4C` | `LAB_0427` | `DrawSelectedHudBadgeBothBuffers` | join: Shared badge-painting body after speed-badge or fixed-badge source/X selection, drawing both portions into both framebuffers. |
| `$006C8E` | `LAB_0429` | `CheckNextPlayerMarkerBlink` | loop: Visit human slots one then zero, processing the blink counter only when both the human flag and counter are nonzero. |
| `$006CBC` | `LAB_042A` | `DrawBlinkOffPlayerMarker` | internal stage: Draw the inactive-marker image when bit two of the decremented blink counter is set. |
| `$006CC2` | `LAB_042B` | `AdvancePlayerMarkerBlinkSlot` | loop: Shared DBF after skipped, active-marker or inactive-marker paths advances to the next of the two player slots. |
| `$006CFA` | `LAB_042F` | `DrawSelectedPlayerMarkerBothBuffers` | join: Shared active/inactive marker body loads the selected player geometry, paints both fixed buffers, and restores the caller's D2. |
| `$006E24` | `LAB_043A` | `LoadMirroredTurnCorrectedHumanMove` | internal stage: Choose the ordinary mirrored joystick map when current facing XOR the stored turn-input flag is nonzero. |
| `$006E5C` | `LAB_043D` | `ReturnHumanMoveTranslation` | return: Return after the enabled human slots have been handled, or when the next slot is not human controlled. |
| `$00742C` | `LAB_0487` | `OffsetNormalActingFighterReferenceX` | internal stage: For zero acting-fighter facing, add twelve to its X byte; the nonzero-facing path instead adds forty then subtracts twelve. |
| `$007430` | `LAB_0488` | `StoreActingFighterReferenceX` | join: Store the selected acting reference X and begin fetching the other fighter's X/facing. |
| `$007452` | `LAB_0489` | `OffsetNormalOtherFighterReferenceX` | internal stage: For zero other-fighter facing, add twelve to its X byte; the nonzero-facing path uses the wrapped twenty-eight offset. |
| `$007456` | `LAB_048A` | `StoreOtherFighterReferenceX` | join: Store the other reference X, subtract it from the acting reference as a byte, and retain that wrapped signed difference. |
| `$007470` | `LAB_048B` | `PackFighterPairGeometryBits` | join: Shift the nonnegative-difference flag and OR in the acting and other facing bytes to form the geometry byte. |
| `$007498` | `LAB_048C` | `StoreFighterPairDistanceMagnitude` | join: Store the magnitude of the wrapped signed byte difference, then shift it right two for the quarter-distance byte. |

## Evidence and limits

All 90 assigned addresses are decoded instructions in R14. The manifest
pins the local instruction anchors and the source references for every
renamed label against the original image. Both the incoming reference and
its nearby instruction context are retained. Address-taking references
are distinguished from control transfers, and an encoded conditional branch
is not described as necessarily feasible. The audit also checks that none
of these addresses is a previously unnamed direct-call target.

No assigned instruction label remains unresolved in this slice. This means
that these **local roles** can be named; it does not certify every possible
input, external caller, interrupt interleaving, condition-code contract or
ordinary-play outcome. No new code range, pointer range, independent routine
ABI, runtime observation or original-author name is inferred from this pass.
The complete inventory and byte-exact rebuild are checked during project integration.
