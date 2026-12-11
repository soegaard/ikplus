# Copper display programs and palette changes

The Amiga Copper is a small processor that writes custom-chip registers while
the video beam moves down the screen. IK+ stores three Copper programs in the
retail image.

This chapter explains what those programs contain, how the CPU selects them,
and which words the CPU changes at runtime.

## Three different Copper programs

| Program | Address range | Main purpose |
| --- | --- | --- |
| `SceneCopperList` | `$0BF0..$0E73` | Main game scene, raster palette changes and three audio requests |
| `PlainDisplayCopperList` | `$0E74..$0EBB` | Four-plane display and three audio requests, but no palette writes |
| `TitleWipeCopperList` | `$2D3C..$2E8F` | Moving title colour bands, with no audio requests |

The stored sizes and record counts are:

| Program | Bytes | MOVE records | Ordinary WAIT records | End wait |
| --- | ---: | ---: | ---: | ---: |
| Scene | 644 | 115 | 45 | 1 |
| Plain | 72 | 14 | 3 | 1 |
| Title wipe | 340 | 75 | 9 | 1 |

These ranges are Copper data. They are not 68000 instructions.

## MOVE and WAIT records

Each Copper record is two 16-bit words.

A MOVE record stores:

```text
custom-register offset
value
```

For example:

```asm
        DC.W    color+$02,$0CCC
```

writes the 12-bit RGB value `$CCC` to `COLOR01` when the Copper reaches that
record.

The ordinary waits in these lists have this form:

```text
$yy01,$FF00
```

They wait until the vertical beam reaches line `$yy`. The mask ignores the
horizontal position and does not wait for the Blitter.

The pair:

```text
$FFFF,$FFFE
```

is the Copper end wait. It keeps the Copper at the end of the program until
the list is restarted.

## Four interleaved bitplanes

All three lists begin by selecting four bitplanes. The planes are separated
by 40 bytes:

```text
plane 0 = base +   0
plane 1 = base +  40
plane 2 = base +  80
plane 3 = base + 120
```

`BPL1MOD` and `BPL2MOD` are both 120. After reading forty bytes from one plane,
the display hardware skips the other three plane spans before reading the next
row from that plane. Together the four planes occupy 160 bytes per scanline.

The scene list stores initial pointers for base `$78000`. The plain and title
wipe lists store initial pointers for base `$70000`.

Those values are not the whole display-buffer story. During VBlank,
`WriteDisplayBitplanePointers` writes the four live hardware pointers directly
from `DisplayFramebufferPtr`. A CPU pointer update can therefore replace the
literal pointers that the selected Copper list wrote earlier.

## Main scene schedule

`SceneCopperList` divides the display into several raster regions.

- After line `$21`, it loads `COLOR01..COLOR15` for the top scene.
- After line `$43`, it loads another complete palette for the upper scene.
- Between lines `$45` and `$A7`, smaller groups build colour gradients.
- After line `$A7`, it loads the lower-scene palette used around the fighters.
- After line `$F4`, it changes `COLOR15` and clears `COLOR01`, `COLOR05` and
  `COLOR07` before the end wait.

`COLOR00` is not written by the first two full scene-palette groups.

The detailed stored schedule is shown in
[the Copper palette chart](copper-palette-schedule.svg). The chart describes
the stored list. Runtime patching can change six marked value words.

## Copper requests and sampled sound

The scene and plain lists both request three Copper interrupts:

| Raster line | Scene request | Plain-list request |
| ---: | --- | --- |
| `$43` | `SceneCopperAudioRequest0` | `PlainCopperAudioRequest0` |
| `$57` | `SceneCopperAudioRequest1` | `PlainCopperAudioRequest1` |
| `$6B` | `SceneCopperAudioRequest2` | `PlainCopperAudioRequest2` |

Each request writes `INTREQ=$8010`. The level-3 interrupt handler uses the
three requests as stages of sampled-sound channel ownership. The Copper does
not program the sample pointer, period or volume directly.

