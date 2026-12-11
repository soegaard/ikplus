# Music command reachability — R22

## Result

The four music-command entries missing from the R21 gameplay captures have a
specific explanation in the loaded music data. **None of commands `$00`, `$18`,
`$24` or `$28` occurs at an event boundary anywhere in the 4,400-byte event
area, including its seven unlisted fragments.** Independently walking the four
loaded voice lists produces four closed cycles with no such command.

| Command word | Table slot | Handler | Entry address | Result for the loaded lists |
|---|---|---|---|---|
| `$0000` | `$D4EE` | `MusicCommandReturn` | `$D51A` | No command event |
| `$0018` | `$D506` | `MusicCommandClearPeriodSlide` | `$D5AA` | No command event |
| `$0024` | `$D512` | `MusicCommandClearCiaBit1` | `$D51E` | No command event |
| `$0028` | `$D516` | `MusicCommandSetCiaBit1` | `$D52A` | No command event |

This establishes a bounded result: the audited player transitions cannot select
these commands from the unchanged loaded lists and events. Running additional
music cycles or changing how often the music service runs will not introduce an
absent event. It does not prove that arbitrary outside memory writes or entry
into the player with fabricated register state could never reach the handlers.

The executable analysis is in
[`tools/analyze-music-reachability.py`](../tools/analyze-music-reachability.py).
Its complete machine-readable evidence is
[`music-reachability.json`](music-reachability.json), including every physical
event, every ordered pattern pointer, opcode anchors, cursor references and the
retained R21 entry counts. The analysis reads the data itself; it does not import
the R6, R9 or R16 music catalogs as an authority.

## What the player hears, and what the data represents

The music service maintains four voice records at `$D5D4`, `$D612`, `$D650` and
`$D68E`. Each is 62 bytes. Notes and rests retain a duration between eligible
voice services; setup commands are consumed while looking for the next timed
event. These records explain how the established music can repeat without
visiting every handler supported by the music player.

The event decoder reads a big-endian word at `$D44C`. A value greater than
decimal 100 is a note period followed by a duration word. Smaller values enter
the command dispatcher. Defined command words are byte offsets into the eleven
longword pointers at `$D4EE..$D519`: `$00`, `$04`, through `$28`. Commands have
different widths, so an aligned word occurring somewhere in the event area is
not necessarily a command.

The original dispatcher does not enforce either alignment to four bytes or the
eleven-slot table bound. The analyzer requires each encountered small word to be
a defined command; it does not change that original behavior.

| Record | Bytes | Meaning of the remaining bytes | Physical records |
|---|---:|---|---:|
| Note | 4 | Duration word after the period | 751 |
| `$04` | 6 | Instrument descriptor pointer | 73 |
| `$08` | 2 | Advance to the next pattern pointer | 81 |
| `$0C` | 6 | Volume-envelope pointer | 71 |
| `$10` | 10 | Period-slide parameters | 2 |
| `$14` | 14 | Modulation parameters | 5 |
| `$1C` | 2 | Clear modulation | 2 |
| `$20` | 4 | Rest duration word | 69 |
| `$00`, `$18`, `$24`, `$28` | 2 each | No additional payload | 0 each |

Instrument descriptors and envelope streams are payload data selected by
commands. The instrument handler at `$D536` can choose a mode-specific setup
path, but both paths continue at the event decoder (`$D54A` and `$D560`). Neither
path selects another music-command slot or rewrites the three sequence cursor
fields. The relevant instructions are pinned in the report.

## A zero pointer is not command zero

There are three distinct uses of zero that must remain separate:

1. A **zero longword in a pattern list** is tested at `$D56A`; the branch at
   `$D570` selects the restart code. It never reaches the event-word decoder.
2. A **zero payload word** belongs to a pointer or parameter of a larger event.
   The decoder has already consumed its command and advances over the payload.
3. An actual **`$0000` event word** would dispatch to `$D51A`, which executes
   `NOP; RTS`. It does not commit the temporary event pointer in `A1` to the
   saved event cursor. An untimed sequence ending there therefore cannot be
   modeled as an ordinary timed cursor commit. No such event exists here.

The initial voice records all point their event cursor at `$D6D4`, containing
the advance-pattern command `$0008`, and their next-list cursor at `$D6CC`,
containing a zero longword. This deliberately uses the restart path to choose
each voice's first actual pattern.

The longword immediately after each list terminator is one. The restart code
does briefly advance its temporary `A1`, but `$D5BC..$D5C2` replaces that address
from the voice's restart field before `$D5CA` dereferences it. The trailer is
not a pointer to address one and is not an event command.

A raw aligned-word search illustrates why the event boundaries matter:

| Word | Occurrences in `$E756..$F885` | Occurrences at event boundaries |
|---|---:|---:|
| `$0000` | 145 | 0 |
| `$0018` | 75 | 0 |
| `$0024` | 16 | 0 |
| `$0028` | 0 | 0 |

The JSON identifies each occurrence and its containing event, distinguishing
duration words, pointer halves and other parameter words.

## Four closed voice sequences

The analyzer begins with each voice's loaded cursor fields, executes the
bootstrap transition, follows each event's actual width, and uses the loaded
pattern pointer on every `$08`. At a list terminator it follows the audited
restart transition. It stops on a repeated pair of event address and
next-pattern cursor, with a separate limit of 100,000 states as a guard against
an unexpected graph.

All four sequences close after exactly one bootstrap transition. Their lists
contain 79 distinct pattern entry addresses in total. Repeated list entries and
shared suffixes explain why event visits, distinct addresses and pointer slots
are different counts.

