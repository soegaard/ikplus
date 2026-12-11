# Computed dispatch tables (R5)

The recovered code contains **seven register-indirect transfers: five `JSR`s and two `JMP`s**. Six obtain their destinations from stored pointer tables. Those tables contain **68 longwords, 272 bytes, and 63 distinct destination addresses**. The seventh transfer uses two immediate callback assignments and contributes two more destinations. None of the 68 stored pointers is zero.

The checked machine-readable inventory is [dispatch-tables.json](dispatch-tables.json). Every table records its original bytes, ordered entries, runtime addresses, target names, repeated destinations and selector evidence. [dispatch-tables.cnf](../disassembly/annotations/dispatch-tables.cnf) adds source annotations; [format-dispatch-tables.py](../tools/format-dispatch-tables.py) renders the verified pointers as one symbolic `DC.L` per slot. This pass adds no code ranges and needs no new routine names.

Addresses below are runtime addresses in the unpacked executable, whose load address is `$600`. File offsets equal runtime addresses minus `$600`. Range ends are exclusive. “All transfers” means all register-indirect `JSR`/`JMP` instructions in the maintained recovered code; it is not a claim that the remaining opaque data cannot contain more code.

## Inventory

| Transfer | Form | Table or callback source | Stored extent | Stored slots | Distinct targets |
| --- | --- | --- | --- | ---: | ---: |
| `$02AFE` | `JSR (A0)` | `TitleStageHandlers` | `$02B02..$02B86` | 33 | 31 |
| `$05458` | `JSR (A0)` | `TitlePuzzleShiftHandlers` | `$053BA..$053CA` | 4 | 4 |
| `$0938E` | `JSR (A0)` | `FighterPainterDispatchTable` | `$09366..$09376` | 4 | 3 |
| `$0A5CC` | `JSR (A6)` | Two immediate `LEA ...,A6` assignments | No stored table | — | 2 |
| `$0C974` | `JSR (A0)` | `BombObjectStateHandlers` | `$0C90E..$0C92E` | 8 | 6 |
| `$0D4EC` | `JMP (A4)` | `MusicCommandJumpTable` | `$0D4EE..$0D51A` | 11 | 11 |
| `$1922A` | `JMP (A0)` | `SceneryHandlerPointers` | `$191F4..$19214` | 8 | 8 |

A slot is a stored pointer position. A destination is a routine address. Repeated pointers remain distinct slots, and an extra stored slot remains present even when the normal selector excludes it. These distinctions prevent the title table from becoming a misleading “33-stage sequence,” the fighter table from suggesting four different painters, and the bomb table from suggesting eight different state bodies.

## Title presentation: 33 stored pointers, normal indices 0–31

`StepTitlePresentation` reads `TitleStageIndex.W` at `$2AD4`, shifts it left twice at `$2AD8`, and compares that word offset with `$80` at `$2ADA`. The signed `BLT` at `$2ADE` permits dispatch; otherwise `$2AE2` marks `TitleScriptFinished`. The normal path clears the stage at `$2A7A` and advances it by one at `$2ACC`, so indices 0 through 31 are the usable stages. `MainExecutionFrozen` can suppress the eventual call at `$2AF6/$2AFA`.

The signed comparison is a property of this normal state progression, not a general unsigned array guard. A corrupt or wrapped negative word offset is not rejected by that comparison.

The physical table has a **33rd pointer at `$2B82`**, targeting `TitleStageIdle`. It is outside the normal bound and is not a null sentinel. The same idle routine is already slot 0. Slots 20 and 28 also repeat `TitleStageClearCenterPanel`; hence 33 stored slots resolve to 31 unique addresses.

The bodies implement the existing title sequence: particles and palette transitions, logo/credits, a sliding puzzle and the help display. The table exposes the sequence without inventing additional title stages.

