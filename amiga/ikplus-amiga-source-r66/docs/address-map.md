# Annotated runtime address map

> **R66 navigation:** use the [subsystem map](subsystem-map.md) for logical
> program areas, the [landmark index](landmark-index.tsv) for exact source
> lines, and the [data-layout index](data-layout-index.md) for checked physical
> ranges. This page remains the broad address-ordered view.

All addresses are **Amiga runtime addresses** in hexadecimal. Since the
unpacked image loads at `$0600`, its file offset is `address - $0600`. Thus
instruction `$0F92` begins at file offset `$0992`.

This map distinguishes code entry points, state/table locations, and packed
graphics. For authoritative commentary source see
`disassembly/ikplus.cnf` and `disassembly/annotations/*.cnf`; for opcode
sequences see `source/ikplus.asm`. The normal fight is explained in
[fighting-engine.md](fighting-engine.md), with extracted animation data in
[fighter-animation-tables.json](fighter-animation-tables.json).

R62 replaces the final 42 automatic names in the maintained source. Seven
in-image locations now use stable storage names, including six explicitly
unresolved names. Thirty-five external symbols now identify exact physical
buffers, screen-coordinate aliases, allocation boundaries or a signed address
expression. Their addresses and operand widths are unchanged. The maintained
source now has 2,685 runtime-address names.

R18 adds [particle field/count operands](particle-fields.md),
[planar geometry operands](planar-operands.md) and
[audio command/address operands](effect-operands.md). The
[constant index](assembly-constants.md) keeps 39 source constants and ten
selected external include names separate from the 2,643 runtime addresses.
No new code range or runtime-address label is claimed.

R17 makes [music field operands](music-fields.md), [water data rows](water-layout.md)
and [font records](font-layout.md) explicit and adds [display/startup contracts](machine-ownership.md).
Its 25 music equates are relative offsets and a stride, recorded separately
from the 2,643 maintained runtime addresses. No new code range is claimed.

R16's [boundary inventory](code-boundaries.md) accounts for the decoded CPU
spans and their intervening data without claiming a new routine. The
[low-state](unresolved-low-state.md) and [scenery-state](unresolved-scenery-state.md)
audits refine the seven unresolved fields. The [music layout](music-layout.md)
adds 19 data labels and formats 5,118 bytes while preserving initial-list
references and distinguishing unlisted physical records from established use.

R15's [automatic-label audit](label-audit.md) covers all 325 remaining R14
automatic definitions. It adds 261 internal instruction names and 54 data
names, replaces three artificial address anchors and retains seven unresolved
data fields. The audit distinguishes symbolic data references from actual
control transfers and preserves every existing decoded instruction boundary.

R14 adds [title miniature contracts](title-replica-contracts.md),
[palette/help state](title-palette-contracts.md),
[title panel painters](title-panel-contracts.md), and
[floor shadows](floor-shadow-contracts.md). These refine internal stages
and data boundaries without adding executable ranges.

R9 adds [fighter input/animation contracts](fighter-control-contracts.md),
[fighter-painter contracts](fighter-painter-contracts.md),
[music runtime contracts](music-runtime-contracts.md), and
[VBlank/frame timing](frame-timing.md).
R8 added [ball-bonus contracts](ball-bonus-contracts.md),
[high-score contracts](highscore-contracts.md),
[CPU sprite/restoration contracts](sprite-contracts.md), and
the [shared random service](random-service.md).
R7 added [text scripts](text-scripts.md), [Copper programs](display-copper.md),
[effect sample data](effect-samples.md), [exception/return transfers](exception-transfers.md)
and corrected [collision contracts](collision-contracts.md).
R6 added [keyboard commands](keyboard-commands.md),
[special-pose selectors](special-poses.md),
[AI table contracts](ai-table-contracts.md),
[music data](music-data.md) and
[residual hexadecimal printing](residual-print.md).
R5 added [round results and pause](round-results.md),
[computed dispatch tables](dispatch-tables.md),
[the fighter pose atlas](fighter-pose-atlas.md) and
[residual code](residual-code.md). R4's areas are documented in [bomb-bonus.md](bomb-bonus.md),
[title-presentation.md](title-presentation.md),
[scenery-control.md](scenery-control.md) and
[shared-runtime.md](shared-runtime.md). The retained R3 analysis is in
[fighter-ai.md](fighter-ai.md),
[audio-interrupts.md](audio-interrupts.md),
[text-highscores.md](text-highscores.md), and
[program-services.md](program-services.md). The exhaustive maintained-name
list is [symbol-index.tsv](symbol-index.tsv); the
[subroutine index](subroutine-index.md) lists direct calls and their targets.
The [control-flow index](control-flow-index.md) covers computed transfers and
the direct JMP inventory without inferring routine boundaries.

