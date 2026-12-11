# Scenery reset: exact writes, retained state and forgotten marks

R13 follows `InitializeScenery` at `$1894C` through the complete reset at
`$18958` and its water-table initializer at `$18A1E`. This is a selective
initialization contract. Several animation counters, coordinates and masks
retain their incoming values.

The reset issues **126 memory-write operations**, covering **236 distinct
bytes**. The operations account for 241 written bytes when repeated writes
are counted. Within the two cataloged state windows, **82 of 318 bytes are
retained**. It does not read or write either framebuffer, restore a previous
mark, or run an animation handler.

The [assembly](../source/ikplus.asm),
[annotation fragment](../disassembly/annotations/scenery-reset-contracts.cnf),
[manifest](scenery-reset-contracts.json) and
[analyzer](../tools/analyze-scenery-reset-contracts.py) preserve the exact
addresses and instruction bytes. The
[water contracts](water-runtime-contracts.md) describe the generated masks
and painters; [scenery-event contracts](scenery-event-contracts.md) follow
selection and subsequent periscope initialization.

## Where the reset is called

`InitializeScenery` consists of an absolute `JMP` to `ResetSceneryState`.
The reset's final `RTS` returns to the caller of that stub. The adjacent
`ServiceSceneryInterrupt` at `$18952` is a different tail-transfer stub:
it jumps to the ordinary scenery service at `$18C42`.

The decoded startup call at `$1816` lies on the cold initialization path.
At `$17EA`, startup compares the longword at `$64C` with `$01010202`.
Equality branches at `$17F2` directly to the common tail at `$18C2`, past
the scenery call. Thus the signature-equal startup path does **not** invoke
this scenery reset.

The common tail calls `ClearAndInitializeGameState` at `$191C`. Its
descending byte-clear loop covers `$650..$98B`, which is disjoint from the
scenery state near `$18848` and `$19BCC`. This explains why the session
clear cannot be substituted for the scenery reset. It does not establish
that all later game paths leave scenery untouched; those paths have their
own writers and initialization flags.

## The ordered write groups

| Order | Operation | Exact effect |
| ---: | --- | --- |
| 1 | Store the phase-handler pointer | `$18C7E` goes to `$18848` as a longword |
| 2 | Clear water counters | `$1884D` is cleared **twice**, then `$1884E` and `$1884F` once each |
| 3 | Call the water initializer | Seed 21 phase bytes and 21 step bytes; clear two 21-word work arrays; seed two foam words |
| 4 | Clear seven selected bytes | Event, Y, silhouette color, crawler cursor, basic-event count and unresolved `$1885B/$1885C` |
| 5 | Clear eight selected words | Visitor path, four requests, periscope script index, script cursor and hold |
| 6 | Clear four saved addresses | Bird, fish, crawler and extended-object previous-draw addresses |
| 7 | Clear the landed-leaf history | Sixteen longwords at `$19BD8..$19C17`; the following cursor remains |

The duplicated `$1884D` operation is present in the original instructions.
Its byte is counted once in the distinct write set and twice in the
operational trace. The two foam seed words are first cleared with their
work array, then overwritten with 32. These five repeated byte writes
explain the difference between 241 operational bytes and 236 distinct bytes.

## What resets, and what remains

The complete manifest catalogs all 55 fields and address-based regions
across `$18848..$18937` and `$19BCC..$19C19`. The principal distinctions are:

| State | Reset result |
| --- | --- |
| Water handler pointer, drift window, phase-call and drift counters | Pointer becomes `$18C7E`; counters become zero |
| Water phases and steps | 21 stored seeds and 21 copies of 31 |
| Primary and secondary water masks | **Retained**, 21 bytes each |
| Foam work area | 21 zero words, with words 6 and 7 replaced by 32 |
| Reflection-offset work area | 21 zero words |
| Current event and shared Y | Zero |
| Shared X, animation frame, service tick and motion flags | **Retained** |
| Monochrome color, crawler-site cursor and basic-event count | Zero |
| Selected site, original choice and repeat count | **Retained** |
| Bird frame bank | **Retained** |
| Fish frame tick, period and initialization flag | **Retained** |
| Visitor, fish, bird and periscope request words | Zero |
| Visitor path index | Zero |
| Periscope script index, cursor and hold | Zero |
| Periscope body frame, wake frame and wake countdown | **Retained** |
| Four previous-draw addresses | Zero |
| Shared `LastSpriteDrawAddress` | **Retained** |
| Extended X/Y, initialization flag and visitor frame | **Retained** |
| Sixteen landed-leaf addresses | Zero |
| Landed-leaf cursor at `$19C18` | **Retained** |

