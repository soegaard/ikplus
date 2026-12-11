# Bonus and late-code automatic-label audit (R15)

R15 gives descriptive names to **all 101 R14 automatic instruction labels at
or above `$B700`**. Each name identifies an internal loop, gate, join, return
or stage in code that R14 already decoded. This audit adds **zero executable
bytes and zero independently callable subroutines**. It changes no existing
semantic name, code/data classification, CODE range or PTRS range.

The per-address decisions, exact opcode evidence and qualifications are in
[label-audit-bonus.json](label-audit-bonus.json). The maintained annotations
are in [label-audit-bonus.cnf](../disassembly/annotations/label-audit-bonus.cnf);
[ikplus.asm](../source/ikplus.asm) is the regenerated reading copy. Automatic
identifiers in the tables below always refer to **R14**: IRA numbering can
change when another label receives a name. Runtime addresses are stable;
subtract `$600` for offsets in the reference image.

## Findings and navigation improvements

### Ball foreground, physics and spawning

The foreground names distinguish frame publication, shield-strip selection
and reaction-sound publication. The reset loop at `$BA04` clears ten selected
byte fields per slot, rather than all nineteen slot arrays. Saved drawing
pointers are cleared separately. The dispatcher calculates all four contact
results before its descending five-slot motion scan. `$BC3A` continues that
scan after either a skipped or processed slot, while `$BC5C` is its shared
return. These roles follow the existing
[ball-bonus contracts](ball-bonus-contracts.md) and instructions at
`$BAAC..$BC5C`.

The new physics names preserve branch order. `$BDAC` is the original NOP
after optional bit-three Y damping and before the alternating bit-five
decision. `$BE1A` handles one-shot bit-four damping only on the nonalternating
path. `$BE40` joins the vertical paths before horizontal damping. `$BE5C`
checks Y against 104 only after the earlier below-floor branch; reflected
floor crossings bypass it. `CheckUnreflectedBonusYLimit` therefore describes
the actual incoming condition without implying a universal vertical clamp.
The manifest pins `$BD3A`, `$BDBA`, `$BE26` and `$BE66` as evidence.

The spawn names separate choosing a vacant slot from activating it. At
`$BF92`, the cursor is stored **before** the 64-ball completion test. A
complete schedule can reach that store without initializing another ball.
Both origin choices join at `$C058` to clear the distance accumulator.
`$C08C` adds eight fractional units to speed and explicitly carries into the
integer byte. These labels preserve the existing scheduler contract.

### Shadows and contact results

Four shadow visits, four sprite visits and four contact visits now have
distinct loop names. The contact scan clears both result arrays before
using old framebuffer pointers to restore and test previous silhouettes.
The fighter and shield results remain distinct: `$C3D6` tests D1 after the
optional D0-result store. An already-set player-hit latch bypasses the
119-to-269 pixel-X prefilter before the shared intersection at `$C3C0`.

The shadow selector at `$C1F2` has two entry baselines: `$B5` for direct
drawing and `$B6` after restoration. It clears the saved pointer before
rejecting a height. Accepted selectors zero through seven read eight-word
windows beginning at `$C14C - 2*selector`. `$C14C` is an address anchor within
overlapping windows, not evidence that an independent table starts there.
The separate data-label audit owns that anchor. The row body at `$C294`
uses a 160-byte destination stride. The exact selector, source-address and
row-loop instructions are recorded in the manifest.

### Bomb foreground, explosions and fragments

The bomb foreground now exposes its human-player gate, outcome wait,
hit-reaction entry, active-object drain, next-player decision and cleanup.
Human slots are considered in order one then zero. On success, packed-BCD
`$50` hundreds prepares the 5000-point award. On failure, a recovered fighter
skips animation updates while frame service continues. The active count is
the ordered service observation documented in
[bomb-runtime-contracts.md](bomb-runtime-contracts.md), not a new snapshot
of all final flags. The original post-drain instruction at `$C75A` clears
**BallBonusEnabled** at `$69F`; this audit preserves that operand.

