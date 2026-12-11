# Shared randomness and unresolved state

The game has one shared random-number service used by many systems. It also
contains a second, separate value mixer for which no normal caller is known.
This chapter keeps those two routines separate and records what is known about
seven still-unresolved state fields.

The important rule is:

> A computed memory read can depend on a byte without giving that byte a
> dedicated purpose.

This matters because the live random service reads bytes through signed,
computed addresses. Such a read does not turn the sampled byte into a named
part of the random generator.

## 1. The live entry points

| Entry | Address | Result |
| --- | ---: | --- |
| `RetailRandomByte` | `$785C` | D0.L is 0 through 255 |
| `AdvanceRetailRandomWord` | `$786A` | D0.L is 0 through 65535 |
| `TitleRandomWord` | `$2E94` | Calls the word entry and returns its result |

`RetailRandomByte` is only a wrapper. It calls the word generator and applies
`ANDI.L #$FF,D0`, so every bit above bit 7 is cleared.

`AdvanceRetailRandomWord` preserves D3 and A0. It returns the result in D0.
Its final `ANDI.L #$FFFF,D0` clears bits 16 through 31. After that instruction:

- N is clear;
- V and C are clear;
- Z says whether the returned word is zero; and
- X keeps the carry from the preceding word addition.

`TitleRandomWord` does not have separate random state. It is a direct wrapper
around `AdvanceRetailRandomWord`.

## 2. Four words make up the live state

| Address | Name | Per-call update | Cleared by new-session setup? |
| ---: | --- | --- | --- |
| `$092E` | `RandomLookupCursor` | add 1 | yes |
| `$7856` | `RandomStateA` | add `$01B1` | no |
| `$7858` | `RandomStateB` | add `$023B` | no |
| `$785A` | `RandomStateC` | add `$02B3` | no |

All four words are zero in the loaded image. They do not stay zero after the
service is used.

The new-session clear covers `$0650..$098B`, so it resets the cursor at `$092E`.
The three state words at `$7856..$785A` are outside that range. Starting a new
game session therefore does **not** restore the complete initial random state.

All callers share these four words. A call made by scenery, sound or the title
changes the values seen by a later AI or bonus-game call.

## 3. Order of one word-generator call

Let `u8` and `u16` mean unsigned wrapping to 8 and 16 bits. Let `s16` interpret
a word as signed. `M[address]` means the byte currently stored at that address.

For one uninterrupted call, the code performs this order:

```text
k = u16(cursor + 1)
a = u16(stateA + $01B1)
b = u16(stateB + $023B)
c = u16(stateC + $02B3)
store k, a, b and c

first = M[$785C + s16(k)]
t = u8(first + M[$0608])
index2 = (k & $FF00) | t
second = M[$785C + 100 + s16(index2)]

low = u8((t XOR second) - (k >> 8))
multiplicand = (k & $FF00) | low
result = u16(multiplicand * a + b) XOR c
```

The decimal displacement in the second read is 100, which is hexadecimal
`$64`.

The byte loads and byte arithmetic change only the low byte of D0. The high
byte of the cursor remains in D0.W and later participates in `MULU`. Replacing
the service with an eight-bit formula would therefore change its output.

## 4. The lookups are live-memory reads

Both indexed reads use a signed word index. They are not restricted to a
256-byte table.

The first address is:

```text
$785C + s16(cursor)
```

The second address is:

```text
$785C + 100 + s16(mixed word)
```

Depending on the word values, those addresses can point into code, data, the
updated random-state words, memory below the loaded image, or wrapped high
addresses. The routine does not mask the address to the program image.

The reads see current memory, not only the original file bytes. The state-word
stores happen before the reads, so an indexed read can observe a value written
earlier in the same call.

The routine also has no local interrupt exclusion. The formula above describes
an uninterrupted call. It does not model an interrupt interleaving with the
state updates and indexed reads.

## 5. Shared use does not imply a probability model

The service is used by title particles, computer decisions, starting positions,
idle variations, result messages, bonus objects, scenery and sampled-sound
pitch changes.

Many callers mask or reject the returned value. That does not establish a
uniform distribution over the remaining choices. In particular:

- one source byte may be consumed and then rejected;
- some paths call the service more than once;
- call order changes later state; and
- the refresh tick and live memory bytes also affect the result.

The source listing therefore describes exact masks and bounds, but does not
claim statistical independence or equal probabilities without separate proof.

## 6. Bounded AI list selection

`RandomAiChoiceIndex` receives an unsigned byte bound in D1. Known callers use
6, 8, 10 or 12.

For each sampled byte it tries:

```text
candidate = sample AND 31
if candidate >= bound:
    candidate = sample AND 15
if candidate >= bound:
    draw another sample and repeat
```

The second candidate reuses the same random byte. A new generator value is
consumed only after both candidates fail.

The routine returns the accepted index in D1.W and restores D0.L. Restoring D0
sets N and Z, so the returned condition codes describe the restored D0 value,
not the index in D1.

A zero bound cannot produce an accepted value and the loop has no fixed retry
limit. Replacing this routine with division or remainder would change both the
choice rule and random-service consumption.

## 7. Seven unresolved state fields

These locations now have stable names, but their purposes remain deliberately
narrow. The known writes do not establish a specific player-visible role.

| Address | Current name | Known direct write | Session clear |
| ---: | --- | --- | --- |
| `$062C..$062D` | `UnresolvedStartupWord062C` | Startup clears one word | outside |
| `$08DA` | `UnresolvedBonusByte08DA` | Ball-bonus setup writes byte value 3 | inside |
| `$0903` | `UnresolvedSessionByte0903` | Session setup writes zero | inside |
| `$1885A` | `UnresolvedSceneryByte1885A` | Basic-event placement writes zero | outside |
| `$1885B` | `UnresolvedSceneryByte1885B` | Scenery reset writes zero | outside |
| `$1885C` | `UnresolvedSceneryByte1885C` | Scenery reset writes zero | outside |
| `$1885D` | `SceneryGroupDefaultByte` | Basic group setup copies a loaded zero default | outside |

`UnresolvedStartupWord062C`, `UnresolvedBonusByte08DA` and
`UnresolvedSessionByte0903` can be reached numerically by the live random
service's broad signed-index address calculation. This is a generic memory
dependency. It does not establish that those bytes are owned by the random
service or explain why their direct writers exist.

`UnresolvedSessionByte0903` is immediately before the scene-speaker occupancy
map at `$0904`. The proved map accesses use base `$0904`; adjacency alone
is not evidence that the byte is a hidden `map[-1]` cell.

For `$1885A..$1885D`, the bounded water and random-address analyses do not
produce reads. That is not a whole-program proof that no computed access can
ever reach them.

A zero loaded value is also not a field meaning. `SceneryGroupDefaultByte`
records its exact producer, not a purpose. The other six names say explicitly
that the storage remains unresolved until a specific reader or visible effect
is established.

## 8. The separate residual mixer

`ResidualGenerateSampleMixedValue` starts at `$2E9C`. It is not the body of
`TitleRandomWord`: the title wrapper returns at `$2E9A`.

The residual routine has two private words:

| Address | Field | Update |
| ---: | --- | --- |
| `$2E90` | counter | add 1 |
| `$2E92` | accumulator | add the updated counter |

It mixes the master tick, multiplies unsigned words, and reads two bytes using
signed word indexes relative to `EffectSampleData` at `$343CA`. Each byte read
replaces only the low byte of its register, so the retained high bytes take
part in the following word XOR.

The routine returns D0.L with the multiplication high word retained. D3 and A0
are preserved. No normal caller or player-visible use is identified, so the
listing describes its operations without presenting it as part of live game
randomness.

## 9. Reading limits

The source establishes instruction behavior, state widths, reset coverage and
known direct accesses. It does not establish:

- a statistical period for the returned sequence;
- equal probability for masked choices;
- a dedicated purpose for a byte merely sampled through a computed address;
- a normal caller for the residual mixer; or
- universal absence of every possible computed alias.

The detailed arithmetic fixtures and historical access audits remain in
[random-service.md](random-service.md),
[unresolved-low-state.md](unresolved-low-state.md), and
[unresolved-scenery-state.md](unresolved-scenery-state.md).
