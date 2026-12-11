# Residual instruction islands and their reachability limits

R5 identifies four small regions whose bytes form coherent 68000 routines,
although no external entry into them has been established in the supplied
retail image. They add **274 decoded instruction bytes**. Their names begin
with `Residual` so that identifying their behavior does not silently promote
them into the ordinary gameplay call graph.

The primary evidence is the opcode stream in
[the assembly listing](../source/ikplus.asm), maintained through
[residual-code.cnf](../disassembly/annotations/residual-code.cnf). All
addresses in this chapter are hexadecimal runtime addresses; subtract `$600`
to obtain offsets in the unpacked image.

## Recovered boundaries

| Range, end exclusive | Bytes | Interpretation |
| --- | ---: | --- |
| `$286A..$2890` | 38 | A title-history strip copy with an unusual height argument |
| `$2E9C..$2EDC` | 64 | A value generator using two local state words and image-byte lookups |
| `$973E..$97B0` | 114 | Two conditional mask-display entries and their common copying helper |
| `$1C18E..$1C1C8` | 58 | A data-patching, self-erasing transfer to the cold entry |
| **Total** | **274** | |

The two words at `$2E90/$2E92` remain data. The particle starting patterns
beginning at `$2EDC` also remain data. At the other end of the image, the
zero-filled region begins at **`$1C1C8`**, immediately after the final `JMP`;
it is not part of the recovered reset-related instructions.

These boundaries have stronger support than an isolated plausible opcode.
The instructions form complete straight-line bodies or nested loops, refer
to established state and helpers, and end in `RTS` or an explicit non-returning
transfer. An isolated IRA/vasm reconstruction provides the byte-fidelity
check described below. That check establishes a lossless representation,
not that the game normally executes these bodies.

## What the reference search establishes

Each island follows a return from the preceding recognized routine:
`$2868`, `$2E9A`, `$973C` and `$1C18C`. Thus the surrounding ordinary code
does not fall through into any of the four island starts.

The reference audit examined the raw image for absolute address values,
absolute and PC-relative `JSR/JMP` encodings, relative branch/`DBcc` targets,
and PC-relative `LEA` candidates. It checked apparent matches against the
surrounding instructions or known data. The findings are:

| Entry | Established incoming reference |
| --- | --- |
| `$286A`, `ResidualDrawTitleHistoryStrip` | None found |
| `$2E9C`, `ResidualGenerateSampleMixedValue` | None found |
| `$973E`, `ResidualDisplayFighterMask` | None found |
| `$9764`, `ResidualDisplaySecondMask` | None found |
| `$978A`, `ResidualCopyMaskToFourPlanes` | `JSR` at `$975C` and `$9782`, both inside this same residual island |
| `$1C18E`, `ResidualPatchPoseDataAndRestart` | Its own `LEA` at `$1C1B4`, used to locate the bytes to clear |

A raw numeric match is not automatically a pointer. For example, the bytes
`$286A` at `$9D93` cross the boundary between the immediate operand of
`SUBI.W #$28,D0` and the following `BPL.W` opcode. The apparent longword
`$00002ED9` at `$19F73` similarly crosses a branch operand and the next
instruction. Other longword values falling inside the intervals occur in
artwork or sample data.

The audit found no external direct branch or call into these intervals.
This is an explicit limit on present evidence, not a proof that every
possible computed or patched transfer is impossible. In particular, the
two internal calls to `$978A` must not be counted as evidence that an
ordinary game mode invokes the mask display.

## Title-history strip at `$286A`

`ResidualDrawTitleHistoryStrip` selects:

```text
frame = (TitlePreviewFrame + 3) & 15
A1 = TitleLargeHistoryPointers[frame]
A0 = $70002
D4.W = 39
call BlitTitleFighterReplica
```

The sixteen pointers at `$26EE` select the large history buffers used by
the normal title preview. Those histories ordinarily contain 160-by-40
one-bit masks: 20 bytes per row and 800 bytes per history entry. The
capture path at `$28C8` establishes that representation.

There is an important mismatch in this residual caller. The shared copier
at `$29E0` subtracts one from `D4` and selects its 20-byte copying path only
when the result is 39, meaning an incoming height of **40**. The residual
caller passes **39** at `$2884`. It consequently takes the other path at
`$2A04`, copying **ten bytes per row for 39 rows**, with a 160-byte destination
stride. It consumes the first 390 contiguous source bytes, rather than
skipping the unused half of each large-history row.

