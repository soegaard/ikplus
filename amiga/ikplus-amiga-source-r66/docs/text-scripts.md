# Text scripts, language tables and literal font behavior (R7)

R7 extracts **105 physically distinct terminated streams occupying 3,860
bytes**: 76 scene streams, 28 pointer-selected auxiliary streams, and one
additional auxiliary string for which no table entry was found. The four
pointer-table allocations contain 149 longword slots, including the English
auxiliary table's zero reserve. Those counts describe storage, not the number
of distinct messages known to appear during play.

The exact bytes, table entries, source addresses, control tokens, substitutions
and selection evidence are in [text-scripts.json](text-scripts.json).
[text-scripts.cnf](../disassembly/annotations/text-scripts.cnf) adds names and
comments to [the assembly listing](../source/ikplus.asm). It adds **no code
ranges**: the scripts remain data, and the new interpreter branch labels are
internal control-flow targets rather than additional callable subroutines.

This is a static analysis of the saved unpacked retail image, origin `$0600`,
SHA-256 `009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.
An address in this guide is a runtime address; subtract `$0600` for the file
offset. No interpreter, game session or suspicious memory-write loop was
executed to obtain the catalog.

## What the player sees

Scene scripts supply the speaking figure's result announcements, prompts,
bonus instructions and high-score comments. Result placeholders name whichever
fighter occupies a ranking position. A separate auxiliary path supplies Help,
belt information and keyboard-selected messages at cell-based positions lower
on the screen. Selecting German changes the scene scripts, their width table,
the fighter-name text and the belt names. Only the first four auxiliary
messages have separate German streams; the remaining ordinary auxiliary
entries point back to English storage.

The guide transcribes the **implemented** font/interpreter behavior. It does
not silently fix spelling or translate every byte into its ASCII character.
In particular, the German scene text stores twenty `$5F` bytes for the font's
Ü glyph, but the scene interpreter skips them. The German auxiliary and belt
paths can paint that glyph. A literal `$21` in one German scene stream is also
ignored; it does not draw an ASCII exclamation mark.

## How the data is represented

### Four pointer-table allocations, with different limits

All pointers are big-endian absolute longwords. End addresses are exclusive.

| Allocation | Range | Stored layout | Actual selector/read contract |
| --- | --- | --- | --- |
| English scene pointers | `$8926..$89CE` | 42 pointers | `InterpretSceneMessage` accepts IDs 0–39 |
| German scene pointers | `$1B86E..$1B916` | 42 pointers | Same interpreter and ID gate |
| English auxiliary pointers/reserve | `$200E..$20B2` | 25 nonzero pointers, then 16 zero longwords | `ID AND $1F` selects 0–31; 25–31 are null, 32–40 lie beyond the mask |
| German auxiliary pointers | `$1B9A4..$1BA04` | 24 nonzero pointers | The same mask allows eight reads past this physical table |

The auxiliary ID mask is therefore **not a bounds check against the German
table**. The eight following longwords are preserved in the JSON as
`german_out_of_table_reads`; they are metadata/text, not inferred message
pointers. In particular, German ID 24 would read `$06040500` from `$1BA04` if
the ordinary pointer-fetch path were reached. This is a statement about the
stored bytes and index arithmetic, not a claim about a particular resulting
display or fault on the machine.

English scene widths occupy 40 active bytes plus one zero byte at
`$88FD..$8926`; German widths occupy 40 active bytes plus two zero bytes at
`$1B844..$1B86E`. The renderer adds two cells for the panel border. The shared
scene color array at `$89CE` and speaker-animation flag array at `$89FE`
each physically contain 48 bytes. Extra storage does not expand the
interpreter's accepted ID range. Color values are palette indices, not RGB
triples.

### The five-row font is not an ASCII table

`Font8x5Rows` is exactly 48 five-byte glyphs at `$909E..$918E`. Its normal
encoded range is `$30..$5F`; subtracting `$30` gives indices 0–47. Digits and
uppercase letters happen to match ASCII codes. The punctuation does not:

| Encoded byte | Font index | Glyph represented by the five stored rows |
| --- | --- | --- |
| `$30..$39` | `$00..$09` | `0..9` |
| `$3A` | `$0A` | comma `,` |
| `$3B` | `$0B` | exclamation `!` |
| `$3C` | `$0C` | full stop `.` |
| `$3D` | `$0D` | plus `+` |
| `$3E` | `$0E` | copyright symbol `©` |
| `$3F` | `$0F` | solid block |
| `$40` | `$10` | blank glyph |
| `$41..$5A` | `$11..$2A` | `A..Z` |
| `$5B` | `$2B` | equals `=` |
| `$5C` | `$2C` | hyphen `-` |
| `$5D` | `$2D` | apostrophe `'` |
| `$5E` | `$2E` | slash `/` |
| `$5F` | `$2F` | Ü; stored in the font, excluded by the scene stream's glyph gate |

The mapping was checked against a direct enlarged rendering of these bitmap
rows. The JSON retains all 240 font bytes and their row addresses so the
transcription remains checkable. Fixed HUD time text uses a different,
eight-row font; its six bytes are included only to keep the adjacent German
data boundary explicit. The five-row mapping above must not be applied to
that HUD label.

## The two interpreter grammars

### Scene grammar: `InterpretSceneMessage`, `$8A2E`

