# R15 data-label audit

> **Current-name note:** R62 replaces the seven automatic unresolved labels
> and the remaining external `EXT_*` symbols in the maintained source. These
> R15 files keep the old identifiers as frozen provenance. See
> [naming and uncertainty](naming-and-uncertainty.md) for the current mapping.

This pass accounts for all **64 data locations** that carried automatic
`LAB_*` names in R14. It assigns **54 descriptive names**, replaces **three
misleading address expressions**, and retains **seven unresolved fields**.
Addresses are runtime addresses; the file offset is `address - $600`.

The complete per-address decisions, original names, byte evidence, array
relationships and limits are in [label-audit-data.json](label-audit-data.json).
The source annotations are maintained in
[label-audit-data.cnf](../disassembly/annotations/label-audit-data.cnf).

## Array elements and shared scratch

Most new names identify existing array elements. Human/fighter aliases use
zero-based slots 0–2. Bonus aliases use physical slots 0–9: slot 4 participates
in shield handling during the ball bonus and in different shared state during
bomb mode. A slot alias does not create a new independent variable or assign
one permanent object type to that storage.

Bytes `$653`, `$654` and `$67C` have several established callers and retain
shared names. `$653` carries AI/contact arithmetic, scene text columns,
fighter adjustments and BCD conversion values. `$654` holds the left clamp
boundary $11 during clamping or a BCD high-score rank during row drawing.
`$67C` is a scan index for contact shapes, visible rows or sort pairs.
Their lifetimes and meaning depend on the surrounding routine.

`HighScoreSortPairLimit` at `$656` starts at 50. The left pair index advances
until it reaches that exclusive limit, then the limit decreases for the next
pass. Only the byte at `$656` receives this name; the following byte remains
without an inferred purpose. `SharedInputCodeScratch` at `$84A` is used by
human and shield input translation, independently of the nearby score array.

`PlayerMarkerBlinkTicks1` at `$8F7` is the second byte of the two-player
HUD-marker countdown array. The direct writers initialize it to 30, and
indexed bonus setup stores 20 for the selected player. The
indexed consumer in `BlinkPlayerHudMarkers` visits slots 1 and 0, tests their
human-control flags, decrements each nonzero enabled counter, and uses bit 2
of the resulting value to choose the marker variant. This role is established
by the indexed accesses, not by the initialization value alone.

## Small-glyph edges and speaker placement

`SmallGlyphEdgeHighlightMask` at `$62E` controls the glyph's extra horizontal
edge pixels. For a glyph row `g`, the painter forms the neighboring bits
outside the body, `((g >> 1) | (g << 1) | g) XOR g`, masks them with this word,
and ORs their low byte into all four planes. Enabled edge pixels therefore
become color 15. Zero suppresses the edge addition while the glyph body still
draws through its ordinary color masks.

The speaker-placement workspace contains three occupied-start bytes at
`$876`, three exclusive-end bytes at `$879`, and three span bytes at `$87C`.
The third span byte is overwritten with 10 after the ends have been computed.
A forty-byte occupancy map begins at `$904`; `$87F/$880` retain the selected
free run's start and length. The scan replaces its best result only for a
strictly longer run, retaining the earlier choice on ties. Subsequent
inward adjustments precede speaker selection. The marking loop's signed
byte comparison is described locally rather than asserted as general clipping.
The [instruction audit](label-audit-messages.md) follows those stages.

## Three automatic labels that were address-expression artifacts

| R14 label address | Actual use | R15 representation |
| --- | --- | --- |
| `$003D52` | Numeric offset added to `DisplayFramebufferPtr` before a four-plane AND stencil | Literal `$3D52.W` in the LEA |
| `$02C5C8` | Spider background anchor, two bytes before `BackgroundBitmap`, plus a row/column displacement | `BackgroundBitmap-2` |
| `$058DFF` | Disassembler base for twelve expressions whose values lie outside the loaded image | Literal absolute runtime pointers |

