# Round results, continuation, pause and new-round setup

This R5 pass traces the already decoded region around `$5B30..$6C0E`, adds
semantic names to its state and internal stages, and formats eleven byte
tables without changing their 99 bytes. Evidence comes from the preserved
instructions and the independently extracted
[round-result-tables.json](round-result-tables.json). The maintained comments
are in [round-results.cnf](../disassembly/annotations/round-results.cnf).
These are static findings; no new Amiga playthrough was performed.

R11's [round-outcome contracts](round-outcome-contracts.md) add bounded
checks of stable ranking, all thirteen key-ordering patterns, signed
inactivity domains, time-award setup order, continuation state and pause
return flags. The original tables and earlier sequence overview remain.

## What the player sees

At the end of a fight, the game orders the three fighters, keeps their current
reactions updating during a timed pause, presents a result, and applies continuation rules. On eligible
paths it converts remaining displayed time into score for the first-ranked
fighter. Particular tied outcomes also test whether human participants have
issued any remembered nonzero move request. Pause has its own repeating
six-figure presentation and restores the fighters' saved positions on exit.

## How the data is represented

| Address | Label | Representation |
| --- | --- | --- |
| `$652` | `SharedScratchByte` | Reused byte scratch; not dedicated to round results |
| `$693` | `RankedHumanMask` | Human flags reordered into bits 2, 1, 0 for first, second, third |
| `$694` | `RoundResultMessageId` | Selected message byte, saved while reactions settle |
| `$695` | `FighterStandings` | Three fighter-slot indices in rank order |
| `$698` | `FighterRecoveryWaitTicks` | Three secondary recovery wait bytes |
| `$7CC` | `PauseSequenceCursors` | Three indices into a thirteen-byte move script |
| `$820` | `FighterLastNonzeroRequests` | Three remembered nonzero requested-move bytes |
| `$8EB` | `RoundOutcomeIndex` | Tie-class base plus ranked human mask |
| `$8EC/$8EF` | `PauseSavedPositions` / `PauseSavedFacings` | Three saved coarse-X bytes and three facing bytes |
| `$8F5` | `PauseToggleCooldown` | Byte countdown preventing immediate retoggles |
| `$94A` | `PausePoseSoundsEnabled` | Word toggle, cleared on pause entry |
| `$958` | `RoundRecoverySoundSuppressed` | Word recording whether sound ID 6 suppresses recovery-loop pose sounds |

The ordinary round-point counts and packed-BCD scores are separate. Ranking
uses the three arrays at `$7D2`, `$843` and `$846`; the total-score display
uses three BCD bytes per fighter at `$7D6`. See
[fighting-engine.md](fighting-engine.md) for the surrounding score and contact
pipeline.

## Ranking: a stable three-comparison sort

`ResolveFightRound` (`$5D12`) initializes standings to slots `0,1,2`.
`SortRoundStandings` (`$5D4A`) reads two three-byte arrays at `$5CCA/$5CCD`
backwards. The comparison pairs are `(0,1)`, `(1,2)`, then `(0,1)`.
It swaps only when the left entry is worse. Equal entries therefore retain
their original slot order.

`CompareFighterStandings` (`$61D4`) takes slot indices in `D1/D2` and array
bases in `A3/A4/A5`. It compares, in order:

1. Round points.
2. High packed-BCD round-score byte.
3. Low packed-BCD round-score byte.

Each byte is zero-extended before comparison. On return, carry means the
left fighter is worse; zero means all three keys are equal. `D3/D4` are
scratch and `D0` is unchanged. This is a condition-code contract, not a
boolean result in `D0`.

## The 28-byte outcome table

`RoundOutcomeCodes` (`$5CD0`) contains four groups of seven bytes. The
tie class supplies base offset 0, 7, 14 or 21. The ranked human flags supply
the remaining index:

`4 × human[first] + 2 × human[second] + human[third]`.

The high nibble of the selected byte gives a message ID. The low three bits
give the rank-retention mask: bit 2 for first, bit 1 for second, bit 0 for
third. Values below are hexadecimal bytes, preserved exactly.

| Tie class / base | Mask 0 | Mask 1 | Mask 2 | Mask 3 | Mask 4 | Mask 5 | Mask 6 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Strict order / 0 | `A0` | `00` | `12` | `22` | `34` | `44` | `56` |
| Second and third tied / 7 | `B0` | `63` | `63` | `63` | `34` | `67` | `67` |
| First and second tied / 14 | `B0` | `70` | `86` | `76` | `86` | `76` | `86` |
| All three tied / 21 | `B0` | `97` | `97` | `97` | `97` | `97` | `97` |

