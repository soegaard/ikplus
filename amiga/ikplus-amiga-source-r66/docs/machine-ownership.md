# Display enable order and startup retention (R17)

R17 follows the precise logical writes made by the display-disable and
display-enable helpers. It also records selected cold versus signature-equal
startup decisions. The main new findings are the **two complete bitplane
pointer publications**, the enable helper's **preservation of unrelated enable
bits**, and the distinction between its final SR assignment and an atomic
return to its caller.

The evidence is in [machine-ownership.json](machine-ownership.json),
[analyze-machine-ownership.py](../tools/analyze-machine-ownership.py) and
[machine-ownership.cnf](../disassembly/annotations/machine-ownership.cnf).
The analyzer checks the exact image, the complete numeric instruction census,
and **236 instruction rows in eleven pinned blocks**. Its small interpreter
executes only the enable body and four distinct callees with supplied raster
samples. It does not execute custom chips or interrupts.

The existing [exception audit](exception-transfers.md) remains authoritative
for TRAP, exception frames, vectors and the masked disk poll. The
[artwork guide](artwork-preparation.md) describes the separate initialization
and conversion guards. This chapter adds ordered display writes and local
state contracts without changing those findings.

## What the player sees

Startup first loads the stored black palette, prepares or reuses the game
data, then programs the screen and permits timed services. The enable path
selects the fixed framebuffer at `$78000`, waits for an accepted raster-line
sample from 2 through 10, and installs the ordinary scene display settings.

The code is the evidence for that sequence. A particular visible blanking
interval, first rendered frame, interrupt nesting or measured delay has not
been reproduced here. In particular, the final `SR=$2000` allows an eligible
interrupt before the following `RTS` executes.

All addresses below are runtime addresses with origin `$600`. Range ends are
exclusive unless stated otherwise.

## Disable is three control commands

`DisableGameDmaAndInterrupts` at `$1A2C` is called at `$17E0` in the decoded
listing. Its whole body is a NOP, three immediate stores, and RTS:

| Instruction | Destination | Command |
| --- | --- | --- |
| `$1A2E` | `INTENA` (`$DFF09A`) | `$7FFF` |
| `$1A36` | `INTREQ` (`$DFF09C`) | `$7FFF` |
| `$1A3E` | `DMACON` (`$DFF096`) | `$7FFF` |

The clear/set selector bit is clear in each command. The helper does not
assign SR, poll a completion condition, save previous custom-register values,
or allocate memory. Its ordinary call preserves D0–D7 and A0–A6. The stores
still affect condition codes: after the final positive word move, N/Z/V/C are
clear and X is retained. Thus the absence of an explicit SR assignment means
the supervisor and CPU interrupt-mask bits are preserved; it does not mean
every bit of SR is unchanged.

The startup caller has already set `SR=$2700`. That is a property of the
caller, not a preamble hidden inside the disable helper.

## Enable performs 41 explicit memory writes

`EnableGameDisplayAndInterrupts` at `$19C4` has one decoded direct caller,
at `$192C`. The bounded trace executes **57 distinct instructions** across
the enable body, audio reset, raster wait, pointer writer and display setup.
It records **41 explicit memory writes**, of which **33 target custom/CIA
registers**. The remaining eight writes target software state or the audio
vector. This inventory excludes the **five implicit return-PC pushes** made
by the JSR instructions; the return stack and its reads are represented
abstractly. A longword write is one operation in this inventory, even when
the physical processor would use more than one bus cycle.

| Order | Source instruction or call | Operation |
| --- | --- | --- |
| 1 | `$19C4` | Set `SR=$2700` |
| 2 | `$19C8 → $13CC` | Audio-3 volume 0, period 1, DMA-clear command `$0008`, interrupt-clear command `$0400`, vector `$70=$12CC` |
| 3 | `$19CC` | Read/modify/write CIAA port A with bit 1 set |
| 4 | `$19D4..$19E4` | Clear the CIA toggle word, early tick byte, foreground tick byte, alternate-title word and unresolved word `$62C` |
| 5 | `$19E8..$19F0` | Load 32 black-palette bytes into D0–D7 and copy them to sixteen color words |
| 6 | `$19F8` | Store `$78000` in `DisplayFramebufferPtr` |
| 7 | `$1A00..$1A08` | Set D0.W=2 and D1.W=10, then wait for an accepted raster sample |
| 8 | `$1A0E → $EF4` | Publish all four bitplane pointers |
| 9 | `$1A12 → $F24` | Store `$78000` in the software pointer again, publish all four pointers again, then program the scene display |
| 10 | `$1A16` | Write DMA command `$8380` |
| 11 | `$1A1E` | Write interrupt-enable command `$C030` |
| 12 | `$1A26` | Set `SR=$2000`, followed by RTS at `$1A2A` |

