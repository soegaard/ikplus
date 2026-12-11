# Round outcomes, time awards and pause contracts

R11 follows the result machinery from three fighter keys to ranked places,
messages, inactivity decisions, time awards and continuation. It adds
precise internal-stage names and checks the local branch and register
contracts, while retaining the original bytes.

The primary evidence is [ikplus.asm](../source/ikplus.asm). The
[annotation fragment](../disassembly/annotations/round-outcome-contracts.cnf),
[reproducible manifest](round-outcome-contracts.json) and
[analyzer](../tools/analyze-round-outcome-contracts.py) preserve the exact
instruction and table evidence. The earlier [round-results guide](round-results.md)
provides the broader pause and new-round sequence.

All addresses below are runtime addresses; subtract `$600` for file offsets.
This is a static and bounded-model audit. It does not report a new game run,
an observed high-score anomaly or a measured duration.

## What the player sees

The result sequence orders the fighters, lets existing reactions continue
during a hold, displays an announcement, and decides which human players
continue. On eligible paths, remaining displayed time becomes score for
the first-ranked fighter. Specific inactivity checks can remove a human
participant or return two inactive participants to the title. Pause has a
separate acceptance test and cooldown.

## How the data is represented

| State | Address | Representation |
| --- | --- | --- |
| `FighterStandings` | `$695` | Three slot bytes in rank order; starts as `0,1,2` |
| `SecondPlaceFighterSlot` | `$696` | Newly named second byte of that array |
| `ThirdPlaceFighterSlot` | `$697` | Third byte of the same array |
| `RankedHumanMask` | `$693` | Original human flags packed in rank order |
| `RoundOutcomeIndex` | `$8EB` | Tie-class offset plus ranked mask |
| `RoundResultMessageId` | `$694` | Selected result message, retained through recovery |
| `SharedScratchByte` | `$652` | Initially a comparison cursor; later a shifting retention mask |
| `PendingScoreHundredsBcd` | `$83C` | One BCD hundreds unit per time-award iteration |
| `ScoreAwardLatch` | `$7D5` | Reset before each award-loop time test |

The ranked slots are not copies of fighter records. They index the original
parallel arrays. The comparison keys use round points and the two
round-score bytes; the inactivity test later reads a different field, the
top two bytes of the three-byte total score.

## Stable ranking and its condition-code result

`ResolveFightRound` at `$5D12` initializes standings to `0,1,2`. The two
three-byte comparison tables at `$5CCA/$5CCD` are read backwards, producing
the pairs `(0,1)`, `(1,2)`, `(0,1)`. Each pair first resolves rank positions
to fighter slots. If comparison returns carry, the code reloads the rank
positions and swaps their slot bytes. Equal keys are retained in their
existing order. The initialized scratch count 2 yields three comparisons
and ends at `$FF`.

`CompareFighterStandings` at `$61D4` compares these keys in order:

1. Round-point byte.
2. High round-score byte.
3. Low round-score byte.

Each byte is zero-extended to a word before comparison. The implementation
does not validate BCD digits; its ordering is unsigned lexicographic byte
ordering even for non-BCD inputs.

| Return state | Contract |
| --- | --- |
| C and N | Set when the left fighter's key is lower |
| Z | Set only if all three keys are equal |
| V | Clear; two zero-extended bytes cannot overflow this signed word subtraction |
| X | Unchanged |
| D0, D1, D2; address registers | Unchanged |
| D3, D4 | Last examined bytes in their low words; incoming upper words retained |

D1.W and D2.W are the actual indexes. The normal caller establishes 0–2;
the helper does not mask them to byte-sized slot numbers. The audit checks
all 65,536 byte pairs at each of the three key positions, plus 4,096
three-fighter sets drawn from sixteen representative keys. An independent
stable sort agrees in every case.

## Which outcome entries the ordinary setup can select

The tie offsets are 0, 7, 14 and 21. The normal ranked human mask is
`4*first + 2*second + third`. The implementation creates it with byte shifts
and ORs, so the 0/1 representation of each human flag is a precondition.
It does not normalize an arbitrary nonzero flag to one.

The 28 stored entries remain documented in [round-results.md](round-results.md).
R11 additionally enumerates **all thirteen weak orderings of three keys**
with the four ordinary control configurations: neither player human,
player 0 human, player 1 human, or both human, with slot 2 computer
controlled. Five outcome indexes are absent under those rules:

| Index | Tie class | Ranked mask | Why the ordinary stable order excludes it |
| ---: | --- | ---: | --- |
| 12 | Second and third tied | 5 | The computer slot 2 cannot precede a tied human in the lower pair |
| 17 | First and second tied | 3 | The computer slot 2 cannot precede a tied human in the upper pair |
| 22, 24, 26 | All three tied | 1, 3, 5 | All ties retain `0,1,2`, and slot 2 is computer controlled |

This is a complete ordering result for the stated initialization rules,
not a claim that no other program state can ever read those bytes.

There is also no local table bounds check. If a nonstandard three-human
state produced ranked mask 7, the first three tie classes would read the
next group's first byte. The all-tied class would read index 28, the first
byte of the following demo-message table. The original bytes are retained;
the listing does not add an eighth entry to each group.

With ranked mask zero, the selected high-nibble message is replaced by a
demo choice indexed by `random & 31`. All 256 possible byte inputs are
mapped in the manifest. Counts of those inputs are not measurements of
the random service's actual output frequency.

## Recovery normalization precedes the announcement

The reset loop visits slots 2, 1 and 0. It clears held/requested moves and
idle counters. Nonzero hit-recovery and award-display bytes are masked
with `$3F`, meaning `$40`, `$80` and `$C0` become zero. Nonzero secondary
recovery waits become 120; zero stays zero.

The following hold is 100 service ticks. Those values do not guarantee
that every reaction finishes: the secondary counter has its own gate,
described in [frame-timing.md](frame-timing.md). Pending sound ID 6 can
suppress pose-sound dispatch during the recovery loop. Result hold values
then come from the six-byte difficulty table. None of these constants is
a new wall-clock measurement.

The delayed startup disk-check return rewrite remains covered by the
[exception-transfer audit](exception-transfers.md). This pass verifies
its surrounding source bytes without adding it to the ordinary call count.

## Inactivity gates and exact signed domains

The first two result gates skip the whole remaining-time award path when
`HumanPlayerCount` is zero or `RoundOutcomeIndex` is 1. Otherwise, inactivity
checks require message 6 or 9 and a signed round byte at least 2.

For valid packed BCD, that round test accepts decimal rounds **2–79**.
Rounds 80–99 have the byte sign bit set and bypass inactivity handling,
as do 0 and 1. The audit checks all byte values rather than assuming an
unsigned comparison.

The both-idle expression is:

```text
((human0 & human1) XOR 1) OR request0 OR request1
```

A zero result requires both remembered requests to be zero and the flag
AND to equal exactly 1. Ordinary binary flags give the intended two-human
condition. Other flag values can also satisfy that bit pattern; treating
every nonzero value as Boolean true would describe different code.

The individual checks consider slot 0 first. A slot must have a nonzero
human flag, a zero remembered nonzero request, and a total-score prefix
that is signed-less-than `$0050`. Across all 65,536 word inputs, the accepted
prefix ranges are `$0000..$004F` and `$8000..$FFFF`.

For valid six-digit packed-BCD total scores, those prefix ranges correspond
to **0–4,999** and **800,000–999,999**. The final total-score byte is ignored.
This describes the local comparison under the earlier gates; it does not
claim a reproduced player-visible event at those high scores.

Removing slot 0 branches past the slot-1 test. An individual removal clears
only that human flag and does not rebuild `HumanPlayerCount` at that point.
The combined both-idle path clears both flags and the count, selects title
mode 8, clears outside-fight computer control, and returns. The remembered
requests are translated move history, not a complete physical-input log.

## Time awards have a final setup-only visit

At `$6012`, initially zero displayed time bypasses the award loop. With
nonzero time, the message/drawing preparation leads to `$605A`, where every
visit performs these writes before testing the timer:

1. Set the pending hundreds award to `$01`.
2. Clear the duplicate-award latch.
3. Read `FighterStandings[0]` and store it as the current fighter.
4. Read and test the current timer byte.

Only a nonzero timer reaches `SBCD`, the score call, the timer/belt redraws
and the body-first frame-drawing helper. The next jump returns to the same
setup. Under the stated valid-BCD, unchanged-standings/no-other-timer-writes
model, decimal time **T** produces **T score calls and T+1 loop visits**.
The final zero-time visit leaves pending award 1 and latch 0, but performs
no further score call. Tied fighters do not share this award automatically.