## Program, interrupts and bonus stage

| Address | Type | Meaning |
| --- | --- | --- |
| `$0600` | code | NOP followed by jump to startup |
| `$0608` | RAM | Master VBlank low-byte counter |
| `$0612` | RAM | `TimingAdjustment`: shared pacing/badge/music byte, loaded and explicitly cleared to zero |
| `$07E0` | RAM | `ActiveVBlankCounter`: increments on the active service path; no decoded reader established |
| `$0F8E` | code | `GameVBlankInterrupt`: shared handler; saves registers, acknowledges `INTREQ` bit 5, services the game, returns with `RTE` |
| `$1BCA/$1BF8` | code | One-time artwork conversion and word-interleaved to scanline-planar converter |
| `$1CD6` | code | Copy the converted background into both framebuffers |
| `$773C` | code | Wait for changes in the VBlank low-byte counter |
| `$7856/$7858/$785A` | RAM | Three mutable random-generator state words |
| `$785C` | code | Wrapper for retail random-byte sequence |
| `$786A` | code | Random-word generator; reads signed-indexed live memory and updates separate seed words |
| `$B706` | code | Shield bonus round entry and setup |
| `$B93E` | code | Frame-service routine for bonus stage |
| `$BA02` | code | Clear ten selected fields for slots `D1..0`; leaves Y fraction and other fields untouched |
| `$BA8E` | code | Ball dispatcher; four projectile slots, also examines index four |
| `$BC64` | code | Rotation/flash animation phase |
| `$BCDC` | code | Signed 8.8 velocity integration and floor bounce |
| `$BEB2` | code | Negate vertical velocity |
| `$BEDA` | code | Negate horizontal velocity |
| `$BF02` | code | Halve vertical velocity |
| `$BF20` | code | Halve horizontal velocity |
| `$BF3E` | code | Spawn scheduler and velocity/gravity ramp |
| `$C124` | data | Eight initial ball heights |
| `$C134` | data | Speed-threshold table |
| `$C164` | code | `DrawAllBallShadows`: four-ball shadow loop |
| `$C188/$C1E4` | code | Previous-shadow restoration and shared floor-mark painting |
| `$C2C6` | code | `DrawAllBallSprites`: four-ball bitmap loop |
| `$C32C` | code | Shield/fighter collision dispatch |
| `$C3EC` | code | Shield controller and seven-pose selection |
| `$C4BE` | data | Sixteen-entry input-code remapping |
| `$C4CE` | data | Seven-by-nine shield transition table |
| `$C50D..$C536` | data | Graphic/facing/position/pose lookup tables |
| `$C538/$C552/$C56C` | code, external entry unproved | Fixed-width 32-, 16- and 8-bit hexadecimal HUD printing |
| `$C5AC` | code | `EnterBombBonusRound`: mode-7 foreground entry |
| `$C82E` | code | Foreground bomb-bonus input/drawing/frame service |
| `$C88A` | code | Draw one-row kick-contact strip |
| `$C90E` | data | Eight absolute bomb-object state-handler pointers |
| `$C930` | code | Ten-slot VBlank bomb/fragment dispatcher |
| `$C99E` | code | Bomb allocation, timing and spawn-count service |
| `$CB60` | data | Thirty-nine fuse pointers; renderer selects only indices 0..35 |
| `$CB1C/$CBFC/$CC66/$CCA4` | code | Initial wait, early fuse, middle wait and late fuse handlers |
| `$CCFC/$CD36` | code | Central-blast drawing using fighter 2's painter |
| `$CDDA/$CE46/$CF1C` | code | Fragment update, contact/restore and drawing |
| `$CFCC` | code | Create four fragments in a parent's reserved slot group |
| `$D0B8/$D15A` | code | Draw the bomb body/fuse and restore/test kicking |
| `$06BB..$073D` | RAM | Base addresses of shared ten-byte bonus-object arrays |
| `$0747..$076F` | RAM | Base addresses of five ten-byte bomb state/fuse/fragment arrays |
| `$077A/$07A2` | RAM | Ten-longword arrays for previous framebuffer bases and shadow pointers |
| `$96CC`, `$96D0` | RAM | Active fighter and shield/kick collision-mask pointers |
| `$96E0/$9722` | code | Clear four physical 8,000-byte masks through a 40-byte-row helper |