The interpreter clears its byte offset, current line, saved line and height
flag, selects the current language's pointer, and reads one source byte at
a time. It ends on `$9B` or when incrementing the eight-bit offset makes it
negative at `$80`. Every extracted scene stream reaches `$9B` first; the
longest occupies 57 bytes including that end token.

| Byte or range | Implemented action | Catalog token |
| --- | --- | --- |
| `$01..$09` | Paint that many blank glyphs | `<BLANKS:n>` |
| `$00` | The decrementing byte-count loop wraps and paints 256 blanks | `<BLANKS:256>`; absent from the extracted streams |
| `$0A`, `$0B`, `$0C` | Insert the fighter name in rank 1, 2 or 3 | `<NAME1>`, `<NAME2>`, `<NAME3>` |
| `$30..$5E` | Paint one five-row glyph | Literal text; explicit `<BLANK40:n>` in the full program |
| `$9A` | Enable double-height source rows | `<DOUBLE>` |
| `$9B` | Return from the interpreter | `<END>` |
| `$9C` | If line index is below 3, increment it and reset the column to message-left + 1 | `<LINE>` |
| `$9D` | Paint two cells from `MessageNumberBcd`; replace a zero high nibble with a blank | `<BCD84C>` |
| `$9E` | Disable doubled source rows | `<NORMAL>`; absent from the extracted streams |
| Other values, including `$21` and `$5F` | Consume the source byte without painting or advancing the column | `<IGNORED:$xx>` |

A **leading** `$9A` also saves the current line and selects line 3; a leading
`$9E` restores the saved line. Neither operation resets the column. Later
height commands change height only. A `$9C` at line 3 makes no change,
including no column reset. The four line offsets at `$833C` are `$4A60`,
`$4E20`, `$51E0`, `$4CE0`, corresponding to scanlines 119, 125, 131 and 123
in the 160-byte interleaved framebuffer stride. The last is the centered
line used by the leading double-height announcement.

The upper glyph comparison at `$8B4C` is literally `CMPI.W #$005F,D0`
followed by `BGE`. The catalog therefore writes, for example,
`DR<IGNORED:$5F=Ü>CKE`, rather than presenting an intact `DRÜCKE` as the
literal output. The skipped byte contributes no blank cell. German ID 12
ends its visible wording with two dot glyphs and an ignored `$21`, not an
additional exclamation mark. Original spelling such as `KOMNT` and
`LEERTSATE` is also retained.

### Auxiliary grammar: `DrawAuxiliaryMessage`, `$1F1C`

After the exceptional ID-24 branch, the normal path reads the selected
pointer. Zero clears both `AuxiliaryMessageTicks` and `AuxiliaryMessageId`.
A nonzero pointer initializes cell base 600 (`15 × 40`) and a vertical byte
offset of 160, so the first glyph row begins at scanline 121. There is no
scene-style 128-byte source limit in this loop. The extracted streams are
nevertheless bounded by their `$9B` bytes; the longest is 77 bytes.

| Byte or range | Implemented action | Catalog token |
| --- | --- | --- |
| `$00..$14` | Add the byte value to the horizontal cell count; zero does nothing | `<ADVANCE:n>` |
| `$20` | Advance one cell without painting | `<SPACE20:n>` in the full program |
| `$9B` | Return | `<END>` |
| `$9C` | Add 40 to the saved row base and clear the horizontal count | `<ROW+n>` for consecutive row commands |
| `$9F` | Insert eight glyphs for fighter slot 0's score-derived belt | `<BELT0>` |
| `$A0` | Insert eight glyphs for fighter slot 1's score-derived belt | `<BELT1>` |
| Other values | Subtract `$30` and call the small painter, which masks the index with `$3F` | Literal font transcription |

An auxiliary `$0A` advances ten cells; it does not insert a ranked name.
`$9A/$9D/$9E` are not auxiliary height/number commands. They would enter
the fallback glyph calculation. All fallback bytes in the extracted
auxiliary streams select the verified 48-glyph font; the implementation
does not itself enforce that 48-glyph boundary. The small painter also
masks its horizontal offset to eight bits and its combined cell number to
ten bits. Those masks are retained in the manifest; this guide does not
replace them with a clipping rule that the code does not have.

Nine leading `$9C` commands advance from scanline 121 to 193. Each row
command advances eight display scanlines, although only five glyph rows
are painted. The default column move is a cell operation, not a proportional
font width.

## Substitutions are fixed records, not embedded scripts

### Ranked fighter names

`$0A..$0C` select `FighterStandings[0..2]` at `$695`, which contains fighter
slot indices. The slot then indexes three lengths at `$8324`, three offsets
at `$8327`, and three colors at `$8339`. The surrounding message color is
saved and restored. Both languages use those original metadata arrays:

| Fighter slot | Offset | Length in glyphs | English bytes decoded | German bytes decoded | Name color index |
| ---: | ---: | ---: | --- | --- | ---: |
| 0 | 0 | 6 | `WHITE ` | `WEISS ` | 6 |
| 1 | 6 | 4 | `RED ` | `ROT ` | 5 |
| 2 | 10 | 5 | `BLUE ` | `BLAU ` | 1 |

Each final space is a stored `$40` and is included in the length. This is
why a stream can place `<NAME1>` immediately before `WINS`. German copies
of the lengths, offsets and colors reside at `$1BA04`, `$1BA07` and
`$1BA19`. The reviewed substitution code does not switch to those copies;
it changes only the character base from `$832A` to `$1BA0A`.