| Slot | Pointer address | Target | Maintained symbol | Note |
| ---: | ---: | ---: | --- | --- |
| 0 | `$02B02` | `$02B86` | `TitleStageIdle` |  |
| 1 | `$02B06` | `$02B8C` | `TitleStageInitializeParticles` |  |
| 2 | `$02B0A` | `$02BA4` | `TitleStageAnimateParticles` |  |
| 3 | `$02B0E` | `$04E20` | `TitleStageFinishParticleMotion` |  |
| 4 | `$02B12` | `$04E56` | `TitleStageFadeParticleAccent` |  |
| 5 | `$02B16` | `$04E8A` | `TitleStageFadeParticlesToBlack` |  |
| 6 | `$02B1A` | `$04E9E` | `TitleStageClearScreen` |  |
| 7 | `$02B1E` | `$04ED8` | `TitleStageDrawLogo` |  |
| 8 | `$02B22` | `$04EE6` | `TitleStageDrawUpperCredits` |  |
| 9 | `$02B26` | `$04EF4` | `TitleStageDrawLowerCredits` |  |
| 10 | `$02B2A` | `$04F22` | `TitleStageFadeLogoPalette1` |  |
| 11 | `$02B2E` | `$04F52` | `TitleStageFadeLogoPalette2` |  |
| 12 | `$02B32` | `$04F82` | `TitleStageFadeLogoPalette3` |  |
| 13 | `$02B36` | `$04FB2` | `TitleStageRevealFighterPreview` |  |
| 14 | `$02B3A` | `$04FD0` | `TitleStageHold300Ticks` |  |
| 15 | `$02B3E` | `$05002` | `TitleStageFadeCreditsRed` |  |
| 16 | `$02B42` | `$05032` | `TitleStageHideCredits` |  |
| 17 | `$02B46` | `$05062` | `TitleStageIsolateCredits` |  |
| 18 | `$02B4A` | `$05082` | `TitleStageHold50Ticks` |  |
| 19 | `$02B4E` | `$05094` | `TitleStageFadeCreditsOut` |  |
| 20 | `$02B52` | `$050C2` | `TitleStageClearCenterPanel` |  |
| 21 | `$02B56` | `$05104` | `TitleStageHold20Ticks` |  |
| 22 | `$02B5A` | `$05136` | `TitleStageInitializePuzzle` |  |
| 23 | `$02B5E` | `$05206` | `TitleStageRevealPuzzleTiles` |  |
| 24 | `$02B62` | `$053CA` | `TitleStageSlidePuzzleStrips` |  |
| 25 | `$02B66` | `$055A4` | `TitleStageHoldPuzzle200Ticks` |  |
| 26 | `$02B6A` | `$055DE` | `TitleStageInitializeCardSplit` |  |
| 27 | `$02B6E` | `$055F6` | `TitleStageSplitCard` |  |
| 28 | `$02B72` | `$050C2` | `TitleStageClearCenterPanel` | Same target as slot 20 |
| 29 | `$02B76` | `$050A4` | `TitleStagePrepareHelpColors` |  |
| 30 | `$02B7A` | `$05712` | `TitleStageDrawHelpPanel` |  |
| 31 | `$02B7E` | `$058E0` | `TitleStageAnimateHelpColors` |  |
| 32 | `$02B82` | `$02B86` | `TitleStageIdle` | Extra stored entry; excluded by normal stage bound |

## Title puzzle: direction words choose four callbacks

At `$5448`, a direction word from the selected move script enters D1. `MULU #4,D1` at `$544C` converts it to a longword-table offset; `$5454` reads the pointer and `$5458` calls it. The order is **right, down, left, up**.

The move-index check at `$5410/$5412` allows 14 moves for script A or 15 for script B, using limits loaded at `$53DC/$53F8`. It does not validate the direction word. The actual stored directions independently establish the 0–3 range:

| Script | Address | Word count | Ordered direction words |
| --- | --- | ---: | --- |
| A | `$05326` | 14 | `1,2,3,0,1,2,3,0,1,2,3,0,1,2` |
| B | `$0539C` | 15 | `3,2,3,0,1,0,3,2,3,0,1,2,3,0,1` |

These source arrays and their exact bytes are also included in the manifest. Both scripts use all four directions.

| Slot | Pointer address | Target | Maintained symbol | Note |
| ---: | ---: | ---: | --- | --- |
| 0 | `$053BA` | `$05470` | `ShiftTitlePuzzleStripRight` |  |
| 1 | `$053BE` | `$05552` | `ShiftTitlePuzzleStripDown` |  |
| 2 | `$053C2` | `$054B4` | `ShiftTitlePuzzleStripLeft` |  |
| 3 | `$053C6` | `$05504` | `ShiftTitlePuzzleStripUp` |  |

## Fighter painters: four slots, three implementations

`DrawSelectedFighter` masks `CurrentFighterSlot` with 3 at `$9380`, stores that masked value in `DrawingFighterSlot` at `$9384`, and multiplies it by four before loading and calling the painter. This is an explicit four-slot selector bound.

Slots 2 and 3 point to the same implementation. Crucially, the stored `DrawingFighterSlot` remains 3 when selector 3 is used; the dispatcher does not normalize it back to 2. The duplicate pointer alone does not prove a fourth fighter, a harmless fallback for every downstream access, or that slot 3 can never be selected. The three distinct painters retain their existing names and plane-mapping interpretation.

| Slot | Pointer address | Target | Maintained symbol | Note |
| ---: | ---: | ---: | --- | --- |
| 0 | `$09366` | `$093C8` | `DrawFighterSlot0` |  |
| 1 | `$0936A` | `$094C8` | `DrawFighterSlot1` |  |
| 2 | `$0936E` | `$095CE` | `DrawFighterSlot2` |  |
| 3 | `$09372` | `$095CE` | `DrawFighterSlot2` | Same target as slot 2 |

