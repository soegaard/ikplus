# R15: complete audit of the remaining automatic labels

> **Current-name note:** R62 replaces the seven automatic unresolved labels
> and the remaining external `EXT_*` symbols in the maintained source. These
> R15 files keep the old identifiers as frozen provenance. See
> [naming and uncertainty](naming-and-uncertainty.md) for the current mapping.

R15 accounts for **all 325 `LAB_*` definitions in the R14 assembly**. It gives
descriptive names to **261 instruction locations** and **54 data locations**,
removes **three artificial address anchors** after correcting their expressions,
and retains **seven unresolved data fields**. Every decision has a stable
runtime address, its R14 name, byte evidence and an explicit limitation.

This is a measure of naming coverage in the existing decoded listing. The
261 instruction names describe loops, gates, joins, returns and internal
stages. **No new independently callable routine, instruction or code range is
claimed.** All 229 direct-call target addresses already had descriptive names.
An absence of automatic instruction labels does not establish every possible
code boundary, calling contract or player-visible effect.

## Coverage and reading routes

| Scope | R14 automatic locations | New names | Expression anchors removed | Still unresolved | Guide |
| --- | ---: | ---: | ---: | ---: | --- |
| Startup, modes, title, results, HUD and input below `$7900` | 90 | 90 | 0 | 0 | [Control](label-audit-control.md) |
| Messages, speaker placement, fighters, glyphs and scores, `$7900..$B6FF` | 70 | 70 | 0 | 0 | [Messages and fighters](label-audit-messages.md) |
| Bonus games, drawing, scenery, residual helpers and disk checks from `$B700` | 101 | 101 | 0 | 0 | [Bonus and late code](label-audit-bonus.md) |
| Shared state, array elements, fixed strings and address expressions | 64 | 54 | 3 | 7 | [Data](label-audit-data.md) |
| **Total** | **325** | **315** | **3** | **7** | [Combined manifest](label-audit.json) |

At completion, R15 had **2,624 maintained semantic labels** and **575 banner
addresses**. Later supported names outside this frozen inventory are counted
separately in [source-index.json](source-index.json). The **10,020 decoded instructions**, covering **40,378 instruction
bytes**, retain exactly the same addresses, mnemonics and encoded bytes as R14.
All earlier maintained label values remain unchanged. The image still contains
362,496 bytes loaded at `$600`.

The [frozen baseline catalog](label-audit-baseline.json) preserves all 325
original locations and **521 literal symbolic-reference occurrences**. The
[combined manifest](label-audit.json) records their final decisions and current
automatic names, and the four topic manifests retain the detailed evidence:
[control](label-audit-control.json), [messages](label-audit-messages.json),
[bonus](label-audit-bonus.json) and [data](label-audit-data.json).

## What the names establish

### Internal control flow

The control pass separates title dispatch, pause stages, round setup, marker
drawing, geometry gates and shared returns. The human-player setup counts
every nonzero flag but packs only its low bit into the mask; the annotations
preserve that distinction. Pause restores saved X positions and facings while
forcing move zero, without claiming restoration of an entire animation state.

The messages pass names speaker occupancy construction, longest-free-run
selection, message-cache gates, decorative slots, fighter transitions and
painter loops. A strictly longer free run replaces the selected run, retaining
the earlier result on ties. An unchanged message ID reaches drawing before
the changed-ID range check. These local orderings remain explicit.

The bonus pass identifies player setup, outcome loops, reaction/drain stages,
bomb retirement and fragment joins, drawing/restoration boundaries and common
returns. Reflected-floor paths bypass the unreflected Y-limit test. Residual
hexadecimal printers, patchers and drive helpers keep explicit reachability
limits. The disk-check names describe the instructions and scan bounds, without
claiming a successful hardware read in this reconstruction session.

### Data and shared work

Most data names are physical elements of established arrays, including fighter
flags, round points, contact bytes, pause cursors and shared bonus slots. Slot
4 aliases identify storage reused by different bonus modes; they do not assign
one permanent object type to it.

`PlayerMarkerBlinkTicks1` at `$08F7` is supported by an indexed consumer as well
as direct initialization. `BlinkPlayerHudMarkers` visits slots 1 and 0, checks
their human flags, decrements nonzero counts and selects the marker variant
from bit 2. Bonus setup can initialize the selected counter to 20; the ordinary
direct initializers use 30.

`SmallGlyphEdgeHighlightMask` at `$062E` controls extra horizontal edge bits
outside the glyph body. Those enabled bits are ORed into all four planes,
producing color index 15. A zero mask suppresses the edge addition while the
body still uses its ordinary color masks.

The speaker workspace now has separate names for three occupied starts, three
exclusive ends, three spans, the selected free run and its forty-byte map.
The third end is replaced with 39 when its signed byte value is at least 29;
this is an exact conditional replacement, not a generic coordinate clamp.
Shared scratch bytes retain shared names where AI, contact, text, clamping or
high-score routines reuse the same storage.

## Corrected address expressions

