# Residual mask routines: semantics and incoming edges (R23)

Two groups account for **87 decoded instructions in 320 bytes** that none
of the retained 26 R21/R22 gameplay captures entered. Their operations are
understood. The present audit establishes that **neither group has an
external incoming edge in the established, unchanged-code control-flow
inventory**. It therefore gives a reason to stop treating these particular
instructions as ordinary gameplay branches that merely need a better
joystick experiment.

This is a bounded conclusion. It does not establish that the routines can
never run, identify an undocumented debug command, or prove that every
other byte in the executable is data. It also resolves none of the seven
remaining data fields at `$62C`, `$8DA`, `$903`, and `$1885A..$1885D`.

The [independent analyzer](../tools/analyze-mask-reachability.py) checks the
pinned reference bytes, decodes direct transfers numerically, scans the
whole image for selected additional references, checks the known computed
destinations, and rereads the retained coverage captures. Its exact results
are in [mask-reachability.json](mask-reachability.json). Existing semantic
contracts remain in [sprite-contracts.md](sprite-contracts.md) and
[residual-code.md](residual-code.md). Addresses below are hexadecimal runtime
addresses; interval ends are exclusive.

## What is present, and how it could be entered

| Region | Contents | Instructions | Established incoming edges |
| --- | --- | ---: | --- |
| `$973E..$97B0` | Two conditional mask-display wrappers and their copy helper | 27 | Six direct edges, all from within the same region |
| `$1BFA8..$1C076` | Standalone background OR through one sprite-mask word per row | 60 | Eight direct edges, all from within the same region |

The audit checks destinations anywhere inside each interval, including
internal labels and loop entries. Checking only calls to the public label
would miss a branch to a shared tail. Here, no such external branch, jump,
or call is present among the **1,909 decoded direct transfers**.

At `$973C` and `$1BFA6`, immediately before the two regions, the instruction
is `RTS` (`4E75`). Thus the preceding routine does not fall through into
either region. Both regions are contiguous instruction sequences and end
in their own `RTS` at `$97AE` and `$1C074`.

The mask-display helper at `$978A` does have two direct callers, but they
are `$975C` and `$9782`, the two wrappers inside the same residual region.
Those calls establish its argument convention; they do not establish how
ordinary game execution would reach either wrapper.

### Computed calls, vectors, and saved PCs

The seven decoded register-indirect transfer sites are also checked.
Six use the established pointer tables:

| Transfer site | Table | Stored pointers |
| --- | --- | ---: |
| `$2AFE` | Title handlers at `$2B02` | 33 |
| `$5458` | Title puzzle directions at `$53BA` | 4 |
| `$938E` | Fighter painters at `$9366` | 4 |
| `$C974` | Bomb-object states at `$C90E` | 8 |
| `$D4EC` | Music commands at `$D4EE` | 11 |
| `$1922A` | Scenery handlers at `$191F4` | 8 |

None of their **68 stored pointers** targets either audited region. The
seventh site, `JSR (A6)` at `$A5CC`, receives its two established callback
values through `LEA` instructions at `$A4F2` and `$A51C`. Those values are
`$1BCA8` and `$1BAFE`; neither enters a residual mask routine.

This does not strengthen the bounds of the dispatchers. In particular,
the music command gate admits values through 100 without checking the
44-byte table's extent or four-byte alignment. The
[music-event audit](music-reachability.md) validates the commands in the
loaded event streams. Arbitrary corrupt event words are outside the present
claim. The extra title-table slot is included in the pointer inventory
even though the ordinary title selector does not select it.

The eleven established vector-store instructions install six distinct
destinations: `$AD4`, `$12CC`, `$17B8`, `$1984`, `$19B8`, and `$24850`.
None is in a residual mask region. The analyzer also checks the immediate PC
values used for freezing and restarting: `$F8A` and `$AD4`. Thawing copies
the previously saved PC from `$648`; it supplies no independent selection
of a mask helper. These checks complement the
[exception/rewritten-return audit](exception-transfers.md); they do not
exclude a corrupt saved PC or execution after code has been overwritten.