The called audio reset retains the software effect latches and music records;
their detailed scope is in [effect-runtime-contracts.md](effect-runtime-contracts.md)
and [music-runtime-contracts.md](music-runtime-contracts.md). The enable body
contains **no `INTREQ` write**. Startup's earlier disable/vector setup and any
hardware-generated requests are separate events.

The concrete trace supplies CIAA port-A byte `$A1`, so its bit-set operation
records `$A3`. The general logical operation is `old_CIAA_PRA | $02`; those
sample values are not a hardware observation. The manifest records the CIAA
input, all supplied raster longwords, initial data-register values and the
abstract stack assumption alongside the trace.

### Both pointer publications are present

`WriteDisplayBitplanePointers` reads `DisplayFramebufferPtr`, then adds 40
bytes between stores. Each of the two calls emits the same four values:

| Register pair | Pointer |
| --- | --- |
| `BPL1PTH/BPL1PTL` | `$78000` |
| `BPL2PTH/BPL2PTL` | `$78028` |
| `BPL3PTH/BPL3PTL` | `$78050` |
| `BPL4PTH/BPL4PTL` | `$78078` |

The second call is inside `InitializePlayfieldDisplay`, after that routine
overwrites the software display pointer with `$78000`. Neither publication
is removed as redundant. The final D0 value is `$78078` in the uninterrupted
trace.

### The fixed display settings

After the second publication, the stored code emits:

| Destination | Value or access |
| --- | --- |
| `COP1LCH/COP1LCL` | `$00000BF0`, the ordinary scene Copper list |
| `COPJMP1` | `TST.W` access; no chipset response is simulated |
| `BPLCON0` | `$4200` |
| `BPLCON1`, `BPLCON2` | `$0000`, `$0000` |
| `DIWSTRT`, `DIWSTOP` | `$3481`, `$FCC1` |
| `DDFSTRT`, `DDFSTOP` | `$0038`, `$00D0` |
| `BPL1MOD`, `BPL2MOD` | `$0078`, `$0078` |

The pointers and 120-byte modulos agree with the existing four-plane,
160-byte scanline layout. These routines use fixed memory addresses; they
do not obtain screen buffers from an operating system or restore a saved
operating-system display context. The scene Copper program can subsequently
change display state; see [display-copper.md](display-copper.md).

## The enable commands preserve other enable bits

The external include files already used by the source define the relevant
names and values:

| Include | Constants used here |
| --- | --- |
| `hardware/dmabits.i` | `DMAF_SETCLR=$8000`, `DMAF_AUD3=$0008`, `DMAF_COPPER=$0080`, `DMAF_RASTER=$0100`, `DMAF_MASTER=$0200` |
| `hardware/intbits.i` | `INTF_SETCLR=$8000`, `INTF_INTEN=$4000`, `INTF_AUD3=$0400`, `INTF_VERTB=$0020`, `INTF_COPER=$0010` |
| `hardware/custom.i`, `hardware/cia.i` | Register offsets relative to the custom-chip and CIA bases |

The command sequence in the enable routine is DMA clear `$0008` followed
by set `$8380`, and interrupt clear `$0400` followed by set `$C030`.
For the defined software-controlled enable bits, its command-only relations
are therefore:

```text
DMA after enable    = (DMA before & ~$0008) | $0380
INTENA after enable = (INTENA before & ~$0400) | $4030
```

The analyzer checks these relations over all **2,048** defined DMA-control
states and all **32,768** interrupt-enable states. Other enabled channels are
preserved by a direct call unless they are the explicitly cleared audio-3
bits. The values `$8380` and `$C030` are commands containing a set selector;
they should not be presented as complete register readback words.

The actual startup path first issues the broad disable commands. On the
cold branch, disk setup temporarily sets master/disk DMA and enables disk
completion, then clears the disk bits; the subsequent vector installation
clears interrupt enables again. Folding the explicit commands gives DMA
control bits `$0380` and interrupt-enable bits `$4030` on both the cold and
signature-equal paths. This is a command-sequence result. It excludes
asynchronous code, chipset tasks and readback status bits.

