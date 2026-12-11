# Round results and high scores

This chapter follows the code after a normal fight round ends. It explains
how the game ranks the three fighters, chooses a result message, decides who
continues, and handles a possible high-score entry.

The code has two main flows:

```text
rank -> outcome -> continuation
candidate -> qualification -> initials or browser
```

The important point is that several different values are involved:

- **fighter slot**: 0, 1 or 2;
- **rank position**: first, second or third;
- **round points**: the integer shown by the six pips;
- **round score**: a separate two-byte packed-BCD tie-break value;
- **total score**: the longer packed-BCD score used by the high-score table;
- **human flag**: whether a fighter slot is controlled by a player.

Do not treat a rank position as a fighter slot. The standings arrays contain
slot numbers in rank order.

## 1. Rank the three fighters

`ResolveFightRound` starts with this order:

```text
first  = slot 0
second = slot 1
third  = slot 2
```

It performs three adjacent comparisons:

```text
(0,1), (1,2), (0,1)
```

Each comparison uses this key, from most important to least important:

1. round points;
2. high round-score BCD byte;
3. low round-score BCD byte.

The comparison swaps only when the left key is lower. Equal keys keep their
old order, so the sort is stable.

The result is a three-byte permutation of fighter slots:

```text
FighterStandings[0] = first-place slot
FighterStandings[1] = second-place slot
FighterStandings[2] = third-place slot
```

## 2. Pack the human players in rank order

The game reads the human-control flag for the fighter in each rank position.
It packs those flags into `RankedHumanMask`:

```text
bit 2 = first place is human
bit 1 = second place is human
bit 0 = third place is human
```

Normal callers use flag bytes 0 or 1. The packing code does not normalize
other values.

This mask is saved before the later inactivity checks. If an inactivity check
removes a player, the game does not rebuild the mask.

## 3. Classify ties

The ranking key can produce four cases:

| Case | Table offset |
| --- | ---: |
| Strict order | 0 |
| Second and third tied | 7 |
| First and second tied | 14 |
| All three tied | 21 |

The all-three-tied path exists in the code. The retained evidence does not
include an ordinary-play witness for it.

The game adds `RankedHumanMask` to the tie offset. That selects one byte from
the round-outcome table.

## 4. Decode the round-outcome byte

One byte carries two results:

```text
high nibble    result message ID
low three bits continuation mask in rank order
```

The continuation bits say which ranked human players continue. The code later
resolves each rank back to its fighter slot and ANDs the corresponding human
flag with that bit. This can disable a human fighter. It never enables one.

There is no table entry for human mask 7 because normal play has at most two
human players.

With no human players, the game replaces the table's message ID with a random
demonstration message. It still keeps the normal result flow around that
selection.

## 5. Let reactions settle and show the result

Before drawing the result message, the game normalizes each fighter:

- clear the held-move latch;
- clear the requested move;
- clear the idle counter;
- mask each nonzero hit or award timer with `$3F`;
- replace each nonzero secondary recovery wait with 120.

It then updates and draws fighters for 100 service ticks. This gives current
reactions time to progress, but it does not promise that every recovery has
finished.

The result-message hold is selected by difficulty:

```text
200, 150, 125, 100, 100, 100 ticks
```

Sound ID 6 suppresses pose sounds during the first hold.

## 6. Apply inactivity rules

Some human-player outcomes enter an inactivity check. The check uses the
**last nonzero translated move**, not the joystick's current sampled value.

The gate also uses a signed comparison of the packed-BCD round byte. For valid
BCD values, it admits rounds `02..79`; values `80..99` are negative as signed
bytes.

The two-player test is the exact byte expression:

```text
((human0 AND human1) XOR 1) OR request0 OR request1
```

With normal 0/1 human flags, zero means that both player slots are human and
both remembered requests are zero.

Removal effects are deliberately narrow:

- removing player 0 clears only player 0's human flag;
- removing player 1 clears only player 1's human flag;
- removing both clears both flags and `HumanPlayerCount` and returns to title
  mode.

These branches do not rebuild `RankedHumanMask`.

## 7. Award the remaining time

If displayed fight time is nonzero, the winner receives 100 score points for
each remaining BCD time unit.

The recipient is always:

```text
FighterStandings[0]
```

That is the first-place fighter slot, not necessarily slot 0.

The loop subtracts one BCD unit, updates score, time and belt colours, and
redraws. It re-enters the setup once more after the displayed time reaches
zero. That final visit selects the winner and prepares an award, but branches
before the BCD subtraction and score call.