### Belt names and dynamic numbers

The two auxiliary belt controls read the first two bytes of the relevant
fighter's three-byte packed-BCD total score. `FindBeltRankForScore` supplies
an index 0–23; `DrawBeltNameAtColumn` prints exactly eight bytes from
`EnglishBeltNames` (`$AA12`) or `GermanBeltNames` (`$1BA3E`). There is no
terminator in a belt record, and the auxiliary caller advances by eight
cells after the insertion. The JSON includes all 48 language/rank records.
Dots in names such as `WHITE..1` are actual `$3C` glyphs, not padding ASCII
less-than signs. The existing [text/high-score guide](text-highscores.md)
retains the score thresholds and their signed comparison behavior.

For scene `$9D`, the ordinary remaining-time path copies `FightTimeBcd`
to `$84C` at `$601A`. Shield and bomb survival paths store packed BCD `$50`
at `$B816` and `$C6D0`. Their scripts append two literal zero glyphs, which
gives the displayed 5000-point wording on those paths. The formatter preserves
the two-cell substitution and trailing `00` as distinct source elements.

## Which message IDs have selection evidence?

This section records reviewed static selectors, not observed play sessions.
The catalog attaches their instruction/table addresses to every applicable
scene pointer entry. It deliberately does not infer callers merely from
the presence of a nonzero pointer or meaningful prose.

| Scene IDs, decimal | Evidence in the decoded code |
| --- | --- |
| 0–9 | High nibble of `RoundOutcomeCodes`, `$5CD0`; selected at `$5E18..$5E38` for ranked human outcomes and published at `$5EEC` |
| 10–15, 23–31 | The 32-byte `DemoRoundMessageChoices` at `$5CEC`; selected by random byte AND 31 when the ranked-human mask is zero |
| 16 | Immediate write at `$602A`, remaining-time award |
| 17 | `$61AA`, match over |
| 18, 19, 20 | `$A234`, `$A1A2`, `$A1C8`, high-score qualification/comment paths |
| 21 | `$B828` and `$C6E2`, shield/bomb survival award |
| 22 | `$B7CA`, shield instructions |
| 32 | `$C68A`, bomb instructions |
| 35, 36, 37 | `$5FF0`, `$5F74`, `$5FBA`, inactivity-result paths |
| 33, 34, 38, 39 | Accepted by the text interpreter, but no selector found in the reviewed paths |
| 40, 41 | Physical pointer slots; rejected by the scene interpreter's ID gate |

Thus the reviewed selected set is **0–32 and 35–37**. IDs 33 and 34 are
separate one-byte empty streams. IDs 38–41 repeat ID 31's pointer in each
language. The no-human table is a weighted list with repeated entries, not
a sequential cycle through all scripts. The full list is preserved in this
manifest and in [round-result-tables.json](round-result-tables.json).

Auxiliary Help normally selects `HumanPlayerCount + HumanControlledFighters[1]`,
giving 0 for no humans, 1 for slot 0 only, 2 for slot 1 only, and 3 for both.
The keyboard scan assigns IDs 4–23 to its twenty signature entries in exact
order: signature address `$6A68 + 4 × (ID − 4)`. The catalog includes that
address/index relation without duplicating or rewriting the R6 key-event
mapping. See [keyboard-commands.md](keyboard-commands.md) for the actual
translated events, gates and reset weights. In particular, ID 5 and ID 6
are distinct signature selections but share the same warning string.

Stored hint wording does not independently verify an advertised keyboard
action. For example, the scene's T-key sentence and the auxiliary wording
about typing a sequence remain text evidence; actual command behavior must
be established from the command service.

### The exceptional auxiliary ID 24

At `$1172..$118E`, a condition on packed-BCD fight time `$26` and the
startup disk-check status word `$61A` can assign ID 24 and a hold of 200.
`LEA $FE4A.W,A0` sign-extends the absolute-short address; adding displacement
2000 reaches `$61A` after 32-bit address arithmetic. This does not come from
the twenty keyboard signatures, whose IDs end at 23.

Before language-table selection, `DrawAuxiliaryMessage` checks whether the
masked ID is 24 and the **signed** hold is at most 50. That path writes
successive full `D0.L` values starting at `AuxiliaryMessageColors`, while
decrementing a longword in executable code at `$1366`. The upper word of
`D0` has not been initialized by the preceding word-sized ID operations.
The ordinary draw has callers at `$1EFE`, `$1F08`, `$6044` and `$6560`;
the signed hold-greater-than-20 gate in the first frame path is not shared
by every caller. Even on that path, the caller and interpreter read the
hold separately with interrupts enabled; a VBlank service can change it
between those reads. A fixed 21–50 range is not the general trigger contract.

The separate [exception-transfer guide](exception-transfers.md) records the
exact write footprint and control-flow evidence. No particular eventual
crash, reset or display is claimed from executing this branch. English ID
24's normal pointer is `$2455`; the German table has no declared ID-24
pointer. Those table facts remain relevant independently of the exceptional
write loop.

## Aliases, adjacent bytes and shared tails

The extraction checks every pointed stream interval through its first end
token. **No distinct pointer targets an interior suffix of another extracted
stream.** The sharing here consists of exact aliases:

| Sharing | Physical evidence |
| --- | --- |
| Scene ID 31 and IDs 38–41 | Same pointer `$880B` in English; same pointer `$1B79F` in German |
| Auxiliary IDs 5 and 6 | Both point to `$2172`, in both language tables |
| German auxiliary IDs 4–23 | Use the corresponding English pointer values |
| Scene copyright text, ID 13 | Identical 41-byte payloads at `$84DF` and `$1B515`, stored separately |
| Empty scene IDs 33/34 | Four separate `$9B` bytes at `$886B`, `$886C`, `$1B7E2`, `$1B7E3`; equality of content does not make them aliases |

The English ID-24 stream ends at `$246B`. Bytes `$246C..$2483` form a second
terminated string, `MUST BE TYPED 4 TIMES `, with a trailing space before
its `$9B`. No pointer table entry or full 32-bit address literal targets its
start. The interpreter would already have returned at the previous end
token, so this is not a visible continuation of ID 24. The byte at `$2483`
is separate zero padding. An unknown computed reference is not ruled out
by the literal-address search alone.

The full-image longword-pattern check also found three incidental matches:
`$6017` crosses an instruction operand/opcode boundary, `$28CA2` lies in
title bitmap data, and `$4B6FA` lies in fighter packet pixels. They are
recorded as raw pattern matches, not promoted to message references.

## Reproducing the extraction and readable source formatting

Run the extractor on the exact independently supplied unpacked image:

```sh
python3 tools/analyze-text-scripts.py --image /path/to/unpacked-image.bin
python3 tools/analyze-text-scripts.py --image /path/to/unpacked-image.bin --check
```

It checks the image hash, 83 opcode evidence locations, all bounded stream
endings and token-to-byte round trips. It emits the JSON without changing
the annotation file or hand-written guide. The full `program` field makes
every blank glyph and skipped cell explicit; `readable` uses ordinary spaces
for those two common spacing cases while preserving commands and ignored
bytes. Original spelling and punctuation are retained in both.

After IRA has applied `text-scripts.cnf`, format its finished listing with:

```sh
python3 tools/format-text-scripts.py source/ikplus.asm --original /path/to/unpacked-image.bin
```

The formatter belongs after `finish-source.py` and before the final assembly
verification. It validates 130 exact data regions totaling 5,426 bytes,
including pointers, scripts, name/belt records, font rows and small parallel
tables. Pointer rows become symbolic `DC.L` entries. Script rows quote only
unchanged digit/letter bytes; encoded punctuation, spacing and commands stay
numeric with decoded comments. The pass preserves labels and surrounding
banners, rejects unexpected source content, checks bytes before and after,
and is idempotent. With `--original`, it also regenerates and compares the
complete manifest before modifying the supplied source path.

The local checks used a temporary independently generated IRA listing and
isolated assembly of the rewritten data. They establish byte preservation
for this formatting pass; the project-wide rebuilt-image gate remains the
integration check.

## Complete pointer and text catalog

The tables below are generated from the JSON extraction. IDs are shown in
decimal and hexadecimal. `<LINE>` and `<ROW+n>` preserve the different
grammars; `<NAME1..3>` are ranked substitutions, `<BELT0..1>` are fighter
slots, and `<BCD84C>` is the dynamic two-cell number. Normal spaces in this
compact view do not distinguish `$40` glyphs from `$20` cell skips; the
JSON's `program`, `tokens` and `bytes` fields do.

### English scene messages

