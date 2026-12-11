# Title particles: construction, boundary response and ordered painting (R11)

R18's [particle-field guide](particle-fields.md) connects this layout to named
operands in the three particle bodies. It preserves the six postincrement
initialization writes, the MOVEM addressing forms and every instruction byte.

The introductory point effect uses **300 mutable records of twelve bytes each**.
Its painter erases one record's previous pixel, decides whether that record is
active, updates its coordinates, and draws its new pixel before visiting the
next record. This ordering matters: a later record can erase a pixel that an
earlier record just drew. The system has no pixel ownership count and does not
save the background under a point.

The initializer also contains a consequential operand-width detail. It forms
an unsigned 32-bit magnitude product, then compares **only the signed low
word** with `$2000`. Large products can pass. Replacing this with an ordinary
unsigned product cap would change the reconstructed behavior.

This guide derives the contracts from the saved retail image at origin
`$0600`, length 362,496 bytes, SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.
Runtime addresses are used throughout, and ranges end exclusively. The
[manifest](title-particle-contracts.json) contains original opcode blocks,
table bytes, source instruction checks and finite-model results. The
[annotation fragment](../disassembly/annotations/title-particle-contracts.cnf)
adds internal labels and explanatory banners to the readable
[assembly](../source/ikplus.asm), with no new code or pointer ranges.

The [title presentation guide](title-presentation.md) supplies the wider
stage, Copper and palette context. This chapter checks the record-producing
and record-consuming instructions and the immediate calls needed to interpret
them. It does not report a new unpack, game execution, display capture,
wall-clock duration, or observed interrupt interleaving.

## Complete entry boundaries

| Entry | Range | Bytes | Instructions | Contract checked here |
| --- | --- | ---: | ---: | --- |
| `TitleRandomWord` | `$2E94..$2E9C` | 8 | 2 | Call the shared random-word core and return |
| `InitializeTitleParticles` | `$2F1E..$2FBA` | 156 | 54 | Construct all 300 records if the rejection loops terminate |
| `RedirectTitleLeadingParticles` | `$2FE2..$306C` | 138 | 33 | Replace only the first 25 velocity pairs |
| `StepAndDrawTitleParticles` | `$308E..$312C` | 158 | 46 | Ordered erasure, gating, stepping and plane-three drawing |
| `TitleStageFinishParticleMotion` | `$4E20..$4E36` | 22 | 5 | Paint, then compare the stage count with five |
| `TitleStageFadeParticleAccent` | `$4E56..$4E6A` | 20 | 5 | Fade toward the accent target, then paint |
| `TitleStageFadeParticlesToBlack` | `$4E8A..$4E9E` | 20 | 5 | Fade toward zero, then paint |
| `RetailRandomByte` | `$785C..$786A` | 14 | 3 | Call the shared core and clear all result bits above bit seven |

These eight ranges total **536 bytes and 153 instructions**. Every byte of
each range is compared with a literal opcode block; the maintained source
must also contain contiguous complete instructions with matching byte
comments. Ten additional blocks anchor the foreground initializer call, the
stage counter/reset, the conditional redirection path, the palette helper's
D6 use, and the complete random core needed to establish wrapper register
preservation. These support blocks do not expand this chapter into a fresh
analysis of all title stages or the random generator.

The data boundaries remain distinct:

| Data | Range | Size | Interpretation |
| --- | --- | ---: | --- |
| Three start patterns | `$2EDC..$2F0C` | 48 bytes | Each is four X words followed by four Y words |
| Four start-pattern pointers | `$2F0C..$2F1C` | 16 bytes | Absolute pointers, including a repeated pointer |
| Pattern selector | `$2F1C..$2F1E` | 2 bytes | Mutable word, initially zero |
| Two direction sets | `$2FBA..$2FDA` | 32 bytes | Eight signed X/Y word pairs in two sets |
| Direction pointers | `$2FDA..$2FE2` | 8 bytes | Two absolute pointers |
| Padding before masks | `$306C..$306E` | 2 bytes | Zero word |
| Pixel masks | `$306E..$308E` | 32 bytes | `$8000,$4000,...,$0001` |
| Particle records | `$312C..$3F3C` | 3,600 bytes | Constructed at runtime; all zero in the saved image |
| Accent target | `$4E36..$4E56` | 32 bytes | Sixteen color words, only entry 13 nonzero (`$0E0E`) |
| Black target | `$4E6A..$4E8A` | 32 bytes | Sixteen zero color words |

