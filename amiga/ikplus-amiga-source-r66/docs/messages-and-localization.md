# Scene messages, auxiliary text and language tables

The game has two different message systems. They share some fonts and drawing
helpers, but they use different IDs, bytecode rules and screen positions.

```text
scene message
    → bordered panel + text + speaking fighter

auxiliary message
    → small text drawn over the current scene
```

Do not decode one system with the other system's rules.

## 1. Scene messages

`SceneMessageId` is the requested byte ID. A negative value means that no scene
message should be shown. `PreviousSceneMessageId` caches the last request.

`UpdateSceneMessage` follows this order:

1. If the requested ID is negative, restore the old message area when the ID
   changed, clear the visible latch and return.
2. If a nonnegative ID is unchanged, redraw the current panel, text and speaker
   without choosing a new position.
3. If it changed, store the new ID. IDs 40 and above restore and suppress the
   message instead of reading width and pointer tables.
4. For IDs 0..39, load the English or German width and add two border cells.
5. If no message is visible, choose a new speaker column and reload the small
   decoration allocation budget.
6. Restore the old message area, draw the panel, interpret the text stream and
   draw the speaker.

The panel, its tapered pointer, the text and the speaker are separate drawing
operations. The graphics chapter explains their planar drawing and restoration.

## 2. Speaker placement

The placement routine works in a 40-column grid. One column corresponds to an
8-pixel text cell.

For normal modes it:

1. clears the 40-byte occupancy map;
2. calculates one occupied half-open interval for each fighter;
3. marks those intervals with values 1, 2 and 3;
4. scans from left to right and keeps the **first** longest zero run;
5. centers a six-column speaker footprint in a run of length six or more;
6. applies a separate neighbor-adjustment path to a shorter run;
7. chooses the text-left column from the speaker column and message width.

Equal-length free runs do not replace the saved result. This makes the search
left-biased.

Mode 6 does not search the map. It uses speaker column 34.

The narrow-run path uses signed byte tests and wrapping byte arithmetic. Its
local instructions are documented, but an ordinary-play execution of that path
has not been established. That limit should remain explicit.

## 3. Speaker and decorations

The speaker is drawn by temporarily borrowing fighter slot 0's visible pose,
facing and X position. The routine saves those three bytes, draws the figure,
then restores them. It does not select a fighter move or advance fighter state.

The four normal speaker phases are:

```text
$46, $47, $48, $47
```

`MessageSpeakerPoseBias` adds either `$00` or `$0C`. A per-message flag decides
whether the four-phase animation is used while the VBlank counter is below ten.

Eight small-decoration slots can draw marks around the speaker. A free slot
consumes one allocation from `MessageDecorationSpawnBudget`, chooses independent
X and Y offsets, and starts at phase 3. Existing phases count down before they
are drawn. The budget counts new allocations; it is not a frame timer.

## 4. Scene-message bytecode

`InterpretSceneMessage` selects the English or German stream and reads one byte
at a time. It stops at `$9B`, or when the byte offset reaches `$80`.

| Byte | Meaning |
| --- | --- |
| `$01..$09` | Draw that many blank cells |
| `$0A` | Insert the first-ranked fighter's name |
| `$0B` | Insert the second-ranked fighter's name |
| `$0C` | Insert the third-ranked fighter's name |
| `$30..$5E` | Draw one five-row font glyph |
| `$9A` | Use double-height source rows |
| `$9B` | End the stream |
| `$9C` | Start the next message line when the current line is below 3 |
| `$9D` | Draw two packed-BCD digits from `MessageNumberBcd` |
| `$9E` | Return to normal-height rows |
| anything else | Consume the byte without drawing or moving the column |

A leading `$9A` also saves the current line and selects line 3. A leading `$9E`
restores that saved line. Later height tokens change height only.

The glyph test accepts `$30..$5E`. Encoded byte `$5F` is therefore skipped even
though the stored five-row font contains an umlaut glyph at that index.

Ranked-name tokens first read `FighterStandings`, then select the actual fighter
slot's name, length and text color. German text changes the character base, but
the reviewed path continues to use the original length, offset and color arrays.

## 5. Auxiliary messages

`DrawAuxiliaryMessage` masks the message ID to five bits, so its normal selector
range is 0..31. The timer and ID are words, but the interpreter uses the masked
low ID.

The auxiliary stream grammar is:

| Byte | Meaning |
| --- | --- |
| `$00..$14` | Advance that many cells; zero changes nothing |
| `$20` | Advance one cell without drawing |
| `$9B` | End the stream |
| `$9C` | Add 40 cells to the row base and reset the horizontal cell count |
| `$9F` | Insert the eight-glyph belt name for player slot 0 |
| `$A0` | Insert the eight-glyph belt name for player slot 1 |
| other | Draw small-font glyph `(byte-$30) AND $3F` |

This means auxiliary `$0A` advances ten cells. It is not the ranked-name token
used by scene messages.

The English table stores 25 nonzero pointers followed by 16 zero longwords.
IDs 25..31 therefore cancel the auxiliary state through a null pointer. Stored
zero slots 32..40 lie outside the five-bit selector.

### Special auxiliary ID 24

ID 24 has an original code path that writes through the loaded image when the
signed timer is 50 or less. It writes successive longwords and subtracts from a
longword that spans instruction bytes. This is preserved exactly, but it is not
described as a normal text effect and no completed player-visible result is
claimed.

A separate terminated string at `$246C` says `MUST BE TYPED 4 TIMES`. No pointer
table entry or complete stored address selects it. It remains separate from the
ID-24 stream.

## 6. English and German tables

`UseGermanText` is a word. Zero selects English where a caller checks it; any
nonzero value selects German.

For scene messages, both languages store 42 pointers, while the update gate
accepts IDs 0..39. Stored slots 40 and 41 are aliases rejected by that gate.

The German scene streams contain twenty encoded `$5F` bytes intended as the
font's umlaut. The scene interpreter skips them because its upper glyph bound is
exclusive. The source comments preserve the implemented result instead of
silently correcting the text.

For auxiliary messages, only IDs 0..3 have separate German streams. German
slots 4..23 point to the English messages. The German table ends after 24
pointers, but the five-bit selector still permits IDs 24..31. Those values read
the following name metadata and text because there is no local bounds check.

German belt names use 24 fixed records of eight glyph bytes. This path uses the
small-font painter, so encoded `$5F` does draw the umlaut there.

## 7. Terms to keep separate

| Term | Meaning |
| --- | --- |
| scene-message ID | Selects a bordered message and speaker presentation |
| auxiliary-message ID | Selects a small overlay stream through a five-bit mask |
| speaker column | Column used for the temporary speaking figure |
| text-left column | Independent start column for the scene panel and text |
| message width | Stored text width plus two border cells |
| decoration budget | Number of new small marks that may still be allocated |
| language word | Zero English, nonzero German where the caller checks it |

The exact stored streams and historical selection evidence remain in
[text scripts](text-scripts.md), [placement investigation](placement-investigation.md)
and the research history. This chapter states the current source contract.
