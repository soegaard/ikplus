# Startup, keyboard service and graphics restoration

R17's [display-enable and startup-retention audit](machine-ownership.md)
adds the complete ordered local write sequence, both bitplane publications,
exact set/clear command relations and selected cold/warm state decisions.

This chapter covers the services newly named in
[program-services.cnf](../disassembly/annotations/program-services.cnf) and
[graphics-services.cnf](../disassembly/annotations/graphics-services.cnf).
The preserved opcodes in [ikplus.asm](../source/ikplus.asm) are the evidence
for the addresses and calling relationships below. Addresses are runtime
addresses; subtract `$600` for a byte offset in the unpacked image.
The R6 [keyboard-command guide](keyboard-commands.md) extends this original
R3 overview with physical key mappings, exact history signatures and the
service's ordering and caller-register contracts. The R7
[exception-transfer audit](exception-transfers.md) follows vector stores,
exception frames, rewritten returns and the conditional instruction writes
that ordinary call indexes cannot describe.
R9's [timing audit](frame-timing.md) separates early VBlank services, later
timer gates, polling waits and ordered foreground buffer publication.
R10's [input-sampling audit](input-sampling.md) specifies the keyboard gate,
joystick bit convention, port-to-player order and unconditional handshake
tail. The [artwork-preparation audit](artwork-preparation.md) follows the
two graphics guards, row conversion and generated mirror bank.
R14's [floor-shadow contracts](floor-shadow-contracts.md) trace the complete
shadow painters, clears and both unrolled filter halves, including the
separate framebuffer-pointer observations.

## Startup and restart are distinct paths

| Address | Entry | Role |
| --- | --- | --- |
| `$0600` | `RetailImageEntry` | Initial NOP/JMP into the loaded image |
| `$0AC0` | `InitializeColdStart` | Clear the persistent initialization signature and transfer to startup |
| `$0ACA` | `EnterTitleThenGameLoop` | Call the title sequence, then enter mode dispatch |
| `$0AD4` | `RestartGame` | Prepare fresh fight state and transfer to the mode loop |
| `$0B16` | `InstallRestartExceptionVectors` | Fill fourteen CPU exception vectors with the restart address |
| `$17A0` | `EnterSupervisorStartup` | Install the TRAP-zero vector and execute `TRAP #0` |
| `$17B8` | `InitializeGameMachine` | Initialize hardware, derived graphics and persistent tables |
| `$18C2` | `ResetSessionState` | Internal common tail for cold and warm startup |

The first entry jumps to `$AC0`, which clears the longword at `$64C`.
Startup at `$17A0` writes `$17B8` into vector `$80` and executes a trap.
The destination sets `A7=$500` and `SR=$2700`, then disables game DMA and
interrupts. The encoded instruction at `$17B6` is `TRAP #0`, despite the
historical vector equate spelling `TRAP_01`. The manual pushes at
`$17A2/$17A4` are not consumed by an `RTE`; startup abandons the trap frame
when it replaces the supervisor stack. The earlier load of `$500` at
`$17A8` writes A0, not A7, and is immediately replaced by the vector-target
LEA. This is a non-returning transfer to supervisor-mode initialization.

The signature `$01010202` at `$64C` controls one-time work. That work
includes exception and interrupt vectors, mirrored fighter graphics,
background preparation, and initial high-score contents. The initial
three-character names at `$16F2` are converted to font indices by subtracting
`$30`; their columns are stored 51 bytes apart. The common tail at `$18C2`
resets player/session state, enables music, selects title mode 8 and enables
the display and interrupt system. The [high-score chapter](text-highscores.md)
explains the parallel arrays in detail.

`RestartGame` has a different purpose. If it is entered while mode 8 is
active, it suppresses screen updates and calls the scene setup routine at
`$1CD6`. It then clears the mode and timing state, chooses speed 2, calls
`StartFightGame`, and requests sound ID `$0F` before entering the mode loop.
It does not return to a caller. Its address is also installed in the early
CPU exception vectors `$08..$3C` and used by a VBlank restart path.
The exception-vector entry itself neither executes `RTE` to resume the
fault nor resets A7. The VBlank restart path instead explicitly replaces
the stack and constructs a new exception frame, as described below.

The one-time startup disk check at `$180A` also inherits `SR=$2700`.
Although it installs a level-1 completion handler and enables the custom
disk interrupt source, it does not lower the CPU mask. Its bounded poll
can expire while DMA operates. The temporary vector is replaced before
startup finally writes `SR=$2000` at `$1A26`; installation does not prove
that the disk interrupt handler executes on this call.