## 8. Continue the match or end it

The low three bits of the selected outcome byte are the continuation mask.

- Nonzero mask: continue fight mode 1.
- Zero mask and no saved humans: use demonstration mode 4.
- Zero mask and saved humans: enter match-over processing.

For a continued match, the game visits rank positions from third to first.
For each rank it resolves the fighter slot and masks that slot's existing
human flag. A flag already cleared by inactivity stays clear.

For match over, the game copies the third-place fighter slot to
`InitialsPlayerSlot`, selects mode 4 and shows the match-over message. The
high-score routine later uses that saved slot to choose the initials
controller.

## 9. High-score table layout

Six parallel arrays contain 51 rows:

- high score byte;
- low score byte;
- candidate marker;
- first initial;
- second initial;
- third initial.

Rows 0 through 49 are visible. Row 50 is a temporary insertion workspace and
is never displayed.

The two stored score bytes represent hundreds. Drawing appends two zero digits.

## 10. Prepare and qualify a candidate

A negative `InitialsPlayerSlot` means “browse only.” The routine sorts the
51 rows and opens the browser.

A nonnegative value prepares a candidate:

1. clear candidate markers in rows 0..49;
2. copy the selected eliminated fighter's score into row 50;
3. put marker 1 in row 50;
4. decide whether to run the qualification comparison.

The score-selection rule and controller-selection rule are separate. The
retail code uses `ThirdPlaceFighterSlot` to choose between score bytes 0/1
and 3/4.

Before comparing, the code adds the two candidate score bytes as wrapping
bytes. A zero sum skips the comparison and follows the common sort-and-browser
path. This is not an OR test: some nonzero byte pairs can wrap to zero.

When the comparison runs, the candidate qualifies only if it is **strictly
greater** than visible row 49. Equal score is rejected.

## 11. Stable sort and find the candidate

The sort covers all 51 rows, including workspace row 50. It uses 50 shrinking
adjacent-swap passes, for 1275 comparisons.

Comparison order is high score byte, then low score byte. The earlier row is
swapped only when it is smaller. Equal scores keep their old order, so the
sort is stable.

Every swap moves all six parallel fields together. The candidate marker
therefore travels with the candidate. After sorting, the code searches marker
rows 0..49. If it cannot find marker 1 there, the candidate is treated as not
qualified.

## 12. Choose the initials viewport

The initials screen displays six rows. The viewport depends on the candidate's
absolute row:

| Candidate row | First visible row | Selected visible line |
| --- | ---: | ---: |
| 0..5 | 0 | candidate row |
| 6..44 | candidate row | 0 |
| 45..49 | 45 | candidate row minus 45 |

Workspace row 50 is never shown.

The qualifying fighter is placed beside the initials display by direct pose
writes:

- facing 0;
- X position 20;
- pose `$30` before entry;
- pose `$31` briefly after entry;
- pose `$30` again afterward.

The other two fighters receive empty pose `$57`. These are direct pose IDs,
not animation moves.

## 13. Enter three initials

Each initials position starts at A. Left and right cycle through blank and
A..Z. A released-to-pressed fire edge accepts one character; holding fire does
not repeat.

The three buffer bytes start as dot `$0C`. A timeout stores accepted glyphs
and leaves any untouched positions as dots.

Direction repeat waits until its byte reaches five. If both tested direction
bits are clear, decrement has priority.

The timeout counts low-byte VBlank wraps, not seconds.

## 14. Browse the top 50

The browser displays only rows 0..49. It starts at row 49 and normally scrolls
toward row 0. Manual Up/Down input changes the first row while keeping it in
that range.

Fighter slot 0 holds a fixed TOP 50 pose. Fighters 1 and 2 continue their
presentation animation. A random bit chooses whether fighter 2 is drawn below
or above the score rows.

## Source landmarks

| Subject | Label |
| --- | --- |
| Rank and resolve one round | `ResolveFightRound` |
| Compare two standings keys | `CompareFighterStandings` |
| Apply retention bits | `ApplyRoundContinuationMask` |
| Match-over handoff | `EnterMatchOverHighScoreProcessing` |
| Candidate or browser entry | `ProcessHighScoreEntry` |
| Initials entry | `EnterHighScoreInitials` |
| Draw score rows | `DrawHighScoreRows` |
| Stable 51-row sort | `SortHighScoreRows` |

The assembly listing is the local authority for exact widths, signed tests,
condition codes and table values. Historical reports remain the place for
individual captures and unsuccessful experiments.
