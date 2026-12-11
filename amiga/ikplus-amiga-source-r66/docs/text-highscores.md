# Messages, high scores and initials

This chapter retains R3's UI analysis and R4's message pointer/decorative
marks, with R7's exact text-table/grammar findings and R8's high-score
contracts reconciled below. [High-score contracts](highscore-contracts.md)
provides the complete defaults, qualification edge cases, initials state
transitions, belt tables and score-arithmetic audit.
[Text scripts](text-scripts.md) provides the complete English/German and
auxiliary catalog, exact pointer bounds, control tokens, aliases and
selection evidence. The evidence is
the opcode stream in [the assembly listing](../source/ikplus.asm), with
maintained labels and banners in
[text-highscores.cnf](../disassembly/annotations/text-highscores.cnf) and
[message-decorations.cnf](../disassembly/annotations/message-decorations.cnf).
Addresses below are runtime addresses; subtract `$0600` for offsets in
the unpacked image. Names describe the reconstructed behavior and are not
claims about the original author's identifiers.

## Useful entry points

| Address | Label | Purpose |
| --- | --- | --- |
| `$1F1C` | `DrawAuxiliaryMessage` | Interpret auxiliary hints and special text, including inserted belt names |
| `$6C8C` | `BlinkPlayerHudMarkers` | Update the two human-player HUD marker countdowns |
| `$6CE0` / `$6CEE` | `DrawActivePlayerHudMarker` / `DrawInactivePlayerHudMarker` | Choose different marker bitmaps, then share the drawing tail |
| `$7E32` | `UpdateSceneMessage` | Restore an old message, place the speaker/panel and draw the selected message |
| `$7F44` | `ChooseMessageSpeakerColumn` | Use fighter occupancy to choose horizontal space |
| `$8148` | `ChooseSceneMessageLeftColumn` | Place the message relative to its width and speaker column |
| `$8194` | `DrawMessageSpeaker` | Temporarily use fighter-slot-zero drawing state to paint the speaker |
| `$82FA` | `RestoreSceneMessageBothBuffers` | Restore the message area in both fixed screen buffers |
| `$8A2E` | `InterpretSceneMessage` | Interpret colored names, line breaks, numbers and height commands |
| `$8C2A` | `DrawSceneMessageCharacter` | Paint a character from the five-row font |
| `$8CA8` | `DrawSceneMessagePanel` | Draw the enclosing message panel |
| `$8D72` | `PaintPlanarByteRows` | Paint a masked byte across four planes and one or more rows |
| `$A110` | `ProcessHighScoreEntry` | Qualify and insert a score, then enter initials or browse the list |
| `$A32C` | `BrowseHighScoreTable` | Run the high-score browsing display |
| `$A468` | `DrawHighScoreSceneFrame` | Restore, draw figures and high-score rows, then publish a frame |
| `$A4D0` | `AnimateHighScoreBorder` | Restore and redraw the moving decorative border |
| `$A5D6` / `$A5E8` | `DrawSmallGlyphBothBuffers` / `DrawSmallGlyphCurrentBuffer` | Shared small-font painter with two buffer policies |
| `$A6EA` | `EnterHighScoreInitials` | Select and accept three glyph indices |
| `$A8BC` | `ReadInitialsJoystick` | Select the proper player's joystick and normalize its button state |
| `$A9BC` | `FindBeltRankForScore` | Find a belt index from the two significant score bytes |
| `$AB94` | `DrawVisibleHighScoreRows` | Draw a window of up to six ranking rows |
| `$ACBA` | `DrawSmallBcdByte` | Draw two packed-BCD digits with leading-zero handling |
| `$AD16` / `$AD54` / `$AD7E` | `SortHighScoreRows` / `CompareHighScoreRows` / `SwapHighScoreRows` | Sort, compare and move all fields belonging to each ranking row |
| `$ADCE` / `$ADF4` | `RestoreLowerSceneBothBuffers` / `RestoreLowerSceneBackground` | Restore the lower 83 scanlines in both buffers or the current drawing buffer |

These entries are not all independent bodies. For example, `$6CE0` and
`$6CEE` share the tail at `$6CFA`; `$A5D6` and `$A5E8` share the painter
beginning at `$A5F4`. `ChooseMessageSpeakerColumn` also falls through to
`ChooseSceneMessageLeftColumn`. The listing preserves those relationships.

## Two different message formats

