# Music state and sequence data (R6)

R17's [named music fields](music-fields.md) connects this layout to 76
instruction operands using 24 field-offset constants and the 62-byte stride.
The constants keep cross-field longwords and the following-record read explicit.

R16's [music-layout.md](music-layout.md) extends the physical layout survey
and formats 5,118 bytes of voice, event, descriptor and envelope data. Its
seven unlisted event fragments and eight additional envelope-shaped streams
remain separate from the initial-list views documented here; the three
adjacent descriptor-shaped records already noted below gain explicit labels.

The four music state records are **exactly 62 bytes apart**. The note/rest paths really do read the following word at offset +62 and copy it to the final word at +60. For the first three voices the source is the next voice's bypass word; for the fourth it is a shared zero sentinel. **No instruction in the decoded player reads the receiving +60 word.** Command `$14` also writes +58 and +60, but neither field has a read consumer in this player. The data supports an observed cross-record copy with unresolved purpose; it does not establish an audible interaction between voices.

This pass also maps the records' initial pointers, all four pattern-order lists, the 79 referenced pattern entry points, 15 referenced instrument-descriptor addresses, 18 volume-envelope addresses and 11 sample addresses. It preserves shared tails and unreferenced gaps. No sound or instrument identity has been guessed, and the work does not include an emulator or listening test.

The exact bytes, field accesses, ordered pointer lists and parsed event records are in [music-data.json](music-data.json). Source labels, comments and native IRA pointer declarations are maintained in [music-data.cnf](../disassembly/annotations/music-data.cnf). The instruction evidence is in [ikplus.asm](../source/ikplus.asm); the earlier interpreter overview remains in [audio-interrupts.md](audio-interrupts.md), and command-dispatch bounds are documented in [dispatch-tables.md](dispatch-tables.md). R9's [music-runtime-contracts.md](music-runtime-contracts.md) adds the exact transition order, arithmetic, register effects and bounded models using this catalog.

All addresses below are runtime addresses. Subtract `$600` for file offsets. Range ends are exclusive.

## What the player sees

These records supply the music's periods, durations, sample selections, volume envelopes and pitch changes. A gameplay effect can borrow hardware audio channel 3 while its music sequence continues and its sample-address, length, period and volume writes go to dummy storage. Its absolute DMA-control writes still occur, as detailed below. Enabling music sets the enable byte and volume scale; that routine does not reconstruct the saved voice records.

The labels describe these observed mechanisms. They do not assign musical note names, instrument names, authorship or a measured playback duration.

## How the data is represented

| Area | Runtime extent | Representation |
| --- | --- | --- |
| Shared period-change flag | `$0D5D2..$0D5D4` | One word outside the voice records |
| Four voice records | `$0D5D4..$0D6CC` | Four contiguous 62-byte records; 248 bytes total |
| Shared bootstrap | `$0D6CC..$0D6D6` | Zero longword, longword 1, command word `$0008` |
| Four pattern-order lists | `$0D6D6..$0E756` | 1,048 nonzero pointers, four zero terminators and four longword-1 trailers; 4,224 bytes |
| Pattern area examined | `$0E756..$0F886` | 4,302 bytes of referenced event records plus 98 bytes outside those views |
| Referenced descriptors | Fifteen addresses from `$0F886` through `$0F954` | Mode-zero records are 8 bytes; referenced nonzero-mode records are 14 bytes |
| Zero sample | `$0F9D6` | Ten referenced descriptors request the first 16 words |
| Referenced envelope streams | Eighteen addresses in `$0FA06..$0FAF4` | Word values ending at a `$00FF` hold marker |
| Dummy audio-3 storage | `$0FAF4..$0FB74` | 128 initial zero bytes; this player writes the first ten |
| Other sample addresses | `$0FB74` through `$172A8` | Descriptor-selected byte addresses with separate hardware word counts |

The extents of a descriptor's requested playback range are not sufficient evidence for the allocation boundary of a distinct sample asset.

## Service ordering and duration units

The R9 opcode audit confirms that `ServiceMusicTick` (`$133C..$1366`) handles `MusicSkipTickCounter` before testing `MusicPlaybackEnabled`. A nonzero `TimingAdjustment` increments the counter byte and permits the playback test only when the incremented byte is **signed less than 6**; otherwise it clears the counter and returns. The usual 0..5 cycle therefore skips every sixth call, including while playback is disabled. High-bit byte states also satisfy the signed comparison. A zero adjustment leaves the counter alone. These are service-call rules, not measured wall-clock timing.