## Title presentation and message details

| Address | Source label or data | Meaning |
| --- | --- | --- |
| `$24AC` | `RunTitlePresentation` | Foreground title sequence and miniature-fighter preview |
| `$26EE/$272E` | History pointer arrays | Two 16-frame histories of resized fighter masks |
| `$280A` | `DrawTitleFighterReplicas` | Draw 22 delayed/mirrored replicas |
| `$28C8/$290C` | Half/quarter captures | Sample original `(2x+1,2y)` / `(4x+3,4y)` and create reflections |
| `$294A/$299C` | Mask-word compression/reversal | Exact selected bits and full sixteen-bit reversal |
| `$29E0` | `BlitTitleFighterReplica` | Five longs per row only for height 40; otherwise five words |
| `$2A1A/$2A3A/$2A5A` | Black, particle-base and current palettes | Three sixteen-word tables |
| `$2A7A` | Title-state reset | Clear selected script fields and copy black palette, retaining pacing/help state |
| `$2A98` | `StepTitlePresentation` | VBlank stage dispatcher |
| `$2B02` | `TitleStageHandlers` | 33 pointers; normal advancing sequence dispatches indices 0..31 |
| `$2D3C` | `TitleWipeCopperList` | Copper instructions for title raster bands |
| `$2F1E/$308E` | Particle initialization/update | 300 twelve-byte Q6 records at `$312C` |
| `$4E20..$5974` | Title stage handlers and inline data | Palette, reveal, hold, tile, split and help-color processing |
| `$5206/$53CA` | Tile reveal and strip dispatch | 60-tile card and scheduled moves |
| `$5720` | `FadeTitlePaletteTowardTarget` | Signed pacing, component steps and later no-change completion |
| `$578C..$58E0` | Help lead-in and word stream | 16 lead-in bytes, then 162 words; 154 consumed in the ordinary path |
| `$58E0` | `TitleStageAnimateHelpColors` | Full-word window copies, rotations and cursor-limit completion |
| `$5974..$5B30` | Title panel helpers | Fixed-$70000 logo, masked/full credits and help graphics |
| `$AF44/$AF52` | Shadow clear entries | Clear 320 bytes in plane-zero rows 192–199 |
| `$AF7E` | `DrawFighterFloorShadow` | Pose/facing-selected eight-row OR painter with implicit anchor/shift |
| `$B00A/$B3FC` | Shadow-filter halves | Separate pointer reads; 39 chains per half in rows 193–199 |
| `$248CA` | `TitleGraphicsSheet` | Stored art converted in place during startup |
| `$7EE4/$7F18` | Message pointer restore/draw | Seven-row tapered pointer at Y 138 |
| `$825A` | `AnimateMessageSpeakerDecorations` | Eight stationary dot/cross graphic slots |
| `$08A1/$08A9/$08B1` | Decoration arrays | Phases and X/Y offsets |
| `$08EA` | `MessageDecorationSpawnBudget` | Remaining allocations, not a frame countdown |
| `$8DC8` | `RestoreCurrentSceneMessageBand` | Wrapper for the 21-row current-buffer restore |

## Normal fighting: control, input and animation