The bytes at `$1885B/$1885C` have a verified clear operation but no assigned
animation meaning in this audit. Their address-based descriptions in the
manifest do not introduce speculative source labels. Other unnamed bytes
within the cataloged windows are explicitly recorded as retained.

Setting the current event to zero lets later service enter the scheduler.
That scheduler and the selected handler establish their own next-event
state. Retained values therefore do not, by themselves, demonstrate a
visible fault or an ordinary path that uses stale data.

## The water helper's two indexing directions

`InitializeWaterTables` starts D1.W at 20. Its phase-copy and step-store
instructions use that signed-word index, visiting source bytes
`$18A18` down through `$18A04`. They populate the 21 destination phases
and the following 21 step bytes at matching indexes.

The two work arrays use postincrementing address registers instead.
Their word clears run forward from `$188E8` and `$188BE`. The helper then
writes 32 at `$188CA/$188CC`, corresponding to foam words 6 and 7.
The five remaining seed-storage bytes at `$18A19..$18A1D` are outside the
21-iteration source view.

Neither mask array is cleared. This retains the distinction established
in R12 between zero-filled loaded storage and the effects of a repeated
initializer call. The stored handler pointer is also not a dispatch proof:
the checked service calls `AnimateWaterPhases` directly.

## Forgetting a mark does not erase its pixels

The reset directly clears the four saved draw addresses and the sixteen
landed-leaf addresses. It does not call `RestoreBirdBackgrounds`,
`RestoreSceneryStrip`, or any other painter or restoration entry.

Consequently, a direct call with existing screen pixels preserves those
pixels while forgetting their recorded locations. The shared last-draw
address remains too. This is a local memory contract. The broader cold
startup subsequently prepares artwork and display buffers, so the local
observation must not be presented as a reproduced startup defect.

The landed-leaf loop is particularly easy to misread: A0 starts at
`$19BD8`, and D0.W=15 permits sixteen longword clears. A0 ends at `$19C18`,
but there is no seventeenth store to the cursor word at that address.

## Registers and return flags

| Output | Value at the reset's ordinary return |
| --- | --- |
| D0 and D1 | Incoming high words retained; low words `$FFFF` |
| A0 | `$19C18`, immediately after the leaf history |
| A1 | `$18869`, phase-array base |
| A2 | `$18912`, immediately after reflection work words |
| A3 | `$188E8`, immediately after foam work words |
| D2–D7, A4–A6 | Retained |
| X | Retained |
| N, Z, V, C | `0,1,0,0`, from the last `CLR.L`; `DBF` leaves them alone |

The model abstracts `JSR` and `RTS` as a balanced return-address stack.
It does not simulate physical stack traffic, prefetch, interrupts or
concurrent mutation of the reset's code and seed bytes.

## Reproduction and scope

```sh
python3 tools/analyze-scenery-reset-contracts.py \
  --image /path/to/unpacked-ikplus.bin \
  --source source/ikplus.asm --check
```

The checker pins the full reference image, the 184-byte entry/reset span,
the 66-byte water helper, and 166 bytes of startup support. A further
16-byte literal prefix establishes the session-clear range. Every covered
source instruction must match its bytes, mnemonic and boundary. The reset
interpreter rejects instructions outside its explicit subset.

An independent field/range specification is compared with the literal-byte
interpreter under **256 initial-state fixtures**. Every cataloged initial
state byte visits all 256 values across that set; the fixtures do not
enumerate all combinations of those bytes. Each fixture executes the
entry stub, the direct reset, and a repeated direct reset: **768 complete
executions**. The checks compare the complete supplied memory, general
registers, flags, ordered writes and seed-read addresses, including both
framebuffers and all bytes outside the specified write set.

With unchanged code and seed bytes and no intervening writers, repeating
this local reset has the same memory result. That limited idempotence
does not apply to the entire startup process or other graphics conversion
routines. The audit includes no new retail unpack, emulator run, screen
capture, random-stream measurement or observed elapsed duration.
