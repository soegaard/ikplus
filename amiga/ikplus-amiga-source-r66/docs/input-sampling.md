# Physical input sampling and acknowledgement contracts (R10)

The input service always refreshes both controller bytes. Its early branches
skip only keyboard decoding; they do not skip the joystick reads or the
acknowledgement tail. The two stored bytes also have a mixed polarity:
**direction bits are one when inactive, while fire is one when pressed**.
Neutral is therefore `$0F`, or `$1F` with fire held. Both entries request
move zero in all four fight maps.

This guide covers the existing code at `$1A48..$1ADD` and
`$1B5E..$1BC7`, plus the translation table between them. It extends the R6
[keyboard-command analysis](keyboard-commands.md) and connects the physical
samples to R9's [human-control contracts](fighter-control-contracts.md).
Those guides remain authoritative for command recognition, context/facing
map selection and fighter animation. The conversion flag at `$1BC8` and
artwork conversion beginning at `$1BCA` are outside this audit.

The primary program evidence is the [single-file assembly](../source/ikplus.asm),
with exact instruction addresses below. The new
[annotation fragment](../disassembly/annotations/input-sampling.cnf) adds
nine names and no CODE ranges. The [machine-readable audit](input-sampling.json)
contains the reviewed opcodes, all 32 independent switch states, map values,
history examples and validation counts. The
[analyzer](../tools/analyze-input-sampling.py) reproduces it from the pinned
retail image and verifies the corresponding source listing bytes.

## What the player sees

The video service obtains keyboard events and both joystick states before
its first display-suppression test. Holding a controller direction can
therefore keep replacing the same sampled byte even when there is no new
keyboard event. Whether a sample becomes a new human move request is decided
later by the human-control translator and animation interpreter.

Keyboard input here supplies translated event history. It does not substitute
keyboard directions for either stored joystick byte. Keyboard shortcuts,
pause handling and other consumers read that history separately. The exact
gate ordering below prevents physical sampling from being mistaken for
successful command recognition or an immediately visible fighter action.

## How the data is represented

| Address | Field or device | Contract in this service |
| --- | --- | --- |
| `$850` | `PlayerJoystickCodes[0]` | Byte for player slot 0, sampled from `JOY1DAT` and CIAA port bit 7 |
| `$851` | `Player2JoystickCode` / array element 1 | Byte for player slot 1, sampled from `JOY0DAT` and CIAA port bit 6 |
| `$976` | `PackedRecentKeyHistory` | Later command service builds this longword; the sampler does not write it |
| `$97A` | `PreviousRawKeyboardEvent` | Word compared before translation and updated only for a different accepted raw event |
| `$986..$98A` | `RecentKeyHistory` | Five bytes, with a descending four-copy shift only for translated events whose bit 7 is clear |
| `$987` | `RecentKeyHistorySecondByte` | New positional name for history offset 1; the restart-request path explicitly clears it |
| `$98A` | `RecentKeyHistoryFifthByte` | New positional name for offset 4; the command packer omits this byte |
| `$1ADE..$1B5D` | `KeyboardCodeTranslation` | Exactly 128 byte entries indexed by the low seven decoded raw-event bits |
| `$DFF01E` | `INTREQR` | Only mask `$0008` is tested at entry |
| `$BFEC01` | `CIAA_SDR` | Read only when that entry gate is nonzero |
| `$BFEE01` | `CIAA_CRA` | Whole-byte writes `$40`, then zero, on every ordinary call |
| `$DFF00A/$DFF00C` | `JOY0DAT/JOY1DAT` | Separate ordered word samples |
| `$BFE001` | `CIAA_PRA` | Read once for each controller, separately |
| `$DFF09C` | `INTREQ` | Final word write `$0809` requests clearing RBF, PORTS and TBE |