| Address | Source label | Meaning |
| --- | --- | --- |
| `$0B38` | `DispatchGameMode` | Select fighting, results, bonus, pause or title processing |
| `$13F6` | `DispatchFighterPoseSounds` | Trigger fight sounds from changed poses and frame flags |
| `$1A48` | `PollKeyboardAndJoysticks` | Decode keyboard serial input and sample both joystick ports |
| `$1B5E` | `ReadJoystickPorts` | Read `JOY0DAT`/`JOY1DAT` and their CIA fire-button bits |
| `$1B8E` | `NormalizeJoystickWord` | Convert joystick direction and fire state into a five-bit table index |
| `$1E4A` | `StepFightRound` | Check the round, update fighters, draw/publish, check contacts and service sounds/pause |
| `$5D12` | `ResolveFightRound` | Rank fighters and convert remaining time to score |
| `$6200` | `FightRoundContinues` | Continue until time expires or a fighter reaches six round points |
| `$623C` | `AdvanceRoundCycle` | Reset round state and select the next fight or bonus interlude |
| `$63B8` | `InitializeFightersForRound` | Initialize the three fighter slots |
| `$6D24` | `TranslatePlayerJoystickCommands` | Translate enabled human players' input into requested moves |
| `$777E` | `UpdateAllFighters` | Translate input, then run control selection and animation for slots 0, 1 and 2 |
| `$97B0` | `SelectRequestedFighterMove` | Start a requested move or an idle variation |
| `$98F8` | `UpdateFighterAnimation` | Handle recovery, holds, transitions, reversal and frame advance |
| `$9CC6` | `ApplyFighterFrameDisplacement` | Apply signed frame movement with facing/reversal handling |
| `$9D48` | `ClampFighterToPlayfield` | Apply pose-dependent horizontal limits |

### Round rules, pause and residual entries added in R5

| Address | Type | Meaning |
| --- | --- | --- |
| `$693/$694` | state | Saved ranked human mask and round-result message ID |
| `$820` | state | Three remembered nonzero move requests |
| `$8EB/$8EC/$8EF` | state | Outcome index, saved pause X positions and facings |
| `$5B30/$5B33` | data | Three pause anchors and thirteen requested move IDs |
| `$5CCA/$5CCD` | data | Three left/right rank-comparison indices |
| `$5CD0` | data | Four groups of seven outcome bytes: message nibble and retention mask |
| `$5CEC/$5D0C` | data | 32 demo-message choices and six difficulty-indexed result holds |
| `$5D4A/$5DB2` | internal code | Stable ranking and tie classification |
| `$5EB4` | internal code | Delayed return rewrite using startup disk status at `$61A` |
| `$605A/$60A8` | internal code | First-ranked time award and rank-retention application |
| `$615A/$61D4` | code | Pause request Z-flag contract and standings comparison flags |
| `$63AE/$63B1/$63B4` | data | Fighter starting X anchors and facing triples |
| `$6BB8` | data | Timer warning palette indices 1 and 7 |
| `$286A..$2890` | residual code | Title-history strip copy; no established external entry |
| `$2E9C..$2EDC` | residual code | Local-state/image-byte mixer; no established external entry |
| `$973E..$97B0` | residual code | Two mask displays and their copy helper; only internal calls found |
| `$1C18E..$1C1C8` | residual code | Word patches, partial self-erasure and restart; entry unestablished |

Range ends in the residual rows are exclusive. These decoded islands are
not presented as proven ordinary gameplay paths.

### Fighter state and animation tables

The pose, position, facing and animation fields are **three-byte arrays**
indexed by slot. Shared selectors and input codes are listed separately.
Positions use coarse units of two displayed pixels; these are not the bonus
balls' 8.8 fixed-point coordinates.

