# Bird movement, framebuffer painting and restoration — R13

R13 follows the bird event through its movement gate, endpoint, restoration
and direct CPU painter. It adds **17 internal instruction labels and 15
frame-data labels**, without adding code or pointer ranges. The existing
`BirdFrameBanks` name continues to identify bank 0/frame 0.

The maintained [annotation fragment](../disassembly/annotations/bird-runtime-contracts.cnf)
feeds the single [assembly listing](../source/ikplus.asm). The
[JSON manifest](bird-runtime-contracts.json) records complete instruction
spans, exact data, the sixteen frame records, and bounded model results.
The [analyzer](../tools/analyze-bird-runtime-contracts.py) reproduces them.
The broader [scenery overview](scenery-control.md) and
[selection/periscope audit](scenery-event-contracts.md) supply the callers.

All addresses are Amiga runtime addresses. Subtract `$600` for the offset
in the established 362,496-byte image. This pass uses the saved R2
reconstruction whose SHA-256 matches the recorded unpacked-retail hash:

```text
009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d
```

There is no new disk unpack, emulator session, timing capture or observed
screen in this audit. Painter fixtures supply runtime background, stencil
and framebuffer contents explicitly.

## The three complete entries

| Entry | Runtime span, end exclusive | Bytes | Contract |
| --- | --- | ---: | --- |
| `AnimateFlyingBirds` | `$193E6..$1944A` | 100 | Test the sampled tick; move X; choose endpoint cleanup or painting |
| `RestoreBirdBackgrounds` | `$194EA..$1954E` | 100 | Copy a five-row, four-plane rectangle into both buffers |
| `DrawBirdFlock` | `$1954E..$19696` | 328 | Restore first, save the new destination, clip and paint five mask rows |

These spans contain **139 decoded instructions / 528 bytes**. The 160
bytes between the first and second entry are frame data. The three
longword clip constants following the last entry remain shared data; the
bird painter constructs its two edge masks in registers and does not read
those constants.

## Movement eligibility is tested on every call

`AnimateFlyingBirds` reads `SceneryTick.B` and returns unless its low two
bits are zero. It performs no movement, restoration or painting on a
rejected call. There is no local latch recording whether a tick has
already been serviced: two calls with the same eligible tick can move
twice. The surrounding dispatcher normally increments that byte before
calling the selected event, as documented in the selection audit.

On an eligible call, D2.W is cleared before the site byte is loaded. The
site therefore indexes the direction and endpoint tables as a
zero-extended value. The normal selector provides 0–7. The bird helper
does not mask it again: a supplied byte 8–255 reads adjacent original
storage beyond the declared eight entries. The raw-site model checks
that arithmetic with the painter/restore calls abstracted; it does not
claim those states occur during ordinary play.

Direction byte zero adds one to `SceneryCoarseX.B`; every nonzero byte
subtracts one. Both operations wrap modulo 256. The endpoint comparison
uses the **new** X. An equality match performs, in order:

1. Clear `SceneryEventId.B`.
2. Clear `BirdEventRequested.W`.
3. Call `RestoreBirdBackgrounds`.
4. Return without drawing the endpoint frame.

A mismatch calls `DrawBirdFlock`. The handler does not maintain a separate
flapping counter; the painter derives its frame from the new X.

### Stored paths

The first eight entries of the ordinary placement arrays belong to birds.
Their stored coordinates and color bytes are:

| Site | Start coarse X | Y | Color byte | Step | Endpoint X | Eligible movements to endpoint |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 0 | 0 | 20 | 0 | +1 | 178 | 178 |
| 1 | 174 | 18 | 1 | −1 | 4 | 170 |
| 2 | 174 | 69 | 0 | −1 | 4 | 170 |
| 3 | 0 | 32 | 1 | +1 | 178 | 178 |
| 4 | 0 | 37 | 1 | +1 | 178 | 178 |
| 5 | 0 | 68 | 1 | +1 | 178 | 178 |
| 6 | 174 | 61 | 1 | −1 | 4 | 170 |
| 7 | 174 | 47 | 0 | −1 | 4 | 170 |

