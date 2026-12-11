# Physical Chip RAM investigation — R20

R20 extends the local native vAmiga work from instruction-level CPU watches to
the actual Chip RAM transfers that overlap the seven unresolved fields. The
eight watched bytes are `$062C/$062D`, `$08DA`, `$0903` and `$1885A..$1885D`.
The word at `$062C` counts as one field.

The question is whether CPU address aliases or chipset DMA reveal a consumer
missed by R19. The full physical observer, isolated fixture and replay code are
in [runtime/physical](../runtime/physical/README.md). The deterministic
[evidence manifest](physical-runtime.json) is generated from the bundled raw
records, rather than from the conclusions in this document.

**Result:** all 264 target-overlapping transfers in seven gameplay replays are
accounted for: 176 known initializer writes, 80 reads belonging to memory-clear
instructions, and eight generic random-memory samples. There are no
unclassified CPU transfers or target-overlapping Agnus transfers in these
captures. All seven intended field meanings remain unresolved.

## Executable under observation

The checkpoints come from the uploaded IK+ disk image. Its unpacked executable
matches the reconstructed retail reference everywhere except `$180A..$180F`:
three `NOP` instructions replace the retail call to `CheckStartupDiskSignature`.
The disk identity audit and SHA-256 values are retained in
[the R19 provenance](../runtime/provenance.json). All addresses in this report
refer to the same runtime layout. The listing continues to rebuild the retail
reference, including its original startup-check call.

## What the player sees

The observed game follows ordinary startup, the requested BIRD, FISH, PAC and
PERI scenery events, and two-player progression through the shield and bomb
bonus rounds. The long replay continues from the real bomb-entry checkpoint
with both human joysticks held Up. This retains both players and allows further
rounds to occur through the game's own logic. Snapshot restoration resets the
external joystick positions, so the replay reapplies them explicitly.

The observer does not write game memory or initialize game fields. The matched
3,000-frame startup control has identical emulator state and framebuffer output
apart from the snapshot timestamp.
The synthetic probe is a separate run that deliberately changes memory and
registers; it exits without saving a gameplay checkpoint. Its results validate
the instrument and are excluded from the gameplay totals.

## Measured results

| Replay | Frames | Initializer writes | Clear-related reads | Random reads | Target DMA transfers |
| --- | ---: | ---: | ---: | ---: | ---: |
| Startup control | 3,000 | 6 | 5 | 0 | 0 |
| BIRD | 4,500 | 8 | 4 | 0 | 0 |
| FISH | 4,500 | 8 | 4 | 0 | 0 |
| PAC | 4,500 | 8 | 4 | 0 | 0 |
| PERI | 4,500 | 4 | 2 | 0 | 0 |
| Shield entry through bomb entry | 4,209 | 10 | 4 | 0 | 0 |
| Long continuation from bomb entry | 80,000 | 132 | 57 | 8 | 0 |
| **Total** | **105,209** | **176** | **80** | **8** | **0** |

These are separate replays from documented checkpoints. The summed frame count
is not one uninterrupted playthrough, and overlapping scenarios should not be
added to R19 as unique behavioral coverage. The additional original-core startup
control and synthetic fixture are excluded from these totals.

The Agnus hook was active: it counted **1,763,155,828 Chip RAM reads** across
these gameplay runs, with none overlapping the watched bytes. The isolated
fixture separately verifies both Agnus read and write callbacks. The observed
gameplay has no Agnus Chip RAM writes.

The long run ends with both human players retained, a packed-BCD round counter
of `$61` (decimal 61), and random cursor `$BCB4`. Its eight random target reads
match the R19 observation in address, value and elapsed frame:

| Elapsed frame | Instruction | Physical byte | Read value |
| ---: | --- | --- | --- |
| 55,018 | `$7896` | `$062C` | `$00` |
| 55,098 | `$7896` | `$062C` | `$00` |
| 55,161 | `$788E` | `$062C` | `$00` |
| 55,161 | `$788E` | `$062D` | `$00` |
| 56,152 | `$7896` | `$08DA` | `$03` |
| 56,176 | `$7896` | `$08DA` | `$03` |
| 56,524 | `$788E` | `$08DA` | `$03` |
| 56,550 | `$788E` | `$0903` | `$00` |

The analyzer recomputes each effective address from the captured in-flight
registers, the signed word index and the encoded displacement, then applies
the CPU bus mask and Chip RAM mask. It checks the transferred byte against
the recorded watched-memory value. Every gameplay CPU target transfer has complete
dispatch attribution, and no physical records were dropped.

## How the observation is represented

The core callback runs after an actual access to the Chip RAM allocation. Each
target-overlapping transfer records:

- CPU or Agnus origin, read or write, byte width and transferred value.
- The bus address after the core's address masking, and physical Chip RAM offset.
- A mask identifying every watched byte covered by the transfer.
- CPU clock, frame, beam position and selected game-state bytes.
- In-flight CPU registers, the current CPU PC context and the most recent
  logged instruction-dispatch PC when available.

The dispatcher PC is necessary because the current PC can already point to the
next instruction during a write. It is the last logged dispatch, not a universal
owner tag for interrupt/exception bus cycles. Classification also checks the
known operation's effective address and width. DMA records retain CPU context
without attributing the DMA operation to that CPU instruction.

Registers are sampled inside the transfer callback, before the whole instruction
necessarily finishes. In particular, a read into `D0.B` has not yet overwritten
that destination byte. R19's paused-register records were taken after the
instruction. These two record formats must not be interpreted interchangeably.

