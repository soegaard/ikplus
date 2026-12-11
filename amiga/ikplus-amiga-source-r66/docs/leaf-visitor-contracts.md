# Falling leaves and the circular visitor: exact service contracts

R13 follows the complete leaf handler at `$19CE4..$19E68` and visitor
handler at `$19ED8..$1A00C`. Together they contain **134 instructions and
696 bytes**. The audit also pins 93 supporting instructions / 358 bytes
and eleven table or state regions / 274 bytes. All ranges use exclusive
ends and runtime addresses; subtract `$600` for the loaded-image offset.

The main findings are about ordering. A moving leaf is restored in both
fixed framebuffers, then drifts on every call. Only vertical movement and
landing-height sampling use the master-byte parity gate. Landing paints
the new mark before erasing the reused history slot. The visitor instead
restores its actual remembered address, samples the master byte twice,
and returns without drawing when it reaches its endpoint.

The [annotation fragment](../disassembly/annotations/leaf-visitor-contracts.cnf)
adds 31 internal instruction labels and eleven runtime artwork-source
labels. It adds no code or pointer ranges. These names describe locations
inside established entries and prepared data, rather than increasing the
count of independent callable subroutines. The
[manifest](leaf-visitor-contracts.json) and
[analyzer](../tools/analyze-leaf-visitor-contracts.py) retain the original
bytes, boundaries, tables and finite comparisons. The complete listing is
[ikplus.asm](../source/ikplus.asm).

## Shared fields have different lifetimes

| Field | Address | Width | Relevant role |
| --- | --- | --- | --- |
| `SceneryEventId` | `$18850` | Byte | Five normally selects leaves; six selects the visitor |
| `PacmanPathIndex` | `$1891A` | Word | Visitor path; masked when read and normalized on completion |
| `LastSpriteDrawAddress` | `$18934` | Longword | Public painter output, including zero on rejection |
| `ExtendedPreviousDrawAddress` | `$19BCC` | Longword | Last moving mark for the active extended event |
| `ExtendedSceneryX/Y` | `$19BD0/$19BD2` | Words | Stored pixel-anchor coordinates for these two handlers |
| `ExtendedSceneryNeedsInit` | `$19BD4` | Word | Any nonzero value invokes local initialization |
| `PacmanFrameIndex` | `$19BD6` | Word | Visitor's ten-slot frame index in ordinary initialized operation |
| `LandedLeafDrawAddresses` | `$19BD8` | Sixteen longwords | Persistent landed-mark history |
| `LandedLeafCursor` | `$19C18` | Word | Reused slot selected with `cursor & 15` |

Local initialization clears the saved moving address **before** the
restoration test. A direct initialization call therefore forgets that
address without restoring its old pixels. Neither local initializer clears
the landed history or its cursor. Leaf initialization also leaves visitor
path/frame state alone; visitor initialization resets its frame but retains
its path. The separate [scenery reset audit](scenery-reset-contracts.md)
documents a broader and different write set.

These routines do not validate that the current event byte matches their
usual dispatch slot. A direct leaf entry with event zero reaches its landed
path after drift and any eligible vertical update. Visitor entry does not
test the event byte at all before processing its path.

## Leaf initialization uses one site sample

Initialization at `$19CEE` clears its flag, obtains one `RetailRandomByte`
result, masks it with `$1E`, and uses that even byte offset into the two
sixteen-word site arrays. It then adds 32 to X. The pixel painter later
subtracts four destination bytes, corresponding to 32 pixels, so the stored
site values already express the intended unadjusted leaf placement.

The X site words range from 235 to 310; the stored anchors after adding 32
range from 267 to 342. Y site words range from 20 to 83. The site sample
chooses X and Y together. A separate sample chooses drift on the same visit.
Initialization does not return early: cleanup, drift, possible Y movement
and painting follow immediately.

| Handler visit | Random-byte calls |
| --- | ---: |
| Already initialized; sampled master byte even | 1: horizontal drift |
| Already initialized; sampled master byte odd | 2: drift, then landing height |
| Needs initialization; sampled master byte even | 2: site, then drift |
| Needs initialization; sampled master byte odd | 3: site, drift, then landing height |

