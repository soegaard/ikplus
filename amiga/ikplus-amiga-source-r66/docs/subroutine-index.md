# Subroutine and call-site index

Generated from the final [assembly listing](../source/ikplus.asm) by [build-source-index.py](../tools/build-source-index.py). All addresses are hexadecimal Amiga runtime addresses; file offset = address − `$600`.

This index records direct `JSR`/`BSR` targets, including shared or alternate entries. It does **not** infer routine ends, register contracts, or caller ownership from the nearest label. Interrupt vectors and computed transfers require their own analysis; see the [control-flow index](control-flow-index.md) and the [exception/return audit](exception-transfers.md). Absence from this table does not mean an entry is unused. Calls inside residual code also do not establish an external path into that code.

The listing contains **639 call instructions**: **634 direct calls** to **229 distinct addresses**, plus **5 indirect call sites**.

For complete sortable data use [call-sites.tsv](call-sites.tsv), [symbol-index.tsv](symbol-index.tsv), and [source-index.json](source-index.json). The [assembly-constant index](assembly-constants.md) records 39 source-defined constants separately from runtime addresses; those field offsets, strides, counts and scale values are not callable targets.

## Named direct call targets

| Address | Entry label | Calls | Call-site addresses |
| --- | --- | ---: | --- |
| `$000B16` | `InstallRestartExceptionVectors` | 1 | `$0017FE` |
| `$000EC4` | `RefreshSceneCopperColors` | 1 | `$000FD8` |
| `$000EF4` | `WriteDisplayBitplanePointers` | 3 | `$000F2C`, `$000FCE`, `$001A0E` |
| `$000F24` | `InitializePlayfieldDisplay` | 1 | `$001A12` |
| `$00120C` | `ServiceTitleVBlank` | 1 | `$0010BE` |
| `$00133C` | `ServiceMusicTick` | 4 | `$000FC8`, `$006762`, `$006766`, `$00676A` |
| `$001368` | `StopAllAudioAndMusic` | 1 | `$0069A4` |
| `$0013BE` | `EnableMusicPlayback` | 2 | `$001922`, `$0069B2` |
| `$0013CC` | `ResetAudio3Effects` | 2 | `$0019C8`, `$0077B0` |
| `$0013F6` | `DispatchFighterPoseSounds` | 4 | `$001E8C`, `$005C74`, `$005ECE`, `$00C87E` |
| `$0014E6` | `SelectFighterPoseSound` | 1 | `$001440` |
| `$00159A` | `RequestSoundEffect` | 9 | `$000B08`, `$001160`, `$001454`, `$00BB10`, `$00BB80`, `$00BBA4`, `$00BD8C`, `$00CD88`, `$00CECC` |
| `$0015E6` | `PromotePendingSoundEffect` | 1 | `$000FC2` |
| `$00162C` | `ProgramAudio3Sample` | 2 | `$001288`, `$0012A8` |
| `$001936` | `InstallGameInterruptVectors` | 1 | `$001828` |
| `$0019C4` | `EnableGameDisplayAndInterrupts` | 1 | `$00192C` |
| `$001A2C` | `DisableGameDmaAndInterrupts` | 1 | `$0017E0` |
| `$001A48` | `PollKeyboardAndJoysticks` | 1 | `$000FDC` |
| `$001B5E` | `ReadJoystickPorts` | 1 | `$001AAA` |
| `$001B8E` | `NormalizeJoystickWord` | 2 | `$001B6C`, `$001B82` |
| `$001BCA` | `ConvertPackedArtOnce` | 1 | `$00181C` |
| `$001BF8` | `ConvertPackedWordsToScanlinePlanes` | 3 | `$001BDE`, `$001BE8`, `$001BF2` |
| `$001CD6` | `CopyBackgroundToBothScreens` | 3 | `$000AE4`, `$00183E`, `$0026D8` |
| `$001CF6` | `BuildMirroredFighterGraphics` | 1 | `$001810` |
| `$001DF4` | `MirrorFighterPacketOffset` | 1 | `$001DB8` |
| `$001E10` | `ReverseWordBits` | 8 | `$001D2E`, `$001D3A`, `$001D46`, `$001D52`, `$001D5E`, `$001DC6`, `$001DD0`, `$001DDA` |
| `$001E2A` | `ConvertFighterPacketOffset` | 1 | `$001D96` |
| `$001E4A` | `StepFightRound` | 1 | `$000B56` |
| `$001EA2` | `DrawFightFrameWithMessage` | 2 | `$001E6A`, `$006574` |
| `$001F1C` | `DrawAuxiliaryMessage` | 4 | `$001EFE`, `$001F08`, `$006044`, `$006560` |
| `$0024AC` | `RunTitlePresentation` | 2 | `$000ACA`, `$000BE0` |
| `$00280A` | `DrawTitleFighterReplicas` | 1 | `$0026B8` |
| `$002890` | `ConfigureTickDrivenAiSettings` | 1 | `$00261A` |
| `$0028C8` | `CaptureHalfSizeFighterMask` | 1 | `$0026A0` |
| `$00290C` | `CaptureQuarterSizeFighterMask` | 1 | `$0026B2` |
| `$00294A` | `CompressTitleMaskWords` | 2 | `$0028E6`, `$002924` |
| `$00299C` | `ReverseTitleMaskWord` | 2 | `$0028EE`, `$00292C` |
| `$0029E0` | `BlitTitleFighterReplica` | 2 | `$00285A`, `$002888` |
| `$002A7A` | `ResetTitleStageState` | 1 | `$0024AC` |
| `$002A98` | `StepTitlePresentation` | 1 | `$00121E` |
| `$002CB8` | `SelectTitleWipeCopper` | 1 | `$002BAE` |
| `$002CD0` | `UpdateTitleWipeCopperWaits` | 2 | `$002B92`, `$002CB8` |
| `$002E94` | `TitleRandomWord` | 2 | `$002F4E`, `$002F74` |
| `$002F1E` | `InitializeTitleParticles` | 1 | `$002570` |
| `$002FE2` | `RedirectTitleLeadingParticles` | 1 | `$002C1A` |
| `$00308E` | `StepAndDrawTitleParticles` | 4 | `$002BC6`, `$004E20`, `$004E64`, `$004E98` |
| `$0052A0` | `GetTitlePuzzleTileAddress` | 2 | `$00523C`, `$00524C` |
| `$0055BC` | `CycleTitlePuzzleColors` | 5 | `$005206`, `$0053CA`, `$0055A4`, `$0055DE`, `$0055F6` |
| `$00562E` | `ShiftTitleCardHorizontally` | 1 | `$0055FA` |
| `$0056AA` | `ShiftTitleCardVertically` | 1 | `$00560A` |
| `$005720` | `FadeTitlePaletteTowardTarget` | 9 | `$004E5E`, `$004E92`, `$004F2A`, `$004F5A`, `$004F8A`, `$004FBA`, `$00500A`, `$00503A`, `$00509C` |
| `$005974` | `CopyTitleLogoPanel` | 2 | `$002586`, `$004ED8` |
| `$0059BE` | `MaskTitleUpperCredits` | 1 | `$004EE6` |
| `$0059D2` | `MaskTitleLowerCredits` | 1 | `$004EF4` |
| `$005A3E` | `CopyTitleCreditsPanel` | 1 | `$005062` |
| `$005AC6` | `PromoteTitleCreditPixelsToHighPalette` | 1 | `$005074` |
| `$005AF2` | `CopyTitleHelpPanel` | 1 | `$005712` |
| `$005B42` | `RunPauseMode` | 1 | `$000B7E` |
| `$005D12` | `ResolveFightRound` | 1 | `$000B6A` |
| `$00615A` | `CheckPauseRequest` | 2 | `$001E90`, `$005C78` |
| `$0061D4` | `CompareFighterStandings` | 4 | `$005D5E`, `$005DBE`, `$005DCC`, `$005DF2` |
| `$006200` | `FightRoundContinues` | 1 | `$001E4A` |
| `$00623C` | `AdvanceRoundCycle` | 5 | `$000B94`, `$000BB4`, `$000BD2`, `$00614E`, `$00783E` |
| `$0063B8` | `InitializeFightersForRound` | 1 | `$006394` |
| `$00648C` | `RestoreAndDrawFighters` | 1 | `$001E74` |
| `$006492` | `DrawAllFightersInOrder` | 5 | `$001EAE`, `$006024`, `$006536`, `$00654E`, `$006582` |
| `$0064C8` | `DrawPauseFighterCopies` | 1 | `$005C60` |
| `$006548` | `DrawFightFrameAndWait` | 1 | `$005ED2` |
| `$00656C` | `DrawFightFramesUntilHoldExpires` | 13 | `$005EF2`, `$005F80`, `$005FC6`, `$005FFC`, `$006054`, `$006092`, `$0060A2`, `$00613C`, `$0061B6`, `$0061CC`, `$00A1AE`, `$00A1D4`, `$00A240` |
| `$0065A6` | `WaitAndSwapFightFrame` | 13 | `$001E80`, `$001F14`, `$005C66`, `$006048`, `$006540`, `$006564`, `$006592`, `$00A4AC`, `$00A4CA`, `$00B96E`, `$00C814`, `$00C828`, `$00C87A` |
| `$0065C4` | `PublishFightFrame` | 1 | `$0077C0` |
| `$00667A` | `ServiceKeyboardCommands` | 2 | `$001018`, `$001030` |
| `$006A4C` | `PackRecentKeyHistory` | 1 | `$00669C` |
| `$006AD8` | `DrawRoundStatusHud` | 2 | `$00662E`, `$00784A` |
| `$006AEE` | `DrawRoundNumber` | 1 | `$006ADA` |
| `$006B42` | `DrawGameStatusText` | 1 | `$006AE0` |
| `$006BBA` | `DrawRoundTime` | 2 | `$006082`, `$006AE6` |
| `$006C22` | `DrawFightSpeedBadge` | 3 | `$006730`, `$00698A`, `$007846` |
| `$006C42` | `DrawFixedHudBadge` | 1 | `$007842` |
| `$006C8C` | `BlinkPlayerHudMarkers` | 1 | `$0011A2` |
| `$006CE0` | `DrawActivePlayerHudMarker` | 1 | `$006CB4` |
| `$006CEE` | `DrawInactivePlayerHudMarker` | 12 | `$005F6E`, `$005FB4`, `$005FE0`, `$005FEA`, `$0062B8`, `$0062CA`, `$006CBC`, `$00A1BE`, `$00A1C4`, `$00A2DA`, `$00A31E`, `$00A326` |
| `$006D24` | `TranslatePlayerJoystickCommands` | 2 | `$00777E`, `$00C848` |
| `$006F04` | `ConfigureAiForRound` | 1 | `$00632E` |
| `$006F42` | `SelectComputerOpponent` | 1 | `$007024` |
| `$006FF0` | `UpdateComputerFighterControl` | 2 | `$002626`, `$007790` |
| `$0073DE` | `RandomAiChoiceIndex` | 4 | `$0071B2`, `$0071DE`, `$007232`, `$007266` |
| `$007402` | `ClassifyFighterPairGeometry` | 4 | `$006D7E`, `$006DA0`, `$007030`, `$00791A` |
| `$007666` | `CheckAllFighterContacts` | 1 | `$001E86` |
| `$00773C` | `WaitVBlankTicks` | 10 | `$0024C4`, `$0026C6`, `$00A2AA`, `$00A2C8`, `$00A81C`, `$00B8C8`, `$00B8F2`, `$00C762`, `$00C782`, `$00C7B8` |
| `$00775C` | `WaitForRasterRange` | 2 | `$001A08`, `$0065D0` |
| `$007772` | `UpdateFightersOneAndTwo` | 2 | `$00A3BA`, `$00A3FE` |
| `$00777E` | `UpdateAllFighters` | 2 | `$001E5C`, `$005EAE` |
| `$0077AA` | `StartFightGame` | 2 | `$000AFE`, `$0026E6` |
| `$0077C6` | `ClearAndInitializeGameState` | 2 | `$00191C`, `$0077B4` |
| `$00785C` | `RetailRandomByte` | 34 | `$0016B4`, `$0016C0`, `$002FE2`, `$003004`, `$00302E`, `$00304A`, `$005154`, `$005BB8`, `$005E26`, `$006448`, `$0070D4`, `$007132`, `$007180`, `$0073E0`, `$008292`, `$0082A0`, `$0097F6`, `$009818`, `$00A362`, `$00C0B8`, `$00CAA4`, `$00D076`, `$00D08C`, `$019270`, `$019290`, `$019348`, `$019A26`, `$019A36`, `$019C58`, `$019CF4`, `$019D52`, `$019D92`, `$01A1B0`, `$01A1BE` |
| `$00786A` | `AdvanceRetailRandomWord` | 2 | `$002E94`, `$00785C` |
| `$0078D2` | `ResolveFighterAttackContact` | 1 | `$00770A` |
| `$007C32` | `DrawHudGlyphBothBuffers` | 12 | `$006AFC`, `$006B08`, `$006B18`, `$006B28`, `$006BA6`, `$006BF6`, `$006C06`, `$007D24`, `$007DE0`, `$007E06`, `$00C582`, `$00C598` |
| `$007CCC` | `AddRoundPointsAndDrawPips` | 2 | `$006280`, `$007BA6` |
| `$007D44` | `AwardScoreAndDrawDigits` | 6 | `$00607C`, `$006286`, `$007BA0`, `$007E24`, `$00B81E`, `$00C6D8` |
| `$007E18` | `AwardScorePreservingPendingState` | 2 | `$00BB40`, `$00D22A` |
| `$007E32` | `UpdateSceneMessage` | 10 | `$001EC8`, `$006030`, `$006126`, `$006484`, `$006586`, `$00A446`, `$00B944`, `$00C80A`, `$00C81E`, `$00C834` |
| `$007EE4` | `RestoreSceneMessagePointerBothBuffers` | 1 | `$00831E` |
| `$007F18` | `DrawSceneMessagePointer` | 1 | `$008D58` |
| `$007F44` | `ChooseMessageSpeakerColumn` | 1 | `$007EAA` |
| `$008148` | `ChooseSceneMessageLeftColumn` | 1 | `$007E9E` |
| `$008194` | `DrawMessageSpeaker` | 1 | `$007EDC` |
| `$00825A` | `AnimateMessageSpeakerDecorations` | 1 | `$008210` |
| `$0082FA` | `RestoreSceneMessageBothBuffers` | 4 | `$0062A8`, `$007E4E`, `$007EB8`, `$008A48` |
| `$008A2E` | `InterpretSceneMessage` | 1 | `$007ED0` |
| `$008C2A` | `DrawSceneMessageCharacter` | 5 | `$008AB6`, `$008B2A`, `$008B54`, `$008BDE`, `$008BF0` |
| `$008CA8` | `DrawSceneMessagePanel` | 1 | `$007ECA` |
| `$008D5E` | `GetMessagePanelColumnAddress` | 3 | `$008CD6`, `$008D0A`, `$008D28` |
| `$008D72` | `PaintPlanarByteRows` | 9 | `$008C82`, `$008C90`, `$008CE4`, `$008CF2`, `$008D00`, `$008D18`, `$008D36`, `$008D44`, `$008D52` |
| `$008DC8` | `RestoreCurrentSceneMessageBand` | 2 | `$00A2FE`, `$00A3F6` |
| `$008DD0` | `RestoreSceneMessageBackground` | 3 | `$008306`, `$008314`, `$008DC8` |
| `$0091D6` | `DrawHitReactionEffect` | 1 | `$0093BA` |
| `$009290` | `DrawFloatingHitAward` | 1 | `$0093B4` |
| `$0092FE` | `DrawAdditionalHitEffect` | 1 | `$0093C0` |
| `$009376` | `DrawSelectedFighter` | 18 | `$00266A`, `$006498`, `$0064AE`, `$0064C0`, `$0064D4`, `$0064E0`, `$0064F2`, `$0064FE`, `$006510`, `$00651C`, `$00A47A`, `$00A486`, `$00A49A`, `$00A4BE`, `$00B94E`, `$00C80E`, `$00C822`, `$00C852` |
| `$0093C8` | `DrawFighterSlot0` | 1 | `$0081FA` |
| `$0095CE` | `DrawFighterSlot2` | 1 | `$00CDBC` |
| `$0096E0` | `ClearAllBonusCollisionMasks` | 6 | `$00639A`, `$00B71A`, `$00B7DC`, `$00B8E4`, `$00C5C6`, `$00C7A4` |
| `$009722` | `ClearFortyByteRows` | 4 | `$0096EA`, `$0096FA`, `$00970A`, `$00971A` |
| `$00978A` | `ResidualCopyMaskToFourPlanes` | 2 | `$00975C`, `$009782` |
| `$0097B0` | `SelectRequestedFighterMove` | 3 | `$006466`, `$00728A`, `$009A46` |
| `$009830` | `ForceFighterMove` | 10 | `$0025DA`, `$005B90`, `$005C1A`, `$005CA2`, `$007C12`, `$00998C`, `$00A34C`, `$00B86E`, `$00C624`, `$00C71C` |
| `$0098F8` | `UpdateFighterAnimation` | 9 | `$00262C`, `$005BCC`, `$005BD2`, `$005BDE`, `$005C54`, `$007794`, `$00B88A`, `$00C738`, `$00C84C` |
| `$009CC6` | `ApplyFighterFrameDisplacement` | 2 | `$009B58`, `$009C48` |
| `$009CD8` | `ApplyDirectedFighterDisplacement` | 1 | `$009CBE` |
| `$00A110` | `ProcessHighScoreEntry` | 1 | `$000B8E` |
| `$00A32C` | `BrowseHighScoreTable` | 1 | `$00A126` |
| `$00A440` | `BeginHighScoreDisplay` | 2 | `$00A284`, `$00A3AE` |
| `$00A450` | `RestartHighScoreDisplayClock` | 2 | `$00A2A0`, `$00A2BE` |
| `$00A468` | `DrawHighScoreSceneFrame` | 3 | `$00A3BE`, `$00A402`, `$00A460` |
| `$00A4D0` | `AnimateHighScoreBorder` | 1 | `$00116C` |
| `$00A530` | `VisitHighScoreBorderPieces` | 2 | `$00A4FE`, `$00A528` |
| `$00A5B2` | `DrawHighScoreBorderPiece` | 4 | `$00A540`, `$00A560`, `$00A57E`, `$00A5A0` |
| `$00A5D6` | `DrawSmallGlyphBothBuffers` | 5 | `$00A78E`, `$00A7CC`, `$00A812`, `$00A838`, `$00A88E` |
| `$00A5E8` | `DrawSmallGlyphCurrentBuffer` | 9 | `$002002`, `$00A924`, `$00AB84`, `$00AC0A`, `$00AC1A`, `$00AC2A`, `$00AC80`, `$00ACE0`, `$00AD0C` |
| `$00A6EA` | `EnterHighScoreInitials` | 1 | `$00A28A` |
| `$00A8BC` | `ReadInitialsJoystick` | 2 | `$00A70E`, `$00A740` |
| `$00A8E4` | `DrawBeltNameAtColumn` | 2 | `$001FCC`, `$001FEA` |
| `$00A8EC` | `DrawHighScoreBeltName` | 1 | `$00AC40` |
| `$00A938` | `UpdateFighterBeltColors` | 3 | `$006088`, `$006634`, `$00784E` |
| `$00A9BC` | `FindBeltRankForScore` | 3 | `$00A8FA`, `$00A976`, `$00A9A6` |
| `$00AB4E` | `DrawHighScoreHeadings` | 1 | `$00ABA4` |
| `$00AB94` | `DrawVisibleHighScoreRows` | 2 | `$00A4A6`, `$00A4B2` |
| `$00ACBA` | `DrawSmallBcdByte` | 4 | `$00ABF4`, `$00AC5E`, `$00AC6C`, `$00AC74` |
| `$00AD16` | `SortHighScoreRows` | 2 | `$00A120`, `$00A1DE` |
| `$00AD54` | `CompareHighScoreRows` | 2 | `$00A198`, `$00AD2E` |
| `$00AD7E` | `SwapHighScoreRows` | 1 | `$00AD38` |
| `$00ADAE` | `RestoreLowerSceneAndResetLists` | 1 | `$007822` |
| `$00ADCE` | `RestoreLowerSceneBothBuffers` | 8 | `$005B42`, `$005C82`, `$00A2F8`, `$00A3F0`, `$00A44A`, `$00ADAE`, `$00B8D2`, `$00C792` |
| `$00ADF4` | `RestoreLowerSceneBackground` | 4 | `$001EA8`, `$00A46E`, `$00ADDA`, `$00ADE8` |
| `$00AE4A` | `RestoreFrameBackground` | 10 | `$00601E`, `$00648C`, `$0064C8`, `$006530`, `$006548`, `$00657C`, `$00B93E`, `$00C804`, `$00C818`, `$00C82E` |
| `$00AE58` | `RestoreFighterBackgrounds` | 1 | `$00AE4A` |
| `$00AF00` | `ClearFighterRestorationList` | 4 | `$001EA2`, `$0025F0`, `$00A468`, `$00AEF8` |
| `$00AF44` | `ClearBackgroundShadowPlane` | 1 | `$001822` |
| `$00AF52` | `ClearDrawingShadowPlane` | 1 | `$00AE50` |
| `$00AF56` | `ClearBitmapShadowPlane` | 1 | `$00AF4A` |
| `$00AF7E` | `DrawFighterFloorShadow` | 3 | `$0094C0`, `$0095C6`, `$0096C4` |
| `$00B00A` | `FilterFloorShadowEdges` | 12 | `$001E7A`, `$001EF8`, `$001F0E`, `$006036`, `$006528`, `$00653A`, `$006552`, `$00658C`, `$00A4A0`, `$00A4C4`, `$00B962`, `$00C874` |
| `$00B706` | `EnterBonusRound` | 1 | `$000BA4` |
| `$00B8FE` | `ClearBonusPresentation` | 2 | `$00B714`, `$00B8CC` |
| `$00B93E` | `ServiceBonusFrame` | 7 | `$00B7D6`, `$00B7F4`, `$00B82E`, `$00B840`, `$00B8A0`, `$00B930`, `$00B936` |
| `$00B97A` | `DrawBonusShield` | 1 | `$00B954` |
| `$00BA02` | `InitializeBonusState` | 2 | `$00B76A`, `$00C638` |
| `$00BA5A` | `QueueBonusReactionSound` | 2 | `$00B890`, `$00C73E` |
| `$00BA8E` | `DispatchBonusBall` | 1 | `$0011AC` |
| `$00BC64` | `AdvanceBallSpritePhase` | 1 | `$00BC34` |
| `$00BCDC` | `AdvanceBallFixedPoint` | 6 | `$00BC2E`, `$00CB46`, `$00CC4C`, `$00CC8A`, `$00CCD8`, `$00CDF2` |
| `$00BEB2` | `NegateBonusVelocityY` | 3 | `$00BB74`, `$00BD54`, `$00CF0E` |
| `$00BEDA` | `NegateBonusVelocityX` | 4 | `$00BB28`, `$00C042`, `$00CF14`, `$00D214` |
| `$00BF02` | `HalveBonusVelocityY` | 3 | `$00BDA6`, `$00BDCA`, `$00BE2A` |
| `$00BF20` | `HalveBonusVelocityX` | 1 | `$00BE50` |
| `$00BF3E` | `SpawnBonusBall` | 1 | `$00BC56` |
| `$00C164` | `DrawAllBallShadows` | 1 | `$00BC50` |
| `$00C188` | `RestoreAndDrawBonusShadow` | 1 | `$00D152` |
| `$00C1E4` | `DrawBonusObjectShadow` | 1 | `$00C17A` |
| `$00C2C6` | `DrawAllBallSprites` | 1 | `$00BC4A` |
| `$00C32C` | `CheckBonusCollisions` | 1 | `$00BAAC` |
| `$00C3EC` | `SelectShieldPose` | 2 | `$00B7B2`, `$00B948` |
| `$00C552` | `ResidualDrawHudHex16` | 2 | `$00C53E`, `$00C546` |
| `$00C56C` | `ResidualDrawHudHex8` | 2 | `$00C558`, `$00C560` |
| `$00C5AC` | `EnterBombBonusRound` | 1 | `$000BC2` |
| `$00C7C4` | `ResetBombBonusScene` | 2 | `$00C5C0`, `$00C786` |
| `$00C82E` | `ServiceBombBonusFrame` | 4 | `$00C696`, `$00C6AE`, `$00C6E8`, `$00C74A` |
| `$00C88A` | `DrawBombKickContactStrip` | 1 | `$00C868` |
| `$00C930` | `ServiceBombBonusObjects` | 1 | `$0011B2` |
| `$00C99E` | `SpawnBombWhenReady` | 1 | `$00C98A` |
| `$00CCFC` | `DrawActiveBombExplosions` | 1 | `$00C86E` |
| `$00CD36` | `DrawBombExplosion` | 2 | `$00CD12`, `$00CD2E` |
| `$00CE46` | `RestoreBombFragmentAndCheckPlayer` | 1 | `$00CDDA` |
| `$00CF1C` | `DrawBombFragment` | 1 | `$00CE2E` |
| `$00CFCC` | `ExplodeBombIntoFragments` | 2 | `$00CC44`, `$00CCCE` |
| `$00D0B8` | `DrawBombBodyAndFuse` | 4 | `$00CB58`, `$00CC5E`, `$00CC9C`, `$00CCEA` |
| `$00D15A` | `RestoreBombAndCheckKick` | 4 | `$00CB1C`, `$00CBFC`, `$00CC66`, `$00CCA4` |
| `$00D284` | `StepAllMusicChannels` | 1 | `$001360` |
| `$00D308` | `StepMusicChannel` | 4 | `$00D298`, `$00D2B2`, `$00D2CC`, `$00D300` |
| `$01894C` | `InitializeScenery` | 1 | `$001816` |
| `$018952` | `ServiceSceneryInterrupt` | 1 | `$001166` |
| `$018A1E` | `InitializeWaterTables` | 1 | `$01897A` |
| `$018C7E` | `AnimateWaterPhases` | 1 | `$018C5E` |
| `$018CE2` | `AnimateSunReflection` | 1 | `$018C70` |
| `$018DC2` | `AnimateShoreline` | 1 | `$018C64` |
| `$018F44` | `AnimateWaterFoam` | 1 | `$018C6A` |
| `$0191A0` | `AdvanceWaterPhaseDrift` | 1 | `$018CDA` |
| `$019214` | `DispatchCurrentSceneryHandler` | 1 | `$018C76` |
| `$0194EA` | `RestoreBirdBackgrounds` | 2 | `$019436`, `$01954E` |
| `$01954E` | `DrawBirdFlock` | 1 | `$019442` |
| `$019904` | `RestorePreviousCrawlerMark` | 1 | `$018C48` |
| `$019B6A` | `RestorePreviousFishMark` | 1 | `$018C42` |
| `$019B92` | `RestoreSceneryStrip` | 8 | `$01991E`, `$019B84`, `$019D3A`, `$019D46`, `$019E22`, `$019E2E`, `$019F24`, `$01A31A` |
| `$01A300` | `RestorePreviousPeriscopeMark` | 1 | `$018C4E` |
| `$01BAFE` | `DrawBonusSpriteAndShield` | 8 | `$00B9E2`, `$00B9FA`, `$00C318`, `$00D132`, `$019DE6`, `$019DF2`, `$019E56`, `$019FFA` |
| `$01BB12` | `BlitMaskedObject` | 19 | `$006C60`, `$006C6C`, `$006C78`, `$006C84`, `$006D0E`, `$006D1A`, `$007F3C`, `$0082EC`, `$00927E`, `$009288`, `$0092EA`, `$0092F6`, `$009354`, `$00935E`, `$00C906`, `$0199BA`, `$019B58`, `$01A2D0`, `$01A2F8` |
| `$01BC16` | `RecordRestoreEntryAndComposePixels` | 1 | `$01BBFA` |
| `$01BC26` | `ComposeMaskedPixels` | 1 | `$01BC02` |
| `$01BCA8` | `RestoreSpriteBackgroundAtPixelX` | 2 | `$00C3A2`, `$00D272` |
| `$01BCBC` | `RestoreSpriteBackgroundAtCoarseX` | 2 | `$007F06`, `$007F10` |
| `$01BD5C` | `RestoreMaskedBackgroundRows` | 1 | `$01BD50` |
| `$01BDBA` | `IntersectCollisionBitplanes` | 1 | `$00C3C0` |
| `$01BEF0` | `ClearSpriteSilhouette` | 2 | `$00CF7C`, `$00D0F8` |
| `$01C076` | `OrBackgroundAndTestSpriteContacts` | 2 | `$00CEAA`, `$00D1A6` |
| `$02475C` | `CheckStartupDiskSignature` | 1 | `$00180A` |
| `$024878` | `FinishStartupDriveSelection` | 2 | `$024828`, `$02484A` |
| `$0248C0` | `ResidualStartupDriveDelay` | 3 | `$0248AA`, `$0248B2`, `$0248BA` |

## Direct call targets retaining provisional names

None in the currently decoded direct-call set.

## Indirect calls

The encoded instruction does not determine a single destination. The verified selection tables or callback choices are linked below; these are kept separate from direct instruction-encoded edges. The [dispatch audit](dispatch-tables.md) records every stored slot, duplicate, selector constraint and the two computed JMP sites.

| Call site | Instruction | Selection source |
| --- | --- | --- |
| `$002AFE` | `JSR (A0)` | `TitleStageHandlers` at `$2B02`, stages 0..31; [title sequence](title-presentation.md) |
| `$005458` | `JSR (A0)` | `TitlePuzzleShiftHandlers` at `$53BA`, four directions; [title strip moves](title-presentation.md) |
| `$00938E` | `JSR (A0)` | `FighterPainterDispatchTable` at `$9366`; [fighter drawing](fighting-engine.md) |
| `$00A5CC` | `JSR (A6)` | Selected draw `$1BAFE` or restore `$1BCA8` callback; [high-score border](text-highscores.md) |
| `$00C974` | `JSR (A0)` | `BombObjectStateHandlers` at `$C90E`, states 0..7; [bomb states](bomb-bonus.md) |