If invoked, it would therefore write an 80-pixel-wide strip into plane zero
of the fixed `$70000` framebuffer, beginning at byte column 2, or pixel X=16,
and scanline zero. Its effect on visible colors would depend on the other
three planes and the active palette. It is not justified to describe this
as an ordinary full-size title replica, nor to change 39 to 40 while
annotating it.

**Contract:** no incoming register argument. It reads `TitlePreviewFrame`
and the pointer table, overwrites `D0.W`, `D4.W`, `A0` and `A1`, then returns.
The called copier preserves its registers, so the other general registers
remain unchanged by this entry. No direct caller has been located.

## Sample-mixed value generator at `$2E9C`

`ResidualGenerateSampleMixedValue` has its own two word-sized state fields:

| Address | Label | Update |
| --- | --- | --- |
| `$2E90` | `ResidualRandomCounter` | Increment by one, modulo 65536 |
| `$2E92` | `ResidualRandomAccumulator` | Add the updated counter, modulo 65536 |

All located references to these state words are within this body. They
are separate from the live generator's state at `$7856..$785A`. The preceding
`TitleRandomWord` wrapper at `$2E94` calls `AdvanceRetailRandomWord` and returns
at `$2E9A`; it does not continue into the residual implementation.

The arithmetic combines different operand sizes. At `$2EAC`, the master
tick is added only to `D0.B`, so low-byte overflow does not carry into the
counter's high byte. `MULU` at `$2EB0` then multiplies the resulting unsigned
word by the accumulator, producing a longword.

The two following indexed loads use base `$343CA`, already identified as
`EffectSampleData`. Their `.W` indices are sign-extended by the 68000, so
they can read before that base as well as after it. Neither lookup is
restricted to a 256-byte table. Moreover, each `MOVE.B` replaces only the
low byte of its destination register: the existing high byte of that word
participates in the following word-sized XOR.

The following pseudocode preserves those distinctions. `u16` means wrap to
16 bits, `s16` means interpret that word as signed, and `read8` reads one
image byte at the stated runtime address:

```text
counter = u16(counter + 1)
accumulator = u16(accumulator + counter)

mixed_counter = (counter & $FF00) | ((counter + master_tick) & $FF)
product = mixed_counter * accumulator

low = product & $FFFF
low = (low & $FF00) | read8($343CA + s16(low))
other = (accumulator & $FF00) | read8($343CA + s16(accumulator))
low = low XOR other
low = low XOR master_tick
low = u16(low + counter) OR accumulator

D0 = (product & $FFFF0000) | low
```

**Contract:** no incoming register arguments. It mutates the two state words
and returns the mixed value in `D0`; the product's high word survives. `D3`
and `A0` are saved/restored, and all other general registers are untouched.
No statistical properties or use by the live game are claimed.

## Collision-mask display at `$973E..$97B0`

The two entries have a strong diagnostic interpretation because they copy
the game's one-bit collision masks directly into display planes:

| Entry | Enable word | Source pointer | Fixed destination |
| --- | --- | --- | --- |
| `$973E` | `$96DC`, `FighterMaskCaptureEnabled` | `$96CC`, `FighterCollisionBufferPtr` | `$78A00` |
| `$9764` | `$96DE`, second-mask capture enable | `$96D0`, `ShieldCollisionBufferPtr` | `$70A00` |

Either entry returns immediately when its enable word is zero. Otherwise
it adds `$1180`, or 4,480 bytes, to its mask pointer and passes `D7.W=79` to
`ResidualCopyMaskToFourPlanes` at `$978A`.

The collision images have 40 bytes per row. The source therefore starts
at row 112 and covers **80 rows, through row 191**. Each destination is
`$A00` bytes beyond its fixed screen base, so the output occupies display
rows **16 through 95**, across the full 320-pixel width.

For each row, the helper copies twenty source words. Every word is written
to destination offsets 0, 40, 80 and 120, corresponding to all four display
planes. A source zero thus becomes palette index 0 and a source one becomes
palette index 15. These are palette indices, not a guaranteed black/white
RGB pair. The two wrappers target different fixed buffers; they do not
select a destination from the current display/draw pointers or publish a
new screen themselves.