## High-score border: two immediate callbacks, no table

`AnimateHighScoreBorder` selects A6 directly before each call of `VisitHighScoreBorderPieces`. The shared piece routine eventually executes `JSR (A6)` at `$A5CC`.

| Callback assignment | Visitor call | Target | Maintained symbol | Pass |
| --- | --- | --- | --- | --- |
| `LEA` at `$0A4F2` | `$0A4FE` | `$1BCA8` | `RestoreSpriteBackgroundAtPixelX` | Restore the old pieces |
| `LEA` at `$0A51C` | `$0A528` | `$1BAFE` | `DrawBonusSpriteAndShield` | Draw pieces at the updated phase |

The visitor processes twelve pieces per pass: its four loops use DBF counts 3, 1, 3 and 1 at `$A53C`, `$A55C`, `$A57A` and `$A59C`. The surrounding service gates on `HighScoreBorderEnabled`.

The `ANDI #7` at `$A5C4` belongs to **artwork selection**: it combines the border pattern with the piece index and selects a source word column. It does not choose between callbacks. The manifest therefore records two `callback_bindings` at the transfer site and sets its stored table entry count to zero. The formatter leaves these instructions untouched.

## Bomb object state: eight slots, six implementations

`ServiceBombBonusObjects` runs only when `BombBonusEnabled` is nonzero and `GameMode` equals 7. An object must also have a nonzero active byte to reach its computed call. The state comes from `$747+slot` through the `$C960` indexed byte read; `$C964` masks it by 7 and `$C968` scales it by four.

States 0, 5 and 7 all point to `BombObjectNoOp`, whose body is an `RTS`. They are valid, nonzero entries and are retained individually. Their repetition must not be converted into omitted slots or null pointers. This table has six unique destinations.

| Slot | Pointer address | Target | Maintained symbol | Note |
| ---: | ---: | ---: | --- | --- |
| 0 | `$0C90E` | `$0C92E` | `BombObjectNoOp` | RTS / no-op |
| 1 | `$0C912` | `$0CB1C` | `StepBombInitialFuseWait` |  |
| 2 | `$0C916` | `$0CBFC` | `StepBombEarlyFuse` |  |
| 3 | `$0C91A` | `$0CC66` | `StepBombMiddleFuseWait` |  |
| 4 | `$0C91E` | `$0CCA4` | `StepBombLateFuse` |  |
| 5 | `$0C922` | `$0C92E` | `BombObjectNoOp` | RTS / no-op; Same target as slot 0 |
| 6 | `$0C926` | `$0CDDA` | `StepBombFragment` |  |
| 7 | `$0C92A` | `$0C92E` | `BombObjectNoOp` | RTS / no-op; Same target as slot 0 |

## Music commands: eleven pointers indexed by byte offset

`DecodeMusicEventWord` reads an event word into D0 at `$D44C`. The comparison and unsigned `BLS` at `$D44E/$D452` route values at most `$64` to command dispatch. At `$D4E8`, the code reads a pointer from `MusicCommandJumpTable+D0.W` directly: **the command word is already a byte offset**, not a consecutive 0–10 command number.

The eleven defined offsets are `$00,$04,$08,$0C,$10,$14,$18,$1C,$20,$24,$28`. The runtime's `<= $64` gate is weaker than the table's actual bounds: it admits values beyond its 44-byte extent and values that are not multiples of four. The dispatcher supplies no further alignment or extent check. Correct command streams must supply a defined offset.

All eleven entries are distinct and nonzero. The next four bytes, beginning at `$D51A`, are `4E71 4E75` (`NOP; RTS`), which belong to `MusicCommandReturn`. They are not a twelfth table entry or sentinel. No command-use frequency or unused command slot is inferred from this pointer audit.

| Slot | Command word | Pointer address | Target | Maintained symbol | Note |
| ---: | ---: | ---: | ---: | --- | --- |
| 0 | `$00` | `$0D4EE` | `$0D51A` | `MusicCommandReturn` |  |
| 1 | `$04` | `$0D4F2` | `$0D536` | `MusicCommandSelectInstrument` |  |
| 2 | `$08` | `$0D4F6` | `$0D566` | `MusicCommandAdvancePattern` |  |
| 3 | `$0C` | `$0D4FA` | `$0D580` | `MusicCommandSetEnvelope` |  |
| 4 | `$10` | `$0D4FE` | `$0D588` | `MusicCommandSetPeriodSlide` |  |
| 5 | `$14` | `$0D502` | `$0D594` | `MusicCommandSetPitchModulation` |  |
| 6 | `$18` | `$0D506` | `$0D5AA` | `MusicCommandClearPeriodSlide` |  |
| 7 | `$1C` | `$0D50A` | `$0D5B2` | `MusicCommandClearPitchModulation` |  |
| 8 | `$20` | `$0D50E` | `$0D49A` | `MusicCommandRest` |  |
| 9 | `$24` | `$0D512` | `$0D51E` | `MusicCommandClearCiaBit1` |  |
| 10 | `$28` | `$0D516` | `$0D52A` | `MusicCommandSetCiaBit1` |  |

