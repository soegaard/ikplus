# Data-layout index

All ranges use runtime addresses and an exclusive end. The byte count is
therefore `end - start`. The complete image begins at `$000600`; its file
offset is `address - $000600`. External contact images and framebuffers lie
outside the 362,496-byte image and are work memory, not extra stored program
bytes.

Container ranges can overlap the smaller entries they contain. A physical
allocation name states where the memory is, not whether it is currently the
display, drawing, read or write side.

## Mutable, image and external allocations

### Image Container

| Range | Bytes | Label | Stored shape | Meaning |
| --- | ---: | --- | --- | --- |
| `$000600..$058E00` | 362,496 | — | 362,496 bytes loaded at $00000600 | Contains all in-image code, mutable state and stored data. External work buffers are outside this range. |

### Mutable In-Image

| Range | Bytes | Label | Stored shape | Meaning |
| --- | ---: | --- | --- | --- |
| `$000608..$000650` | 72 | `MasterVBlankTick` | 72 bytes | Survives the ordinary new-session clear and includes machine-facing options, pointers and timing state. |
| `$000650..$00098C` | 828 | `SessionStateBlock` | 828 bytes | Cleared for a new game session; contains fighter, round, bonus, message, title and keyboard state. |
| `$00098C..$00098E` | 2 | — | 2 bytes | Not named as session state or as part of the high-score arrays. |
| `$00098E..$000AC0` | 306 | `HighScoreHighBcd` | 6 arrays by 51 bytes | Stores two score bytes, one candidate byte and three initial-glyph bytes per row. |

### Static/Work Image

| Range | Bytes | Label | Stored shape | Meaning |
| --- | ---: | --- | --- | --- |
| `$02C5CA..$0342CA` | 32,000 | `BackgroundBitmap` | 200 rows by 160 bytes | Clean four-plane scene copied to both framebuffers and used by restoration helpers. |

### External Work Memory

| Range | Bytes | Label | Stored shape | Meaning |
| --- | ---: | --- | --- | --- |
| `$066E20..$068D60` | 8,000 | `PrimaryContactMaskBufferA` | 200 rows by 40 bytes | First physical one-bit primary contact image; role can alternate. |
| `$068E20..$06AD60` | 8,000 | `PrimaryContactMaskBufferB` | 200 rows by 40 bytes | Second physical one-bit primary contact image; title code also reuses part as workspace. |
| `$06AE20..$06CD60` | 8,000 | `SecondaryContactMaskBufferA` | 200 rows by 40 bytes | First physical one-bit secondary contact image; role can alternate. |
| `$06CE20..$06ED60` | 8,000 | `SecondaryContactMaskBufferB` | 200 rows by 40 bytes | Second physical one-bit secondary contact image; role can alternate. |

### External Framebuffer

| Range | Bytes | Label | Stored shape | Meaning |
| --- | ---: | --- | --- | --- |
| `$070000..$077D00` | 32,000 | `FramebufferA` | 200 rows by 160 bytes | First fixed 32,000-byte four-plane allocation. A does not mean permanent display or drawing ownership. |
| `$078000..$07FD00` | 32,000 | `FramebufferB` | 200 rows by 160 bytes | Second fixed 32,000-byte four-plane allocation. B does not mean permanent display or drawing ownership. |

## Static tables and stored assets

The following rows are generated from the R61
[static-table catalog](static-table-catalog.json). Stored shape and logical
shape are shown separately because a physical slot, pad or trailer is not
automatically a selectable entry.

### Move and animation tables

| Range | Bytes | Label | Stored / logical shape | Marker or boundary |
| --- | ---: | --- | --- | --- |
| `$0098A2..$0098F8` | 86 | [`FighterPoseEdgeSpans`](fighter-animation-tables.json) | 80 span bytes + 6 threshold bytes / 80 pose slots + 6 difficulty slots | fixed counts; no sentinel |
| `$009E0A..$009E34` | 42 | [`FighterMoveStartOffsets`](fighter-animation-tables.json) | 42 unsigned bytes / 41 moves plus final exclusive boundary | final value 243 is a boundary, not terminator |
| `$009E34..$009F28` | 244 | [`FighterPoseStream`](fighter-animation-tables.json) | 244 bytes / 243 used entries + 1 pad | entry 243 is zero padding; no sentinel |
| `$009F28..$00A01C` | 244 | [`FighterXDeltaStream`](fighter-animation-tables.json) | 244 bytes / 243 used entries + 1 pad | entry 243 is zero padding; no sentinel |
| `$00A01C..$00A110` | 244 | [`FighterFrameFlagStream`](fighter-animation-tables.json) | 244 bytes / 243 used entries + 1 pad | entry 243 is zero padding; no sentinel |

