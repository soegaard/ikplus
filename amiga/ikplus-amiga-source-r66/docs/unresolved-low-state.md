# R16 unresolved low-state accesses

R19 adds [native execution evidence](native-runtime.md) to this static audit.
The original synthetic fixtures and their limits below are retained. The native
results do not supply a dedicated field meaning, so all three fields remain
unresolved.

The word at `$062C` and the bytes at `$08DA` and `$0903` remain **unresolved**.
The audit establishes their direct writers, their relationship to the session
clear, and exact arithmetic examples in which the shared random service reads
them. It does not establish a dedicated consumer or a player-visible purpose.
Both bytes of the word, `$062C` and `$062D`, are included separately in the
random-read evidence.

The machine-readable evidence is in
[unresolved-low-state.json](unresolved-low-state.json). The maintained
[analyzer](../tools/analyze-unresolved-low-state.py) derives its addresses from
instruction bytes rather than semantic label spellings. The
[annotation overlay](../disassembly/annotations/unresolved-low-state.cnf) adds
comments without naming a new field or creating a code range. The four
unresolved scenery bytes are covered separately in
[unresolved-scenery-state.md](unresolved-scenery-state.md).

## Direct accesses and reset coverage

| Field | Direct instruction | Established effect | Included in session clear? |
| --- | --- | --- | --- |
| `$062C..$062D` | `$19E4`: `CLR.W $062C.W` | Clears both bytes as one word | Neither byte |
| `$08DA` | `$B7A6`: `MOVE.B D0,$08DA.W` | Stores one byte; the ordinary predecessor at `$B7A2` loads `D0.B = 3` | Yes |
| `$0903` | `$7828`: `MOVE.B #0,$0903.W` | Explicitly stores zero after other session setup | Yes |

The session-clear loop loads `D0.W = $033B` at `$77C6`, loads base `$0650`
at `$77CA`, clears `(A0,D0.W)` at `$77CE`, and uses `DBF` at `$77D2`.
It therefore makes **828 descending byte writes**, from `$098B` through
`$0650`, inclusive. Its interval is `[$0650,$098C)`. The explicit clear of
`$0903` is separate evidence even though the earlier loop already covers it.

Storage directives do not change the access widths in this table. In
particular, a disassembler's `DS.W` grouping of zero bytes around `$08DA`
does not establish that the logical field is a word. The known store there
is a byte operation. Nearby byte accesses at `$08D8` and `$0902`, and word
accesses at `$062A`, stop before the unresolved fields.

## What the complete explicit-address survey checks

The analyzer checks the complete current census of **10,020 decoded
instructions, occupying 40,378 bytes**, against the pinned loaded image.
It reuses the opcode/effective-address decoder in the
[scenery analyzer](../tools/analyze-unresolved-scenery-state.py). That decoder
checks instruction extension lengths and produces **11,131 operand records**.
There are **3,689 fixed effective-address operands**, of which **2,122 are
memory reads or writes**. Fixed addresses include absolute-short,
absolute-long and PC-displacement operands. The width of a `MOVEM` memory
operand includes the entire register-transfer span.

Only the three direct instructions in the table overlap these four bytes.
No fixed address-generation operand or decoded immediate effective-address
operand equals any of the four target byte addresses. This last check covers
the immediate operands represented by the decoder; it does not treat every
numeric instruction constant as an address.

Two narrower checks corroborate that result: all **31 nearby aligned
extension-word candidates** are reviewed with their actual access widths,
and the extents of all **37 absolute-address `MOVEM` instructions** are
checked separately. Neither check discovers an additional overlap.

This establishes the fixed-address inventory of the decoded code. It does
not resolve arbitrary register values, stored pointers, raw slot indices,
implicit stack traffic, or every computed address. Instruction fetch and
chipset DMA are outside this memory-access inventory. Special register-only
or predecrement `ABCD`/`ADDX`-family forms have no fixed extension address
and are not represented as resolved memory spans. No whole-program
absence-of-reader claim follows from the census.

## Generic random reads reach every audited byte

The ordinary random-word helper uses a signed word index at both lookups:

```text
k = u16(cursor_before + 1)
first_address = $785C + s16(k)                 ; instruction $788E
first = memory[first_address]
mixed = (k & $FF00) | u8(first + tick)
second_address = $785C + 100 + s16(mixed)      ; instruction $7896
```

Here `u8` and `u16` wrap to eight and sixteen bits; `s16` interprets a word
as signed. The displacement in the second expression is decimal 100,
hexadecimal `$64`. Replacing the low byte does not erase the cursor's high
byte. Consequently, the lookups are not limited to a 256-byte table near
the generator. The full arithmetic contract is described in
[random-service.md](random-service.md).

