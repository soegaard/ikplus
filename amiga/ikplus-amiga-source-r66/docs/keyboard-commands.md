# Keyboard commands, event history and restart handoff (R6)

R6 follows the original bytes from `CIAA_SDR` through the 128-entry
translation table and five-byte history to the game-option, scenery,
language, message and restart paths. The analysis distinguishes physical
key positions, translated game codes and packed histories. It does not
interpret those packed longwords as ASCII strings.

The source annotations are in
[keyboard-controls.cnf](../disassembly/annotations/keyboard-controls.cnf),
with exact bytes and command immediates in
[keyboard-commands.json](keyboard-commands.json). The reproducible extractor
checks the input hash, every listed comparison immediate, the table extents
and an isolated model of the sampler's history operations. It does not
simulate the game or establish which signatures were observed during play.

## What the player sees

Function keys start one- or two-human games, control music/effects and select
fight speed. Other keys change presentation options. Particular histories
request scenery events, select the text language, invoke extra music services
or choose auxiliary messages. The handlers have different mode and timing
gates; their order matters when more than one condition is true.

## How the input is represented

The [Commodore Hardware Reference Manual, chapter 8](https://www.theflatnet.de/pub/cbm/amiga/AmigaDevDocs/hard_8.html)
and its [keyboard-position diagram](https://www.theflatnet.de/pub/cbm/amiga/AmigaDevDocs/hard_pics/8-11.gif)
identify the physical positions used below. Key-up adds bit 7 to the raw
position. As the [AmigaOS keymap documentation](https://wiki.amigaos.net/wiki/Keymap_Library)
explains, national keycap legends can differ at the same raw position.
Letter names in this guide therefore refer to **QWERTY physical positions**.
The game's own fixed table supplies the translated values and is the
primary evidence for their use here; the game does not call the OS keymap.

| Address | Label | Representation |
| --- | --- | --- |
| `$60E` | `KeyboardCommandDelayCalls` | Byte count of eligible services since a consumed command |
| `$613` | `SceneAccentColorOffset` | Even byte offset 0,2,4,6 into four palette words |
| `$61C` | `LateRasterColor15` | Word copied to a late-raster Copper COLOR15 value |
| `$628` | `KeyboardResetWarningCount` | Accumulated auxiliary-message reset weights |
| `$630` | `KeyboardCiaBit1ToggleState` | This keyboard path's word toggle; not a complete hardware-state mirror |
| `$939` | `GameRestartRequested` | Byte consumed by the VBlank restart handoff |
| `$948` | `AlternateShieldGraphicEnabled` | Word selecting an alternate shield-bonus graphic on the applicable path |
| `$976` | `PackedRecentKeyHistory` | Big-endian packed bytes `[history3,history2,history1,history0]` |
| `$97A` | `PreviousRawKeyboardEvent` | Word holding the previous complete decoded raw event |
| `$986..$98A` | `RecentKeyHistory` and following bytes | Five bytes updated by the sampler; only four are packed |
| `$1ADE..$1B5E` | `KeyboardCodeTranslation` | 128 bytes indexed by raw position, end exclusive |
| `$6A68..$6AB8` | `AuxiliaryMessageKeySignatures` | Twenty four-byte signatures, end exclusive |
| `$6AB8` | `AuxiliaryMessageSignatureSentinel` | Stored `$FFFFFFFF`, outside the counted scan |
| `$6ABC..$6AD8` | `AuxiliaryMessageResetWeights` | 28 byte weights; only indices 5 and 6 are nonzero |

### Sampling and release behavior

At `$1A56`, the sampler clears `D0`, reads `CIAA_SDR`, rotates its low byte
right once and complements it. It compares that complete raw event against
`PreviousRawKeyboardEvent`; an identical event skips history update. The
low seven bits index `KeyboardCodeTranslation`, and the raw release bit is
ORed into the translated result.

Only a translated event with bit 7 **clear** shifts the old bytes at offsets
0..3 into offsets 1..4. Every accepted event then overwrites offset 0. Thus a
release does not add a history entry: it replaces the newest byte, even if
some other key was the most recent press. A translation result `$FF` follows
the same no-shift path because its high bit is set. This is not a separate
held-key bitmap, a text buffer, or a key-up event appended to a queue.

`PackRecentKeyHistory` (`$6A4C`) reads offsets 3,2,1,0 into the longword at
`$976`; it does not include offset 4 and performs no further translation.
The tables below use **↑ for release and ↓ for press**, in oldest-to-newest
packed order. An ideal isolated sequence can produce each listed signature,
but actual recognition also depends on service timing and commands that
consume the newest byte. Overlapping key presses can produce a different
history from sequential typing.

The sampler's acknowledgement tail at `$1AA2` also polls the joysticks.
Even a service that has no new accepted keyboard event reaches this tail.
The serial transform, duplicate check and history update remain separate
from the later command decoder.

## Single-key comparisons and the speed table

These are the exact key positions whose translated values are checked.
Space is handled by `CheckPauseRequest`, outside the global command service.

| QWERTY position | Game code | Comparison/table address | Action |
| --- | --- | --- | --- |
| Space | `$39` | `$06162` | Pause toggle request; handled outside the global command service |
| Keypad * | `$66` | `$0673A` | Cycle accent palette choice |
| 8 | `$09` | `$06750` | Cycle accent palette choice |
| S | `$1F` | `$06818` | Toggle late-raster gray |
| = | `$0D` | `$06838` | Increase music volume |
| Keypad + | `$4E` | `$06840` | Increase music volume |
| - | `$0C` | `$0685A` | Decrease music volume |
| Keypad - | `$4A` | `$06862` | Decrease music volume |
| B | `$30` | `$068AA` | Toggle alternate shield graphic in mode 5 |
| P | `$19` | `$068CA` | Toggle pose sounds in mode 6 |
| J | `$24` | `$068EC` | Toggle message-speaker pose bias |
| Help | `$62` | `$06932` | Select participant-dependent help message in modes 1/3 |
| F3 | `$3D` | `$06994` | Toggle music playback |
| F4 | `$3E` | `$069BA` | Toggle sound effects |
| F2 | `$3C` | `$069E2` | Request two-human restart |
| F1 | `$3B` | `$069F8` | Request one-human restart |
| F6 | `$40` | `$06674` | Select fight speed index 0 |
| F7 | `$41` | `$06675` | Select fight speed index 1 |
| F8 | `$42` | `$06676` | Select fight speed index 2 |
| F9 | `$43` | `$06677` | Select fight speed index 3 |
| F10 | `$44` | `$06678` | Select fight speed index 4 |

The speed scan checks only five bytes at `$6674`, from index 4 down to 0.
They select indices 0..4; the following zero is padding. Modes 5, 7 and 8
skip that scan. The separate pacing table has six entries, so the existence
of a sixth pacing value does not imply a sixth function-key selection.

The accent keys add two to `$613` and mask with 6, cycling four words at
`SceneAccentColorChoices` (`$EBC`). The S-position key toggles `$61C` between
`$333` and `$444`. `RefreshSceneCopperColors` copies that word to `$E62`,
the COLOR15 value following Copper wait `$F401`. The music-volume tests
increment to a maximum of 15 and decrement to a minimum of zero on their
normal initialized range; they are not the effect-volume programming path.

B affects the alternate graphic only in shield mode 5, and P affects pose
sounds only in pause mode 6. J toggles the message-speaker bias between 0
and 12; [special-poses.md](special-poses.md) traces the six resulting poses.

## Packed option and scenery signatures

| Compare address | Packed value | Matched events | Action | Consumes newest byte? |
| --- | --- | --- | --- | --- |
| `$066B8` | `$A19392AC` | F↑ R↑ E↑ Z↑ | Freeze foreground | Yes |
| `$06756` | `$A19E9F14` | F↑ A↑ S↑ T↓ | Call the music service three extra times | No |
| `$0676E` | `$A197A614` | F↑ I↑ L↑ T↓ | Toggle keyboard CIA port bit-1 state | Yes |
| `$067AE` | `$00999E2E` | P↑ A↑ C↓ | Request visitor event | Yes |
| `$067C4` | `$A1979F23` | F↑ I↑ S↑ H↓ | Request fish event | Yes |
| `$067DC` | `$B0979320` | B↑ I↑ R↑ D↓ | Request bird event | Yes |
| `$067F4` | `$99929397` | P↑ E↑ R↑ I↑ | Request periscope event | Yes |
| `$0680C` | `$94979426` | T↑ I↑ T↑ L↓ | Enter warm startup | Transfers to startup |
| `$0687E` | `$A2929332` | G↑ E↑ R↑ M↓ | Select German message tables | Yes |
| `$06898` | `$00009625` | U↑ K↓ | Select English message tables | Yes |

The visitor request compares only the low three packed bytes. English
selection compares only the low two. The four-event freeze and periscope
signatures end in a **release**; most other signatures end in a press.
The guide preserves the actual key sequences, including `F↑ R↑ E↑ Z↑`,
rather than silently replacing them with an assumed word or longer cheat.

Scenery handlers store `$FFFF` in the relevant request word. They do not
call the event painter directly or bypass the scheduler's existing mode
restrictions. Language changes choose message tables without replacing the
keyboard translation table.

The extra-music path calls `ServiceMusicTick` three times and falls through.
It sets no persistent speed flag and does not consume the signature. If
that history survives another eligible service call, the extra calls can
occur again; the music service's own gates still apply. Three invocations
do not establish three audible notes or a permanent threefold tempo.

There is also a caller-register issue: an active `ServiceMusicTick` can
overwrite `A1` with a volume-envelope or event cursor, and the keyboard
routine does not reload `RecentKeyHistory` before later single-key tests
using `(A1)`. On that fall-through, those tests can read music data instead
of the latest key. Packed-signature comparisons continue to read the cached
longword at `$976`. The direct extra-tick block does not consume the history,
but this does not imply that every subsequent test uses the original
history pointer or that the whole service is otherwise unaffected. The
original instructions are preserved; no new audible or visible outcome is
claimed from this static register trace.

The CIA-bit option toggles `$630`, clearing hardware bit 1 when the word
becomes one and setting it when the word becomes zero. Startup also writes
that bit. The separate music-command handlers can change the bit without
updating this word, although the R6 reachable pattern catalog contains
neither command. The name therefore describes the keyboard toggle state,
not an authoritative global hardware state.

## Twenty auxiliary-message signatures

Matching requires `AuxiliaryMessageTicks=0` and mode 1 or 3. Help bypasses
this table and selects `HumanPlayerCount + HumanControlledFighters[1]`,
normally an ID from 0 to 3. Otherwise the loop performs exactly twenty
longword comparisons, assigning message IDs 4..23. The stored `$FFFFFFFF`
following them is never compared by that loop.

| ID | Signature address | Packed signature | QWERTY events | Reset weight |
| ---: | --- | --- | --- | ---: |
| 4 | `$06A68` | `$9E93AE23` | A↑ R↑ C↑ H↓ | 0 |
| 5 | `$06A6C` | `$A196AE25` | F↑ U↑ C↑ K↓ | 1 |
| 6 | `$06A70` | `$AE96B114` | C↑ U↑ N↑ T↓ | 1 |
| 7 | `$06A74` | `$92A0A325` | E↑ D↑ H↑ K↓ | 0 |
| 8 | `$06A78` | `$A1989825` | F↑ O↑ O↑ K↓ | 0 |
| 9 | `$06A7C` | `$9EB1A226` | A↑ N↑ G↑ L↓ | 0 |
| 10 | `$06A80` | `$9FA39E23` | S↑ H↑ A↑ H↓ | 0 |
| 11 | `$06A84` | `$9EB1B025` | A↑ N↑ B↑ K↓ | 0 |
| 12 | `$06A88` | `$9F949211` | S↑ T↑ E↑ W↓ | 0 |
| 13 | `$06A8C` | `$94989418` | T↑ O↑ T↑ O↓ | 0 |
| 14 | `$06A90` | `$A299AC19` | G↑ P↑ Z↑ P↓ | 0 |
| 15 | `$06A94` | `$A2A6AC19` | G↑ L↑ Z↑ P↓ | 0 |
| 16 | `$06A98` | `$9F97B213` | S↑ I↑ M↑ R↓ | 0 |
| 17 | `$06A9C` | `$9F96B126` | S↑ U↑ N↑ L↓ | 0 |
| 18 | `$06AA0` | `$A49EAE10` | J↑ A↑ C↑ Q↓ | 0 |
| 19 | `$06AA4` | `$9FA69E31` | S↑ L↑ A↑ N↓ | 0 |
| 20 | `$06AA8` | `$A09E9412` | D↑ A↑ T↑ E↓ | 0 |
| 21 | `$06AAC` | `$919EB125` | W↑ A↑ N↑ K↓ | 0 |
| 22 | `$06AB0` | `$A097AE25` | D↑ I↑ C↑ K↓ | 0 |
| 23 | `$06AB4` | `$A496B219` | J↑ U↑ M↑ P↓ | 0 |

These rows are encoded event signatures, not pointers. Their four-byte width
is the same as a longword address but does not make them an address table.
The somewhat unusual positional sequences are retained exactly; no spelling
or intended name has been substituted for the stored values.

The selected reset weight is added to the word at `$628`. Only IDs 5 and 6
have weight one. A signed result greater than one transfers to
`EnterSupervisorStartup` before setting a new message hold. In the ordinary
initialized state, the second request with either of those weights therefore
re-enters startup. Other recognized entries have weight zero.

An accepted message otherwise writes **250 to `AuxiliaryMessageTicks`**,
selects fight-speed index 2, redraws its badge and consumes the newest history
byte. The decrement at `$11D8` is conditional: mode 1 must be active, slot
0's active move must differ from `$1C`, and the earlier suppression/freeze
gates must permit service. The loaded value is not a universal 250-VBlank
elapsed-time guarantee.

The warning counter has a different lifetime from ordinary working state:
F1/F2 game restart and the `$77C6` clear leave `$628` intact. Warm startup
always clears it at `$18DE` in `ResetSessionState`, even if one-time
initialization is skipped.

The title signature and weighted-reset branch enter the warm-start routine;
they do not themselves clear `StartupInitializedSignature` at `$64C`.
Consequently the one-time initialization block can remain skipped. The
message's own wording must not be treated as proof that every persistent
array has been reinitialized.

## Command scheduling, freeze and restart

Bonus modes 5 and 7 reject even values of the master tick before any global
keyboard processing. The freeze/unfreeze checks then run before the normal
command delay. Already-frozen execution is released by any nonzero newest
history byte, not only by a particular new key-down event.

For ordinary commands, a delay count below 3 increments and returns. After
a clear, three eligible calls therefore wait; the fourth decodes commands.
This measures eligible calls rather than a fixed universal millisecond
interval. `ConsumeKeyboardCommand` (`$6A26`) clears the delay and history
byte 0, then reaches the no-human joystick-start fallback.

The ordinary F1/F2 path additionally requires a zero-extended master tick
low byte of at least 25. That gate repeats after every low-byte wrap; it is
not a one-time elapsed-startup check. Its ordinary joystick fallback follows
the same gate, but an earlier consumed command can reach the fallback without
passing through it. The fallback checks the two human flags, not mode 8:
if neither is set, fire on joystick 1 requests one human and fire on joystick
2 requests two. The first joystick test has priority if both are active.

The request stage writes the new human flags, sets `GameRestartRequested=1`
and clears the delay plus the first two history bytes. VBlank tests the
request at `$104E`. Its handoff replaces `A7` with `$500`, pushes PC `$AD4`
and SR `$2000`, then executes `RTE`. The resulting foreground entry is
`RestartGame`; this does not return to the earlier keyboard caller.

`ClearAndInitializeGameState` (`$77C6`) subsequently clears exactly **828
bytes in `[$650,$98C)`**. Its `$33B` DBF count includes both endpoint bytes
`$650..$98B`. The span clears the restart request and five history bytes;
global fields below `$650`, the high-score storage and the music records
are outside this particular clear. Subsequent setup writes selected fields
and initializes fighters, framebuffers, masks and the HUD.

The short already-decoded block at `$66E4` is named
`ResidualKeyboardTickGate`. Its preceding instruction is an unconditional
jump to the return, no maintained branch enters it, and no stored full
address was found. Its signed low-byte tick comparison is preserved without
presenting it as an active gate in the ordinary command path.

## Reproduction and verification

```sh
python3 tools/analyze-keyboard-commands.py --image build/reconstructed.bin --check
python3 tools/format-keyboard-tables.py source/ikplus.asm --original build/reconstructed.bin
```

The extractor checks all 128 table positions, 30 packed signatures, 256
serial-byte round-trips and 256 duplicate-event cases. Its history model
verifies the representation only; it does not replay VBlank scheduling,
other commands or a complete keyboard session. The formatter checks six
tables containing 254 bytes, writes bounded readable rows, and verifies the
emitted bytes before replacing the source. The existing whole-image and
assembled-symbol checks remain the final preservation gates.