The first address happens to fall inside the title-particle workspace. That
coincidence does not give a particle field a water-rendering role. Likewise,
the last loaded byte is not a demonstrated runtime buffer base. The normalizer
also presents the reflection's `$30D0` offset numerically instead of reusing
an unrelated named title instruction. It removes only the three automatic
labels made unreferenced by these exact replacements; every stored byte stays.
The [water guide](water-runtime-contracts.md) and
[creature guide](creature-runtime-contracts.md) retain the drawing contracts.

## Fields deliberately left unresolved

Known writes are evidence of storage, but do not by themselves establish a
flag, timer, counter or player-visible feature. The seven fields below retain
automatic labels, whose generated numbers can change after regeneration.
Their stable inventory keys are their addresses. No absence-of-reader claim
rules out every possible indexed, shared, random-memory or undiscovered access.

| Address | Established producer | Remaining uncertainty |
| --- | --- | --- |
| `$00062C` | Startup clears this word at $19E4; no specific gameplay consumer has been established. | A zero initialization does not establish a flag, counter or intended feature. |
| `$0008DA` | Ball-bonus setup stores 3 at $B7A6, alongside a requested move of 3. | No field-specific consumer has been established; generic random reads do not establish the field meaning. |
| `$000903` | Session initialization explicitly writes zero at $7828. | Adjacency to MusicSkipTickCounter and the occupancy map does not establish ownership or function. |
| `$01885A` | Basic scenery selection clears this byte at $19328. | No specific event-state meaning or functional reader has been established. |
| `$01885B` | The selective scenery reset clears this byte at $18986. | The earlier reset audit records the write without assigning an animation meaning. |
| `$01885C` | The selective scenery reset clears this byte at $1898C. | The earlier reset audit records the write without assigning an animation meaning. |
| `$01885D` | Scenery selection stores a byte from BasicSceneryGroupDefaults at $192CC. | The producer and selected table are known, but no subsequent consumer establishes the byte's gameplay purpose. |

## Complete data-location inventory

R16 adds [low-state access evidence](unresolved-low-state.md) for the session
clear, generic random reads and bounded occupancy map, and a separate
[scenery-state audit](unresolved-scenery-state.md) for wider accesses, nearby
array bases and selector bounds. Those facts preserve all seven unresolved
decisions. The R15 names in the inventory below remain historical keys.

`named` means a maintained semantic label; `expression` means a verified
representation change removes a synthetic label; `retained` preserves an
automatic label with its uncertainty recorded. These are data/address
decisions, not newly discovered callable routines.

