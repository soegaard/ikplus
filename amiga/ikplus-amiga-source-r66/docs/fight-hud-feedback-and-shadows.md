# Fight HUD, feedback, belts and floor shadows

This chapter explains four presentation systems used during ordinary fighting:

```text
fight state  -> top HUD
accepted hit -> reaction marks, award image and optional burst
score        -> belt name and lower-scene fighter color
visible pose -> floor-shadow mask
```

These systems display state that was decided elsewhere. They do not decide
whether an attack reaches its target. The normal contact test is described in
[fighter contact, hit reactions and scoring](fighter-contact-and-scoring.md).

## 1. Top fight HUD

`DrawRoundStatusHud` draws the round number, a five-character status label and
the two-digit clock into both fixed framebuffers.

Round and time are packed BCD bytes. Each nibble is drawn as one decimal digit.
The round number keeps its leading zero. The status label is selected as follows:

| Condition | Text | Color |
| --- | --- | --- |
| ordinary fight | `TIME=` | 6 |
| no human fighters | `DEMO ` | 3 |
| pause mode | `PAUSE` | alternates `$0F` / `$05` |

The pause color uses bit 4 of `MasterVBlankTick`. It has a different clock from
the low-time warning.

During mode 1, a packed-BCD time below `$06` flashes between colors 1 and 7.
The selector is `(RenderFrameCounter >> 2) AND 1`. Other modes and larger time
values use color 6. This flash changes only the drawn digits; it does not modify
the stored fight clock.

The speed badge uses one of five artwork pointers. Its index is
`FightSpeedSelection - TimingAdjustment`. Known play supplies values 0..4, but
the drawing routine has no local bounds check.

Two human-player markers have short blink counters. The service visits slots 1
and 0, skips nonhuman slots, decrements a nonzero counter and then uses bit 2 to
choose active or inactive art. Both fixed framebuffers receive the same choice.

## 2. Hit feedback overlays

The fighter body and floor shadow are drawn first. Selected reaction poses can
then receive three independent overlays.

### Reaction marks

`DrawHitReactionEffect` requires a nonzero hit-recovery timer. It advances a
five-step phase and accepts only poses `$27`, `$2B` and `$2F`. Facing selects
one of two rows for each pose. Signed X offsets and screen-row Y values place
two 16-pixel strips, twelve rows high.

The phase is incremented before it is used and wraps at five. Contact setup does
not reset this phase here.

### Floating score award

A separate target timer enables one of six images:

```text
100  200  400  500  800  1000
```

The selector chooses the image, the attacker slot chooses its color band, and
target-indexed X/Y arrays choose the position. This image is visual feedback.
The packed-BCD numerical score was already updated by the scoring routine.

### Optional hit burst

Bit 7 of a reaction descriptor enables another overlay. It is drawn only for
visible poses `$28..$2A`. Pose selects one of three images; a stored X position
and fixed Y=131 select the origin. This overlay does not change contact, round
points or numerical score.

## 3. Belt names and lower-scene colors

Belt rank uses the two most significant packed-BCD score bytes. The tens/units
byte is ignored. Twenty-three ordered thresholds select ranks 0..23, and exact
equality advances to the next rank.

The original comparison is signed. Valid packed-BCD words `$8000..$9999` are
therefore negative to the 68000 test and leave rank 0. The source keeps this
boundary behavior instead of replacing it with decimal arithmetic.

Each rank selects:

- one fixed eight-byte belt-name row; and
- one color word for each human fighter slot.

English and German names use separate tables. English `$3C` bytes are blank
padding for the small-font path. The last rank name is `MEGAHERO`.

`UpdateFighterBeltColors` writes RAM words later consumed by the scene Copper
list. It does not write color hardware directly. Mode 6 and computer-controlled
slots use fixed defaults. Ranks 15..23 contain literal zero color words in both
fighter tables.

## 4. Floor shadows

Floor shadows are one-bit artwork in plane 0. They are not collision masks.

The clear routine touches rows 192..199. It clears 40 bytes in plane 0, skips
the other 120 bytes of the interleaved scanline, and repeats for eight rows.
The other three planes are unchanged.

`DrawFighterFloorShadow` uses the visible pose and facing to select an 80-byte
mask: eight rows of five words. Facing zero uses the normal bank; any nonzero
facing uses the mirrored bank. The routine does not clamp a raw pose byte to the
96 declared slots.

For each row, five source words are zero-extended and rotated by the fighter's
subword phase. Normal body drawing supplies phases 0,2,..14. The low halves are
ORed into destination words 0..4; the swapped spill halves are ORed into words
1..5. This places an 80-bit mask inside a 96-bit local footprint.

The shadow painter:

- ORs into existing plane-0 pixels;
- does not clip its six-word footprint;
- creates no restoration record;
- writes no contact mask; and
- returns without drawing in mode 8.

A later filter leaves row 192 unchanged and deforms rows 193..199. Nested left
prefixes and right suffixes are shifted outward by one pixel. Their accumulated
outer displacement is 1,3,5,6,7,8,9 pixels. The central band is unchanged.
Calling the filter again applies the deformation again.

The right-half pass rereads `DrawFramebufferPtr`. Normal use expects the pointer
to remain stable, but the local routine does not enforce that condition.

## Reading order

Start with these labels in `source/ikplus.asm`:

```text
DrawRoundStatusHud
BlinkPlayerHudMarkers
DrawHitReactionEffect
DrawFloatingHitAward
DrawAdditionalHitEffect
UpdateFighterBeltColors
FindBeltRankForScore
DrawFighterFloorShadow
FilterFloorShadowEdges
```

For the decision that precedes the feedback overlays, continue with
[fighter contact, hit reactions and scoring](fighter-contact-and-scoring.md).
For the shared CPU drawing rules, see
[packed artwork, text and shared drawing](graphics-text-and-packed-art.md).