The physical trace counts **transfers**. The older trace counts **instruction
pauses**. A word access covering `$062C` and `$062D` is one physical transfer
and touches two watched bytes. An OCS 68000 longword access produces two word
transfers. The manifest keeps transfers, per-byte touches and old watch stops
separate.

## The clear instructions really read memory

The startup control contains six known initializer instructions affecting these
fields, producing eleven target transfers: five reads and six writes. Memory
`CLR.B` and `CLR.W` on the emulated 68000 read the previous contents before
writing zero. The old value is not used to choose the cleared result.

For example, the clear at `$18986` reads `$1885B` and then writes zero there.
The read callback sees CPU PC context `$18986`; the write callback can see
`$1898C`, the following instruction. Both carry logged dispatch PC `$18986`.
The physical trace therefore avoids mistaking the write for a different
initializer or counting the clear's read as a new semantic consumer.

| Startup instruction | Physical target | Transfers |
| --- | --- | --- |
| `$18986`, `CLR.B` | `$1885B` | Byte read, byte write |
| `$1898C`, `CLR.B` | `$1885C` | Byte read, byte write |
| `$77CE`, indexed `CLR.B` | `$0903`, later `$08DA` | One read/write pair at each target |
| `$7828`, `MOVE.B #0` | `$0903` | Byte write |
| `$19E4`, `CLR.W` | `$062C/$062D` | Word read, word write |

## Address mapping and DMA coverage

The restored machine has **2 MiB Chip RAM, 2 MiB Fast RAM and no Slow RAM**.
Its Chip mask and Agnus pointer mask are `$1FFFFF`; its CPU address mask is
`$FFFFFF`. There are no CPU Chip RAM mirror banks in this configuration.

The observer sits in the `MemSrc::CHIP` accessors, after memory-source selection.
CPU Chip mirror mappings would reach the same accessors. Upper address bytes
discarded by the CPU's 24-bit mapping are therefore covered, although the
callback's bus address no longer contains those discarded bits. The isolated
fixture verifies actual 68000 instructions with addresses such as
`$FF0008DA`, which reach physical `$08DA`.

Agnus accesses include normal audio, bitplane, sprite, Copper, disk and Blitter
RAM transfers. The source audit also follows fast Blitter and turbo-disk paths:
they bypass some scheduling helpers but still use the observed memory functions.
The exact DMA channel is deliberately not inferred from `busOwner`, since most
helpers assign that field after the memory callback.

Debugger `spypeek`, disassembly, setup `patch` calls, snapshots, allocation,
reset initialization and cloning are excluded. Agnus Slow RAM mirror accesses
use a different allocation and are not incorrectly folded into Chip RAM.
Virtual hard-drive backends use host `patch`/`spypeek` paths; all four devices
must be disconnected, and each physical trace verifies this requirement.

## Validation and complete captures

The isolated fixture checks 22 operations. It exercises CPU byte, word and
longword accessors, actual 68000 upper-address aliases, a read-modify-write
instruction, clear reads/writes, Agnus pointer masking and negative debugger
inspection controls. It produces 21 target transfers: eleven CPU reads, seven
CPU writes, two Agnus reads and one Agnus write. Each operation's values and
transfer counts are checked independently. The Chip-mirror test is explicitly
skipped because this restored configuration has no such banks; the report
does not present that path as experimentally tested.

The matched startup comparison uses the original R19 core and the observed R20
core with the same checkpoint, logical watches, instruction logging and 3,000
frames. The comparison tool decodes snapshots, checks their structure and
compares all bytes except the documented eight-byte capture timestamp. It also
compares the exported framebuffer exactly. Its recorded result is
[observer-equivalence.json](../runtime/physical-evidence/observer-equivalence.json).

During development, two ordinary incremental trace files were incomplete even
though separate summaries had been written. Those captures are excluded.
The final runner retains the exact emitted JSONL records and publishes the
complete file atomically before emulator teardown. The analyzer requires a
matching terminal summary, complete physical records, zero drops, valid byte
lanes and consistent counts. Console output remains diagnostic. No absent
records are filled in from assumptions.

## Remaining interpretation

The seven field meanings remain unresolved. Initialization, generic random
sampling and a clear's read-before-write cycle are separate facts. The random
service can sample bytes across its signed-index address ranges;
an observed sample establishes that byte's contribution to that invocation,
but does not recover why the original programmer reserved the field.

The physical observation closes two concrete gaps in the earlier method for
the measured runs. It does not cover every possible input sequence or prove
that a field is unused in all executions. Source bounds, decoded direct and
computed transfers, and measured scenarios remain complementary evidence.
Unused remnants, rare conditional paths and behavior in another program
revision remain possibilities; the original purpose of genuinely unused
storage might require another version or the author's source to establish.

The reconstructed listing keeps the seven automatic labels. Original code,
data, all 2,643 maintained runtime-address names, 39 local constants and ten
include-defined audio constants remain unchanged. The source still assembles
to the complete 362,496-byte reference image.

## Reproduce the checks

From the project root:

```sh
python3 tools/analyze-physical-runtime.py --check
python3 tools/compare-runtime-state.py \
  --original runtime/physical-evidence/control-original \
  --observed runtime/physical-evidence/control-observed \
  --output /tmp/ikplus-r20-observer-comparison.json
```

See [the physical runner guide](../runtime/physical/README.md) for the native
build and complete replay. The original R19 investigation and its 13 runs are
preserved in [native-runtime.md](native-runtime.md) and `runtime/evidence/`.