One coarse X unit moves the source mask by two screen pixels. For an
explicitly supplied tick sequence increasing by one per call, initial
phases 0/1/2/3 give **709/712/711/710 calls** for a rightward stored path
and **677/680/679/678 calls** for a leftward one. The terminator call is
included. These are finite-model call counts, not observed frames or
elapsed durations. A constant ineligible tick never advances the event.

## Restoration uses the saved address and keeps it

The restorer loads the full `PreviousBirdDrawAddress` longword. Zero
returns immediately. Any nonzero value is normalized with
`ANDI.L #$00007FFE`: bit zero, bit fifteen and all higher bits are removed.
A nonzero pointer can therefore normalize to zero and still perform the
copy. The helper has no local event, X or Y gate.

For each of five rows, it copies four-byte spans at plane offsets
0, 40, 80 and 120 from `BackgroundBitmap+$offset` into both framebuffer
bases `$78000` and `$70000`. The row stride is 160 bytes. Each source
longword is read once for each destination, giving **40 longword reads
and 40 longword stores**. The reads cover 80 distinct background bytes;
the stores cover 80 bytes in each buffer.

The saved pointer is **not cleared** by this function. Endpoint cleanup
therefore leaves it retained after clearing the event/request fields.
The scenery reset has a different role: its literal store at `$189DA`
clears the pointer without performing this restoration. A zero saved
pointer alone does not establish that pixels were erased.

## Drawing restores and saves before it rejects X

Every direct `DrawBirdFlock` call first invokes the restorer. It then
computes the two new destinations and writes the `$78000` destination to
`PreviousBirdDrawAddress`, **before testing either horizontal edge**.
Using byte values X and Y, the address formula is:

```text
buffer + 160*Y + 2*floor(X/8) - 4
```

Consequently, even a call rejected by the later X gate replaces the saved
pointer with a new rectangle that it did not paint. A subsequent call can
restore that rectangle. This order is established by `$1954E`, `$19582`
and the branches at `$195D4/$195E6`.

The separate stencil address is:

```text
$1A324 + ((40*((Y-16) & $FFFF) + 2*floor(X/8)) & $FFFF)
```

The subtraction is word-sized; multiplication is unsigned; the following
addition keeps only the low word. An arbitrary Y below sixteen therefore
does not mean a simple negative stencil-row offset. The helper supplies
no Y-range rejection. The ordinary site Y values in the table above are
the caller's relevant bounded domain.

### Horizontal clipping

The painter sees a zero-extended X byte, so its word comparisons have
these exact domains:

| Coarse X | New five-row painting | First-word mask | Second-word mask |
| --- | --- | --- | --- |
| 0–7 | Return after restore/address/save | — | — |
| 8–15 | Execute | `$0000` | `$FFFF` |
| 16–167 | Execute | `$FFFF` | `$FFFF` |
| 168–175 | Execute | `$FFFF` | `$0000` |
| 176–255 | Return after restore/address/save | — | — |

Every accepted call still executes all **80 word stores**, including
words whose clipped mask is zero. Addressing is flat: at the horizontal
edges, one word of the nominal pair can lie in the neighboring plane or
row. The register mask controls which silhouette bits survive; it does
not suppress those memory accesses.

## Sixteen exact five-word frames

The original data at `$1944A..$194EA` contains four banks of four frames.
Each frame consists of five big-endian words, one 16-pixel one-bit mask
per row. The bank stride is 40 bytes and the frame stride ten.

The source offset is computed as:

```text
(BirdFrameBankOffset + 10*(SceneryCoarseX & 3)) & $FF
```

The final operation at `$19606` is **ADD.B**. The normal selector supplies
bank offsets 0, 40, 80 or 120, selecting the sixteen intended frames.
The painter itself imposes no bank validation. A supplied arbitrary byte
can wrap the addition, select rows across frame boundaries, leave the
160-byte region, or produce an odd address for the later word reads.
The raw-bank model stops after address formation and performs none of
those potentially invalid dereferences.

`frames` in the JSON exposes, for every frame, its name, bank, frame,
start, exclusive end, five words and SHA-256. `BirdFrameBanks` names the
first frame; `BirdBank0Frame1` through `BirdBank3Frame3` name the other
fifteen. The values are preserved data, without inferred source-author
symbols or independently advanced animation state.

## Plane zero is copied across buffers