The two DBF loops at `$2FB4` and `$3126` establish the record count and
end address. An older generated label at `$3D52` lies inside record 259,
at its Y word; it is not an array boundary. The remaining zero-filled
workspace after `$3F3C` is outside these 300-record loops.

## The six-word record

| Byte offset | Stored value | Writer and reader behavior |
| ---: | --- | --- |
| `+0` | X coordinate, Q6 word | Initializer selects a pattern value; painter adds a signed word increment |
| `+2` | Y coordinate, Q6 word | Same, with a separate vertical interval |
| `+4` | Signed X increment | Initializer halves a candidate; redirection replaces it; painter may negate it |
| `+6` | Signed Y increment | Same |
| `+8` | Previous 16-bit mask | Initialized to zero; active painter stores the newly selected mask |
| `+10` | Previous byte displacement | Initialized to zero; painter addresses a word at `$70078 + signed16(displacement)` |

Q6 means that **64 internal units equal one pixel**. This is different from
the bonus-ball 8.8 representation. The record does not contain an object
pointer, a color word, a lifetime, or a background copy. Its previous mask
and displacement are just enough to clear the plane-three bit remembered
from its earlier draw.

`MOVEM.W (A0),D0-D5` at `$30A2` sign-extends all six words to full data
registers. Subsequent word-only arithmetic can change a low word's sign
without updating its high word. The distinction is observable in returned
scratch registers even though the painter uses the low words for its
coordinate calculations and indexed addressing.

## Starting arrangements and the selector word

The initializer reads the old selector at `$2F1C`, increments that stored
word, and selects a pointer with `((old_selector << 2) & $000C)`. Selection
therefore uses the **old low two bits**, while the stored selector increments
modulo 65,536. It does not pass a seed into the random generator or reset the
shared random state.

The four pointer slots select three physical patterns:

| Old selector modulo 4 | Pointer | Pattern slots 0, 1, 2, 3 in integer pixels | Records using each slot |
| ---: | --- | --- | --- |
| 0 | `$2EEC` | `(160,100)`, `(160,100)`, `(160,100)`, `(160,100)` | 76, 76, 74, 74 |
| 1 | `$2EFC` | `(100,80)`, `(210,80)`, `(210,145)`, `(100,145)` | 76, 76, 74, 74 |
| 2 | `$2EDC` | `(112,100)`, `(160,100)`, `(215,100)`, `(160,100)` | 76, 76, 74, 74 |
| 3 | `$2EEC` | Same center pattern as selector 0 | 76, 76, 74, 74 |

Each physical pattern stores `X[0..3]` first, then `Y[0..3]`. The two reads
at `$2F44/$2F48` use the same byte displacement, with the Y read eight bytes
later. They do not read interleaved X/Y pairs.

The descending DBF counter begins at 299. Its masked displacement is
`D7 & 6`, giving pattern-slot order:

`1, 1, 0, 0, 3, 3, 2, 2, 1, 1, 0, 0, ...`

There are 300 records, which is not a multiple of the eight-record repeat.
Slots 0 and 1 are used 76 times each; slots 2 and 3 are used 74 times each.
Thus the horizontal arrangement contains 76 starts at X=112, 150 at X=160,
and 74 at X=215. These are initial record populations derived from the
table and loop, not a measured distribution of visible pixels: many records
can occupy the same pixel.

## Constructing velocities: signed low-word rejection

`TitleRandomWord` at `$2E94` calls the established shared generator at
`$786A`. Its result is `D0.L=$00000000..$0000FFFF`; the core restores D3/A0
and leaves the remaining general registers, other than D0, untouched.
The wrapper does not fall through into the residual generator at `$2E9C`.
The existing random-service analysis remains the authority for the core's
live-memory indexing, state updates and dependence on other callers.

For each axis, the initializer interprets a random word in two parts:

\[
v = (r \mathbin{\&} 255) -
\begin{cases}
256 & \text{if bit 15 of }r\text{ is set},\\
0 & \text{otherwise.}
\end{cases}
\]

