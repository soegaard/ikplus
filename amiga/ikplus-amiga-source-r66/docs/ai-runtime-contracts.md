# Computer AI runtime contracts (R11)

The computer controller's **branch order, operand widths and random-call
order** are part of its behavior. R11 makes those contracts explicit around
round setup, opponent choice, threat response, proactive selection and the
bounded-index helper. It preserves the existing table bytes and the unusual
move `$28` overlap established in [the R6 audit](ai-table-contracts.md).

The most useful refinements are:

* Both response gates draw a random byte **before** testing the response
  selector's sign. A negative response selector still consumes that draw.
  The initiative gate tests its selector **before** drawing; a negative
  initiative selector returns without that draw.
* Only the no-threat or hold-at-least-four route tests the idle counter.
  Distant threats, negative response classes and failed general responses
  enter the initiative gate directly, even with an idle counter of 48 or more.
* Opponent choice uses a signed byte point comparison. Its hit-target remap
  can return the acting fighter, and it does not test the replacement again.
* The random-index helper restores D0.L, then returns condition codes from
  that restored longword. An accepted index of zero does not establish Z=1.
* Clearing the one-shot request happens after initialization. A zero request
  can initialize idle variation `$20`, so the requested byte and the resulting
  active move need not be equal.

The primary evidence is the [single assembly listing](../source/ikplus.asm).
The maintained [annotation fragment](../disassembly/annotations/ai-runtime-contracts.cnf)
adds **17 internal instruction-stage names**, eight banner locations and no
CODE or PTRS ranges. The [machine-readable audit](ai-runtime-contracts.json)
is reproduced by [analyze-ai-runtime-contracts.py](../tools/analyze-ai-runtime-contracts.py).
Runtime addresses assume origin `$600`; range ends below are exclusive.

## WHAT THE PLAYER SEES

Computer fighters choose opponents and numeric animation requests. Depending
on the selected target's state, direction and separation, a controller visit
can retain the current action, choose a response or take a proactive move
list. A permitted transition and a completed decision do not themselves draw
a new pose. The ordinary outer loop calls computer control at `$7790`, then
animation at `$7794`; drawing occurs later. These calls are also discussed in
[the fighter-control guide](fighter-control-contracts.md).

Static evidence establishes the branches and requests. It does not supply
familiar attack names, event frequencies, a new emulator playthrough, or proof
that every artificial state in an exhaustive byte-domain check occurs in a
match. Shared randomness, earlier slot updates and retained threat state
remain relevant to actual sessions.

## HOW THE DATA IS REPRESENTED

Fighter slots are normally 0..2. The controller communicates through shared
byte arrays, including active moves, frame flags, hit classes, hold counts,
idle counts and one-shot requests. Configuration has three distinct bytes:
response selector `$8FF`, initiative selector `$900`, and target bias `$901`.
Close-range list length separately uses global difficulty `$83D`.

The normal nonnegative difficulty domain is 0..5. Any negative selector byte
takes its respective sign-test branch; `$80` is the stored round override.
Positive selector values 6..127 are not locally clamped to six entries. The
audit distinguishes supported inputs from raw byte arithmetic; neighboring
bytes are not promoted into additional intended difficulty levels.

The primary complete instruction ranges are:

| Entry | Range | Rows | Bytes |
| --- | --- | ---: | ---: |
| `ConfigureTickDrivenAiSettings` | `$2890..$28C8` | 13 | 56 |
| `ConfigureAiForRound` | `$6F04..$6F42` | 17 | 62 |
| `SelectComputerOpponent` | `$6F42..$6FDE` | 42 | 156 |
| `UpdateComputerFighterControl` | `$6FF0..$72A2` | 165 | 690 |
| `RandomAiChoiceIndex` | `$73DE..$7402` | 12 | 36 |
| **Total** | **Five contiguous ranges** | **249** | **1,000** |

The helper's target tables at `$6FDE..$6FF0` and the move/threshold tables
starting at `$72A2` are data between these code ranges. An address used as a
move-list base does not become a call target because nearby instructions can
also be read through the existing overlap.

Supporting rows pin geometry at `$7402..$74B0` and request initialization at
`$97B0..$98A2`, plus eleven call/random-service anchors: **122 supporting
instruction rows** in total. These support the controller's input and handoff
contracts; they are existing code, and R11 adds no disassembly coverage.

## 1. Configuration: writes and tick-bit polarity

### Tick-driven settings

`ConfigureTickDrivenAiSettings` writes global difficulty 5 at `$2890`, then
chooses target bias and response selector in this order:

| Read | Clear bit | Set bit |
| --- | --- | --- |
| `$289A`, tick byte bit 3 | Target bias 6 | Target bias 0 |
| `$28AE`, tick byte bit 6 | Response selector 1 | Response selector 5 |

Finally `$28C0` writes initiative selector 5. The two `BTST` instructions read
the byte at `$608` independently; no local snapshot of the tick is retained.
The stable-tick model covers all 256 values and gets 64 values in each of the
four settings combinations. Those are input-space counts, not observed start
timings. The routine returns response selector 1 or 5 in D0.W and retains
D0's high sixteen bits; other general registers are not modified by this
body. The two new store-stage names make its branch joins explicit.

### Per-round settings

`ConfigureAiForRound` first clears D0.W, D1.W and D2.W. It copies global
difficulty into both selectors, reads the round byte into D2.B and applies
`ANDI.W #7,D2`. The index is the low three bits of packed BCD, so decimal
round 10, stored as `$10`, selects row zero. The original eight rows remain
listed in [fighter-ai.md](fighter-ai.md) and in both AI manifests.

The write order matters: target bias is copied unconditionally at `$6F22`
**before** the conditional response and initiative overrides. A zero override
retains the copied global level; a nonzero byte replaces it. The final
initiative-table join is now `ApplyAiRoundInitiativeOverride` at `$6F34`,
with the return at `$6F40`. The routine does not itself select an opponent or
consume randomness.

The bounded check runs all six global levels against all 256 raw round bytes.
Of those 1,536 fixtures, 600 use valid two-digit packed-BCD values 00..99.
The remaining fixtures verify the mask, not a new supported round-number
format.

## 2. Opponent choice: count dispatch, signed points and one-step fallback

The entry clears the low words of D0/D1/D2. `$6F48/$6F4C` sends count zero
to point comparison; `$6F9A/$6F9E` also sends count two there. **Every other
count byte takes the target-table path.** In ordinary configuration that path
means one human, but the code contains no explicit `count == 1` test.

The output is `OtherFighterSlot` at `$686` and the same zero-extended value
in **D1.W**. D1's high sixteen bits are retained. Other D0-D2/A0-A5 values
are path-dependent scratch; this is not a preserve-all helper.

### Point-based route

The two candidate arrays are:

| Acting slot | First candidate, `$6E5E` | Second candidate, `$6E61` |
| ---: | ---: | ---: |
| 0 | 1 | 2 |
| 1 | 0 | 2 |
| 2 | 0 | 1 |

The instruction at `$6F70` is `CMP.B (0,A1,D1.W),D0`, followed by `BLT` at
`$6F74`. It chooses the second candidate only when the **signed byte** value
of the first candidate's round points is smaller. Equality retains the first.
For the ordinary small point values this agrees with comparing ordinary
integers. The R10 contact audit establishes the point-store behavior separately
in [fighter-contact-contracts.md](fighter-contact-contracts.md).

Artificial high-bit values demonstrate the exact instruction contract. First
candidate `$7F` beats second candidate `$80` because the signed values are
127 and −128. First candidate `$FF` loses to second candidate zero. These
examples do not assert that ordinary scoring produces those bytes. The
analyzer separately checks all 65,536 byte pairs against N/V-based `BLT`.

At `CheckAiSelectedOpponentHit` (`$6F7C`), a nonzero chosen hit-class byte
performs exactly `target = firstOpponent[target]`. There is no new comparison,
second hit test, distance test or exclusion of the acting slot. In particular:

| Acting slot | Initially selected hit target | Remapped target |
| ---: | ---: | ---: |
| 0 | 1 | 0, the acting slot |
| 0 | 2 | 0, the acting slot |
| 1 | 0 | 1, the acting slot |

The complete point-helper enumeration uses counts 0/2, actors 0..2, both
candidate point bytes 0..7 and all eight zero/nonzero hit masks. It contains
3,072 fixtures, with 800 self-target results. This number describes that
chosen finite helper domain; it is **not a rate of self-targeting in play**.
The normal controller's human-control gate further restricts which acting
slots invoke this helper in a particular configuration.

### One-human target-table route

The index construction is exactly:

```text
index_byte = u8(acting_slot + 3 * byte[$60A] + target_bias)
index_word = zero_extend(index_byte)
target = primary[index_word]
if hit_class[target] != 0:
    target = fallback[index_word]
```

