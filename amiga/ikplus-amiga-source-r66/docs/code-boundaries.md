# R16 decoded code boundaries and candidate limits

The existing **10,020 decoded instructions form 98 contiguous byte spans**.
Every one of their **1,909 direct calls, jumps and branches** targets another
decoded instruction start. Every span ends with `RTS`, `RTE`, `JMP` or `BRA`,
so ordinary sequential execution does not fall through its final instruction
into the following gap.

The targeted search found **no supported additional CPU routine or code
range**. Its results improve the reconstruction by documenting exactly what
was checked, which plausible-looking matches were rejected, and where the
remaining uncertainty lies. Direct-target closure does not establish that all
possible code or all normal-play paths have been recovered.

The [reproducible analyzer](../tools/analyze-code-boundaries.py) emits the
[complete boundary manifest](code-boundaries.json), including all 98 spans,
97 interior gaps and 1,909 direct edges. The
[annotation fragment](../disassembly/annotations/code-boundaries.cnf) explains
the two small return-shaped regions while preserving them as data. It adds no
`CODE`, `PTRS` or label declaration.

All addresses are hexadecimal Amiga runtime addresses. Subtract `$600` to
obtain the corresponding offset in the unpacked image. Range ends are exclusive.

## The bytes covered by this inventory

| Part of the loaded image | Bytes | Interpretation of this count |
| --- | ---: | --- |
| 98 contiguous decoded instruction spans | 40,378 | Already established CPU instructions |
| 97 gaps between those spans | 107,790 | Bytes outside the decoded spans, including established state and tables |
| Trailing region `$248C8..$58E00` | 214,328 | Remaining loaded bytes, including graphics, samples and other existing data |
| **Total loaded image** | **362,496** | Entire pinned reference image |

The **322,118 bytes outside decoded instructions** are not an estimate of
unreconstructed or unexplained content. Much of that storage is already
documented artwork, audio, script data, pointer tables or mutable state.
The first decoded span begins at the image origin, so there is no leading
gap. The trailing region begins with the known disk-completion word at
`$248C8`; the title artwork begins two bytes later at `$248CA`.

Contiguous spans also are not subroutines. A span can contain many functions
and internal entries, while data placed between code can divide a subsystem
into several spans. The [subroutine index](subroutine-index.md) retains the
separate inventory of direct-call targets and their call sites.

## Direct targets and the seven computed transfers

| Encoded direct transfer | Instructions |
| --- | ---: |
| Conditional branches (`Bcc`) | 881 |
| Counter branches (`DBcc`) | 119 |
| Direct calls (`JSR`/`BSR`) | 634 |
| Direct jumps (`JMP`) | 130 |
| Unconditional branches (`BRA`) | 145 |
| **Total** | **1,909** |

Targets are decoded from the original instruction bytes. The checker handles
68000 short and word branches, `DBcc`, and absolute-short, absolute-long and
PC-relative call/jump forms. Absolute-short destinations are sign-extended;
relative displacements use the opcode address plus two as their base.

Each target must coincide with a decoded instruction start. A numeric match
inside an instruction extension or a table does not satisfy this check.
There are **zero undecoded direct targets** and **zero nonterminal span
endings** in the pinned listing.

The seven register-indirect sites remain separate:

| Site | Instruction bytes | Existing selection contract |
| --- | --- | --- |
| `$002AFE` | `4E90` — `JSR (A0)` | Title-stage handler table |
| `$005458` | `4E90` — `JSR (A0)` | Title-puzzle direction table |
| `$00938E` | `4E90` — `JSR (A0)` | Fighter-painter table |
| `$00A5CC` | `4E96` — `JSR (A6)` | Immediate draw/restore callback choice |
| `$00C974` | `4E90` — `JSR (A0)` | Bomb-state handler table |
| `$00D4EC` | `4ED4` — `JMP (A4)` | Music-command table |
| `$01922A` | `4ED0` — `JMP (A0)` | Scenery-handler table |

Their destinations depend on selectors or callback bindings, as documented
in the [dispatch audit](dispatch-tables.md). This boundary inventory confirms
the seven sites and their bytes; it does not invent additional destinations.
Vectors, modified returns and instruction writes retain the separate
[exception/return audit](exception-transfers.md).

A branch edge describes the encoded destination. It does not establish that
the branch condition can be satisfied, that an ordinary game path reaches
the instruction, or that corrupted state cannot alter a later destination.

## Two small regions still preserved as data

| Region | Loaded bytes | Established surrounding control flow |
| --- | --- | --- |
| `$000B32..$000B38` | `4E71 4E75 4E75` | `InstallRestartExceptionVectors` returns at `$B30`; mode dispatch begins at `$B38` |
| `$00AE48..$00AE4A` | `4E75` | The lower-background restore returns at `$AE46`; `RestoreFrameBackground` begins at `$AE4A` |

The six bytes in the first region can be read as `NOP; RTS; RTS`. The second
region contains one additional RTS-shaped word. Neither region has an
established entry from the decoded code. An aligned raw scan for the direct
transfer forms listed below also found no candidate entering either interval.

