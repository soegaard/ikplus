# Startup, interrupts and frame publication

This chapter explains how the loaded game takes control of the machine, how
interrupts cooperate with foreground code, and how a completed fight frame
becomes the displayed frame.

The important distinction is:

```text
foreground code draws and changes RAM pointers
VBlank writes the selected display pointer to hardware
Copper changes colors and schedules sampled-sound stages
```

These operations are related, but they are not one atomic step.

## 1. Cold start, warm start and restart

The loaded image begins at `RetailImageEntry` (`$0600`). It jumps to
`InitializeColdStart`, which clears `StartupInitializedSignature` and enters
supervisor startup through `TRAP #0`.

`EnterSupervisorStartup` stores `InitializeGameMachine` in vector `$80` and
executes the trap. The trap target replaces A7 with `$500`; it does not return
through the original trap frame.

`InitializeGameMachine` always:

1. selects supervisor stack `$500`;
2. sets CPU interrupt mask 7;
3. loads black palettes;
4. disables game DMA and custom interrupts; and
5. clears `TimingAdjustment`.

It then checks signature `$01010202` at `$64C`.

- If the signature is absent, startup performs one-time work: restart vectors,
  the retail disk check, mirrored fighter artwork, scenery preparation, packed
  artwork conversion, interrupt vectors and default high scores.
- If the signature is present, startup skips that one-time block.

Both paths reach `ResetSessionState`, enable the display and interrupts, select
title mode and enter the title.

`RestartGame` is different. It does not repeat machine preparation. It resets
fight/session state, starts a new fight, requests sound `$0F` and enters the
mode dispatcher. It is also the destination used by early CPU exception
vectors and the VBlank restart mechanism.

## 2. Interrupt ownership

`InstallGameInterruptVectors` installs these main entries:

| CPU level | Entry | Purpose |
| --- | --- | --- |
| 3 | `DispatchLevel3Interrupt` | Copper or vertical blank |
| 4 | `Audio3SampleInterrupt` | sampled-effect completion |
| 1, 2, 5, 6, 7 | `AcknowledgeOtherInterrupt` | acknowledge and return |

Level 3 tests the live Copper request before the vertical-blank request.
The selected handler saves its own registers.

`EnableGameDisplayAndInterrupts` enables master/bitplane/Copper DMA and
master/Copper/VBlank interrupts. The final `SR=$2000` lowers the CPU interrupt
mask. An eligible interrupt may therefore occur before the following `RTS`.

`DisableGameDmaAndInterrupts` writes `$7FFF` to `INTENA`, `INTREQ` and
`DMACON`. It does not change SR or restore a previous machine state.

## 3. VBlank service order

`GameVBlankInterrupt` saves D0-D7/A0-A6 and acknowledges vertical blank. It
sets `InVBlankService`, increments `MasterVBlankTick`, and then runs the early
services in this order:

1. promote one pending sampled effect;
2. step the music voices;
3. write the selected display bitplane pointers;
4. save the selected display-buffer pointer;
5. patch mutable Copper color words; and
6. poll keyboard and joystick hardware.

A sampled effect requested later during the same VBlank cannot be promoted by
step 1 of that already-running service.

After the early services, the path depends on state:

- `ScreenUpdatesSuppressed != 0`: install the plain Copper list, load black
  colors and return.
- restart requested: build a new exception frame and enter `RestartGame`.
- title mode: run one title VBlank stage.
- ordinary active mode: update eligible counters, scenery, feedback timers,
  bonus objects and the fight clock.

The title path is selected before the later active-service suppression/freeze
gates. Therefore not every counter stops under the same condition.

## 4. Freeze and restart use the exception frame

The normal mode-6 pause screen is ordinary foreground game logic. The
`MainExecutionFrozen` mechanism is different.

On entry to freeze, VBlank reads the interrupted PC from the exception frame,
stores it in `SavedMainProgramCounter`, and replaces the frame PC with
`ParkMainExecution`. `RTE` then sends the foreground into a short NOP/branch
loop while interrupts continue.

When the freeze flag clears, a later VBlank writes the saved PC back to the
exception frame. The saved SR is not replaced.

An accepted restart does not resume the old context. VBlank sets A7 to `$500`,
pushes PC `$0AD4` and SR `$2000`, then executes `RTE`. This abandons the old
call and interrupt stack and enters `RestartGame`.

## 5. Copper lists and display pointers

The main scene Copper list is data interpreted by the Amiga Copper. It:

- begins with four literal bitplane pointers;
- changes palette values at selected raster lines;
- requests three Copper interrupts for sampled-sound staging; and
- ends with `$FFFF,$FFFE`.

VBlank calls `WriteDisplayBitplanePointers`, which writes four hardware
pointers from `DisplayFramebufferPtr`:

```text
plane 1 = base +   0
plane 2 = base +  40
plane 3 = base +  80
plane 4 = base + 120
```

With both plane modulos set to 120, the four interleaved planes use 160 bytes
per display scanline.

`RefreshSceneCopperColors` does not write the complete hardware palette. It
patches six value words inside the main Copper list. The Copper uses those
words on a later pass.

The plain display list keeps the display geometry and three sound-effect
interrupt requests but performs no color-register moves. Callers load the
black palette when needed.

## 6. Fight frame pacing and publication

`WaitAndSwapFightFrame` uses `FightSpeedSelection + TimingAdjustment` as a
byte index into six pacing thresholds. It waits until `FrameVBlankCounter` is
strictly greater than the selected threshold.

`PublishFightFrame` is an alternate entry that skips this pacing wait. Both
entries still wait for raster lines 210 through 250 before exchanging the RAM
pointer set.

Publication then:

1. resets `FrameVBlankCounter`;
2. clears `ScreenUpdatesSuppressed`;
3. toggles `BufferSetOffset` between 0 and 4;
4. selects the next drawing framebuffer;
5. resets the matching restore-list cursor;
6. selects the completed display framebuffer;
7. selects collision-mask read buffers; and
8. selects collision-mask write buffers.

These are ordered RAM stores. No local interrupt mask makes them one atomic
transaction. VBlank later reads `DisplayFramebufferPtr` and programs the
hardware bitplane pointers.

The pointer table contains seven pairs of absolute addresses: draw screen,
restore list, display screen, two read masks and two write masks.

## 7. Waiting helpers

`WaitVBlankTicks` watches the low byte `MasterVBlankTick`. A requested count
of zero still waits for one observed change because the count is tested after
the first change. Several missed increments can appear as one change, and a
full 256-step wrap can appear unchanged.

`WaitForRasterRange` polls the nine-bit vertical beam position until:

```text
D0.W <= vertical_position <= D1.W
```

The range is inclusive. There is no timeout, and a reversed range is not a
wraparound interval.

## 8. Terms to keep separate

- **VBlank** is a hardware interrupt service.
- **Foreground update** is work done by the active game-mode routine.
- **Frame publication** exchanges RAM pointers after drawing.
- **Hardware display update** occurs when VBlank writes bitplane pointers.
- **Copper pass** changes registers while the beam moves down the screen.

Calling all of these a “frame” hides important ordering rules.
