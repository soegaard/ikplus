# Copper display programs and mutable palettes (R7)

R7 decodes the three established Copper lists into **264 two-word records**.
Their **1,056 bytes remain data in the 68000 source**. Each register write
now uses the corresponding offset from the external Amiga includes, and
each wait carries a raster-line explanation. Labels on mutable value words
remain at their exact original addresses, even when that splits a record
across two assembly rows.

The exact lists, CPU selection sites and palette patches are in
[display-copper.json](display-copper.json). The annotations live in
[display-copper.cnf](../disassembly/annotations/display-copper.cnf), with
instructions in [ikplus.asm](../source/ikplus.asm). Addresses below are runtime
addresses; subtract `$600` for file offsets. All range ends are exclusive.

## What the player sees

The scene uses four bitmap planes, but the RGB meaning of their color indices
changes down the display. The Copper performs those register changes between
selected raster waits. The stored program contains the upper palette, several
gradients, a lower palette, and a final bottom-of-display change. The CPU
patches six RGB value words in the list from game state.

The title also uses a short list with no palette writes, allowing CPU title
stages to supply their own colors, and a separate moving-band list. These
are distinct programs with different interrupt-request contents.

The following chart shows **stored reference-image colors before runtime
patching**. It is a data visualization, not a capture of a running frame.

![Stored scene Copper palette schedule](copper-palette-schedule.svg)

Gray in COLOR00 means that the scene list never assigns that register.
White circles mark the six mutable data words. Each vertical interval groups
the writes following a wait; the chart does not simulate the horizontal
time taken to execute those writes or the timing of CPU register accesses.

## Exact list extents

| List | Extent | Bytes | MOVE | Ordinary WAIT | End WAIT | SKIP |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `SceneCopperList` | `$BF0..$E74` | 644 | 115 | 45 | 1 | 0 |
| `PlainDisplayCopperList` | `$E74..$EBC` | 72 | 14 | 3 | 1 | 0 |
| `TitleWipeCopperList` | `$2D3C..$2E90` | 340 | 75 | 9 | 1 | 0 |
| **Total** | | **1,056** | **204** | **57** | **3** | **0** |

All three begin with the same register sequence: eight high/low bitplane
pointer writes, `BPLCON0=$4200`, `DIWSTRT=$3481`, and `DIWSTOP=$FCC1`.
The scene list's stored pointers are `$78000,$78028,$78050,$78078`. The
plain and wipe lists instead store `$70000,$70028,$70050,$70078`.

The separate CPU display initializer establishes the fetch window and the
120-byte plane modulos. Together with the 40-byte plane spans, these give
the existing 160-byte interleaved scanline layout. The three lists do not
allocate buffers or contain their own modulo writes.

## Word encoding and include-file names

A Copper record consists of two 16-bit words. MOVE uses an even custom-register
offset followed by the value. The ordinary waits here all use a first word
`$yy01` and mask `$FF00`: they compare vertical position, ignore horizontal
position, and do not wait for blitter completion. The final `$FFFF,$FFFE`
wait stops progression until the Copper restarts. These interpretations
follow Commodore's [Hardware Reference Manual, chapter 2](https://www.theflatnet.de/pub/cbm/amiga/AmigaDevDocs/hard_2.html).

For example, the listing can now show:

```asm
        DC.W    bplpt+$00,$0007       ; BPL1PTH
        DC.W    bplpt+$02,$8000       ; BPL1PTL: $78000 with preceding high word
        DC.W    $4301,$FF00           ; wait for vertical line $43
        DC.W    intreq,INTF_SETCLR+INTF_COPER
```