Within each non-bypassed voice, a zero remaining duration decodes events; duration one takes the finish path before the phase-3 test. Only a duration greater than one can select the phase-3 loop transition. Notes and rests store their encoded duration minus one. The referenced timed records have durations 6..288, so the catalog never exercises the hypothetical encoded durations 0, 1 or 2 where wraparound or the finish-before-loop priority becomes conspicuous. The [runtime guide](music-runtime-contracts.md) explains those boundaries and the distinct onset, continuation and finish operations at `$D312..$D4E2`.

## The actual 62-byte state layout

`StepAllMusicChannels` loads four explicit A0 bases at `$D284`, `$D29E`, `$D2B8` and `$D2D2`. Their addresses are `$D5D4`, `$D612`, `$D650` and `$D68E`; each difference is `$3E` = 62.

The following layout is derived from the actual A0-relative accesses in `$D308..$D5D2`. “Read” and “written” describe this decoded player, not a proof that no outside code could ever alias the same RAM.

| Offset | Size | Field and observed role | Player access |
| --- | --- | --- | --- |
| +0 (`$00`) | 2 bytes | A nonzero word returns before this voice is serviced. | read only |
| +2 (`$02`) | 2 bytes | Note/rest duration countdown; timed events store duration minus one. | read / write |
| +4 (`$04`) | 2 bytes | Descriptor mode; 0 uses direct sample setup. Nonzero notes enter phase 3 for attack; the loop transition to phase 1 requires remaining duration greater than one. | read / write |
| +6 (`$06`) | 2 bytes | Current audio period, including accumulated pitch changes. | read / write |
| +8 (`$08`) | 2 bytes | 0 disables the slide; 1 adds the step; other nonzero modes subtract it. | read / write |
| +10 (`$0A`) | 2 bytes | Word step used by the period-slide path. | read / write |
| +12 (`$0C`) | 2 bytes | Word limit used for unsigned clamping. | read / write |
| +14 (`$0E`) | 2 bytes | Countdown before slide changes begin. | read / write |
| +16 (`$10`) | 2 bytes | 0 disables modulation; phases 1/2 subtract and 3/4 add before wrapping to 1. | read / write |
| +18 (`$12`) | 4 bytes | Mutable word-stream cursor, held at a $00FF marker. | read / write |
| +22 (`$16`) | 4 bytes | Saved event pointer, updated by note/rest records. | read / write |
| +26 (`$1A`) | 4 bytes | Mutable pointer to the next longword in the pattern list. | read / write |
| +30 (`$1E`) | 4 bytes | Image-initialized restart list; read but not written by the decoded player. | read only |
| +34 (`$22`) | 4 bytes | Set by command $0C and copied to the envelope cursor on a note/rest. | read / write |
| +38 (`$26`) | 4 bytes | Address loaded by a nonzero-mode descriptor. | read / write |
| +42 (`$2A`) | 2 bytes | Word count written during attack setup. | read / write |
| +44 (`$2C`) | 4 bytes | Address loaded by a nonzero-mode descriptor. | read / write |
| +48 (`$30`) | 2 bytes | Word count written when phase 3 and remaining duration greater than one select the loop transition. | read / write |
| +50 (`$32`) | 2 bytes | Current modulation delay; decremented and reloaded from +52. | read / write |
| +52 (`$34`) | 2 bytes | Reload value for the +50 countdown. | read / write |
| +54 (`$36`) | 2 bytes | Period increment used in modulation phases 3 and 4. | read / write |
| +56 (`$38`) | 2 bytes | Period decrement used in modulation phases 1 and 2. | read / write |
| +58 (`$3A`) | 2 bytes | Fifth word of command $14; no read in the decoded player. | write only |
| +60 (`$3C`) | 2 bytes | Sixth word of command $14; note/rest setup overwrites it from +62. No read in the decoded player. | write only |

The instrument-loading instructions use longword copies that cross these logical field boundaries. In particular, `$D558` writes four bytes at +42: the two-byte attack length followed by the upper half of the loop address. `$D55C` writes four bytes at +46: the lower half of that loop address followed by the loop length. Together those copies install the documented +42/+44/+48 fields; the instruction width does not imply a different structure layout.

