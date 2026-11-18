# IK+ (Amiga)

The Amiga title plays on launch. It includes the particle wipe, credits,
fighter miniatures, production-card puzzle, and a help card for the current
keyboard and controller controls. After about 57 seconds, three computer
fighters play one round, the Top 50 scrolls, and the title starts again.
Press **Enter**, **Space**, controller **Start**, or
**A/B** anywhere in the idle loop to start a game. You can also click the
title to start. **Left/Right** or the D-pad on the title selects one,
two, or three local players. The solo campaign starts immediately, with
white against red and blue computer fighters. Multiplayer opens a join
screen for controllers and one optional keyboard player. Press **B** on
the title to practice balls, **O** to practice bombs, or **H** to browse the Top 50.
**Escape** returns to the title and closes the game from the title.
**R** starts a new campaign from round 1 during a human fight or campaign
bonus. In practice it restarts that scene. In the idle loop it returns to
the start of the title and resets the computer fight seed.
On launch with music enabled, the opening note leads the visible particles
by about a quarter second. The music continues from the same position across
scene changes and restarts.

Use `--players 2` or `--players 3` to preselect multiplayer. Combine it
with `--fight` to open the join screen directly. Use `--fight` alone to
start the solo campaign, `--skip-title` for ball practice,
or `--bomb` for bomb practice. Use `--demo` to open at the computer fight
and continue through the idle loop. Bomb practice accepts `--bomb-difficulty 0..7`
and `--bomb-seed N`.
The existing scenery capture flags and `--ambient KIND` start in the bonus scene
automatically. They use isolated showcase drivers; ordinary play uses one
source-driven scenery event at a time. The arrow keys move the shield there. On the title,
**P** pauses and **N** advances one tick while paused. **F1** opens the
Diagnostics window, and **F** toggles the current scene's FPS counter.

