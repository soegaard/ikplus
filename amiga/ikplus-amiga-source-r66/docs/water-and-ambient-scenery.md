# Water and ambient scenery

The ordinary scene uses one shared service for two different jobs:

```text
water service
    updates and paints shoreline, foam and sun reflection

ambient-event service
    selects and advances one event at a time
```

The service is called from the game’s normal display timing. A service call is
not automatically one displayed video frame. Some event handlers also have
their own tick gates.

## 1. Service order

`ServiceSceneryInterrupt` is a tail-jump stub. It enters
`StepWaterAndScenery`, whose `RTS` returns to the original caller.

One service call performs this order:

```text
restore previous fish mark
restore previous crawler mark
restore previous periscope mark
rebuild water phases and masks on even master ticks
paint shoreline
paint foam
paint sun reflection
dispatch the current ambient event
```

Birds and the extended visitor/leaf path use their own restore rules. The
spider rebuilds its area directly from the background.

## 2. Selective reset

`ResetSceneryState` does not clear one complete structure. It:

- installs the water-phase handler address;
- clears the water drift counters;
- initializes 21 water rows;
- clears selected event bytes and request words;
- forgets four moving-object draw addresses;
- clears sixteen landed-leaf addresses.

It retains several shared fields, including X, frame, service tick, motion,
selected site, choice, repeat count, bird bank, fish timers, periscope
body/wake fields and the landed-leaf cursor.

Forgetting an address is not the same as restoring pixels. The reset performs
no framebuffer copy.

## 3. Twenty-one water rows

Each active water row has:

- a phase byte;
- a phase-step byte;
- a primary mask byte;
- a secondary mask byte;
- a reflection-record offset word;
- a foam-offset word.

The initializer consumes 21 phase seeds. It sets every phase step to 31,
clears the 21 reflection and foam words, then writes 32 to foam words 6 and 7.
It does not clear the two mask arrays.

`AnimateWaterPhases` performs, for each row:

```text
phase = (phase + step) AND 31
oscillation = WaterOscillationTable[phase]
shape = WaterRowShapeVariants[row*12 + oscillation]
primary mask   = low-bit-run[shape]
secondary mask = high-bit-run[shape]
reflection offset = shape * 16
```

The shape domain is 0..8. Nine reflection records therefore suffice.

A slower drift runs when `WaterPhaseTick` wraps to zero. Drift changes the
stored phases after the current masks have been built, so it affects the next
water rebuild.

## 4. Water painters

### Sun reflection

The reflection painter writes 21 fixed rows in `DisplayFramebufferPtr`.
Planes 0 and 1 receive fixed values. Planes 2 and 3 receive the selected
four-longword reflection pattern. A final mask trims the last row.

### Shoreline

Eighteen fixed destinations are paired with mask indices. At each site:

```text
plane 0 &= NOT mask
plane 1  = mask
plane 2  = mask
plane 3 &= NOT mask
```

This is a direct colour operation, not a transparent sprite draw.

### Foam

The foam painter maintains eight word offsets:

- four paired marks;
- two right-bank marks;
- two left-bank marks.

It writes 24 one-byte sites in total across the two fixed framebuffers. A
mark selects a new table position only after its current mask value becomes
zero. Relocation uses water phases and `MasterVBlankTick`; no random byte is
drawn by this routine.

## 5. One active ambient event

`SceneryEventId` is masked to 0..7:

| ID | Handler |
|---:|---|
| 0 | Select a new event |
| 1 | Birds |
| 2 | Hanging spider |
| 3 | Tiny crawler |
| 4 | Jumping fish |
| 5 | Falling leaf |
| 6 | Mouth-opening visitor |
| 7 | Periscope |

The dispatcher increments `SceneryTick` before calling the selected handler.
An active handler does not run the event selector again.

When ID 0 is active, explicit requests are checked in this order:

```text
visitor → periscope → fish → birds → normal random selection
```

Bonus modes and the high-score border can block selection. A blocked call does
not consume the request word.

Normal selection has an unusual order: one random byte is consumed before the
`SceneryTick` gate. Only tick values whose `(tick AND $FD)` equals zero
continue. A later random byte chooses a basic or extended event.

## 6. Birds

Birds move on scenery ticks whose low two bits are zero. The selected site
supplies direction and endpoint. The X byte moves by one coarse unit and wraps.
Endpoint equality clears the event and restores the old five-row rectangle;
the endpoint itself is not drawn.

Four artwork banks contain four five-row masks each. X low bits choose the flap
frame. The painter:

1. restores the previous rectangle;
2. computes and saves the next destination;
3. applies horizontal edge masks;
4. applies the scene-occlusion stencil;
5. updates both fixed framebuffers.

The saved destination is written before horizontal rejection. It can therefore
name a rectangle that was not painted on that call.

## 7. Hanging spider

The spider uses a scenery-tick gate and a signed water-phase test to choose
upward or downward movement. Frame-indexed tables control vertical position
and how much of the mask is revealed.

The painter rebuilds seven rows in both fixed framebuffers from
`BackgroundBitmap` plus a one-bit mask. It does not use a saved draw address.
A blank mask row restores the complete background row. During descent, the
small top row can remain as the visible thread; ascent removes it.

## 8. Tiny crawler

Every fourth scenery tick advances a twelve-pose cycle. When the cycle wraps,
X moves by three. Other service calls still draw the current pose.

The crawler draws four rows but its cleanup restores five rows. This matches
the stored fifth row, which is zero. Reaching or passing the selected endpoint
clears the event and skips the draw.

## 9. Jumping fish

Fish initialization uses two random samples. They are two separate random samples:

- one bit selects period 3 or 4;
- the second byte selects one of sixteen sites, direction and optional repeats.

The phase and tick bytes are not cleared by initialization. Signed byte
comparisons advance a twenty-pose cycle. At a cycle boundary, a remaining
repeat moves X by eight and returns without drawing. Otherwise the event ends.

The painter draws fourteen rows from one of two directional prepared sheets.
The shared cleanup restores fifteen rows.

## 10. Falling leaves

A leaf chooses one of sixteen starting sites with a signed word drift. Drift is
applied on every service call. Selected master ticks also advance Y and sample
a landing threshold.

A moving leaf has one saved address and is restored in both fixed buffers.
Landed leaves use a separate sixteen-address ring. Reusing a ring slot draws
the new leaf, erases the old mark in that slot, and then stores the new address.

## 11. Visitor

The visitor has four paths and separate ten-entry left/right frame lists.
Frame animation and horizontal movement use two separate reads of
`MasterVBlankTick`.

Reaching a path endpoint advances the path and returns without drawing that
endpoint. Stored signed X in `[34,340)` enables the row-stepped scene stencil.
Other X values use the painter without that stencil mode.

The name “visitor” is descriptive. It is not recovered author terminology.

## 12. Periscope

The periscope selects one of eight scripts and one of eight positions with two
separate random samples.

Script tokens can:

- end the event with `$FF`;
- load a hold count from a high-bit token;
- select a body frame from the low five bits.

A hold skips script decoding but does not stop wake timing or drawing. The wake
has seven frames and a separate delay. The body address is saved before the
wake is drawn because the shared painter updates `LastSpriteDrawAddress`.
Cleanup restores one twelve-row rectangle covering both body and wake.

## 13. Scene-occlusion stencil

`SceneryScreenStencil` is intentionally defined at address `$1A324`, inside
the final `CLR.L`/`RTS` bytes of the periscope-restore helper. The main bitmap
starts at `$1A328`.

This overlapping label is part of the original address layout. It must not be
moved to instruction start `$1A320`.