This yields a candidate in `-256..255`. It is not a sign extension of the
low byte. For example, `$00FF` produces `+255`, `$8000` produces `-256`,
and `$80FF` produces `-1`. Bits 8–14 do not affect this conversion. Every
possible signed candidate corresponds to 128 possible raw input words.

D4.W and D5.W retain signed X and Y candidates. D1.W and D2.W hold their
absolute magnitudes, and D6.W accumulates their bitwise OR. The rejection
loop begins again for both axes if that OR is below 32.

At `$2FA0`, `MULU D1,D2` produces the full unsigned magnitude product in
D2.L. The following instructions are `CMPI.W $2000,D2` and `BGT`, so the
second acceptance condition is:

\[
\operatorname{signed16}(|v_x|\,|v_y|)\le8192.
\]

The complete local condition is therefore:

\[
(|v_x|\mathbin{\vert}|v_y|)\ge32
\quad\text{and}\quad
\operatorname{signed16}(|v_x|\,|v_y|)\le8192.
\]

Within the actual magnitude domain `0..256`, the product can reach 65,536.
The product comparison rejects `$2001..$7FFF`; products `$8000..$FFFF`
have negative signed low words, and `$10000` has low word zero. Those large
products pass this comparison. The separate OR test must still pass.

| Candidates X,Y | Magnitude OR | Full product | Signed low word | Result |
| --- | ---: | ---: | ---: | --- |
| `31,0` | 31 | 0 | 0 | Reject at the OR test |
| `32,0` | 32 | 0 | 0 | Accept; store increments `16,0` |
| `128,128` | 128 | `$4000` | 16,384 | Reject at the product test |
| `192,192` | 192 | `$9000` | −28,672 | Accept; store `96,96` |
| `−256,−256` | 256 | `$10000` | 0 | Accept; store `−128,−128` |
| `−1,32` | 33 | `$0020` | 32 | Accept; store `−1,16` |

`ASR.W` then halves each accepted signed candidate with floor rounding.
For negative odd inputs, this differs from truncation toward zero:
`-1` stays `-1`, and `-255` becomes `-128`. Initial stored components are
`-128..127`. A later reversal can produce `+128`.

The analyzer enumerates all **262,144 signed candidate pairs**. It finds
3,969 rejected by the OR test, 121,000 rejected by the signed product test,
and 137,175 accepted. Of the accepted pairs, 40,185 pass with full products
at least `$8000`. After halving, 34,677 distinct stored velocity pairs remain.
These are counts over an explicitly supplied algebraic domain. They make no
claim that the memory-dependent generator produces independent or uniformly
distributed consecutive results.

There is no attempt counter or rejection limit. A returned initialization
has filled all 300 records and consumed at least 600 random-word calls, but
the exact count depends on rejected pairs. An indefinitely rejecting input
stream would remain in the loop. The synthetic initializer checks supply
eventually accepted pairs and label those values as model inputs.

## Redirection changes only the first 25 velocities

`RedirectTitleLeadingParticles` begins with a zero-extended random byte.
Its bit 7 selects one of two arms. Neither arm moves a coordinate, erases a
pixel, or changes previous-pixel metadata. Each visits records 0–24, writing
only `+4` and `+6`, and returns with A1 at `$3258`.

When bit 7 is clear, bit 2 selects one of the two actual direction tables.
Each record then consumes one further random byte; bits 2–3 select a pair:

| Pair index | Set A at `$2FBA` | Set B at `$2FCA` |
| ---: | --- | --- |
| 0 | `(64,64)` | `(64,0)` |
| 1 | `(−64,−64)` | `(−64,0)` |
| 2 | `(−64,64)` | `(0,64)` |
| 3 | `(64,−64)` | `(64,0)` |

The fourth Set B pair repeats `(64,0)`. There is no `(0,-64)` pair in that
set. The analyzer retains this stored asymmetry. This arm consumes 26
byte-service calls including its initial selector call.

When bit 7 is set, each record consumes separate bytes for X and Y:

- X magnitude is `(byte & $7F) | $20`, giving **32–63 or 96–127**.
- Y magnitude is `byte & $7F`, giving **0–127**.
- A negative old component negates the new magnitude. Zero follows the
  nonnegative arm.

The X formula does not select every integer from 32 through 127; bit 5
must be set. Negating a zero Y magnitude still gives zero. This arm consumes
51 byte-service calls including its initial selector call.