| Address | Type | Meaning |
| --- | --- | --- |
| `$0609` | RAM | `HumanControlledFighters`: human-control flags |
| `$0678` | RAM | `GameMode`: one-byte main-mode selector |
| `$067A/$067B/$0686` | RAM | Current, acting and other fighter slot indices |
| `$067D/$0680/$0683` | RAM | Pose IDs, coarse X anchors and normal/mirrored facing flags |
| `$07F3/$07FC` | RAM | Requested and active move IDs |
| `$07F6/$07F9` | RAM | Current and next offsets into the parallel animation streams |
| `$07FF/$0802` | RAM | Held-command latches and held-pose counters |
| `$0805/$0808/$0814` | RAM | Reverse, reversible-phase and recovery flags |
| `$0817/$081A/$081D` | RAM | Threat-phase hint, current frame flags and previous frame flags |
| `$0850/$0851` | RAM | Normalized five-bit input codes for the two player joysticks |
| `$6E6C/$6E8C/$6EAC/$6ECC` | data | Four 32-byte input-to-move maps selected by facing and context |
| `$98A2` | data | 80 pose-edge spans used for horizontal extent calculations |
| `$98F2` | data | Six difficulty-indexed computer recovery thresholds |
| `$9E0A` | data | 42 byte offsets: starts of moves `$00..$28` and exclusive end sentinel 243 |
| `$9E0B` | alias | `FighterMoveEndOffsets`: the same offset table shifted by one byte |
| `$9E34/$9F28/$A01C` | data | Pose, signed X-delta and frame-flag streams; each has 243 used bytes plus one zero padding byte |

## Normal fighting: contacts, reactions and scores

| Address | Source label or data | Meaning |
| --- | --- | --- |
| `$7402` | `ClassifyFighterPairGeometry` | Compute body-reference distance and orientation code for two fighters |
| `$74B0` | `AttackPoseIds` and following tables | Ten attacking poses plus parallel reach, lane-mask, width, score, award-graphic and recovery tables |
| `$751C` | `HitReactionMoveDescriptors` | Ten groups of four bytes; low seven bits select a reaction move, bit 7 enables an extra effect |
| `$7544` | `TargetPoseContactShapes` | 73 pose-to-shape bytes; `$FF` excludes a target pose |
| `$758D` | `TargetShapeContactXOffsets` | 36 rows of six horizontal contact anchors; `$80` marks an absent lane |
| `$7666` | `CheckAllFighterContacts` | Visit six directed attacker/target pairs, with hold/reaction gating |
| `$78C0/$78C6` | Contact pair tables | Attacker and target slots for the contact pass |
| `$78D2` | `ResolveFighterAttackContact` | Test eligible lanes against an inclusive oriented X interval, then set reactions and awards |
| `$7C32` | `DrawHudGlyphBothBuffers` | Draw an eight-row glyph into both screen buffers |
| `$7CCC` | `AddRoundPointsAndDrawPips` | Add round points and redraw six point markers |
| `$7D44` | `AwardScoreAndDrawDigits` | Add a BCD award and redraw the six-digit score |
| `$9290` | `DrawFloatingHitAward` | Draw the temporary award graphic above a fighter |
| `$07D2` | `FighterRoundPoints` | Three ordinary integer point counts, distinct from the BCD score |
| `$07D6` | `FighterTotalScoresBcd` | Three packed-BCD bytes per fighter, nine bytes in total |
| `$07DF` | `FightTimeBcd` | One packed-BCD round-time byte |
| `$080B/$080E` | Hit state arrays | Hit class and hit-this-pass flags |
| `$083C/$0842` | Pending award bytes | BCD score increment in hundreds and integer round-point increment |
| `$0843/$0846` | Round score arrays | High and low packed-BCD score bytes, each indexed by fighter |
| `$08BB/$08BE` | Countdown arrays | Floating-award display and hit recovery/effect timers |
| `$08C4/$08C7/$08CA/$08CD` | Award display arrays | Graphic selector, attacker color slot, X position and Y position |

Ordinary fighter contact uses these pose tables and horizontal intervals.
The bonus game's pixel-mask intersection routine at `$1BDBA` is a separate
collision path. Numeric score awards and floating award graphics also have
separate tables; their values should not be inferred from one another.

## Fighter drawing, mirrored graphics and frame pacing