The central explosion has explicit cursor, retirement, borrowed-painter
and restoration stages. `$CD8C` increments the stored cursor but still uses
the old cursor retained in D0 for the current pose. Both an out-of-bounds
position and a negative pose token retire the parent by clearing its cursor,
active byte and state. Drawn and retired paths converge at `$CDC2`, which
restores fighter-two pose, X, facing and the capture word. These are internal
parts of the existing explosion painter, not new subroutine entries.

The fragment-counter join at `$D006` retains the already selected count of
**three or four**, determined by the other parent flag. Fuse drawing and
restoration now name their matching pointer-selection joins at `$D128` and
`$D268`; both mask phase to six bits, clamp to 35 and scale by four. Common
handler exits are explicitly categorized as returns. The broader existing
contracts remain in [bomb-bonus.md](bomb-bonus.md) and
[bomb-runtime-contracts.md](bomb-runtime-contracts.md).

### Shared sprite helpers

Repeated right-edge decisions now state their consumer: sprite drawing,
background restoration, collision intersection, silhouette clearing,
background OR, or combined contact testing. At these stages the coordinate
is already **coarse X**. Below 168 retains the interior mask; from 168 the
right mask is selected; at least 176 rejects the operation. Earlier entry
conversions and left-edge checks remain part of their existing routines.
Stencil drawing takes a separate earlier branch, so these names do not
claim that every draw uses the fixed edge masks. See
[sprite-contracts.md](sprite-contracts.md) and
[collision-contracts.md](collision-contracts.md).

`DrawSpriteWithoutRestoreRecord` at `$1BC02` means effective D0.W is zero.
It does not disable collision-mask capture, whose A6 pointer was selected
separately. `$1BC6E` joins after optional capture, complements the union of
the four source planes, and composes the destination colors. The three
height-finalization joins preserve subtraction of one for DBF; naming adds
no zero-height guard and changes no clipping behavior.

### Startup disk scan and residual code

The disk-checker names separate zero-buffer clearing, completion polling,
alignment setup, overlapping-word scanning, the second signature check and
failure publication. The clear loop covers `$78000..$7B000` (end exclusive):
3072 longwords. Each no-match signature pass makes `$1D01` longword reads
from a DBEQ counter initialized to `$1D00`, advancing two bytes per read.
Sixteen alignment candidates are considered. These are instruction-derived
bounds, not observations of a successful hardware read.

After the first pattern matches, `$2482E` subtracts four from the cursor
that already advanced two, so the second longword begins two bytes before
the matching candidate. A candidate at the first buffer position makes
that read begin at `$77FFE`; no lower-bound guard is inferred. Failure
publication writes `$FFFF` to `StartupDiskCheckFailed` at `$61A` through
the original base-plus-displacement operand. Only equality in the second
comparison reaches the zero success store. The existing qualification in
[exception-transfers.md](exception-transfers.md) remains: startup holds CPU
interrupt mask level seven, so installing a level-one completion handler
does not establish that it executes during this call.

The hexadecimal-nibble joins, pose-patcher loops and drive delay retain the
`Residual` prefix. Their local behavior is clear enough to name, while no
external entry into their respective families has been established. The
self-erasure loop clears ten longwords of its own prefix and its surviving
tail jumps to `$600`. The delay runs its self-targeting DBF 65,536 times
per established internal call; that is an instruction count, not measured
elapsed time. See [residual-print.md](residual-print.md),
[residual-code.md](residual-code.md) and
[exception-transfers.md](exception-transfers.md).

## Remaining uncertainty

No assigned label remains automatic: all 101 have supported local roles.
This does not resolve residual external reachability, startup hardware
behavior, arbitrary corrupted state, or all foreground/interrupt
interleavings. No additional independent entry point, executable region,
newly executed gameplay scenario or hardware timing result is claimed.
The manifest carries the relevant qualification for each residual and disk
entry, plus narrower limits on selective reset, cursor commitment, the
Y-limit branch, shadow windows and fragment count.

## Coverage and evidence checks