An isolated return opcode is insufficient evidence for a callable routine.
These bytes therefore remain original data directives. No `Residual...`
routine name or new code classification is assigned merely to reduce the
number of unexplained words.

## Rejected raw-signature inferences

The limited scan found five occurrences of selected return/frame signatures
outside decoded instruction bytes. Three are the RTS-shaped words above.
The other two are explained by established data contexts:

| Candidate address | Apparent instruction word | Actual evidence |
| --- | --- | --- |
| `$002B14` | `$4E56`, resembling `LINK A6` | Low word of the longword pointer `$00004E56` stored at `$2B12` in the title-stage table |
| `$017824` | `$4E73`, resembling `RTE` | Inside the requested music-sample range `$172A8..$187C8` |

The mode-zero descriptor at `$F954` contains `0000 000172A8 0A90`:
sample address `$172A8` and a hardware length of 2,704 words. That range
contains `$17824`. Its PCM bytes do not become a CPU entry simply because
one aligned word resembles an exception return. The existing
[music-data guide](music-data.md) documents the descriptor and sample use.
Likewise, the title pointer is already interpreted as pointer data by the
dispatch path. A plausible opcode does not establish a second code role.

### The `RWAITDONE` value is not an entry proof

A search for complete 32-bit values equal to the even addresses in the two
small regions found one occurrence: `$00000B36` at **`$58324`**. It is the
stored-value field of the loaded counted-name record whose nine-byte payload
is **`RWAITDONE`**. The complete record begins at `$5831C`; its value is at
offset +8 and its payload starts at `$58333`.

The [counted-name audit](counted-name-records.md) already distinguishes those
stored values from proven addresses in this game's code. A mapping between
that record collection and current executable addresses is unestablished.
The numerical coincidence with an RTS-shaped word at `$B36` therefore does
not supply a caller, a code pointer or an original function name for it.

## One further numeric address alias

At `$1C1B0`, the original bytes `45F8 1234` load the absolute-short number
`$1234` into A2. IRA used the unrelated code label at that address and printed
`LEA SaveCopperAudioRegisters.W,A2`. R16 presents the same operand numerically:

```asm
LEA $1234.W,A2
```

The remainder of this residual routine sets up A3, clears its already-passed
prefix and jumps to `$600`. It neither dereferences A2 nor calls `$1234`
before that jump. The wider purpose of the A2 value remains unresolved, and
normal-game entry into this residual routine is still unproved. The genuine
`SaveCopperAudioRegisters` label remains at `$1234`.

The [address normalizer](../tools/normalize-address-expressions.py) separately
checks the operand value and exact encoding. The boundary audit pins the
instruction and subsequent residual-tail bytes without depending on either
symbol spelling. The [residual-code guide](residual-code.md) retains the full
patching and self-erasure contract.

## Exactly what the raw scans cover

The analyzer scans even runtime addresses throughout the loaded image. At
positions outside all decoded instruction bytes, it checks the six exact
opcode words for absolute-short, absolute-long and PC-relative `JSR`/`JMP`:
`4EB8`, `4EB9`, `4EBA`, `4EF8`, `4EF9`, `4EFA`. It finds **zero** candidates.

It separately checks these seven exact word signatures: `RTS`, `RTE`, `RTR`,
`MOVEM.L` save through `-(A7)`, `MOVEM.L` restore through `(A7)+`, `LINK A6`
and `UNLK A6`. The five matches are listed above. This is a signature scan,
not a disassembler or a proof that every possible prologue is absent.

For the two small unclaimed intervals, it scans aligned short/word branch,
`DBcc` and direct call/jump encodings for targets inside those intervals.
For their even addresses, it searches every byte offset for complete
big-endian longword values. These two scans have different scopes and are
reported separately.

Unrecognized instruction forms, alternative boundaries, computed pointers,
modified code and unusual entry mechanisms remain outside what these limited
scans can exclude. The result is **no supported new code found by this pass**.

## Reproduction and validation

Build the source first with [verify.py](../tools/verify.py), then reproduce
the inventory with:

```sh
python3 tools/analyze-code-boundaries.py \
  --image build/reconstructed.bin \
  --source source/ikplus.asm --check
```

Omitting `--check` writes only `docs/code-boundaries.json`. The checker pins
the complete reference image and the address/mnemonic/byte layout of every
decoded instruction. It rejects duplicate, malformed, overlapping or misplaced
instruction rows, undecoded direct targets and nonterminal span endings.

The inventory does not use semantic names or operand spellings. A separate
symbol-renaming check reproduces exactly the same manifest. Focused adverse
cases cover malformed rows, changed byte evidence, missing/duplicate rows,
an undecoded direct target and a fall-through boundary. These checks establish
the audit's stated local conditions; they do not emulate a full game session.

Full assembly comparison remains the independent gate for the emitted bytes.
No new Amiga execution, playthrough or hardware observation is claimed here.
