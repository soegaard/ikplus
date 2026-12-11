# Human control and fighter animation contracts (R9)

Human input does not directly replace a fighter's active move. The translator
selects a request through four maps; the animation interpreter separately
decides whether to retain, hold, cancel, reverse or replace the current
sequence. The original byte widths, retained latches and order of these
tests are part of that behavior.

R9 adds exact contracts to the broad R2 description in
[fighting-engine.md](fighting-engine.md). The most useful refinements are:

* Context-map selection has a specific other-slot threat gate and an ordered
  fallback test against fighter 2. It does not simply choose the nearest
  threatening opponent.
* Eleven nominal moves have reversible frames, but only two can load an
  earlier pose through the normal reversal path. Most cancel immediately
  after decrementing below their first entry.
* Forced setup stores a byte move ID but indexes its start with **D0.W**.
  Two existing presentation loops also retain a blank-pose value as the
  next forced-move argument, producing move `$57` in their later slots.
* Movement builds wrapped byte extents, corrects them using actual facing,
  and finally maps X≥208 to 16. Reversal changes the extent-building path
  without changing which facing controls the corrections.

The primary evidence is [ikplus.asm](../source/ikplus.asm), with exact
instruction addresses below. New names/comments are in
[fighter-control-contracts.cnf](../disassembly/annotations/fighter-control-contracts.cnf).
The fragment adds 24 labels and no CODE ranges. The
[machine-readable audit](fighter-control-contracts.json) and
[enumerator](../tools/analyze-fighter-control-contracts.py) preserve raw
tables/opcodes and distinguish nominal inputs from artificial byte-domain
examples. R6's separate [AI overlap analysis](ai-table-contracts.md) remains
the source for out-of-range AI-generated requests; it is not repeated here.

## 1. Human requests: gates before the four maps

`TranslatePlayerJoystickCommands` (`$6D24`) clears the low words of
D0/D1/D2/D7, then visits player-numbered slots **0 and 1**. A zero
`HumanControlledFighters[slot]` skips that slot without changing its request.
For an enabled slot, game mode 3 writes request zero and bypasses the maps
(`$6D38..$6D48`). That zero does not clear `FighterLastNonzeroRequests`.

Other modes copy the sampled joystick byte into shared scratch `$84A`.
The sampler normally supplies a five-bit index, but **the translator itself
does not mask the index with 31**. The `MOVE.B` into a word whose high byte
remains zero permits a raw byte index 0..255; the four stored maps contain
only 32 entries each. The initialized sampler contract and the lookup's
lack of a local bound check should not be confused.

### Exact context-map decision

The following tests occur in order (`$6D58..$6DC2`):

1. If this slot's `FighterPoseHoldCounters` byte is nonzero, use the ordinary
   map immediately.
2. Let `other = inputSlot XOR 1`. Require that other slot's threat byte at
   `$817+other` be nonzero. Its human-control flag is **not** tested here;
   this means the other player-numbered slot, not necessarily another human.
3. Classify the pair **other → inputSlot**. The table at `$6E64` accepts
   geometry values 1 and 6 as facing each other.
4. If that facing test succeeds, require its quarter-distance to be below
   8. A failed distance test selects the ordinary map and **does not test
   fighter 2**.
5. Only when the first facing test fails, classify **inputSlot → fighter 2**.
   Require the same facing test and quarter-distance below 8 to use context.

`ClassifyFighterPairGeometry` forms facing-dependent reference positions
using byte X+12 or X+28, subtracts the reference bytes with wrapping, takes
the magnitude of that signed byte and shifts it right two. Thus the tested
quarter-distance is 0..32, and `<8` admits wrapped reference separations of
0..31 coarse units. This is not a test of sprite-edge distance or a contact
bitmap. The second pair is still gated by the threat byte from step 2;
the translator does not fetch a new threat byte from fighter 2.

