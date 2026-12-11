# Game modes, fight passes and round flow

This chapter explains how the foreground program moves between the title,
normal fighting, results, high scores, pause and the two bonus games. It also
shows how a new session and a new round are prepared.

The program has several clocks and several loops. A pass through the foreground
mode dispatcher is not one video frame. VBlank services continue separately.
See [startup, interrupts and frame publication](startup-interrupts-and-frames.md)
for the interrupt side and [the fighting engine](fighting-engine.md) for fighter
animation and contact.

## 1. The foreground mode dispatcher

`GameMode` is one byte at `$0678`. `DispatchGameMode` at `$0B38` clears the two
contact-mask capture switches, reads that byte and runs one foreground service.
When the service returns, dispatch starts again.

| Mode | Foreground service | What follows |
| ---: | --- | --- |
| 1 | `StepFightRound` | Continue fighting or select mode 3. |
| 3 | `ResolveFightRound` | Rank the fighters and choose the result path. |
| 4 | `ProcessHighScoreEntry` | Then call `AdvanceRoundCycle`. |
| 5 | `EnterBonusRound` | Advance ball difficulty modulo eight, then call `AdvanceRoundCycle`. |
| 6 | `RunPauseMode` | Restore mode 1 before returning. |
| 7 | `EnterBombBonusRound` | Advance bomb difficulty modulo eight, then call `AdvanceRoundCycle`. |
| 8 | `RunTitlePresentation` | Return to mode dispatch when the title routine ends. |

Values 0, 2 and other bytes have no handler in this dispatcher. They simply
repeat the dispatch loop. Mode 0 is used while a new fight session is being
prepared, before the dispatcher is entered again with mode 1.

The dispatcher is foreground control. VBlank still handles input sampling,
audio service, clocks and display-pointer work according to its own gates.

## 2. One normal-fight pass

Mode 1 calls `StepFightRound` at `$1E4A`. The order is:

1. Call `FightRoundContinues`.
2. If the round is finished, store mode 3 and return.
3. Translate human input and update fighter slots 0, 1 and 2.
4. Restore the old fighter marks and draw the new poses.
5. Draw an auxiliary message when its timer selects that path.
6. Filter floor shadows and publish the fight frame.
7. Test fighter contacts.
8. Service pose-triggered sounds.
9. Check for a pause request.

The frame is published before contact is resolved. A successful contact can
therefore prepare a reaction after the visible frame has already been selected.
The reaction pose appears on a later foreground pass.

This pass can cross several VBlanks. The terms **fight pass**, **animation
entry** and **video refresh** must not be treated as synonyms.

## 3. The fight clock and the end test

The displayed fight time is a packed-BCD byte at `$07DF`. VBlank owns its
divider at `$083F`:

- round setup stores divider 25 and displayed time `$30`;
- the first expiry decrements the BCD time and reloads divider 50;
- later expiries continue with divider 50;
- mode 1 is required;
- fighter 0 active move `$1C` pauses this clock.

The foreground test at `$6200` returns `D0.W=1` to continue and `D0.W=0` to
finish.

When the displayed time is nonzero, the routine goes directly to the point
tests. When the displayed time is zero, it first compares the divider as a
**signed byte** with 20. Values 0..19 and `$80..$FF` end the round at this gate.
Other values still proceed to the point tests.

The three round-point bytes are also compared as signed bytes. A value 6..127
ends the round. Ordinary values 6 and 7 therefore finish; high-bit byte values
do not take that branch. The HUD has six point markers. Stored value 7 is a
storage cap, not a seventh marker.

## 4. Advancing the round cycle

`AdvanceRoundCycle` at `$623C` is used after high-score work, after either bonus
and during initial session setup. It does not rank the fighters; ranking belongs
to the preceding result path.

The routine first visits fighter slots 2, 1 and 0. For each slot it clears:

- the two-byte round score;
- round points;
- the remembered nonzero move request.

It also clears the shared pending point, pending score and award-latch bytes.
Calling the shared score and pip routines with zero pending awards redraws the
cleared HUD values.

