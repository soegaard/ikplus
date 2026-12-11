# Named effect-control operands (R18)

R18 replaces **eighteen immediate operands** with established symbolic
expressions. Sixteen name command or mask bits from the external Amiga
includes. Two name existing data addresses: `Audio3StopSample` and
`EffectSampleData`. The pass adds no equates, runtime labels or code ranges.

For example, the sample programmer now ends with:

```asm
MOVE.W  #INTF_SETCLR+INTF_AUD3,INTENA
MOVE.W  #DMAF_SETCLR+DMAF_MASTER+DMAF_AUD3,DMACON
```

The first expression is exactly `$8400`; the second is exactly `$8208`.
The distinction between the interrupt master and DMA master is visible
without decoding the numbers mentally. Every instruction retains its original
width, address and bytes.

The [manifest](effect-operands.json) lists every original/canonical operand
pair and its raw immediate value. The [analyzer](../tools/analyze-effect-operands.py)
and [normalizer](../tools/normalize-effect-operands.py) reproduce the pass.
The [annotation overlay](../disassembly/annotations/effect-operands.cnf)
keeps the important qualifications beside the source instructions.

## What the player hears

Gameplay requests sampled effects through the existing foreground and
interrupt latches. Copper stages program channel 3; its audio interrupt can
release ownership to later music service. The new names explain the command
bits already used by those paths. They do not identify a previously unknown
sound, prove that a request wins arbitration or establish a playback duration.

The [sample catalog](effect-samples.md) remains authoritative for stored
intervals and request provenance. The [effect runtime guide](effect-runtime-contracts.md)
contains the ordering, pending-latch retention, signed phase and completion
contracts. This pass retains their original byte evidence.

## How the data is represented

The operands are immediate word commands, one word mask and two immediate
longword addresses. They are not a new stored record. The names come from
`hardware/intbits.i` and `hardware/dmabits.i`, already included by the listing.

| Original value | Named expression | Selected use |
| --- | --- | --- |
| `$0010` | `INTF_COPER` | Copper acknowledgement |
| `$0400` | `INTF_AUD3` | Audio-3 interrupt enable clear, acknowledgement or request mask |
| `$0008` | `DMAF_AUD3` | Audio-3 DMA clear |
| `$0780` | `INTF_AUD0+INTF_AUD1+INTF_AUD2+INTF_AUD3` | Clear all four audio interrupt enables |
| `$000F` | `DMAF_AUDIO` | Clear all four audio DMA enables |
| `$8400` | `INTF_SETCLR+INTF_AUD3` | Set audio-3 interrupt enable |
| `$8208` | `DMAF_SETCLR+DMAF_MASTER+DMAF_AUD3` | Set DMA master and audio-3 DMA |

The additions combine nonoverlapping bits. The analyzer verifies that their
sum and bitwise union are equal and reproduce the encoded immediate word.
Bit 15 is absent from the clear commands. The set commands include it.
These are commands to change selected bits, not complete register readbacks.

In particular, `$16E0` does **not** set `INTF_INTEN`, the interrupt master
bit. The following DMA command does include `DMAF_MASTER`. The routine's
ordinary environment and earlier enable operations are documented separately;
the new spellings do not add an enable that was absent from the executable.

### Preserve the unusual request-mask instruction

The instruction at `$12D0` remains:

```asm
ANDI.W  #INTF_AUD3,INTREQR
```

This is the original read-modify-write instruction at the request read
address. It has not become a register-only test or an `INTREQ` acknowledge.
The retained model supplies its read value and records the logical write;
it does not infer a physical chipset response to that write.

### Existing sample addresses become explicit

At `$1318`, `MOVE.L #Audio3StopSample,AUD3LCH` writes the address `$12C6`.
It does not load the sample's contents. The following length command remains
one word, and this stop sequence does not re-enable DMA.

At `$1656`, `ADDI.L #EffectSampleData,D3` adds `$343CA` to a selected
relative start offset. The subsequent low-bit clear and length arithmetic
remain exactly as documented in the sample catalog. Neither address change
assigns an audible identity to its stored bytes.

## Scope and reproduction

Six existing blocks contain **126 pinned instructions and 666 bytes**:
the Copper service, audio completion, global audio stop, effect reset,
request promotion and sample programmer. The checker pins the complete
image and the retained R7/R12 catalogs, checks every instruction boundary
in these blocks and decodes the four selected immediate-instruction forms
directly from their raw words. It accepts only the original operands or
the exact supported symbolic forms.

Ten include constants and two existing data labels supply all expressions.
The source checker rejects a local redefinition of an imported constant,
requires both existing include lines, and checks both data-label anchors.
Optional header and assembler-listing checks validate the actual supplied
definitions and assembled values.

```sh
python3 tools/analyze-effect-operands.py \
  --image build/reconstructed.bin --source source/ikplus.asm \
  --listing build/reconstructed.lst --check
python3 tools/normalize-effect-operands.py source/ikplus.asm \
  --original build/reconstructed.bin --check
```

Add `--include-dir /path/to/amiga-includes/Include` to the analyzer to
check the exact external header revision recorded in the manifest.
Without `--check`, the analyzer writes only its JSON catalog. The normalizer
changes only the selected immediate expressions and preserves unrelated
text, meaningful comments and LF or CRLF line endings. Changed opcodes,
missing/duplicate instructions, unsupported expressions and changed labels
are rejected before writing. Its `--check` mode is read-only.

Full assembly of a disposable transformed listing reproduces every original
image byte. The retained R7 sample and R12 runtime checks also pass on that
listing. This pass includes no new emulator execution or listening test.