`TitleWipeCopperList` contains no `INTREQ` records. Selecting it changes the
remaining Copper schedule and removes these three requests until another list
is selected.

## Six mutable scene-colour words

`RefreshSceneCopperColors` changes six value words inside `SceneCopperList`:

| Target word | Copper register and region | Source state |
| --- | --- | --- |
| `SceneCopperAccentColorWord` | `COLOR10` after line `$81` | one of four accent words |
| `SceneCopperFighter0BeltColorWord` | lower `COLOR12` | `Fighter0BeltColor` |
| `SceneCopperFighter1BeltColorWord` | lower `COLOR13` | `Fighter1BeltColor` |
| `SceneCopperLowerColor09Word` | lower `COLOR09` | `LowerSceneColor09` |
| `SceneCopperLowerColor01Word` | lower `COLOR01` | `LowerSceneColor01` |
| `SceneCopperLateColor15Word` | `COLOR15` after line `$F4` | `LateRasterColor15` |

These stores change RAM words in the Copper program. They do not write the
hardware colour registers directly. The new values become visible when the
Copper later executes those MOVE records.

`SceneAccentColorOffset` is used as a byte offset into four words:

```text
offset 0 → $0C68
offset 2 → $026E
offset 4 → $0E86
offset 6 → $04AE
```

The patch routine does not mask or check that offset locally.

The VBlank service calls `RefreshSceneCopperColors` before it processes the
keyboard commands. A colour-state change made later in the same VBlank is not
copied into the list by that already-completed refresh.

## The plain list is not a black-screen command

`PlainDisplayCopperList` contains:

- four bitplane pointers for `$70000`;
- `BPLCON0`, `DIWSTRT` and `DIWSTOP` writes;
- three audio interrupt requests;
- the end wait.

It contains no palette writes. A path that needs a black display also copies
`TitleBlackPalette` into the hardware colour registers through the CPU.

This distinction matters in title mode: VBlank selects the plain list, then
the title service can publish a changing CPU palette.

## Selecting and restarting a list

The CPU selects a Copper program by writing its address to `COP1LC`. Some paths
then read `COPJMP1`, which restarts the Copper immediately at that list.

| Path | Selected list | Immediate `COPJMP1` read |
| --- | --- | --- |
| Display initialization | Scene | yes |
| Suppressed display | Plain | yes |
| Title restart | Plain | yes |
| Ordinary title VBlank | Plain | yes |
| Ordinary active VBlank | Scene | no |
| Title wipe stage | Title wipe | yes |

The active VBlank path changes `COP1LC` without an immediate jump-strobe read.
The source records that difference; it does not assume that both paths take
effect at the same point in the raster.

## Moving title bands

`TitleWipeCopperList` uses four planes at `$70000` and nine mutable wait words.
The first eight waits each introduce a `COLOR00..COLOR07` palette band. The
ninth wait has no palette MOVE after it before the end wait.

`UpdateTitleWipeCopperWaits` derives the waits from
`TitleWipeRasterOffset`. It first writes `offset+$34` to the first wait slot,
then immediately replaces that value with `offset+$35`. The final stored lines
are therefore:

```text
offset+$35, offset+$36, ... , offset+$3D
```

The arithmetic is 16-bit word arithmetic. The routine changes only the first
word of each WAIT record; the `$FF00` masks stay fixed.

## What this chapter does not claim

- It does not model cycle-exact CPU/Copper races.
- It does not claim that a stored palette is the palette seen in every frame.
- It does not convert Amiga RGB nibbles to a specific monitor colour response.
- It does not infer a black screen from the plain list alone.
- It does not treat Copper data as 68000 code.

For the exact record-by-record extraction, CPU selection sites and patch
addresses, see [display-copper.md](display-copper.md) and
[display-copper.json](display-copper.json).