The main title stage calls the painter at `$2BC6` **before** its possible
redirection at `$2C1A`. Moreover, the earlier raster-increment branch at
`$2C08` returns before reaching the equality test. Consequently the precise
statement is: redirection occurs on the reached equality-300 path after
that call's painting. It is not an unconditional promise that every possible
invocation with stage count 300 redirects the group.

The branch uses `BTST` on the byte addressed at `$608`. Since `$608` is the
base of a word in big-endian memory, it should not silently be rephrased as
the parity of the word's low byte. The support model supplies the tested
byte bit and raster word explicitly; it does not infer their runtime
relationship or reconstruct a live schedule.

## One painter visit: erase, gate, move, draw

The loop processes records in increasing address order. D7 begins at 299,
so the comparison `D7 >= 275` identifies the first 25 records. For each
record, the instructions perform these operations in order:

1. Sign-extend all six words into D0–D5.
2. Complement D4.W and AND that word with the destination at
   `$70078 + signed16(D5.W)`. **This erase occurs for every record.**
3. Read the signed stage timer and apply the movement gate.
4. For an active trailing point, complement D4.W again and OR the old mask
   back into the same word immediately after erasure.
5. Step X, then Y, applying each axis's boundary response.
6. Store the updated X, Y, X increment and Y increment.
7. Convert Q6 positions into a new word displacement and mask, then OR the
   mask into plane 3.
8. Store the new mask/displacement at `+8/+10`, advance twelve bytes, and
   continue.

The timer comparisons are **signed word comparisons**:

| Stable signed timer supplied to the painter | Erased records | Stepped and newly drawn records | Old masks immediately restored |
| --- | ---: | ---: | ---: |
| Negative, or 0–299 | 300 | All 300 | None |
| 300–389 | 300 | First 25 | None |
| 390–32,767 | 300 | First 25 | First 25 |

The negative-word row records the literal comparison semantics, without
asserting that the ordinary stage reaches negative counts. The main
particle-stage handler itself requests advancement instead of painting when
its signed count exceeds 450. Other wrappers call the same painter with
their own stage count.

Inactive records are not deleted or cleared. All six of their stored words
remain unchanged after their previous pixel is erased. Subsequent calls can
erase the same stale location again. The dispatcher clears the timer on a
stage advance, so the later particle wrappers can move those records again
from their retained state.

The timer is not copied to a local register for an entire pass. The code
reads it separately for each record, and reads it again for the leading
group's trail test. The table above and the finite models assume a stable
timer during a call. They do not assert an actual interrupt interleaving.

### Shared pixels and trails

An initial zero mask still causes an AND.W read/write at the initial zero
displacement, `$70078`; the value is preserved by the all-ones complement.
No branch skips that access.

With valid metadata, erasure clears one bit of plane 3. It does not know
whether another record also uses that pixel. For example, the checked
synthetic collision places an active record's new point at `(101,80)` and
gives later inactive record 25 the same location as its remembered old
pixel. Record 0 draws the point; record 25 subsequently erases it. Record 0
still remembers the location even though the bit is clear at the end of
the pass.

Trail mode restores the current record's old mask immediately after its
erase and then adds a new point. This preserves that record's old bit at
that moment. It does not protect it against later records, including the
275 inactive records that continue erasing stale metadata. The manifest's
word-memory model is compared with an independent ordered pixel-set model
to exercise this behavior.

## Boundary response: cancel the failed addition

The accepted fixed-point intervals are:

| Axis | Lower inclusive | Upper exclusive | Integer pixels reached after shifting by six |
| --- | --- | --- | --- |
| X | `$1540` = 85 × 64 | `$3980` = 230 × 64 | 85–229 |
| Y | `$0B40` = 45 × 64 | `$2580` = 150 × 64 | 45–149 |

Each axis first adds its signed word increment. If the candidate is outside
its interval, the code negates the increment and branches back to the
**addition**, leaving the failed candidate in the coordinate register.
The second addition cancels the first:

\[
(\text{old position}+v)+(-v)=\text{old position}.
\]

For a legal old coordinate and the reachable local speed domain
`-128..128`, the axis therefore has this behavior:

- If `old + increment` is legal, keep that candidate and the increment.
- Otherwise keep the old coordinate and retain the negated increment for
  later visits.

