# High-score, initials, belt and score contracts (R8)

The high-score system uses **six parallel 51-byte arrays**, with 50 visible
rows and one insertion workspace. R8 reconstructs their cold-start contents,
the exact qualification and stable-sort rules, the initials control loop,
all 24 belt records, and the BCD arithmetic that supplies the displayed scores.
It adds names for internal branches and table boundaries; it does not add or
change executable instructions.

Several details matter when reading the listing. The loaded arrays contain
zeros; startup generates the familiar descending scores. The apparent
zero-score test adds two bytes and can wrap to zero. A failed initials gate
still reaches a sort of all 51 rows. The belt finder compares a joined score
word as signed, whereas the sorter compares zero-extended bytes. Initials
finish paints the current selection but stores a separate three-byte buffer.
These are instruction-level findings, not reports of an emulator playthrough
or proof that every unusual numeric state occurs in ordinary play.

R21 subsequently adds a normal-play replay of qualification, stable insertion
and joystick initials entry. Its independently decoded snapshots record an
8,900-point candidate and the stored initials AEX. See the
[runtime coverage investigation](instruction-coverage.md#normal-play-high-score-entry)
and [high-score evidence](highscore-runtime.json). The unusual numeric edge
cases discussed below remain static findings unless that report says otherwise.

The evidence is in [the assembly listing](../source/ikplus.asm),
[highscore-contracts.cnf](../disassembly/annotations/highscore-contracts.cnf),
and the reproducible [manifest](highscore-contracts.json). The manifest contains
133 exact opcode records, the raw and initialized arrays, all default rows,
belt names/colors, finite arithmetic checks and explicit input/output examples.
Runtime addresses below use image origin `$0600`; subtract `$0600` for a file
offset. The input has 362,496 bytes and SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.

## 1. Stored arrays and cold-start defaults

| Array base | Existing label | One row's field | Row 50 address |
| --- | --- | --- | --- |
| `$098E` | `HighScoreHighBcd` | High two BCD digits of the score in hundreds | `$09C0` |
| `$09C1` | `HighScoreLowBcd` | Low two BCD digits of the score in hundreds | `$09F3` |
| `$09F4` | `HighScoreCandidateFlags` | Candidate marker carried through sorting | `$0A26` |
| `$0A27` | `HighScoreInitial1` | First small-font glyph index | `$0A59` |
| `$0A5A` | `HighScoreInitial2` | Second small-font glyph index | `$0A8C` |
| `$0A8D` | `HighScoreInitial3` | Third small-font glyph index | `$0ABF` |

All **306 loaded bytes** in `$098E..$0ABF` are zero. The block at
`$1844..$18B6` writes all six fields of all 51 rows. A matching startup
signature `$01010202` at `$64C` branches from `$17F2` to `$18C2`, skipping
this cold initialization. The ordinary session-state clear at `$77C6`
covers `$650..$98B`, so it does not clear these arrays. This establishes the
behavior of these reviewed reset paths; it does not imply a disk-save format.

### Initials are generated from a split hint

`DefaultHighScoreInitialsText` spans `$16F2..$178A`: **153 consumed bytes,
or 51 triples**. Startup subtracts `$30` from each source byte, then stores
the resulting indices in the three arrays 51 bytes apart. The source uses
the same five-row font encoding cataloged in [text-scripts.md](text-scripts.md).
Thus source `$3C` becomes glyph `$0C`, a dot. It must not be transcribed as
ASCII `<`.

Another **21 bytes**, seven `ADM` triples, remain at
`HighScoreInitialsSeedTail` (`$178B..$179F`). The 51-iteration initializer
does not consume them. The last consumed triple belongs to workspace row 50,
which also starts as `ADM`; the remaining suffix is not needed to produce the
50 visible default names. This is a bounded access finding, not a proof that
no possible computed address could ever read that suffix.

### Score generation and the extend flag

The shared byte at `$652` starts as zero. Each iteration writes it to the
low-score array, then uses `SBCD` with source byte 1 to prepare the next
value. The final initials `SUBI.B #$30` in each iteration has no borrow for
the stored source bytes, and therefore leaves `X=0` before `SBCD`. The
low-score sequence is `$00,$99,$98,...,$50`, while all high bytes and
candidate flags are cleared. After the loop, `$18AC/$18B0` override row zero
with score bytes `$01,$00`.

The resulting score is `100 * decimal(high_byte:low_byte)`: 10,000 points,
then 9,900 down to 5,000. The following table is generated from the reference
seed and that loop, including the normally hidden insertion workspace.

| Array row | Visible rank / role | Points | Initials |
| ---: | --- | ---: | --- |
| 0 | 1 | 10,000 | `WHY` |
| 1 | 2 | 9,900 | `NOT` |
| 2 | 3 | 9,800 | `TRY` |
| 3 | 4 | 9,700 | `PRE` |
| 4 | 5 | 9,600 | `SSI` |
| 5 | 6 | 9,500 | `NGT` |
| 6 | 7 | 9,400 | `HEA` |
| 7 | 8 | 9,300 | `STE` |
| 8 | 9 | 9,200 | `RIS` |
| 9 | 10 | 9,100 | `KKE` |
| 10 | 11 | 9,000 | `YOR` |
| 11 | 12 | 8,900 | `THE` |
| 12 | 13 | 8,800 | `TKE` |
| 13 | 14 | 8,700 | `YFO` |
| 14 | 15 | 8,600 | `RTR` |
| 15 | 16 | 8,500 | `OUS` |
| 16 | 17 | 8,400 | `ERS` |
| 17 | 18 | 8,300 | `TOD` |
| 18 | 19 | 8,200 | `ROP` |
| 19 | 20 | 8,100 | `ORT` |
| 20 | 21 | 8,000 | `HES` |
| 21 | 22 | 7,900 | `KEY` |
| 22 | 23 | 7,800 | `FOR` |
| 23 | 24 | 7,700 | `SHA` |
| 24 | 25 | 7,600 | `DOW` |
| 25 | 26 | 7,500 | `S..` |
| 26 | 27 | 7,400 | `.MO` |
| 27 | 28 | 7,300 | `STO` |
| 28 | 29 | 7,200 | `FTH` |
| 29 | 30 | 7,100 | `ETW` |
| 30 | 31 | 7,000 | `ENT` |
| 31 | 32 | 6,900 | `YCO` |
| 32 | 33 | 6,800 | `DES` |
| 33 | 34 | 6,700 | `ARE` |
| 34 | 35 | 6,600 | `FOU` |
| 35 | 36 | 6,500 | `RLE` |
| 36 | 37 | 6,400 | `TTE` |
| 37 | 38 | 6,300 | `RSL` |
| 38 | 39 | 6,200 | `ONG` |
| 39 | 40 | 6,100 | `FOR` |
| 40 | 41 | 6,000 | `EXA` |
| 41 | 42 | 5,900 | `MPL` |
| 42 | 43 | 5,800 | `ETR` |
| 43 | 44 | 5,700 | `YTY` |
| 44 | 45 | 5,600 | `PIN` |
| 45 | 46 | 5,500 | `GFI` |
| 46 | 47 | 5,400 | `SH.` |
| 47 | 48 | 5,300 | `ADM` |
| 48 | 49 | 5,200 | `ADM` |
| 49 | 50 | 5,100 | `ADM` |
| 50 | Workspace | 5,000 | `ADM` |

The label `HighScoreLowBcdRow5` at `$09C6` has an unrelated-looking inbound
`LEA` at `$24840`. Its next instruction writes a word at displacement
`-940`, reaching `$061A`, the startup disk status. That reference does not
read or overwrite the row-five score byte. Keeping both the data-field label
and the effective-address explanation prevents a false high-score reference.

## 2. What the score bytes mean

The running totals are three adjacent three-byte packed-BCD fields at `$7D6`.
Their bytes represent two decimal digits apiece, most significant first.
The per-round score uses two parallel arrays at `$843` and `$846`.

| Fighter slot | Three total bytes | Round high / low bytes | Score HUD cell origin | HUD color index |
| ---: | --- | --- | ---: | ---: |
| 0 | `$7D6,$7D7,$7D8` | `$843 / $846` | 40 | 1 |
| 1 | `$7D9,$7DA,$7DB` | `$844 / $847` | 50 | 4 |
| 2 | `$7DC,$7DD,$7DE` | `$845 / $848` | 60 | 5 |

The first two total bytes encode the score in hundreds. The third byte
contains tens/units. `AwardScoreAndDrawDigits` (`$7D44`) adds only to the
first two bytes; it leaves the third unchanged. The reviewed normal
initialization clears that byte, so ordinary awards in this path preserve
two trailing zero digits. The high-score candidate copies only the first
two bytes and the list painter explicitly appends two zero digits.

`CurrentFighterSlot` is an expected slot index 0–2. The routine does not
clamp it. The three offsets at `$7D3E` are `[0,3,6]`. The score painter also
reads the preceding three bytes at `$7D3B` as HUD cell origins `[40,50,60]`
and the following three at `$7D41` as color indices `[1,4,5]`. These cell
origins are on the second 40-cell HUD row, at horizontal columns 0, 10 and
20 respectively.

### Two independent BCD additions

The byte `PendingScoreHundredsBcd` (`$83C`) is a BCD number of hundreds:
`$01` means 100 points and `$50` means 5,000 points. After the latch gate,
the routine performs two independent operations:

1. Clear CCR, add the pending byte to the selected round low byte with
   `ABCD`, then propagate `X` into the round high byte with `ABCD 0`.
2. Clear CCR again at `$7D92`, perform the same addition on the total's
   middle/high bytes, then redraw the total's three bytes as six digits.

The intervening `CLR.W D4` does not clear `X`; the second explicit CCR
write prevents round-score overflow from entering the total-score chain.
There is no saturation or stored overflow beyond the high byte. For valid
BCD operands, each four-digit value of hundreds wraps modulo 10,000.

| Example input | Award | Stored result through this path | Qualification |
| --- | ---: | --- | --- |
| 9,900 points (`$00,$99,$00`) | 100 | 10,000 (`$01,$00,$00`) | Ordinary carry into the high byte |
| 995,000 (`$99,$50,$00`) | 5,000 | 0 (`$00,$00,$00`) | Terminal BCD carry is discarded |
| 999,942 (`$99,$99,$42`) | 100 | 42 (`$00,$00,$42`) | Synthetic example showing the third byte is unchanged |
| 123,400, pending zero | 0 | 123,400, redrawn | Active zero award leaves the latch zero |
| Any score, latch nonzero | Any | Unchanged; no score redraw | The gate returns before the save/add/draw body |

The models restrict BCD arithmetic claims to valid decimal nibbles. The
code has no invalid-BCD validation; this guide does not assign a portable
decimal meaning to malformed bytes.

### Latch, wrapper and register contract

`ScoreAwardLatch` (`$7D5`) is one shared byte. When it is nonzero,
`$7D46..$7D4A` return immediately. Otherwise the routine copies the pending
award into that latch, including zero, and executes its arithmetic/drawing
body. The active body preserves `D0-D4/A0-A2` as longwords. It uses **`D5.W`
as the six-digit countdown without saving it**, so that low word returns
zero on the active path. The early-return path does not alter it.

`AwardScorePreservingPendingState` (`$7E18..$7E32`) pushes the pending and
latch bytes, clears the latch, calls `$7D44`, then restores both bytes. This
forces the award even if the saved latch was nonzero. Restoring those two
control bytes does not undo the accumulated round or total scores. The
reviewed direct wrapper callers are `$BB40` and `$D22A`; ordinary award
callers are `$607C,$6286,$7BA0,$7E24,$B81E,$C6D8`.

### HUD digits and round pips use different representations

The six-digit HUD blanks leading zero digits with eight-row-font index
`$0A`; it always paints the last low nibble, including zero. Thus an
all-zero valid score shows five blanks followed by `0`. The five-row
font used for high scores and initials has its blank at **`$10`**. Font
indices cannot be transferred between these two fonts by name alone.

`DrawSmallBcdByte` (`$ACBA..$AD16`) prints two five-row-font digits. It uses
shared byte `$653` to hold the input and `$652` as the replacement for
leading zeros, then advances **`D2.B` twice**. A first nonzero digit changes
the replacement to zero. The list painter begins score conversion with
replacement `$10`, prints high/low/zero bytes, and overwrites the final cell
with glyph zero at `$AC7A..$AC80`.

Round points at `$7D2..$7D4` are ordinary binary counts. The pip helper
adds the pending count at `$842`, uses a signed byte clamp at 7, and draws
six copies of glyph `$0C`. Filled colors are `[1,4,5]`; empty colors are
`[3,3,3]`. For normal small nonnegative counts, a stored seven still produces
six full pips. The signed clamp is not a general unsigned cap for arbitrary
high-bit inputs. Pips do not represent BCD hundreds.

## 3. Qualification, ties and the common sort

`ProcessHighScoreEntry` (`$A110`) first tests `InitialsPlayerSlot` as a
signed byte. A negative value goes straight to sorting and browsing. With
a nonnegative value, it clears candidate markers in rows 0–49, marks
workspace row 50, and copies two score bytes into that row.

The controller and score source are separate accesses. The controller
reader indexes `PlayerJoystickCodes` by `$85A`. The score copy reads
`ThirdPlaceFighterSlot` at `$697`: zero selects total offset 0, and **every
nonzero value selects offset 3**, the second fighter's total. It does not
multiply an arbitrary fighter index by three. The normal match-over
preparation at `$619E` copies `$697` into `$85A`, but the high-score routine
does not re-establish or validate that relationship itself.

### The byte-sum zero gate

The decisive instructions at `$A174..$A17C` load the high score byte,
`ADD.B` the low byte, then `BEQ`. The tested expression is:

```text
((high_byte + low_byte) & 255) == 0
```

Besides `$0000`, these **15 nonzero valid BCD words** satisfy the gate:

| Score word in hundreds | Points | Score word in hundreds | Points | Score word in hundreds | Points |
| --- | ---: | --- | ---: | --- | ---: |
| `$6799` | 679,900 | `$6898` | 689,800 | `$6997` | 699,700 |
| `$7090` | 709,000 | `$7789` | 778,900 | `$7888` | 788,800 |
| `$7987` | 798,700 | `$8080` | 808,000 | `$8779` | 877,900 |
| `$8878` | 887,800 | `$8977` | 897,700 | `$9070` | 907,000 |
| `$9769` | 976,900 | `$9868` | 986,800 | `$9967` | 996,700 |

The taken branch precedes the three dot writes at `$A180..$A18C`, so it
retains the old workspace initials. It joins the common failure tail, which
eventually jumps to `$A120`: **all 51 rows are sorted before browsing**.
A high nonzero zero-sum score can therefore move into a visible row in this
static model despite skipping initials entry, carrying those retained
initials. Whether play actually reaches such a score is a different question.

If the sum is nonzero, candidate initials become three dots, and comparison
at `$A194..$A19E` requires `row49 < row50`. Equality fails that gate. The
qualifying branch sorts, scans marker rows 0–49, and only proceeds to initials
if it finds a nonzero marker there. A missing marker returns to the failure
message and common sorted browser.

The deterministic examples below start from the extracted cold defaults.
“Saved initials before entry” is the candidate row's state after sorting,
before the player is allowed to change it.

| Candidate points | Initials-entry branch | Sorted candidate row | Saved initials before entry |
| ---: | --- | ---: | --- |
| 0 | Skipped | 50 | `ADM` |
| 5,000 | Skipped | 50 | `...` |
| 5,100 | Skipped | 50 | `...` |
| 5,200 | Taken | 49 | `...` |
| 10,000 | Taken | 1 | `...` |
| 679,900 | Skipped | 0 | `ADM` |

### Stable sorting and helper returns

`SortHighScoreRows` at `$AD16` always performs 50 shrinking passes:
50 comparisons, then 49, down to 1, totaling **1,275 comparisons**. There
is no early exit for already sorted input. The key is the high byte followed
by the low byte, both in descending order.

`CompareHighScoreRows` at `$AD54` receives indices in `D1.W/D2.W`.
It clears the low words of `D0/D3`, loads the high bytes, and compares them
as words. Only equal high bytes lead to the low-byte comparison. Because
each operand is then in 0–255, its signed branches order the byte values
the same way as unsigned comparisons. Valid packed BCD therefore sorts in
decimal order, including score words whose top bit is set. Invalid BCD is
still ordered lexicographically; no decimal conversion is attempted.

The helper returns the last `CMP.W` **condition codes**, not a Boolean
register. `D0.W`, `D3.W` and `A0` are scratch; the row indices are unchanged.
The sort swaps only when the earlier score is lower, so equal rows preserve
their existing order. A new equal candidate starts after all 50 visible rows
and remains after every pre-existing equal score.

`SwapHighScoreRows` at `$AD7E` exchanges the same pair of offsets in all six
arrays, adding 51 to both indices after each field. It preserves
`D0-D3/A0-A3`, including the supplied indices. Its shared six-field counter
at `$652` is left zero. The score, candidate marker and initials move together.

## 4. Viewport selection and browsing

The stored candidate row at `$85B` is an absolute array index. The viewport
start at `$8FA` and selected visible line at `$8F9` are separate bytes.

| Located candidate row | First visible row | Selected visible line |
| --- | --- | --- |
| 0–5 | 0 | Candidate row |
| 6–44 | Candidate row | 0 |
| 45–49 | 45 | Candidate row minus 45 |

`DrawVisibleHighScoreRows` at `$AB94` draws at most six lines and stops
after absolute row 49. The bottom candidate window therefore has **five
rows**, 45–49; it does not expose the workspace. Browser starts can be
46–49 and then show only four, three, two or one row. The manifest records
all 50 candidate-to-viewport mappings.

The six initials-cell words are `$02B8,$02E0,$0308,$0330,$0358,$0380`,
or cells 696, 736, 776, 816, 856 and 896. They put the initials at text
column 16 on successive 40-cell rows. A normal qualifying bottom row uses
only visible-line indices 0–4, even though six offsets exist.

The browser's fighter setup shares the title presentation's retained
`$57` argument. `$A330` clears D0.W once before visiting slots 2, 1 and 0.
Each pass calls `ForceFighterMove` at `$A34C`, then loads D0.B with `$57`
at `$A352` to store a blank visible pose. The next pass therefore forces
move `$57`: slot 2 receives active move/cursor `$00/$00`, while slots 1
and 0 receive `$57/$17`. All three requests are cleared and all three
visible poses are `$57`; this does not mean that all three active moves
are zero.

The out-of-nominal-range move reads its start from `$9E61=$17` and its end
from `$9E62=$05`, both within the pose stream. An ordinary animation end
test reached with that state reselects because cursor 23 is already at or
beyond end 5. This static result does not establish a particular visible
fault or replace later control decisions. See
[fighter-control-contracts.md](fighter-control-contracts.md) for the exact
setup loop and `ForceFighterMove` register contract.

`BrowseHighScoreTable` starts at absolute row 49. Its first phase draws a
frame, then decreases the first row while its signed wrap-count check is
below four. Reaching row zero or seeing one of the browse key bytes enters
the manual-phase timeout check. Otherwise, reaching four at that check
closes the browser. The manual phase continues while the signed wrap byte
is below five.

The key comparisons are **translated Up/Down codes `$48/$50`**, not text
characters. `KeyboardCodeTranslation` entries for raw positions `$4C/$4D`
at `$1B2A/$1B2B` contain those values. Up decreases a nonzero first-row
index; Down increases one below 49. The browser itself does not consume or
clear the newest key-history byte. Continued movement is therefore governed
by that history and its asynchronous keyboard updates, not a local new-key
edge detector. The event-history mechanism remains documented in
[keyboard-commands.md](keyboard-commands.md).

## 5. Initials selector, acceptance and timing

### State and alphabet

| Address | State | Representation |
| --- | --- | --- |
| `$85A` | Controller selector | Byte used directly as a joystick-code index |
| `$85B` | Candidate row | Absolute sorted row, expected 0–49 |
| `$85C` | Direction-repeat counter | Byte incremented on the active non-title VBlank path |
| `$85D` | Current selection | Font index, normally `$10..$2A` |
| `$85E/$85F` | Current/previous fire release state | 1 = released, 0 = pressed |
| `$860` | Direction nibble | Low four bits of normalized joystick code |
| `$861` | Character position | 0, 1 or 2 |
| `$862` | UI wrap counter | Byte incremented on overflow of `$608` |
| `$936..$938` | Accepted initials buffer | Three small-font indices, initially `$0C,$0C,$0C` |

The 27 selectable indices are blank `$10`, then `A..Z` at `$11..$2A`.
The initial selection is `A`. Dot `$0C` is the unaccepted placeholder and
is outside the selectable cycle. Entry samples fire and copies its release
state to the previous-state byte; fire already held at entry cannot count
as a fresh acceptance.

### Exact poll order

| Condition, in tested order | Action |
| --- | --- |
| Signed wrap byte is at least 10 | Go to finish before sampling fire |
| Fire is pressed, previous state was released | Accept one glyph |
| Fire is pressed, previous state was pressed | Skip direction processing; draw blink |
| Fire is released | Set previous state to released, then test repeat |
| Signed repeat byte is below 5 | Draw blink without a direction step |
| Repeat is ready | Clear it, then examine the two horizontal bits |

The direction operations use clear bits in the normalized nibble:

| Bit 2 | Bit 3 | Result |
| --- | --- | --- |
| 0 | Either | Decrement selection |
| 1 | 0 | Increment selection |
| 1 | 1 | Leave selection unchanged |

Both bits clear prefer decrement. The other two direction bits do not
affect this branch. Decrementing blank wraps to `Z`; incrementing `Z` wraps
to blank. Before a change, the old glyph is painted in color 15; the new
selection is then painted by the blink path. Even neutral input consumes a
ready repeat opportunity because the counter is cleared before direction
testing. Held fire skips that clearing step.

Both counter tests are signed byte comparisons. Repeat values 5–127 are
ready, while 0–4 and 128–255 are not. Timeout values 10–127 take the finish
branch, while 0–9 and 128–255 do not. These exact ranges describe the
instructions; they are not an assertion that the loop normally allows a
counter to traverse every byte value.

### Clock writes and the blink

At `$0FAA` the VBlank path increments `MasterVBlankTick` (`$608`), and
overflow increments `$862`. These writes occur before the later title,
screen-suppression and freeze decisions. The repeat increment at `$10FA`
occurs on the later active non-title path, after the suppression/freeze
gates. Consequently the two counters have different update conditions.

Initials entry clears wraps, repeat and character position; it does not
itself clear the low master tick. The earlier high-score display clock setup
at `$A450` clears wraps and masks the low master tick to 0–15. During
initials entry the blink selects color 4 for master phases 0–23 and color 8
for phases 24–31, using `tick & 31`. It requests one tick through the shared
`WaitVBlankTicks` helper after painting.

Each acceptance saves the chosen glyph into the buffer, resets the
selection to `A`, clears repeat, and masks the low master tick to 0–7.
For the first two acceptances it also advances the character position and
masks wraps to 0–3. The third acceptance branches to finish before that
wrap mask and increment.

These clock operations rule out a simple per-letter seconds interpretation.
For a hypothetical uninterrupted sequence with wraps set to zero, low tick
`p`, and no other clock writes, the tenth wrap takes `2560-p` increments.
The actual routine resets/masks clocks and reads shared bytes while
interrupts remain enabled; groups of reads and writes are not atomic.
The JSON examples explicitly use stable snapshots and do not model races,
display scheduling or a wall-clock duration.

### The finish glyph and saved initials have different sources

At `$A880`, the shared finish tail paints **`InitialsSelectedGlyph`** in
color 9. It then writes **the three bytes of `InitialsGlyphBuffer`** into
the three initials arrays at the sorted candidate row.

On the third fire acceptance, the chosen third glyph has already been saved
before `$A84E` resets the selection to `A`. Therefore the accepted third
glyph remains in the saved buffer, while this finish paint is asked to draw
`A`. For example, buffered `ABZ` remains `ABZ`; the shared finish paint
receives glyph `$11`. The small painter works through glyph masks, and the
caller later requests another full high-score frame at `$A2A0`. This guide
does not infer a persistent screen typo or how long any intermediate pixels
would be visible.

On timeout, the currently highlighted glyph is painted by the same tail
but is **not accepted into the buffer**. Untouched positions remain dots.
A timeout while `Z` is selected in the second position after accepting `A`
stores `A..`. Entry timeout is checked before a new fire read, so an already
observed timeout branch is not overridden by a simultaneous-looking press
in the stable-snapshot model.

## 6. Belt thresholds, names and colors

`FindBeltRankForScore` (`$A9BC..$A9E4`) accepts the joined score word in
`D7.W`, scans 23 word thresholds, and returns rank 0–23 in `D1.W`.
Equality advances to the next rank. `D0.L/A0.L` are saved and restored;
`D7` is unchanged. The routine clears only `D1.W`, so its upper word retains
the incoming value. Callers use the returned word index.

Each rank selects eight encoded bytes from English `$AA12..$AAD1` or
German `$1BA3E..$1BAFD`, plus a word in each fighter's color table. The
names below preserve the font's dots and `Ü`. Belt-name drawing uses the
small-font path, so its German `Ü` is accepted; the separate scene-message
interpreter's `$5F` exclusion does not apply here.

The minimum column describes the ordinary nonnegative score-word range.
The signed edge case immediately following the table is part of the exact
contract.

| Rank | Minimum points | English, eight glyphs | German, eight glyphs | Fighter 0 RGB | Fighter 1 RGB |
| ---: | ---: | --- | --- | --- | --- |
| 0 | 0 | `WHITE..1` | `WEISS..1` | `$0EEE` | `$0CCC` |
| 1 | 6,000 | `WHITE..2` | `WEISS..2` | `$0EEE` | `$0CCC` |
| 2 | 7,500 | `WHITE..3` | `WEISS..3` | `$0EEE` | `$0CCC` |
| 3 | 10,000 | `YELLOW.1` | `GELB...1` | `$0EE0` | `$0CC0` |
| 4 | 12,000 | `YELLOW.2` | `GELB...2` | `$0EE0` | `$0CC0` |
| 5 | 15,000 | `YELLOW.3` | `GELB...3` | `$0EE0` | `$0CC0` |
| 6 | 18,000 | `GREEN..1` | `GRÜN...1` | `$06E6` | `$00C0` |
| 7 | 20,000 | `GREEN..2` | `GRÜN...2` | `$06E6` | `$00C0` |
| 8 | 24,000 | `GREEN..3` | `GRÜN...3` | `$06E6` | `$00C0` |
| 9 | 26,000 | `PURPLE.1` | `VIOLETT1` | `$0A0A` | `$0E0E` |
| 10 | 30,000 | `PURPLE.2` | `VIOLETT2` | `$0A0A` | `$0E0E` |
| 11 | 34,000 | `PURPLE.3` | `VIOLETT3` | `$0A0A` | `$0E0E` |
| 12 | 38,000 | `BROWN..1` | `BRAUN..1` | `$0A40` | `$0E86` |
| 13 | 43,000 | `BROWN..2` | `BRAUN..2` | `$0A40` | `$0E86` |
| 14 | 47,000 | `BROWN..3` | `BRAUN..3` | `$0A40` | `$0E86` |
| 15 | 50,000 | `BLACK..1` | `SCHWARZ1` | `$0000` | `$0000` |
| 16 | 55,000 | `BLACK..2` | `SCHWARZ2` | `$0000` | `$0000` |
| 17 | 60,000 | `BLACK..3` | `SCHWARZ3` | `$0000` | `$0000` |
| 18 | 67,500 | `BLACK..4` | `SCHWARZ4` | `$0000` | `$0000` |
| 19 | 75,000 | `BLACK..5` | `SCHWARZ5` | `$0000` | `$0000` |
| 20 | 85,000 | `BLACK..6` | `SCHWARZ6` | `$0000` | `$0000` |
| 21 | 92,500 | `BLACK..7` | `SCHWARZ7` | `$0000` | `$0000` |
| 22 | 100,000 | `BLACK..8` | `SCHWARZ8` | `$0000` | `$0000` |
| 23 | 125,000 | `MEGAHERO` | `MEGAHERO` | `$0000` | `$0000` |

### Signed score-word edge

The threshold comparison is `CMP.W D0,D7` followed by `BLT`, using
**signed words**. Any input with bit 15 set fails the first positive
threshold comparison and returns rank zero. Among valid BCD words, that
is `$8000..$9999`: **800,000 through 999,900 points**, in 100-point steps.
There are 2,000 such valid words. The exhaustive static model confirms
that these are exactly the valid-BCD disagreements with an unsigned
threshold scan. The high-score sorter continues to order these scores by
their two positive zero-extended bytes.

### Color selection is conditional

The table words are `$0RGB`, with four-bit red, green and blue components.
Ranks 15–23 contain literal zero in both tables. They are values chosen
for specific lower-scene color state, not a complete frame palette.

`UpdateFighterBeltColors` at `$A938` first writes `$0CC0` to lower color-9
state `$622`. In mode 6 it assigns defaults `$0C00/$0E6E` to fighter color
state `$61E/$620` and returns. Outside that mode, each nonhuman flag uses
its corresponding default; a human flag selects a rank-derived table word
from that fighter's first two total-score bytes. The RAM values feed
`COLOR12/COLOR13` in the scene Copper list later, as detailed in
[display-copper.md](display-copper.md). A table value alone does not establish
the RGB of every occurrence of that fighter or text on the screen.

## 7. Reproduction and validation boundaries

Run the extraction against an independently supplied unpacked image:

```sh
python3 tools/analyze-highscore-contracts.py --image /path/to/reference.bin
python3 tools/analyze-highscore-contracts.py --image /path/to/reference.bin --check
```

The analyzer checks the full image hash before reading bounded regions.
It then verifies 133 exact opcode records and checks:

- All 306 loaded array bytes and all 306 generated fields across 51 rows.
- All 174 stored seed bytes, with the 153/21 consumed-tail split.
- All 23 thresholds, 24 English/German names and 48 color words, preserving
  the R7 font interpretation and matching the existing belt-name extraction.
- 40,000 valid-BCD byte addition/subtraction cases, including both extend
  inputs; 40,000 two-byte score cases using awards 0, 1, 50 and 99.
- All 10,000 valid four-digit BCD scores for the signed belt scan and
  wrapping byte-sum gate; all 432 alphabet/direction combinations.
- All 50 candidate viewports, equal-score stability, a reverse-ordered
  51-row six-field example, and explicit qualification/initials/score cases.

`format-highscore-tables.py` runs immediately after the text-script
formatter. Its **12 disjoint regions total 346 bytes**: the split initials
seed, pip colors, HUD columns/offsets/colors, six initials-cell words,
23 belt thresholds and both 24-word color arrays. It reuses the strict
DC/DS reader from `format-text-scripts.py`; it does not rewrite the six
zero-filled state arrays or any R7 text-script region.

```sh
python3 tools/format-highscore-tables.py /path/to/temporary-listing.asm \
    --original /path/to/reference.bin
```

The formatter checks symbol addresses, region lengths, directive syntax,
exact bytes and pinned table/layout hashes before a single write. Its
optional reference argument also regenerates and compares the entire
manifest. Local validation used a fresh scratch IRA output, the normal
source finishing step and the R7 text formatter. The new formatter passed,
a second run was byte-for-byte idempotent, and isolated vasm assembly of
its directives reproduced all 346 bytes with SHA-256
`04cb98520e1ae17b41319ec2b90b4b6e98188de8dd1743a838c526d3c0586e5e`.
A deliberately altered initials byte was rejected before any write.

These checks support the static representation and branch contracts. They
do not emulate keyboard/joystick timing, interrupt interleavings, display
raster visibility or unusual-state reachability. Whole-image integration
and byte-exact assembly remain recorded separately in
[verification.txt](verification.txt).