### Pose artwork

| Range | Bytes | Label | Stored / logical shape | Marker or boundary |
| --- | ---: | --- | --- | --- |
| `$048220..$0483A0` | 384 | [`FighterPoseOffsets`](fighter-pose-catalog.json) | 96 longwords / 85 drawable + 3 empty + 8 absent slots | zero means absent, not terminator |
| `$04A1A0..$057810` | 54,896 | [`FighterPose00Packets`](fighter-pose-catalog.json) | 54,896 bytes / 85 drawable lists + 3 empty lists | zero offset/count ends each list |
| `$057820..$0579A0` | 384 | [`MirroredFighterPoseOffsets`](fighter-pose-catalog.json) | 96 longwords / 88 generated nonzero offsets + 8 nulls | zero means absent, not terminator |

### Contact geometry

| Range | Bytes | Label | Stored / logical shape | Marker or boundary |
| --- | ---: | --- | --- | --- |
| `$0074B0..$00751C` | 108 | [`AttackPoseIds`](fighter-contact-tables.json) | 108 bytes / 10 attack rows plus pose sentinel and lane alignment | $FF ends pose-ID lookup; lane trailing zero is padding |
| `$00751C..$007544` | 40 | [`HitReactionMoveDescriptors`](fighter-contact-tables.json) | 40 bytes / 10 rows by 4 facing pairs | fixed shape; no sentinel |
| `$007544..$00758D` | 73 | [`TargetPoseContactShapes`](fighter-contact-tables.json) | 73 bytes / 73 target-pose slots | $FF is reject value, not terminator |
| `$00758D..$007666` | 217 | [`TargetShapeContactXOffsets`](fighter-contact-tables.json) | 217 bytes / 36 shapes by 6 lanes + 1 pad | $80 means absent lane; final zero is padding |

### Fonts and text masks

| Range | Bytes | Label | Stored / logical shape | Marker or boundary |
| --- | ---: | --- | --- | --- |
| `$008E1E..$008E9E` | 128 | [`PlanarTextColorMasks`](font-layout.json) | 16 records by 4 words / 16 palette-index records | fixed shape; no sentinel |
| `$008E9E..$00909E` | 512 | [`Font8x8Rows`](font-layout.json) | 64 records by 8 bytes / 64 glyph slots | zero glyph is data; no sentinel |
| `$00909E..$00918E` | 240 | [`Font8x5Rows`](font-layout.json) | 48 records by 5 bytes / 48 glyph slots | fixed shape; no sentinel |

### Message pointers and bytecode

| Range | Bytes | Label | Stored / logical shape | Marker or boundary |
| --- | ---: | --- | --- | --- |
| `$00200E..$0020B2` | 164 | [`AuxiliaryMessagePointers`](text-scripts.json) | 41 longwords / 25 nonzero + 16 null slots | null slots are entries, not terminator; streams end $9B |
| `$008926..$0089CE` | 168 | [`SceneMessagePointers`](text-scripts.json) | 42 longwords / 42 stored slots; 40 accepted by gate | slots 40..41 are aliases, not terminators; streams end $9B |
| `$01B86E..$01B916` | 168 | [`GermanSceneMessagePointers`](text-scripts.json) | 42 longwords / 42 stored slots; 40 accepted by gate | slots 40..41 are aliases, not terminators; streams end $9B |
| `$01B9A4..$01BA04` | 96 | [`GermanAuxiliaryMessagePointers`](text-scripts.json) | 24 longwords / 4 German + 20 English pointers | no terminator or padding; IDs 24..31 overread following data |

### Sampled effects

