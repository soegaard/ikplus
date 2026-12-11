# Title palettes: publication, fades and the help color program

R14 follows the complete title dispatcher, the component-fade helper and
the final help-color handler. The main distinction is **publication order**:
the dispatcher writes a palette before it consumes an advance request or
calls the selected stage. A stage's later changes affect the palette in
RAM; this local sequence publishes them on a subsequent service call.

The help program also has a consequential terminal case. Its last consumed
word, `$3000`, installs three rotation cycles, but advancing the cursor
reaches the limit. The next admitted call requests completion **before
processing those cycles**. The stored program executes 112 rotations for
`$EEEE` and 32 for `$4EEE`; it executes none for the final `$3000`.

The evidence is the preserved [assembly](../source/ikplus.asm),
[annotation fragment](../disassembly/annotations/title-palette-contracts.cnf),
[machine-readable manifest](title-palette-contracts.json) and
[reproducible analyzer](../tools/analyze-title-palette-contracts.py).
Addresses are Amiga runtime addresses; subtract `$600` for image offsets.
Ranges exclude their end. This is a local instruction and memory audit,
without a new emulator run, display capture or measured duration.

## WHAT THE PLAYER SEES

The logo, credits and introductory points approach a series of stored
palettes. Later, an eight-color window moves through the help panel's color
stream and occasionally rotates before consuming another word. The title's
foreground fighter preview has its own loop and counter; it is released
by a flag set by one palette-stage wrapper.

The counts below describe executed routine calls and memory changes. They
do not assign a refresh rate, visible duration or exact raster position to
the effects. The [frame-timing audit](frame-timing.md) describes the outer
service gates, and [title-presentation.md](title-presentation.md) supplies
the broader sequence. The separately audited production-card palette
rotation remains in [title-puzzle-contracts.md](title-puzzle-contracts.md).

## HOW THE DATA IS REPRESENTED

The current palette is sixteen big-endian words at `$2A5A..$2A7A`.
Entries 8–15 occupy `$2A6A..$2A7A`; the help handler copies and rotates
this entire upper half. A fade interprets the low twelve bits as three
four-bit components. It preserves the current word's high nibble and
ignores the target word's high nibble.

The help program stores complete color/control words. Its high nibble
encodes a rotation count, but the copy into the palette **does not remove
that nibble**. Rotation and palette publication also preserve the complete
words. The audit records those memory and register writes; it does not
simulate the display hardware's interpretation or the Copper's timing.

| State address | Width | Meaning in these routines |
| --- | --- | --- |
| `$94C` | Word | Freeze gate for the indirect stage call |
| `$95E` | Word | Fade pacing counter; masked to four bits inside the fade |
| `$960` | Word | Stage index |
| `$962` | Word | Advance request; any nonzero value is a request |
| `$964` | Word | Finished flag, tested only on one dispatcher branch |
| `$966` | Word | Stage-service counter |
| `$968/$96C` | Words | Foreground exit/history counters, retained by the local reset |
| `$96A` | Word | Fighter-preview release flag |
| `$96E` | Word | Help stream byte cursor |
| `$970/$972` | Words | Remaining help rotation cycles and steps |
| `$974` | Word | Help service delay, masked to four bits before decrement |

The audit pins fifteen table regions totaling **856 bytes**: twelve
32-byte palettes, the 33-pointer stage table, the sixteen-byte help lead-in,
and 324 stored stream bytes. The manifest gives each region's original
bytes, start/end addresses, element width, values and hash.

## 1. The local title reset retains several counters

`ResetTitleStageState` at `$2A7A` clears exactly four words:

- Stage index.
- Advance request.
- Finished flag.
- Preview-ready flag.

It then loads eight longwords from `TitleBlackPalette` and stores them in
`TitleCurrentPalette`. The loaded image contains a zero black palette,
but the routine performs a copy from memory, not an unconditional zero fill.
The model supplies nonzero black-table fixtures to verify that distinction.

This local reset leaves stage ticks, fade pacing, foreground counters and
all four help fields unchanged. Wider startup/session initialization can
establish those fields separately; this helper's name does not imply that
it clears all title state. It issues twelve modeled stores covering forty
distinct bytes. [`$2A7A..$2A98`](../source/ikplus.asm)

## 2. Dispatcher ordering and the conditional finished gate

`StepTitlePresentation` performs these operations in source order:

1. Increment the stage-service word, wrapping at sixteen bits.
2. Select the black palette when the **incoming** stage index is zero;
   otherwise select the current palette.