These are call counts and sampling order. They make no claim about the
distribution or statistical independence of the actual shared generator.
Its full-D0 byte return and preserved other registers are covered by the
[random-service audit](random-service.md).

## Horizontal drift uses a signed correction after word wrapping

Every visit selects a signed word from `LeafDriftDeltas` at `$19C84`.
Its sixteen entries contain four zeros, five `−1`s, five `+1`s and one each
of `−2` and `+2`. X is updated as a word and stored first. The following
`CMPI.W #242` / `BGE` then tests that **wrapped result as signed**.
If it is below 242, a further word addition adds three.

This is a nudge rather than a general clamp. For example, supplied X zero
and drift zero produce X three, still below 242. High-bit word values also
take the signed-low branch. There is no corresponding right-boundary
correction. The finite comparison executes the literal suffix for every
X word and each of the five distinct drift values: **327,680 cases**.

## Vertical movement samples a fresh landing threshold

At `$19D82`, `BTST #0` reads the byte at `$608`. An even value skips both
Y movement and landing-height sampling, but still reaches the painter.
An odd value increments Y as a word and makes a new random call. Its low
three bits map as follows:

| Sample low bits | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Threshold | 108 | 109 | 110 | 111 | 112 | 109 | 110 | 111 |

The handler compares the incremented Y word with that threshold using a
signed comparison. Reaching or exceeding it clears the event before the
draw decision. The threshold is sampled on each advancing visit, rather
than retained as a landing height selected at initialization.

Checks cover all 256 sample bytes and all 65,536 incoming Y words against
each distinct threshold. Across the 256 supplied sample values the
threshold counts are 32, 64, 64, 64 and 32. Those input counts are not
measured probabilities. Raw overflow cases are retained: `$7FFF + 1` is
signed negative and does not satisfy the positive-height test.

In complete initialized fixtures with a supplied alternating tick parity,
landing occurs between Y 108 and 112. With initial site Y `y0`, the call
bounds are `2*(108-y0)-p` through `2*(112-y0)-p`, where `p` is one when
the first sampled byte is odd. The manifest records 96 complete runs:
all sixteen sites, both starting parities, and three supplied sample
streams. These bounds concern those calls and assumptions, not observed
VBlanks or elapsed time.

## Moving-leaf cleanup and landed history

A nonzero previous address is reduced with `ANDI.L #$7FFE`. The handler
restores `$78000 + offset` first and `$70000 + offset` second, then clears
the previous field. `RestoreSceneryStrip` preserves D1, so subtracting
`$8000` after the first call selects the second fixed buffer.

The leaf passes D6=2 to both the painter and the restoration helper.
Their contracts differ: the public painter draws **two rows**, whereas
the raw `DBF` restoration helper restores **three rows**. Each restore
copies four bytes per plane, four planes per row: **48 bytes per buffer**.
An airborne leaf is painted only through the currently sampled
`DisplayFramebufferPtr`, but its next cleanup still restores both fixed
buffers. It sets A5=0, selecting fixed edge masks rather than the scenery
stencil, and sets D0.W=0 to avoid requesting a generic restoration record.
The saved extended address supplies its separate lifecycle.

Once the event byte is zero, the sequence is:

1. Paint the new leaf into `$78000`, then `$70000`.
2. Mask the cursor to sixteen slots and read the old slot.
3. If that pointer is nonzero, restore its three-row rectangle in both buffers.
4. Store `LastSpriteDrawAddress`, still the result from the second new paint.
5. Increment and mask the cursor, then clear the moving-address field.

The restoration helper preserves the ring's A0/D0 selection registers and
does not write `LastSpriteDrawAddress`. The stored new pointer therefore
survives those two restoration calls. Rejected drawing publishes zero;
that zero is still committed and the cursor still advances.

The order admits an overlap consequence. In a supplied fixture where the
reused old rectangle covers the just-painted mark, the later background
copy removes its new pixels. The analyzer checks this with a synthetic
sixteen-pixel opaque column, two rows, in all four planes and both buffers:

| Reused rectangle | Synthetic set bits remaining after the two restores |
| --- | ---: |
| Empty history slot | 256 |
| Same rectangle as the new mark | 0 |
| One row lower | 128 |
| Two bytes right | 224 |
| Disjoint rows | 256 |