The register-offset names come from the requested external
[amiga-includes](https://github.com/meithecatte/amiga-includes/tree/master/Include)
headers. They deliberately use lower-case `color`, `bplpt`, `intreq` and
related offsets; the existing upper-case CPU aliases denote absolute
hardware addresses and would be the wrong representation in a Copper word.
The final assembler/byte gate verifies the values supplied by those headers.

## Scene palette and interrupt sequence

The main program contains **101 color-register writes**, plus eleven display
setup writes and three interrupt requests. Its first COLOR01–COLOR15 palette
group is loaded after line `$21`; another COLOR01–COLOR15 group is loaded
after `$43`. The subsequent
wait/write groups change selected registers through the gradients, then
load COLOR01 through COLOR15 again after `$A7`.

The six patch locations are:

| CPU store | Copper value word | Register | Most recent WAIT | Source |
| --- | --- | --- | --- | --- |
| `$ECE` | `$DAA` | COLOR10 | `$81` | One of four `SceneAccentColorChoices` words |
| `$ED4` | `$E4E` | COLOR12 | `$A7` | `Fighter0BeltColor`, `$61E` |
| `$EDA` | `$E52` | COLOR13 | `$A7` | `Fighter1BeltColor`, `$620` |
| `$EE0` | `$E42` | COLOR09 | `$A7` | `LowerSceneColor09`, `$622` |
| `$EE6` | `$E22` | COLOR01 | `$A7` | `LowerSceneColor01`, `$624` |
| `$EEC` | `$E62` | COLOR15 | `$F4` | `LateRasterColor15`, `$61C` |

Each target is the second word of a MOVE. For example, `$DA8` contains
the register offset `$0194`, while the adjacent label at `$DAA` denotes only
its mutable COLOR10 value. The formatter preserves that distinction and
the symbol-address verifier checks it after assembly.

The accent selector uses byte offsets 0, 2, 4 or 6 into four words:
`$0C68,$026E,$0E86,$04AE`. This assignment lasts in the list's register
sequence until COLOR10 is written again at `$E44`, after the `$A7` wait.
It is not a global replacement of every COLOR10 occurrence.

`UpdateFighterBeltColors` first writes `$0CC0` to lower COLOR09 state. In
mode 6 it writes default belt words `$0C00/$0E6E`. Otherwise each human flag
selects a score-rank lookup through the corresponding existing belt-color
table; a computer slot uses its default. These stores update RAM, which
`RefreshSceneCopperColors` later copies into the list.

The same refresh runs at `$FD8`, before keyboard sampling and command
processing in that VBlank. A later keyboard or game-state write therefore
does not retroactively change the word already copied by that refresh. The
guide records this instruction order without assigning a measured input
latency to it.

At line `$F4`, the final group writes mutable COLOR15 and then zeroes
COLOR01, COLOR05 and COLOR07. COLOR15's earlier write at `$E58` is a
separate record and is not the target of the `$EEC` patch.

The interrupt requests are:

| Following WAIT | Scene request address | Plain-list request address | Written value |
| --- | --- | --- | --- |
| `$43` | `$C9C` | `$EA4` | `INTREQ=$8010` |
| `$57` | `$D00` | `$EAC` | `INTREQ=$8010` |
| `$6B` | `$D38` | `$EB4` | `INTREQ=$8010` |

These request the Copper interrupt used by the staged sound-effect service.
They are not direct writes to audio sample registers. The phase handling
and request latches are documented in [audio-interrupts.md](audio-interrupts.md).

## A plain list does not itself make a black screen

`PlainDisplayCopperList` has no color-register writes. The screen-suppression
and title-restart branches explicitly load `TitleBlackPalette` through CPU
instructions. The ordinary title branch instead calls `ServiceTitleVBlank`,
whose stages can choose colors and replace the selected Copper list.

This distinction matters when identifying what the player sees: the list's
name describes its contents, not a guarantee that the resulting display is
black. The CPU palette and any later list selection remain part of the path.

## Six CPU list selections

| Store to COP1LCH | Selected list | Immediate COPJMP1 access | Path |
| --- | --- | --- | --- |
| `$F30` | Scene | `$F3A` | Display initialization |
| `$FEA` | Plain | `$FF4` | Screen updates suppressed |
| `$1060` | Plain | `$106A` | Restart requested while in title mode |
| `$10AE` | Plain | `$10B8` | Ordinary title VBlank service |
| `$10D2` | Scene | None on this path | Ordinary non-title VBlank path |
| `$2CBE` | Title wipe | `$2CC8` | Particle/title-band stage |

The six original address immediates now use symbolic list names. Their exact
opcode bytes are checked before substitution and after assembly. An immediate
strobe and a list-address update without one remain distinct in the source.
The Copper's vertical-blank restart and jump-strobe mechanisms are described
in the same hardware manual; this pass does not emulate their timing against
the CPU interrupt handler.

The CPU also writes the current display framebuffer's bitplane pointers
directly at `$EF4..$F22`. Therefore the literal pointers in the lists alone
do not determine every displayed frame. The exact CPU call order and the
stored list contents are established; a cycle-accurate race/order model is
outside this extraction.

## Title wipe: ten stores, nine distinct wait words

The title program has eight successive groups writing COLOR00 through
COLOR07, followed by a ninth ordinary wait and the end wait. It has **no
INTREQ writes**. Selecting it can replace the remaining schedule of a
previous list; one cannot infer three completed Copper audio requests in
every title frame merely from the plain list's contents.

`UpdateTitleWipeCopperWaits` forms `((offset << 8) + $3401)` in a word and
writes `$2D68`. It adds `$0100` and writes `$2D68` again, replacing the first
value. Eight further additions/stores address the remaining eight waits.
The final nine line values are therefore `offset+$35` through `offset+$3D`,
with the original word arithmetic preserved.

On the documented initialization/increment path, offset starts at `$23`.
On odd master ticks, the bound skips the increment only when the current
value is already greater than `$A0`, so the offset can reach `$A1`. These values produce
line groups `$58..$60` through `$D6..$DE`, without an eight-bit wrap. The
loaded image's `$35..$3D` wait values are separate from that initialized
path. The list is patched/selected before the stage's later offset increment,
so that increment is used on a subsequent patch call.

## Reproduction and limits

```sh
python3 tools/analyze-copper-lists.py --image build/reconstructed.bin --check
```

Removing `--check` regenerates the JSON and SVG. The extractor verifies the
reference hash, all list records, six CPU selection opcodes, six palette
store targets and ten title wait stores. The formatter verifies source data
against those exact bytes before writing, accepts only numeric directives
or a fixed set of emitted include expressions, and verifies its own output.

Full regeneration then assembles the single source and checks all bytes and
maintained addresses. Copper records are explicitly excluded from CPU
instruction counts. The chart's RGB conversion is diagnostic; it does not
model a particular monitor, live patches, bus contention or a running game.
