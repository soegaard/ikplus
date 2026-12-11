# Runtime state layout

The mutable state near the start of the image is not one large C-style
structure. It is a sequence of small scalars, parallel arrays and temporary
work areas. The original code often indexes a label as an array even when the
assembly declaration uses `DS.W` or `DS.L` only to reserve the required bytes.

This chapter describes the maintained layout used by the annotated source. It
does not turn unnamed bytes into fields or claim that adjacent values share one
owner.

## Three persistence regions

The low state is easiest to understand as three address regions.

| Range | Meaning |
| --- | --- |
| `$0608..$064F` | Global and machine-facing state outside the ordinary session clear |
| `$0650..$098B` | The 828-byte session state block cleared for a new game session |
| `$098E..$0ABF` | Six 51-byte high-score arrays, initialized by cold startup |

The bytes `$098C..$098D` are not named as part of the high-score arrays. The
session clear ends at `$098B`; the first high-score array begins at `$098E`.

A declaration such as `DS.L 3` states how much storage is reserved. It does not
by itself prove three longword fields. For example, known code increments only
the byte at `ActiveVBlankCounter` (`$07E0`); the following bytes remain unnamed.

## Global state below `$0650`

The first group contains values that survive the ordinary new-session clear:

- VBlank timing and human-player configuration;
- keyboard command delay and fight-speed selection;
- music and sampled-effect enable switches;
- display suppression and startup disk status;
- mutable Copper palette words;
- music volume, language and title options;
- framebuffer, restore-list and VBlank drawing pointers;
- the saved foreground PC and the startup signature.

These values have dedicated reset paths where required. Their location below
`SessionStateBlock` is why the session clear does not reset them automatically.

`TimingAdjustment` is intentionally named by its observed uses rather than as a
PAL/NTSC selector. Startup clears it. Pacing adds it to an index modulo 256, the
speed badge subtracts it, and the music service checks whether it is nonzero.

## Shared scratch and scalar selectors

The start of the session block contains several scratch bytes. `$0652..$0654`
are reused by unrelated services as counters, indexes, masks and intermediate
values. They do not have one persistent meaning.

The values at `$0678..$067C` are small selectors:

- `GameMode` selects the foreground service;
- `SequenceFighterSlot` identifies a scripted slot;
- `CurrentFighterSlot` identifies the slot being updated;
- `ActingFighterSlot` identifies the actor in the current calculation;
- `SharedScanIndex` is reused by several bounded loops.

A reader should follow the current routine rather than infer ownership from
adjacent addresses.

## Fighter state uses parallel arrays

Most fighter state is stored as separate three-byte arrays indexed by slot
0, 1 or 2. The first visible arrays are:

```text
FighterPoseIds       three pose IDs
FighterXPositions    three coarse X values, two pixels per unit
FighterFacings       three normal/mirrored selectors
```

Later arrays hold requested moves, animation cursors, active moves, hold state,
reverse state, hit class, recovery state, threat phase and frame flags. These
are not three large fighter records.

Move IDs, stream cursors, pose IDs, frame flags and contact-shape IDs are
separate domains. Their arrays may be updated in the same routine without
becoming interchangeable values.

## Pair and contact work areas

`$0686..$0690` is temporary state for one fighter-pair classification. It holds
the other slot, absolute and quarter distance, geometry, reference X values and
the two selected slots.

`$0835..$0841` is temporary state for one contact calculation: target shape,
horizontal delta, facing pair, width and attacker/target contact positions.
The pending point and score values that follow are separate award state.

The contact pass also has three-byte arrays for target hit class, attacker-hit
markers, saved hold counts and hit-feedback presentation. These values explain
why a nearby byte may belong to contact control without being part of the
geometry calculation itself.

## Round points and numerical scores

Round points are three ordinary bytes at `$07D2..$07D4`.

Numerical scores are three independent three-byte packed-BCD totals:

```text
high pair     hundred-thousands / ten-thousands
middle pair   thousands / hundreds
low pair      tens / units
```

`FightTimeBcd` is another packed-BCD byte. Round points, numerical score,
floating award graphics and the high-score table use related information but
are different data structures.

## Bonus-object arrays

Ball and bomb modes share ten-slot parallel arrays for motion and drawing.
Position and velocity use split 8.8 components stored in separate byte arrays:

```text
Y fraction       Y integer
VY fraction      VY integer
X fraction       X integer
VX integer       VX fraction
```

They are not adjacent 16-bit fields. The integer X unit is two pixels. Drawing
uses `Yinteger + 96`.

Bomb mode adds five more ten-byte arrays for handler state, fuse phase, fuse
wait, explosion cursor and fragment graphic. It also uses two arrays of ten
longword pointers for previous framebuffer bases and shadow locations.

## Message and UI state

Scene-message state is split into several groups:

- request and redraw cache near `$0691`;
- panel width, visibility and columns at `$0872`;
- three occupied-span arrays and the selected free run at `$0876`;
- interpreter offset, line, column and glyph at `$0881`;
- saved-line and decoration arrays at `$0888`;
- the 40-byte occupancy map at `$0904`.

All message columns use the 40-column text grid unless a routine explicitly
converts them to pixel or byte positions.

Initials entry, high-score border drawing, pause state, HUD marker timers and
pose-sound state occupy nearby bytes, but remain separate services. Adjacency
is not evidence of a shared record.

## Title and keyboard state

The words at `$095E..$0975` belong to the title stage service. They track stage
index, requests, timers, preview state and help-color rotation.

Keyboard state follows:

- `PackedRecentKeyHistory` is the four-byte command signature;
- `PreviousRawKeyboardEvent` reserves twelve bytes;
- `RecentKeyHistory` is a five-byte history;
- the command packer omits the fifth history byte.

All of these lie inside the ordinary session clear.

## High-score arrays

The high-score table consists of six parallel 51-byte arrays:

1. high score byte;
2. low score byte;
3. candidate marker;
4. first initial glyph;
5. second initial glyph;
6. third initial glyph.

Rows 0..49 are displayed. Row 50 is insertion workspace. Stored scores omit the
final two decimal zeroes, and initials are font indexes rather than ASCII.
Sorting must move the same row in all six arrays.

Cold startup fills all 306 bytes. The ordinary session clear does not reach
these arrays.

## Reading rule

When reading this state block:

1. use the label and the actual operand width;
2. check whether the code indexes the label as an array;
3. do not infer a word or longword field solely from `DS.W` or `DS.L`;
4. do not merge adjacent values from different services into one record;
5. keep unnamed bytes unnamed until a dedicated reader or writer establishes a
   narrower contract.