3. Publish eight longwords covering the sixteen color words.
4. If advance is nonzero, test finished. A nonzero finished word returns
   immediately with the advance request retained.
5. Otherwise consume a nonzero request: clear it, increment the index and
   clear the tick word.
6. Compute and test the stage-table offset.
7. If admitted, read the handler pointer, then test freeze, then call it
   only when freeze is zero.

The finished flag is therefore **not an unconditional entry guard**. With
advance zero, the dispatcher proceeds to index selection even when finished
is nonzero. Ordinary progression has already reached the rejecting index
32, so this raw-state distinction does not demonstrate an observed title
failure. [`$2A98..$2B02`](../source/ikplus.asm)

Palette selection precedes index advancement. For example, a call entering
with stage zero and a request publishes the black table, advances to stage
one and can call stage one's handler. A supplied handler mutation does not
retroactively change the already recorded publication. The analyzer checks
this with a two-call sequence that changes the RAM palette in the supplied
callee, then observes it in the next publication.

The wrapper `ServiceTitleVBlank` first publishes the black table itself,
then calls this dispatcher. Its complete local path therefore contains two
sets of palette stores. No conclusion about how much of either set is
visible on screen follows solely from their instruction order.
[`$120C..$1228`](../source/ikplus.asm)

### The index test operates on a shifted word

The literal operations are:

```text
offset_word = (stage_word * 4) & $FFFF
admit when signed16(offset_word) < $0080
pointer address = $2B02 + signed16(offset_word)
```

Normal stages 0–31 select the first 32 slots. Index 32 fails the comparison
and sets finished; the physical slot 32 is not read on that progression.
Raw words behave differently because the shift wraps and the comparison is
signed:

| Classification among all 65,536 stage words | Count |
| --- | ---: |
| Offset selects one of the ordinary 32 slots | 128 |
| Signed negative offset addresses before the table | 32,768 |
| Nonnegative offset fails the `$80` limit | 32,640 |

The four words `$0000/$4000/$8000/$C000`, for example, all produce offset
zero. Only the first selects the black palette in the earlier index test.
The exhaustive raw-word model stops before an arbitrary pointer load; it
does not execute unknown targets. Freeze is tested **after** pointer loading
and does not provide an address bounds check. [`$2AD4..$2AFE`](../source/ikplus.asm)

## 3. Fade pacing uses a signed interval

The fade clears D5.W, increments the pacing word, masks it to 0–15 and
compares that value with signed D0.W. An admitted pass clears the pacing
word again. A rejected pass returns without visiting palette entries.

| Supplied D0.W interval | Local behavior |
| --- | --- |
| `$0001..$000F` | Admit when the masked counter reaches or exceeds the interval |
| `$0000` | Admit on every executed call |
| `$8000..$FFFF` | Negative signed interval; admit on every executed call |
| `$0010..$7FFF` | No masked counter value can admit a pass |

The real wrappers supply intervals one through five. Starting from pacing
zero, an interval of five admits every fifth call. An arbitrary incoming
counter can alter the initial wait: incrementing `$000F`, for instance,
wraps the masked value to zero. This helper has no independent elapsed-time
measurement or once-per-hardware-tick latch. [`$5720..$573A`](../source/ikplus.asm)

### Component movement and completion

For each of sixteen words, the helper visits blue, green and red in that
order. Each component moves one unit toward the corresponding target nibble.
Only a differing component causes a word store; several stores can therefore
target the same color during one pass. The adjustment cannot borrow or carry
out of the selected nibble when it moves toward an in-range target.

D5.B is set whenever any component changes, including a change that just
reached its target. A pass sets the advance request only when **no component
needed a change**. If the largest initial component distance is `M`, completion
requires `M+1` admitted passes. A palette already equal in all low RGB bits
requires one admitted pass. Different high nibbles do not delay completion.
[`$5742..$578C`](../source/ikplus.asm)

The helper does not clear an incoming advance request. Gated and changing
passes retain it; only the unchanged-pass path writes one. This matters to
the preview wrapper, which tests the request after the helper returns and
sets preview-ready for **any** nonzero request. The normal dispatcher consumes
the old request before entering a new stage. A supplied stale request can
release the wrapper even on a gated fade visit; that is a local contract,
not a claimed normal-play defect. [`$4FB2..$4FD0`](../source/ikplus.asm)

