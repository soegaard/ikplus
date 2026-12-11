# Four scenery bytes: stronger bounds, unresolved meanings

R19 adds [native execution evidence](native-runtime.md) covering requested and
ordinary scenery paths. Its logical CPU watchpoints complement the static
bounds below; they do not prove the absence of chipset DMA or aliased accesses.
All four functional meanings remain unresolved.

R16 examines `$1885A..$1885D` beyond their four known direct stores. Their
functional meanings remain unresolved. The new evidence narrows the likely
explanations without assigning invented event or animation names.

The reproducible result is [unresolved-scenery-state.json](unresolved-scenery-state.json).
Its [audit tool](../tools/analyze-unresolved-scenery-state.py) verifies the
complete reference image, the numeric decoded-instruction census, ten local
instruction blocks, nearby effective addresses and bounded indexed accesses.
The [listing annotations](../disassembly/annotations/unresolved-scenery-state.cnf)
add comments and one explanatory banner. They introduce no labels, code ranges
or pointer declarations.

## What the player sees

These bytes sit beside the active scenery fields used by birds, spiders,
crawlers and jumping fish. No separate visible effect has been tied to any
of the four bytes. Their stores occur during scenery reset or ordinary event
selection; that timing alone does not identify them as counters, flags,
animation phases or saved coordinates.

The surrounding water animation has its own established arrays. Following
those arrays is useful because a field could be consumed indirectly without
its absolute address ever appearing in an instruction. The bounded water
accesses examined here do not reach these four earlier bytes.

## What the four stores establish

All four bytes are zero in the pinned loaded image.

| Byte | Direct instruction | Established value and condition |
| --- | --- | --- |
| `$1885A` | `$19328`: `CLR.B` | Zero when execution reaches this part of basic scenery placement. |
| `$1885B` | `$18986`: `CLR.B` | Zero when this part of scenery reset executes. |
| `$1885C` | `$1898C`: `CLR.B` | Zero when this part of scenery reset executes. |
| `$1885D` | `$192CC`: `MOVE.B (0,A0,D0.W),…` | A selected byte from the group-default base; zero on the established bounded entry paths using the loaded table. |

The three clears are unconditional once their instruction is reached. The
fourth store requires a selector qualification, described below. Loaded zeros
and these stores do not establish an invariant for arbitrary execution.

An unaligned search of the entire 362,496-byte image finds each four-byte
absolute address exactly once. The occurrences are `$1932A`, `$18988`,
`$1898E` and `$192D0`, respectively: the address operands of the four known
stores. This is corroborating evidence, not a proof that no computed pointer
can reach a field.

## A complete fixed-address inventory of the decoded listing

The tool checks all **10,020 decoded instructions, covering 40,378 bytes**.
It decodes their explicit effective-address extensions directly from opcode
bytes. Source labels, operand spelling, comments and data-layout formatting
are not inputs to address resolution. A pinned digest of instruction address,
mnemonic and bytes prevents silently dropping an instruction from the survey.

The nearby state window is `$18848..$1894B`, ending immediately before the
entry jump at `$1894C`. It contains **236 fixed-address operands at 234
instruction sites**:

| Operand classification | Count |
| --- | ---: |
| Value read | 97 |
| Value write | 98 |
| Read and modify | 27 |
| Address formation | 14 |

Only the four byte stores listed above overlap `$1885A..$1885D`. There is
no established direct value read, read-modify-write operand, or wider
word/longword access overlapping them. The overlap check uses the complete
operand span, including the register count of a fixed-address `MOVEM`;
it does not merely search for exact starting addresses.

Absolute-short, absolute-long and unindexed PC-relative addresses are
resolved numerically. Register-relative and indexed operands retain their
unresolved base/index information until a separately described local bound
is applied. Operand directions describe functional use of values. This is
not a bus-cycle trace: a `CLR` is classified by its zero-store effect.

There are no fixed `LEA`/`PEA` formations within the scalar prefix
`$18848..$18868`, nor any decoded long immediate constants whose value lies
anywhere in the wider state window. The **14** nearby fixed address formations
all select known water arrays beginning at `$18869` or above. These findings
do not exclude a base computed by arithmetic or obtained through another
pointer.

## Why the ordinary default is zero

The group-default producer is anchored by these instructions:

```asm
        LSR.B   #3,D0                   ; $192C4
        LEA     BasicSceneryGroupDefaults,A0 ; $192C6, base $1936A
        MOVE.B  (0,A0,D0.W),$1885D    ; $192CC, store to $1885D
```

The established incoming paths constrain the whole low word of D0 before
the byte shift:

| Entry path | Incoming D0.W | Group index after `LSR.B #3` |
| --- | --- | --- |
| Ordinary basic choice | `random & 31`, or 0..31 | 0..3 |
| Requested birds | `random & 7`, or 0..7 | 0 |
| Requested fish | `$0018` | 3 |

