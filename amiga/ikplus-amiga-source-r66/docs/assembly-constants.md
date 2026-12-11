# Assembly constants

Generated from the final [assembly listing](../source/ikplus.asm) and the checked topic manifests by [build-source-index.py](../tools/build-source-index.py). The [verification tool](../tools/verify.py) compares each listed value with vasm's assembled symbol table.

The source defines **39 constants** for record fields, strides, counts and coordinate scaling. They are separate from runtime-address symbols and from the direct-call inventory. An offset of zero is a byte position within a record; it is not an address at which the program runs.

Source line numbers identify definitions in this exact listing. For sortable data use [assembly-constants.tsv](assembly-constants.tsv). The JSON index keeps all source constants in `assembly_constants` and the field-offset/record-stride subset in `record_layout_equates`.

## Music voice records

Meaning and operand evidence: [music-fields.md](music-fields.md).

| Constant | Hex | Decimal | Role | Source line |
| --- | ---: | ---: | --- | ---: |
| `MusicVoiceBypassWord` | `$0000` | 0 | field offset | 179 |
| `MusicVoiceRemainingDuration` | `$0002` | 2 | field offset | 180 |
| `MusicVoiceSampleModePhase` | `$0004` | 4 | field offset | 181 |
| `MusicVoiceCurrentPeriod` | `$0006` | 6 | field offset | 182 |
| `MusicVoiceSlideMode` | `$0008` | 8 | field offset | 183 |
| `MusicVoiceSlideStep` | `$000A` | 10 | field offset | 184 |
| `MusicVoiceSlideLimit` | `$000C` | 12 | field offset | 185 |
| `MusicVoiceSlideDelay` | `$000E` | 14 | field offset | 186 |
| `MusicVoiceModulationPhase` | `$0010` | 16 | field offset | 187 |
| `MusicVoiceEnvelopeCursor` | `$0012` | 18 | field offset | 188 |
| `MusicVoiceEventCursor` | `$0016` | 22 | field offset | 189 |
| `MusicVoiceNextPatternCursor` | `$001A` | 26 | field offset | 190 |
| `MusicVoicePatternListRestart` | `$001E` | 30 | field offset | 191 |
| `MusicVoiceEnvelopeStart` | `$0022` | 34 | field offset | 192 |
| `MusicVoiceAttackSampleAddress` | `$0026` | 38 | field offset | 193 |
| `MusicVoiceAttackLengthWords` | `$002A` | 42 | field offset | 194 |
| `MusicVoiceLoopSampleAddress` | `$002C` | 44 | field offset | 195 |
| `MusicVoiceLoopLengthWords` | `$0030` | 48 | field offset | 196 |
| `MusicVoiceModulationCountdown` | `$0032` | 50 | field offset | 197 |
| `MusicVoiceModulationReload` | `$0034` | 52 | field offset | 198 |
| `MusicVoiceModulationAddStep` | `$0036` | 54 | field offset | 199 |
| `MusicVoiceModulationSubtractStep` | `$0038` | 56 | field offset | 200 |
| `MusicVoiceUnresolved58` | `$003A` | 58 | field offset | 201 |
| `MusicVoiceUnresolved60` | `$003C` | 60 | field offset | 202 |
| `MusicVoiceSize` | `$003E` | 62 | record stride | 203 |

## Title particles

Meaning and operand evidence: [particle-fields.md](particle-fields.md).

| Constant | Hex | Decimal | Role | Source line |
| --- | ---: | ---: | --- | ---: |
| `TitleParticleXQ6` | `$0000` | 0 | field offset | 210 |
| `TitleParticleYQ6` | `$0002` | 2 | field offset | 211 |
| `TitleParticleVelocityX` | `$0004` | 4 | field offset | 212 |
| `TitleParticleVelocityY` | `$0006` | 6 | field offset | 213 |
| `TitleParticlePreviousMask` | `$0008` | 8 | field offset | 214 |
| `TitleParticlePreviousOffset` | `$000A` | 10 | field offset | 215 |
| `TitleParticleSize` | `$000C` | 12 | record stride | 216 |
| `TitleParticleCount` | `$012C` | 300 | record count | 217 |
| `TitleParticleLeadingCount` | `$0019` | 25 | record count | 218 |
| `TitleParticleFractionBits` | `$0006` | 6 | fraction bits | 219 |

## Shared planar painters

Meaning and operand evidence: [planar-operands.md](planar-operands.md).

| Constant | Hex | Decimal | Role | Source line |
| --- | ---: | ---: | --- | ---: |
| `PlanarPlaneBytes` | `$0028` | 40 | plane stride | 226 |
| `PlanarRowBytes` | `$00A0` | 160 | scanline stride | 227 |
| `CollisionMaskRowBytes` | `$0028` | 40 | mask row stride | 228 |
| `SceneryStencilRowBytes` | `$0028` | 40 | stencil row stride | 229 |

## External audio-control bit names

R18 uses these **10 existing include definitions** in selected audio instructions. They are not new local equates, and this table is not an inventory of every symbol supplied by the Amiga headers. The [audio-operand guide](effect-operands.md) identifies each command or mask and its exact instruction. Addition combines the listed disjoint bit masks; the original command value and operand width are preserved.

| Include name | Hex | Declaring include |
| --- | ---: | --- |
| `DMAF_AUD3` | `$0008` | `hardware/dmabits.i` |
| `DMAF_AUDIO` | `$000F` | `hardware/dmabits.i` |
| `DMAF_MASTER` | `$0200` | `hardware/dmabits.i` |
| `DMAF_SETCLR` | `$8000` | `hardware/dmabits.i` |
| `INTF_AUD0` | `$0080` | `hardware/intbits.i` |
| `INTF_AUD1` | `$0100` | `hardware/intbits.i` |
| `INTF_AUD2` | `$0200` | `hardware/intbits.i` |
| `INTF_AUD3` | `$0400` | `hardware/intbits.i` |
| `INTF_COPER` | `$0010` | `hardware/intbits.i` |
| `INTF_SETCLR` | `$8000` | `hardware/intbits.i` |

The two audio data-address operands use existing runtime labels and remain in the address-symbol inventory. Hardware set/clear commands are not complete register readback values. See the audio guide for the read/modify/write instruction directed at `INTREQR` and its hardware limits.