| Address | R14 label | Decision | R15 name or expression | Role |
| --- | --- | --- | --- | --- |
| `$00060A` | `LAB_0003` | named | `HumanControlledFighter1` | Human-control flag for zero-based fighter slot 1; direct accesses coexist with indexed accesses to the three-byte array. |
| `$00060B` | `LAB_0004` | named | `HumanControlledFighter2` | Human-control flag for zero-based fighter slot 2; the reset and title paths clear this array element. |
| `$00062C` | `LAB_001A` | retained | `unresolved` | Startup clears this word at $19E4; no specific gameplay consumer has been established. |
| `$00062E` | `LAB_001B` | named | `SmallGlyphEdgeHighlightMask` | Word mask applied to horizontal neighboring glyph bits outside the glyph; enabled low-byte bits are ORed into all four planes, producing color 15 at those edge pixels. |
| `$000653` | `LAB_0027` | named | `SharedScratchByte1` | Reused byte for AI/contact calculations, scene-text column progression, fighter displacement/clamping, and high-score digit conversion. |
| `$000654` | `LAB_0028` | named | `SharedScratchByte2` | Reused byte holding the left playfield clamp boundary $11 during fighter clamping and the packed-BCD rank accumulator while drawing high-score rows. |
| `$000655` | `LAB_0029` | named | `HighScoreDrawSourceRow` | Current source row for visible high-score initials and scores; seeded from HighScoreFirstVisibleRow and incremented after each drawn row. |
| `$000656` | `LAB_002A` | named | `HighScoreSortPairLimit` | Exclusive upper bound for the left index of adjacent score pairs; initialized to 50 and reduced by one after each complete sort pass. |
| `$00067C` | `LAB_0030` | named | `SharedScanIndex` | Shared loop index used by six contact-shape slots, visible high-score row counting and adjacent high-score sorting. |
| `$00068F` | `LAB_0040` | named | `GeometryFirstFighterSlot` | Saved incoming D2.B for ClassifyFighterPairGeometry; reloaded for the first facing bit and restored to D2.B before return. |
| `$000690` | `LAB_0041` | named | `GeometrySecondFighterSlot` | Saved incoming D1.B for ClassifyFighterPairGeometry; selects the second position/facing and is restored to D1.B before return. |
| `$0006C9` | `LAB_0059` | named | `BonusSlot4YInteger` | Physical element 4 of BonusObjectYIntegers; the ball bonus uses this shared slot for shield state, while bomb mode reuses the same arrays. |
| `$0006D3` | `LAB_005B` | named | `BonusSlot4VelocityYFraction` | Physical element 4 of BonusObjectVelocityYFractions; the ball bonus uses this shared slot for shield state, while bomb mode reuses the same arrays. |
| `$0006DD` | `LAB_005D` | named | `BonusSlot4VelocityYInteger` | Physical element 4 of BonusObjectVelocityYIntegers; the ball bonus uses this shared slot for shield state, while bomb mode reuses the same arrays. |
| `$0006E7` | `LAB_005F` | named | `BonusSlot4XFraction` | Physical element 4 of BonusObjectXFractions; the ball bonus uses this shared slot for shield state, while bomb mode reuses the same arrays. |
| `$0006F1` | `LAB_0061` | named | `BonusSlot4XInteger` | Physical element 4 of BonusObjectXIntegers; the ball bonus uses this shared slot for shield state, while bomb mode reuses the same arrays. |
| `$0006FB` | `LAB_0063` | named | `BonusSlot4VelocityXInteger` | Physical element 4 of BonusObjectVelocityXIntegers; the ball bonus uses this shared slot for shield state, while bomb mode reuses the same arrays. |
| `$000705` | `LAB_0065` | named | `BonusSlot4VelocityXFraction` | Physical element 4 of BonusObjectVelocityXFractions; the ball bonus uses this shared slot for shield state, while bomb mode reuses the same arrays. |
| `$00070C` | `LAB_0067` | named | `BonusSlot1Flags` | Physical flags-array element 1; direct bomb group tests refer to the same ten-slot storage used by ball/shield processing. |
| `$00070D` | `LAB_0068` | named | `BonusSlot2Flags` | Physical flags-array element 2; direct bomb group tests refer to the same ten-slot storage used by ball/shield processing. |
| `$00070E` | `LAB_0069` | named | `BonusSlot3Flags` | Physical flags-array element 3; direct bomb group tests refer to the same ten-slot storage used by ball/shield processing. |
| `$00070F` | `LAB_006A` | named | `BonusSlot4Flags` | Physical flags-array element 4; direct bomb group tests refer to the same ten-slot storage used by ball/shield processing. |
| `$000710` | `LAB_006B` | named | `BonusSlot5Flags` | Physical flags-array element 5; direct bomb group tests refer to the same ten-slot storage used by ball/shield processing. |
| `$000711` | `LAB_006C` | named | `BonusSlot6Flags` | Physical flags-array element 6; direct bomb group tests refer to the same ten-slot storage used by ball/shield processing. |
| `$000712` | `LAB_006D` | named | `BonusSlot7Flags` | Physical flags-array element 7; direct bomb group tests refer to the same ten-slot storage used by ball/shield processing. |
| `$000713` | `LAB_006E` | named | `BonusSlot8Flags` | Physical flags-array element 8; direct bomb group tests refer to the same ten-slot storage used by ball/shield processing. |
| `$000714` | `LAB_006F` | named | `BonusSlot9Flags` | Physical flags-array element 9; direct bomb group tests refer to the same ten-slot storage used by ball/shield processing. |
| `$000719` | `LAB_0071` | named | `BonusSlot4Gravity` | Physical element 4 of BonusObjectGravity; the ball bonus uses this shared slot for shield state, while bomb mode reuses the same arrays. |
| `$000723` | `LAB_0073` | named | `BonusSlot4FloorY` | Physical element 4 of BonusObjectFloorY; the ball bonus uses this shared slot for shield state, while bomb mode reuses the same arrays. |
| `$000748` | `LAB_0078` | named | `BombSlot1State` | State byte for physical bomb parent slot 1, directly tested for explosion state 5. |
| `$0007CD` | `LAB_0082` | named | `PauseSequenceCursor1` | Element 1 of the established three-fighter byte array PauseSequenceCursors; the name uses zero-based slot numbering. |
| `$0007CE` | `LAB_0083` | named | `PauseSequenceCursor2` | Element 2 of the established three-fighter byte array PauseSequenceCursors; the name uses zero-based slot numbering. |
| `$0007D3` | `LAB_0088` | named | `Fighter1RoundPoints` | Element 1 of the established three-fighter byte array FighterRoundPoints; the name uses zero-based slot numbering. |
| `$0007D4` | `LAB_0089` | named | `Fighter2RoundPoints` | Element 2 of the established three-fighter byte array FighterRoundPoints; the name uses zero-based slot numbering. |
| `$00080C` | `LAB_00A0` | named | `Fighter1HitClass` | Element 1 of the established three-fighter byte array FighterHitClasses; the name uses zero-based slot numbering. |
| `$00080D` | `LAB_00A1` | named | `Fighter2HitClass` | Element 2 of the established three-fighter byte array FighterHitClasses; the name uses zero-based slot numbering. |
| `$00080F` | `LAB_00A3` | named | `Fighter1HitThisPass` | Element 1 of the established three-fighter byte array FighterHitThisPass; the name uses zero-based slot numbering. |
| `$000810` | `LAB_00A4` | named | `Fighter2HitThisPass` | Element 2 of the established three-fighter byte array FighterHitThisPass; the name uses zero-based slot numbering. |
| `$000821` | `LAB_00AB` | named | `Fighter1LastNonzeroRequest` | Element 1 of the established three-fighter byte array FighterLastNonzeroRequests; the name uses zero-based slot numbering. |
| `$00084A` | `LAB_00BB` | named | `SharedInputCodeScratch` | Shared input-code byte used by human move translation and shield pose selection; the shield path also rewrites it with a derived table index. |
| `$000876` | `LAB_00D5` | named | `SceneSpeakerOccupiedStarts` | Three-byte array of occupied-run starting columns used to choose the message speaker position. |
| `$000878` | `LAB_00D6` | named | `SceneSpeakerOccupiedStart2` | Third occupied-run start, separately adjusted when its signed byte is below the lower boundary. |
| `$000879` | `LAB_00D7` | named | `SceneSpeakerOccupiedEnds` | Three-byte array of exclusive occupied-run end columns, computed from starting columns and pose spans. |
| `$00087B` | `LAB_00D8` | named | `SceneSpeakerOccupiedEnd2` | Third exclusive occupied-run end; replaced with 39 when its signed value is at least 29. |
| `$00087C` | `LAB_00D9` | named | `SceneSpeakerOccupiedSpans` | Three-byte workspace for pose-derived occupied spans; ends are computed from these values before the third byte is overwritten with 10. |
| `$00087E` | `LAB_00DA` | named | `SceneSpeakerOccupiedSpan2` | Third span workspace byte; after end-column construction it is explicitly overwritten with 10. |
| `$00087F` | `LAB_00DB` | named | `SceneSpeakerFreeRunStart` | Start of the best free occupancy run, subsequently adjusted inward before selecting the speaker column. |
| `$000880` | `LAB_00DC` | named | `SceneSpeakerFreeRunLength` | Length of the best free occupancy run; strictly longer runs replace it, so an equal-length run retains the earlier selection. |
| `$0008DA` | `LAB_00F6` | retained | `unresolved` | Ball-bonus setup stores 3 at $B7A6, alongside a requested move of 3. |
| `$0008F7` | `LAB_0104` | named | `PlayerMarkerBlinkTicks1` | Second byte of the two-player HUD-marker countdown array; direct setup stores 30, bonus setup stores 20, and the enabled slot-1 countdown decrements before bit 2 selects its marker variant. |
| `$000903` | `LAB_010E` | retained | `unresolved` | Session initialization explicitly writes zero at $7828. |
| `$000904` | `LAB_010F` | named | `SceneSpeakerOccupancyMap` | Forty-byte screen-column occupancy workspace used by the message speaker placement scan. |
| `$003D52` | `LAB_02B7` | expression | `framebuffer offset $3D52` | The LEA at $18D38 loads the number $3D52, then adds DisplayFramebufferPtr. It does not read the particle-work bytes at loaded address $3D52. |
| `$006B30` | `LAB_0417` | named | `HudPauseBlinkColorPair` | Two stored HUD color bytes $0F and $05, selected by master-tick bit 4 while the status text is PAUSE. |
| `$006B32` | `LAB_0418` | named | `HudPauseText` | Five stored character bytes PAUSE, drawn by the fixed five-character HUD loop. |
| `$006B37` | `LAB_0419` | named | `HudDemoText` | Five stored character bytes DEMO followed by a space, used when neither ordinary human-control flag is set. |
| `$006B3C` | `LAB_041A` | named | `HudTimeLabelText` | Stored TIME= bytes followed by one zero byte; the fixed HUD loop consumes the five characters. |
| `$00C14C` | `LAB_06BF` | named | `BonusShadowHeightWindowAnchor` | Anchor used to select the bonus shadow source window: the accepted height selector is doubled and subtracted before eight source words are read. |
| `$01885A` | `LAB_0814` | retained | `unresolved` | Basic scenery selection clears this byte at $19328. |
| `$01885B` | `LAB_0815` | retained | `unresolved` | The selective scenery reset clears this byte at $18986. |
| `$01885C` | `LAB_0816` | retained | `unresolved` | The selective scenery reset clears this byte at $1898C. |
| `$01885D` | `LAB_0817` | retained | `unresolved` | Scenery selection stores a byte from BasicSceneryGroupDefaults at $192CC. |
| `$02C5C8` | `LAB_09D4` | expression | `BackgroundBitmap-2` | The spider painter forms a background address two bytes before BackgroundBitmap and adds the row/column displacement. This does not identify a separate title graphic at $2C5C8. |
| `$058DFF` | `LAB_0A49` | expression | `literal external runtime pointers` | Twelve publication-table values were printed as last-image-byte plus an offset. Their actual values are external runtime buffer addresses; there is no demonstrated gameplay use of the final byte as their base. |

## Evidence and reproduction

Every recorded instruction anchor matches the original reference bytes and
the R14 decoded instruction boundary and mnemonic. Array aliases additionally
check `address = base + element_index × element_size`. The central
[label-audit tool](../tools/analyze-label-audit.py) checks this catalog together
with all three instruction slices, the final source and the assembler symbol
listing. Whole-image reassembly remains the independent byte-preservation gate.
The work adds no code ranges or PTRS ranges and makes no new live-runtime claim.