It does not immediately move the point an equal distance inward on that
same visit. The other axis is still processed independently: an X rejection
does not cancel a legal Y step.

All actual start-pattern coordinates lie inside the intervals. The analyzer
checks every legal fixed-point X or Y coordinate against every velocity
from -128 through +128: **4,112,000 cases**. Every axis terminates after
one or two additions, and the two implementations agree on the resulting
coordinate and signed increment.

This finite domain is essential. The code is not a general clipping or
repair helper. An invalid starting coordinate zero with increment one
alternates between zero and one, both outside either interval. Such a
record would loop indefinitely in the boundary response. The guide does
not claim arbitrary corrupted coordinates are made safe.

## Physical word and bitplane addressing

After storing the new motion state, the painter shifts X and Y right by
six as words. For valid positions, this produces positive integer pixels.
It then computes:

\[
\begin{aligned}
\text{mask} &= \text{word}[\$306E+2(\text{pixelX}\mathbin{\&}15)],\\
\text{byte displacement} &=160\,\text{pixelY}
                         +2\left\lfloor\frac{\text{pixelX}}{16}\right\rfloor,\\
\text{destination word} &=\$70078+\text{byte displacement}.
\end{aligned}
\]

The actual masks descend from `$8000` to `$0001`, selecting left-to-right
pixels within a big-endian word. A full four-plane scanline occupies
160 bytes: four 40-byte plane spans. `$70078` is `$70000 + 120`, so every
legal new point addresses **plane 3 of the fixed `$70000` display buffer**.
The routine does not sample the mutable drawing-buffer pointer.

The 145 × 105 pixel domain contains 15,225 distinct points and occupies
1,050 distinct destination words. Displacements range from `$1C2A` through
`$5D3C`; word start addresses range from `$71CA2` through `$75DB4`.
These limits describe the possible extrema, not one continuous span of
words touched on a call. A single active record writes one selected word.

Drawing sets palette-index bit 3 while preserving every lower-plane bit.
For lower-plane index `k` in 0–7, setting the bit produces `k+8`, and
clearing it produces `k`. It is therefore too narrow to say every point
necessarily changes a black pixel to palette index eight. The effect can
coexist with lower-plane content. The static contracts identify index-bit
operations, without claiming a live RGB appearance.

The previous metadata has no corresponding validation. Erasure uses the
stored displacement as a signed word index even before checking the stage
timer or current coordinates. A malformed previous mask can clear more
than one bit; a malformed previous displacement can address outside the
legal point area. The ordinary initialized-and-updated domain yields a
zero or one-hot mask and a zero or valid positive displacement. The
finite pixel models explicitly use that domain.

The framebuffers are outside the loaded reference image. The analyzer does
not read hypothetical framebuffer contents from that file. It supplies
synthetic plane-three memory and compares the resulting operations.

## Return registers and operand widths

These routines do not return a Boolean success result. The following
registers are scratch or retained machine state, and callers must respect
their actual operand widths.

### Initializer

On a completed 300-record initialization:

| Register | Returned value |
| --- | --- |
| A0 | `$3F3C`, one past the record array |
| A1 | Selected start-pattern pointer |
| D0.L | Zero-extended 16-bit representation of the last accepted Y candidate, before halving |
| D1.W | Absolute last X candidate; D1's incoming upper word survives |
| D2.L | Full unsigned last magnitude product, up to `$00010000` |
| D4.W, D5.W | Last stored X/Y increments; incoming upper words survive |
| D6.W | Last magnitude OR; incoming upper word survives |
| D7.W | `$FFFF`; incoming upper word survives |
| D3, A2–A6 | Preserved in full |

For example, a final Y candidate of -256 leaves `D0.L=$0000FF00`, while
the stored Y increment is -128. When both final magnitudes are 256,
`D2.L=$00010000`, even though the signed comparison just accepted its
zero low word. D4 and D5 should not be treated as freshly sign-extended
32-bit velocities.

### Redirection

Both arms preserve D1–D6 and A3–A6, return A1=`$3258`, and leave D7's low
word `$FFFF` while retaining its incoming upper word. The table arm leaves
A0 at its selected direction set, A2 at `$2FDA`, and D0.L at the final pair
byte displacement, 0, 4, 8 or 12. The sign-retaining arm preserves A0/A2
and leaves D0.L as the **zero-extended word** representing the last signed
Y increment. For example, -127 is returned as `$0000FF81`.