| Voice | Restart list | Pointer slots | Zero terminator | Event visits per cycle | Distinct event addresses | Encoded duration units |
|---|---|---:|---|---:|---:|---:|
| 0 | `$DA92` | 245 | `$DE66` | 1,465 | 95 | 22,848 |
| 1 | `$D6D6` | 237 | `$DA8A` | 3,150 | 235 | 22,848 |
| 2 | `$DE6E` | 163 | `$E0FA` | 1,771 | 646 | 22,848 |
| 3 | `$E102` | 403 | `$E74E` | 3,995 | 247 | 22,848 |

The duration totals are sums of encoded note/rest durations, not seconds or a
measurement of playback length. Every encountered timed event has a positive
duration. Music enable at `$13BE` and the additional service calls in FAST mode
at `$6762`, `$6766` and `$676A` affect whether or how often the sequence is
serviced. They do not install alternate pattern pointers.

The named cursor operand inventory covers every decoded reference to these
fields:

| Field | Offset | Reads | Writes or increments |
|---|---:|---|---|
| `MusicVoiceEventCursor` | 22 | `$D448` | `$D466` after a note; `$D4A2` after a rest |
| `MusicVoiceNextPatternCursor` | 26 | `$D566`, `$D5C2` | `$D574`, `$D5BC`, `$D5C6` |
| `MusicVoicePatternListRestart` | 30 | `$D5BC` | None among named decoded references |

The instructions at these addresses are checked against fixed opcode bytes.
The source inventory also fails if a named cursor reference is added, removed
or moved. This is an inventory of decoded operands; it is not a whole-program
proof that an arbitrary indirect write elsewhere cannot alias these fields.

## Physical data outside the loaded sequences

The physical event region is `$E756..$F885`, 4,400 bytes. It partitions into
1,054 records. The union of the four closed voice sequences covers 1,030
records and 4,302 bytes. The remaining 24 records occupy 98 bytes in seven
fragments, each ending in `$08`.

| Fragment | Bytes | Physical contents |
|---|---:|---|
| `$E756` | 14 | Instrument `$F8CC`, envelope `$FA32`, advance |
| `$F0EA` | 18 | Periods 404, 480, 480 with durations 12, 24, 36; rest 24; advance |
| `$F832` | 18 | Instrument `$F92E`, envelope `$FA06`, period 264 for 24 units; advance |
| `$F844` | 18 | Same setup and period for 12 units; advance |
| `$F856` | 18 | Same setup and period for 6 units; advance |
| `$F874` | 6 | Rest 12; advance |
| `$F880` | 6 | Rest `$5700` (22,272 units); advance |

These are physically present fragments, with no entry through the loaded
four-list graph. Parsing them does not demonstrate that the game plays them.
They also contain none of the four missing commands, so including this adjacent
material does not provide an alternate route to those handlers.

## R21 execution evidence

The analyzer independently reads the 17 retained R21 `coverage.json` files. It
checks their completeness marker, absence of a fixture marker, unique-PC count,
dispatch totals and partition, and the first/last opcode and variation flag for
each observed command entry. It records each coverage file's SHA-256. Full trace
validation remains the responsibility of the R21 coverage analysis.

Across those finite captures, the entry counts are:

| Entry | PC | Count |
|---|---|---:|
| Computed command dispatcher | `$D4EC` | 7,288 |
| Return | `$D51A` | 0 |
| Select instrument | `$D536` | 2,164 |
| Advance pattern | `$D566` | 2,380 |
| Set envelope | `$D580` | 2,036 |
| Set period slide | `$D588` | 6 |
| Set modulation | `$D594` | 10 |
| Clear period slide | `$D5AA` | 0 |
| Clear modulation | `$D5B2` | 5 |
| Rest | `$D49A` | 687 |
| Clear CIA bit 1 | `$D51E` | 0 |
| Set CIA bit 1 | `$D52A` | 0 |

The handler counts sum to the dispatcher count, but that aggregate equality
does not establish individual source-to-target edges. The zero counts are
finite corroboration of the data analysis, not its proof. This R22 analysis
adds no native instruction coverage.

## Scope and reproduction

The result assumes that the player enters through the audited four-voice
service with the loaded cursors, or resumes a state already reached through
those transitions. List pointers, event words, restart pointers and the event
and next-list cursor fields must not be rewritten by an outside or unmodeled
operation. The graph models sequence control flow between timed events; it does
not emulate CPU timing, hardware sound, every interrupt interleaving or
arbitrary entry register values.

These assumptions make the remaining work concrete. A contrary execution
would need an alternate event source, an outside rewrite, or a different entry
path. Additional ordinary music cycles are not a route to these four commands
under the audited setup. Deliberately installing synthetic events could test
the handler instructions, but would not show authentic game reachability.

Run from the project root:

```sh
python3 tools/analyze-music-reachability.py
python3 tools/analyze-music-reachability.py --check
```

The default path decodes the actual `DC`/`DS` operands in `source/ikplus.asm`,
using its address markers and resolved labels. It verifies four pinned data
span hashes and the listed opcode-byte anchors. It does not pretend to be a
full assembler. Comment edits do not affect the result: neither the source
file's complete hash nor source line numbers appear in the report.

For an independent comparison with a reconstructed or reference image:

```sh
python3 tools/analyze-music-reachability.py --image build/reconstructed.bin --check
```

The optional image must contain 362,496 bytes beginning at address `$0600`, with
SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.
The analyzer then compares every selected source data byte and opcode anchor
with that image. The report is identical with or without this additional check.
`--check` verifies the checked-in JSON exactly and does not write files. The
project's complete reassembly and byte comparison remain a separate validation.