This establishes local ordering and overlap behavior. It is not a claim
that a specific overlap or visible defect was observed in a game session.
Thirty-three successive supplied commits also check the sixteen-entry
replacement delay, both restore destinations, and cursor wrap. The history
records addresses; it does not retain the displaced pixels or rebuild an
ordered set of all remaining leaf artwork.

## One visitor event follows one path

Every path read uses `(path_word << 1) & 6`, so all incoming path words
select one of the four entries. Local initialization clears the frame,
loads the selected start X/Y and forgets the previous address. It retains
the path word until completion.

| Path | Signed step | Start X | End X | Y | Movement advances to endpoint |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 0 | +1 | 16 | 96 | 108 | 80 |
| 1 | −1 | 96 | 16 | 108 | 80 |
| 2 | −1 | 352 | 322 | 100 | 30 |
| 3 | +1 | 306 | 352 | 100 | 46 |

These are stored pixel anchors. The public painter applies its own
coordinate normalization and four-byte left adjustment. A single event
does not automatically continue through all four table entries.

Before movement, a nonzero previous address is restored **once at that
actual address** and then cleared. Unlike leaf cleanup, this operation
does not remap the pointer into both fixed buffers. D6=8 restores nine
rows / 144 bytes. The subsequent draw samples `VBlankFramebufferPtr` at
`$644`, not the leaf's `DisplayFramebufferPtr` at `$634`.

## Frame and movement have separate master-byte reads

The first read at `$19F30` gates frame advancement. An even sample
increments the frame word, then clears it if the signed result is at
least ten. Ordinary initialized frames therefore cycle 0–9. For raw
words this is not a general modulo-ten operation: a negative result is
retained, and `$7FFF + 1` becomes `$8000`. All 131,072 frame-word/parity
cases are checked before any out-of-range frame pointer is dereferenced.

The second read at `$19F6A` independently gates X movement. Complete
timeline fixtures supply the same byte at both reads, but the handler
does not latch the first read for reuse. All four parity combinations are
covered by complete-entry fixtures. Thus a supplied frame-only advance
or movement-only advance follows the actual instruction structure; the
audit does not infer that an intervening tick change happens in play.

Movement adds the selected signed step as a word and tests **exact
equality** with the endpoint. Equality increments/masks the stored path,
clears the event and returns immediately. Previous-mark cleanup has
already occurred; **the endpoint is not painted**. Frame advancement
also occurred earlier on that visit. Supplied positions beyond the
endpoint do not finish merely because they are beyond a range boundary.

With consecutive supplied tick bytes and equal parity at the two reads:

| Path | Calls when first byte is even | Calls when first byte is odd |
| ---: | ---: | ---: |
| 0 | 159 | 160 |
| 1 | 159 | 160 |
| 2 | 59 | 60 |
| 3 | 91 | 92 |

These totals include the endpoint visit. Every other call attempts a
draw, though fixed clipping can reject it. In particular, path 2's
initial X=352 is rejected when the first byte is odd; an initial even
byte first moves it to 351. No random calls occur in this handler.

## Prepared frame columns and stencil selection

Each ten-pointer frame bank uses five distinct source addresses with
the repeated pattern **0,0,1,2,3,4,4,3,2,1**. A negative path step selects
the left bank; a nonnegative step selects the right bank. The new
`VisitorLeftFrameSource0..4` and `VisitorRightFrameSource0..4` labels
describe these runtime source locations. `FallingLeafSpriteColumn`
identifies the leaf's fixed source at `$22FAC`.

These columns are read after the startup conversion documented in
[artwork-preparation.md](artwork-preparation.md). The source listing
retains the original loaded bytes at those addresses. The labels do not
assert that those bytes are already prepared four-plane scanlines.
The visitor draws eight rows, reading a word in each of four source
planes per row; the leaf uses two rows. Source and destination row stride
is 160 bytes, with forty bytes between planes.

The visitor sets A5=40 only when the **signed stored X word** is in
`[34,340)`. Otherwise it sets A5=0. The later public pixel painter masks
X to nine bits independently. Fixed clipping accepts normalized X 16–351;
stencil mode and coordinate rejection retain the separate
[sprite contracts](sprite-contracts.md). Rejected coordinates set the
published address to zero, which the handler remembers and then skips
on later cleanup. A normal draw passes D0.W=0 and keeps its own saved
address rather than requesting a generic restoration-list entry.

