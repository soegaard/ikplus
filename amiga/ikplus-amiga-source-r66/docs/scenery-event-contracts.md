# Scenery selection and periscope script contracts (R12)

The scenery scheduler prepares one event; its selected animation begins on
a later dispatch. The periscope then interprets a byte script whose frame,
hold, cursor and wake counters advance under different rules. R12 names
those internal stages and gives eight byte streams individual data labels.

Evidence: [assembly](../source/ikplus.asm),
[annotations](../disassembly/annotations/scenery-event-contracts.cnf),
[manifest](scenery-event-contracts.json), and
[analyzer](../tools/analyze-scenery-event-contracts.py). The
[scenery guide](scenery-control.md) describes the other creatures, the
[water audit](water-runtime-contracts.md) covers preceding service work,
and [sprite contracts](sprite-contracts.md) cover the CPU painters.

Addresses are runtime addresses with origin `$600`; range ends are exclusive.
The established image has 362,496 bytes and SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.
The evidence consists of instructions and bounded models. There is no new
game run, screen capture, measured frequency or elapsed-time observation.

## What the player sees

Small scenery events appear between periods of waiting. Requests can select
a circular visitor, periscope, fish or bird group. A periscope uses one of
eight sequences to rise, hold poses and disappear, with a separate seven-frame
wake. Location and action use separate random draws. These roles follow the
existing artwork and entry points; this pass explains the control sequence.

## How the data is represented

| State | Address | Local contract |
| --- | --- | --- |
| Current event | `$18850` | Byte; dispatch uses low three bits |
| Scenery tick | `$18854` | Byte incremented before each dispatch |
| Basic choice | `$18862` | Original five-bit group/site choice |
| Crawler cursor | `$18860` | Ordinary 0–7; advanced after the first placement index is formed |
| Requests | `$18912/$18918/$18914/$18916` | Visitor, periscope, fish, birds; word values |
| Extended initialization | `$19BD4` | Word shared by leaves, visitor and periscope |
| Saved drawing address | `$19BCC` | Longword; periscope retains the body origin |
| Script and cursor | `$1891C/$1891E` | Word script index and byte-stream offset |
| Hold and body frame | `$18920/$18922` | Separate words; frame `$FE` has a special drawing rule |
| Wake frame/countdown | `$18924/$18926` | Separate word counters |

Primary code ranges `$19214..$19366`, `$19C1A..$19C74` and `$1A182..$1A328`
contain **169 instructions / 850 bytes**. The audit also checks 81 support
instructions / 378 bytes, fourteen literal opcode anchors and thirteen data
ranges / 526 bytes. It adds **32 internal instruction names and eight
script-data names**, with no new CODE or PTRS ranges.

## Dispatch, priority and random consumption

`DispatchCurrentSceneryHandler` increments the tick byte, loads the event,
applies `ANDI.W #7`, scales by four and jumps through eight pointers. The
word mask clears inherited index bits 8–15. The handler returns directly
to the outer service through this tail transfer.

Dispatch contains no bonus-mode or border gate. Those tests belong to the
ID-zero scheduler. Active events go to their handlers, whose own tests
apply; the periscope has no additional mode/border test.

The scheduler clears the event byte first. Modes 5 and 7, or any nonzero
border-enable word, return with requests unchanged. Admitted calls test
visitor, periscope, fish and birds before ordinary selection.

| Route | Random calls | Request handling |
| --- | ---: | --- |
| Mode/border blocked | 0 | All retained |
| Visitor request | 0 | Clear visitor only; choose 6 |
| Periscope request | 0 | Clear periscope only; choose 7 |
| Fish request | 1 | Choice `$18`; request remains until fish initialization |
| Bird request | 2 | First draw chooses site; request remains until endpoint |
| Ordinary tick gate fails | 1 | Draw occurs before the test |
| Ordinary basic selection | 3 | Discarded draw, group/site draw, bank draw |
| Ordinary extended selection | 3 | Discarded draw, branch draw, fresh extended-table draw |