| Address | Source label or data | Meaning |
| --- | --- | --- |
| `$1CF6` | `BuildMirroredFighterGraphics` | Prepare mirrored pose offsets and graphics, and convert packet destination offsets at startup |
| `$648C/$6492` | `RestoreAndDrawFighters` / `DrawAllFightersInOrder` | Restore old pixels, then draw slot 2 followed by slots 0 and 1 in the selected overlap order |
| `$65A0` | `FightFrameWaitThresholds` | Six VBlank-count thresholds: 1, 3, 4, 5, 6, 7 |
| `$65A6/$65C4` | `WaitAndSwapFightFrame` / `PublishFightFrame` | Pace and exchange buffers; the second entry skips only the speed-dependent counter wait |
| `$663C` | `FightBufferPointerPairs` | Pairs of framebuffer, restoration-list and collision-mask pointers |
| `$775C` | `WaitForRasterRange` | Wait for vertical beam position in inclusive range D0..D1; frame publication requests lines 210..250 |
| `$9366/$9376` | Painter table / `DrawSelectedFighter` | Select the CPU painter for the current fighter and draw applicable hit effects |
| `$93C8/$94C8/$95CE` | `DrawFighterSlot0/1/2` | Composite pose packets with slot-specific bitplane/color mapping |
| `$0615` | `BufferSetOffset` | Byte toggling between 0 and 4 to select the pointer pairs |
| `$0634/$0638` | Framebuffer pointer fields | Display framebuffer and drawing framebuffer, respectively |
| `$063C/$0640` | Restoration pointer fields | Base of the current restoration list and its append cursor |
| `$0829/$082E` | Drawing/pacing state | Foreground slot selector and VBlank frame-wait counter |
| `$96D4/$96DC` | Mask capture state | Fighter-mask write pointer and capture-enable flag |
| `$48220` | `FighterPoseOffsets` | 96 big-endian longword relative offsets, 88 initially nonzero |
| `$4A1A0..$57804` | `FighterPose00Packets` through `FighterPose54Packets` | 85 drawable packet lists, 316 packets and 8,880 strip rows |
| `$57804/$57808/$5780C` | Empty pose packet lists | Slots `$55..$57`; each is a separate four-byte zero-count terminator |
| `$57820` | `MirroredFighterPoseOffsets` | Startup-generated mirrored offset table; its entries also resolve relative to `$48220` |
| `$70000/$78000` | Runtime framebuffer memory | The two display/drawing screens |

The pose tables hold **relative offsets**, not absolute pointers. Both use
`$48220` as their base; startup adds `$F600` to the nonzero offsets for the
mirrored table and generates the corresponding mirrored data. The shipped
bytes at `$57820` must not be read as an already initialized mirror table.
Some generated graphics and the framebuffers lie beyond the loaded image.
The [pose catalog](fighter-pose-catalog.json) distinguishes 85 drawable lists,
three empty lists and eight zero pointers. Its [SVG atlas](fighter-pose-atlas.svg)
uses diagnostic source-index colors, not an asserted live Copper palette.

A drawing packet has a signed destination-offset word, a row-count/flags
word and three source-plane words per row. The painters expand these into
four display planes, preserve background pixels outside the opaque mask,
and append six-byte restoration records. Display planes are 40 bytes apart
within a scanline; the next scanline starts 160 bytes later. A VBlank tick
does not necessarily advance an animation frame: normal fighting also
observes the speed-dependent wait and the raster publication interval.

## Shoreline and occasional scenery