Hardware names are cross-checked against the local primary
`hardware/custom.i`, `hardware/cia.i` and `hardware/intbits.i` include files.
The address and interrupt interpretations also follow the Commodore
[Hardware Reference Manual, appendix A, “INTENA, INTENAR,” “INTREQ, INTREQR” and “JOY0DAT, JOY1DAT”](https://www.theflatnet.de/pub/cbm/amiga/AmigaDevDocs/hard_a.html).
In particular, custom-chip request bit 3 is **PORTS**. It is distinct from
the CIA's own serial-source bit, even though both use bit number 3 in their
respective registers. The service never reads the CIA ICR to identify that
source. Its gate must not be described as a direct CIA serial-ready test.

## 1. Keyboard gates and writes occur in a fixed order

The known caller is `$FDC` inside `GameVBlankInterrupt`. The next instruction
at `$FE2` tests `ScreenUpdatesSuppressed`; the later freeze and global-command
gates therefore do not prevent the sampler from running. The surrounding
scheduling is documented in [frame-timing.md](frame-timing.md).

| Order | Instruction address | Test or operation | Result |
| ---: | --- | --- | --- |
| 1 | `$1A48..$1A52` | Read `INTREQR`, AND the low word with 8, branch on zero | A zero result goes directly to `$1AA2` |
| 2 | `$1A56..$1A60` | Clear D0 with `MOVEQ`, read the serial byte, rotate its byte right once, complement its byte | D0.L is a zero-extended decoded raw event, 0..255 |
| 3 | `$1A62..$1A66` | Compare **D0.W** with the previous raw-event word | Equality goes to the same `$1AA2` tail |
| 4 | `$1A6A` | Store D0.W at `$97A` | The previous-event word changes before table translation or history writes |
| 5 | `$1A6E..$1A84` | Table lookup on raw AND `$7F`, then OR the raw `$80` bit into the result | D0 contains the translated event |
| 6 | `$1A86..$1A9C` | Test translated bit 7; if clear, copy history offsets 3→4, 2→3, 1→2, 0→1 | The press shift contains exactly four byte copies |
| 7 | `$1AA0` | Write translated D0.B to offset 0 | Every accepted raw event replaces the newest history byte |
| 8 | `$1AA2` onward | Acknowledge and sample controllers | Reached from all preceding keyboard paths |

`MOVEQ #0,D0` matters: the byte read, rotate and complement leave the other
bits zero, so the word comparison sees `$0000..$00FF`. The masks on D1.W and
D2.W likewise clear their stale bits 8..15 after byte moves. They do not
clear the upper halves of those data registers.

The previous-event field is compared as a word, even though accepted events
always store a zero high byte. A hypothetical previous word `$0120` differs
from decoded raw event `$20`; comparing only the low bytes would give the
wrong answer. The analyzer includes 512 such nonzero-high-byte cases in
addition to the ordinary byte-domain event pairs.

Different raw events can translate to the same byte. For example, raw `$65`
and `$E5` both produce `$FF` from this table, but they are different events
for the preceding duplicate test. A translated `$FF` has bit 7 set and takes
the no-shift path. There is no additional rejection of this translation
result or separate special-status-code filter inside the audited routine.

### History is not a held-key state array

R6 already established that release overwrites the newest byte. This short
sequence makes the consequence explicit; bytes are listed in memory order,
newest field first. Letter names refer to the QWERTY physical positions used
in the R6 guide.

| Accepted event | Five history bytes after the event |
| --- | --- |
| A-position press, raw `$20` | `$1E, $00, $00, $00, $00` |
| S-position press, raw `$21` | `$1F, $1E, $00, $00, $00` |
| A-position release, raw `$A0` | `$9E, $1E, $00, $00, $00` |
| Identical raw `$A0` sampled again | Unchanged; duplicate raw event bypasses the writes |
| Unmapped raw `$65` | `$FF, $1E, $00, $00, $00` |
| Raw `$E5` | Same five bytes, but the previous-event word now becomes `$00E5` |

The release of A replaced the newest S press. It did not locate and update
an A entry. Similarly, when a command consumer clears history byte 0, the
sampler does not recreate that byte from an identical retained serial event:
the previous raw-event word still matches, so the duplicate gate wins. A
subsequent release is a different raw event and can write a nonzero release
byte without shifting the other four bytes.

`PackRecentKeyHistory` at `$6A4C` later assembles offsets 3,2,1,0 into `$976`.
The fifth byte is still a real destination of the press shift; it simply
does not participate in that particular four-byte pack. Command recognition,
consumption and eligibility remain separate operations.

## 2. The acknowledgement tail also owns the joystick calls

The exact sequence is:

1. `$1AA2`: write the complete byte `$40` to `CIAA_CRA`.
2. `$1AAA`: call `ReadJoystickPorts`, including both normalizer calls and
   both stores.
3. `$1AB0/$1AB4`: put `$7FFE` in D0.W and D1.W.
4. `$1AB6..$1ACC`: execute twelve consecutive `MULU D1,D0` instructions.
5. `$1ACE`: clear `CIAA_CRA` with `CLR.B`.
6. `$1AD4`: write `$0809` to `INTREQ`, then return at `$1ADC`.

The CIA documentation identifies CRA bit 6 as serial output/input mode.
The values here select output mode and then input mode, writing zero to
the other writable CRA control bits in both cases; the original byte is
neither saved nor restored. This interpretation uses the Commodore
[Hardware Reference Manual, appendix F, “Control Register A”](https://www.theflatnet.de/pub/cbm/amiga/AmigaDevDocs/hard_f.html).
Its separate ICR description is also why the final custom-chip request
write must not be presented as a CIA ICR read or an acknowledgement of every
underlying CIA source.

Commodore describes the keyboard handshake as an SP-line pulse in
[chapter 8, “How the Keyboard Data is Received”](https://www.theflatnet.de/pub/cbm/amiga/AmigaDevDocs/hard_8.html).
This audit establishes the game instruction sequence between the two CRA
writes. It does **not** measure a pulse width, infer a keyboard model, or
claim conformance to the manual's timing requirement. The joystick work is
part of that interval, not work performed after the CRA clear.

Each unsigned multiply uses only the current low word of D0 and the fixed
low word of D1, then replaces all of D0 with a 32-bit product. Thus the
recurrence is `next_D0 = (D0 AND $FFFF) * $7FFE`. The first two results are
`$3FFE0004` and `$0001FFF8`; the twelfth is **`$07FFE000`**. This is not
exponentiation of the previous full 32-bit value. All twelve products are
recorded in the manifest.

The `$0809` request mask has bit 15 clear and selects RBF, PORTS and TBE.
It does not include VERTB: the caller wrote `$0020` to `INTREQ` at `$F92`.
These are the original writes, not a proof that a hardware request cannot
reassert. The analyzer lists logical instruction operands and RAM writes;
it is not a bus-cycle trace or a model of CIA side effects.

## 3. Controller numbering and sample ordering

Register-numbered controller 0 corresponds to `JOY0DAT`; register-numbered
controller 1 corresponds to `JOY1DAT`. The player array reverses that order:

| Sampling order | JOY word | CIA byte read | Selected fire bit | Stored player slot |
| ---: | --- | --- | ---: | --- |
| 1 | `$1B5E`, `JOY0DAT` | `$1B64`, `CIAA_PRA` | 6, shifted into bit 7 | Slot 1 at `$851`, store `$1B72` |
| 2 | `$1B76`, `JOY1DAT` | `$1B7C`, a new `CIAA_PRA` read | 7 directly | Slot 0 at `$850`, store `$1B88` |

The CIA samples are two reads, so the model accepts independent values for
them. The first stored byte is already updated when the second JOY word is
read. Neither the two controller bytes nor each JOY/fire pair is claimed to
be an atomic hardware snapshot.

There is no human-flag, game-mode or keyboard-selection test in
`ReadJoystickPorts`. Both output bytes are written on every ordinary call.
The first fire path's `LSL.W #1,D7` acts on a word after a byte load, but
stale bits 8..15 cannot affect bit 7. The later mask `$0080` removes every
other bit. The analyzer checks all 256 CIA byte values, all sixteen
direction-line combinations, four stale-high-byte patterns, and both port
paths.

## 4. The packed index has inverted direction bits

Commodore's [chapter 8, “Reading Digital Joystick Controllers”](https://www.theflatnet.de/pub/cbm/amiga/AmigaDevDocs/hard_8.html)
defines the active direction terms as JOY bit 1 for right, bit 9 for left,
bits 1 XOR 0 for down/back, and bits 9 XOR 8 for up/forward. CIA fire uses
zero for a closed switch. IK+ forms those four direction terms and the
selected released-fire line, then XORs all five packed bits with `$1F`.

Let `jN` mean bit N of the sampled JOY word, and `f` the selected CIA fire
line before inversion. The returned index is exactly:

| Index bit | Value after the final XOR | Meaning when set |
| ---: | --- | --- |
| 0 | `1 XOR j8 XOR j9` | Up inactive |
| 1 | `1 XOR j0 XOR j1` | Down inactive |
| 2 | `1 XOR j9` | Left inactive |
| 3 | `1 XOR j1` | Right inactive |
| 4 | `1 XOR f` | Fire pressed |

All other JOY bits, mask `$FCFC`, are ignored. All 65,536 possible JOY words
with either fire state produce an index in 0..31. The mapping of the five
relevant independent input bits is a bijection; each index has 4,096
full-word input cases because twelve JOY bits are irrelevant. This is a
value-domain result, not a claim that all direction combinations can be
held on an ordinary mechanical joystick.

### From ordinary directions to the fight maps

The following pairs show **without fire / with fire**. Move values remain
numeric IDs; this audit assigns no new move names.

| Physical direction | Sampled indices | Normal map requests | Mirrored map requests |
| --- | --- | --- | --- |
| Neutral | `$0F / $1F` | `$00 / $00` | `$00 / $00` |
| Up | `$0E / $1E` | `$01 / $09` | `$01 / $09` |
| Down | `$0D / $1D` | `$05 / $0D` | `$05 / $0D` |
| Left | `$0B / $1B` | `$07 / $0F` | `$03 / $0B` |
| Right | `$07 / $17` | `$03 / $0B` | `$07 / $0F` |
| Up-left | `$0A / $1A` | `$08 / $10` | `$02 / $0A` |
| Up-right | `$06 / $16` | `$02 / $0A` | `$08 / $10` |
| Down-left | `$09 / $19` | `$06 / $0E` | `$04 / $0C` |
| Down-right | `$05 / $15` | `$04 / $0C` | `$06 / $0E` |

These values come directly from `$6E6C` and `$6E8C`. The manifest also gives
both context-map results for every index. R9 explains the ordered threat,
facing and distance gates that select those maps; an index by itself does
not determine which one is used.

The remaining fourteen direction/fire combinations assert opposing
directions on one or both axes. The normalizer still returns their
five-bit indices, and **all four stored fight maps contain zero at those
indices**. This is a property of the stored tables, not an input clamp in
the normalizer. Likewise, the translator at `$6D52` copies the complete
sampled byte and has no local `AND #31`; the sampler's range contract is
what supplies the nominal in-bounds input.

Other consumers use these fields differently. Pause and no-human start
test bit 4 at `$6176/$6180` and `$6A3A/$6A42`; the shield input masks the
low nibble at `$C406`; initials input masks direction at `$A8CC` and
inverts the fire result again at `$A8DA`. Those uses are consistent with
the mixed polarity above and do not turn the byte into a universal active
direction bitmap.

## 5. Exact register and CCR return contracts

These are ordinary local returns, without modeling an intervening exception.
The helpers do not implement a preserve-all calling convention.

| Entry | Register effects | CCR on return |
| --- | --- | --- |
| `NormalizeJoystickWord`, `$1B8E` | D0.W=index; D1.W=`4*j9`; D2.W=`2*(j0 XOR j1)`; D3.W=`j8 XOR j9`; D7.W=`16*f`. Upper words of those registers are preserved. D4-D6 and address registers are untouched apart from return-stack use. | X=N=V=C=0; Z=1 only for index zero |
| `ReadJoystickPorts`, `$1B5E` | The same final register terms refer to controller 1, the second physical sample. Both player bytes have been stored. Address registers are unchanged apart from balanced call/return stack use. | Same flags as the second normalizer result; the final byte store preserves that Z and has N=0 |
| `PollKeyboardAndJoysticks`, `$1A48` | D0.L=`$07FFE000`; D1.W=`$7FFE`; D2/D3/D7 low words reflect controller 1. D1/D2/D3/D7 upper words and D4-D6 survive. An accepted raw event sets A0=`$986`, A1=`$1ADE`; bypass paths preserve their incoming values. A2-A6 are unchanged. | X=N=Z=V=C=0 |

The last normalizer shift is `LSR.W #3,D7` at `$1BBE`. Its input is only
zero or `$0080`, so its last shifted-out bit is zero and X becomes zero.
The following OR and EORI leave X unchanged. EORI produces a word from
0..31, hence N=0, C=V=0 and Z tests that index. The stores preserve the
same result-zero distinction.

The outer routine subsequently overwrites D0 through the multiply chain.
Its final `MOVE.W #$0809,INTREQ` sets N=Z=V=C=0 without changing X. Neither
return should be interpreted as a conventional success Boolean in D0, and
the normalizer's valid **word** result must not be mistaken for a
zero-extended longword. The known VBlank caller saves and later restores
the interrupted general registers separately.

## Reproduction and limits

```sh
python3 tools/analyze-input-sampling.py --image build/reconstructed.bin --check
```

The reproducible audit checks:

* The known 362,496-byte image hash and every byte of 76 scoped instructions
  covering 256 code bytes, plus 39 supporting instructions and the tables.
* All 65,536 input request words for the PORTS gate.
* 256 serial round-trips, 131,072 current-event/previous-byte/gate cases,
  and 512 previous-event words with a nonzero high byte.
* All 131,072 JOY-word/fire-state combinations against the independent
  output-bit equations, including the returned scratch low words.
* 32,768 CIA/direction/stale-high-byte/port cases, and all 1,024 paired
  normalized controller states for reversed player-array storage.
* The twelve exact multiply instructions/results, all 128 fight-map bytes,
  neutral entries and the fourteen opposing-direction indices in every map.

The models are bounded transcriptions of the verified instruction paths.
They compare value-domain and ordering contracts; they are not an emulator
of the complete 68000, CIA, interrupt system, command decoder or fighter.
No live input session, acknowledgement duration, keyboard compatibility
measurement or visible latency is claimed. The project's assembly,
whole-image byte comparison and symbol checks remain the preservation gates.