## Raster and register contract

The wait at `$775C` reads a longword at `VPOSR`, shifts it right by eight,
and masks **D3.W** with `$01FF`. Signed word comparisons accept 2 through
10, inclusive. Rejected samples can cause arbitrary additional iterations;
there is no iteration-count or measured-time bound in this helper.

Masking the low word does not clear D3's upper word. For supplied longword
`v`, the accepted result is:

```text
D3 = ((v >> 8) & $FFFF0000) | ((v >> 8) & $01FF)
```

The nine accepted sample models preserve that distinction. A separate trace
supplies lines 0, 1, 11 and 511 before accepting line 2; all four are rejected
as the stored comparisons require.

With the loaded zero-valued black palette and no intervening interrupt, the
enable return has D0=`$78078`, D1=10, D2=0, D4–D7=0, and D3 as above.
A0–A6 are unchanged, the ordinary call stack balances, and SR is `$2000`.
That final SR assignment makes the point immediately afterward an interrupt
boundary. These are uninterrupted local-contract outputs, not a guarantee
that every register still has that value when a real caller next executes.

## Selected cold and signature-equal reset decisions

Before testing the signature, both paths clear `InVBlankService`, load the
black palette into the hardware color words and `TitleCurrentPalette`, call
the disable helper, and clear `TimingAdjustment`. A matching `$01010202`
signature then skips to `$18C2`. On the other branch, the signature is stored
**before** the disk, artwork, vector and default-score work begins.

The following table concerns the pinned startup writes and the documented
session-clear footprint. It is not an invariant against arbitrary computed
stores or interrupts after the final SR change.

| State | Cold branch | Signature-equal branch |
| --- | --- | --- |
| `SoundEffectsEnabled`, `$611` | Set to 1 at `$18B6` | No write in the common startup footprint |
| `MusicPlaybackEnabled`, `$610` | Set to 1 | Set to 1 by the common music-enable call |
| `MusicVolumeScale`, `$626` | Set to 15 | Set to 15 |
| `KeyboardCommandDelayCalls`, `$60E` | No direct startup reset | No direct startup reset |
| `StartupDiskCheckFailed`, `$61A` | The disk check supplies its result | The disk check is skipped |
| `KeyboardResetWarningCount`, `$628` | Cleared | Cleared |
| `AlternateTitlePuzzleLayout`, `$62A` | Cleared at `$18E2` and again at `$19E0` | Same two clears |
| `SmallGlyphEdgeHighlightMask`, `$62E` | `$FFFF` | `$FFFF` |
| `UseGermanText`, `$632` | Cleared | Cleared |
| Display pointer, `$634` | `$70000` during session setup, then `$78000` in display enable | Same overwrite order |
| Draw pointer `$638`, VBlank pointer `$644` | Both `$78000` before interrupts are admitted | Same values |
| Saved interrupted-PC field, `$648` | Initialized to `$AD4` | Initialized to `$AD4` |

All these fields lie below the 828-byte session-clear interval
`[$650,$98C)`. Their explicit resets matter. The complete manifest contains
19 selected low fields and the direct literal stores within four explicitly
listed scalar-inventory regions. This is a selected-block inventory, ordered
by instruction address. The additional display-pointer store at `$F24` is
recorded in the separate execution-ordered enable trace. Initial loaded zeros
are recorded separately from executed resets: a loaded zero is not evidence
that a later warm entry clears the field.

## Reproduction and limits

After building with [verify.py](../tools/verify.py), run:

```sh
python3 tools/analyze-machine-ownership.py \
  --image build/reconstructed.bin --source source/ikplus.asm --check
```

The check depends on instruction addresses and raw bytes, not source-label
spellings or numeric-versus-symbolic operands. Omitting `--check` updates only
[machine-ownership.json](machine-ownership.json). It pins all eleven blocks,
checks complete instruction boundaries, executes the bounded enable model,
and reproduces the control relations and selected scalar-write inventory.

The audit adds no code range, pointer declaration or semantic name. It does
not supply a custom-chip emulator, an operating-system restoration contract,
a DMA-completion guarantee, a bus-cycle trace, or an observed first frame.
The preserved source remains the authority for all emitted bytes.