| Address | Type | Meaning |
| --- | --- | --- |
| `$18C7E` | code | Water phase service gated by even master-tick parity |
| `$1894C/$18952` | code | Startup and VBlank entry stubs for scenery |
| `$18958` | code | Partial scenery reset: 126 writes, 236 distinct bytes, no framebuffer cleanup |
| `$18C42` | code | Restore old marks, advance eligible water phases, paint water and dispatch the event |
| `$18CE2` | code | Twenty-one-row sun reflection |
| `$18DC2` | code | Eighteen shoreline wave positions |
| `$18D56/$18D9E` | data | Eighteen longword destination offsets and eighteen word phase offsets |
| `$18E04/$18E84/$18EC4` | data | Foam/sparkle destination position-offset tables |
| `$18F44` | code | Foam/sparkle bitplane updates |
| `$191A0` | code | Slow phase correction |
| `$1922C` | code | Scenery animation/event dispatcher |
| `$19366/$1936A` | data | Four basic event IDs and four initial/default bytes |
| `$1936E` | state/table | Spider frame limits |
| `$19376/$19396` | state/table | Scenery candidate X/Y sites |
| `$193E6/$194EA/$1954E` | code | Flying birds, previous-mark restoration and flock drawing |
| `$1944A` | data | 160 bytes: four banks of four 16×5 one-bit bird frames |
| `$196A2` | code | Spider progression |
| `$1981A/$1983A` | data | Two 16-word spider mask slots feeding seven-row read windows |
| `$1985A/$198AC` | data | 41 destination-row words and 41 source-reveal words, followed by three unused zero words |
| `$1992C` | code | Tiny crawler progression |
| `$199CC` | data | Crawler endpoint table |
| `$199D4/$199E4` | data | Sixteen candidate fish X/Y sites |
| `$19A04` | code | Jumping fish progression |
| `$19B92` | code | Shared strip restoration; inclusive DBF restores incoming D6 low word plus one rows |
| `$19BD8/$19C18` | state | Sixteen landed-leaf draw addresses and a separately retained cursor word |
| `$19C84` | data | Sixteen signed leaf-drift words |
| `$19CA4/$19CC4` | data | Sixteen leaf initial X/Y sites |
| `$19CE4` | code | Falling-leaf renderer and background restoration |
| `$19C1A` | code | Extended leaf/visitor/periscope selection |
| `$19ED8` | code | Mouth-opening visitor with four separate path entries |
| `$19E68..$19ED8` | data | Four visitor path arrays and two ten-pointer lists of prepared artwork sources |
| `$1A182` | code | Scripted periscope motion/wake |
| `$1A300` | code | Restore the previous periscope body/wake mark |
| `$1A324` | overlapping data address | Exact scene-stencil base; overlaps final cleanup instruction bytes, with bulk bitmap at `$1A328` |
| `$1BAFE` | code | Generic CPU planar graphic-object painter |
| `$1BB12` | code | Mask-sensitive object painter |
| `$1BB5C` | code | Four-byte (32px) drawing correction |
| `$1BC26` | code | Mask composition helper |
| `$1BDBA` | code | Pixel-precise ball/shield/fighter intersection |
| `$1BEF0` | code | Clear a one-word-wide mask silhouette in four planes |
| `$1BFA8` | code | OR background through that mask |
| `$1C076` | code | OR background and accumulate fighter plus shield/kick contact bits |
| `$1CA5C/$1D31C` | graphic data | Two directional fish animation strips |
| `$1DDBC` | graphic data | Twelve tiny crawler cells |

## Classification and confidence

- **Byte fidelity: verified.** Every byte reassembles to the known unpacked
  binary SHA-256, including all retained code and data ranges.
- **Maintained addresses: verified.** All 2,685 runtime-address names match
  vasm's assembled symbol values, independently of the disassembler comments.
  R17's 25 music field/stride equates are checked separately as relative values.
- **Named entry points: evidence-backed.** Labels come from opcode-level
  study of the normal fighting engine and from the previous Stage 28
  disassembly, animation and collision investigation. An address map alone
  does not prove all calling contracts.
- **Identified sprite and field meanings: high confidence when backed by
  tables/code.** The detailed per-gameplay representation remains subject
  to runtime timing and state. The four collision buffers' explicit clearing
  and the active masks' drawing/contact roles are now documented.
- **Unidentified code/data: explicitly unresolved.** A byte-perfect assembler
  can preserve an opaque `DC.L` which later analysis identifies as code; the
  unknown portion is not silently described as understood.
- **Remaining semantic work:** familiar names for all move/pose and sound
  IDs, runtime interpretation of the AI's overlapping move `$28` lookup,
  and opaque code/data regions remain unresolved. The retained R3 work describes the
  main computer-controller decision paths and their table arithmetic.
- **Validation scope:** R17 regeneration and reassembly match the saved R2
  image byte for byte and the recorded retail hash. This revision did not
  perform a new Amiga runtime test; see [verification.txt](verification.txt).