| Range | Bytes | Label | Stored / logical shape | Marker or boundary |
| --- | ---: | --- | --- | --- |
| `$00145C..$0014E6` | 138 | [`SoundTriggerPoseIds`](effect-samples.json) | 8 arrays by 17 bytes + 2 pad bytes / 17 pose rows | $FF is disabled result; final word is alignment padding |
| `$0342CA..$03434A` | 128 | [`EffectSampleStartOffsets`](effect-samples.json) | 32 longwords / 18 accepted IDs + 14 unused slots | zero is valid ID-0 offset; no sentinel |
| `$03434A..$0343CA` | 128 | [`EffectSampleEndOffsets`](effect-samples.json) | 32 longwords / 18 accepted IDs + 14 unused slots | paired end offset; no sentinel |
| `$0343CA..$0481F8` | 81,454 | [`EffectSampleData`](effect-samples.json) | 81,454 bytes / 18 adjacent intervals | bank end is exclusive; no scanned sentinel |

### Music data

| Range | Bytes | Label | Stored / logical shape | Marker or boundary |
| --- | ---: | --- | --- | --- |
| `$00D5D4..$00D6D6` | 258 | [`MusicChannel0State`](music-layout.json) | 4 records by 62 bytes + 10 bytes / 4 voices plus bootstrap area | fixed span; no sentinel |
| `$00D6D6..$00DA92` | 956 | [`MusicChannel1PatternList`](music-data.json) | 237 pointers + zero + trailer one / 237 pattern selections | zero longword terminates/restarts list; one is trailer |
| `$00DA92..$00DE6E` | 988 | [`MusicChannel0PatternList`](music-data.json) | 245 pointers + zero + trailer one / 245 pattern selections | zero longword terminates/restarts list; one is trailer |
| `$00DE6E..$00E102` | 660 | [`MusicChannel2PatternList`](music-data.json) | 163 pointers + zero + trailer one / 163 pattern selections | zero longword terminates/restarts list; one is trailer |
| `$00E102..$00E756` | 1,620 | [`MusicChannel3PatternList`](music-data.json) | 403 pointers + zero + trailer one / 403 pattern selections | zero longword terminates/restarts list; one is trailer |
| `$00E756..$00F886` | 4,400 | [`MusicUnlistedPatternE756`](music-layout.json) | 4,400 bytes / 1,054 parsed records | $0008 ends one pattern view, not bank |
| `$00F886..$00F964` | 222 | [`MusicInstrumentDescriptorF886`](music-layout.json) | 222 bytes / 18 records; 15 referenced | mode defines 8/14-byte size; no bank sentinel |
| `$00FA06..$00FAF4` | 238 | [`MusicEnvelopeFA06`](music-layout.json) | 238 bytes / 26 streams; 18 referenced | $00FF holds preceding value and ends one stream |

## Representation index

| Representation | Physical shape | Main guide |
| --- | --- | --- |
| Fighter parallel arrays | Mostly three-byte arrays indexed by fighter slot 0..2 | [runtime-state-layout.md](runtime-state-layout.md) |
| Bonus split 8.8 | Integer and fraction components in separate ten-byte arrays | [runtime-state-layout.md](runtime-state-layout.md) |
| Title-particle Q6 | Twelve-byte records with word coordinates using six fractional bits | [title-animation-and-panels.md](title-animation-and-panels.md) |
| Prepared planar row | Four consecutive 40-byte bitplane rows, 160 bytes total | [graphics-text-and-packed-art.md](graphics-text-and-packed-art.md) |
| One-bit contact row | One 40-byte row, advanced separately from the 160-byte display row | [fighter-drawing-and-restoration.md](fighter-drawing-and-restoration.md) |
| Packed-BCD score | Two decimal digits per byte; three byte pairs per fighter total | [runtime-state-layout.md](runtime-state-layout.md) |
| Restoration list | Up to sixty six-byte strip records plus terminators in a 360-byte area | [shared-low-level-utilities.md](shared-low-level-utilities.md) |
| Music voice state | Four 62-byte records followed by a ten-byte bootstrap trailer | [music-and-sound.md](music-and-sound.md) |

For exact runtime-address names use [symbol-index.tsv](symbol-index.tsv).
For source field offsets and strides use
[assembly-constants.md](assembly-constants.md).
