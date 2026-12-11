# Named fields in the music interpreter (R17)

The music interpreter now uses **named byte offsets in 76 operands across
70 instructions**. A delimited block near the start of the assembly defines
24 voice fields and the 62-byte record stride. These are offset constants,
so they do not add new runtime-address labels or imply new subroutines.

R16 made the stored voice records readable. This pass connects the operations
that use those records to the same layout. For example:

```asm
CMPI.W  #$0000,(MusicVoiceRemainingDuration,A0)
MOVE.L  (MusicVoiceEnvelopeStart,A0),(MusicVoiceEnvelopeCursor,A0)
```

The original instruction sizes and bytes stay unchanged. The machine-readable
inventory is [music-fields.json](music-fields.json); the evidence checker and
presentation pass are [analyze-music-fields.py](../tools/analyze-music-fields.py)
and [normalize-music-fields.py](../tools/normalize-music-fields.py). The
[annotation overlay](../disassembly/annotations/music-fields.cnf) records the
important qualifications beside the instructions.

## What the player hears

The existing interpreter maintains a note/rest duration, sample mode and
phase, period, slide and modulation state, and envelope and sequence cursors
for each of four music voices. The names describe those established operations.
They introduce no new sound, note identity or playback path.

The [music data guide](music-data.md) establishes the field layout, and the
[runtime guide](music-runtime-contracts.md) explains the exact service order.
R16's [physical layout guide](music-layout.md) distinguishes initial-list views
from adjacent unlisted records. This operand rewrite does not change that
distinction or establish a use for an unlisted record.

## Why these A0 operands describe voice fields

The four established calls load A0 with the voice bases below. Their spacing
is `$3E`, or 62 bytes.

| Voice | Base-setting instruction | A0 value | Call to `StepMusicChannel` |
| --- | --- | --- | --- |
| 0 | `$D284` | `$D5D4` | `$D298` |
| 1 | `$D29E` | `$D612` | `$D2B2` |
| 2 | `$D2B8` | `$D650` | `$D2CC` |
| 3 | `$D2D2` | `$D68E` | `$D300` |

The pinned interpreter body preserves A0. It has no A0 postincrement or
predecrement and does not call a separate subroutine that could change A0.
Its eleven defined command-table targets stay within the same checked body.
The channel-3 effect-ownership branch changes the audio destination in A2;
the voice base remains in A0.

The checker pins **184 instruction rows**, including the four-voice setup
and **157 body instructions**. It independently decodes effective-address
extensions and checks every selected displacement and width. This contract
concerns the established callers and body. It does not establish the register
state of an arbitrary external jump into an internal instruction, nor make
invalid command indices safe.

## The constants

Every value below is a **byte offset from A0**. `MusicVoiceSize` is the stride;
it is not a field inside the record.

| Offset | Bytes | Constant |
| --- | ---: | --- |
| `$00` | 2 | `MusicVoiceBypassWord` |
| `$02` | 2 | `MusicVoiceRemainingDuration` |
| `$04` | 2 | `MusicVoiceSampleModePhase` |
| `$06` | 2 | `MusicVoiceCurrentPeriod` |
| `$08` | 2 | `MusicVoiceSlideMode` |
| `$0A` | 2 | `MusicVoiceSlideStep` |
| `$0C` | 2 | `MusicVoiceSlideLimit` |
| `$0E` | 2 | `MusicVoiceSlideDelay` |
| `$10` | 2 | `MusicVoiceModulationPhase` |
| `$12` | 4 | `MusicVoiceEnvelopeCursor` |
| `$16` | 4 | `MusicVoiceEventCursor` |
| `$1A` | 4 | `MusicVoiceNextPatternCursor` |
| `$1E` | 4 | `MusicVoicePatternListRestart` |
| `$22` | 4 | `MusicVoiceEnvelopeStart` |
| `$26` | 4 | `MusicVoiceAttackSampleAddress` |
| `$2A` | 2 | `MusicVoiceAttackLengthWords` |
| `$2C` | 4 | `MusicVoiceLoopSampleAddress` |
| `$30` | 2 | `MusicVoiceLoopLengthWords` |
| `$32` | 2 | `MusicVoiceModulationCountdown` |
| `$34` | 2 | `MusicVoiceModulationReload` |
| `$36` | 2 | `MusicVoiceModulationAddStep` |
| `$38` | 2 | `MusicVoiceModulationSubtractStep` |
| `$3A` | 2 | `MusicVoiceUnresolved58` |
| `$3C` | 2 | `MusicVoiceUnresolved60` |
| `$3E` | — | `MusicVoiceSize` |