The four bytes at `$1936A..$1936D` are `[0,0,0,0]`. The adjacent event-ID
bytes at `$19366..$19369` are `[1,2,3,4]`; the next indexed load uses the same
group index with displacement −4. No direct fixed-address write to the
four-byte default table appears in the decoded census.

This establishes the zero written to `$1885D` for those ordinary paths with
the loaded defaults. It does not establish why the game retains a separate
destination byte or what would consume a different value.

### The shift is a byte operation

`LSR.B` leaves D0 bits 8..15 intact. For a hypothetical direct entry with an
unconstrained incoming word, the index is:

```text
index.W = (incoming.W & $FF00) | ((incoming.W & $00FF) >> 3)
address = $1936A + s16(index.W)
```

For example, incoming `$0100` remains `$0100`, so the producer reads
`$1946A`; that location contains `$FC` in the reference image. This is an
explicit raw-entry calculation fixture, not an observed game path. The
ordinary masks and fixed fish value exclude that incoming state.

Enumerating all 65,536 incoming words gives 8,192 distinct effective read
addresses. The envelope is `$1136A..$21289`, with gaps: each high-byte page
can select only low-byte offsets 0..31. None of the four unresolved bytes is
among those exact addresses. Thus even this wider raw-index interpretation
does not supply a consumer of `$1885A..$1885D` through this particular load.

## Indexed water accesses stay above the four bytes

The manifest records **13 bounded work-array views**. The following table
groups related views; endpoints below are inclusive.

| Operation | State bytes accessed | Bound |
| --- | --- | --- |
| Initialize row phases and steps | `$18869..$18892` | D1 counts 20 down to 0; step displacement is 21. |
| Initialize foam-offset work | `$188BE..$188E7` | 21 word stores, then two fixed word seeds inside the same span. |
| Initialize reflection-offset work | `$188E8..$18911` | 21 word stores. |
| Advance phases and read steps | `$18869..$18892` | 21 postincrement rows. |
| Write primary and secondary masks | `$18893..$188BC` | 21 bytes in each array. |
| Write/read reflection offsets | `$188E8..$18911` | 21 words; the painter uses even byte offsets 0..40. |
| Read shoreline masks | 18 selected bytes within `$18898..$188B9` | The loaded 18-word table selects offsets 5..38 from `$18893`. |
| Read foam masks | 11 selected bytes within `$18899..$188BC` | 16 instructions use literal displacements 6..41 from `$18893`. |
| Apply water drift | `$18869..$1887D` | D1 counts 20 down to 0. |

The lowest accessed work byte is `$18869`, twelve bytes after `$1885D`.
These are bounds on the listed work-array operands during their pinned local
loops. They do not make a general assertion about arbitrary framebuffer
pointers, externally changed address registers, or invalid reflection
pattern offsets. The broader rendering contracts remain in
[water-runtime-contracts.md](water-runtime-contracts.md).

The review does not establish new semantic fields in the intervening
unassigned storage. Proximity, zero initialization and source `DS` widths
are insufficient reasons to name additional counters or structures.

## Generic memory reads do not supply a consumer here

The live random service reads memory through signed word indexes. Those
reads must be considered when searching for consumers of apparently
unreferenced data, but their arithmetic envelopes cannot reach these bytes.
The separate residual generator has a higher base and also misses them.

| Read instructions | Base plus displacement | Signed-index envelope before 32-bit wrapping |
| --- | --- | --- |
| `$788E` | `$785C` | `−$7A4 .. $F85B` |
| `$7896` | `$785C+100` | `−$740 .. $F8BF` |
| `$2EBE/$2EC2`, residual body | `$343CA` | `$2C3CA .. $3C3C9` |

The live maxima are below `$1885A`; the residual minimum is above `$1885D`.
Negative sums wrap to high 32-bit effective addresses and do not change that
result. These are address-calculation bounds, not a hardware memory-map
claim. The residual body is considered conditionally; an ordinary live call
path into it has not been established. See
[random-service.md](random-service.md) and [residual-code.md](residual-code.md)
for the separate service contracts.

## Reproduction and remaining uncertainty

```sh
python3 tools/analyze-unresolved-scenery-state.py \
  --image build/reconstructed.bin --source source/ikplus.asm --check
```

Without `--check`, the command regenerates only this topic's JSON file.
With `--check`, it makes no writes and compares the computed manifest with
the maintained one. The default image and source paths are those shown.
The full-image SHA-256, source census and **382 instructions in ten pinned
blocks** make the evidence repeatable after comment and label improvements.

The remaining uncertainty concerns computed addresses outside these bounded
views: arbitrary pointer arguments, mutable stream pointers, unmodeled
register propagation, interrupt interleavings and patched or undiscovered
code. Implicit stack traffic and chipset DMA are not globally modeled.
There is no live-game or hardware validation in this audit, and no
whole-program proof that the four bytes are dead or unused. Their known
stores and tighter access bounds are retained while their meanings remain
open.