There is no eighth entry in a group. Normal initialization supports at most
two human fighters, with slot 2 forced to computer control. The three-human
mask 7 must not be assumed supported merely because the index is a byte.

When the human mask is zero, the message nibble is replaced by an entry in
the 32-byte `DemoRoundMessageChoices` table at `$5CEC`, selected with
`random AND 31`. This is an exact selector mapping, not a claim that all
messages have equal observed frequency.

## Recovery, result holds and delayed disk-check response

`PreparePostRoundRecovery` (`$5E3C`) clears held and requested moves and
idle counters. Nonzero hit/award countdown bytes are masked with `$3F`;
nonzero secondary recovery waits become 120. A 100-service-tick hold updates
and redraws the fighters. Pending sound ID 6 sets a suppression word for
the pose-sound calls in that loop. The result message then holds for
`200,150,125,100,100,100` ticks, indexed by difficulty. These hold counters
do not imply one drawing iteration per VBlank.

The pre-announcement pause does not guarantee that every reaction finishes:
its 100 ticks are shorter than the secondary waits initialized to 120, and
those waits decrement only while their corresponding hit-recovery countdown
is zero.
R9 verifies that it must already be zero when that slot's service begins:
decrementing the hit timer from one to zero still skips the secondary wait
on that pass. See [frame-timing.md](frame-timing.md) for the counter domains
and the separate round-clock/foreground end gates.

The same loop contains the later consequence of the startup disk check:

| Instruction address | Effect |
| --- | --- |
| `$5EB4` | Loads `A0=$0BE2` |
| `$5EB8` | Tests word at displacement −1480: `$0BE2−$5C8=$061A` |
| `$5EC0` | On nonzero status, writes `$0F8A` to `(A7)` |
| `$61D2` | The eventual common `RTS` consumes that replacement return PC |
| `$0F8A/$0F8C` | `ParkMainExecution`: `NOP`, then a branch back |

The tested word is `StartupDiskCheckFailed`, written zero or `$FFFF` by
`CheckStartupDiskSignature` (`$2475C`). The caller at `$0B6A` normally gives
`ResolveFightRound` return address `$0B70`; there is no unbalanced local
stack frame before the replacement. Results and timer logic continue after
the store. Foreground execution parks when the routine returns, while
interrupt services remain possible. This establishes a delayed return
rewrite; it does not establish any connection to the separate residual
self-erasing routine at `$1C18E`.

## Inactive-participant rules and their signed comparisons

The extra inactivity path requires a nonzero `HumanPlayerCount`, outcome
index other than 1, result message ID 6 or 9, and a **signed byte** round
comparison against `$02`. Consequently valid BCD rounds `$80..$99` fail
that signed comparison and bypass these checks, just as rounds 0 and 1 do.

If both human flags are one and both remembered requests at `$820/$821`
are zero, the code clears the flags and human count, draws inactive HUD
markers, shows message `$23`, holds for 200 ticks and selects title mode 8.

Otherwise it checks slots 0 and 1 individually. A human with no remembered
nonzero request can be disabled if the word made from its top two total-score
BCD bytes is below `$0050` under **signed** comparison. In the ordinary
low-score range that corresponds to 5,000 points. At high scores the sign
bit changes the result; it is not an unrestricted unsigned “score below
5,000” rule. For valid six-digit BCD scores, the local accepted ranges are
0–4,999 and 800,000–999,999, subject to all earlier inactivity gates.
Slot 0's removal displays message `$24`; slot 1 uses `$25`.
Each path holds for 200 ticks. Removing slot 0 branches past the slot 1
test, so this individual path removes at most one player per invocation.
Individual removal does not rebuild `HumanPlayerCount` at that point; the
combined both-idle title path does clear it.

The remembered values represent translated requested moves, not a complete
log of physical button activity. They are reset by the next round-cycle
setup. Ordinary continuation subsequently ANDs the current human flags with
the outcome mask; an already-cleared flag is not re-enabled.

## Remaining-time award and continuation

The whole time-bonus path is skipped when the earlier human-count or
outcome-index-1 gates take their exits, on the both-idle title return, or
when the displayed timer is already zero. Other result paths enter
`PrepareRemainingTimeAward` (`$6012`).

`AwardOneRemainingTimeUnit` (`$605A`) sets `PendingScoreHundredsBcd=$01`,
clears the duplicate-award latch, selects `FighterStandings[0]`, and then
tests the timer. A nonzero value is decremented with `SBCD` before the
100-point score call. It redraws the
timer and belt colors, then calls the drawing helper with hold zero. That
helper still runs once. The loop repeats until time reaches zero; equal
rank keys do not distribute the award among all tied fighters.
The final zero-time loop visit still performs those first three setup
writes. Valid decimal time T therefore gives T score calls and T+1 visits
under the ordinary X/no-other-writes assumptions. Initially zero time at
`$6012` bypasses this loop entirely.