### The cross-record copy

The two relevant instructions are identical:

```asm
MOVE.W  (62,A0),(60,A0)   ; $D470: new note
MOVE.W  (62,A0),(60,A0)   ; $D4AC: new rest
```

Their actual addresses are:

| Serviced voice | A0 base | Source at +62 | Meaning of source storage | Destination at +60 |
| ---: | --- | --- | --- | --- |
| 0 | `$0D5D4` | `$0D612` | Voice 1's bypass word | `$0D610` |
| 1 | `$0D612` | `$0D650` | Voice 2's bypass word | `$0D64E` |
| 2 | `$0D650` | `$0D68E` | Voice 3's bypass word | `$0D68C` |
| 3 | `$0D68E` | `$0D6CC` | First word of the common zero sentinel | `$0D6CA` |

All four source words are zero in the reference image. The player contains no store to the bypass word or the common sentinel. It reads no field at +58 or +60: +58 is written only by the final longword copy of command `$14` at `$D5A2`; +60 is written by that same copy and by the two instructions above.

The stream data makes this distinction useful. Five referenced `$14` commands provide six words each:

| Command address | Words loaded at +50,+52,+54,+56,+58,+60 |
| --- | --- |
| `$0E96A` | `1,1,5,5,8,8` |
| `$0E98A` | `1,1,1,1,8,8` |
| `$0EFC6` | `1,1,2,2,6,6` |
| `$0F006` | `1,1,2,2,6,6` |
| `$0F1CA` | `1,1,2,2,5,5` |

The first four words have consumers in the modulation code. The final two do not. A following note/rest can overwrite the sixth word with the neighboring zero without affecting any subsequently read modulation field in this player. The reconstruction retains that behavior and leaves its intended purpose unresolved.

## Initial image values and first service

Each record initially consists of **22 zero bytes, three initialized longwords, then 28 zero bytes**. The longwords are at offsets +22, +26 and +30. The first two are common to every voice; only the restart-list pointer differs.

| Voice | State base | Initial event cursor +22 | Initial next-pattern cursor +26 | Restart list +30 | First list target |
| ---: | --- | --- | --- | --- | --- |
| 0 | `$0D5D4` | `$0D6D4` | `$0D6CC` | `$0DA92` | `$0F310` |
| 1 | `$0D612` | `$0D6D4` | `$0D6CC` | `$0D6D6` | `$0F820` |
| 2 | `$0D650` | `$0D6D4` | `$0D6CC` | `$0DE6E` | `$0E764` |
| 3 | `$0D68E` | `$0D6D4` | `$0D6CC` | `$0E102` | `$0F386` |

The adjacent bootstrap contains:

```text
$D6CC  00000000    initial zero pattern sentinel
$D6D0  00000001    adjacent trailer; no dereference in the restart path
$D6D4  0008        initial event command: advance/select pattern
```

On initial service, the zero duration field sends each voice to `ReadNextMusicEvent`. Command `$0008` at `$D6D4` examines the longword through +26, sees the common zero sentinel and reaches `RestartMusicPatternList`. That routine reloads the mutable +26 cursor from +30, advances +26 by four and enters the first pattern pointer. Each initial control prefix sets an envelope and instrument descriptor before its first timed note/rest; voice 2's first pattern performs setup and then immediately advances again.

`EnableMusicPlayback` at `$13BE` writes the enable byte and volume scale 15. `StopAllAudioAndMusic` silences the hardware and clears the enable byte. Neither body resets these records. The image-initialized values above must therefore be distinguished from later mutable state; calling the enable routine alone is not a proven sequence restart.

The bypass and +30 restart fields have no writes inside the decoded player. Other fields evolve through commands, event consumption and per-tick updates. The JSON records every initial field value and the observed read/write instruction addresses.

## Pattern-order lists and their trailers

The lists are physically ordered as voices **1, 0, 2, 3**, which differs from the service order. Their explicit initial pointers establish the mapping.

| Voice | List start | Nonzero pointer slots | Distinct entry points | Zero terminator | Following longword 1 |
| ---: | --- | ---: | ---: | --- | --- |
| 0 | `$0DA92` | 245 | 12 | `$0DE66` | `$0DE6A` |
| 1 | `$0D6D6` | 237 | 20 | `$0DA8A` | `$0DA8E` |
| 2 | `$0DE6E` | 163 | 43 | `$0E0FA` | `$0E0FE` |
| 3 | `$0E102` | 403 | 26 | `$0E74E` | `$0E752` |