Three separate `ADD.B` instructions read `$60A`, the control flag for slot 1.
Then `$6FB0` adds the bias as another byte operation. `$6FB4/$6FB6` explicitly
zero-extend the wrapped result into D2.W. This is not a word multiply that
can carry into bits 8..15. Standard flag values 0/1, biases 0/6 and actors
0..2 give indices 0..11. The primary view begins at `$6FDE`; the fallback
view begins at `$6FE4`, so their twelve-byte views overlap by six bytes.

Fallback uses the **same original index** and is not checked again. The
manifest retains all twelve rows and checks 96 combinations of actor, human
slot, bias and hit mask. Sixty-four of those fixtures use a computer actor
under the stated one-human setup. Arbitrary control-flag bytes can produce
other wrapped indexes, but no larger intended table is inferred.

## 3. Entry order: early returns can have different side effects

The controller clears D0.W/D1.W/D2.W, then performs these steps in order:

| Stage | Decision or side effect |
| --- | --- |
| `$6FF6..$7006` | Accept ordinary fight mode 1, or require nonzero `ComputerControlOutsideFight`. A rejection occurs before copying the acting slot. |
| `$700A..$701A` | Copy `CurrentFighterSlot` to `ActingFighterSlot`, then reject a nonzero human-control flag. |
| `$7024..$7030` | Select an opponent and classify pair geometry. Both shared target and geometry state are updated here. |
| `$703A..$705A` | Permit active move zero, or require frame flag `$10`; otherwise return. |
| `$705C` onward | Evaluate the selected opponent's threat and subsequent choices. |

Thus a blocked nonzero move can still refresh opponent and pair scratch.
A human-controlled slot refreshes the acting-slot byte but does not call
opponent selection. A mode-rejected visit leaves the prior acting-slot byte
in place. None of these earlier returns clears an existing request byte.
The cleanup at `$729C` belongs only to the path that committed a selection.

The analyzer covers all 256 mode bytes, both zero/nonzero outside-fight and
human flags, active move zero/nonzero, and transition flag clear/set: 4,096
local entry fixtures. No claim is made that all such field combinations are
reachable from reset.

## 4. Threat routing and the limited idle-counter bypass

The first three tests at `$705C..$709A` use the selected target and occur in
this order:

| Condition | Destination |
| --- | --- |
| Threat byte is zero | `$7160`, test the acting fighter's idle counter |
| Threat nonzero, zero-extended hold count at least 4 | `$7160`, the same idle-counter test |
| Threat nonzero, hold below 4, quarter-distance at least 9 | `$7176`, initiative gate directly |
| Threat nonzero, hold below 4, quarter-distance below 9 | `$70A0`, load the response class |

Hold count is cleared into D0.W before its byte load, so `$80..$FF` mean
128..255 at `CMPI.W #4`. They do not behave as negative hold counts. The
geometry contract makes quarter-distance `q` lie in 0..32, so the subsequent
signed **byte** comparison with 9 agrees with its ordinary numeric meaning
on that domain. No change to the byte-width instructions is justified.

At `$7160`, the acting fighter's idle byte is likewise zero-extended before
`CMPI.W #48`. All byte values 48..255 bypass the initiative gate and reach
proactive selection directly. This counter is not a general elapsed-frame
clock: move setup can store the move ID into it, and the zero-request path
increments it. Its lifetime is explained in [fighter-control-contracts.md](fighter-control-contracts.md).
The comparison itself does not prove that 48 controller visits have elapsed.

A negative response class at `$70B6` goes directly to `$7176`, as does a
failed general response at `$7150`. Those paths do not reconsider the idle
counter. The 16,896 threat-route fixtures exhaust hold bytes, threat
zero/`$40` and q=0..32; all 256 idle byte values are checked separately.

Threat bytes also have a lifetime distinct from the current move's fresh
frame flags. Initialization retains `$817+slot` until a later frame load
refreshes it. R6's discussion of inherited threat state and overlapping
classes remains applicable; “fresh threat” in broad descriptions should not
be read as a locally proven age or synchronization property.

## 5. Response and initiative thresholds consume randomness differently

After a nonnegative response class has been stored in shared scratch `$652`,
the controller tests opponent move `$05`, then `$06`, then `$02`. These three
IDs try the restricted response first. Other nonnegative classes enter the
general response directly. No familiar move names are assigned to these IDs.

| Gate | Draw order | Accept condition for selector 0..5 | Negative selector |
| --- | --- | --- | --- |
| Restricted, `$70D4` | Draw first, then test selector | Random byte ≥ threshold; choice is that same byte AND 3 | Accept after the draw, without reading the threshold |
| General, `$7132` | Draw a new byte, then test selector | Random byte ≥ threshold; choice is that same byte AND 7 | Accept after the draw, without reading the threshold |
| Initiative, `$7176` | Test selector, then draw | Random byte ≥ threshold | Return before drawing |

