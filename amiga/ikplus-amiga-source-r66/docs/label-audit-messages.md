# R15 label audit: messages, fighter feedback and shared drawing stages

This audit accounts for all **70 R14 automatic instruction labels** in
`$7900 <= address < $B700`. Each now has a descriptive name grounded in
the existing decoded control flow. The labels identify internal stages,
loop bodies, joins and returns. This pass adds **no executable range** and
does not claim seventy newly discovered subroutines.

The [annotation fragment](../disassembly/annotations/label-audit-messages.cnf)
maintains the names and comments. The [machine-readable audit](label-audit-messages.json)
records every old label, address, decision, explanation, exact instruction
anchor and incoming direct transfer. The instructions remain in the
[single assembly listing](../source/ikplus.asm). All addresses are Amiga
runtime addresses; subtract `$600` for a reference-image byte offset.

## Message update: cached IDs and placement state

`UpdateSceneMessage` first separates negative requested IDs. A changed
negative ID restores the old area; an unchanged one clears visibility and
returns. For nonnegative IDs, **cached-ID equality branches directly to
drawing at `$7EC4`**. The comparison with 40 occurs only after an ID change
has been stored. The new name `CheckSceneMessageIdChange` makes that order
visible. It is not a claim that arbitrary cached IDs are safe: the panel,
interpreter and speaker have their own accesses and conditions.

For an accepted changed ID, the selected language width byte is increased
by two. If a message is already visible, only text-left placement is
recomputed. Otherwise the code chooses a new speaker location and loads
the decoration allocation budget with 40. Both positioning paths then
restore the old area and join the common panel/text/speaker drawing path.
The names preserve that difference between changing text around an
existing speaker and choosing a new speaker location.

## Speaker placement: occupancy, ties and narrow runs

Mode 6 supplies speaker column 34 and joins the fall-through text placement
at `$8146`. Other modes clear exactly forty map bytes at `$904`, then seed
only decoration phases 5 through 0 with `slot & 3`. The later decoration
service visits all eight slots; the two loops have different extents.

The three fighters supply provisional starts `(X >> 2)-4`, clamped to zero
when that byte result is negative, and spans `(pose_edge >> 2)+1`. Facing
zero stores `end=start+span`. For nonzero facing, the provisional start plus
10 becomes the end, and subtracting the span gives the final start. The
arrays hold three starts at `$876`, three exclusive ends at `$879`, and
three pose-derived spans at `$87C`. Subsequent edge corrections address
**slot 2 specifically**: an end at least 29 becomes 39, and a start below 9
becomes 0, using signed byte comparisons. The store of 10 to `$87E` occurs
after the ends have been computed.

Occupancy marking writes `slot+1`, so ordinary marked values are 1, 2 and 3.
The marker checks its byte column with signed `CMP.B/BGE` against 40 and
compares progress with a signed end byte. Those instructions are not a
complete arbitrary-input `0..39` clipping contract. The new labels and
comments retain the exact arithmetic without inferring a safe raster
position from every possible raw state.

The scan records the longest free run in start byte `$87F` and length byte
`$880`. It stores a replacement only when the new run is **strictly longer**;
equal runs retain the earlier result. At position 40 it compares a trailing
run without reading a map cell 40. Runs shorter than six enter a separate
left-neighbor, right-neighbor and right-limit correction loop. That loop
uses byte state and signed comparisons. Its names describe individual
steps; this audit does not prove termination for every arbitrary state.

Final placement adds `(length-6)>>1` to the saved start when the length is
nonzero. The narrow-run path clears the length, so it uses the adjusted
start directly. The following text routine chooses left, middle or right
placement with signed column thresholds 10 and 27. Middle placement uses
`speaker+3-(width>>1)` in byte arithmetic. The existing
[message guide](text-highscores.md) describes the surrounding UI, and the
[text-painter contracts](text-painter-contracts.md) describe actual pixel
writes separately from these placement choices.

## Decorations, feedback and fighter control

`VisitMessageDecorationSlot` makes the descending eight-slot walk explicit.
An existing nonzero phase decrements before drawing. A newly allocated
slot loads phase 3 and jumps past that decrement. An empty slot without
remaining budget joins the same slot-advance path without drawing.