The context path chooses its normal/mirrored map using **current facing
alone**. The ordinary path instead tests **facing XOR
`FighterTurnInputFlags`** (`$6DD0/$6E0E`). Consequently a remembered scripted
turn affects ordinary input translation but not the context branch.

### What changes between the maps

The stored maps are `$6E6C` normal, `$6E8C` mirrored, `$6EAC` context normal
and `$6ECC` context mirrored. These are the only entries whose move values
change when context is selected for the same facing:

| Facing | Joystick index | Ordinary move | Context move |
| ---: | --- | --- | --- |
| 0 | `$0A` | `$08` | `$14` |
| 0 | `$0B` | `$07` | `$14` |
| 0 | `$19` | `$0E` | `$06` |
| 0 | `$1A` | `$10` | `$14` |
| 0 | `$1B` | `$0F` | `$14` |
| 1 | `$06` | `$08` | `$14` |
| 1 | `$07` | `$07` | `$14` |
| 1 | `$15` | `$0E` | `$06` |
| 1 | `$16` | `$10` | `$14` |
| 1 | `$17` | `$0F` | `$14` |

Across all four maps the request domain is `$00..$10` plus `$14`. These are
numeric move IDs; the audit assigns no new attack names. Every mapped
result, including zero, is stored at `$7F3+slot`. A nonzero result also
updates `$820+slot` (`$6E2E..$6E3E`). The shared scratch is not renamed as
an input-only field because HUD code also uses it.

## 2. Slot order and entry contracts

`UpdateAllFighters` (`$777E`) calls the translator once, stores exclusive
slot limit 3 in the newly named `FighterUpdateSlotLimit` (`$8FB`), and
starts at slot 0. `UpdateFightersOneAndTwo` (`$7772`) starts at slot 1 and
skips translation. Both run computer control before animation for each
slot, then increment `CurrentFighterSlot`. Their nominal return leaves
that byte at **3**, not at the final processed slot 2.

This order lets later fighters observe the already updated state of earlier
fighters. The frame is drawn later. These are shared RAM arrays, not
independent register objects whose updates are committed simultaneously.
The control/AI selection itself remains documented in
[fighter-ai.md](fighter-ai.md).

| Entry | Input contract | Important effects or retained state |
| --- | --- | --- |
| `$97B0`, `SelectRequestedFighterMove` | `D2.W` selects the request/setup slot. Its zero-request idle path separately uses `CurrentFighterSlot` for the counter. | Clears D0.W/D1.W before reading the request; the ordinary calls align the two slot selectors. |
| `$9830`, `ForceFighterMove` | `D2.W` is the slot; D0.B is the stored ID, but D0.W is the start-table index. | Writes active move and idle counter; it does not write the request or immediately load a new visible pose. |
| `$9844`, `InitializeFighterMoveCursors` | `D1.W` supplies the signed word index; D2.W selects the slot. | Reads a start byte, sets current/next cursors, sets the held-since-start latch and clears selected animation latches. |
| `$98F8`, `UpdateFighterAnimation` | Loads zero-extended `CurrentFighterSlot` into D2.W. | No local clamp restricts the slot to 0..2. Normal callers establish that domain. |
| `$9CC6`, `ApplyFighterFrameDisplacement` | D2.W selects the slot; it loads cursor and facing. | Calls the shared directed path with Z established by the facing load. |
| `$9CD8`, `ApplyDirectedFighterDisplacement` | D2.W is the slot, D1.W the stream index, and **incoming Z** chooses the arithmetic path. | It branches immediately without retesting D0; reverse playback supplies Z from facing XOR reverse. |

These helpers use scratch registers and shared memory rather than a common
preserve-all convention. In particular, callers must not assume that
`ForceFighterMove` returns the original move in D0: its low byte has become
the start-table byte by `$984A`.

## 3. Setup, idle variation and a retained `$57` argument

The ordinary request entry clears D0.W and D1.W, reads the request into
D0.B, and handles a nonzero value by storing it into both active move and
idle counter (`$97B6..$97BE`, `$9832..$9842`). The idle counter is therefore
not universally reset to zero when a move begins.