`MusicCommandAdvancePattern` tests the next longword against zero. At a terminator, `$D5BA` advances A1 by four to the trailer address, but `$D5BC/$D5C2` then replaces it from the saved restart pointer before reading that trailer. The stored value 1 is preserved without assigning it an unobserved repeat-count or other control meaning.

A useful independent consistency check is that **each complete list cycle sums to 22,848 encoded note/rest duration units**. This calculation follows every stored pointer slot, so repeated patterns contribute repeatedly and a shared-tail entry contributes only the events reached from that entry. It is a static data result. Wall-clock playback time also depends on service scheduling, skipped services and enabling/pausing, and is not measured here.

The JSON includes all 1,048 ordered nonzero pointers and their exact original bytes. The listing now renders them symbolically using the address-based pattern names.

## Event records and shared tails

The four lists reference **79 distinct entry addresses**. Parsing from each address to its next `$0008` produces consistent overlapping views. Counting each physical record only once gives **1,030 records occupying 4,302 bytes**: 745 period/duration notes and 285 command records.

A period word is an unsigned value greater than 100, followed by a duration word. The decoder's other values are command byte offsets, with the following formats. The count column measures distinct encoded records in the referenced views, not runtime executions or repeated list occurrences.

| First word | Total record size | Payload / role | Distinct encoded records |
| --- | ---: | --- | ---: |
| `> 100` | 4 bytes | Period word, duration word | 745 |
| `$00` | 2 bytes | Return from this service | 0 |
| `$04` | 6 bytes | Instrument-descriptor pointer | 69 |
| `$08` | 2 bytes | Select the next pattern pointer | 74 |
| `$0C` | 6 bytes | Envelope-start pointer | 67 |
| `$10` | 10 bytes | Four period-slide parameter words | 2 |
| `$14` | 14 bytes | Six pitch-modulation parameter words | 5 |
| `$18` | 2 bytes | Clear period-slide mode | 0 |
| `$1C` | 2 bytes | Clear pitch-modulation phase | 2 |
| `$20` | 4 bytes | Rest-duration word | 66 |
| `$24` | 2 bytes | Clear CIAA port bit 1 | 0 |
| `$28` | 2 bytes | Set CIAA port bit 1 | 0 |

The four commands with zero counts still have real handlers. Their absence here means only that no such record appears in the four initial lists' parsed pattern views. It does not prove that every possible stream entry path avoids them. All referenced views use defined command offsets; the weaker runtime `<= $64` gate remains unchanged.

The 79 views share five tail entry points:

| Earlier pattern | Additional entry point(s) within it | Common exclusive end |
| --- | --- | --- |
| `$0F456` | `$0F472` | `$0F490` |
| `$0F5F2` | `$0F61E`, `$0F646` | `$0F64C` |
| `$0F666` | `$0F67A`, `$0F68A` | `$0F694` |

The later entries begin at valid event boundaries. These are distinct sequence entry points into shared bytes, not copies of another stored pattern. This is why 79 terminating pattern views contain only 74 distinct `$0008` terminator records.

Five spans in the examined pattern area are outside the referenced views:

| Span | Bytes |
| --- | ---: |
| `$0E756..$0E764` | 14 |
| `$0F0EA..$0F0FC` | 18 |
| `$0F832..$0F868` | 54 |
| `$0F874..$0F87A` | 6 |
| `$0F880..$0F886` | 6 |

Their bytes remain intact, and the catalog does not promote them into additional reachable patterns merely because they resemble the same grammar.

## Instrument descriptors and sample pointers

Mode zero consumes an 8-byte descriptor: `mode.W, address.L, length.W`. Its handler writes the address and length directly to the chosen audio-register base.

A nonzero mode consumes 14 bytes: `mode.W, attack_address.L, attack_length.W, loop_address.L, loop_length.W`. The referenced nonzero descriptors all contain mode 1. These fields are copied into state; a new note programs its attack and sets phase 3. A later eligible service programs the loop only if its remaining duration exceeds one, because duration-zero decoding and duration-one finishing have priority. The loop branch writes the address and length but does not issue a DMA-enable store. This describes instruction ordering, not live hardware sample timing.