The subtraction consumes X. The ordinary drawing tail publishes the
frame, calls the HUD writers and then belt-color selection. The HUD masks
its color to 0–15 before `LSL.W #3`; later belt shifts use an index 0–23
and `LSL.W #1`. These shifts establish X=0, and the remaining return/setup
instructions retain it. The existing painter and belt audits provide the
associated data and register contracts.

An arbitrary direct entry at `$605A` is a different domain. For example,
timer `$01` with incoming X=1 first becomes `$99`; if later draws return
normally with X=0, the bounded local loop makes 100 score calls. This is
a precondition example, not a claimed ordinary path or reproduced exploit.

`MOVE.B #1,D3` immediately before `SBCD` also clears Z. SBCD's cumulative
zero rule therefore starts clear, even when its result becomes zero. The
loop tests a fresh timer load on the next visit. Motorola's
[M68000 Programmer's Reference Manual](https://www.nxp.com/docs/en/reference-manual/M68000PRM.pdf),
printed page 4-170, specifies the X input, cumulative Z and decimal borrow;
N and V are undefined and the model assigns no values to them.

## Continuation uses both saved and current state

| Retention mask | Saved ranked-human mask | Local path |
| --- | --- | --- |
| Nonzero | Any | Select mode 1, update human flags, then reach later round-cycle work |
| Zero | Zero | Select mode 4 and update human flags |
| Zero | Nonzero | Branch to match-over setup and bypass the mask-update loop |

The saved ranked mask was captured before inactivity handling. It is not
recomputed from possibly cleared current flags. Match-over setup chooses
`FighterStandings[2]` for initials processing.

The mask-update path visits ranks 2, 1 and 0. At each step it ANDs the
current human byte with the **entire shifted mask**, then shifts that mask
right. With binary flags this selects the intended rank bit and cannot
re-enable a removed human. A nonbinary flag would have different behavior:
flag 2 AND mask 2 is still 2, even though that mask's low bit is zero.

After the three iterations, scratch is zero. The code forces fighter slot
2 to computer control and stores `$80` in the initials selector. These
stores belong to the mask-update path; the match-over branch bypasses them.
The audit enumerates 3,072 local continuation snapshots, explicitly
including some inconsistent saved/current combinations to specify the
local contract without claiming whole-game reachability.

## Pause acceptance is communicated through Z

`CheckPauseRequest` at `$615A` returns immediately for a nonzero cooldown.
Otherwise translated key byte `$39` is accepted in any mode. Fire is
accepted only in mode 6, from bit 4 of either joystick byte.

| Path | D0 | Flags and writes |
| --- | --- | --- |
| Accepted | Low word 0; upper word retained | Z=1; clear only newest history byte; cooldown=25 |
| Ordinary rejection | Low word 1; upper word retained | Z=0; no history/cooldown write |
| Existing cooldown | Entire incoming D0 retained | Z=0; N follows cooldown byte; no new D0 value |

X is unchanged on all paths. The cooldown return is why a caller should
use the condition-code contract rather than assume every rejection returns
the integer one. The model checks all 262,144 key/mode/fire combinations
with zero cooldown, plus 1,020 nonzero-cooldown/register fixtures.

## Reproduction and evidence coverage

```sh
python3 tools/analyze-round-outcome-contracts.py \
  --image /path/to/unpacked-ikplus.bin \
  --source source/ikplus.asm --check
```

Without `--check`, only the tool's JSON manifest is regenerated. The input
must match the project's exact 362,496-byte image and SHA-256.

The audit checks **293 contiguous core instructions / 1,262 bytes**, 113
support instructions / 440 bytes, 22 literal opcode anchors and seven
decoded direct call sites. Five tables totaling 72 bytes agree with the
retained R5 extraction. The manifest records model domains and counts,
including all raw score-prefix words, all valid BCD prefixes, all thirteen
key orderings, recovery bytes, gate combinations and time-award traces.

Shared score, drawing and random services retain their separate audits.
The models do not simulate the full interrupt schedule, renderer, elapsed
time or every route by which an arbitrary state could be reached.
