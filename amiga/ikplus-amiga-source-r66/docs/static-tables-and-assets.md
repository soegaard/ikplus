# Static tables and stored assets

IK+ keeps much of its behaviour in compact tables. The same byte value can
mean very different things in different tables. A zero may be a valid first
offset, an absent pointer, unused storage, alignment padding, or a list
terminator. This chapter gives one vocabulary for the important move, pose,
contact, font, message, sample, and music data.

The machine-readable companion is
[`static-table-catalog.json`](static-table-catalog.json). It records the label,
address range, stored shape, logical shape, selector, unit, and boundary rule
for each catalog entry. The more detailed subsystem reports remain the source
for individual values and per-record analyses.

## How to read a table description

Each catalog entry separates five questions:

- **Stored shape** says how many bytes, words, longwords, slots, or records are
  physically present.
- **Logical shape** says which part a consumer treats as meaningful records.
- **Selector** says what indexes the data: a move ID, pose ID, attack index,
  message ID, effect ID, voice, or pointer.
- **Unit** says what a value represents. Examples include a coarse-X offset,
  a byte address, a row mask, or a duration threshold.
- **Marker or boundary** says whether a special value ends a list, rejects one
  choice, holds a current value, marks an exclusive end, or is merely padding.

These distinctions are important. Storage alone does not prove that every slot
is selectable. A selectable value is not necessarily reachable through known
gameplay. A value that ends one record does not necessarily end the surrounding
bank.

All address ranges in the catalog use an **exclusive end**. For example,
`$9E0A..$9E34` contains bytes starting at `$9E0A` and stops before `$9E34`.

## Move and animation tables

### Pose spans and recovery thresholds

`FighterPoseEdgeSpans` at `$98A2` contains 80 bytes indexed by pose ID. The
values describe horizontal extents in the fighter engine's coarse-X units;
one coarse unit corresponds to two displayed pixels before drawing offsets.
They are not pixel widths stored in a bitmap header.

The next six bytes, beginning at `ComputerRecoveryThresholds`, are indexed by
difficulty and contain:

```text
125, 100, 75, 50, 25, 0
```

Both arrays have fixed counts. Neither scans for a sentinel.

### Move boundaries

`FighterMoveStartOffsets` at `$9E0A` contains 42 unsigned bytes for 41 moves.
For move `m`:

```text
start = boundary[m]
end   = boundary[m + 1]       ; exclusive
```

The final boundary is 243. It is not a move ID and it is not a bytecode
terminator. It is the exclusive end of all used animation entries.

### The three parallel streams

Three 244-byte arrays use the same stream index:

| Table | Address | Meaning |
|---|---:|---|
| `FighterPoseStream` | `$9E34` | visible pose ID |
| `FighterXDeltaStream` | `$9F28` | signed coarse-X movement |
| `FighterFrameFlagStream` | `$A01C` | animation control bits |

Entries 0 through 242 belong to moves. Entry 243 is a zero padding byte in all
three arrays and belongs to no move. None of the streams has a sentinel.

The X delta is a signed two's-complement byte. Facing determines the direction
in which it is applied. The flag byte uses these bits:

| Bit | Meaning |
|---:|---|
| `$01` | draw fighter slots 0 and 1 last |
| `$02` | turn |
| `$04` | allow reverse playback |
| `$08` | allow a human hold |
| `$10` | allow a move transition |
| `$20` | enter recovery |
| `$40` | threat phase |

A threat bit is not an attack declaration. Actual contact eligibility comes
from `AttackPoseIds`.

Detailed values and per-move slices are in
[`fighter-animation-tables.json`](fighter-animation-tables.json).

## Fighter pose artwork

### Pose offset table

`FighterPoseOffsets` at `$48220` contains 96 relative longwords, indexed by
pose ID `$00..$5F`.

- 85 slots point to drawable packet lists.
- Slots `$55..$57` point to empty lists.
- Slots `$58..$5F` contain zero pointers.