The game has two text interpreters. Their strings use related encodings,
but their control bytes and layout rules are different.

### Scene messages

`UpdateSceneMessage` (`$7E32`) compares the requested ID at `$691` with
the previous ID at `$692`. Changing the message restores its previous
background in both framebuffers. A negative ID suppresses the normal
message path. IDs below 40 select a width, color and text pointer; a
nonzero word at `$632` selects the German pointer/name tables.

Each language physically stores **42 scene pointers**, but the text
interpreter accepts only IDs 0–39. IDs 38–41 alias ID 31; the final two
slots fail that ID gate. IDs 33 and 34 are separate one-byte `$9B` streams.
The reviewed callers select IDs 0–32 and 35–37; the presence of other
table entries is not proof of a selector. Width storage contains 40 active
bytes plus one English/two German zero bytes, while the shared color and
speaker-animation arrays each hold 48 bytes.

`ChooseMessageSpeakerColumn` (`$7F44`) builds a 40-byte occupancy map at
`$904`. Fighter X positions, pose spans and facing determine occupied
columns. It finds the longest free run and applies corrections when that
run is too narrow. Mode 6 uses column 34. The following routine (`$8148`)
uses the speaker position and message width to choose the text's left
column, with special handling near both edges.

`InterpretSceneMessage` (`$8A2E`) then reads the stream through an
eight-bit offset at `$881`:

| Byte | Action supported by the opcodes |
| --- | --- |
| `$01..$09` | Emit that number of blank glyphs |
| `$0A..$0C` | Insert the fighter name in first, second or third place, resolving that rank through the slot permutation at `$695..$697` |
| `$30..$5E` | Draw the corresponding character; the painter subtracts `$30` to obtain its font index |
| `$40` | The font's blank glyph, within the ordinary character range |
| `$9A` | Enable doubled scanlines; when it is the first stream byte, also save the current line and select line 3 |
| `$9B` | End the message |
| `$9C` | If the current line is below 3, advance the line and reset the column to the message's left edge plus one |
| `$9D` | Draw the packed-BCD value at `$84C`, using a blank instead of a leading zero |
| `$9E` | Disable doubled scanlines; when it is the first stream byte, restore the saved line |
| Other bytes | Skip without drawing, except the special `$00` behavior below |

The glyph upper bound is literal and exclusive: `$5F` is **skipped** even
though the five-row font contains the Ü glyph at that code. R7 finds
twenty such bytes in the German scene scripts and one ignored `$21`.
The catalog preserves them as explicit ignored-byte tokens. Font punctuation
also differs from ASCII: `$3B` paints `!`, `$3C` paints `.`, `$3D` paints `+`,
`$5B` paints `=`, and `$5E` paints `/`. A stored script should not be
transcribed by reading its byte values as an ASCII string.

The name substitution uses three tables at `$8324`, `$8327` and `$8339`
for length, offset and text color. The English names at `$832A` are
`WHITE@`, `RED@` and `BLUE@`; `@` is a blank glyph here. The surrounding
message color is saved and restored around the substitution. Thus the
same stream can describe whichever fighter actually occupies a result
position without carrying a different string for every outcome.

German names at `$1BA0A` are `WEISS@`, `ROT@`, `BLAU@`, using the same
length, offset and color arrays as English. The copies of those metadata
arrays beside the German strings are not used by this reviewed substitution
path.

There are two small edge cases worth preserving in an accurate source
description. First, `$00` is **not** a string terminator: the literal
byte-count loop at `$8AB2` would draw 256 spaces after its counter wraps.
Second, the reader also stops when its byte offset becomes `$80`, even
without reaching `$9B`. The annotations describe those instructions
instead of simplifying the format into a zero-terminated string.

The dynamic number at `$84C` is deliberately named `MessageNumberBcd`.
For example, the remaining-time path stores `FightTimeBcd` there at
`$601A`; the bonus paths also assign it. It is not permanently a score or
a timer field.

### Auxiliary messages

`DrawAuxiliaryMessage` (`$1F1C`) masks the index at `$954` with `$1F`, then
selects a color from `$2484` and an English pointer from `$200E` or German
pointer from `$1B9A4`. A null pointer clears the active message index and
countdown. English storage has 25 nonzero pointer slots followed by sixteen
zero longwords; IDs 25–31 read null, and the remaining reserve lies outside
the mask. The German table has exactly 24 pointers: masked IDs 24–31 would
read the following name metadata/text. Only German IDs 0–3 have distinct
German auxiliary streams; IDs 4–23 reuse the English pointers. Its ordinary
stream loop starts at `$1F8C`:

| Byte | Auxiliary interpreter action |
| --- | --- |
| `$00..$14` | Advance the horizontal cell index by that amount |
| `$20` | Advance one cell without painting |
| `$9B` | End the message |
| `$9C` | Advance the base by 40 cells and reset the horizontal index |
| `$9F` | Insert the eight-character belt name derived from player 0's score |
| `$A0` | Insert the belt name derived from player 1's score |
| Other bytes | Subtract `$30`, paint through `DrawSmallGlyphCurrentBuffer` (which masks the font index with `$3F`), then advance one cell |

These strings include ordinary hints and the original game's special
messages. Unlike the scene glyph gate, the auxiliary/small-font path can
draw `$5F` as Ü. There is no scene-style 128-byte stream cap; all extracted
auxiliary streams reach their own `$9B` within the audited data bounds.

The exceptional path at `$1F46` has now been traced more precisely: masked
ID 24 with a signed hold at most 50 writes successive longwords beginning
at `$2484`, while decrementing a longword in executable code at `$1366`.
A conditional VBlank path can request ID 24 when fight time is `$26` and
the startup disk-check status word is nonzero. See
[exception-transfers.md](exception-transfers.md) for the exact control-flow
and write footprint, and [text-scripts.md](text-scripts.md) for the English
pointer/German table boundary. These static findings do not establish a
particular eventual crash, reset or ordinary gameplay occurrence.

## Painting the text

Both message paths use `Font8x5Rows`, but they position their glyphs
differently. `DrawSceneMessageCharacter` takes an encoded character in
`D0.B`, uses one of four longword byte offsets at `$833C`, and adds the current
framebuffer pointer and horizontal byte column. Each glyph contains five
source bytes. Double-height mode paints every byte twice. Intended calls
require bits 8–15 of both D0 and D1 to be clear: the byte subtraction and
byte-sized line shift feed word arithmetic/indexes without clearing those
bits. The scene interpreter establishes that precondition. The routine
preserves `D1-D2` as longwords; `D0` returns with the initial `$30`
subtraction already applied to its low byte. A3–A6 are untouched;
D3–D7/A0–A2 have painter outputs or scratch values.

`PaintPlanarByteRows` (`$8D72`) receives an opaque mask in `D0.B`, a row
counter in `D3.W`, a plane-zero address in `A0`, and color masks in
`D4-D7`. It preserves background bits outside the opaque mask, writes
the four planes at offsets 0, 40, 80 and 120, and advances `A0` by 160
bytes for each scanline. A body-first DBF loop paints `unsigned16(D3.W) + 1`
rows. The low words of `D0-D3` are saved/restored, but `MOVEM.W` sign-extends
each restored word into its full 32-bit register; the original upper halves
do not survive. `A0` remains advanced. The surrounding scene-glyph routine
separately restores D0–D2 as longwords, preserving its own wider contract.

See [R10 text-painter contracts](text-painter-contracts.md) for the exact
address masks, register widths, panel geometry and background restoration.

`DrawSmallGlyphBothBuffers` (`$A5D6`) and
`DrawSmallGlyphCurrentBuffer` (`$A5E8`) share a different layout path.
They take a **font index** in `D0.W`, a horizontal cell increment in
`D2.B`, the base cell in `$658`, a vertical byte offset in `$950` and
the color in `$935`. A 40-cell text row spans eight display scanlines,
or 1280 framebuffer bytes, although each glyph paints only five of those
lines. Both entry points preserve `D0-D7` and `A0-A3`. The first paints
both fixed buffers at `$70000` and `$78000`; the second selects the current
drawing buffer for both of its destination pointers.

The `$62E` word gates additional horizontally expanded edge pixels in
this small-font painter. This is separate from the five source rows and
the normal four-plane color masks.

## High scores are six parallel arrays

The ranking is not stored as 51 adjacent structures. Instead, it consists
of six arrays, each exactly 51 bytes long:

| Base | Label | Meaning of one row's byte |
| --- | --- | --- |
| `$098E` | `HighScoreHighBcd` | High two significant decimal score digits |
| `$09C1` | `HighScoreLowBcd` | Next two significant decimal score digits |
| `$09F4` | `HighScoreCandidateFlags` | Marker identifying the candidate during sorting |
| `$0A27` | `HighScoreInitial1` | First initial's font index |
| `$0A5A` | `HighScoreInitial2` | Second initial's font index |
| `$0A8D` | `HighScoreInitial3` | Third initial's font index |