After all three slots it clears hit classes, restores the scene-message band
and marks inactive human-player HUD slots.

### No-human path

Only human flags for slots 0 and 1 are used for the presence test. When both
are zero, the routine clears:

- the BCD round number;
- the count of rounds since the last bonus;
- all nine packed-BCD total-score bytes.

It then increments the fight-difficulty byte. A signed result below 4 is kept;
a signed result of 4 or more is replaced with 2.

### Clock, round number and AI setup

The routine stores divider 25 and displayed time `$30`. It zero-extends the
round-number byte and skips the round-number update when the value is `$99` or
higher.

For lower values it executes `ABCD` with source byte `$01`. `ABCD` also consumes
the incoming X flag, and this routine does not clear X locally. The source
listing states that fact rather than silently describing the instruction as a
plain decimal increment.

`ConfigureAiForRound` runs after this update and before the bonus-cycle count is
advanced.

### Selecting a bonus

`RoundsSinceBonus` is incremented. Only the exact value 3 selects a bonus on
that pass. The counter is then cleared.

`NextBonusIsBomb` chooses the mode:

- zero selects mode 5, the ball bonus;
- nonzero selects mode 7, the bomb bonus.

After storing the mode, the code clears contact state, reduces
`NextBonusIsBomb` to bit 0 and flips that bit for the next bonus. Fight
difficulty is incremented; a signed value 6 or more is replaced with 5.

If the bonus counter is not 3, the routine prepares an ordinary fight instead.

## 5. Initializing fighters for a round

Three tables hold base start data:

- coarse X positions 36, 80 and 120;
- facing row `0,1,1` for fewer than two humans;
- facing row `0,0,1` for two humans.

Each start X receives random jitter 0..3.

`InitializeFightersForRound` first rebuilds two related values from the three
human-control bytes:

- any nonzero byte increments `HumanPlayerCount`;
- only bit 0 is appended to `HumanPlayerMask`.

Normal 0/1 flags make these views agree. A different nonzero byte can increase
the count while adding a zero mask bit.

The slot loop runs 2, 1, 0. A0 starts at fighter 2's pose byte and moves back
one byte after each slot. Fixed displacements from A0 therefore select the same
state fields for each fighter.

For each slot the routine:

1. clears the visible pose and selected per-slot control/recovery fields;
2. chooses the facing row from the human count;
3. stores facing;
4. adds random jitter to the base X position;
5. writes requested move `$1C`;
6. initializes that move through the normal move-selection routine;
7. clears the temporary request.

Move initialization prepares active move and stream cursors. It does not draw a
pose. At the end, scene-message ID `$FF` selects no message and the message band
is updated.

## 6. Starting a new fight session

`StartFightGame` at `$77AA` is used by the restart path. It performs this order:

1. store mode 0 while setup runs;
2. reset sampled effects on audio channel 3;
3. call `ClearAndInitializeGameState`;
4. store fight mode 1;
5. publish the prepared fight frame.

`ClearAndInitializeGameState` clears exactly 828 bytes, addresses `$0650`
through `$098B` inclusive. This session block includes fighter, score, message
and recent-input state. Global options below `$0650`, the shared random words at
`$7856..$785A`, and music state near `$D5D4` are outside the clear.

The routine then installs the initial double-buffer and collision-mask pointers,
restores the lower scene, calls `AdvanceRoundCycle`, and redraws the fixed HUD,
speed badge, round status and belt colours.

This is session setup, not machine startup. It does not reinstall interrupt
vectors, rebuild prepared artwork or rerun the title presentation.

## Related reading

- [Startup, interrupts and frame publication](startup-interrupts-and-frames.md)
- [Keyboard input, global commands and pause](keyboard-input-and-pause.md)
- [Human input, fighter moves and animation](fighter-input-and-animation.md)
- [Computer fighter control](fighter-ai.md)
- [Round results and high scores](round-results-and-highscores.md)
- [Title, scenery and bonus games](title-scenery-and-bonus.md)