| ID decimal (hex) | Pointer | Bytes through end token | Compact transcription / relationship |
| --- | --- | ---: | --- |
| 0 (`$00`) | `$0834C` | 24 | `<NAME1>WINS<LINE><NAME2>STAYS IN<LINE><NAME3>IS OUT<END>` |
| 1 (`$01`) | `$08364` | 26 | `<NAME1>WINS<LINE><NAME2>STAYS IN<LINE>COME ON <NAME3><END>` |
| 2 (`$02`) | `$0837E` | 28 | `<NAME1>IS FIRST<LINE><NAME2>STAYS IN<LINE><NAME3>IS OUT<END>` |
| 3 (`$03`) | `$0839A` | 29 | `<NAME1>WINS<LINE><NAME2>AND <NAME3><LINE>COULD DO BETTER<END>` |
| 4 (`$04`) | `$083B7` | 25 | `<NAME1>WINS<LINE><NAME2>IS SECOND<LINE><NAME3>IS OUT<END>` |
| 5 (`$05`) | `$083D0` | 30 | `<NAME1>WINS<LINE><NAME2>STAYS IN<LINE><NAME3>MUST IMPROVE<END>` |
| 6 (`$06`) | `$083EE` | 35 | `<NAME1>WINS<LINE><NAME2>AND <NAME3>ARE<LINE>EQUAL SECOND PLACE<END>` |
| 7 (`$07`) | `$08411` | 25 | `<NAME1>AND <NAME2><LINE>ARE BEST.<LINE><NAME3>IS OUT<END>` |
| 8 (`$08`) | `$0842A` | 38 | `<NAME1>AND <NAME2><LINE>ARE EQUAL FIRST.<LINE><NAME3>MUST IMPROVE<END>` |
| 9 (`$09`) | `$08450` | 43 | `YOU ARE ALL OF<LINE>EQUAL ABILITY,<LINE>  SO PLAY ON<END>` |
| 10 (`$0A`) | `$0847B` | 30 | `<NAME1>IS BEST<LINE><NAME2>IS SECOND<LINE><NAME3>IS WORST<END>` |
| 11 (`$0B`) | `$08499` | 47 | ` PRESS F3 FOR <LINE>MUSIC ON OR OFF<LINE>F4 FOR SOUND FX<END>` |
| 12 (`$0C`) | `$084C8` | 23 | `PLAYERS ARE<LINE>NEEDED....<END>` |
| 13 (`$0D`) | `$084DF` | 41 | `<BLANKS:6> IK+<LINE> COPYRIGHT 1987/8<LINE>  ARCHER MACLEAN<END>` |
| 14 (`$0E`) | `$08508` | 27 | `WHERES EVERYBODY<LINE>GONE.....<END>` |
| 15 (`$0F`) | `$08523` | 54 | ` USE FIRE BUTTONS<LINE>OR  F1 AND F2 KEYS<LINE> TO START A GAME<END>` |
| 16 (`$10`) | `$08559` | 40 | `<NAME1>IS AWARDED<LINE><BCD84C>00  POINTS<LINE>AS A TIME BONUS<END>` |
| 17 (`$11`) | `$08581` | 16 | `<DOUBLE>  MATCH OVER  <END>` |
| 18 (`$12`) | `$08591` | 42 | `<NAME3>HAS ACHIEVED<LINE><BLANKS:3>HALL OF FAME<LINE><BLANKS:3>ENTRY STATUS<END>` |
| 19 (`$13`) | `$085BB` | 49 | `<NAME3>DID WELL BUT<LINE>HAS NOT QUALIFIED<LINE>FOR HALL OF FAME<END>` |
| 20 (`$14`) | `$085EC` | 38 | `<BLANKS:1>PRACTICE IS<LINE><BLANKS:1>DEFINITELY<LINE><BLANKS:1>RECOMMENDED<END>` |
| 21 (`$15`) | `$08612` | 34 | `SURVIVAL BONUS OF<LINE>  <DOUBLE><BCD84C>00   POINTS<END>` |
| 22 (`$16`) | `$08634` | 52 | `DEFLECT BALLS FOR<LINE> 100 POINTS EACH<LINE>  OR AVOID THEM.<END>` |
| 23 (`$17`) | `$08668` | 54 | `HAVE YOU TRIED THE<LINE>   B KEY DURING<LINE>BALL BONUS SCREEN.<END>` |
| 24 (`$18`) | `$0869E` | 51 | `HAVE YOU TRIED THE<LINE>   P KEY DURING<LINE>    PAUSE MODE.<END>` |
| 25 (`$19`) | `$086D1` | 51 | ` F6 TO F10 CHANGE<LINE> THE GAMES SPEED.<LINE>  F8 IS NORMAL<END>` |
| 26 (`$1A`) | `$08704` | 46 | `PRESS SPACE BAR<LINE>WHILST FIGHTING<LINE>TO PAUSE GAME<END>` |
| 27 (`$1B`) | `$08732` | 53 | `DO YOU FEEL LIKE<LINE>A LOST NINJA....<LINE>TRY IK+ FOR ACTION<END>` |
| 28 (`$1C`) | `$08767` | 53 | `HAVE YOU TRIED THE<LINE>  S KEY TO ALTER<LINE>   SHADOW COLOR.<END>` |
| 29 (`$1D`) | `$0879C` | 55 | `HAVE YOU TRIED THE<LINE> ASTERISK KEY FOR<LINE>DIFFERENT RIPPLES<END>` |
| 30 (`$1E`) | `$087D3` | 56 | `FOR A LAUGH, PRESS<LINE>THE T KEY WHEN THE<LINE>MEN ARE INACTIVE!<END>` |
| 31 (`$1F`) | `$0880B` | 39 | `WELL,DONT JUST SIT<LINE>THERE  <DOUBLE>HAVE A GO !<END>` |
| 32 (`$20`) | `$08832` | 57 | `KICK BOMBS OFF FOR<LINE> 100 POINTS EACH  <LINE>BEFORE THEY BLOWUP<END>` |
| 33 (`$21`) | `$0886B` | 1 | `<END>` |
| 34 (`$22`) | `$0886C` | 1 | `<END>` |
| 35 (`$23`) | `$0886D` | 51 | `IT SEEMS THAT WE<LINE>HAVE A LIFELESS<LINE>CROWD IN TODAY...<END>` |
| 36 (`$24`) | `$088A0` | 47 | ` WHITE HAS BEEN<LINE> TERMINATED FOR<LINE> BEING LAZY...<END>` |
| 37 (`$25`) | `$088CF` | 46 | `  RED HAS BEEN<LINE> TERMINATED FOR<LINE> BEING LAZY...<END>` |
| 38 (`$26`) | `$0880B` | 39 | Exact pointer alias of ID 31; no reviewed selector |
| 39 (`$27`) | `$0880B` | 39 | Exact pointer alias of ID 31; no reviewed selector |
| 40 (`$28`) | `$0880B` | 39 | Exact pointer alias of ID 31; rejected by scene ID gate |
| 41 (`$29`) | `$0880B` | 39 | Exact pointer alias of ID 31; rejected by scene ID gate |

### German scene messages

