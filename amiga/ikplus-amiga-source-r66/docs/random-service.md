# Shared random service: exact bytes, state and lookup addresses

R8 follows the live generator through its **twenty core instructions** and
**38 decoded call sites**: 34 calls to the byte wrapper, two calls to the
core, and two calls to the title's word wrapper. It adds internal calculation
names and comments without adding code ranges or changing instructions.

The opcode anchors, caller inventory, address envelopes and bounded examples
are in [random-service.json](random-service.json). The reproducible audit is
[analyze-random-service.py](../tools/analyze-random-service.py); maintained
comments are in [random-service.cnf](../disassembly/annotations/random-service.cnf).
Addresses refer to [the assembly listing](../source/ikplus.asm) and the
known image loaded at `$600`.

## What the player sees

The shared service supplies choices for title particles, AI decisions,
starting positions, idle variations, messages, bonus objects, scenery and
sample pitch. These uses consume the same state. A subsystem can therefore
change later choices simply by making another call, even when its own
result is subsequently overwritten or rejected.

This establishes shared data flow, not a statistical claim. A mask selecting
eight table entries does not by itself establish equal probabilities,
independent choices, or an eight-step repeating sequence. The code, call
order, refresh tick and bytes read from live memory all matter.

## Entry points and register contract

| Address | Entry | Result and relationship |
| --- | --- | --- |
| `$785C` | `RetailRandomByte` | Calls the core, then `ANDI.L #$FF,D0`; result is 0..255 in the entire D0 register. |
| `$786A` | `AdvanceRetailRandomWord` | Returns 0..65535 in D0, with bits 16..31 cleared. |
| `$2E94` | `TitleRandomWord` | Calls the same core and returns without the byte mask. |

The core saves and restores D3/A0; its other calculations use D0. Thus it
returns D0 and condition codes while preserving the other general
registers. The final longword AND makes N=0 and V=C=0; Z reports whether
the returned word is zero. X survives from the preceding word addition.
The byte wrapper performs another longword AND, so Z then reflects the
low byte. Title callers explicitly use `TST.W` when they need the sign of
the low word; the core's final N flag is not that sign.

The separate residual generator at `$2E9C` has its own state and arithmetic.
The live title wrapper returns at `$2E9A`, before that body. See
[residual-code.md](residual-code.md) for its conditional interpretation.

## Four state words, with different reset coverage

| Address | Field | Per-call update | Included in the session clear? |
| --- | --- | --- | --- |
| `$92E` | `RandomLookupCursor` | Add 1 modulo 65536 | Yes |
| `$7856` | `RandomStateA` | Add `$01B1` modulo 65536 | No |
| `$7858` | `RandomStateB` | Add `$023B` modulo 65536 | No |
| `$785A` | `RandomStateC` | Add `$02B3` modulo 65536 | No |

All four words are zero in the loaded image. The explicit stores at
`$786E..$787E` update them before the first indexed byte read. The session
clear at `$77C6..$77D2` clears `$650..$98B`, including both cursor bytes,
but not the three adjacent seed words. Clearing session state therefore
does not, by itself, restore the initial generator state. Neither wrapper
contains a seed reset.

Each odd increment traverses all word values under repeated uninterrupted
updates, but that elementary modular fact does not establish the period
of the returned sequence. Resets affect the cursor differently, while the
tick and memory bytes are additional inputs. The audit does not infer a
whole-game period from the state-word increments.

## The cursor's high byte is used twice

The core first loads the updated cursor into D0.W. Its first `MOVE.B`
replaces only D0's low byte, preserving the cursor's high byte. The
following `ADD.B` also operates only on the low byte; overflow does not
carry into bits 8..15.

Later, the instruction at `$789C` is:

```asm
        SUB.B   RandomLookupCursor.W,D0
```

The `.W` on the address selects the absolute-short address encoding. The
instruction's `.B` still requests a **byte** at `$92E`. Because the cursor
is a big-endian word, this is its **high byte**, not the low byte at `$92F`.
For example, with cursor `$1234`, the subtracted value is `$12`.

That subtraction changes only D0.B. The cursor's high byte is still present
in the unsigned word multiplicand used by the next `MULU`. Replacing the
routine with an eight-bit mixer, or subtracting `cursor & 255`, changes
the result.

## Exact uninterrupted-call arithmetic

Let `u8` and `u16` wrap to eight and sixteen bits, and let `s16` interpret a
word as signed. `M[address]` is a byte of the memory supplied at that read.
The updated state words must already be visible through M, since a lookup
can address those words themselves.