Slot 0 immediately returns without saving the advanced A1 to channel state at offset +22. Slot 8 consumes a rest duration, stores duration minus one and the updated event pointer, resets the envelope state, clears the audio channel's volume and returns. The other nine commands continue decoding at `$D44C` during the same music step; pattern advancement may first take the restart path at `$D5BA`.

The last two names intentionally describe the observed CIA port operation: `BCLR #1,$BFE001` and `BSET #1,$BFE001`. The table audit adds no hardware-filter interpretation beyond those instructions.

## Scenery: eight bounded event-service pointers

`DispatchCurrentSceneryHandler` increments `SceneryTick` at `$19214`, masks `SceneryEventId` by 7 at `$19220`, scales it by four and loads its pointer using PC-relative indexed addressing at `$19226`. The `JMP (A0)` is a tail dispatch: the selected handler eventually returns to the service's caller.

All eight entries are distinct and nonzero. Slot 0 is the event-selection routine itself. The mode-5/mode-7/high-score checks inside that routine govern new selection; the dispatcher does not apply them as a blanket stop to every already active event. The visible identities and state layouts retain the findings documented in [scenery-control.md](scenery-control.md).

| Slot | Pointer address | Target | Maintained symbol | Note |
| ---: | ---: | ---: | --- | --- |
| 0 | `$191F4` | `$1922C` | `DispatchSceneryEvents` |  |
| 1 | `$191F8` | `$193E6` | `AnimateFlyingBirds` |  |
| 2 | `$191FC` | `$196A2` | `AnimateHangingSpider` |  |
| 3 | `$19200` | `$1992C` | `AnimateTinyCrawler` |  |
| 4 | `$19204` | `$19A04` | `AnimateJumpingFish` |  |
| 5 | `$19208` | `$19CE4` | `AnimateFallingLeaves` |  |
| 6 | `$1920C` | `$19ED8` | `AnimatePacmanVisitor` |  |
| 7 | `$19210` | `$1A182` | `AnimatePeriscope` |  |

## Formatting and verification

The formatter works on the six table spans only. It accepts literal `DC.B`, `DC.W`, `DC.L` and zero-filled `DS` directives in the initial IRA output. It also accepts exact approved handler symbols in `DC.L`, which allows subsequent runs to verify already formatted output. Arbitrary assembler expressions are rejected.

Before writing, it verifies the following:

- The manifest identifies the known 362,496-byte image at load address `$600`.
- Every table has its expected extent, entry count, ordered target addresses and independently pinned SHA-256 digest.
- Each referenced target symbol is present at its audited address in the source's address comments.
- The seven register-indirect transfer sites and their instruction bytes match the audited inventory, including the two immediate A6 assignments for the border callback.
- The current table directives reproduce the exact original bytes and retain the expected boundaries. Unexpected interior labels or standalone comments are rejected rather than silently discarded.
- Reparsing the proposed symbolic rows reproduces those same bytes and leaves all source labels unchanged.

The optional `--original` argument also hashes the entire independent executable and compares every formatted table against its corresponding slice. Source-comment address checks assist diagnosis; the project's complete assembler comparison and assembled-label gate remain the independent checks of actual emitted addresses and bytes.

Run from the project root:

```sh
python3 tools/format-dispatch-tables.py source/ikplus.asm
```

Or supply the independent executable as well:

```sh
python3 tools/format-dispatch-tables.py source/ikplus.asm --original /path/to/unpacked-retail-image
```

The output keeps one longword per row, with its slot number, pointer address and target address. Repeated targets remain separate rows. Music rows additionally show the command byte offset; the extra title row explicitly states that normal stage bounds exclude it.

R5 validation used a private source copy. The first pass rendered all 68 symbolic pointers; a second pass left the file unchanged. Assembling the result with `vasmm68k_mot -no-opt -Fbin` reproduced all 362,496 original bytes exactly, with SHA-256:

```text
009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d
```

Targeted refusal checks also rejected a changed pointer, a wrong handler symbol, an assembler expression, an interior label or standalone comment, a removed extra title slot, altered manifest bytes, a wrong target-label address, a changed callback assignment and an altered indirect-transfer opcode. A failing CLI invocation left its input file unchanged.

The six tables account for 272 of those verified bytes. No executable bytes, callback assignments or table ordering are changed by this pass.