Type **XMAS** on the title screen to toggle Christmas mode. Snow falls on
the title and courtyard, the tree lights twinkle, full-size fighters wear
Santa hats, and the ball bonus uses baubles. The title's miniature fighters
keep their original silhouettes. The theme lasts across rounds and restarts
until you toggle it again or quit. Add **--christmas** to start with it on,
for example with **--skip-title** to go straight to festive ball practice.
Christmas mode plays **Rudolph**, **Jingle Bells**, and **Good King Wenceslas**
in that order, one pass per tune, alongside the normal game effects. Turning
the theme off resumes the IK+ score. **F3** toggles music and **M** toggles
sound. The Christmas title credits Andy Whyte and Toby Van Der Peer for the
Amiga music. The Jingle Bells and Good King Wenceslas MODs come from
Mindless's *Holiday Lemmings* rip.
[Lemmings Archive music downloads](https://www.camanis.net/lemmings/music.php)

In a fight, the arrow keys give directions and **Space** is Fire. Use
diagonals to choose more moves. Forward and back refer to the way the
fighter faces.
In rounds 1–4, press **T** while a fighter is idle to trigger the original
trousers animation.

For a USB 8BitDo NES30, use the D-pad for directions and **A** or **B**
with a direction for a Fire move. **Start** starts the campaign or pauses
and resumes play. **Select** returns to the title while paused. See
[controller setup](controllers.md) for SDL3 installation and diagnostics.

| Direction | Direction alone | With Fire |
| --- | --- | --- |
| Up | Jump | Flying kick |
| Up + Forward | Face punch | Head butt |
| Forward | Walk forward | Stomach kick |
| Down + Forward | Shin kick | Face kick |
| Down | Footsweep | Reverse footsweep |
| Down + Back | Stomach punch | Reverse back kick |
| Back | Walk backward | Back flip |
| Up + Back | Reverse punch | Double head-kick |

**P**, controller **Start**, or the Diagnostics Pause button requests the
Amiga fight pause at the next fighter publication. The fighters move into six
animated copies. Combat and the round clock stop while scenery, music, and
active timers continue. Press **P** or **Start** again, or press fresh **Space**,
**A**, or **B**, to resume after the 25-service cooldown. Their original
positions and facings return; their moves restart from idle. **S** toggles
pose effects during this animation, starting off on each entry. **N** steps
one 50 Hz service only during a full freeze. **B** shows the current belt.
**F6–F10** choose speeds 0–4.
NORMAL publishes a new fighter frame every five eligible services, about
100 ms. Input sampling, clock and recovery run on the 50 Hz service.
Use `--fight-speed 0..4` and `--fight-seed N` to reproduce a session.

The result screen ranks all three fighters. The solo campaign advances
qualified players. In local multiplayer, all humans continue, a unique
winner receives the remaining time as score, and a tie for first is a draw.
Each human takes a separate bonus turn, in white, red, blue order. The campaign alternates bonuses:
fight rounds 1 and 2, ball bonus 3, fights 4 and 5, bomb bonus 6, then
fights 7 and 8 and ball bonus 9. Ball and bomb difficulties advance separately.

Move the shield with the arrow keys or D-pad.
Each deflection earns 100 points, and surviving until all 64 balls have
been launched and cleared earns another 5,000. If the fighter gets hit,
the remaining balls clear and the next
fight starts automatically. Points already earned carry forward. Ball
difficulty advances after each ball bonus. In the bomb bonus, the arrow keys
move the fighter and **Space** is Fire. Press **Down** for a footsweep to kick
a bomb; release and press again to kick again. Each first kick earns 100 points.
Avoid flying fragments until all 32 bombs have appeared and cleared to earn
5,000 points. A fragment hit ends the turn after the remaining objects drain.
**P** fully freezes a bonus, result, title, or Top 50 scene. A controller
disconnect or focus loss also freezes immediately, even during the animated
fight pause. Reconnect and release the controls, then press **Start** once to
resume the animation and again to leave it. **N** steps once while fully
frozen, unless controller recovery is still required.

The original four-voice music and sound effects start at 25% master gain.
The music keeps all four voices while effects play on a fifth software voice.
Press **M** to mute, **F3** to toggle music independently, or launch with
--mute / --no-music. Use --music-gain 0..1 for music balance. Restart with
**R** while the song continues. A body hit drops the shield and plays one
of the two original fighter reactions while the remaining balls leave
the playfield.

With the sibling Racket, Skia, and racket-audio checkouts, launch from
this directory:

~~~sh
./run-macos.sh --renderer gpu --backend metal
./run-macos.sh --fight --renderer gpu --backend metal --fullscreen
./run-macos.sh --demo --renderer gpu --backend metal --fullscreen
./run-macos.sh --fight --players 3 --renderer gpu --backend metal --fullscreen
./run-macos.sh --fight --renderer raster
./run-macos.sh --renderer gpu --backend metal --skip-title
./run-macos.sh --bomb --renderer gpu --backend metal --fullscreen
~~~

The worker requires libao, libsoxr, and the direct PCM functions
ao-open-pcm, ao-write-pcm!, ao-close-pcm!, ao-pcm-driver and
ao-pcm-prime-ms from the companion racket-audio change. The development
Racket also needs the finalizer, simple-log and early-return packages.
If the device cannot open, Diagnostics reports the problem and the round
remains playable. Set --audio-gain to a value between 0 and 1 to change
the volume.

Launch with --gui-events gui.csv --audio-trace sound.csv to compare
frame timing with audio timing. Press **R** to start a five-second
recording or **L** to save it early. Each recording uses a new filename.
The audio trace includes logical requests, overwrites, pitch at promotion,
and native submission timestamps.

On the title, **R** starts a GUI trace when `--gui-events` is set. The
trace identifies the title stage, preview frame, decode time and GPU upload
time. After entering the fight or bonus, **R** starts a trace for that scene.
Fight traces include publication, contact, round phase, and campaign bonus
transition and award events. A recording can span an automatic scene change.

## Animated pause and scenery

The fight pause uses the R66 Amiga anchors, thirteen-move script, animation
interpreter, and six ordered body draws. It accepts a pause request after a
published fighter frame, following that frame's contact and sound handling.
The 25-service cooldown applies both when entering and leaving. During a
manual fight pause, music and the single scenery scheduler continue; a safety
freeze suspends both until the player explicitly resumes. The pause pose
effects switch is separate from master mute and music mute.

Ordinary fight, bonus, demo, and Top 50 services share one scenery session.
New events obey the R66 request priority, random draw order, master-byte
phase, and mode gates. Ball and bomb bonuses, and an enabled initials border,
block new selections while an active event and water keep advancing. Title
entry clears the active event without resetting the shared clock; an explicit
restart starts a fresh session. The shoreline, foam, and sun reflection are
composed in source order. The packaged control tables live in
`assets/scenery/manifest.json`; `python3 extract-retail-scenery.py --check`
checks them against the R66 source checkout. The graphics still use atomic
desktop frames and a reproducible replacement random stream, rather than
the Amiga's mutable display buffers and memory-sampled randomness. The
capture flags intentionally keep their independent multi-actor showcases.

## Top 50

At the end of a solo campaign, your total is compared with the last score on
the table. A qualifying score lets you choose three initials. Use **Left/Right**
or the D-pad to cycle through blank and A–Z. Press **Space**, **A**, or **B** to
accept each character, releasing Fire between letters. A timeout or early exit
saves the accepted letters and leaves dots in the remaining positions.

Press **H** or controller **Select** at the title to browse. Use **Up/Down** to
scroll and **Escape**, **Enter**, **Space**, controller **Select**, or controller
Fire to return to the title. In the idle loop's Top 50, **Enter**, **Space**,
controller **Start**, and **A/B** start the selected game. **Escape** or
**Select** returns to the title. During initials, **Escape** or **Select** while
paused finishes the entry. **R** finishes any active entry and starts a solo
campaign.

The table is shared across launches and accepts scores from completed solo
campaigns. It starts with the original Amiga ranks and initials. The save file
is `ikplus/top50-v1.json` in Racket's user preferences directory, normally
`~/Library/Preferences` on macOS. Use `--high-scores-file PATH` to use a
different table and `--high-scores` to open the browser at startup.

~~~sh
./run-macos.sh --high-scores --renderer gpu --backend metal --fullscreen
~~~