`SBCD` consumes the 68000 extend flag. On this ordinary path the preceding
frame draw leaves X clear: the HUD glyph painter masks a nibble at `$7C72`
and shifts it left three at `$7C76`; any subsequent belt-rank shift at
`$A97C/$A9AC` also clears X for the bounded rank. The remainder of the
return and loop setup preserve X. Thus this path subtracts one. An arbitrary
direct entry at `$605A` would need the same X precondition.

`ApplyRoundContinuationMask` (`$60A8`) reads the outcome byte again. A
nonzero low-three-bit mask selects mode 1. For a zero mask, a zero saved
`RankedHumanMask` selects mode 4; a nonzero saved mask branches to
`PrepareMatchOver` (`$619E`). That separate path selects the lowest-ranked
fighter for initials processing and presents message `$11`.

The normal mask-update path visits ranks 2, 1, 0 and ANDs each existing
0/1 human flag with the successively shifted mask. It then forces slot 2
to computer control. The mode-4 path returns; the remaining path calls
`AdvanceRoundCycle`.
The match-over decision uses the saved ranked-human mask from before
inactivity handling. Its separate branch bypasses the mask-update stores;
it does not recompute that mask from the current human flags.

## Pause presentation and acceptance flags

Pause saves the three X positions and facings, places fighters at coarse
anchors `76,56,36`, and uses this requested-move sequence:

```text
16 16 16 16 00 04 0C 17 04 00 22 0A 16   (hexadecimal move IDs)
```

Each fighter has its own cursor. A new script move is selected only when
frame flag `$10` permits it; the cursor wraps after index 12. A random bit
can offset the initial animation phases. The drawing routine makes two
copies of each fighter, adding coarse-X offsets 30, 68 and 104 for slots
0, 1 and 2 respectively. It restores the slot's anchor after the copy.
The sound toggle is cleared on entry and can later be toggled by keyboard
service.

`CheckPauseRequest` (`$615A`) accepts translated key byte `$39`, or joystick
fire while mode 6 is active. Acceptance clears the recent key byte and
loads a 25-service-tick cooldown. **Z=1 means accepted.** Ordinary rejection
returns `D0=1`, but an existing cooldown returns directly after its `TST`,
without establishing a fresh `D0` value. Callers correctly use the flags.

`RestoreFightersAfterPause` (`$5C82`) forces move zero in all slots, clears
requests and restores saved X/facing bytes before selecting mode 1. It
does not restore the pre-pause animation cursors.

## New round positions and the timer boundary

`InitializeFightersForRound` (`$63B8`) uses coarse X anchors `36,80,120`,
adds `random AND 3` to each, and selects facings `0,1,1` with fewer than
two humans or `0,0,1` with two. It requests move `$1C` through the normal
initializer, then clears each request.

`FightRoundContinues` (`$6200`) does not end a zero-displayed-time round
until `FightSecondCountdown` is below 20; a fighter reaching six round
points can also end it. `AdvanceRoundCycle` resets the timer to BCD `$30`
and the divider to 25, calls AI configuration, and advances the separate
bonus-cycle counter. That helper also participates in bonus transitions,
so the counter should be described in round-cycle calls rather than
assumed to count only completed fights.

The round-cycle HUD loop decrements both `CurrentFighterSlot` and
`SequenceFighterSlot` through zero to `$FF` at `$6290/$6294`. Its bonus
branch skips `InitializeFightersForRound`. R8's
[ball-bonus audit](ball-bonus-contracts.md) follows the early presentation
clear that can consume this inherited selector before bonus-turn setup
replaces it with a normal player slot.

`RoundTimeWarningColors` (`$6BB8`) contains palette indices 1 and 7. In
ordinary mode 1 with BCD time below `$06`, `(RenderFrameCounter >> 2) AND 1`
selects the flashing color; otherwise the timer uses color 6. This phase
uses the counter incremented on entry to frame publication, before the raster
wait and pointer exchange. The [timing guide](frame-timing.md) distinguishes
this counter from completed exchanges and independently serviced VBlank ticks.

## Reproduction and limits

[format-round-tables.py](../tools/format-round-tables.py) verifies the eleven
table spans against the manifest, optionally compares them directly with
the known image, emits readable `DC.B` rows, and checks the emitted bytes.
[regenerate.py](../tools/regenerate.py) runs it before whole-image and
assembled-symbol validation. The decoded instruction bytes are unchanged.
Internal-stage labels in this chapter do not imply newly discovered callable
subroutines or establish new public calling conventions.