### Whole-image reference scans

At every even image address, the analyzer looks for the direct transfer
forms used by the 68000: short/word `BRA`, `BSR`, and conditional branches;
`DBcc`; and absolute-short, absolute-long, and PC-relative `JSR`/`JMP`.
Every candidate targeting either region is one of the fourteen already
decoded internal edges. Additional scans for PC-relative `LEA` and `PEA`
find no candidate that materializes or pushes an address in either region.

An exact four-byte numeric scan is deliberately wider: it searches at
**every byte offset** for the big-endian value of **every even address**
inside both regions, including values that would point into an instruction
extension rather than an instruction start. It finds 23 matches:

| Kind of match | Count | Interpretation |
| --- | ---: | --- |
| Operands at `$975E` and `$9784`, both storing `$978A` | 2 | The two established internal calls |
| Values within stored artwork or fighter packet data | 21 | No established code-pointer consumer |

The asset matches have values `$1C000`, `$1C008`, `$1C00E`, or `$1C020`.
`$1C00E` is not a decoded instruction start. Twenty of the 21 asset matches
begin at odd byte offsets. The remaining match, at `$2F038`, consists of
the background words `$0001,$C020`: plane 3 of word-column 17 and plane 0
of word-column 18, on stored row 67. The established startup artwork
conversion separates these two words into their respective plane spans.

These matches are retained in the JSON rather than silently discarded.
An accidental numeric resemblance, or an odd storage address, is not by
itself a universal proof of nonuse. What is missing is a demonstrated
consumer that treats those bytes as a code pointer. The known readers
interpret these regions as artwork or packet data.

## Standalone background OR: exact contract

`OrBackgroundThroughSpriteMask` at `$1BFA8` reads one 16-bit word from A0
per row. A0 advances by **160 bytes**, so this is a word in a prepared
four-plane artwork row, not a 40-byte-row collision image. It does not
combine the other three source-plane words into an opacity mask.

| Input | Meaning |
| --- | --- |
| A0 | Source-mask word address; row stride 160 |
| A1 | Framebuffer base before coordinate adjustment |
| D1 | Pixel X; normalized with `ANDI.L #$1FF` |
| D2 | Y; normalized with `ANDI.L #$FF` |
| D6.W | Public height, converted to a body-first `DBF` counter |
| A5 | Ignored; this helper always uses the fixed edge masks |

For ordinary heights 1–200, accepted Y values 0–199 process
`min(height,200-Y)` rows. The implementation uses word arithmetic and
signed branches; this shorthand is not valid for all 65,536 possible
height words. In particular, zero height has no explicit rejection and
can produce a 65,536-iteration body-first loop. That is a static contract,
not an observed gameplay input.

For normalized X, values 0–15 and 352–511 are rejected. Values 16–31 use
the left-edge mask, 32–335 the interior mask, and 336–351 the right-edge
mask. The adjusted destination starts at
`framebuffer + 160*Y + 2*floor(X/16) - 4` for the ordinary accepted inputs.
The background address is then calculated as
`$2C5CA + (adjusted_destination & $7FFE)`.