```text
k = u16(cursor + 1)
a = u16(state_A + $01B1)
b = u16(state_B + $023B)
c = u16(state_C + $02B3)
store the four updated words

first = M[$785C + s16(k)]
t = u8(first + M[$608])
index2 = (k & $FF00) | t
second = M[$785C + 100 + s16(index2)]

low = u8((t XOR second) - (k >> 8))
multiplicand = (k & $FF00) | low
word_result = u16(multiplicand * a + b) XOR c
byte_result = word_result & $FF
```

The displacement **100 is decimal**, encoded as `$64`. The second lookup
occurs before the XOR and subtraction. The real `MULU` produces a 32-bit
product; the later word addition and XOR affect its low word, and the
final AND discards its high word. The formula above preserves the final
result without treating the multiplication as signed.

This is a local contract for an uninterrupted call. The routine does not
mask interrupts or copy all state into an immutable private record. The
reviewed callers include foreground paths and interrupt-side services;
the audit does not simulate interleaving between them or the stack-memory
writes made by the save/return sequence.

## The lookups are not confined to a 256-byte table

Both indexed loads use a signed word index. The Motorola
[M68000 Family Programmer's Reference Manual](https://www.nxp.com/docs/en/reference-manual/M68000PM.pdf),
section 2.2.7, describes that sign extension in the indexed addressing
calculation. Nothing in these instructions masks the index to eight bits.

Over all possible index words, the address calculations have these ranges:

| Read | Mathematical sum before 32-bit wrapping | Possible addresses outside the supplied image |
| --- | --- | ---: |
| `$788E`, base `$785C` | `−$7A4 .. $F85B` | 3,492 |
| `$7896`, base `$785C+100` | `−$740 .. $F8BF` | 3,392 |

Negative sums wrap in the address calculation: the first minimum is
`$FFFFF85C`. These are effective-address results, not a claim about which
physical device supplies a byte on a particular Amiga configuration.
The known loaded image covers `$600..$58DFF`; it does not supply the
negative/high addresses or the lower memory below `$600`.

The second row describes its index's arithmetic envelope. Its actual low
byte depends on the first read and tick, so it is not an independent random
selection from every address. Likewise, these ranges do not establish that
all index states occur in an ordinary play session.

Even an address inside the loaded range need not retain its file byte.
For example, cursor `$FFFA` makes the first lookup read `$7856`, the newly
updated high byte of state A. Cursor `$FFFF` reads the newly updated low
byte of state C at `$785B`. A correct model must expose those stores before
performing the reads.

## Checkable examples with explicit memory assumptions

The JSON includes ten bounded examples. Each begins with specified state
and tick values and uses the loaded-image bytes for other known locations.
These are calculation fixtures, not a captured startup sequence.

With all four state words and the tick set to zero, one uninterrupted call
updates the state to `$0001,$01B1,$023B,$02B3`. It reads `$B9` at `$785D`,
then `$30` at `$7979`, and returns word **`$EB47`**, or byte **`$47`** through
the byte wrapper.

With incoming cursor `$7FFF`, the updated cursor `$8000` instead requests
the first byte at `$FFFFF85C`. The reference-image model reports that byte
as unknown. It does not insert zero, wrap the lookup within the file, or
claim a resulting game failure. A second example reaches a known first
address but an unknown second address, illustrating why checking only the
first lookup is insufficient.

## Call-site inventory and consumption

The manifest records all 38 decoded call instructions and their exact bytes.
The 34 byte-wrapper sites span audio, title effects, pause behavior, results,
round setup, AI, message decorations, idle control, high scores, both bonus
games and scenery. The two title-wrapper callers are `$2F4E/$2F74`.
The two direct core calls are the wrappers themselves.

These are instruction-site counts. A loop can execute one site many times:
the AI bounded-choice helper can retry, particle setup repeats within its
record loop, and fragment setup requests separate X and Y values per
fragment. Conversely, a site can be skipped by mode or state gates.

Some callers retain several decisions from one value, such as the fish's
position and motion flag, or the ball's initial sprite phase and kind.
Others make a second call, such as the periscope's script and position.
The latter are separate draws from the shared sequence; statistical
independence is not established.

## Reproduction and limits

```sh
python3 tools/analyze-random-service.py --image build/reconstructed.bin --check
```

The audit checks 29 exact opcode anchors and all 38 decoded call sites.
It compares a closed-form calculation with a register-sized transcription
for **65,536 synthetic cursor cases**, varying the state and tick fixtures.
This covers every cursor word, not every combination of the four state
words and all memory contents. The ten loaded-image examples separately
exercise ordinary reads, state aliases, wrapping and explicit unknown memory.

No game session, interrupt scheduler, hardware memory map or statistical
quality test is simulated. The source retains the original arithmetic and
all known bytes; the new names explain the contract without replacing it.