| Wrapper | Target palette | Interval | Additional local action |
| --- | --- | ---: | --- |
| `$4E56` | `$4E36`, particle accent | 4 | Render particles after the fade, including its completion visit |
| `$4E8A` | `$4E6A`, particle black | 5 | Render particles after the fade, including its completion visit |
| `$4F22` | `$4F02`, logo 1 | 1 | Return |
| `$4F52` | `$4F32`, logo 2 | 1 | Return |
| `$4F82` | `$4F62`, logo 3 | 1 | Return |
| `$4FB2` | `$4F92`, preview | 2 | Test advance and potentially release the preview |
| `$5002` | `$4FE2`, red credits | 3 | Return |
| `$5032` | `$5012`, hidden credits | 3 | Return |
| `$5094` | `$4F62`, logo 3 reused | 3 | Return |

The 27 complete wrapper timelines use each actual wrapper with three
starting palettes. They verify final RGB values, retained current high
nibbles, the additional unchanged pass, and the particle/render or preview
actions following the helper.

## 4. Hold stages and help-state preparation

The holds at `$4FD0`, `$5082` and `$5104` use signed thresholds 300, 50 and
20 respectively. They set advance to one on every admitted call. They do
not increment ticks themselves, clear advance on entry or use a one-shot
latch. High-bit tick words are negative and fail these positive thresholds.

`TitleStagePrepareHelpColors` at `$50A4` also waits for signed ticks at least
50. It then sets advance and clears cursor, cycles and steps. **It retains
the delay word.** Preparing a zero stream cursor therefore does not guarantee
one particular initial help-update delay. These results cover all 65,536
tick words for each of the four entries. [`$50A4..$50C2`](../source/ikplus.asm)

## 5. The help delay is masked before it is decremented

Every help call first stores `delay & 15`, then decrements that word.
Only an incoming low nibble of one produces zero and reaches an update.
An admitted update resets delay to three before any cursor or cycle test.

| Incoming delay low nibble | Calls to first admitted update |
| ---: | ---: |
| 0 | 16 |
| 1 | 1 |
| 2 | 2 |
| 3 | 3 |
| 15 | 15 |

In particular, zero becomes `$FFFF` after subtraction. On the next call it
is masked back to fifteen before decrementing. The recurring wait after an
admitted update is three calls. This description preserves the original
word operations; it does not replace them with a saturating countdown.
[`$58E0..$58F4`](../source/ikplus.asm)

## 6. Cursor limit, whole-word rotation and sliding windows

After resetting the admitted delay, the handler compares the cursor as a
signed word with `$0134` (308). A value at least 308 sets advance and returns.
This happens before inspecting cycles. Negative raw cursor words pass this
test, but are outside initialized stream progression.

If cycles are nonzero, the handler rotates all eight upper palette words
left: old entries 9–15 become entries 8–14, and old entry 8 becomes entry 15.
It then decrements steps. Only a new zero step count decrements cycles.
If cycles remain, steps reloads eight; if the final cycle expires, steps
remains zero. Raw steps zero wraps to `$FFFF`, so it does not immediately
retire a cycle. The comparisons test zero, not positivity.
[`$5912..$5940`](../source/ikplus.asm)

If cycles are zero, the handler reads the old cursor into D0.W, increments
the stored cursor by two, and loads sixteen bytes using the **old** value:

```text
window starts at $579C + signed16(old_cursor) - 14
window contains eight words, ending at the current stream word
```

The four loaded longwords replace entries 8–15. A separate word read at the
current token extracts its high nibble into D0; a nonzero nibble sets cycles
and loads steps with eight. Masking D0 does not alter the copied palette.
A zero command leaves the existing step word unchanged.
[`$5940..$5974`](../source/ikplus.asm)

The first normal window starts at `$578E`, using seven lead-in zero words
and the first stream word. The stored lead-in also contains one earlier
zero word at `$578C`, outside that first window.

## 7. The terminal command is loaded but never rotated

The stream physically occupies `$579C..$58E0`: 162 words. Normal even cursors
consume 154 words, through `$58CE`, then reach byte cursor `$134`. Eight
trailing zero words at `$58D0..$58E0` are outside ordinary consumption.
Completion follows the cursor comparison, not a search for a sentinel word.

| Token address | Word index / byte cursor | Stored word | Installed cycles | Executed rotations in initialized progression |
| --- | --- | --- | ---: | ---: |
| `$584A` | 87 / `$AE` | `$EEEE` | 14 | 112 |
| `$584C` | 88 / `$B0` | `$4EEE` | 4 | 32 |
| `$58CE` | 153 / `$132` | `$3000` | 3 | **0** |

Loading `$3000` advances the cursor from `$132` to `$134`, copies an upper
window of seven zero words followed by `$3000`, and stores cycles three /
steps eight. The next admitted update hits the cursor limit first, sets
advance and preserves those cycle/step values. The expected 24 rotations
are therefore never entered on this initialized path.