Rows 0 through 49 are visible rankings. Row 50 is the insertion workspace;
its six field addresses are `$9C0`, `$9F3`, `$A26`, `$A59`, `$A8C` and
`$ABF`. The score keeps the two significant packed-BCD bytes of the
fighter's three-byte score. Drawing appends two zero digits, so the
stored value represents hundreds.

The loaded image contains zero in all 306 array bytes. Cold startup at
`$1844..$18B6` generates the defaults: 10,000 points followed by 9,900 down
to 5,000, including workspace row 50. It converts 51 triples from
`$16F2..$178A` into glyph indices by subtracting `$30`; source `$3C` is a
dot. Seven further `ADM` triples at `$178B..$179F` lie outside this loop.
A matching startup signature skips this initialization, and the ordinary
session clear ends at `$98B`, before the arrays. The complete 51-row
reconstruction is in [highscore-contracts.md](highscore-contracts.md).

`ProcessHighScoreEntry` copies the candidate into row 50, clears markers
in the 50 visible rows and gives the candidate marker value 1. Its first
score gate at `$A174..$A17C` uses **wrapping byte addition** of high and low
bytes. A zero sum takes the failure tail before candidate-dot initialization.
Besides the zero score, fifteen nonzero valid BCD values satisfy that test,
including `$6799` hundreds (679,900 points).

After a nonzero byte sum, the routine initializes candidate initials to
glyph `$0C` and compares row 49 with row 50 at `$A194..$A19E`; the
initials-entry branch requires the candidate to be greater. It sorts all
51 rows and scans the marker in visible rows 0–49 to recover the candidate's
absolute position. **The failure tail also sorts all 51 rows** before
browsing. A zero-sum candidate can therefore move into the visible list in
the static model, carrying retained workspace initials even though it
skipped entry. No ordinary-play occurrence of that edge case is asserted.

The score copy and controller selector are separate: score bytes come from
the third-place slot at `$697`, with zero choosing total offset 0 and any
nonzero value choosing offset 3. The initials reader indexes joystick codes
by `$85A`. Match-over preparation at `$619E` normally copies `$697` into
`$85A`; the high-score routine does not locally validate that relationship.

The sort at `$AD16` performs 50 shrinking passes of adjacent comparisons.
It makes exactly 1,275 comparisons, including when already sorted.
`CompareHighScoreRows` (`$AD54`) receives the two row indices in `D1.W`
and `D2.W`. It compares zero-extended score bytes, high first and low on
equality, and returns **condition codes**, not a Boolean register result.
`SortHighScoreRows` swaps only when the earlier score is smaller. Equal
scores therefore retain their relative order.

`SwapHighScoreRows` (`$AD7E`) exchanges one byte, adds 51 to both indices,
and repeats for all six arrays. It saves/restores `D0-D3` and `A0-A3`, so
the caller's row indices remain intact. The score, marker and initials
cannot become detached through this operation. Its shared byte counter
at `$652` finishes at zero.

`DrawVisibleHighScoreRows` (`$AB94`) begins at
`HighScoreFirstVisibleRow` (`$8FA`), draws at most six lines, and stops at
rank 50. It reads the initials from their individual arrays, derives the
belt from the two score bytes, and formats the rank and score with
packed-BCD operations. The separate `$8F9` byte is the selected line
within the viewport, used to position initials entry. Candidate rows 0–5
use first row zero; rows 6–44 begin at their own row; rows 45–49 begin at
45. That bottom candidate window has five rows. Browsing can start as late
as row 49, displaying just one row. Its `$48/$50` key-history comparisons
are translated Up/Down codes, as established by the keyboard translation
table, and do not consume the key history locally.

## Initials entry

`EnterHighScoreInitials` (`$A6EA`) initializes three temporary bytes at
`$936` to placeholder glyph `$0C`. The selected glyph starts at `$11`
(`A`) and cycles through `$10..$2A`: blank, then `A` through `Z`. The
letters are stored as font indices, not ASCII codes.