### Painter

Every completed call returns A0=`$3F3C`, A1=`$70078`, A2=`$306E`, and
D7.W=`$FFFF`. D7's incoming upper word remains. D6 and A3–A6 are untouched.
D0–D5 describe the final record's scratch work, which depends on its gate:

| Final record's path | D0/D1 | D2/D3 | D4 | D5 |
| --- | --- | --- | --- | --- |
| Active | D0.L is horizontal byte displacement 10–28; D1.L is the new positive byte displacement | Loaded by sign-extending old velocity words, then possibly negated as words only | New mask in low word; upper word still sign-extends the **previous** mask | Sign-extended previous displacement |
| Inactive | Sign-extended unchanged X/Y words | Sign-extended unchanged velocity words | Low word is complemented previous mask; upper word still sign-extends the uncomplemented mask | Sign-extended previous displacement |

For a stable ordinary count at least 300, the final record is inactive even
though the first 25 records moved. Its returned registers do not describe
the last active point.

Two examples show why longword interpretation is unsafe:

- A velocity word -64 loads as `$FFFFFFC0`; `NEG.W` changes it to
  `$FFFF0040`. Its low word now means +64, while its full longword is still
  negative.
- An old zero mask loads D4 as zero. A new `$8000` mask loaded with
  `MOVE.W` leaves D4.L=`$00008000`, not `$FFFF8000`. Conversely, an old
  `$8000` mask leaves the upper word `$FFFF` even when the new mask is small.

### Immediate stage wrappers

`$4E20` calls the painter before testing whether the signed stage count is
at least five. It then optionally writes the advance request. This is a
counter threshold, not a measured duration or a claim of exactly five
painter calls under every dispatcher history.

`$4E56` supplies the target at `$4E36` with interval D0.W=4, calls the
shared palette helper, and then calls the painter. `$4E8A` supplies the zero
target at `$4E6A` with interval five and uses the same ordering. The painter
still runs on a call in which the palette helper has just requested a stage
advance. The dispatcher applies advancement and timer reset later.

The complete fade wrappers do not inherit the painter's D6 preservation:
the preceding palette helper can use D6.W and leave it `$FFFF` after an
update. Their caller must account for both subroutine calls. No broader
register-preservation promise for the palette helper is added here.

## Reproducible checks and their limits

Run the analyzer against the saved reference image:

```sh
python tools/analyze-title-particle-contracts.py --image /path/to/reference-r2.bin
python tools/analyze-title-particle-contracts.py --image /path/to/reference-r2.bin --source source/ikplus.asm --check
```

The first form writes only `docs/title-particle-contracts.json`. `--check`
recomputes and compares that manifest without writing. A changed hash,
instruction range, byte anchor, decoded direct call site, maintained-label
collision, table invariant or finite-model result is an error.

The reproducible checks include:

- All 65,536 input random words, and all 262,144 representative signed
  candidate pairs, including high-product acceptance and negative rounding.
- All 65,536 pattern-selector words, the exact 300-record pattern order,
  and four initialized-array fixtures built from stated supplied random
  words.
- All 256 redirection selector bytes, all 512 direction-table byte cases,
  and 65,792 old-speed/random-byte combinations for the sign-retaining arm.
- All 4,112,000 legal axis/velocity combinations, plus explicit invalid
  starting-state cycle witnesses.
- All 65,536 signed timer words at the four record-class boundaries, full
  300-record checks at ten timer boundaries, and the support branch that
  can bypass tick-300 redirection.
- Every legal Q6 axis value, all 15,225 legal pixels, all 1,048,576
  old-word/mask combinations, and all sixteen palette-index values.
- Thirty-three complete synthetic 300-record passes, including table-
  derived start arrangements, inactivity, trails, later timer reset,
  negative-word input, and the ordered erasure collision witness.
- Explicit MOVEM.W, NEG.W, MOVE.W and random-wrapper result-width checks.

These are static and finite model checks of established instructions and
data. The supplied random values, memory contents and stable timer values
are assumptions of the fixtures. No model substitutes for a live execution
trace, and none claims a particular RNG call sequence, visual collision,
palette appearance, interleaving, or elapsed time was observed in the game.