The frame pointer offset uses the word-sized shift and signed indexed
addressing. The table has ten slots; no local bounds check protects an
arbitrary stale frame word. Raw-frame checks stop before that unsafe
dereference. Complete visitor traces use initialized or otherwise valid
frame values.

## Register boundaries

| Entry | Registers it may change | Registers preserved across the scoped entry |
| --- | --- | --- |
| Leaf `$19CE4` | D0, D1, D2, D6, A0, A1, A5 | D3, D4, D5, D7, A2, A3, A4, A6 |
| Visitor `$19ED8` | D0, D1, D2, D4, D5, D6, A0, A1, A2, A5 | D3, D7, A3, A4, A6 |

The leaf retains incoming high words of D2 and D6. Its random-byte call
replaces all of D0, so the eventual ordinary active return has D0=0;
the landed path leaves the selected slot's byte offset in D0. The visitor
retains incoming high words of D0, D2, D4, D5 and D6. Its path step in
D4.W is signed without implying a sign-extended D4.L.

These contracts rely on the preserved-register boundaries of
`RetailRandomByte`, the public pixel painter and `RestoreSceneryStrip`,
whose relevant instructions are pinned as supporting evidence. Condition
codes are scratch. The evaluator abstracts stack traffic; it does not
claim a bus-accurate call/return or exception-stack simulation.

## Reproduction, model coverage and limits

```sh
python3 tools/analyze-leaf-visitor-contracts.py \
  --image /path/to/unpacked-ikplus.bin \
  --source source/ikplus.asm --check
```

Without `--check`, the tool writes only its JSON manifest. It requires the
full reference-image hash and checks exact scoped boundaries, mnemonics,
instruction bytes, table contents and new label addresses. Source operand
names are not used by the models. A restricted literal-byte evaluator runs
the actual primary instructions and compares their state writes and
ordered calls with separately expressed field contracts.

| Comparison family | Cases |
| --- | ---: |
| Every X word × five distinct drift words | 327,680 |
| Every Y word × five landing thresholds | 327,680 |
| Landing sample bytes | 256 |
| Every visitor frame word × two parities | 131,072 |
| Visitor path words | 65,536 |
| Visitor signed stencil X words | 65,536 |
| Landed-history cursor words | 65,536 |
| Complete leaf entries | 1,152 |
| Complete visitor entries, including different parity reads | 1,728 |
| Complete supplied leaf timelines | 96 |
| Complete supplied visitor timelines | 8 |
| Synthetic draw-before-erase overlap fixtures | 5 |
| Consecutive history commits | 33 |

Both comparison sides use the already established shared-painter coordinate
contract at their callee boundary; this audit does not independently
reimplement that painter. The separate sprite audit supplies its pixel,
clipping and record analysis. Random returns and master-byte reads are
supplied inputs. No actual RNG sequence, interrupt interleaving, original
artwork rendering, chipset execution, ordinary reachability of arbitrary
states, measured frame rate or visible defect is claimed here.

The instruction semantics follow the primary
[Motorola M68000 Family Programmer's Reference Manual](https://www.nxp.com/docs/en/reference-manual/M68000PM.pdf),
including integer condition codes, operand widths and signed indexed
addressing. The original executable bytes determine all game-specific
findings. The comparison image is the established R2 reconstruction;
this pass performs no new retail unpack or game playthrough.

## Qualifications to the earlier scenery overview

The earlier visitor paragraph and `$19ED8` banner should distinguish the
two parity reads and state the endpoint return before drawing. “Redraws
on every service” excludes neither endpoint completion nor coordinate
rejection and should be qualified. Ordinary accepted draws use eight
rows and the following nonzero-address cleanup uses nine; initialization
and a zero published address bypass that cleanup.

The scenery-stencil banner at `$1A328` should omit leaves from its list of
stencilled objects. Leaves always set A5=0 and use fixed edge masks. Add
the two-row paint / three-row restore distinction to the restoration
table, together with leaf cleanup's two fixed buffers. Local leaf and
visitor initialization retain history/cursor state; resetting that state
belongs to the separate reset contract and must not be implied here.