| ID decimal (hex) | Pointer | Bytes through end token | Compact transcription / relationship |
| --- | --- | ---: | --- |
| 0 (`$00`) | `$1B340` | 32 | `<NAME1>GEWINNT<LINE><NAME2>BLEIBT DRIN<LINE><NAME3>IST RAUS<END>` |
| 1 (`$01`) | `$1B360` | 36 | `<NAME1>GEWINNT<LINE><NAME2>BLEIBT DRIN<LINE><NAME3>GIB DIR M<IGNORED:$5F=Ü>HE<END>` |
| 2 (`$02`) | `$1B384` | 35 | `<NAME1>IST ERSTER<LINE><NAME2>BLEIBT DRIN<LINE><NAME3>IST RAUS<END>` |
| 3 (`$03`) | `$1B3A7` | 31 | `<NAME1>GEWINNT<LINE><NAME2>UND <NAME3><LINE>KONNTEN BESSER<END>` |
| 4 (`$04`) | `$1B3C6` | 32 | `<NAME1>GEWINNT<LINE><NAME2>IST ZWEITER<LINE><NAME3>IST RAUS<END>` |
| 5 (`$05`) | `$1B3E6` | 37 | `<NAME1>GEWINNT<LINE><NAME2>BLEIBT DRIN<LINE>GIB DIR M<IGNORED:$5F=Ü>HE <NAME3><END>` |
| 6 (`$06`) | `$1B40B` | 33 | `<NAME1>GEWINNT<LINE><NAME2>UND <NAME3>SIND<LINE>BEIDE ZWEITE<END>` |
| 7 (`$07`) | `$1B42C` | 34 | `<NAME1>UND <NAME2><LINE>SIND GLEICH GUT.<LINE><NAME3>IST RAUS<END>` |
| 8 (`$08`) | `$1B44E` | 40 | `<NAME1>UND <NAME2><LINE>SIND BEIDE ERSTE.<LINE>GIB DIR M<IGNORED:$5F=Ü>HE,<NAME3><END>` |
| 9 (`$09`) | `$1B476` | 42 | `IHR SEID ALLE<LINE>GLEICH GUT,<LINE>WEITERSPIELEN !<END>` |
| 10 (`$0A`) | `$1B4A0` | 38 | `<NAME1>IST BESTER<LINE><NAME2>IST ZWEITER<LINE><NAME3>IST LETZTER<END>` |
| 11 (`$0B`) | `$1B4C6` | 50 | `DR<IGNORED:$5F=Ü>CKE F3 F<IGNORED:$5F=Ü>R <LINE>MUSIK AN ODER AUS,<LINE>F4 F<IGNORED:$5F=Ü>R EFFEKTE <END>` |
| 12 (`$0C`) | `$1B4F8` | 29 | `ES WERDEN<LINE>SPIELER GESUCHT..<IGNORED:$21><END>` |
| 13 (`$0D`) | `$1B515` | 41 | `<BLANKS:6> IK+<LINE> COPYRIGHT 1987/8<LINE>  ARCHER MACLEAN<END>` |
| 14 (`$0E`) | `$1B53E` | 26 | `WARUM SPIELT<LINE>NIEMAND.....<END>` |
| 15 (`$0F`) | `$1B558` | 39 | `UM ANZUFANGEN<LINE>DR<IGNORED:$5F=Ü>CKE TASTE F1<LINE>ODER F2 <END>` |
| 16 (`$10`) | `$1B57F` | 34 | `<NAME1>KRIEGT <BCD84C>00<LINE>PUNKTE ALS <LINE>ZEITBONUS<END>` |
| 17 (`$11`) | `$1B5A1` | 14 | `<DOUBLE>  SPIELENDE <END>` |
| 18 (`$12`) | `$1B5AF` | 26 | `<NAME3>KOMNT IN<LINE>DIE EHRENHALLE<LINE><END>` |
| 19 (`$13`) | `$1B5C9` | 40 | `<NAME3>WAR NICHT<LINE>GUT GENUG F<IGNORED:$5F=Ü>R DIE<LINE>EHRENHALLE<END>` |
| 20 (`$14`) | `$1B5F1` | 31 | `<BLANKS:1>SPIELER MUSS<LINE><BLANKS:1>UNBEDINGT <IGNORED:$5F=Ü>BEN<LINE><END>` |
| 21 (`$15`) | `$1B610` | 35 | `<IGNORED:$5F=Ü>BERLEBENSBONUS<LINE>VON <DOUBLE><BCD84C>00   PUNKTEN<END>` |
| 22 (`$16`) | `$1B633` | 34 | `100 PUNKTE  F<IGNORED:$5F=Ü>R<LINE>ABGEWEHRTEN BALL<LINE><END>` |
| 23 (`$17`) | `$1B655` | 47 | `DR<IGNORED:$5F=Ü>CKE MAL DIE<LINE>B TASTE IN DER<LINE>BALL BONUS RUNDE<END>` |
| 24 (`$18`) | `$1B684` | 36 | `DR<IGNORED:$5F=Ü>CKE MAL<LINE>DIE P TASTE IN<LINE>DER PAUSE<END>` |
| 25 (`$19`) | `$1B6A8` | 43 | ` F6 BIS F10 F<IGNORED:$5F=Ü>R<LINE>     TEMPO.<LINE> F8 IST NORMAL<END>` |
| 26 (`$1A`) | `$1B6D3` | 42 | `DR<IGNORED:$5F=Ü>CKE LEERTSATE<LINE>UM SPIEL ZU<LINE>UNTERBRECHEN<END>` |
| 27 (`$1B`) | `$1B6FD` | 42 | `BIST DU EIN<LINE>VERLORENER NINJA..<LINE>SPIELE IK+<END>` |
| 28 (`$1C`) | `$1B727` | 32 | `DR<IGNORED:$5F=Ü>CKE S TASTE<LINE>F<IGNORED:$5F=Ü>R DIE SCHATTEN<END>` |
| 29 (`$1D`) | `$1B747` | 41 | `DR<IGNORED:$5F=Ü>CKE STERN <LINE>TASTE F<IGNORED:$5F=Ü>R <LINE>SONNENUNTERGANG<END>` |
| 30 (`$1E`) | `$1B770` | 47 | `ZUM SPASS, DR<IGNORED:$5F=Ü>CKE<LINE>T TASTE WENN<LINE>SPIELER IN RUHE<END>` |
| 31 (`$1F`) | `$1B79F` | 34 | `SITZ NICHT NUR<LINE>DA.. <DOUBLE>VERSUCHS MAL<END>` |
| 32 (`$20`) | `$1B7C1` | 33 | `100 PUNKTE PRO<LINE>WEGGEKICKTE BOMBE<END>` |
| 33 (`$21`) | `$1B7E2` | 1 | `<END>` |
| 34 (`$22`) | `$1B7E3` | 1 | `<END>` |
| 35 (`$23`) | `$1B7E4` | 28 | `WOLLT IHR<LINE>NICHT SPIELEN...!<END>` |
| 36 (`$24`) | `$1B800` | 34 | `WEISS SCHEIDET<LINE>WEGEN FAULHEIT AUS<END>` |
| 37 (`$25`) | `$1B822` | 34 | `  ROT SCHEIDET<LINE>WEGEN FAULHEIT AUS<END>` |
| 38 (`$26`) | `$1B79F` | 34 | Exact pointer alias of ID 31; no reviewed selector |
| 39 (`$27`) | `$1B79F` | 34 | Exact pointer alias of ID 31; no reviewed selector |
| 40 (`$28`) | `$1B79F` | 34 | Exact pointer alias of ID 31; rejected by scene ID gate |
| 41 (`$29`) | `$1B79F` | 34 | Exact pointer alias of ID 31; rejected by scene ID gate |