The response gates use `CMP.W` followed by `BLT`; initiative uses `CMP.W`
followed by `BGE`. D0 comes from the byte wrapper's full-register mask, and
D3.W is cleared before loading a threshold. Both operands are therefore
0..255. A stored threshold `$F0` means **240**, not −16. Equality accepts,
and even threshold zero still requires the preceding random call.

| Level | Restricted threshold | General threshold | Initiative threshold | Close-list bound |
| ---: | ---: | ---: | ---: | ---: |
| 0 | 240 | 224 | 232 | 12 |
| 1 | 160 | 192 | 208 | 10 |
| 2 | 96 | 128 | 96 | 8 |
| 3 | 32 | 64 | 48 | 8 |
| 4 | 8 | 16 | 16 | 6 |
| 5 | 0 | 16 | 0 | 6 |

A rejected restricted draw is not reused by the general response. For level
zero, a first draw 239 fails threshold 240; a second draw 224 accepts the
general response and selects choice zero. For level five, the restricted
threshold is zero, so the general gate is not reached after a restricted
test under the stated byte-return contract. The general threshold remains
16 for other moves at that level.

The audit replays 5,376 stage fixtures: three gates, selectors 0..5 plus the
representative negative byte `$80`, and every supplied random byte. It also
enumerates all 65,536 specified restricted/general byte pairs per level.
When the first gate accepts, the pair's second component is unused; these
counts are deliberately not converted into probabilities. The actual shared
generator is documented in [random-service.md](random-service.md).

## 6. Proactive precedence and the consumed middle-distance index

Proactive selection at `$719E` is reached either by an accepted initiative
gate **or by the earlier idle-counter bypass**. Its first test is target hit
class. Nonzero hit class selects a twelve-entry list at `$72F6`, before any
geometry or distance test. That path does not use the global difficulty's
close-list bound.

Otherwise the facing-away flag at `$72BA+g` separates the paths. The away
path calls `RandomAiChoiceIndex` with bound 12 at `$71DE` **before** testing
distance. It uses the close list for q<8, request `$0E` directly for q=8..11,
and the far list for q≥12. The middle branch discards the already accepted
index; retries in that helper still consume the shared random stream.

The facing-toward path uses the far twelve-entry list for q≥10. For q<10 it
loads a distance-row offset, then a prefix length from **global difficulty**.
Response and initiative selector overrides do not replace that global index.
The detailed table bounds remain those of [R6](ai-table-contracts.md).

R11 replays 36,560 proactive selections across jointly attainable geometry/q
pairs, all six global levels, target hit clear/set and every eligible list
index. A separate fixture uses geometry 2, q=8 and supplied bytes 31, 28, 16:
the first two draws retry, the third accepts index zero, and the path still
commits fixed request `$0E`.

The response lookup itself is replayed for geometry 0..7, classes 0/1/`$1A`
and choices 0..7. Its 64 class-`$1A` results are checked against R6's retained
move-`$28` overlap rows. This is additional instruction-path evidence for the
existing finding, not a replacement explanation or a new runtime observation
of those aliased moves.

## 7. Bounded random choice: reduction, retries and return flags

The helper takes its bound from D1.B, saves D0.L and follows this exact
per-draw calculation:

```text
draw = RetailRandomByte()
candidate = draw AND 31
bound = D1.W AND 255
if candidate < bound:
    accept candidate
else:
    candidate = candidate AND 15
    if candidate < bound:
        accept candidate
    else:
        draw again
```

The observed call sites use bounds 6, 8, 10 and 12. For those bounds a draw
eventually accepts exactly when `(draw AND 15) < bound`; the first and second
checks still have distinct original branches. Per one arbitrary byte input:

| Bound | Accept at five-bit check | Accept at four-bit check | Retry |
| ---: | ---: | ---: | ---: |
| 6 | 48 | 48 | 160 |
| 8 | 64 | 64 | 128 |
| 10 | 80 | 80 | 96 |
| 12 | 96 | 96 | 64 |

For example, byte 25 with bound 12 first yields 25, then folds to **9**, and
accepts without another draw. A remainder operation would give 1 instead.
Bytes 31, 28, 16 with bound 12 cause two retries and then accept zero on the
third draw. There is no finite retry limit and no static guarantee about how
soon the live generator will produce an accepted value. Bound zero cannot
accept any byte; all positive byte bounds satisfy the accepted-index bound
whenever the helper returns.