The ordinary condition `tick & $FD == 0` sees the **already incremented**
tick. It accepts bytes 0 and 2: pre-dispatch bytes `$FF` and 1. A decisive
sample at least `$80` selects the extended branch, which draws again for
its table instead of reusing that sample. A fish request skips the earlier
site draw but consumes the final bank draw.

Extended selection clears the saved drawing address. A visitor request
leaves a simultaneous periscope request pending. Without either request,
a fresh byte masked to 15 selects from thirteen leaf entries, one visitor
entry and two periscope entries. Every path sets initialization one.
Both selectors return after preparation, without calling the new handler.

Checks cover 65,536 event/tick pairs, 32,768 mode/border/request/tick
fixtures, and 65,536 ordinary tick/decision pairs. Table weights and input
counts do not establish observed event frequencies.

## Basic placement and the crawler cursor

Choice 0–31 uses its upper two bits for group and low three for site. The
code stores that original choice, increments the basic-event byte counter,
and writes fish-init one for **every** group.

Crawler placement replaces the index with `(old_cursor + 16) & 255`.
The site uses its low three bits; the next cursor is `(old_cursor + 1) & 7`.
Ordinary cursors 0–7 visit entries 16–23 in order. The first index is formed
before normalization: an arbitrary stale cursor can select other groups or
bytes beyond the declared placement tables. It is not equivalent to
`16 + (cursor & 7)`. Raw-byte arithmetic is recorded separately from normal
placement.

After loading X/Y/color, shared motion/frame bytes are cleared and repeat
becomes one. Every basic group then chooses a bird-bank offset. Bit 6 set
leaves zero; otherwise the offset is `40 * (sample & 3)`. Across 256 supplied
bytes, offsets 0/40/80/120 have counts **160/32/32/32**, without an assumption
about the shared generator's distribution or independence.

## Eight byte streams and two initialization draws

The eight scripts are adjacent, separately terminated byte streams. Their
pointers can be odd because the interpreter reads bytes at those addresses.

| Label | Start | Bytes including `$FF` | Hold tokens including `$FE` |
| --- | --- | ---: | ---: |
| `PeriscopeScript00` | `$1A080` | 36 | 8 |
| `PeriscopeScript01` | `$1A0A4` | 23 | 11 |
| `PeriscopeScript02` | `$1A0BB` | 32 | 7 |
| `PeriscopeScript03` | `$1A0DB` | 19 | 2 |
| `PeriscopeScript04` | `$1A0EE` | 25 | 2 |
| `PeriscopeScript05` | `$1A107` | 9 | 3 |
| `PeriscopeScript06` | `$1A110` | 17 | 4 |
| `PeriscopeScript07` | `$1A121` | 33 | 8 |

Together they occupy **194 bytes**, ending at `$1A142`. Stored ordinary
frames fit the 22-entry body-pointer table. The five-bit mask itself admits
32 values, so that bound depends on the stored streams and initialized indexes.

Initialization clears its flag and resets cursor, hold, body frame, wake
frame and wake countdown. One random call masked to seven chooses a script;
another masked to 14 selects an even byte offset into X/Y tables.

| Position | Stored X | Coarse X `(X>>1)+16` | Y |
| ---: | ---: | ---: | ---: |
| 0 | 32 | 32 | 88 |
| 1 | 0 | 16 | 84 |
| 2 | 96 | 64 | 88 |
| 3 | 128 | 80 | 90 |
| 4 | 208 | 120 | 82 |
| 5 | 224 | 128 | 90 |
| 6 | 240 | 136 | 86 |
| 7 | 298 | 165 | 84 |

After clearing the saved address, initialization falls through to decode
and draw **on the same handler visit**. All 65,536 supplied byte pairs map
to 64 script/location combinations, 1,024 pairs each. Separate selectors
do not establish statistical independence in the actual random stream.

## Holds, tokens and cursor phase

A nonzero hold word is decremented and bypasses decoding. Hold one becomes
zero but still postpones the token until a later visit. There is no signed
positive test. Wake updates and painting continue during the hold.

| Token with hold zero | State and control |
| --- | --- |
| `$FF` | Clear event; return before wake or drawing |
| `$FE` | Set hold 10; retain special frame `$FE` |
| `$80..$FD` | Set hold 10; select frame `token & 31` |
| `$00..$7F` | Select frame `token & 31`; hold stays zero |