For a zero request, `$97CA` increments the counter selected by
`CurrentFighterSlot`, modulo 256. A negative byte result enters a random
gate: `(random & $7F) < 8` selects variation `$20`. This describes accepted
values, not a uniform-probability claim. A wrap from `$FF` to zero does not
enter that negative-result gate.

On the nonnegative path, a separate shortcut is available only when the
zero-extended packed-BCD round byte is below 5 and the first recent-key byte
is `$14` (`$97D2..$97EA`). Otherwise move zero is selected. Starting variation
`$20` takes another random byte and seeds the idle counter with
`(random & 63)+1`, giving 1..64 (`$980A..$982A`). The random service's
actual address and timing contracts are in [random-service.md](random-service.md).

Move zero has two stored entries, but the forward interpreter explicitly
reselects whenever active move is zero **before** the end test
(`$9A3E..$9A46`). Under that ordinary path, its cursor is reinitialized to
zero each update; the second stored idle entry is not reached by simply
advancing from the first.

### What cursor initialization clears

The initializer sets current and next cursor to the selected start and
sets `FighterMoveHeldFlags=1`. It clears reverse, reversible, hold counter,
turn-input, current flags, previous flags and recovery. It does **not**
clear the requested move, visible pose, facing, X, hit class or
`FighterThreatPhaseFlags`. Retained threat bytes are already relevant to
the R6 AI audit; they also matter when reading the human context gate.
See [ai-table-contracts.md](ai-table-contracts.md#8-retained-threat-flags-and-the-2627-qualification).

### The forced-move argument is wider than the stored ID

`ForceFighterMove` stores D0.B, then `$9842` performs `MOVE.W D0,D1`.
The indexed read at `$984A` therefore uses:

```text
start_address = $9E0A + sign_extend_16(D0.W)
```

An ordinary byte ID needs a zero high byte in D0.W. For example, D0.W
`$0100` stores active byte zero but reads a start from `$9F0A`, not `$9E0A`.
This is an argument-contract illustration, not evidence that this bad
upper byte occurs on a demonstrated game path.

The reviewed bonus reaction callers do establish the needed high byte.
The ordinary frame-publishing tail returns D0.W as the low nibble **last
sampled** by `DrawRoundTime`: `$6C00` masks the word, the HUD glyph painter
preserves D0, and belt-rank selection saves/restores it. An interrupt can
change the timer memory afterward, so the contract is not equality to a
later memory read. The ball frame tail preserves that word; the bomb
frame's subsequent pose-sound service clears D0.W and retains a zero high
byte through its reviewed paths. See [frame-timing.md](frame-timing.md).

### Two real setup loops pass move `$57`

Title setup clears D0.W once at `$25BE`, then loops through slots 2,1,0.
After the forced-move call at `$25DA`, it loads D0.B with `$57` to write the
blank pose, and loops without clearing D0 again. High-score browser setup
at `$A330..$A360` has the same pattern. Both produce:

| Slot order | Forced active move | Idle counter | Current/next cursor | Requested move | Caller-written visible pose |
| ---: | --- | --- | --- | --- | --- |
| 2 | `$00` | `$00` | `$00` | `$00` | `$57` |
| 1 | `$57` | `$57` | `$17` | `$00` | `$57` |
| 0 | `$57` | `$57` | `$17` | `$00` | `$57` |

The move-`$57` start read is `$9E61=$17`, inside the pose stream. Its later
end read is `$9E62=$05`. Thus this is an actual setup path outside the
nominal 41-move table, distinct from the R6 AI overlap. If an ordinary
animation update reaches its end test with that state, cursor 23 is already
at or beyond end 5 and the code reselects a request. Controller activity,
the idle shortcut and later presentation scripting remain separate; this
audit does not claim an observed faulty animation or replace the retained
values with an assumed all-zero initialization.

## 4. Recovery, request normalization and forward-frame order

Mode 6 jumps directly to forward cursor handling at `$990E`. It bypasses
recovery, normalization, changed-request checks and reversal dispatch, but
still loads forward frame data and executes its general side effects.

For other modes, a set recovery latch first tests the per-slot hit timer
at `$8BE`. Any nonzero timer returns immediately. With that timer zero:

| Controller | Proceed condition | Following move |
| --- | --- | --- |
| Human | Requested move is nonzero **or** recovery wait at `$698` is zero. | Old pose `$27` selects `$23`; `$2B` selects `$24`; any other pose selects `$25`. |
| Computer | Zero-extended recovery wait is **at or below** the difficulty threshold. | Same pose-based selection. |

The six thresholds are 125,100,75,50,25,0. Equality is accepted explicitly
at `$9952`; the subsequent `BGE` rejects only the greater values. Difficulty
is used as a byte index without a local six-entry bound check. A chosen
follow-up clears request and hit class, calls forced setup, and returns
before loading its first new pose (`$997A..$9992`). The old pose can remain
in RAM until the next animation call.

Recovery's human/computer split tests the raw control byte for nonzero/zero
at `$9930`; the normalization described below has not yet run.

Only after bypassing recovery does `$99B2` mask both facing and
human-control bytes with 1 **in RAM**. A nonzero byte such as 2 is therefore
not treated like 1 here: it becomes zero. The earlier translator had tested
the human flag for nonzero. Normal game initialization uses 0/1, but these
different tests matter to the routine contract.

For a human, request≠active clears `FighterMoveHeldFlags`. A later equal
request does not set it back to 1. If that latch is zero and the retained
reversible mask is nonzero, the reverse latch is set. Any already set
reverse latch continues into the reverse path regardless of whether the
request has returned to the active move (`$99D6..$9A26`). A new setup or
the explicit held-pose release path clears it.

Otherwise, forward processing copies next cursor to current. Active move
zero is reselected; any cursor≥the active move's exclusive end also
reselects. The nominal 42 boundary bytes are strictly increasing and end
at 243, so each of the 41 nominal intervals is nonempty. Unchecked move
indices outside that domain can have different properties, as the `$57`
example and the separate AI guide demonstrate.

### What a forward load commits before deciding to hold or switch

At `$9A74..$9ACE`, the interpreter loads the pose, copies old current flags
to previous flags, installs new current flags, and updates reversible and
threat fields with masks `$04` and `$40`. Those writes happen before the
human hold/transition decisions. A computer-controlled slot, or any slot
in mode 6, proceeds directly to the general side-effect block.

For a human outside mode 6:

* A frame with `$08` and request=active enters `HoldFighterPose`.
* If the request differs and the hold counter is nonzero, the explicit
  release path clears hold/reverse/reversible state, sets next=current+1
  modulo 256, and re-enters request processing **within the same call**.
* Other paths inspect transition bit `$10` and the held-since-start latch.

The held-pose match is a direct comparison of current request and active
move; it is not a test of the held-since-start latch. These two meanings of
“held” must remain separate.

## 5. Holding, transitions and frame side effects

The first held visit applies the frame displacement; later held visits do
not repeat it (`$9B50..$9B58`). The counter increments while its
zero-extended value is below 120. A byte already greater than 120 is left
unchanged; the comparison is not a general saturation rewrite to 120.
The hold path returns before turn, draw-priority and recovery side effects,
although the pose and flag-derived fields were already loaded.

A mid-sequence transition needs frame `$10` **and** a cleared
held-since-start latch. Move `$03` may transition even when the new request
is zero. Move `$07` may do so too, but first adds −3 for facing zero or +3
for nonzero facing, using byte arithmetic (`$9BC4..$9BE0`). Other moves
require a nonzero requested move. A request that becomes zero therefore
does not interrupt every sequence at every `$10` frame.

When the general side-effect block executes, its order is:

| Order | Flag/effect | Address |
| ---: | --- | --- |
| 1 | `$02` XORs facing with 1 and sets the turn-input latch to 1. | `$9BE6..$9C04` |
| 2 | `$01` sets the foreground selector for nominal slots 0/1; slot 2 does not change it. | `$9C0A..$9C22` |
| 3 | `$20` sets recovery and clears the slot's hit-burst enable byte. | `$9C26..$9C44` |
| 4 | Apply displacement using the **new facing** if this frame turned. | `$9C48` |
| 5 | Store next=current+1 modulo 256. | `$9C4E..$9C5C` |

Setting recovery does not skip this same call's displacement or next-cursor
store. Likewise, reversal is not implemented by replaying these side
effects backward.

## 6. How much of a nominal move can reverse?

The thirteen reversible entries belong to eleven moves:

| Move IDs | Position of their `$04` entries | Result when reversal starts there |
| --- | --- | --- |
| `$01,$02,$04,$05,$06,$09,$0A,$0B,$0C` | First entry only. | Decrement falls below start; immediately reselect a move. |
| `$0D` | Stream indices 64 and 65. | At 64, reselect immediately. At 65, load index 64, then the following reverse update crosses below start. |
| `$10` | Stream indices 88 and 89. | At 88, reselect immediately. At 89, load index 88, then cross below start on the following reverse update. |

Consequently the normal forward-derived reversal path can load only two
previous-pose indices: **64 and 88**, with at most one previous-pose load
before reselection. This is a bounded result for nominal streams and
ordinary human control. It excludes externally altered fields, unusual
presentation state and the R6 aliased AI intervals.

The reverse loader decrements the current cursor, loads that earlier pose
and uses its delta with direction selected by **facing XOR reverse**
(`$9C62..$9CC4`). It retains current/previous flags, threat, reversible mask,
next cursor and any facing change already applied by a forward frame.
Move `$0D`'s second entry has flags `$46`; its turn has already occurred
before reversal. Loading index 64 does not undo that turn.

Nor is reverse movement necessarily an exact inverse of the preceding
position change: it uses the **earlier entry's** delta and reruns the edge
logic. Two bounded traces from the original rows illustrate this:

| Sequence and initial state | Forward first entry | Forward second entry | One reverse entry |
| --- | --- | --- | --- |
| Move `$0D`, X=134, facing=1 | Index 64: X=134, facing=1 | Index 65 turns to facing 0 and clamps X to 154 | Index 64 retains facing 0; its zero delta still leads to an edge correction, X=151. |
| Move `$10`, X=154, facing=0 | Index 88 clamps X=154 | Index 89 clamps X=146 | Index 88 gives X=154 through its direction-dependent extent test and actual-facing correction. |

These are instruction/table models, not recorded gameplay observations.

## 7. Exact displacement and edge arithmetic

Let `x` be the stored X byte, `d` the frame delta byte and `w` the pose-span
byte. Define `u8(v)=v modulo 256`. In forward playback, incoming Z comes
from facing; in reverse, from facing XOR reverse.

| Directed path | New anchor byte | Left extent byte | Right extent byte |
| --- | --- | --- | --- |
| Z=1, add path | `x1=u8(x+d)` | `L=x1` | `R=u8(x1+w)` |
| Z=0, subtract path | `x1=u8(x-d)` | `L=u8(R-w)` | `R=u8(x1+40)` |

The byte delta is two's complement, but addition/subtraction modulo 256
also handles its raw byte representation exactly. The code then compares
**zero-extended** L/R words, in this order:

1. If `L<=17`, take the left correction and skip the right test.
2. Otherwise, if `R>174`, take the right correction.
3. Finally, if the resulting unsigned X byte is at least 208, write 16.

The corrections reload **actual stored facing**, independently of the
directed path chosen above:

| Correction | Facing zero | Facing nonzero |
| --- | --- | --- |
| Left | X=17 | X=`max(u8(17+w)-40,0)` |
| Right | X=`u8(174-w)` | X=134 |

The mirrored-left expression is deliberately mixed-width: add span to 17
as a **byte**, subtract 40 as a **word**, then replace a negative word with
zero (`$9D80..$9D9E`). The final wrap fallback is **16**, not 17, and no
second edge pass follows it.

For example, X=0, delta=2, span=20, facing=1 in forward motion yields
wrapped anchor 254, R=38 and L=18. Both extent tests pass, then the final
X≥208 rule writes 16. A signed-coordinate clamp would not reproduce that
sequence. Conversely, reversal can choose the add-path extents for actual
facing 1 while its corrections still use mirrored-facing formulas.

The model exhausts all 256 input X bytes, both facings, both direction
states and all 243 nominal stream rows: **248,832 cases**. This verifies
the bounded arithmetic transcription and records its outputs; it does
not assert that every such row/reverse/position combination occurs in play.
The separate 6,656 reversal-prefix cases use only the thirteen nominal
reversible entries and execute their preceding forward rows first.

## 8. Unusual-state boundaries are not general guards

### Forward pose clamping is signed; reverse loading is unclamped

The forward loader compares the pose **byte** with `$57` using signed
`BLE` (`$9A86/$9A8A`). Values `$58..$7F` become `$57`; values `$80..$FF`
are negative under that comparison and pass through unchanged. Exactly
40 byte inputs are changed. The nominal 243 entries contain pose IDs
0..69, so they do not exercise either exceptional range.

Reverse loading at `$9CA0` has no equivalent clamp. Also, the pose-span
table contains 80 entries, so even the forward clamp target `$57` (87)
is beyond that table: its span read at `$98F9` would see the loaded byte
`$40` inside the following `CLR.W D0` instruction. The code does not provide
a complete pose-ID validation mechanism. This is an exact potential access
under unusual input, not a claim that nominal fighting reads that span.

### A zero cursor wraps before the reverse start comparison

Reverse decrements a byte, then compares zero-extended words. An artificial
reverse entry with active move zero and cursor zero therefore produces
cursor 255, which is not below start zero. The loaded-image accesses would
be:

| Read | Address | Stored byte |
| --- | --- | --- |
| Pose stream +255 | `$9F33` | `$FB`, a byte in the X-delta stream. |
| Delta stream +255 | `$A027` | `$10`, a byte in the flag stream. |
| Span table +pose `$FB` | `$999D` | `$30`, inside interpreter code. |

Nominal move zero has no reversible flag, and all nominal reversible move
starts are at least 2. The initialized reversal analysis therefore excludes
this underflow case. Its purpose is to state the true byte/word boundary,
not to invent a reachable crash or silently add a guard.

## 9. Reproduction and preserved scope

From the project root:

```bash
python3 tools/analyze-fighter-control-contracts.py /path/to/reference-r2.bin
python3 tools/analyze-fighter-control-contracts.py /path/to/reference-r2.bin --check
```

The tool requires the known 362,496-byte image at origin `$600`, SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.
It checks every instruction byte in four contiguous scoped code ranges:
`$6D24..$6E5E`, `$7772..$77AA`, `$97B0..$98A2` and `$98F8..$9E0A`.
These contain **484 instructions / 1,910 bytes**, supplemented by 41
supporting instruction anchors. Thirteen tables contain 1,002 extracted
bytes, including the already formatted 41-move streams.

The manifest records 256 mapped-input cases, 17,424 context-predicate cases,
16 request-latch cases, 248,832 displacement cases, 6,656 nominal reversal
prefix cases, all 256 forward-pose clamp inputs and 1,536 computer recovery
wait cases. Context-predicate combinations are deliberately independent
boolean/distance inputs, not a claim that all combinations describe a
simultaneous physical arrangement of three fighters. Movement and reversal
domains are likewise stated separately from global runtime reachability.

The new names identify existing branches and RAM, not newly discovered
public subroutines. No instructions, control flow, original tables or
executable/data boundaries were changed. The reconstruction keeps both the
normal contracts and the unusual retained-value paths available for review.
