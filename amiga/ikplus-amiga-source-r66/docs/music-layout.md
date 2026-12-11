# Music records and adjacent unlisted streams (R16)

R17's [named music fields](music-fields.md) connects the voice layout below
to 76 instruction operands. Its 25 equates are byte offsets and record stride;
the physical records and initial-list distinctions here remain unchanged.

R16 makes **5,118 bytes of music data directly readable in the assembly**.
Voice state uses its actual field widths, notes and commands have explicit
record boundaries, descriptors separate pointers from word counts, and volume
streams display their words and hold markers. The four existing pattern-order
lists and all original bytes remain unchanged.

The physical event area contains **seven complete fragments outside the 79
initial-list pattern views**. The adjacent descriptor and envelope areas
contain **three unlisted descriptor-shaped records** and **eight unlisted
envelope-shaped streams**. Their 18 new names, plus one descriptor-region end
label, describe data structure. They do not establish additional played music.

The reproducible evidence is in [music-layout.json](music-layout.json),
[analyze-music-layout.py](../tools/analyze-music-layout.py) and
[music-layout.cnf](../disassembly/annotations/music-layout.cnf). The retained
[R6 catalog](music-data.md) establishes the interpreter's data grammar and
initial references; [R9's runtime contracts](music-runtime-contracts.md)
explain how the player consumes those records.

## What the player hears

The established music sequences choose periods, encoded durations, sample
descriptors and volume envelopes. Each voice retains state between services.
Music on hardware channel 3 shares ownership with gameplay sound effects;
the existing runtime guide explains the dummy register writes while an effect
owns that channel.

This pass does not add a fragment to a pattern list, identify an instrument
by ear, or measure playback. Here **unlisted** means outside the four loaded
pattern-order lists and their referenced pattern views. It does not mean
unreachable under every possible modification of runtime state.

## Four formatted spans

All addresses are runtime addresses with origin `$600`. Ends are exclusive.

| Extent | Bytes | Representation |
| --- | ---: | --- |
| `$D5D4..$D6D6` | 258 | Four 62-byte voice records and the ten-byte shared bootstrap |
| `$E756..$F886` | 4,400 | 1,054 physical note/command records |
| `$F886..$F964` | 222 | Eighteen consecutive descriptor records |
| `$FA06..$FAF4` | 238 | Twenty-six volume streams ending in a hold word |
| **Total** | **5,118** | Data only; no newly decoded CPU instruction |

The 4,224 bytes of pattern-order pointers at `$D6D6..$E756` retain the earlier
symbolic pointer formatting. Sample bytes and the 114 bytes between the
descriptor-region end and `MusicZeroSample` at `$F9D6` retain their existing
representation. No sample allocation boundary is inferred from a requested
playback length.

### Voice state

The four records start at `$D5D4`, `$D612`, `$D650` and `$D68E`. Each has
24 fields, giving **96 formatted fields**. Word fields use `DC.W`; longword
fields use `DC.L`, including zero-valued fields whose previous `DS.*` layout
obscured their widths. Each loaded record has three nonzero longword pointers
at offsets +22, +26 and +30: twelve pointers across the four records.

The field names follow the existing opcode-derived layout. Offsets +58 and
+60 keep their unresolved status. The player writes those words, and note/rest
handling copies the following word at +62 into +60, but no instruction in the
decoded music player reads either destination. Readable storage does not
establish an audible effect for them. See the complete field table in
[music-data.md](music-data.md).

### Event grammar and physical coverage

The interpreter distinguishes a note period greater than `$0064` from command
words. Notes consist of a period and a duration word. Commands `$04` and `$0C`
are followed by longword pointers; the other commands carry their established
word parameters or have no operand. The formatter shows these widths directly.

| Record kind | Bytes | Stored operands |
| --- | ---: | --- |
| Note | 4 | Period, duration |
| `$00` return | 2 | None |
| `$04` descriptor selection | 6 | Command, descriptor pointer |
| `$08` advance pattern | 2 | None |
| `$0C` envelope selection | 6 | Command, envelope pointer |
| `$10` slide setup | 10 | Command, four parameter words |
| `$14` modulation setup | 14 | Command, six parameter words |
| `$18` clear slide | 2 | None |
| `$1C` clear modulation | 2 | None |
| `$20` rest | 4 | Command, duration |
| `$24` / `$28` CIA-bit control | 2 each | None |

The independently parsed 4,400-byte span contains **1,054 records**. The
existing 79 pattern views cover **1,030 distinct records in 4,302 bytes**.
The remaining **24 records occupy 98 bytes**, partitioned into the seven
fragments below. Shared tails in the established pattern views retain their
existing entry labels; physical records are counted once.

| Fragment start | Bytes | Encoded contents |
| --- | ---: | --- |
| `$E756` | 14 | Select descriptor `$F8CC`, select envelope `$FA32`, advance pattern |
| `$F0EA` | 18 | Periods 404, 480, 480 with durations 12, 24, 36; rest 24; advance pattern |
| `$F832` | 18 | Select descriptor `$F92E` and envelope `$FA06`; period 264, duration 24; advance pattern |
| `$F844` | 18 | Same setup and period, duration 12; advance pattern |
| `$F856` | 18 | Same setup and period, duration 6; advance pattern |
| `$F874` | 6 | Rest 12; advance pattern |
| `$F880` | 6 | Rest `$5700` (22,272 encoded units); advance pattern |

Each name has the form `MusicUnlistedPatternE756`, using its stable address.
All seven fragments end with the interpreter's `$0008` advance-pattern command.
The large duration at `$F880` is retained exactly. An encoded value is not a
measured duration in seconds; no playback path for this fragment is established.

### Descriptor records

Thirteen mode-one records of 14 bytes and five mode-zero records of eight
bytes exactly fill `$F886..$F964`. Fifteen addresses occur in descriptor
commands in the initial-list pattern views. The other three already appeared
as adjacent descriptor-shaped data in the R6 catalog; R16 gives them explicit
labels and field formatting.

| Unlisted address | Mode | Encoded fields |
| --- | ---: | --- |
| `$F894` | 1 | Attack pointer `$141A5`, 942 words; zero-sample loop pointer `$F9D6`, 16 words |
| `$F93C` | 0 | Zero-sample pointer `$F9D6`, 12 words |
| `$F95C` | 0 | Sample pointer `$16D08`, 720 words; exactly duplicates the referenced record at `$F94C` |

The original odd sample pointer at `$141A5` is preserved. The table records
the stored values; it does not silently align or otherwise repair them.
`MusicDescriptorRegionEnd` marks `$F964`. Following repeating data is not
reclassified as a descriptor or assigned a new waveform meaning.

### Volume streams

The 238-byte envelope span partitions into 26 word streams. Eighteen have
references from the established pattern views. Eight further streams have
the same terminating `$00FF` hold marker, which retains the preceding value
under the decoded interpreter's rules.

| Unlisted start | Bytes | Stored stream |
| --- | ---: | --- |
| `$FA0A` | 4 | 20, hold |
| `$FA0E` | 4 | 6, hold |
| `$FA12` | 4 | 2, hold |
| `$FA2A` | 4 | 50, hold |
| `$FA8E` | 70 | 35 words including the hold marker; final held value 0 |
| `$FADC` | 4 | 30, hold |
| `$FAE0` | 4 | 38, hold |
| `$FAEC` | 4 | 64, hold |

The eight streams occupy 98 bytes. The long `$FA8E` stream remains one stream,
even when split across several `DC.W` rows for readability. These labels name
stored structure, without identifying an instrument or claiming active use.

## Reproduction and preservation checks

After building the source with [verify.py](../tools/verify.py), run:

```sh
python3 tools/analyze-music-layout.py \
  --image build/reconstructed.bin --source source/ikplus.asm --check
python3 tools/format-music-data.py source/ikplus.asm \
  --original build/reconstructed.bin --check
```

The analyzer pins the entire reference image, the retained R6 catalog and
78 instruction anchors. It reparses every event, compares the original 79
pattern views and their record boundaries, and reconstructs the voice fields,
descriptors, envelopes and 19 new data labels. Omitting its `--check` updates
only [music-layout.json](music-layout.json).

The formatter checks the original values, configured label addresses and
span boundaries before writing. It accepts only supported data directives
and numeric or maintained-symbol expressions. It preserves labels and
meaningful comments at their byte positions, replacing mechanical IRA data
comments with field and record descriptions. A marker inside a scalar field,
an unexpected expression, a changed value or a misplaced boundary is rejected.
Its `--check` is read-only; ordinary repeated formatting is idempotent.

Full reassembly and byte comparison remain the final preservation check.
They establish the emitted bytes and symbol addresses. They do not establish
unseen playback paths or replace a live Amiga or emulator test.