The original bypass test at `$D308` remains `CMPI.W #$0000,(A0)`. Its indirect
addressing mode has no displacement extension word. Replacing `(A0)` with an
explicit zero-displacement form would require checking a different encoding;
this pass preserves the existing instruction. The zero-offset constant is
included to document the complete record layout.

The constants at +58 and +60 deliberately retain numeric, unresolved names.
The decoded player writes these words, but does not read them as voice fields.
Their names do not turn the stores into a newly identified modulation effect.

## Longword operations that span fields

An operand name identifies its starting byte. The instruction's `.L` suffix
still controls a four-byte operation, even when the named starting field is
only a word. Seven selected stores span more than one field:

| Instruction | Starting expression | Four bytes written |
| --- | --- | --- |
| `$D558` | `MusicVoiceAttackLengthWords` | Attack length and the high half of the loop address |
| `$D55C` | `MusicVoiceLoopSampleAddress+2` | Low half of the loop address and loop length |
| `$D588` | `MusicVoiceSlideMode` | Slide mode and step |
| `$D58C` | `MusicVoiceSlideLimit` | Slide limit and delay |
| `$D59A` | `MusicVoiceModulationCountdown` | Modulation countdown and reload |
| `$D59E` | `MusicVoiceModulationAddStep` | Modulation add and subtract steps |
| `$D5A2` | `MusicVoiceUnresolved58` | The unresolved words at +58 and +60 |

The interior address +46 therefore appears as `MusicVoiceLoopSampleAddress+2`.
There is no invented independent field at that offset. The original comments
beside the descriptor copies remain in place.

### The following-record word

The note and rest paths at `$D470` and `$D4AC` retain the original copy:

```asm
MOVE.W  (MusicVoiceSize,A0),(MusicVoiceUnresolved60,A0)
```

The source address is +62, immediately after the current record. Voices 0–2
read the following voice's bypass word; voice 3 reads the shared bootstrap
word at `$D6CC`. The destination is the unresolved word at +60. The explicit
stride expression makes the crossing visible without suggesting a 64-byte
record or an established audible interaction.

## Preservation and reproduction

After building the source, run:

```sh
python3 tools/analyze-music-fields.py \
  --image build/reconstructed.bin --source source/ikplus.asm \
  --listing build/reconstructed.lst --check
python3 tools/normalize-music-fields.py source/ikplus.asm \
  --original build/reconstructed.bin --check
```

The analyzer checks the full reference hash, the retained R6 field catalog,
all 184 instruction boundaries, the original operands of the 70 selected
instructions, and the independently decoded displacements and widths. The
optional assembler listing check confirms all **25 equate values**. Omitting
`--check` writes only [music-fields.json](music-fields.json).

The normalizer accepts the original numeric displacements or its verified
field expressions. It replaces only the selected displacement text and inserts
one equate block before `ORG $600`. Existing valid equate blocks retain their
comments and whitespace. Opcode comments, standalone comments, labels and
unrelated instructions remain unchanged; both LF and CRLF input are supported.
Missing or repeated target rows, changed operands, unknown expressions,
incorrect equates and malformed block boundaries are rejected before writing.

Full-source assembly of a disposable transformed copy reproduces every byte
of the reference image. The earlier music-runtime checker also accepts that
copy and reproduces its retained manifest. These are preservation and local
contract checks, without a new listening test or full-machine execution.