| Location in R14 | Actual numeric use | R15 source representation |
| --- | --- | --- |
| Automatic label at `$003D52` | Framebuffer offset loaded at `$18D38`, then added to `DisplayFramebufferPtr` | `LEA $3D52.W,A2` |
| Automatic label at `$02C5C8` | Spider background base two bytes before `BackgroundBitmap` | `LEA BackgroundBitmap-2,A3` |
| Automatic label at `$058DFF` | Artificial base used to print twelve external buffer pointers | Twelve literal absolute pointer values |

The reflection LEA at `$18CEE` also now reads `LEA $30D0.W,A2`. The genuine
title-code label `TestTitleParticleXLowerBound` at `$30D0` remains intact.
The seven pointer pairs at `$663C..$6673` keep all fourteen original longwords
and all seven semantic pair labels; the two in-image restore-list pointers
retain their descriptive target names.

The LEA at `$5EB4` now uses `CallTitlePresentationFromModeDispatch+2.W`, making
its instruction-extension reference explicit. IRA had retained a duplicate
automatic alias at `$0BE0` for this interior reference even after the instruction
received a semantic name. Only that duplicate alias is removed; the named
instruction and its exact `+2` reference remain.

R16 additionally prints the residual `$1C1B0` operand as `LEA $1234.W,A2`;
the genuine code label at `$1234` remains. See [code-boundaries.md](code-boundaries.md).
The [normalizer](../tools/normalize-address-expressions.py) pins the complete
image, the five exact LEA encodings and the fourteen pointer values. It rejects
unknown expressions, moved anchors and any remaining noncomment use of an
automatic label selected for removal. It preserves all other text and writes
only after every check has passed. Reapplying it produces identical source.

## The seven unresolved fields

| Address | Established observation | What remains unknown |
| --- | --- | --- |
| `$00062C` | Startup clears a word at `$19E4`; broad random reads can touch either byte | A field-specific consumer and gameplay purpose |
| `$0008DA` | Ball-bonus setup stores 3 at `$B7A6` | A reader establishing a distinct state meaning |
| `$000903` | Session initialization writes zero at `$7828` | Its role beyond initialization |
| `$01885A` | Basic scenery selection clears the byte at `$19328` | A consumer establishing an event-state role |
| `$01885B` | Selective scenery reset clears the byte at `$18986` | Its animation or other gameplay meaning |
| `$01885C` | Selective scenery reset clears the byte at `$1898C` | Its animation or other gameplay meaning |
| `$01885D` | Scenery selection stores a `BasicSceneryGroupDefaults` byte at `$192CC` | How a later consumer interprets it |

R16's [low-state audit](unresolved-low-state.md) proves the session-clear
coverage and generic random-read aliases, and bounds the nearby occupancy-map
accesses. Its [scenery-state audit](unresolved-scenery-state.md) checks wider
fixed accesses, nearby water views and both bounded and raw selector states.
Those stronger access facts do not establish a specific role for any of the
seven fields, so the retained decisions in this R15 inventory are unchanged.

The generated `LAB_*` suffixes can change when names are added; these addresses
are the stable keys. No absence-of-consumer statement excludes every possible
indexed, computed, shared-memory or undiscovered access. The data review checked
nearby known indexed bases before retaining these seven uncertainties.

## Reference classification and verification

A source symbol occurrence is not automatically a control-flow edge. The
baseline contains the following distinct reference categories:

| Reference kind | Occurrences |
| --- | ---: |
| Conditional branches | 241 |
| Unconditional branches | 29 |
| Counter branches (`DBcc`) | 34 |
| Direct jumps | 23 |
| Memory operands | 158 |
| Address expressions | 23 |
| Instruction-extension address | 1 |
| Stored pointer expressions | 12 |
| **Total** | **521** |

In particular, the LEA at `$5EB4` takes `$0BE0+2`, inside a title-call instruction's
extension words. It is not an incoming call. An encoded branch is also not a
proof that its condition is feasible or that the surrounding code is reachable.

Build the complete source and obtain vasm's symbol listing first:

```sh
python3 tools/verify.py \
  --assembler /path/to/vasmm68k_mot \
  --include-dir /path/to/amiga-includes/Include
python3 tools/analyze-label-audit.py \
  --image build/reconstructed.bin \
  --source source/ikplus.asm \
  --listing build/reconstructed.lst --check
python3 tools/normalize-address-expressions.py source/ikplus.asm \
  --original build/reconstructed.bin --check
```

The central checker pins the frozen baseline catalog, all instruction boundaries
and bytes, the 325 decisions, all 521 baseline references, topic evidence,
array equations, remaining automatic labels and the canonical expressions.
It checks configured names against actual assembler symbols. The independent
full-image comparison verifies that the emitted bytes remain unchanged.
`--check` is read-only; omitting it regenerates the combined audit manifest.

No full-game emulator or live Amiga test was performed for R15. Move and sound
names requiring observation, opaque regions and unproved external entry paths
remain work for later passes. See [verification.txt](verification.txt) for the
exact build and validation record.