The restart's `ClearAndInitializeGameState` call clears exactly 828 bytes
in `[$650,$98C)`, including the restart request and five key-history bytes.
Fields below `$650` are outside that clear. In particular, the auxiliary
warning counter at `$628` survives an ordinary F1/F2 game restart. Cold or
warm startup instead reaches `ResetSessionState`, which clears that counter
at `$18DE` even when the signature skips one-time initialization.

## Display setup and a freeze implemented through the exception frame

`WriteDisplayBitplanePointers` (`$0EF4`) takes the selected display-buffer
pointer at `$634` and programs four plane addresses separated by 40 bytes.
`InitializePlayfieldDisplay` (`$0F24`) initially chooses `$78000`, selects
the Copper list at `$BF0`, programs the display/fetch window, and sets the
plane modulos to 120. Thus four 40-byte planes share each 160-byte scanline.
The memory is already addressed by the game; these routines do not allocate
screen buffers.

`RefreshSceneCopperColors` (`$0EC4`) updates color **data words inside the
Copper list**. It selects one of four words at `$EBC` using an even byte
offset in `$613`, then updates that value and five other color locations.
This separates mutable palette parameters from the packed background art.

The loop at `ParkMainExecution` (`$0F8A`) is only `NOP` followed by a
backward branch. Its role becomes clear in VBlank:

1. The handler saves fifteen general registers, occupying 60 stack bytes.
2. The interrupted status word follows, then the interrupted PC at stack
   offset 62.
3. When `$94C` changes to frozen, the handler saves that PC at `$648` and
   replaces it with `$0F8A` (`$103E..$104A`).
4. When the flag clears, it restores the saved PC (`$1026`).

The saved SR is unchanged. Interrupts can continue while execution is
parked, and the normal mode-6 pause display remains a separate path.
Precisely, the saved PC belongs to the context VBlank interrupted: the code
does not check whether it lies in the foreground mode loop. VBlank writes
`SR=$2200`, and Copper writes `SR=$2000`, so neither video handler keeps
its original entry-level interrupt mask for its entire body. Also, the
earlier `ScreenUpdatesSuppressed` branch at `$FE2` bypasses freeze handling.

An accepted `GameRestartRequested` at `$104E` takes another path. At `$1092`
it sets A7 to `$500`, pushes PC `$AD4` at `$4FC`, then SR `$2000` at `$4FA`.
The `RTE` at `$10A2` consumes this new six-byte frame and enters `RestartGame`
with A7 back at `$500`. It abandons the old call/interrupt stack instead of
editing and restoring the old frame.

## Two later consumers of the startup disk status

The disk checker writes word `$61A`, `StartupDiskCheckFailed`, as zero on
a matching raw signature and `$FFFF` otherwise. Two later consumers have
different effects:

| Status test | Nonzero consequence |
| --- | --- |
| `$1180`, after `FightTimeBcd=$26` | Set auxiliary hold 200 and message ID 24; the writes can repeat while the time byte remains `$26` |
| `$5EB8`, during round-result recovery | Replace the pending ordinary return address with `$F8A` at `$5EC0` |

The first consumer uses sign-extended absolute-short `$FE4A` plus decimal
2000, which wraps to `$61A`. The second uses `$BE2-1480`, the same address.
The result routine continues its work before `RTS` at `$61D2` consumes the
replacement PC. That path does not preserve the old return address in
`$648` or set `MainExecutionFrozen`, so it lacks the freeze mechanism's
saved continuation.

Message ID 24 has a further conditional path inside `DrawAuxiliaryMessage`.
When its word-sized masked ID is 24 and its signed hold is at most 50,
`$1F46` writes successive longwords from `$2484`, while `$1F48` decrements
the instruction longword at `$1366`. The original `$4E7533FC` spans
`MusicServiceReturn`'s RTS and the next routine's first opcode. D0.W is
`$0060`, but its upper word remains inherited in the full longword stores.
The caller tests and interrupt-driven hold updates prevent assigning one
universal elapsed-time trigger. The
[exception-transfer audit](exception-transfers.md) records all gates and
destinations; no particular crash, restart or final screen is inferred.

## Global keyboard commands