The complete program makes **154 window updates, 144 rotation updates and
one completion update**. For initial delay low nibble `d`, its request occurs
after `(d if d != 0 else 16) + 894` supplied handler calls: 895–910 calls.
Those counts assume no concurrent writes and a call every modeled visit.

A separate integration sequence begins at dispatcher stage 31 with zero
help state and no freeze. It executes 910 complete help calls and then one
more dispatcher call. That last call consumes advance, selects index 32,
sets finished and makes no indirect call. It publishes the last RAM palette
before doing so. This is **911 supplied dispatcher calls**, without assigning
an elapsed duration or claiming the entire preceding title ran under the
same conditions.

## Registers and calling boundaries

| Entry/path | Established register behavior |
| --- | --- |
| Reset | D0–D7 receive the eight copied longwords; A0–A6 and X survive; NZVC is `0100` |
| Dispatcher prefix | D0–D7 receive the published palette; offset selection replaces D0.W; a pointer load replaces A0 before freeze testing; callee changes are additional |
| Fade, admitted | High halves of all D registers survive; D4 survives; A0/A1 advance 32 bytes; A2–A6 survive; D2.W=`$F000`, D3.W=`$1000`, D6.W=D7.W=`$FFFF` |
| Fade marker | D5.W is zero for no change or `$00FF` after any changed component |
| Fade, gated | D5.W clears and D1.W receives the masked counter; A0/A1 retain input |
| Help, delay-only | All general registers retain input; delay and flags change |
| Help, window | D4–D7 receive four full longwords; A0 becomes `$579C`; D0.W is used for cursor/token/command |
| Help, rotation | `MOVEM.W` sign-extends seven loaded words into D1–D7; `MOVE.W` preserves D0's high half |
| Holds/preparation | General registers and X survive; output condition flags depend on the selected path |

Complete fixtures compare all modeled D0–D7/A0–A6 values and XNZVC, in
addition to memory and ordered writes. The local interpreter represents
`JSR`/`RTS` as balanced returns and does not simulate physical stack traffic.
Indirect handlers and the external particle painter are explicit boundaries;
ordinary dispatcher fixtures give them an inert supplied effect. The separate
publication and help-integration sequences state their supplied callee effects.

## Reproduction, coverage and limits

```sh
python3 tools/analyze-title-palette-contracts.py \
  --image /path/to/unpacked-ikplus.bin \
  --source source/ikplus.asm --check
```

The checker pins seven complete primary spans, **125 instructions / 506
bytes**, and nine support spans, **40 instructions / 164 bytes**. Source
mnemonics, opcode bytes and every instruction boundary must match the
independent byte decoder. Added or displaced interior instruction rows fail.
The new fragment adds **39 labels: 31 internal instruction locations and
eight data addresses**, with no CODE or PTRS declarations.

| Bounded check | Coverage |
| --- | ---: |
| Reset initial-state fixtures | 256 |
| Raw stage-index words | 65,536 |
| Complete dispatcher/wrapper cases | 486 |
| Fade-counter / interval word domains | 65,536 each |
| Component comparisons | 1,536 |
| Complete varied-palette fade cases | 96 |
| Complete actual-wrapper fade timelines | 27 |
| Help delay / cursor-prefix / step-word domains | 65,536 each |
| Nonzero help cycle words | 65,535 |
| Complete help entries / complete stream timelines | 2,064 / 16 |
| Signed hold/preparation tick cases | 262,144 |
| Complete hold register/write cases | 24 |
| Integrated dispatcher/help sequence | 911 calls |

These are explicitly separated domains, not all combinations of all title
state. The fade counter sweep uses counter bits 4–7 as its interval;
the interval sweep uses incoming counter six. Component fixtures cover every
16×16 source/target nibble pair in each channel under two outside-bit patterns.
Raw index and cursor prefixes stop before arbitrary dereferences. Full-entry
negative cursor cases use rotation mode; odd or unknown-memory stream loads
are outside the tested entry contract.

The rotation-counter sweeps enter the literal counter stages after an
assumed rotation: all step words use cycles two, and all nonzero cycle words
use an exhausted step count. The complete-handler cases separately verify
the mode gates, rotation writes and their ordering around those stages.

Whole-image equality establishes byte preservation. The local models and
independent source checks establish the stated arithmetic, memory changes
and ordering. They do not prove live timing, hardware-visible palette samples,
arbitrary corrupted-state safety or ordinary reachability of every raw-word
fixture.