Each source word is zero-extended to a longword and rotated right by
`2*(X&7)`. The two resulting halves are ANDed with the two stencil words
and their horizontal edge masks. That produces two 16-bit silhouette
masks for each row.

For mask M, color-selection word C (`$0000` or `$FFFF`) and incoming
plane-zero word A from buffer `$78000`, the painter computes:

```text
new plane zero = (A & ~M) | (C & M)
```

It stores that **same result into both buffers**. It does not read buffer
`$70000`'s old plane-zero word for this operation. The three other planes
each use their own buffer's old word ANDed with `~M`.

This distinction matters when describing preservation. Masked-out bits
in planes 1–3 retain each buffer's own contents. Plane zero instead
retains the first buffer's bits and copies them to the second, even when
the mask is entirely zero. At a clipped edge the same rule applies to
the flat-address word that lies outside the nominal plane-zero row.
Fixtures with unequal buffers demonstrate this contract; they do not
establish a visible defect in the original game.

Where a silhouette bit is set, the four planes encode palette index zero
or one. The actual displayed RGB color depends on the separate display
and palette state. The bird routine does not determine it.

## Register boundaries

| Entry/path | Preserved or changed state |
| --- | --- |
| Scheduler, rejected tick | Only D0's low byte and condition codes change; no leaf calls or memory writes |
| Scheduler, eligible tick | D2.W is cleared before loading the site; the chosen leaf determines further clobbers |
| Restorer, zero pointer | D0 receives zero; other data/address registers are retained |
| Restorer, nonzero pointer | D0, D6 and A0–A2 may change; D1–D5, D7, A3–A6 and X are retained |
| Painter | D0–D7, A0–A2, A4 and condition codes may change; A3, A5 and A6 are retained |

These entries have no MOVEM preservation wrapper. Word/byte writes retain
their register's other bits where applicable. The evaluator follows those
widths; it abstracts JSR/RTS using a return stack and does not model their
bus-visible stack traffic.

## Reproduction and verification domains

```sh
python3 tools/analyze-bird-runtime-contracts.py \
  --image /path/to/unpacked-ikplus.bin \
  --source source/ikplus.asm --check
```

Default execution writes only `docs/bird-runtime-contracts.json`.
`--check` compares the generated result and performs no writes. Complete
instruction evidence is pinned by address, mnemonic and literal bytes;
operand-label spellings do not affect the result.

| Model family | Checked domain |
| --- | ---: |
| Tick gate and ordinary sites | 2,048 cases |
| Raw site byte × X byte, leaf calls abstracted | 65,536 cases |
| Stored paths × initial consecutive-tick phases | 32 complete timelines |
| X byte × Y byte destination/stencil arithmetic | 65,536 cases |
| Raw bank byte × four X frame phases, before dereference | 1,024 cases |
| Saved-pointer low words, address prefix only | 65,536 cases |
| Complete restoration, including zero and noncanonical pointers | 8 fixtures |
| Literal CPU painter versus independent word/pixel composition | 3,456 fixtures / 552,960 mask-pixel comparisons |
| Complete restore-before-save-before-clip paths | All 256 X bytes |

Painter fixtures use zero/all-one words and all sixteen source-bit basis
vectors, eight alignments, three edge zones, four stencil pairs and both
color branches. They compare every written framebuffer word and the
complete write footprint against separately expressed contracts. The
backgrounds are deliberately distinct between buffers.

The restricted evaluator bounds each call at 2,048 instructions and
rejects unknown opcodes. It does not model interrupt interleavings,
chipset operations, a shared RNG sequence, reachability of arbitrary
states or wall-clock time.

## Qualifications to the earlier scenery overview

The older bird descriptions should retain the identified artwork and
ordinary path interpretation, while adding these precise qualifications:

- Replace an unconditional “every fourth tick” cadence with the per-call
  low-two-bit test and its ordinary consecutive-tick assumption.
- Say that the endpoint test follows X movement and that cleanup returns
  without painting the endpoint.
- Describe the new saved address as written before horizontal rejection.
- Qualify frame selection with the final byte addition and the caller's
  four valid bank offsets.
- Replace blanket independent-background preservation with the plane-zero
  cross-buffer copy and separate plane-1–3 masking rules.
- Keep the restorer's saved-pointer retention explicit; reset clearing
  and restoration are separate actions.