The fifteen referenced descriptor addresses contain twelve distinct byte sequences. Identical records remain separate addresses and retain separate labels.

| Descriptor | Mode | Direct / attack address | Length in words | Loop address | Loop words |
| --- | ---: | --- | ---: | --- | ---: |
| `$0F886` | 1 | `$161A8` | 1456 | `$161A8` | 16 |
| `$0F8A2` | 1 | `$141A5` | 472 | `$0F9D6` | 16 |
| `$0F8B0` | 1 | `$161A8` | 1456 | `$0F9D6` | 16 |
| `$0F8BE` | 1 | `$161A8` | 1456 | `$161A8` | 16 |
| `$0F8CC` | 1 | `$0FB74` | 944 | `$0F9D6` | 16 |
| `$0F8DA` | 1 | `$14905` | 500 | `$0F9D6` | 16 |
| `$0F8E8` | 1 | `$135A7` | 220 | `$0F9D6` | 16 |
| `$0F8F6` | 1 | `$1375F` | 1315 | `$0F9D6` | 16 |
| `$0F904` | 1 | `$102D4` | 6441 | `$0F9D6` | 16 |
| `$0F912` | 1 | `$102D4` | 6441 | `$0F9D6` | 16 |
| `$0F920` | 1 | `$102D4` | 6441 | `$0F9D6` | 16 |
| `$0F92E` | 1 | `$14905` | 3153 | `$0F9D6` | 16 |
| `$0F944` | 0 | `$13527` | 64 | — | — |
| `$0F94C` | 0 | `$16D08` | 720 | — | — |
| `$0F954` | 0 | `$172A8` | 2704 | — | — |

The adjacent records at `$F894` (14 bytes), `$F93C` (8 bytes) and `$F95C` (8 bytes) fit the same descriptor layouts, but no command in the 79 referenced views points to them. The JSON records them separately as unreferenced descriptor-shaped data rather than counting them among the fifteen referenced choices.

The descriptors reference eleven sample addresses. Several request different lengths from the same starting address; the mapping therefore does not justify treating every descriptor as a separate sample asset.

| Sample address | Requested lengths in words | Largest arithmetic byte interval |
| --- | --- | --- |
| `$0F9D6` | 16 | `$0F9D6..$0F9F6` |
| `$0FB74` | 944 | `$0FB74..$102D4` |
| `$102D4` | 6441 | `$102D4..$13526` |
| `$13527` | 64 | `$13527..$135A7` |
| `$135A7` | 220 | `$135A7..$1375F` |
| `$1375F` | 1315 | `$1375F..$141A5` |
| `$141A5` | 472 | `$141A5..$14555` |
| `$14905` | 500, 3153 | `$14905..$161A7` |
| `$161A8` | 16, 1456 | `$161A8..$16D08` |
| `$16D08` | 720 | `$16D08..$172A8` |
| `$172A8` | 2704 | `$172A8..$187C8` |

These intervals use the stored address and twice the programmed word count. They describe the literal descriptor requests; they do not infer hardware alignment behavior or exact asset allocation boundaries. Odd addresses are retained exactly, and the descriptor-copy code does not apply the alignment mask used elsewhere by the sound-effect programmer.

`MusicZeroSample` at `$F9D6` is a particularly clear case: ten referenced descriptors select it with a loop length of 16 words, and those 32 bytes are all zero. Additional zero bytes before the envelope area do not change that requested length.

## Volume envelopes and dummy register storage

The eighteen referenced envelopes are word streams. Sixteen consist of one value followed by `$00FF`; the other two contain eighteen values followed by that marker. At `$D3FC`, the marker causes the player to retain the preceding value without advancing the cursor. Normal values advance by one word. The result is scaled by `MusicVolumeScale` before the hardware volume write.

| Envelope | Stored values before the `$00FF` marker |
| --- | --- |
| `$0FA06` | `64` |
| `$0FA16` | `12` |
| `$0FA1A` | `45` |
| `$0FA1E` | `39` |
| `$0FA22` | `64` |
| `$0FA26` | `15` |
| `$0FA2E` | `64` |
| `$0FA32` | `27` |
| `$0FA36` | `40` |
| `$0FA3A` | `50` |
| `$0FA3E` | `20` |
| `$0FA42` | `30,30,30,20,10,0,20,20,20,20,20,5,15,20,20,10,2,1` |
| `$0FA68` | `30,30,28,17,15,10,10,10,10,10,5,5,10,20,10,2,1,0` |
| `$0FAD4` | `60` |
| `$0FAD8` | `64` |
| `$0FAE4` | `30` |
| `$0FAE8` | `25` |
| `$0FAF0` | `35` |