`ServiceKeyboardCommands` at `$667A` runs inside VBlank. It consumes the
translated press/release history at `$986`, rather than directly reading
ASCII text. `PackRecentKeyHistory` at `$6A4C` builds a longword at `$976`
from four history bytes, with the newest byte in the least-significant
position. That helper clobbers `D0` and preserves `A1`.
For translated events whose bit 7 is clear, the sampler copies history
offsets 0..3 to offsets 1..4 before replacing offset 0. Releases and unmapped
`$FF` results replace the newest byte without shifting. The packer uses
four of those five stored bytes.

The service contains global speed, color, music/effect, start/freeze and
novelty-command paths. It is separate from `TranslatePlayerJoystickCommands`,
which writes fighter move requests. Some commands are gated by game mode,
tick count or recent key sequences. For example, the keyboard service in
bonus modes 5 and 7 is skipped when the low bit of `MasterVBlankTick` is
clear. That parity test precedes freeze/unfreeze processing, which in turn
precedes the three-call command delay. The ordinary F1/F2 path requires a
zero-extended master-tick low byte of at least 25. An earlier consumed
command reaches the no-human joystick-start fallback without that tick
test; the fallback tests the human flags rather than requiring title mode.

Representative decoded actions are:

| Instruction | Physical key position | Action |
| --- | --- | --- |
| `$672C` | F6..F10 | Store index 0..4 from the five-byte speed-key table at `$6674` |
| `$6742` | Keypad * or 8 | Advance the even Copper-color selector, then mask it with 6 |
| `$699C..$69B2` | F3 | Toggle music playback, calling the silence or enable helper |
| `$69C2` | F4 | Toggle the separate sound-effects enable byte |

R6 follows the 128-byte translation table and the press/release convention
to the physical key positions listed in
[keyboard-commands.md](keyboard-commands.md). Its letter names use QWERTY
positions, since national keycap legends can differ. The source retains
the original translated codes and packed values; they are not ASCII text.

The FAST history (`F-up,A-up,S-up,T-down`) matches `$A19E9F14` at `$6756`.
It calls `ServiceMusicTick` three times and falls through without directly
consuming the history or setting a permanent tempo flag. An active music
path can replace `A1` with an envelope or event cursor (`$D3F0`, `$D448`).
The keyboard routine does not restore the history pointer before its later
single-key `(A1)` tests, so those tests can read music data. Packed-signature
comparisons still use the cached longword at `$976`. This register contract
is preserved; three service calls do not prove three audible notes or an
otherwise unaffected keyboard-service return.

Auxiliary-message matching requires no current auxiliary hold and mode 1
or 3. Help selects a participant-dependent ID; otherwise exactly twenty
signatures select IDs 4..23. An accepted message normally writes 250 to
`AuxiliaryMessageTicks`, selects speed 2 and consumes the key. The timer
decrements at `$11D8` only in mode 1 while slot 0's active move differs from
`$1C`, after the suppression/freeze gates. The stored count is therefore
not a universal 250-VBlank display duration.

Only message IDs 5 and 6 add one to the warning counter at `$628`. A signed
result greater than one enters warm startup before setting a new message
hold. From its initialized value, the second weighted request therefore
transfers to startup. The counter survives ordinary game restart but is
cleared by that warm-start common tail, as described above. The title
signature also enters warm startup without clearing `$64C`; neither path
implies that the one-time high-score or graphics initialization runs again.

## Restore, draw and filter the floor shadows

`RestoreFrameBackground` (`$AE4A`) first calls
`RestoreFighterBackgrounds` (`$AE58`) and then clears the drawing buffer's
shadow plane. The restoration list uses the existing six-byte format:
a destination longword followed by a row/flags word. A zero destination or
zero row word ends the scan. A counter increments before its comparison
with 60, so at most **59 entries are processed**. The separate clear helper
at `$AF00` zeroes all **360 bytes**, or 60 six-byte slots. This reader limit
does not establish a checked capacity for the appenders; they check no bound
and write no following terminator. Clearing these bytes also does not reset
the append cursor. Publication resets that cursor when selecting a list.

The restoration loop maps the destination back to background image
`$2C5CA`, then copies a four-byte strip in all four planes at offsets
0, 40, 80 and 120. It can also clear corresponding collision-mask rows.
The low seven bits of the row word feed `DBF`, so the number of copied rows
is that value plus one. The source preserves this count convention.