| Measure | Count |
| --- | ---: |
| Assigned R14 instruction labels | 101 |
| Named | 101 |
| Retained automatic names | 0 |
| Gate locations | 12 |
| Internal Stage locations | 12 |
| Join locations | 36 |
| Loop locations | 21 |
| Return locations | 20 |
| Unique pinned instruction evidence rows | 518 |
| Decoded incoming control-flow edges | 143 |
| New independent subroutines | 0 |
| New instruction bytes | 0 |

Every evidence instruction is pinned to both the baseline source row and the raw image. Every incoming branch, DBcc or direct jump referencing an assigned R14 label is decoded from its opcode bytes and checked against the audited address. Coverage and name/address uniqueness are checked. This is a naming and control-flow audit, not a new emulation claim. Whole-image regeneration and fidelity validation belong to the enclosing R15 build.

R14 source SHA-256: `be6d45c124381af2f10538bce70034d34fae13ca4267f3a405809dd61e98d185`.

Reference SHA-256: `009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`; origin `$600`, size 362,496 bytes.

## Complete address decisions

Every row is **named**. Category identifies a local role, not an independent subroutine. The JSON supplies the enclosing routine, precise bytes and limitations for each decision.

### Ball foreground, shield and dispatcher (14)

| Address | R14 automatic label | R15 name | Local role |
| --- | --- | --- | --- |
| `$0B744` | `LAB_0678` | `ClearBallBonusFramebufferSlots` | loop |
| `$0B890` | `LAB_067E` | `PresentBallBonusHitDrainFrame` | join |
| `$0B968` | `LAB_0683` | `PublishBallBonusFrame` | join |
| `$0B9E0` | `LAB_0685` | `DrawSelectedShieldStrip` | join |
| `$0BA00` | `LAB_0686` | `ReturnFromBonusShieldDraw` | return |
| `$0BA04` | `LAB_0688` | `ClearNextBonusStateSlot` | loop |
| `$0BA82` | `LAB_068A` | `StoreBonusReactionSoundDelay` | join |
| `$0BA8C` | `LAB_068B` | `ReturnFromBonusReactionSound` | return |
| `$0BAAC` | `LAB_068D` | `BeginEnabledBallBonusScan` | internal stage |
| `$0BB10` | `LAB_0690` | `RequestBallDeflectionSound` | join |
| `$0BB4A` | `LAB_0691` | `ContinueBallAfterContactHandling` | join |
| `$0BC24` | `LAB_0694` | `MarkBallBodyContactHandled` | join |
| `$0BC3A` | `LAB_0696` | `AdvanceBallBonusSlotScan` | loop |
| `$0BC5C` | `LAB_0697` | `ReturnFromBallBonusDispatch` | return |

### Ball phase, physics and spawning (14)

| Address | R14 automatic label | R15 name | Local role |
| --- | --- | --- | --- |
| `$0BC8C` | `LAB_069C` | `AdvanceNonnegativeBallSpin` | internal stage |
| `$0BCA2` | `LAB_069D` | `CheckBallKindToggleGate` | join |
| `$0BCD2` | `LAB_069E` | `ReturnFromBallSpritePhase` | return |
| `$0BDAC` | `LAB_06A3` | `CheckAlternatingBounceFlag` | join |
| `$0BE1A` | `LAB_06A5` | `ApplyOneShotBounceDamping` | gate |
| `$0BE40` | `LAB_06A6` | `CheckHorizontalBounceDamping` | join |
| `$0BE5C` | `LAB_06A7` | `CheckUnreflectedBonusYLimit` | gate |
| `$0BEB0` | `LAB_06AA` | `ReturnFromBonusFixedPoint` | return |
| `$0BF7C` | `LAB_06B1` | `ScanVacantBallSlot` | loop |
| `$0BF92` | `LAB_06B2` | `CommitVacantBallSlot` | internal stage |
| `$0C04E` | `LAB_06B4` | `SetLeftBallSpawnOrigin` | internal stage |
| `$0C058` | `LAB_06B5` | `ResetBallSpawnDistance` | join |
| `$0C08C` | `LAB_06B7` | `IncreaseBallSpawnSpeed` | internal stage |
| `$0C122` | `LAB_06BB` | `ReturnFromBallSpawn` | return |