The four-byte bias is part of the actual address arithmetic. At the edges
the longword access can straddle a plane-row boundary; clipping preserves
the unwanted bits but does not remove those memory accesses. The existing
[sprite-coordinate contract](sprite-contracts.md#coordinate-normalization-and-fixed-clipping)
documents these edge cases.

Let `W` be the zero-extended source word, `r=X&15`, and `C` the selected
32-bit fixed clip mask. The code constructs:

```text
M = SWAP16(ROR32(W,r) & SWAP16(C))
destination_plane = old_destination_plane | (background_plane & M)
```

The plane offsets are 0, 40, 80, and 120 bytes. Source, destination, and
background advance by 160 bytes per row. The helper can change D0–D7 and
A0–A2; A3–A6 are untouched. It creates no restoration-list record, reads
neither collision-mask image, and supplies no contact result.

An existing destination bit of one stays one even if the corresponding
background bit is zero. This operation alone is therefore not a masked
background replacement. Clearing the same silhouette first and then
performing this OR would implement replacement, provided the geometry
matches. No established caller performs that two-call sequence through
the standalone `$1BFA8` entry.

### The live contact helper has a separate copy of the OR code

`OrBackgroundAndTestSpriteContacts` begins at `$1C076` and has the two
established callers `$CEAA` and `$D1A6`. Its row first intersects the
sprite-mask bits with the fighter and secondary collision images, then
ORs the background bits into the four destination planes.

The **46 bytes** at `$1C14E..$1C17C` are byte-identical to the standalone
OR row portion at `$1C042..$1C070`. They are separate stored instructions.
The live helper runs its own row loop and return path; it neither calls
the standalone helper nor branches into its internal loop. The duplicated
body explains how normal play can perform this operation while leaving
all 60 instructions of the standalone variant unvisited. It does not tell
us why the original author retained that variant.

## Residual mask displays: flags and visible result

The first wrapper at `$973E` tests the word at `$96DC` and reads the
fighter-mask pointer at `$96CC`. The second at `$9764` tests `$96DE` and
reads the secondary pointer at `$96D0`. A zero flag returns immediately.

Both flags have normal writers. Ball-bonus setup writes one to them at
`$B720/$B728`; bomb-bonus setup does so at `$C5D2/$C5DA`. Those flags also
control live collision-mask capture. **Setting a flag satisfies a test
inside the wrapper; it does not create a call to the wrapper.** Thus an
enabled capture flag does not identify a hidden display mode.

If a wrapper is explicitly entered with its flag set, it takes the
following path:

| Entry | Mask source | Fixed destination |
| --- | --- | --- |
| `$973E` | `[$96CC]+4480` | `$78A00` |
| `$9764` | `[$96D0]+4480` | `$70A00` |

The 4,480-byte source offset skips 112 rows of a 40-byte-row, 320-pixel-wide
one-bit image. Both pass D7.W=79, so the helper copies **80 rows**, source
rows 112–191. The fixed destination is 2,560 bytes into its framebuffer,
which places the result at display rows 16–95.

The helper at `$978A` reads twenty words per source row. It copies each
word to all four destination planes, at offsets 0/40/80/120. A zero mask
bit therefore gives palette index 0 and a one bit gives palette index 15;
the actual colors depend on the active palette. Source and destination
advance by 40 and 160 bytes per completed row. A0, A1, D0.W, D6.W, and
D7.W are scratch. There is no framebuffer swap or display publication.

The secondary image represents shield pixels in the ball bonus and a
kick region in the bomb bonus. Calling this a generic second-mask display
avoids falsely restricting it to a shield. No normal input command or
gameplay call into either wrapper is established.

## Coverage and practical consequence

The analyzer rereads the retained captures in `runtime/coverage-evidence`
and `runtime/targeted-evidence`, excluding the isolated dispatch fixture.
Those **26 captures** contain **63,924 emulated frames** and
**834,914,701 instruction dispatches**. They visit 9,512 of the maintained
10,020 instruction starts and none of the 87 starts audited here. The
R23 bonus experiments are a separate evidence set and are not silently
included in these retained-baseline counts.

The useful change is an improved classification of the remaining work:
these mask routines have known behavior and no established normal entry.
They should not be described as 87 unexplained instructions, or combined
with the seven unresolved data fields. More ordinary gameplay is best
directed at branches with an established incoming path. A future concrete
reference to one of these residual entries would reopen this conclusion.

Reproduce the audit after building the source:

```sh
python3 tools/analyze-mask-reachability.py --check
```

Alternatively supply `--image /path/to/reference.bin`. This audit checks
the instruction comments against that pinned binary; the normal assembly
verification remains responsible for proving that the source emits those
same bytes.