Reaction-effect labels distinguish the phase load, accepted pose-row join
and facing-row selection. Poses `$27`, `$2B` and `$2F` give word offsets
0, 2 and 4; nonzero facing adds 6. The two artwork columns use the selected
position row. The return labels retain the zero-timer and unsupported-pose
gates. The additional overlay still has a numeric/structural identity;
its return label does not assign an unverified visual meaning.

The fighter-animation labels identify the joins after recovery handling
and pose holding, the transfer to selecting the next move, and the
backward-walk exit displacement. That displacement is +3 for nonzero
facing or byte `$FD` (-3) for facing zero. The hold join retains counters
already at least 120; it does not reduce arbitrary larger values to 120.
The playfield-clamp return follows a zero-extended X test against 208,
replacing values at least 208 with 16. These names refine the existing
[fighter-control contracts](fighter-control-contracts.md).

The two conditional mask-display returns and inner four-plane copy loop
retain the `Residual` distinction. No external caller into that island
has been established. Naming its return and loop does not establish
ordinary-gameplay use; see [residual code](residual-code.md).

## High-score ordering and shared row loops

`DrawHighScoreRowsBeforeFighterTwo` names the branch selected by a nonzero
`HighScoreFighter2OverRows` byte. It draws the rows, fighter 2, shadows and
then publishes. The other branch draws fighter 2 and shadows before the
rows. This is an ordering fact, with the overlap depending on the supplied
graphics and positions.

The border walker now has explicit top/right/bottom/left loop names.
They visit 4, 2, 4 and 2 pieces respectively. The same walker is used for
restoration and drawing through its selected callback. The pattern is
masked to 0..7 on every enabled visit; it decrements only when the separate
phase wraps to zero.

`PrepareSharedSmallGlyphPainter` names the join of the two buffer-policy
entries. Both preserve registers before arriving there, while the
current-buffer entry gives both destination pointers the same address.
`DrawNextSmallGlyphRow` identifies the five-row composition loop. Its
optional horizontal edge term is gated by runtime word `$62E`.

The lower-scene restore names its 83-row loop, copying four 40-byte planes
for rows 117..199. The restoration-record reader separately names the
secondary-mask gate and row-advance join. Its enable words are sampled
before scanning records; screen/background row increments are 160 bytes,
while an enabled collision-mask pointer advances 40 bytes on its own path.
The [painter contracts](fighter-painter-contracts.md) retain the inclusive
record-row count and unclipped-address qualifications.

## Complete decision inventory

Every entry below is an internal instruction location. All 70 receive names;
there are no retained automatic labels within this assigned slice. Data
labels, including the placement workspace, are audited separately.