### Shadows, drawing and contact results (14)

| Address | R14 automatic label | R15 name | Local role |
| --- | --- | --- | --- |
| `$0C17A` | `LAB_06C1` | `DrawNextBallShadow` | loop |
| `$0C1DA` | `LAB_06C3` | `PrepareRestoredBonusShadowHeight` | join |
| `$0C1F2` | `LAB_06C5` | `SelectBonusShadowHeightWindow` | join |
| `$0C240` | `LAB_06C6` | `CheckBonusShadowRightEdge` | gate |
| `$0C256` | `LAB_06C7` | `LocateBonusShadowDestination` | join |
| `$0C294` | `LAB_06C8` | `ComposeBonusShadowRow` | loop |
| `$0C2C4` | `LAB_06C9` | `ReturnFromBonusShadowDraw` | return |
| `$0C2E8` | `LAB_06CB` | `DrawNextBallSprite` | loop |
| `$0C33A` | `LAB_06CD` | `ClearNextBallContactFlags` | loop |
| `$0C360` | `LAB_06CE` | `TestNextBallContactSlot` | loop |
| `$0C3C0` | `LAB_06CF` | `IntersectBallContactMasks` | join |
| `$0C3D6` | `LAB_06D0` | `CheckBallShieldContactResult` | join |
| `$0C3E6` | `LAB_06D1` | `AdvanceBallContactSlot` | loop |
| `$0C4BC` | `LAB_06D4` | `ReturnFromShieldPoseSelection` | return |

### Residual hexadecimal printer (2)

| Address | R14 automatic label | R15 name | Local role |
| --- | --- | --- | --- |
| `$0C582` | `LAB_06E1` | `ResidualDrawHighHexNibble` | join |
| `$0C598` | `LAB_06E2` | `ResidualDrawLowHexNibble` | join |

### Bomb foreground and kick strip (14)

| Address | R14 automatic label | R15 name | Local role |
| --- | --- | --- | --- |
| `$0C606` | `LAB_06E5` | `ClearBombBonusSavedPointers` | loop |
| `$0C60E` | `LAB_06E6` | `TryBombBonusPlayer` | gate |
| `$0C6AE` | `LAB_06E7` | `WaitForBombBonusOutcome` | loop |
| `$0C6FA` | `LAB_06E8` | `BeginBombBonusHitReaction` | internal stage |
| `$0C722` | `LAB_06E9` | `DrainBombBonusAfterHit` | loop |
| `$0C73E` | `LAB_06EA` | `PresentBombBonusHitDrainFrame` | join |
| `$0C766` | `LAB_06EB` | `NextBombBonusPlayer` | loop |
| `$0C77E` | `LAB_06EC` | `FinishBombBonusRound` | internal stage |
| `$0C848` | `LAB_06EF` | `UpdateActiveBombBonusFighter` | internal stage |
| `$0C852` | `LAB_06F0` | `DrawBombBonusFrameObjects` | join |
| `$0C8AA` | `LAB_06F2` | `CheckBombKickPoseHold` | gate |
| `$0C8E4` | `LAB_06F3` | `LocateMirroredBombKickStrip` | internal stage |
| `$0C8EE` | `LAB_06F4` | `DrawSelectedBombKickStrip` | join |
| `$0C90C` | `LAB_06F5` | `ReturnFromBombKickStrip` | return |

### Bomb service, fuses, explosions and fragments (21)