`ClearBackgroundShadowPlane` (`$AF44`) and `ClearDrawingShadowPlane`
(`$AF52`) choose different bitmap bases, then share `$AF56`. That body
clears 40 bytes in each of eight rows, beginning at base plus 30,720 bytes
and advancing by 160. The other three planes are untouched.

`DrawFighterFloorShadow` (`$AF7E`) is called by all three fighter painters.
Its established inputs are:

| Register | Meaning |
| --- | --- |
| `D0` | Fighter pose ID, masked to a byte |
| `D1` | Normal/mirrored selection, masked to a byte |
| `A5` | Painter's screen anchor |
| `D7` | Horizontal bit shift |

Each shadow pose contains **80 bytes**: eight rows of five words, or
80 one-bit pixels per row. Normal and mirrored data begin at `$483A0` and
`$579A0`. The helper shifts the row words and ORs them into the flat
destination starting at `A5+15360`. With ordinary body anchors this is
plane zero; unchecked raw X anchors can cross its nominal boundary.
Five source words produce ten OR stores to six destination words per row.
The helper skips mode byte 8 before masking the pose and facing arguments;
every nonzero facing byte selects the mirror bank.

`FilterFloorShadowEdges` (`$B00A`) reshapes plane-zero rows **193–199**;
row 192 remains unchanged. Each half contains 39 ordered chains. Left
chains use `LSR` to seed `ROXL`, shifting a prefix left and repeating its
rightmost pixel. Right chains use `ASR` to seed `ROXR`, shifting a suffix
right and repeating its leftmost pixel. Every chain seeds its own extend
flag, so the incoming X flag does not affect the result.

The outermost displacements by row are 1, 3, 5, 6, 7, 8 and 9 pixels;
the untouched central widths are 96, 64, 64, 32, 32, 32 and 32 pixels.
The **333 memory rotations** comprise 186 `ROXL` and 147 `ROXR` operations.
Together with 39 memory `ASR` operations they produce 372 word stores,
covering 118 distinct words, or 236 bytes, when both pointer observations
select the same framebuffer.

The filter reads `DrawFramebufferPtr` at `$B00A` and again at `$B3FC`.
The second half therefore uses a separate pointer observation; supplied
different values can split the two halves across buffers. There is no
local mode or once-per-tick gate, and another call applies the transformation
again. These are instruction and bounded-model results, not a measured
interrupt race or a new observation of the running game.

## Two different forms of background restoration

`RestoreSceneryStrip` (`$19B92`) receives a destination in `D1` and a `DBF`
row count in `D6`. It restores a four-byte-wide strip across all four
planes from `$2C5CA`, advancing by 160 bytes per row. It preserves
`D0–D3/D6/A0–A1`. Here `D1` is an address, not a width.

`RestoreSpriteBackgroundAtPixelX` (`$1BCA8`) and
`RestoreSpriteBackgroundAtCoarseX` (`$1BCBC`) instead erase through the
sprite's opacity mask. Their shared row helper at `$1BD5C` ORs four source
planes to form a mask, shifts/clips it, and replaces only those destination
pixels with original background pixels. The first entry accepts a pixel
X value; the second accepts the game's two-pixel coarse coordinate. Their
register-save wrappers preserve the caller's values. These routines do not
capture the separate one-bit collision images used by `$1BDBA`.

## Navigation and verification

The [subroutine index](subroutine-index.md) lists direct `JSR`/`BSR` targets
and every direct caller address. It does not turn a nearby internal label
into an inferred enclosing function. Hardware interrupt entries, computed
dispatches and non-returning startup entries must still be read according
to their actual control flow. The [dispatch-table guide](dispatch-tables.md)
covers the seven register-indirect transfers, while
[exception-transfers.md](exception-transfers.md) inventories vector and
stack-mediated transfers, the masked startup disk handler, and the
demonstrated instruction writes.

The memory-rotate decoder retains the **333** audited shadow operations in
`$B00A..$B706` and also checks **17** title operations: one in
`$5470..$54B4`, one in `$54B4..$5504`, and fifteen in `$562E..$56AA`.
It accepts only the verified `(d16,A0)` encodings in those intervals and
requires **350 operations in total** across the shadow and title code.
The [title-presentation guide](title-presentation.md) explains the additional
uses. Regeneration then assembles the entire source and checks its
length/hash and all bytes against the supplied input. The
[verification record](verification.txt) states exactly which input was
available in this continuation and what was checked; no new Amiga
playthrough is claimed.