At `$73FC`, `MOVE.W D0,D1` installs the accepted word while retaining D1's
high sixteen bits. At `$73FE`, `MOVE.L (A7)+,D0` restores the entire saved
D0 and establishes **N/Z from that restored longword**, with V=C=0. RTS does
not change those flags. With incoming D0=`$80000000`, an accepted index zero
returns N=1 and Z=0. The helper therefore promises neither an index-zero Z
test nor preservation of the incoming condition codes. X is not promised.

The analyzer replays every bound/sample pair, 65,536 cases, including the
out-of-normal-domain bound zero. A second 65,536-case check covers every
incoming D1.W value using sample zero, demonstrating that high-byte residue
does not enlarge the bound. Representative D0 values verify preservation and
the final N/Z behavior. These checks use supplied bytes, not an assumption
that the original generator is uniform or independent.

## 8. Commit a request, initialize, then clear it

At `$727E`, the controller reloads the acting slot into D2.B, stores D0.B
to `$7F3+slot`, and calls `SelectRequestedFighterMove` at `$728A`. The normal
entry path has kept D2.W's high byte zero. The initializer clears D0.W and
D1.W before reading the request, so an earlier high byte in the selected
value does not become an animation-table index.

After the call, `$7290` reloads the acting slot and `$7294` explicitly masks
D2.W to `$00FF`. `$729C` clears that slot's request. It does not clear the
active move or undo initialized cursors. It also does not clear the retained
threat byte. No pose load or draw occurs inside this commit sequence.

The request is a byte, including zero. With request zero, old idle counter
127 and supplied initialization bytes 0 and 63, the real request initializer
increments the counter to 128, selects idle variation `$20`, and seeds its
idle counter to 64. On return the AI still clears the request to zero. The
result is **active move `$20`, request zero**, with the prior threat byte
retained. This fixture explains why random consumption may also occur after
the controller has already chosen its request.

The commit audit separately covers all 256 request bytes in each of three
slots with zero initial idle counters and BCD round `$10`. Those 768 fixtures
need no initialization random draw. They establish the one-shot handoff and
cleanup across the byte domain; the R6 alias analysis and R9 initializer
contracts remain the source for interpreting out-of-range move intervals.

## 9. Reproduction, ISA evidence and limits

```sh
python3 tools/analyze-ai-runtime-contracts.py --image build/reconstructed.bin --check
```

An explicit source path may be supplied with `--source source/ikplus.asm`.
`--check` is read-only. Without it, the analyzer writes only its own
`docs/ai-runtime-contracts.json` manifest. It never regenerates source,
annotation fragments or another audit's output.

The input is pinned to 362,496 bytes and SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.
Literal address/mnemonic/opcode rows verify every primary and supporting
instruction against both the image and listing. The five primary ranges and
two supporting ranges must be contiguous and end on an instruction boundary.
The audit also checks all nine decoded direct calls to the five public
entries, and verifies that new internal names do not collide with existing
annotation names or addresses.

The instruction replay is deliberately restricted. It decodes only admitted
instructions, retains byte/word register behavior, computes subtraction N/V
flags, performs the original branches and indexed accesses, and fails if it
leaves the pinned paths. RetailRandomByte is the only substituted call: it
consumes one explicit supplied byte and applies its established register
contract. Exhausting a finite supplied stream reports a needed draw, never
an invented value. Neither the real generator's memory lookups nor interrupt
scheduling is replayed.

The ISA interpretation follows Motorola's
[M68000 Family Programmer's Reference Manual, hosted by NXP](https://www.nxp.com/docs/en/reference-manual/M68000PM.pdf):
data-register partial writes in section 1.7.1, indexed word sign extension in
section 2.2.7, signed conditional tests in Table 3-19 and the Bcc/CMP entries,
memory BTST byte operation in its instruction entry, and MOVE condition codes
on printed page 4-116. These rules distinguish retained register bits,
signed point comparisons, zero-extended word thresholds and final return
flags; the game-specific conclusions above follow from the pinned opcodes.

The retained-manifest cross-check covers 16 shared tables and 14 anchors from
R6, two shared tables and 92 anchors from R9 fighter control, and six anchors
from the random-service audit. Six complete controller fixtures join the
stages with actual geometry and request initialization; the larger stage
enumerations remain explicitly bounded local contracts. They do not prove
complete reset-to-state reachability, sampled event rates, visual attack
identity or an observed anomaly in a retail session.