| Address | R14 label | R15 name | Category | Established role |
| --- | --- | --- | --- | --- |
| `$007942` | `LAB_04C4` | `UseContactShapeZeroForPairGeometry` | internal stage | Replace target contact shape $13 with shape zero when the pair-geometry byte is zero or seven. |
| `$007E4E` | `LAB_04F6` | `RestoreSuppressedSceneMessageArea` | internal stage | Restore the previous message area before hiding a changed negative ID or a changed nonnegative ID at least 40. |
| `$007E54` | `LAB_04F7` | `ClearSceneMessageVisibleFlag` | join | Clear the message-visible byte and jump to the common update return. |
| `$007E5E` | `LAB_04F8` | `CheckSceneMessageIdChange` | gate | Compare a nonnegative requested ID with the cached ID; equality goes directly to drawing before the changed-ID range check. |
| `$007E8C` | `LAB_04F9` | `LoadSelectedSceneMessageWidth` | join | Read the selected language's width byte, add two as a byte and store the panel width. |
| `$007EAA` | `LAB_04FA` | `PlaceNewSceneMessageSpeaker` | internal stage | Choose the speaker column when the old message is not visible, then set the decoration allocation budget to 40. |
| `$007EB6` | `LAB_04FB` | `RestoreSceneAreaForChangedMessage` | join | Join the two positioning paths, restore the previous area and mark the new message visible before drawing. |
| `$007EC4` | `LAB_04FC` | `DrawCurrentSceneMessageAndSpeaker` | join | Set panel color 4, draw the panel and interpreted text, then draw the speaker; the unchanged-ID path joins here. |
| `$007EE2` | `LAB_04FD` | `ReturnFromSceneMessageUpdate` | return | Return after either suppression or the complete panel, text and speaker path. |
| `$007F62` | `LAB_0501` | `BeginSceneMessageOccupancyMap` | internal stage | For modes other than 6, prepare a descending clear of the 40-byte occupancy map. |
| `$007F6C` | `LAB_0502` | `ClearSceneMessageOccupancyCell` | loop | Clear one map byte and repeat through indices 39 down to 0 using DBF. |
| `$007F7A` | `LAB_0503` | `SeedMessageDecorationPhaseSlot` | loop | Store slot & 3 as the initial phase for decoration slots 5 down to 0; slots 6 and 7 are outside this loop. |
| `$007F92` | `LAB_0504` | `MeasureNextMessageFighterSpan` | loop | Measure each fighter's coarse start, pose-derived span and facing-dependent end, visiting slots 2 down to 0. |
| `$007FA6` | `LAB_0505` | `StoreInitialMessageFighterStart` | join | Store max(0,(X>>2)-4) in the slot's provisional start byte, then derive its span from the pose-edge byte. |
| `$008002` | `LAB_0506` | `SetNormalMessageFighterSpanEnd` | internal stage | For facing zero, add the slot's stored span to its start and store the resulting exclusive end byte. |
| `$00801A` | `LAB_0507` | `AdvanceMessageFighterSpanSlot` | join | Join normal and mirrored span construction and advance the descending three-fighter loop. |
| `$00803A` | `LAB_0508` | `CheckMessageSlotTwoLeftEdge` | gate | Test slot 2's start against 9 and replace it with zero when the signed byte is smaller. |
| `$00804A` | `LAB_0509` | `BeginMessageOccupancyMarking` | internal stage | Start occupancy marking with fighter slot zero after the slot 2 edge adjustments. |
| `$00804E` | `LAB_050A` | `LoadMessageOccupiedRunStart` | loop | Load the current fighter's start byte into D1 before marking its occupied run. |
| `$008056` | `LAB_050B` | `MarkMessageOccupiedColumn` | loop | Form slot+1 and write it at the current map index only when D1.B is signed-less-than 40. |
| `$00806A` | `LAB_050C` | `AdvanceMessageOccupiedColumn` | join | Advance the byte column and repeat while it is signed-less-than the slot's exclusive end. |
| `$00808E` | `LAB_050D` | `ScanMessageOccupancyColumn` | loop | Read the next occupancy byte; zero extends the current free run, while a nonzero cell compares that run with the best so far. |
| `$00809A` | `LAB_050E` | `CompareMessageFreeRunLength` | join | Compare the current free-run length with the saved length; replace the saved length and start only for a strictly longer run. |
| `$0080B6` | `LAB_050F` | `ResetMessageFreeRunCounter` | join | Clear the current run length after comparing it, whether or not it replaced the best run. |
| `$0080BE` | `LAB_0510` | `CountMessageFreeColumn` | internal stage | Increment the byte count for the current zero-valued map run. |
| `$0080C0` | `LAB_0511` | `AdvanceMessageFreeRunScan` | join | Advance the map position; at 40, flush the trailing run through the comparison path without reading map cell 40. |
| `$0080D6` | `LAB_0512` | `CheckNarrowMessageGapLeftNeighbor` | loop | For a gap shorter than 6, inspect its preceding map byte; a signed value at least 3 shifts the saved start right and repeats. |
| `$0080FA` | `LAB_0513` | `CheckNarrowMessageGapRightNeighbor` | internal stage | Read the map byte after the saved narrow run and move its start left when that signed byte is at least 3. |
| `$008118` | `LAB_0514` | `CheckNarrowMessageGapRightLimit` | join | Compare the saved start with 34; a signed start at least 34 is decremented before retrying the narrow-gap checks. |
| `$00812E` | `LAB_0515` | `ClearNarrowMessageGapLength` | internal stage | Clear the saved gap length after narrow-gap adjustment so final placement uses its start directly. |
| `$008132` | `LAB_0516` | `CenterSpeakerWithinMessageGap` | join | For a nonzero saved gap length, compute (length-6)>>1 as byte arithmetic; zero length skips this offset. |
| `$00813E` | `LAB_0517` | `StoreMessageSpeakerFromGapStart` | join | Add the computed centering offset to the saved gap start and store the speaker column. |
| `$008146` | `LAB_0518` | `ContinueWithSceneTextPlacement` | join | Join fixed mode 6 and computed speaker placement, then fall through to ChooseSceneMessageLeftColumn. |
| `$00815E` | `LAB_051A` | `CheckSceneMessageRightEdgePlacement` | gate | After excluding signed speaker columns below 10, compare with 27 to choose right-edge placement or centered text. |
| `$008176` | `LAB_051B` | `CenterSceneTextAroundSpeaker` | internal stage | For the middle placement branch, use speaker+3-(width>>1), retaining byte arithmetic and the shared scratch byte. |
| `$00818E` | `LAB_051C` | `ReturnFromSceneTextPlacement` | return | Return after left, right or middle text placement. |
| `$0081E8` | `LAB_051F` | `DrawMessageSpeakerWithNormalFacing` | join | Join base-pose and animated-pose selection, force facing zero, draw at the speaker column and restore fighter 0's saved fields. |
| `$00827A` | `LAB_0523` | `VisitMessageDecorationSlot` | loop | Visit decoration slots 7 down to 0, branching between existing phase, new allocation and skipped empty slot. |
| `$0082B6` | `LAB_0524` | `DecrementMessageDecorationPhase` | internal stage | Decrement an existing nonzero decoration phase before the common drawing path. |
| `$0082BA` | `LAB_0525` | `DrawMessageDecorationPhase` | join | Draw either the newly allocated phase 3 or the decremented existing phase using the saved X/Y offsets. |
| `$0082F2` | `LAB_0526` | `AdvanceMessageDecorationSlot` | join | Join drawing and no-budget skip paths, decrement the slot byte and continue while its signed value is nonnegative. |
| `$008BB8` | `LAB_0564` | `FinishSceneMessageLineToken` | join | Consume the line token after either advancing/storing the line or ignoring it because the signed current line is at least 3. |
| `$0091FC` | `LAB_0585` | `LoadHitReactionEffectPhase` | join | Load the phase after its preceding signed increment/reset test, then begin choosing the reaction-pose row. |
| `$009226` | `LAB_0586` | `SelectHitReactionEffectFacingRow` | join | Join the accepted reaction poses $27/$2B/$2F and add six to the word-table offset for nonzero facing. |
| `$009234` | `LAB_0587` | `LoadHitReactionEffectPosition` | join | Use the selected pose/facing row to compute X/Y and the two artwork-column pointers. |
| `$00928E` | `LAB_0588` | `ReturnFromHitReactionEffect` | return | Return after drawing the two reaction columns or rejecting a zero timer or unsupported pose. |
| `$0092FC` | `LAB_058A` | `ReturnFromFloatingHitAward` | return | Return after drawing the two award columns or rejecting a zero award timer. |
| `$009364` | `LAB_058C` | `ReturnFromAdditionalHitEffect` | return | Return after drawing the extra overlay, or when its flag is clear or the pose is outside $28..$2A. |
| `$009724` | `LAB_05B1` | `ClearNextFortyByteRow` | loop | Store ten zero longwords and repeat using D7.W as the inclusive DBF row count. |
| `$009762` | `LAB_05B3` | `ReturnFromResidualFighterMaskDisplay` | return | Return after the conditional residual fighter-mask display or immediately when capture is disabled. |
| `$009788` | `LAB_05B5` | `ReturnFromResidualSecondMaskDisplay` | return | Return after the conditional residual second-mask display or immediately when capture is disabled. |
| `$00978E` | `LAB_05B7` | `ResidualCopyMaskWordToFourPlanes` | loop | Copy one mask word to each of the four display planes; twenty words complete each row. |
| `$0099AC` | `LAB_05C7` | `FinishFighterRecoveryVisit` | join | Join recovery waiting and recovery-move initialization, then jump to FighterAnimationReturn without advancing the ordinary animation path. |
| `$009B78` | `LAB_05D3` | `FinishFighterPoseHoldVisit` | join | Join unchanged and incremented hold counters, then jump to the shared animation return. |
| `$009BBE` | `LAB_05D5` | `SelectNextMoveAtFighterTransition` | internal stage | Jump to StartNextFighterMove for active move 3 or a qualifying nonzero new request after transition/hold gates. |
| `$009BD8` | `LAB_05D7` | `ApplyBackwardWalkExitDisplacement` | join | Add the facing-selected byte displacement +3 or $FD (-3) to X, then select the next move. |
| `$009D9A` | `LAB_05E4` | `StoreMirroredFighterLeftClamp` | join | Store the mirrored left-edge anchor after its negative-result-to-zero correction. |
| `$009E08` | `LAB_05EA` | `ReturnFromFighterPlayfieldClamp` | return | Return after the X-wrap check, with values at least 208 replaced by 16 and smaller zero-extended byte values retained. |
| `$00A4B2` | `LAB_0607` | `DrawHighScoreRowsBeforeFighterTwo` | internal stage | When the over-rows flag is nonzero, draw the high-score rows before fighter 2, then filter shadows and publish the frame. |
| `$00A516` | `LAB_0609` | `WrapHighScoreBorderPattern` | join | Mask the border pattern to 0..7 after optional phase-wrap decrement, then select the drawing callback for the second border pass. |
| `$00A52E` | `LAB_060A` | `ReturnFromHighScoreBorderAnimation` | return | Return after restore/advance/redraw, or immediately when the border-enable word is zero. |
| `$00A540` | `LAB_060C` | `VisitHighScoreBorderTopPiece` | loop | Visit four top-edge pieces, increasing X by 64 after each callback. |
| `$00A560` | `LAB_060D` | `VisitHighScoreBorderRightPiece` | loop | Visit two right-edge pieces, increasing Y by 32 after each callback. |
| `$00A57E` | `LAB_060E` | `VisitHighScoreBorderBottomPiece` | loop | Visit four bottom-edge pieces, decreasing X by 64 after each callback. |
| `$00A5A0` | `LAB_060F` | `VisitHighScoreBorderLeftPiece` | loop | Visit two left-edge pieces, decreasing Y by 32 after each callback. |
| `$00A5F4` | `LAB_0614` | `PrepareSharedSmallGlyphPainter` | join | Join both-buffer and current-buffer entries, normalize the cell/glyph indices and prepare the common five-row painter. |
| `$00A654` | `LAB_0615` | `DrawNextSmallGlyphRow` | loop | Compose one glyph row into four planes and both destination pointers, advance one source row and repeat for five rows. |
| `$00AE0E` | `LAB_064E` | `RestoreNextLowerSceneScanline` | loop | Copy all four 40-byte planes of one scanline; count $52 in DBF gives 83 rows starting at scanline 117. |
| `$00AEDC` | `LAB_0653` | `CheckRecordedSecondaryMaskClear` | join | After the optional fighter-mask clear, test the previously sampled secondary-mask-enable word and clear its current strip only when nonzero. |
| `$00AEE8` | `LAB_0654` | `AdvanceRecordedBackgroundRow` | join | Join secondary-mask-clear and skip paths, advance screen/background by 160 and repeat the inclusive recorded row count. |

## Evidence and limits

Each evidence instruction is pinned to the R14 listing and the known
362,496-byte reference image, SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.
Every listed incoming branch, absolute jump and `DBF` target is decoded
from its bytes and checked against the audited address. Established names
and decoded ranges are retained. No new emulation, timing capture or live
gameplay observation is claimed by this naming audit.

The evidence anchors establish the stated local roles. They do not prove
that every raw state is reachable, that arbitrary occupancy bytes terminate
the adjustment loop, or that a residual display is used by ordinary play.
The complete R15 inventory and whole-image assembly checks provide the
cross-topic accounting and byte-preservation gates.