The declared `CODE` blocks in the base configuration and annotation fragments
are ranges with independently identified instructions; the important `$19E68`
boundary is kept as **data**, since the nearby animation sprite pointers must
not be disassembled as code. R2's recovered joystick-read code ends at
`$1BC8` (exclusive); the two-byte word there remains data before code resumes
at `$1BCA`.

R4 also removes mistaken code classifications from `$18D56..$18DC2` and
`$19366..$1936E`, restoring 116 bytes of tables. The scene-stencil overlap
at `$1A324` is represented by an exact equate rather than relocating its
base to the next convenient data boundary. Every current direct-call
target is decoded and named, but unclassified regions outside those
established paths remain.

R5 adds 274 decoded bytes in four residual islands; R6 adds 108 bytes of
hexadecimal printers at `$C538..$C5A4`. R6's 1,223 symbolic music pointer
locations represent 4,892 data bytes, with no change to code classification.
All seven currently
decoded computed JSR/JMP sites have audited selectors or assignments, but
those inventories do not establish reachability through every possible
patched return, interrupt vector or unclassified region.

## R6 data and internal-entry landmarks

| Address | Type | Meaning |
| --- | --- | --- |
| `$060E/$0628/$0630` | state | Keyboard delay, message-warning count and keyboard CIA-bit toggle state |
| `$0650..$098C` | state, end exclusive | Exact 828-byte ordinary game-reset clear span |
| `$097A` | state | Previous complete raw keyboard event, including release bit |
| `$0EBC` | data | Four scene-accent color choices |
| `$1ADE` | data | 128 raw-position-to-game-code translation bytes |
| `$6A68/$6AB8/$6ABC` | data | Twenty packed message signatures, sentinel and 28 reset weights |
| `$70A0/$7110` | code | AI response-class read and folded-row calculation |
| `$72F8/$72F9/$72FA` | overlapping data views | Response-class aliases for moves `$26/$27/$28` |
| `$8190` | data | Four-phase default message-speaker pose cycle |
| `$C530` | data | Seven shield-state-to-fighter-pose choices; `$C537` is padding |
| `$CCF2` | data | Nine central-explosion pose IDs and an `$FF` terminator |
| `$D6CC/$D6D4` | data | Zero initial pattern-list sentinel and shared bootstrap `$0008` event |
| `$D6D6..$E756` | data, end exclusive | Four music restart lists in physical voice order 1, 0, 2, 3 |

The linked subsystem guides give exact table bounds and conditional behavior.
State labels describe reads and writes; they do not assert that a field is
cleared by every reset or that every stored entry is reached during play.

## R7 landmarks and boundary corrections

| Address | Type | Meaning |
| --- | --- | --- |
| `$BF0..$E74` | Copper data | 161 register-write/wait pairs for the scene palette and three interrupt requests |
| `$E74..$EBC` | Copper data | 18 pairs selecting the plain title/display setup and three interrupt requests; no palette writes |
| `$DAA/$E22/$E42/$E4E/$E52/$E62` | Mutable Copper value words | Six words patched from accent, belt and lower-scene state |
| `$2D3C..$2E90` | Copper data | 85 title-band pairs; ten stores patch nine distinct wait words |
| `$BC5E..$BC64` | Data, corrected from broad CODE declaration | Reaction move choices and facing-indexed horizontal velocity bytes |
| `$BCD4..$BCDC` | Data, corrected from broad CODE declaration | Eight sprite-kind remapping bytes |
| `$1BDCE` | Code, alternate entry | Coarse-X form of the collision-mask test; no caller identified here |
| `$24890..$248C8` | Code, external entry unproved | Residual drive-line pulse setup and counted delay |
| `$342CA/$3434A` | Data | Two 32-longword sample-offset tables; only IDs `$00..$11` accepted |
| `$343CA..$481F8` | Sample data | Eighteen contiguous stored effect ranges, 81,454 bytes total |

The full text-address catalog is in [text-scripts.json](text-scripts.json).
The exception inventory also records stores to instruction bytes; labels on
those locations do not imply immutable code or normal execution of every
installed vector.