`ShieldCollisionBufferPtr` is the established shared label for the second
mask. In bomb mode it represents the kick-contact strip, so the second
residual entry is named `ResidualDisplaySecondMask` rather than assuming
that it always displays a shield.

**Helper contract:** `A0` points to tightly packed 40-byte mask rows, `A1`
points to an interleaved four-plane destination, and `D7.W` is a raw DBF
rows-minus-one count. It overwrites `D0.W` and `D6.W`, consumes `D7.W`, and
advances `A0` by 40 and `A1` by 160 per row. It does not save those registers.
The two wrappers set up these same scratch registers and have no return
value. Their presence supports describing a diagnostic-style capability;
there is no established command, key sequence or normal call that enables it.

## Data patch and self-erasing restart at `$1C18E`

`ResidualPatchPoseDataAndRestart` is a coherent non-returning instruction
sequence. Its purpose beyond the operations below is unresolved. In
particular, the evidence does not establish an ordinary restart command,
protection trigger or expected player-visible result.

### Exact data modifications

The first loop starts `A2=$48220`, `D7.W=95` and `D6.W=$20`. For iteration
`i=0..95`, it subtracts `$20` from each of these three words:

| Write | Address |
| --- | --- |
| First, postincrementing `A2` | `$48220 + 4*i` |
| Second, postincrementing `A2` | `$48222 + 4*i` |
| Third, displacement from the advanced `A2` | `$4C224 + 4*i` |

The first two writes cover both halves of all 96 longwords in
`FighterPoseOffsets`, `$48220..$4839F`. They are **independent word
subtractions**, without borrow propagation between halves. For example,
the first stored relative offset changes from `$00001F80` to `$FFE01F60`.
This is not equivalent to subtracting `$20` from a longword address.

The third write uses `A2` after both postincrements. It affects 96 words
at four-byte intervals, from `$4C224` through `$4C3A0` inclusive. Those
addresses lie in the fighter graphics/data region, not in the generated
mirrored-offset table at `$57820`. The complete loop performs 288 distinct
word writes and leaves `A2=$483A0` before the next setup instructions.

### Stack replacement, erasure and transfer

After the patch loop, the code sets `A7=$528` and `A2=$1234`. The latter
assignment's wider purpose is not established. It then points `A3` back
at `$1C18E` and uses `D0.W=9` with `CLR.L (A3)+`/`DBF` to clear **ten
longwords**, exactly **40 bytes**:

```text
erased interval:    [$1C18E, $1C1B6)
remaining tail:    [$1C1B6, $1C1C8)
active clear loop:  $1C1BE
final jump:        $1C1C4 -> $600
```

R16 prints the A2 setup as `LEA $1234.W,A2`. The prior disassembler expression
used the unrelated `SaveCopperAudioRegisters` label at that numeric address;
the residual tail neither calls it nor dereferences A2 before the jump.
The real code label is retained. See the [boundary audit](code-boundaries.md).

The erasure covers already-passed instructions, including the opcode of
the self-referencing `LEA`. It does not erase the active clear loop or the
final jump. The sole stored full address of this entry in the image is
that same `LEA` operand at `$1C1B6`.

The final instruction transfers to `RetailImageEntry` at `$600`, whose
existing jump enters `InitializeColdStart` at `$AC0`. That path clears
`StartupInitializedSignature` and enters supervisor startup. The residual
sequence does not execute a 68000 `RESET` instruction, and a successful
normal restart after its preceding data modifications has not been proved.

**Contract:** it takes no register arguments, replaces the stack pointer,
clobbers `D0.W`, `D6.W`, `D7.W`, `A2` and `A3`, and never returns through
the caller's stack. Analysis and rebuilding do not execute this sequence
against game state; its original operations are preserved in the listing.

## Validation

The four proposed ranges were decoded using the existing IRA configuration
and annotations in an isolated scratch build. Source finishing and memory-
rotate decoding were then applied, followed by vasm with `-no-opt -Fbin`.
The complete reconstructed image matches the **362,496-byte reference**
byte for byte, with SHA-256:

```text
009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d
```

This check protects the original bytes, including the title height mismatch,
the generator's mixed operand sizes, the diagnostic copy counts and the
self-erasing restart sequence. The reachability qualifications remain part
of the reconstruction even after a byte-identical rebuild.