`ReadInitialsJoystick` uses `$85A` directly as its controller index, without
a local clamp. Normalized
joystick bit 4 is set when fire is pressed. This UI inverts it again, so
its `InitialsFireReleased` byte is 1 while released and 0 while pressed.
Entry copies the current release state to its previous-state byte, so a
button already held on entry cannot count as a fresh press.
The selection loop commits a character on the 1-to-0 transition, which
is a **new press**, and waits for release before another acceptance.
Direction bits are checked while fire is released. Left/right changes
the glyph after the signed repeat counter reaches five. Bit 2 clear
decrements; otherwise bit 3 clear increments. Both clear prefer decrement.
The repeat counter is cleared before those tests, including at neutral.
Values `$80..$FF` compare negative and fail the ready test.

The blink uses the low five bits of the master VBlank byte. The timeout
uses `$862`, which increments when that low byte wraps at `$0FB2`.
It must not be described as a seconds counter: one uninterrupted wrap is
256 VBlanks, and the UI itself resets or masks these clock values.
The timeout branch tests signed wrap count >=10 before reading fire.
Accepting any initial masks the low clock to 0–7; the first two acceptances
also mask the wrap count to 0–3. The repeat increment occurs later in the
VBlank path, after title/screen-suppression/freeze gates, while the master
clock and wrap increment occur earlier. Main-code reads and writes are
separately interruptible. No fixed per-letter wall-clock timeout is claimed.

After the third character or a timeout, the three temporary glyph bytes
are written to the three initial arrays at the located high-score row.
An unaccepted character retains its placeholder; the selected but not
yet accepted glyph is not silently copied as an initial.

The shared finish paint uses the current selection, whereas array writes
use the buffer. On the third acceptance, the selected glyph has already
reset to `A` before the color-9 finish paint, while the actual accepted
third glyph remains buffered and is stored correctly. On timeout, the
selected glyph is painted but not stored. The caller requests another
full high-score frame afterward; this static distinction does not establish
a permanent display mismatch or an observable duration.

## Belt ranks and colors

`FindBeltRankForScore` (`$A9BC`) accepts the two significant packed-BCD
score bytes in `D7.W` and returns an index 0 through 23 in `D1.W`.
It compares against 23 ordered word thresholds at `$A9E4`, preserving
`D0` and `A0`. The index selects an eight-byte name at `$AA12` (or the
German table) and separate player-color words at `$AAD2` and `$AB02`.
The English names progress through the numbered belt levels to
`MEGAHERO`.

The source retains the original **signed** word comparison in this belt
helper, and equality advances to the next rank. A packed-BCD word with
its top bit set returns rank zero at the first threshold. Among valid BCD
values this covers `$8000..$9999`, or 800,000–999,900 points. The high-score
sorter compares individual zero-extended bytes and orders those scores
normally. These are distinct instruction contracts.

The two color tables each contain 24 `$0RGB` words; ranks 15–23 contain
literal zero. Mode 6 and nonhuman slots use explicit defaults `$0C00/$0E6E`
instead of rank lookup. Human slots outside that mode select their table
word, which is written to RAM state and copied into the scene Copper list
later. The complete 23 thresholds, both eight-character name sets and all
48 color words are listed in [highscore-contracts.md](highscore-contracts.md).

## Score awards and HUD digits

`AwardScoreAndDrawDigits` at `$7D44` treats `$83C` as a packed-BCD number
of hundreds: `$01` adds 100 points, `$50` adds 5,000. Separate ABCD carry
chains update the selected round high/low arrays and the first two bytes
of its three-byte total. Each starts with `X=0`; the third total byte is
unchanged. No high-byte overflow is retained, so valid four-digit hundreds
wrap modulo 10,000.

A nonzero latch at `$7D5` skips arithmetic and drawing. An active zero
award still redraws and leaves the latch zero. The active routine saves
`D0-D4/A0-A2` but uses unsaved `D5.W` as its six-digit countdown, returning
that word as zero. The wrapper at `$7E18` saves pending/latch bytes, clears
the latch, calls the award routine and restores those bytes; it preserves
the resulting accumulated scores.

The six-digit HUD uses eight-row-font blank index `$0A`, while the small
high-score font uses blank `$10`. Leading HUD zeros become blanks, but the
last digit is always painted. Round pips use separate binary point counts,
normal stored maximum seven and six drawn cells; they are not BCD score
digits. Exact arithmetic examples, helper register contracts and caller
addresses are in [highscore-contracts.md](highscore-contracts.md).

## Newly recovered instruction ranges

This fragment classifies four spans that R2 left as data:

| Instruction range, end exclusive | Bytes | Evidence |
| --- | ---: | --- |
| `$6C8C..$6CC8` | 60 | HUD marker loop, two drawing calls, DBF and RTS |
| `$6CE0..$6CEE` | 14 | Alternate marker entry, branching to the existing shared tail |
| `$A4D0..$A5B0` | 224 | VBlank-called border routine and its four-side walker, both ending in RTS |
| `$A5B2..$A5D6` | 36 | Border bitmap selection and indirect restore/draw callback |

Total: **334 bytes** newly exposed as instructions by this fragment.
The table at `$6CC8..$6CE0` remains data, and the mutable word at
`$A5B0..$A5B2` remains data between the two recovered code ranges.

The decorative-border service is enabled by `$946` and called from
VBlank at `$116C`. It restores the old pieces, advances the phase by two
modulo 64, then draws the new pieces. The pattern wraps modulo eight.
The walker visits 12 pieces: four along the top, two on the right, four
along the bottom and two on the left. Its helper calls `JSR (A6)`;
the parent has selected `$1BCA8` for restoration or `$1BAFE` for painting.
The names describe that visible geometry; the exact artistic identity of
each border bitmap is not inferred from the code alone.

The restoration routines have two different extents. The message-only
restore at `$8DD0` copies 21 interleaved scanlines from pristine background
at offset `$4920`, corresponding to scanline 117. The lower-scene restore
at `$ADF4` starts at the same offset and copies 83 scanlines, reaching the
bottom of the 200-line scene. Their both-buffer wrappers preserve the
selected drawing-buffer pointer around the two calls.

## R4: the message pointer and decorative marks

The panel's tapered pointer is a separate seven-row graphic at `$22E7E`.
Its identity becomes clear after the startup artwork conversion at `$1BF8`;
the runtime pixels use palette index 4. `DrawSceneMessagePointer` (`$7F18`)
draws it at coarse X `4*MessageSpeakerColumn+19`, Y 138, using the current
drawing framebuffer. `D0=1` requests an ordinary restoration-list entry.
`RestoreSceneMessagePointerBothBuffers` (`$7EE4`) uses the same opacity mask
to restore matching background pixels in the current display and drawing
buffers. The pointer occupies rows 138–144, below the panel's separately
restored band at rows 117–137.

`AnimateMessageSpeakerDecorations` (`$825A`) operates on three eight-byte
arrays: phases at `$8A1`, X offsets at `$8A9` and Y offsets at `$8B1`.
It visits slots 7 through 0. A phase-zero slot can consume one allocation
from the budget at `$8EA`, choose independent X/Y offsets from two 32-byte
tables and start phase 3. Later calls draw phases 2, 1 and 0 at the same
position. A free slot with no remaining budget is skipped.

The converted artwork at `$22DC0 + 2*phase` consists of small dot and cross
shapes, five rows high, using palette indices 4 and 6. The drawing anchor is
coarse X `byte(4*MessageSpeakerColumn+14+Xoffset)`, Y `140+Yoffset`.
These marks change shape at fixed per-slot positions; their offsets are
not integrated as particle velocities. The foreground drawing machinery
records their restoration areas.

The budget is set to forty new allocations when the message update takes
its placement path for a previously invisible message. It is **not a
forty-frame timer**: several allocations can occur in one call. Placement
initializes only the first six phase bytes to `0,1,2,3,0,1`; slots 6 and 7
retain previous state, and the mode-6 shortcut bypasses that initialization.
There is no local VBlank divider in the decoration routine.

The sampled X bytes are `$8218..$8237`, and sampled Y bytes are
`$8239..$8258`. The separating byte at `$8238` and trailing byte at `$8259`
are preserved without being included in those lookups.

Finally, `RestoreCurrentSceneMessageBand` (`$8DC8`) is an explicit JSR/RTS
wrapper around `RestoreSceneMessageBackground`. Its two direct callers are
high-score cleanup paths. It copies 21 complete four-plane rows, 3,360
bytes, into the current drawing buffer at offset `$4920`; the callee
preserves all fifteen general data/address registers.

## Confidence and validation scope

The control bytes, table strides, comparisons, register saves and recovered
boundaries above follow direct opcode/data evidence. Speaker placement and
border labels summarize those code paths; this pass adds no new emulator
playthrough or original-author source attribution. Whole-image assembly
and reference-hash validation are recorded separately in
[verification.txt](verification.txt).