The referenced envelopes occupy 140 bytes within the `$FA06..$FAF4` area. The gaps `$FA0A..$FA16`, `$FA2A..$FA2E`, `$FA8E..$FAD4`, `$FADC..$FAE4` and `$FAEC..$FAF0` are preserved separately. Their presence does not establish additional referenced envelopes.

`MusicAudio3DummyRegisters` follows at `$FAF4`. The image reserves 128 zero bytes through `$FB74`, but this player writes only a sample-address longword at +0, length word at +4, period word at +6 and volume word at +8. When an effect owns channel 3, `$D2E6` selects this RAM base while the music state continues advancing. The absolute `DMACON` stores remain real hardware writes: the borrowed voice's note word is `$8200` (set master enable, leave the channel bits unchanged), and its finish-clear word is `$0000` (clear no bits). The [runtime guide](music-runtime-contracts.md#dma-words-and-channel-3-ownership) records the bit semantics and exact store paths.

When ownership clears, the dispatcher selects the hardware A2 base again. It does not copy the dummy block back, restore a sample position or automatically re-enable channel 3. A continuing phase-1 note may write only volume; a phase-3 handback may write loop address/length without a DMA-enable store. The block's demonstrated role is a write sink, and sequence continuity alone does not establish audible continuity. The bounded state/write models do not simulate hardware DMA consumption or observe a listening result.

### A1 is an output-side scratch register

The music service does not save and restore A1. An ordinary volume-update return leaves it pointing to the advanced or held envelope word, as loaded at `$D3F0`. A newly decoded rest returns it at the next event word after the duration (`$D49A..$D4C0`). A skipped or disabled service leaves A1 alone, and a bypassed final voice can leave a value from an earlier serviced voice.

For the catalogued data, envelope return positions have first byte `$00`. Voice 3 has 26 distinct rest-return positions; their next words are `$0008`, `$00DF`, `$0108`, `$0143` or `$01BE`, so their first byte is `$00` or `$01`. Command `$00` could provide another event-cursor return path, but it is absent from these four lists. These are static path/data facts that callers must account for, not a keyboard runtime trace.

## Source representation and validation

The new fragment adds **138 data labels** and **171 native IRA `PTRS` ranges**. Those ranges identify **1,223 longword pointer locations: 4,892 existing DATA bytes**. They cover the initial state pointers, the nonzero pattern-order entries, the proven descriptor/envelope pointer operands and the referenced descriptors' sample pointers. Zero terminators and longword-1 trailers are left as ordinary data. No code ranges are added and no extra source formatter is required.

This also fixes a presentation trap in the old raw rows: pointers beginning at record offset +22 straddled the disassembler's original longword grouping. IRA now emits the three actual pointers at +22, +26 and +30 symbolically, followed by the remaining zero state bytes.

Validation for this analysis checked:

- The complete reference image's 362,496-byte length and recorded SHA-256.
- Every state-field boundary and every A0-relative state access in the player, including the out-of-stride read at +62.
- Every nonzero list pointer, zero terminator and trailer; every referenced event record and command payload length.
- Agreement of shared event records where pattern views overlap, and equal 22,848-unit duration sums for all four full list cycles.
- Exact descriptor and envelope bytes, all requested pointer values, and conflicts against the maintained labels.
- An isolated IRA run: all 142 checked music labels (138 new plus the four existing state bases) appeared at the expected addresses, including odd sample addresses; all 1,223 pointer locations rendered as symbolic longwords with their original values.

Native IRA `PTRS` output includes address/hex comments on `DC.L` directives. These rows must remain classified as data in source-index coverage; they are not recovered machine instructions. The 4,892-byte figure measures newly symbolic pointer data, not additional executable code.

The reference SHA-256 is:

```text
009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d
```

These boundary, grammar and disassembler-output checks were followed by the
full R6 regeneration, byte comparison and assembled-label gate recorded in
[verification.txt](verification.txt). Static parsing and exact-byte preservation
do not supply an audible instrument identification or a runtime listening result.