A zero pointer means that the pose slot is absent. It does not terminate the
96-entry table. Nonzero offsets are relative to `FighterPoseOffsets`, not
absolute addresses.

### Packet bank

The packet lists occupy `$4A1A0..$57810`, end exclusive. Each packet has:

```text
offset.W
row-count.W
three plane words for each row
```

A zero offset/count pair ends one pose list. This is a **per-list terminator**.
It does not terminate the whole packet bank. The three empty lists contain only
that four-byte terminator.

The stored packets describe 16-pixel strips in three source planes. Cold
startup converts stored packet offsets into the interleaved display-row layout
and prepares mirrored copies. The source color index is a planar index, not a
live RGB color.

### Mirrored offset table

`MirroredFighterPoseOffsets` at `$57820` is a 96-longword workspace. Cold
startup fills it from the normal table and adds `$F600` to nonzero offsets.
The resulting values still use `FighterPoseOffsets` as their base. The bytes in
the unpacked image at this address are therefore workspace bytes, not the
initialized mirrored table seen during play.

The complete slot and packet inventory is in
[`fighter-pose-catalog.json`](fighter-pose-catalog.json), with an overview in
[`fighter-pose-atlas.svg`](fighter-pose-atlas.svg).

## Contact geometry

### Ten attack rows

The family beginning at `AttackPoseIds` at `$74B0` has ten logical attack rows.
The first array stores ten attacking pose IDs followed by `$FF`. Here `$FF`
terminates the pose lookup list; it is not an eleventh attack.

Nine following ten-byte arrays provide parallel values for each attack:

- contact origin offset;
- enabled target-lane mask;
- reach width;
- class-2 and class-1 packed-BCD score amounts;
- class-2 and class-1 floating award graphics;
- class-2 and class-1 recovery times.

`ContactLaneBits` then stores six lane bits and one zero alignment byte. The
alignment byte is not a seventh lane.

### Hit reaction descriptors

`HitReactionMoveDescriptors` at `$751C` contains 40 bytes arranged as ten
attacks by four facing pairs. Bits 0 through 6 select a reaction move. Bit 7
requests the extra hit-burst effect. The table has a fixed shape and no
sentinel.

### Target pose to contact shape

`TargetPoseContactShapes` at `$7544` contains 73 bytes indexed by target pose.
`$FF` rejects that target pose. It is a per-entry reject value, not a table
terminator. Normal map entries use shape IDs 0 through 34; a code path can
explicitly select shape 35.

Choosing a contact shape changes collision geometry only. It does not replace
the visible fighter pose.

### Contact anchors

`TargetShapeContactXOffsets` at `$758D` contains 36 rows of six coarse-X
anchors, followed by one zero padding byte:

```text
36 shapes * 6 lanes = 216 data bytes
+ 1 alignment byte  = 217 stored bytes
```

Within a row, `$80` means that the lane has no anchor. It does not end the row
or the table. The final zero after the 36 rows is padding, not shape 36.

See [`fighter-contact-tables.json`](fighter-contact-tables.json) for every
attack row, shape map entry, and anchor value.

## Fonts and planar text masks

### Color masks

`PlanarTextColorMasks` at `$8E1E` has 16 records, one for each palette index.
Each record contains four words for the four display planes. A word is `$FFFF`
when the corresponding color bit is set and `$0000` otherwise. These are
planar fill masks, not RGB values.

The fixed 16 by 8-byte extent defines the table. There is no sentinel.

### Eight-by-eight HUD font

`Font8x8Rows` at `$8E9E` contains 64 glyph records of eight row bytes each.
Bit 7 is the leftmost pixel. An all-zero record is still a stored glyph slot;
it is not an end marker.

### Five-row small font

`Font8x5Rows` at `$909E` contains 48 glyph records of five bytes each. Encoded
byte `$30` maps to glyph 0:

```text
glyph-index = encoded-byte - $30
```

Scene messages and auxiliary messages share this artwork but use different
bytecode grammars and placement rules. The font has a fixed 240-byte extent
and no sentinel.

Glyph details and the rendered atlases are described by
[`font-layout.json`](font-layout.json).

## Message pointer tables and bytecode

All located scene and auxiliary message streams end with byte `$9B`. That byte
terminates one bytecode stream; it does not terminate a pointer table.

### English auxiliary pointers

`AuxiliaryMessagePointers` at `$200E` stores 41 longwords. Slots 0 through 24
are nonzero. Slots 25 through 40 are zero longwords. These are stored null
entries, not a scanned terminator.

The interpreter masks the ID to five bits, so it can select only 0 through 31.
Consequently:

- IDs 0..24 select messages;
- IDs 25..31 select null entries;
- stored slots 32..40 are outside that masked selector.

### English and German scene pointers

`SceneMessagePointers` at `$8926` and `GermanSceneMessagePointers` at `$1B86E`
each store 42 longwords. The scene-update gate accepts changed IDs 0 through
39. Slots 40 and 41 are stored aliases outside that gate. They are not
sentinels.

### German auxiliary pointers

`GermanAuxiliaryMessagePointers` at `$1B9A4` stores only 24 longwords. IDs 0
through 3 select German streams; IDs 4 through 23 point to English streams.
The table has neither a terminator nor null padding.

The interpreter still masks to five bits. IDs 24 through 31 therefore read the
following name metadata and text as if it were pointers. The catalog records
this as an out-of-table selector domain, not as eight hidden message slots.

The complete pointer inventory, grammars, aliases, and 105 physical streams
are in [`text-scripts.json`](text-scripts.json).

## Sampled sound effects

### Pose-triggered sound rows

The family beginning at `SoundTriggerPoseIds` at `$145C` contains eight
parallel arrays of 17 bytes:

1. pose ID;
2. immediate movement effect ID;
3. movement delay;
4. delayed movement effect ID;
5. immediate contact effect ID;
6. contact delay;
7. delayed contact effect ID;
8. reaction effect ID.

`$FF` in a result array means no selection or a disabled delay for that row. It
does not terminate the 17-row table. A zero word after the 136 table bytes is
alignment padding.

### Sample offset arrays

`EffectSampleStartOffsets` at `$342CA` and `EffectSampleEndOffsets` at `$3434A`
each contain 32 relative longwords. Effect IDs 0 through 17 are accepted.
Slots 18 through 31 are zero-filled unused storage.

Zero is a valid start offset for effect ID 0. It is not a terminator. The byte
length comes from the paired subtraction:

```text
stored-length = end-offset[id] - start-offset[id]
```

### Sample bank

`EffectSampleData` begins at `$343CA`. The 18 accepted intervals occupy
`$343CA..$481F8`, end exclusive, for 81,454 stored bytes.

The hardware length calculation programs 81,444 bytes in total. Five effects
omit two nonzero tail bytes each because the length arithmetic rounds down to
a multiple of four bytes. Those ten bytes are stored sample tails, not zero
padding.

See [`effect-samples.json`](effect-samples.json) for all intervals, request
sites, and programmed lengths.

## Music data

### Voice state

The area beginning at `MusicChannel0State` at `$D5D4` contains four mutable
62-byte records and ten bootstrap bytes. The records start at:

```text
$D5D4  voice 0
$D612  voice 1
$D650  voice 2
$D68E  voice 3
```

The stride is `$3E`, not `$40`. The whole state/bootstrap span stops before
`MusicChannel1PatternList` at `$D6D6`. Record boundaries come from fixed field
offsets; there is no sentinel.

### Four pattern-order lists

Each voice has a longword pointer list:

| Voice | Start | Nonzero pointers | Zero terminator | Stored trailer `1` |
|---:|---:|---:|---:|---:|
| 1 | `$D6D6` | 237 | `$DA8A` | `$DA8E` |
| 0 | `$DA92` | 245 | `$DE66` | `$DE6A` |
| 2 | `$DE6E` | 163 | `$E0FA` | `$E0FE` |
| 3 | `$E102` | 403 | `$E74E` | `$E752` |

The zero longword ends and restarts that voice's list. The following longword
value 1 is stored trailer data and is not consumed by the decoded restart path.
It must not be counted as another pointer or described as the terminator.

### Event bank

The physical event bank occupies `$E756..$F886`, end exclusive: 4,400 bytes
parsed as 1,054 command or note records. The four pattern lists reference 79
entry points whose views cover 1,030 records. Seven additional terminated
fragments contain 24 records outside those initial-list views.

Command word `$0008` advances to the next pattern-list pointer. It ends one
pattern view. It does not terminate the physical bank. Commands `$0004` and
`$000C` carry longword pointers to descriptors and envelopes respectively;
those pointer bytes remain data, not 68000 instructions.

### Instrument descriptors

The descriptor area occupies `$F886..$F964`, end exclusive, and contains 18
records. Fifteen are referenced by initial-list pattern views and three are
stored outside those views.

- Mode 0 records use 8 bytes: mode, sample address, word length.
- Mode 1 records use 14 bytes: mode, attack address/length, loop
  address/length.

There is no descriptor-bank sentinel. A command pointer locates a record and
the mode field determines its size.

### Volume envelopes

The envelope area occupies `$FA06..$FAF4`, end exclusive: 238 bytes parsed as
26 word streams. Eighteen are referenced by initial-list views and eight are
stored outside those views.

`$00FF` is a hold marker. When the next word is `$00FF`, the cursor retains the
preceding volume value. The marker ends one envelope stream, not the whole
envelope bank.

Detailed event, descriptor, envelope, and state records are in
[`music-layout.json`](music-layout.json) and [`music-data.json`](music-data.json).

## Compact address index

| Category | Label | Address | Stored shape |
|---|---|---:|---|
| Movement | `FighterPoseEdgeSpans` | `$98A2` | 80 span bytes + 6 thresholds |
| Movement | `FighterMoveStartOffsets` | `$9E0A` | 42 boundaries for 41 moves |
| Movement | three animation streams | `$9E34` | 244 bytes each |
| Pose art | `FighterPoseOffsets` | `$48220` | 96 relative longwords |
| Pose art | `FighterPose00Packets` | `$4A1A0` | packet bank to `$57810` |
| Contact | `AttackPoseIds` | `$74B0` | ten-row parallel family |
| Contact | `TargetShapeContactXOffsets` | `$758D` | 36 by 6 + one pad |
| Fonts | `PlanarTextColorMasks` | `$8E1E` | 16 by four words |
| Fonts | `Font8x8Rows` | `$8E9E` | 64 by eight bytes |
| Fonts | `Font8x5Rows` | `$909E` | 48 by five bytes |
| Messages | `AuxiliaryMessagePointers` | `$200E` | 41 longwords |
| Messages | `SceneMessagePointers` | `$8926` | 42 longwords |
| Samples | `SoundTriggerPoseIds` | `$145C` | eight arrays by 17 bytes |
| Samples | `EffectSampleStartOffsets` | `$342CA` | 32 longwords |
| Samples | `EffectSampleData` | `$343CA` | 81,454 bytes |
| Music | `MusicChannel0State` | `$D5D4` | four 62-byte records + 10 |
| Music | four pattern lists | `$D6D6` | 1,048 nonzero pointers total |
| Music | `MusicUnlistedPatternE756` | `$E756` | 4,400 event bytes |
| Music | `MusicInstrumentDescriptorF886` | `$F886` | 18 variable records |
| Music | `MusicEnvelopeFA06` | `$FA06` | 26 word streams |

The JSON catalog contains all 31 entries and the exact exclusive end of every
cataloged range.