| Address | R14 automatic label | R15 name | Local role |
| --- | --- | --- | --- |
| `$0C990` | `LAB_06FB` | `ReturnFromBombObjectService` | return |
| `$0CAB0` | `LAB_0706` | `ConvertBombSpawnColumnToPosition` | join |
| `$0CB18` | `LAB_070A` | `FinishBombSpawnInitialization` | join |
| `$0CB1A` | `LAB_070B` | `ReturnFromBombSpawn` | return |
| `$0CB5E` | `LAB_070F` | `ReturnFromInitialBombFuseWait` | return |
| `$0CC64` | `LAB_0715` | `ReturnFromEarlyBombFuse` | return |
| `$0CCA2` | `LAB_0719` | `ReturnFromMiddleBombFuseWait` | return |
| `$0CCF0` | `LAB_071D` | `ReturnFromLateBombFuse` | return |
| `$0CD18` | `LAB_0720` | `CheckSecondBombExplosion` | join |
| `$0CD34` | `LAB_0721` | `ReturnFromActiveBombExplosions` | return |
| `$0CD8C` | `LAB_0723` | `AdvanceBombExplosionPoseCursor` | join |
| `$0CDA4` | `LAB_0724` | `RetireBombCentralExplosion` | internal stage |
| `$0CDBC` | `LAB_0725` | `DrawBombExplosionThroughFighter2` | internal stage |
| `$0CDC2` | `LAB_0726` | `RestoreExplosionBorrowedFighterState` | join |
| `$0CE34` | `LAB_0729` | `ReturnFromBombFragmentStep` | return |
| `$0CF1A` | `LAB_072F` | `ReturnFromBombFragmentContact` | return |
| `$0D006` | `LAB_0737` | `InitializeBombFragmentLoopCounters` | join |
| `$0D0B6` | `LAB_073C` | `ReturnFromBombFragmentCreation` | return |
| `$0D128` | `LAB_073E` | `LoadClampedBombFuseDrawPointer` | join |
| `$0D268` | `LAB_0745` | `LoadClampedBombFuseRestorePointer` | join |
| `$0D282` | `LAB_0747` | `ReturnFromBombRestoreAndKick` | return |

### Shared sprite, restoration and collision stages (13)

| Address | R14 automatic label | R15 name | Local role |
| --- | --- | --- | --- |
| `$1BB88` | `LAB_0975` | `CheckSpriteDrawRightEdge` | gate |
| `$1BC02` | `LAB_097B` | `DrawSpriteWithoutRestoreRecord` | internal stage |
| `$1BC6E` | `LAB_0980` | `ComposeSpritePlaneColors` | join |
| `$1BD38` | `LAB_0985` | `CheckSpriteRestoreRightEdge` | gate |
| `$1BE44` | `LAB_098D` | `CheckCollisionMaskRightEdge` | gate |
| `$1BF1E` | `LAB_0995` | `FinalizeSilhouetteClearRows` | join |
| `$1BF68` | `LAB_0996` | `CheckSilhouetteClearRightEdge` | gate |
| `$1BF7E` | `LAB_0997` | `PrepareSilhouetteClearMask` | join |
| `$1BFD6` | `LAB_099B` | `FinalizeBackgroundMaskOrRows` | join |
| `$1C020` | `LAB_099C` | `CheckBackgroundMaskOrRightEdge` | gate |
| `$1C036` | `LAB_099D` | `PrepareBackgroundMaskOrClip` | join |
| `$1C0A4` | `LAB_09A1` | `FinalizeSpriteContactRows` | join |
| `$1C0EE` | `LAB_09A2` | `CheckSpriteContactRightEdge` | gate |

### Residual patcher (2)

| Address | R14 automatic label | R15 name | Local role |
| --- | --- | --- | --- |
| `$1C19C` | `LAB_09A8` | `ResidualAdjustPoseWords` | loop |
| `$1C1BE` | `LAB_09A9` | `ResidualEraseRestartPrefix` | loop |

### Startup disk scan and residual delay (7)

| Address | R14 automatic label | R15 name | Local role |
| --- | --- | --- | --- |
| `$24770` | `LAB_09C3` | `ClearStartupDiskReadBuffer` | loop |
| `$247C6` | `LAB_09C4` | `PollStartupDiskDmaCompletion` | loop |
| `$247FA` | `LAB_09C5` | `BeginStartupSignatureAlignment` | loop |
| `$24804` | `LAB_09C6` | `ScanStartupSignatureWords` | loop |
| `$2481E` | `LAB_09C7` | `RecordStartupDiskSignatureFailure` | join |
| `$2482E` | `LAB_09C8` | `CheckStartupSignaturePrecedingWord` | gate |
| `$248C2` | `LAB_09CD` | `ResidualStartupDriveDelayLoop` | loop |