After a nonterminating decode, the cursor advances only if byte `$608` has
low two bits zero. Holds bypass this phase test. A marker decoded at another
phase keeps its cursor, waits ten visits, then can be read again and reload
ten. It does not guarantee a single ten-call pause.

In a supplied model where the tick byte increases by one between calls,
a high-bit token first decoded at phase 0/1/2/3 occupies **11/22/33/44 calls**
before the next token can be decoded. A closed-form token schedule agrees
with the instruction-style model for all stored streams and initial phases:

| Script | Phase 0 | Phase 1 | Phase 2 | Phase 3 |
| ---: | ---: | ---: | ---: | ---: |
| 0 | 356 | 367 | 378 | 389 |
| 1 | 400 | 411 | 422 | 433 |
| 2 | 300 | 311 | 322 | 333 |
| 3 | 96 | 107 | 118 | 129 |
| 4 | 120 | 131 | 142 | 153 |
| 5 | 72 | 83 | 94 | 105 |
| 6 | 120 | 131 | 142 | 153 |
| 7 | 344 | 355 | 366 | 377 |

These counts include the terminator visit. They count **model calls**, not
measured frames or seconds. A supplied tick stuck at phase 1, 2 or 3 never
admits cursor advancement. Arbitrary tick streams have no local completion
bound.

## The wake's wrapped-word gate

Every nonterminating visit decrements the wake countdown and tests `BPL`.
Incoming zero or `$8001..$FFFF` reloads five and advances the wake. Incoming
`$8000` becomes `$7FFF` and waits. This tests N after wrapped subtraction,
rather than comparing the old value with zero.

The initialized zero countdown advances immediately on the first
nonterminating visit, displaying wake frame 1. Later advances are six calls
apart: calls 1, 7, 13 and so on, including holds. All eight scripts begin
with `$FE`, so the first initialized visit sets hold 10, paints one body
row and paints wake frame 1, regardless of initial tick phase.
The wake frame increments as a word, then clears
if the signed new value is at least seven. Modulo-seven behavior applies to
ordinary frames 0–6; arbitrary words have the wider signed behavior in the
manifest. Checks cover **458,752 countdown/frame cases**, every incoming
wake-frame word, every hold word, and 4,096 token/phase/hold fixtures.

## Body, wake and restoration addresses

The handler samples `DisplayFramebufferPtr` into A1 once and supplies coarse
X, Y, stencil step 40 and ordinary composition mode to `BlitMaskedObject`.
That wrapper preserves general registers. The wake therefore reuses the
same base and X with Y increased by seven.

Normal body height is nine. Frame `$FE` selects frame zero for **one row**;
it still paints that row and the four-row wake. The normal combined extent
is eleven rows. The body call's last-draw address is saved before the wake
changes that shared field. The saved extended address remains the body
origin; the final last-draw field is the wake origin. All eight positions
are checked with both fixed display-base fixtures.

Outer service restoration precedes water painting and dispatch. Event seven
and a nonzero saved address admit cleanup. D6=11 goes to the body-first DBF
loop in `RestoreSceneryStrip`, copying **twelve rows**, four bytes in each
of four planes: **192 bytes**. This includes one row beyond the normal
combined paint extent. The saved address is then cleared.

The terminator does not restore by itself: direct entry only clears the
event. Ordinary outer ordering supplies preceding cleanup. The original
stencil base `$1A324` remains inside the final cleanup instruction's operand.

## Reproduction and limits

```sh
python3 tools/analyze-scenery-event-contracts.py \
  --image /path/to/unpacked-ikplus.bin \
  --source source/ikplus.asm --check
```

Without `--check`, the tool writes only its manifest. Image hash, instruction
spans, table bounds, literal anchors and new symbols are checked first.
Random values, tick samples and initial state are supplied inputs. Raw-token
checks do not dereference invalid body indexes. This audit does not render
artwork, emulate interrupt interleavings, or establish every arbitrary state
as reachable. Sprite/stencil composition retains its separate audit.