### English auxiliary messages and zero reserve

| ID decimal (hex) | Pointer | Bytes through end token | Compact transcription / relationship |
| --- | --- | ---: | --- |
| 0 (`$00`) | `$020B2` | 50 | `<ROW+9>ALL PLAYERS IN DEMO MODE.NO BELT COLOURS<END>` |
| 1 (`$01`) | `$020E4` | 39 | `<ROW+9><ADVANCE:3>WHITE'S BELT IS CURRENTLY  <BELT0><END>` |
| 2 (`$02`) | `$0210B` | 37 | `<ROW+9><ADVANCE:4>RED'S BELT IS CURRENTLY  <BELT1><END>` |
| 3 (`$03`) | `$02130` | 36 | `<ROW+9>WHITE MAN = <BELT0>  RED MAN = <BELT1><END>` |
| 4 (`$04`) | `$02154` | 30 | `<ROW+2><ADVANCE:8>IK+ C. 1988 ARCHER MACLEAN<END>` |
| 5 (`$05`) | `$02172` | 77 | `<ROW+3><ADVANCE:7>          TUT TUT<ROW+1><ADVANCE:7> ANY MORE OF THAT AND THE<ROW+1><ADVANCE:7>GAME WILL BE TOTALLY RESET<END>` |
| 6 (`$06`) | `$02172` | 77 | Exact pointer alias of auxiliary ID 5 |
| 7 (`$07`) | `$021BF` | 41 | `WHY HAVE DAN AND MIKE BEEN LAZY RECENTLY<END>` |
| 8 (`$08`) | `$021E8` | 44 | `<ROW+7>NEVER MIND FOO, GOLFS ARNT SO BAD...<END>` |
| 9 (`$09`) | `$02214` | 32 | `<ADVANCE:5>WHY DIDNT I BUY PDS EARLIER...<END>` |
| 10 (`$0A`) | `$02234` | 35 | `<ADVANCE:4>GO ON SHAHID, BUY ANOTHER COPY...<END>` |
| 11 (`$0B`) | `$02257` | 37 | `<ADVANCE:2>FANCY ANOTHER TRIP TOO BLACKPOOL...<END>` |
| 12 (`$0C`) | `$0227C` | 41 | `STRANGE PLACE TO KEEP THE PHONE, STEWART<END>` |
| 13 (`$0D`) | `$022A5` | 25 | `<ADVANCE:9>CHEERS TO ALL AT INTOTO<END>` |
| 14 (`$0E`) | `$022BE` | 38 | `GARY, ME OLD MATE, WHEN YAH COMING UP<END>` |
| 15 (`$0F`) | `$022E4` | 39 | `GARY, YOU WONT TELL ANYONE, WILL YOU..<END>` |
| 16 (`$10`) | `$0230B` | 42 | `<ROW+7><ADVANCE:4>SIMON, TYPE 'FREZ' TO TAKE PHOTOS<END>` |
| 17 (`$11`) | `$02335` | 49 | `<ROW+9>SPECIAL HELLO TO SUE AND NEIL FROM ARCH<END>` |
| 18 (`$12`) | `$02366` | 47 | `<ADVANCE:14>WELL JACQUI,<ROW+1><ADVANCE:5>THATS ANOTHER ONE IN THE CAN...<END>` |
| 19 (`$13`) | `$02395` | 49 | `<ROW+9> THIS IS AN EXAMPLE OF THE SHADOW SLANT<END>` |
| 20 (`$14`) | `$023C6` | 39 | ` A.S. PRODUCTION VERSION 20TH DEC 1988<END>` |
| 21 (`$15`) | `$023ED` | 41 | `<ROW+3>      SWEATY HANDS SLIP OFF JOYSTICKS<END>` |
| 22 (`$16`) | `$02416` | 25 | `                 TITHEAD<END>` |
| 23 (`$17`) | `$0242F` | 38 | `   IK+ JUMPERS ARE AVAILABLE TO ORDER<END>` |
| 24 (`$18`) | `$02455` | 23 | `         BUM COPY.....<END>` |
| 25 (`$19`) | `$00000000` | — | Null: clears hold and ID |
| 26 (`$1A`) | `$00000000` | — | Null: clears hold and ID |
| 27 (`$1B`) | `$00000000` | — | Null: clears hold and ID |
| 28 (`$1C`) | `$00000000` | — | Null: clears hold and ID |
| 29 (`$1D`) | `$00000000` | — | Null: clears hold and ID |
| 30 (`$1E`) | `$00000000` | — | Null: clears hold and ID |
| 31 (`$1F`) | `$00000000` | — | Null: clears hold and ID |
| 32 (`$20`) | `$00000000` | — | Zero reserve beyond five-bit selector |
| 33 (`$21`) | `$00000000` | — | Zero reserve beyond five-bit selector |
| 34 (`$22`) | `$00000000` | — | Zero reserve beyond five-bit selector |
| 35 (`$23`) | `$00000000` | — | Zero reserve beyond five-bit selector |
| 36 (`$24`) | `$00000000` | — | Zero reserve beyond five-bit selector |
| 37 (`$25`) | `$00000000` | — | Zero reserve beyond five-bit selector |
| 38 (`$26`) | `$00000000` | — | Zero reserve beyond five-bit selector |
| 39 (`$27`) | `$00000000` | — | Zero reserve beyond five-bit selector |
| 40 (`$28`) | `$00000000` | — | Zero reserve beyond five-bit selector |