The following are **synthetic local-call witnesses**. Each row runs twice,
with the nominated target byte set to 0 and then to 1. Other memory starts
from the pinned loaded image except for the specified cursor, tick and
three seed words. The seed words before the call are `$FE50,$FDC5,$FD4D`;
their ordinary increments make them `$0001,$0000,$0000` before the final
result arithmetic. This choice keeps the byte dependency visible.

| Target byte | Lookup | Cursor before | Incremented cursor | Tick | Returned word, target 0 / target 1 |
| --- | --- | --- | --- | --- | --- |
| `$062C` | First, `$788E` | `$8DCF` | `$8DD0` | `$80` | `$8DF3` / `$8DF4` |
| `$062C` | Second, `$7896` | `$8DFE` | `$8DFF` | `$6C` | `$8DDF` / `$8DE0` |
| `$062D` | First, `$788E` | `$8DD0` | `$8DD1` | `$80` | `$8DF3` / `$8DF4` |
| `$062D` | Second, `$7896` | `$8DFE` | `$8DFF` | `$6D` | `$8DE0` / `$8DDF` |
| `$08DA` | First, `$788E` | `$907D` | `$907E` | `$80` | `$90F0` / `$90F1` |
| `$08DA` | Second, `$7896` | `$90FE` | `$90FF` | `$1A` | `$908A` / `$908B` |
| `$0903` | First, `$788E` | `$90A6` | `$90A7` | `$80` | `$90F0` / `$90F1` |
| `$0903` | Second, `$7896` | `$90FE` | `$90FF` | `$43` | `$90B3` / `$90B2` |

For the second-lookup witnesses, the first lookup reads a supplied zero
byte at `$065B` for the `$062C/$062D` rows, or at `$095B` for the
`$08DA/$0903` rows. The selected tick then forms the required low byte of
the second index. For example, `$785C + $64 + s16($8D6C) = $062C`.
The manifest records both lookup addresses and both results for every case.
The low byte of the result also differs in each pair.

All **16 cases** agree between the existing formula model and its separate
register-sized transcription. They assume an uninterrupted call and the
supplied memory. They do not prove that an ordinary session reaches those
cursor/seed combinations, that the fields normally receive 1, or that
changing them creates a particular visible effect. Generic memory sampling
establishes a dependency, not a field's intended ownership. These fields
therefore do not acquire random-state names.

## Why `$0903` is not established as an occupancy-map sentinel

The occupancy map starts immediately afterward at `$0904`, but adjacency
does not make `$0903` a `map[-1]` cell. A conservative local analysis follows
the complete placement body from entry `$7F44` to `$8148`, tracking
`D1.W`, `D2.W` and `A0`. It follows both sides of conditional branches and
allows arbitrary values for untracked byte loads. Each of the five map
accesses has the proved base `A0 = $0904`.

| Instruction | Operation | Conservative index range | Conservative address range |
| --- | --- | --- | --- |
| `$7F6C` | Clear map cell through `D2.W` | 0–39 | `$0904..$092B` |
| `$8066` | Mark occupied cell through `D1.W` | 0–255 | `$0904..$0A03` |
| `$8092` | Read scan cell through `D1.W` | 0–255 | `$0904..$0A03` |
| `$80E4` | Read left-neighbor cell through `D2.W` | 0–255 | `$0904..$0A03` |
| `$8108` | Read right-neighbor cell through `D2.W` | 0–255 | `$0904..$0A03` |

The initial word clears and later resets prevent a high index byte of
`$FF` from reaching those accesses. A byte decrement of zero can produce
word `$00FF`, not `$FFFF`; the actual left-neighbor path also tests `BMI`
before its load. `DBF` updates and its terminal `$FFFF` value are tracked
separately, including the reset before later index use.

These are deliberately broad envelopes. They do not assert ordinary valid
coordinate bounds, loop termination, or safety for arbitrary entry into an
internal stage. They do establish that these full-entry map accesses do
not reach `$0903`. Generic random reads of that byte remain possible as
shown above.

## Reproducing and extending the evidence

Run from the project directory after producing `build/reconstructed.bin`:

```sh
PYTHONDONTWRITEBYTECODE=1 python3 tools/analyze-unresolved-low-state.py --check
```

An external loaded-image reference can be selected explicitly:

```sh
PYTHONDONTWRITEBYTECODE=1 python3 tools/analyze-unresolved-low-state.py \
  --image /path/to/reference-r2.bin --source source/ikplus.asm --check
```

The image must have origin `$0600`, length 362,496 bytes, and SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.
The numeric instruction census is pinned independently of label names.
Without `--check`, the tool rewrites only its own JSON manifest. With
`--check`, it compares the reproduced manifest without writing it.

Remaining useful work is a bounded search for computed aliases, pointer
origins or an additional execution path that gives one of these fields a
specific role. An arbitrary raw index can numerically alias unrelated
storage; such an example needs a justified incoming-state contract before
it can establish a gameplay consumer. No adjacent unnamed field acquired
a demonstrated meaning in this pass.