### German auxiliary messages

| ID decimal (hex) | Pointer | Bytes through end token | Compact transcription / relationship |
| --- | --- | ---: | --- |
| 0 (`$00`) | `$1B916` | 47 | `<ROW+9>  ALLE SPIELER IN DEMO.  KEINE FARBEN<END>` |
| 1 (`$01`) | `$1B945` | 31 | `<ROW+9><ADVANCE:7>GÜRTEL VON WEISS = <BELT0><END>` |
| 2 (`$02`) | `$1B964` | 29 | `<ROW+9><ADVANCE:8>GÜRTEL VON ROT = <BELT1><END>` |
| 3 (`$03`) | `$1B981` | 35 | `<ROW+9> WEISS = <BELT0>        ROT = <BELT1><END>` |
| 4 (`$04`) | `$02154` | 30 | Shared English auxiliary ID 4 |
| 5 (`$05`) | `$02172` | 77 | Shared English auxiliary ID 5 |
| 6 (`$06`) | `$02172` | 77 | Shared English auxiliary ID 5 (same warning as ID 5) |
| 7 (`$07`) | `$021BF` | 41 | Shared English auxiliary ID 7 |
| 8 (`$08`) | `$021E8` | 44 | Shared English auxiliary ID 8 |
| 9 (`$09`) | `$02214` | 32 | Shared English auxiliary ID 9 |
| 10 (`$0A`) | `$02234` | 35 | Shared English auxiliary ID 10 |
| 11 (`$0B`) | `$02257` | 37 | Shared English auxiliary ID 11 |
| 12 (`$0C`) | `$0227C` | 41 | Shared English auxiliary ID 12 |
| 13 (`$0D`) | `$022A5` | 25 | Shared English auxiliary ID 13 |
| 14 (`$0E`) | `$022BE` | 38 | Shared English auxiliary ID 14 |
| 15 (`$0F`) | `$022E4` | 39 | Shared English auxiliary ID 15 |
| 16 (`$10`) | `$0230B` | 42 | Shared English auxiliary ID 16 |
| 17 (`$11`) | `$02335` | 49 | Shared English auxiliary ID 17 |
| 18 (`$12`) | `$02366` | 47 | Shared English auxiliary ID 18 |
| 19 (`$13`) | `$02395` | 49 | Shared English auxiliary ID 19 |
| 20 (`$14`) | `$023C6` | 39 | Shared English auxiliary ID 20 |
| 21 (`$15`) | `$023ED` | 41 | Shared English auxiliary ID 21 |
| 22 (`$16`) | `$02416` | 25 | Shared English auxiliary ID 22 |
| 23 (`$17`) | `$0242F` | 38 | Shared English auxiliary ID 23 |

### Separate unreferenced auxiliary text

| Start | End exclusive | Bytes | Compact transcription |
| --- | --- | ---: | --- |
| `$0246C` | `$02483` | 23 | `MUST BE TYPED 4 TIMES <END>` |
