# Historical development guide

This is the pre-refactor guide, preserved as an account of stages 12–28 and later
features. Paths and commands below describe the old layout. Use the current
[game guide](../gameplay.md), [validation commands](../validation.md) and
[subsystem map](../architecture.md) for the maintained implementation.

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
[controller setup](CONTROLLERS.md) for SDL3 installation and diagnostics.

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

## Rebuilding and checking the fight

The packaged `assets/fight` bank supplies the original input, move, AI,
contact, score, and results tables, 96 indexed pose slots, HUD and feedback
art, and floor shadow rows. The fight's CPU and Metal renderers share an
indexed compositor. The sound worker uses the same four music voices and
fifth effect voice for both game modes.

~~~sh
python3 extract-retail-fight.py
python3 extract-retail-bonus-sounds.py --fight-bank
python3 tools/test-retail-fight.py
raco test fight/tests/*.rkt campaign/tests/*-tests.rkt
IKPLUS_TEST_METAL=1 raco test fight/tests/presentation-tests.rkt campaign/tests/presentation-tests.rkt
~~~

Use the same Racket installation and collections as the launcher. Extraction
uses the sibling R66 reconstruction. Normal play and the Racket tests use
the packaged bank. Pass `--contact-sheet /tmp/ikplus-fight-poses.png` to the
fight extractor to inspect all three colors and both facings with Pillow.
The [ball bonus progression plan](BALL-BONUS-PROGRESSION-IMPLEMENTATION-PLAN.md)
documents the round schedule, score transfer, and timed bonus phases.
The campaign replay drives both the keyboard and controller input paths
through the first ball and bomb bonuses. It checks that white keeps 400
ball points on returning to round 4 and that the bomb turn resumes at
round 7. The headless tests also run all eight difficulty settings to all
64 spawns.

## Rebuilding and checking the bomb bonus

The packaged `assets/bomb` bank contains the R66 parent body, 39 fuse entries,
32 fragment frames, the sparse kick strip, and spawn/motion tables. Normal
play needs no Python or Amiga source checkout. With the sibling
`amiga/ikplus-amiga-source-r66` reconstruction present, check or rebuild it:

~~~sh
python3 extract-retail-bomb.py --check
python3 tools/test-retail-bomb.py
python3 tools/make-bomb-contact-sheet.py
raco test bomb/tests/bomb-tests.rkt campaign/tests/replay-tests.rkt
~~~

The generated `assets/bomb/contact-sheet.svg` shows all fuse and fragment
frames, the sparse kick strip, and both fighter kick poses for visual review.

The bomb model advances on the 50 Hz service. Foreground fighter publication
occurs every four services in normal play and every five after a hit. Published
fighter masks detect fragment hits; a separate kick mask tests the old parent
drawing. Effects use the existing audio worker at fixed Amiga period 358.
See [the bomb implementation plan](BOMB-BONUS-IMPLEMENTATION-PLAN.md) for
source addresses and timing boundaries.

## Rebuilding and checking the title

Run the idle sequence quickly with `racket tools/attract-smoke.rkt --cycles 10`.
Pass `--native metal --fullscreen --sound` to watch normal-speed cycles on
macOS, or `--native raster` to use the CPU renderer. The native smoke test uses
a temporary Top 50 file. Run `racket attract/tests/window-tests.rkt` to check
keyboard and controller takeover through the game window.

The packaged `assets/title` bank contains the four-plane graphics and
tables extracted from the R66 Amiga listing. Regenerate it with
`python3 extract-retail-title.py` from this directory. The extractor
uses the sibling `amiga/ikplus-amiga-source-r66` directory by default.
Normal launches use the packaged bank.

Use the matching development `raco` for these checks.

~~~sh
python3 extract-retail-title.py --check
python3 tools/test-retail-title.py
raco test title/title-tests.rkt
racket tools/title-capture.rkt /tmp/ikplus-title-preview
~~~

The offline capture writes checkpoint PNGs, a contact sheet, and a timeline
with stage counters and palettes. Use a new output directory. Options include
`--layout B`, `--seed 6536`, `--particle-start 1`, and `--all` for a PNG per
tick. The live and offline renderers use the same indexed framebuffer.
The title script runs at 50 Hz. The foreground fighters and their delayed
copies update together every five ticks (100 ms), based on the first
silhouettes in the recording. The port uses a deterministic seed for fighter
choices and particle paths. [Amiga title recording](https://youtu.be/lRNl-cDleRs?t=46)

The live smoke test plays all six effects at one early-round pitch,
then replaces a clang with a late-round cry and clears the active voice.
Use the development Racket with both collections on PLTCOLLECTS. The
package and native-library setup is the same as for the game.

~~~sh
racket tools/audio-smoke.rkt --live --gain 0.15
racket tools/audio-smoke.rkt --wav /tmp/ikplus-pcm-probe.wav
racket tools/music-smoke.rkt --wav /tmp/ikplus-music.wav --seconds 30
racket tools/music-smoke.rkt --wav /tmp/ikplus-voice0.wav --ticks 200 --solo 0
racket tools/music-restart-smoke.rkt --count 20
~~~

The music smoke tool also accepts `--trace register-writes.csv` and
`--effect-script events.json`. The script is a sorted JSON array of objects
with `frame`, `id`, `period`, and `volume`. Frame positions are 48 kHz output
frames; effect IDs are the original decimal IDs, periods are 292–427, and
volumes are 0–64. `--live` plays for a bounded duration without creating a
WAV. The tool refuses to overwrite an existing WAV or trace. `--solo 0` through
`--solo 3` isolate music voices; `--solo 4` isolates the effect voice.
The restart smoke tool opens the native device and performs real reserve,
collection, and drain cycles without a window. It is silent by default.
Its times describe software preparation and collection; they are not native
underrun counts or a speaker-latency measurement.

Run `python3 tools/test-retail-music.py` and
`python3 extract-retail-music.py --check` to check the embedded score and
sample ranges against the R66 source. Normal playback loads the verified
`assets/music` bank and does not need the research checkout.

Development checks include 816 sample-rate conversions with the exact
Paula ratio, both recovery animations, and a worker backed by a simulated
stalled device. Set IKPLUS_TEST_NATIVE_AUDIO=1 when running
audio/sample-bank-tests.rkt to include libsoxr verification.
In the initial Metal smoke traces, game-side audio submission took at
most 0.014 ms. The instrumented Core Audio test counted 174 callbacks with
partly filled buffers using intermittent writes and one using the
continuous stream. The continuous probe measured about 10.4 ms at p95
from command publication to the first native submission. This measure
covers the software path through libao.

On macOS, **R** queues roughly 160 ms of upcoming music before the restart's
full garbage collection. Gameplay
resumes once that temporary reserve drains to normal depth. The worker
then maintains its normal 10 ms writes. Music and effects share one
stereo PCM stream, with the fifth effect voice centered in the mix. The Amiga
had to interrupt music on AUD3 for effects; this port lets that music voice
continue playing.
The soundtrack renderer follows the source's sequencer and digital sample
timing. Analog Amiga filtering and exact DMA/Copper timing await comparison
with an original-game capture; the reconstructed catalogs are not a recording.
See [the music implementation plan](MUSIC-IMPLEMENTATION-PLAN.md) for the
original sequencing rules and fidelity limits.

## Stage 28 — separate fighter and shield collision screens

Stage 27 detected contact by intersecting projectile PNG alpha with the
visible fighter and shield PNG alphas directly. The original game instead
draws those two targets into **separate 320×200, one-bit collision screens**:
40 bytes per scanline, or **8,000 bytes per screen**. Pointers at `$96CC`
and `$96D0` select the fighter and shield screens; the buffers themselves
are among the four double-buffered areas at `$66E20`, `$68E20`, `$6AE20`,
and `$6CE20`.

Stage 28 reconstructs the native **bit arrangement and collision algorithm**:

1. Convert the current fighter pose and shield graphic into separate packed
   8,000-byte masks, using the original X/Y tables and fighter mirroring.
2. Combine each projectile's four source planes into its 16-bit silhouette,
   place that at the top of a 32-bit word, and rotate right by the lower four
   bits of the original blitter X. Do this for **12 scanlines**.
3. Read the two 32-bit scene words at the aligned destination position and
   accumulate two independent intersection fields, **D0 = fighter** and
   **D1 = shield**. D1 takes priority if both have a nonzero intersection.
4. Retain the original early collision gate **119 ≤ blitter X < 270** and
   the rule that an already-deflected ball cannot immediately collide again.

An important coordinate correction also emerged: the original shared
blitter at `$1BB5C` subtracts four bitplane bytes, **32 visible pixels**,
from the projectile destination. The earlier model had incorporated this
offset for fighters, shields, periscopes and leaves, but **not balls**.
Projectile drawings and their collisions now use the physical screen
coordinate *blitter X − 32*. The collision eligibility gate continues to
use the **unadjusted** blitter X as in the retail code.

**Accuracy boundary:** The packed-buffer *layout, word operations, X gate,
coordinate conversion, and shield-first result ordering* are based on
original 68000 instructions. The mask contents still come from the
packaged visible-alpha sprites, not from an initialized emulator RAM
snapshot. The original 12th projectile row is therefore currently zero;
the visible sprites have 11 rows. Likewise, any temporal effects of the
retail double buffers or mutable source bitmap are not yet reproduced.
Stage 28 should be called a **retail collision-buffer model**, not a
byte-for-byte reproduction of the live game's collision masks.

To launch the regular playable stage, or check the reconstruction without
running its GUI:

```sh
racket main.rkt
python3 physics/verify_retail_collision_buffers.py
python3 validate.py
raco test physics/ikplus-ball-tests.rkt physics/ikplus-shield-tests.rkt
```

The independent Python verifier reproduces the original gate and 32-bit
word intersections, then compares them against a second, per-pixel oracle
in **108,864 cases** spanning all seven poses and all 72 bundled projectile
silhouettes. It also checks critical opcodes against the unpacked retail
image when available. Those tests do not replace the outstanding Racket
and emulator visual check. All Stage 27 ambient animations, captures and
artwork remain otherwise unchanged.

---

## Stage 27 — the tiny crawler erases fallen leaves

The Amiga retail executable does **not** need an additional large worm to
explain the reported leaf-eating effect. The type-3 crawler at `$1992C`
has two original routes (sites **3** and **6**) at **Y=108**, crossing the
strip where leaves come to rest at Y=108–112. Sites 4 and 7, by contrast,
run at Y=100 and Y=98 without intersecting those landed leaves.

The important overlooked mechanism is **sprite cleanup** at `$19904`:
when the crawler advances, `$19B92` restores **five scanlines, 32 pixels
wide**, directly from the *original* background at `$2C5CA`. The left edge
is rounded to the painter's 16-pixel X address before the shared -32-pixel
offset. Consequently, any leaf pixels in that rectangle disappear and
are never redrawn in the retail game. This can happen even though the
leaf's entry still occupies one of the sixteen slots `$19BD8..$19C18`.
It is an incidental but effective leaf-eating animation, not a separate
artificially drawn caterpillar or a dedicated leaf-removal routine.

Stage 27 now reproduces that interaction in the standalone demonstration:
landed leaves retain a 16×2-pixel visibility mask (32 bits); the previous crawler
footprint clears the intersecting portions of that mask on each 50-Hz
tick. Even a half-erased leaf stays half-erased. Flying leaves and the
existing periscope, fish, spider, bird, and Pac-Man graphics are not
modified. We have **not** found a 30-leaf threshold in the Amiga code:
the authentic landing-buffer index wraps modulo 16, and the ordinary
event scheduler chooses the crawler independently of leaf accumulation.

For a quick live inspection, or an automatic evidence recording:

```sh
racket main.rkt --ambient leaf-eater
racket main.rkt --leaf-eater-capture
```

The 768-frame capture (15.36 seconds) displays four separate 320×200
panels at 50 Hz. The upper pair use the leaf-crossing crawler paths 3
and 6; the lower pair use higher control paths 4 and 7. To ensure the
interaction can be inspected immediately, each panel begins with the
same *diagnostic* 16-leaf pile, using authentic tree-side spawn X
columns and original landing heights. It does **not** claim that the
original event scheduler spawned sixteen leaves simultaneously.
The command saves numbered PNGs, `frames.csv`, and a playable `view.html`
in a new `leaf-captures/leaf-eater-001/` directory and exits. F1
Diagnostics provides a matching capture button and a single-crawler
"Retail crawler eating a leaf pile" button. The older procedurally
drawn large caterpillar remains available **only** as a clearly marked
unverified legacy hypothesis, not part of automatic gameplay.

`python3 validate.py` checks the cleanup instruction bytes, 16-slot
buffer, X-address alignment, negative control paths, source integration,
and all previous sprite/capture regressions; it passes in this build.
`raco test background-animations.rkt` and
`raco test ambient-animations.rkt` provide additional runtime assertions.
This environment lacks Racket and a macOS GUI, so a user capture is still
required for the final visual check.

---

## Stage 26 — original Pac-Man cameo and independent 256-frame capture

The Amiga executable has a **separate scenery animation type 6**, at
`$19ED8..$1A00A`. The hidden `PAC` command activates this Pac-Man cameo.
Its four traversal phases are indexed by `$1891A`; each has an original
X starting position, destination, direction and Y position in the tables
at `$19E68..$19E86`. Mouth animation uses ten original frame pointers
in `$19E88` (leftward) and `$19EB0` (rightward), all drawing eight rows.
The mouth and X advance together every **second 50-Hz tick**. When one
traversal ends, the retail routine increments the phase modulo four, then
stops; it does not automatically draw the next pass immediately.

| Phase | Motion in original full-pixel X | Original Y | Stops after |
| --- | --- | --- | --- |
| 0 | right, 16 → 96 | 108 | 160 ticks |
| 1 | left, 96 → 16 | 108 | 160 ticks |
| 2 | left, 352 → 322 | 100 | 60 ticks |
| 3 | right, 306 → 352 | 100 | 92 ticks |

The on-screen sprite starts 32 pixels to the left of the X counter, just
as in the other retail blitters. Endpoints are *not drawn*. The two right
paths are briefly visible from the edge and are partly obscured by the
retail scene stencil. The extractor now appends **2,400 color-corrected,
pre-masked 16×8 cells** to the existing bird atlas, producing a
**320×4667** image. The entire former **320×3707** image, including all
approved birds, remains byte-for-byte unchanged. No procedural substitute
sprite or independent shader is used.

To watch one path near the right shore, or record all four independently:

```sh
racket main.rkt --ambient pacman
racket main.rkt --pacman-capture
```

`--pacman-capture` uses the CPU renderer by default, activates the four
phases concurrently in separate 320×200 panels, records **256 successive
50-Hz ticks** (5.12 seconds), exports PNG files plus CSV and local HTML
viewer, and exits. This deliberately starts the four passes simultaneously
for inspection, unlike the retail event dispatcher. Results are placed in
the first available `pacman-captures/pacman-001/` directory (then `-002`,
etc.), with `frame-0001.png` through `frame-0256.png`, `frames.csv` and
`view.html`. Captures are never overwritten. F1 Diagnostics adds
**Show all retail Pac-Man paths + record 256 frames** and a single-pass
**Retail Pac-Man (8-row sprite)** button. Select only one of the
`--periscope-capture`, `--ambient-capture`, `--bird-capture`, and
`--pacman-capture`, and `--leaf-eater-capture` modes.

Run `python3 validate.py` to check the original executable pointers and
motion tables, all 2,400 new cells against an independent indexed-art,
stencil and raster-color reconstruction, preserved bird/fish/spider/crawler
pixels, and capture wiring. `python3 make-ambient-preview.py` also creates
`pacman-preview-2x.png`, a static four-panel montage from original artwork.
For a Racket installation, run `raco test ambient-animations.rkt` and make
a short GUI capture to confirm playback and exported files. Racket and a
macOS display were not available in this build environment, so that final
GUI smoke test is outstanding.

The **tiny crawler** remains scenery type 3 and is unchanged. The earlier
optional *large leaf-eater* preview is still explicitly unverified; type 6
is the distinct Pac-Man cameo, not evidence of a second large worm.
Existing water, leaves, foam, periscopes, gameplay and bird behavior are
unchanged, except that an occasional type-6 event can now enter the demo's
deliberately simplified ambient scheduler.

---

## Stage 25 — original flying birds, four-variant capture

This stage reconstructs the missing **type-1 flying bird** in the Amiga
scenery dispatcher, completing the four ambient animation types. The retail
update code at `$193E6..$19448` moves the original half-width X counter
one unit every fourth 50-Hz tick. Eight sites have their own starting X/Y,
travel direction, terminal X and color bit. The renderer at
`$1954E..$19694` combines **four silhouettes**, each with four
X-dependent bitmap phases and five scanlines, stored at `$1944A`.

`extract-retail-ambient.py` reads those exact 80 original 16-bit mask words
and eight placement records. For each of 8 locations × 4 silhouette choices
× 179 possible X counters it reproduces the retail 32-bit rotation,
location-sensitive scenery stencil `$1A324`, edge clipping and destination
scanline Copper color. The resulting atlas is **320×3707** with **5,728
bird cells** appended after the existing fish, crawler and spider images.
The original first 2,272 atlas rows were compared byte-for-byte with
Stage 24 and remain unchanged. Likewise, water, periscopes, leaves,
gameplay and the existing 1024-frame ambient capture are preserved.

To inspect a single bird or automatically record all of them:

```sh
racket main.rkt --ambient bird
racket main.rkt --bird-capture
```

`--bird-capture` selects raster rendering by default, advances 1,024
consecutive ticks at 50 Hz, exports the four-panel PNG sequence, and quits
automatically. The longest original bird flight takes 712 ticks, so every
site traverses its full path before recording ends. All **eight sites** are
active together for each of the four original silhouette variants:

| Panel | Recorded birds |
| --- | --- |
| Top left | All eight sites, variant 0 |
| Top right | All eight sites, variant 1 |
| Bottom left | All eight sites, variant 2 |
| Bottom right | All eight sites, variant 3 |

Frames are written to the next available `bird-captures/birds-001/` (or
`birds-002/`, etc.) with `frame-0001.png` through `frame-1024.png`,
`frames.csv`, and a dedicated `view.html` player. The CSV `pose` column is
the actual retail *half-width X counter* for birds; `cycle` identifies the
silhouette variant. All prior captures are retained. **F1 Diagnostics**
also has **Show all retail birds + record 1024 frames** and **Retail flying
bird (5-row masks)** buttons; the former records without auto-quitting.
Do not combine `--bird-capture` with the periscope or other ambient capture
flags.

Use `python3 validate.py` to check the original executable tables, all
5,728 bird cells against an *independent two-word rotate-and-mask model*,
the unchanged earlier atlas rows, and CLI/recording wiring. Run
`python3 make-ambient-preview.py` to regenerate the four-effect
`ambient-preview-2x.png` visual check. With Racket installed, additionally
run `raco test ambient-animations.rkt`. The release was prepared without
Racket or a macOS window; the live renderer and automatic PNG export still
require the target-machine smoke test. Event frequency and gameplay
suppression remain approximate in the standalone demo; sprite tables,
motion, masking and destination palette are taken from retail code.

---

## Stage 24 — correct jumping-fish masking after repeated jumps

The complete 1024-frame Stage 23 capture revealed fish sprites in front of
the right torii pillar. The screenshot pixels matched the packaged atlas,
but the atlas had been generated using a different horizontal position from
the one used by the live 50 Hz animation **after the first jump**.

The verified Amiga 68000 code accumulates both displacements in register
`$18852`: `$19AFE` shifts the fish 4 half-width units at pose 6, and
`$19AC0` shifts another 8 at the end of every 20-pose jump. Consequently
each completed jump moves 12 half-width units, not 8. The atlas extractor
now uses `12 * cycle + (4 if pose >= 6 else 0)` and generates a new
`assets/retail_ambient_atlas.png` with its retail stencil sampled at the
*actual* screen position for each repeated pose.

The old mismatch was 8, 16, or 24 screen pixels after one, two, or three
completed jumps. In `ambient-002.zip`, 3,140 opaque fish pixels appeared
inside the right pillar across the fish panels. The correct original
mask excludes this pillar. No runtime motion, rendering order, shaders,
water, periscopes, spiders, crawlers, or gameplay code needed changing.

`ambient-preview-2x.png` now displays the corrected fish at site 8, moving
left on its first repeat, alongside the unchanged spider/crawler examples.
`fish-pillar-mask-comparison.png` enlarges that exact fish pose with the
Stage 23 and Stage 24 masks side by side; this is an isolated offline
comparison on the unchanged backdrop, not a screenshot of the running game.
`validate.py` checks the cumulative positions against every one of the
2,560 fish atlas cells and tests the blocked pillar region. Racket unit
tests also check actual animation coordinates on specific repeat ticks.

Regenerate the comparison with `python3 make-fish-pillar-comparison.py`.
Run `python3 validate.py` and, on a Mac with Racket/Skia installed,
`raco test ambient-animations.rkt`. Re-record with
`racket main.rkt --ambient-capture` to inspect the corrected background.

---

## Stage 23 — spider threads and a four-panel, 1024-frame capture

The original spider routine at `$19790..$19806` draws seven rows into the
framebuffer in place. Once frame 6 has revealed the complete spider, every
new downward position leaves the central pixel of the previous top row
behind, producing a one-pixel thread from its starting site to the moving
body. Stage 22 drew only the seven-row atlas cell, losing the retained
pixels. Stage 23 draws that anchored silk segment before the body, using
the original location-specific color bit and scanline Copper palette;
it shrinks again as the sprite ascends. The fish, crawler, leaves, water,
periscope textures and game mechanics remain unchanged.

To record every **fish, spider and tiny crawler** location together, run:

```sh
racket main.rkt --ambient-capture
```

This automatically selects the raster renderer when it would otherwise
default to Metal, starts each original location at the same logical tick,
records **1024 consecutive frames at 50 Hz (20.48 simulated seconds)**,
exports them as lossless PNGs, and quits. A debug button in F1 Diagnostics
starts the same capture without quitting. The duration covers the slowest
original crawler path (960 ticks), all spiders and every fish repeat.

Each 640×400 capture frame contains four separate 320×200 panels:

| Panel | Content | Locations |
| --- | --- | --- |
| Top left | Fish moving left | All 16 |
| Top right | Fish moving right | All 16 |
| Bottom left | Spiders lowering and rising, including silk | All 8 |
| Bottom right | Tiny crawlers moving horizontally | All 8 |

All panels use the same recorded shoreline/sunlight frames and source art,
with projectiles/fighter hidden. Captures go to a new numbered directory,
starting at `ambient-captures/ambient-001/`, containing `frame-0001.png`
through `frame-1024.png`, the complete pose/placement/thread log
`frames.csv` (including inactive locations), and `view.html` (local playback,
seek, slow motion). Each new capture preserves earlier directories, and
canceling does not delete partial captures. Use `--renderer gpu` explicitly
if testing the GPU capture path. Do not combine `--ambient-capture` with
`--periscope-capture`.

Run `python3 validate.py` for the binary-derived geometry and source checks.
Unit tests for the capture scheduler, spider thread anchor, and longest
crawler live in `ambient-animations.rkt` (`raco test ambient-animations.rkt`).
Racket/Skia is not installed in this packaging environment, so the app's
GUI animation and PNG exporter must be exercised on the target machine.

---

## Stage 22 — jumping fish, lowering spiders, tiny crawler and water foam

This pass adds the four background-animation families requested after the
successful Stage 21 periscope capture. **The Stage 21 periscope texture and
the successful animated sun/shoreline atlas are unchanged byte-for-byte.**

### Three authentic sprite/raster animations

The original unpacked Amiga executable defines a four-way scenery dispatcher
at `$1922C`. Three of its separately tracked kinds are now reconstructed:

| Effect | Retail update routine | Source / behavior | Source positions |
| --- | --- | --- | --- |
| **Jumping fish** | `$19A04..$19B68` | 20 poses per direction, two strips at `$1CA5C` / `$1D31C`; jumps advance in three- or four-tick steps, with a four-unit shift at pose 6 and eight-unit shift on each repeat | 16 X/Y sites `$199D4/$199E4`, optional repeat flags `$199F4` |
| **Spider** | `$196A2..$19818` | Two original seven-scanline **bitmask** poses `$1981A`; initially revealed one row at a time, then lowered using `$1985A/$198AC` displacement tables | Eight X/Y sites `$19376/$19396`, frame limits `$1936E` |
| **Tiny crawler** | `$1992C..$199CA` | Original 12-pose 16×5 cells at `$1DDBC`; next pose every fourth retail tick; +3 half-width X units per loop until the original endpoint | Eight X/Y sites `$19376/$19396`, endpoints `$199CC` |

`extract-retail-ambient.py` reads the packaged indexed Amiga sprites and
the **original screen stencil** at `$1A324`. It prepares one **320×2272**
RGBA atlas with 2,560 fish cells, 960 crawler cells and 320 spider cells.
Fish and crawler pixels are pre-masked for their exact drawing position;
the spider's bitplane-index-0/1 replacement is reconstructed from the 68000
bitmask words. RGB colors come from the destination raster line's original
Copper palette. All graphics are uploaded **once**, on both CPU and GPU
paths. There is no shader or per-frame image conversion.

`ambient-animations.rkt` maintains a separate fixed-50-Hz state; neither
its timer nor its deterministic scheduler changes the verified ball, fighter,
leaf, periscope or wave simulations. The arcade source can interrupt or
reverse a spider according to game modes; our standalone demonstration uses
the usual down-then-up progression instead. The retail dispatcher also
suppresses these events in bonus modes 5 and 7, whereas this prototype
deliberately demonstrates them during the bonus minigame.

**Important identity note:** the 12-pose tiny moving object is authentic,
but calling it a *worm* is only a visual interpretation. The separate, large
leaf-eating caterpillar is **not** established from the retail executable;
the earlier procedurally drawn leaf-eater remains a button-only,
explicitly unverified illustration. The original retail falling leaves are
not modified.

### Water foam/sparkles — original bitmap writes

The water routine at `$18F44..$1918E` writes **eight changing bitplane-zero
bytes** at **twelve sites**, four of which are mirrored. These are separate
from the 21-row sunlight reflection and 18 shoreline mask writes reproduced
in Stage 18. `extract-retail-foam.py` extracts all **64+32+64** original
position offsets from `$18E04/$18E84/$18EC4`, and stores the original
indexed backdrop and a tiny **16×200 Copper-color lookup image**.

`foam-animations.rkt` reconstructs each of the eight mask-byte XOR equations,
including the special `#xC3` XOR and `#xDF` AND. On each fixed tick it
replaces bitplane zero for the affected pixels, preserving the other
bitplanes, including any animated shoreline mask overlapping the write.
Its 96 pixels are submitted as one batched `draw-atlas!` call, with a lookup
texture that was uploaded once. None of the sun-reflection source pixels are
overwritten. The original `$608` noise byte and related phase seeds are not
synced to the retail gameplay state, so **the positions selected when a
byte becomes zero are deterministic approximations**, not an exact replay.

### Try the new animation

```sh
racket main.rkt --fullscreen --ambient fish
racket main.rkt --fullscreen --ambient spider
racket main.rkt --fullscreen --ambient crawler
```

Each flag starts the indicated effect immediately, with no separate debug
window, at a fixed retail location for repeatable comparisons. It then
continues normal optional ambient scheduling. Alternatively, press **F1**
and use the three new **Retail jumping fish**, **Retail lowering spider**
and **Retail tiny crawler** buttons. The existing **periscope-capture** mode
is preserved for comparisons and exits automatically after 512 ticks.

To rebuild and verify the pixel sources:

```sh
python3 extract-retail-ambient.py
python3 extract-retail-foam.py
python3 make-ambient-preview.py
python3 validate.py
```

If the unpacked executable is available outside the distributable package,
the two extractors also accept `--retail-image ../retail_ikplus_unpacked.bin`
to verify every source address, mask word, and placement table directly.
`ambient-preview-2x.png` shows the fish, spider and crawler at actual screen
locations with diagnostic yellow outlines and magnified sprite insets.

**Verification:** all Python pixel-table, stencil, color, and integration
checks pass. This environment does not have Racket or a macOS Metal window,
so the live Racket/Skia animation still needs a visual run on the target Mac.
The historical notes below describe earlier stages, including effects that
were still unimplemented *in those earlier stages*.

---

## Stage 21 — fixed the periscope masking error exposed by the capture

The 512-frame Stage 20 capture showed that most periscopes were being
artificially clipped, with locations 1 and 3 nearly or entirely invisible.
Reviewing the original Amiga 68000 routine revealed the cause:

- `$1BB32` computes `D3 = D2 + D6` to test whether the sprite would extend
  beyond the bottom of the screen. **`$1BB46` then resets `D3 = D2`.**
- `$1BBA0` subtracts 16 from the reset Y before computing the address of the
  original 1-bit periscope stencil at `$1A324`.
- Consequently the correct mask origin is **`sprite Y - 16`**, not
  `sprite Y + sprite height - 16` as used in Stages 17–20.

That off-by-height lookup put the nine-pixel body mask nine rows too low, where
the shoreline obscured sprites that should have appeared in the water. The
four-pixel wakes were likewise masked four rows too low. This release rebuilds
all **240 retail location/pose/wake cells** in `assets/background_effects.png`
using the corrected mask row. It preserves the original source pixels, their
Copper colors, the source mask bytes, X positions, timing scripts, and all
Stage 20 frame-capture functionality. The animated sun and shoreline are
unchanged.

Re-record with the same command:

```sh
racket main.rkt --periscope-capture
```

The command starts all eight scripts simultaneously, saves 512 successive
frames with `frames.csv` and `view.html`, then exits. A new numbered output
directory is created, preserving previous captures. The first image to check
is around frame 50; unlike Stage 20, the periscopes at locations 1 and 3
should be clearly visible. The same test is available from the debug window.

`python3 validate.py` now tests the corrected stencil address separately
from the extractor, checks every packed output pixel, and guards the exact
locations that the Stage 20 capture exposed.

The test submodule in `background-animations.rkt` explicitly requires
`racket/list` for `make-list` (which is not exported by `racket/base`).

---

## Stage 20 — simultaneous retail periscopes and 512-frame recording

**New command line option:** Run this from the extracted project directory:

```shell
racket main.rkt --periscope-capture
```

The game starts eight periscopes **simultaneously**, one at each of the eight
retail locations, using all **eight different original animation scripts**
(script 0 at location 0, ... script 7 at location 7). Small digits 0–7
identify them. The capture records **512 consecutive 50 Hz simulation
ticks** (10.24 seconds) and then the program **exits automatically**.
Analysis of the retail scripts confirms that their last termination is on
tick **411**, so the recording includes the entire animations and their
disappearance. The capture mode defaults to the **raster renderer**, avoiding
GPU drawable acquisition merely to make a debugging recording; use
`--renderer gpu` explicitly if you want to observe the live Metal path.

The same operation is available interactively: press **F1**, then
**Show all periscopes + record 512 frames** in Diagnostics. It resumes
a paused round if necessary. In this mode the game stays open after capture.

Each run creates a separate directory, such as
`periscope-captures/periscopes-001/`, **next to `main.rkt`**, containing:

- `frame-0001.png` through `frame-0512.png` — native **320 × 200 PNG**
  images of the backdrop, actual sampled water effects and all eight
  periscope sprites. Fighter, balls and leaf sprites are omitted from these
  saved frames to expose the waterline; the normal game remains intact.
- `frames.csv` — one row **per location per tick** (4096 rows), with
  original script/location identifier, corrected screen coordinates, pose
  (including the `FE` probe and `END` state), and wake frame.
- `view.html` — a standalone local viewer with play/pause, single-frame
  stepping, scrubbing and quarter/half/normal/double-speed playback.

The capture copies *immutable periscope states and actual water animation
indices at every 50 Hz tick*. It then replays them using the **same Skia
atlas rectangles as the on-screen renderer** into a temporary CPU surface
and saves lossless PNGs. Thus coalesced GPU callbacks cannot silently omit
animation poses, and the recording does not depend on macOS screen capture
or GPU pixel readback. **PNG export occurs afterward** in small GUI batches;
the in-game simulation is suspended for export, then resumes in interactive
mode. A command-line capture reports its output directory to the terminal
and exits with code 0 on success, nonzero on failure. The output is not
written over on repeated runs.

Please send back the generated capture directory as a ZIP, or selected
frames and `frames.csv`. That will let us inspect the actual pose, waterline,
wake and stencil at each frame without guessing from screenshots.

Stage 19's artwork, original Copper colors and stencils are unchanged. This
stage adds **debugging only**, not a new periscope placement correction or
a claim that eight periscopes naturally appear together in the retail game.
It exercises eight script/location pairs, not all 64 possible pairings.

The non-GUI checks are:

```shell
python3 validate.py
raco test background-animations.rkt water-animations.rkt
```

This development environment has no installed Racket, so the in-app PNG
capture and automatic exit still need a macOS runtime check.

---

## Stage 19 — periscope color indices and mask addressing

The Stage 18 water animations are unchanged. This revision fixes two
periscope-specific discrepancies found in the screenshot supplied by the
tester and the original Amiga 68000 routine `$1BB12/$1BC26`:

1. **Preserve the sprite's four original color bitplanes.** Stages 16–18
   substituted index `1 -> 6` (water blue), `4 -> 1` (light grey), and
   `2 -> 10` (pink). The ocean-colored stalk therefore disappeared into the
   surrounding sea, leaving disconnected light and pink fragments. The
   original renderer copies these color indices *without substitution*.
   Stage 19 now applies the recovered Amiga Copper palette at the actual
   destination scanline of every masked body/wake sprite. The fallback
   unmasked reference cells use the palette at row 90. Leaves retain their
   previous colors and behavior.
2. **Read periscope mask bits as contiguous memory.** At the eighth retail
   location the nominal stencil X is 330, but the 68000's mask address
   calculation does not clip at pixel 319: it advances into the following
   mask row. Our Python atlas builder previously rejected *all* mask bits at
   this location, incorrectly erasing all 22 body poses and seven wake cells.
   The corrected builder follows the original 4000-byte mask's linear address
   calculation, while the on-screen X remains **298**, as established in
   Stage 18.

All **240 location-specific pre-masked cells** in
`assets/background_effects.png` have been regenerated, with no new GPU
shaders, textures, runtime allocations, or rendering calls. The old
`assets/background_effects_stage18.png` remains *only* as a reference for the
offline comparison and is never loaded by the game.

`periscope-stage18-vs-stage19.png` compares three authentic source poses at
three of the eight locations with the previous art. Regenerate it using
`python3 make-periscope-comparison.py`. A rebuilt `scenery-preview-3x.png`
shows the updated periscope in the Stage 18 animated-water scene.

`python3 validate.py` checks every masked pixel's alpha *and resulting RGB*,
all 22 now-visible poses at the formerly discarded far-right stencil,
the water atlas, shield/fighter positions, and the existing math/audio
invariants. Also run `raco test water-animations.rkt background-animations.rkt`
and `racket main.rkt` where Racket with Skia is installed. Live Metal/
original-emulator visual comparison is still pending; the recovered Copper
palette might be altered by runtime register writes in parts of the retail
game. No claims are made about the unimplemented foam, jumping fish, or
spider events.

---

## Stage 18 — animated sunset reflection, shoreline, and corrected scenery X

This revision follows the **actual Amiga retail 68000 water animation code**,
not a synthesized sine wave or a GPU shader. It implements two continuously
running subroutines found by disassembling the verified unpacked game image:

- `$18CE2`: a **64-pixel-wide, 21-row sun reflection** at `(128,78)`, with a
  separately selected wave shape for each row and the original stone-edge
  bitmask on row 98. The nine 16-byte retail wave patterns and their 21 × 12
  lookup tables are preserved in `assets/retail_water_tables.json`.
- `$18DC2`: **18 shoreline wave points** along both water edges.
  Each eight-pixel row changes through the original low/high masks, preserving
  the unmoving backdrop's relevant bitplanes.

Both effects advance using `$18C7E`'s **25 Hz phase updates within the 50 Hz
game simulation**, including the slow `$191A0` phase adjustment. A small,
precomputed `assets/retail_water_atlas.png` (576 × 39 pixels) contains nine
variants for every sun row and shoreline point. Runtime Skia draws those
rows with just **two batched `draw-atlas!` calls**, on the existing CPU or
Metal rendering surface. No shader, frame-by-frame image allocations, or GPU
readbacks are required. The custom tables and atlas can be regenerated with
`python3 extract-retail-water.py` without possessing the retail executable;
`--retail-image /path/to/unpacked.bin` re-extracts and verifies the source
tables against the known SHA-1.

**Scenery placement correction:** the shared blitter `$1BB5C` subtracts
**four bitplane bytes = 32 screen pixels** from both the leaves and the
periscope destination. Earlier stages applied the initial +32 offset without
applying the final −32. Stage 18 keeps simulation X coordinates and the
location-dependent periscope mask lookup unchanged, and draws these sprites
32 pixels to the left. The eight true displayed periscope X positions are
`32, 0, 96, 128, 208, 224, 240, 298` (rather than Stage 17's
`64, 32, 128, 160, 240, 256, 272, 330`). The corresponding corrected leaf
starting positions range from approximately 235–310. The masking atlas
continues to use the original coordinates, not the visible positions.

`scenery-preview-3x.png` now contains a particular deterministic animated
water frame as well as corrected leaf/periscope placement. It is an **offline
preview, not a screenshot of the running Racket/Metal build**. The existing
`periscope-mask-comparison.png` has likewise been regenerated at the new
visible position.

**Not yet implemented:** the *separate* `$18F44` foam/sparkle writes at the
shore and other intermittently scheduled ambient events (jumping fish,
spiders, tiny crawler, larger leaf-eater). The current standalone scenery
scheduler is not a faithful recreation of retail game-mode probabilities.
Runtime visual verification of Stage 18 still requires Racket and an Amiga
reference. Previous game controls, muted audio, GPU setup, shield/fighter
geometry, projectile collisions, and the optional diagnostics window are
unchanged.

Verify the new atlas against independently regenerated 68000 data, source
dimensions, mask locations and previous physics/audio invariants with:

```shell
python3 validate.py
raco test water-animations.rkt background-animations.rkt
racket main.rkt
```

The first command runs with Python and Pillow; the latter two require
Racket with Skia installed. This build environment has not run the GUI tests.

---

## Stage 17 — original periscope blit mask

**New:** the periscope now uses the original per-pixel AND mask from retail
runtime address `$1A324`. In the original 68000 routines, `$1BB12` chooses
that mask when `A5` is nonzero; `$1BC26` ANDs its 32-bit words with each
rotated sprite bitplane before compositing. Stage 16 skipped this stencil,
allowing parts of a periscope and wake to draw over the stone foreground.
This is particularly apparent at the `(256,90)` *pre-blit mask-coordinate*
location (the corrected visible location is `(224,90)` in Stage 18).

**Exact row counts restored:** the `D6` argument is the number of rows, not
the last row's index. The original draws **9** scanlines for a normal
periscope body, **4** for the water wake, **1** for special script byte
`#xFE`, and **2** for each falling-leaf draw. Stage 16 mistakenly drew
10/5/2/3 rows respectively, overlapping the following source-art rows.

The authentic 4000-byte mask is bundled as
`assets/retail_periscope_mask.bin` (100 rows × 40 bytes). Optional
`extract-retail-periscope-mask.py` regenerates it from the verified unpacked
retail executable when that executable is supplied by the user; the executable
itself is **not distributed**. `extract-background-animations.py` uses the
bundled mask and authentic indexed art to create **240 location-specific,
pre-masked cells** (8 positions × 30 body/probe/wake tiles) in the lower
portion of the existing `assets/background_effects.png` atlas. The top
200 lines preserve the original sprite cells. Only one texture is loaded at
startup; there is **no dynamic pixel readback, masking shader or extra GPU
allocation per frame**. The body/wake scripts and retail X/Y positions remain
unchanged from Stage 16.

`periscope-mask-comparison.png` is an **offline illustration**, cropped to
the supplied troublesome screenshot's source region: left shows the unmasked
9+4-row sprite; right shows the original blitter mask applied. It is not a
capture of Racket/Metal or the retail emulator. `scenery-preview-3x.png` is
the corresponding Stage 17 offline scene, superseded by Stage 18's preview. The output palette role
mapping remains provisional. The mask itself and the sprite source rows are
byte-exact from the verified retail executable.

Run `python3 validate.py` to validate all 240 stencil positions and the
existing non-GUI invariants, and run `raco test background-animations.rkt`
where Racket is available. The periscope's exact visual interaction with the
background still requires a live Racket/Metal run to confirm.

---

## Stage 16 — retail falling leaves and periscope

**New:** the falling leaf and periscope geometry is taken directly from the
unpacked retail Amiga executable's 68000 animation routines. Both effects use
the same fixed **50 Hz simulation clock** as the game, independently of draw
calls. This release supersedes Stage 15's speculative leaf frames, landing
area and stationary periscope placement.

The Stage 15 "14 leaf frames" were actually **fish artwork**. The 68000
leaf renderer at `$19CE4` uses **one small source cell** at `(128,162)` with
two non-transparent source pixels, and the leaf moves by updating its position.
The 16 initial positions come from `$19CA4/$19CC4`, followed by an X offset
of +32. This X is already in **screen pixels**: drawing routine `$1BAFE`
uses a right shift only while calculating the aligned 16-pixel memory word,
preserving the low X bits for the blitter's sub-word shift. The initial
**pre-blit** leaf X values are approximately **267–342**. Stage 18 restores
the shared final **−32px blitter correction**, placing displayed leaves at
approximately **235–310** beside the tree.
Horizontal drift is chosen from a
16-entry signed table; the Y coordinate increments every other 50 Hz tick.
Landed leaf marks are retained in a **16-slot circular buffer** and older ones
are restored to the background when replaced. They reach about Y=108–112,
*not* Stage 15's speculative foreground Y=171–175.

The periscope code at `$1A182..$1A2FE` has eight setup locations at X
**32, 64, 128, 160, 240, 256, 272, 330** and Y 82–90. Stage 18 restores
their **−32px** final rendering offset. Its `$1BB12` blitter
uses half-width X inputs, expanding them when calculating pixel shifts and
memory addresses. It uses eight animation
scripts (including held poses and the special `#xFE` probe), **22 body sprite
poses** (two rows of 11), and a **separate seven-frame water wake**. The
periscope body and wake are composed at their retail relative offsets. The
entire graphics content is extracted pixel-for-pixel from the retail
`bonus_and_ui_sheet` (unpacked image offset `0x1C45C`). The new transparent
`assets/background_effects.png` preserves those pixels with provisional
output palettes; precise source rectangles and limitations are listed in
`assets/background_effects_manifest.json`. The original indexed image remains
as `assets/retail_effects_indexed.png`, so rerunning
`python3 extract-background-animations.py` requires no executable.

**What is still reconstructed:** the simplified standalone scenery scheduler
and independent seeded RNG are NOT the full retail event scheduler; palette
role mapping is visual approximation because the Amiga can change registers
at runtime. The original dispatcher `$1922C` also chooses fish, bird and other
animations, and **suppresses new events in bonus modes 5 and 7**. These
animated leaves/periscope are therefore an *optional showcase* in this bonus
prototype, not a claim that these events occur in the retail bonus round.

**The earlier two-worm hypothesis (resolved in Stage 27):** the executable's
tiny horizontal crawler at `$1992C` has a 12-pose, five-row bitmap sequence
at `$1DDBC`. We once suspected a separate large leaf-eating worm based on
player accounts. Stage 27 identifies the actual mechanism: the small
crawler's ordinary background restoration erases fallen leaves in its path.
The Stage 15 procedural **large leaf-eater preview** remains an explicitly
unverified legacy experiment, not evidence of another retail sprite.

**Testing:** background animations start enabled as an optional demonstration
in both CPU and GPU mode. All existing keybindings, muted audio default,
fighter/shield placements, projectile physics and HUD remain unchanged.
Press **F1** for Diagnostics and use **Show all periscopes + record 512
frames** to inspect the eight scripted animations, or
**Legacy larger caterpillar hypothesis (unverified)** to see the separate old
hypothesis. Press **R** to restart the round and
scenery with pregame garbage collection. **B** still hides/restores scenery.

**Later results:** Stages 24 and 27 identify the crawler's source pixels,
original paths and leaf-clearing behavior. Atari development sheet
`IKIMAGES.NEO` may contain unused art, but we have not substituted any of
it for authenticated Amiga artwork.

Run `python3 validate.py` for pixel-mask, palette, integration, and prior
non-GUI checks. If Racket is installed, `raco test background-animations.rkt`
exercises scenery state. A live Racket/Skia run is still needed to validate
presentation, palette roles, and final animation placement.

---

This is a **playable research prototype for Racket**, not yet a verified
recreation of the complete bonus game. It uses the original Amiga projectiles,
shield graphics, **four original fighter pose frames**, 50 Hz physics, **eight
verified seven-state shield/fighter tables**, and three **original retail Amiga
PCM sound effects**. Fighter collision masks are closer to the real game than
in Stage 2, but automatic collisions are still explicitly provisional.

**Retained Stage 3.1 placement correction:** the tightly cropped right shield
retains the 12-pixel inset of its original 16-pixel sprite source column;
the front shield retains its 4-pixel inset. The left-facing shields, fighter
frames, movement physics, controls, audio, and backgrounds are unchanged.

**Stage 4:** the complete game frame is drawn at the Amiga's native
**320 × 200 pixels** to a persistent offscreen Skia surface, then presented to
the window in one nearest-neighbour upscale. You can run the *same gameplay*
and scene drawing through either Skia raster or a GPU-backed Skia surface.
On macOS the default GPU backend is Metal. No GPU readbacks occur in the
game's presentation path.

**Stage 5:** game-area text now uses the **exact original Amiga retail
8×8 bitmap font**, drawn from its 64-character sprite atlas. It is not an
antialiased system font: each of its 512 source bytes was recovered from the
retail executable and compared with the archived `IKSFX.S` font table.
The game canvas now occupies **its own window**, with a separate, resizable,
scrollable **Diagnostics and controls** window. Closing diagnostics hides it
without interrupting the game; press **F1** with the game focused to reopen it.
The physics, original fighter/shield placement, CPU/GPU paths and 320×200
render target are unchanged.

**Stage 6:** the playable image now contains no debugging instructions.
During play, the original 8×8 font is used for the title and score in the
existing black header at the top of the Amiga frame. On a fighter hit the
title changes to `BONUS OVER - R RESTART`; when all balls are survived it
changes to `SURVIVED +5000 POINTS`. The score remains visible at top right.
These messages no longer cover the gate, tree, or floor. The full control
instructions remain in the separate diagnostics window. This is a clear
prototype HUD, not yet a claim to reproduce the retail game's exact
end-of-round animation.

**Stage 7:** projectile traces and the selection rectangle defaulted to off
and had separate Diagnostics checkboxes and T and O shortcuts. Audio is
**muted by default**, with M still toggling the original samples. The Racket GUI and
Skia `make-font` import clash is removed, diagnostics use one `message%`
per line rather than unsupported multiline labels, and the two stale shield
test assertions after right → up → down now expect state 5 and y=149.

**Stage 8:** pressing R (or clicking Restart in Diagnostics) now runs a
full Racket `(collect-garbage)` **after** replacing the old simulation,
defender, history and score objects, but **before** restarting the 50 Hz
clock. This gives the collector a chance to reclaim discarded per-round
allocations without allowing the collection pause to become gameplay
catch-up time. The render callback-rate counter is reset at the same point.
Persistent Skia assets and GPU rendering surfaces remain intentionally live;
garbage collection does not release them or guarantee that process memory is
immediately returned to the operating system. Physics and input behavior
are unchanged.

**Stage 9:** the black game HUD shows `IK+`, a rounded `FPS xx` counter,
and the score. The placeholder `RETAIL BONUS ROUND` title was removed to
make space. The FPS is the measured **render-callback rate** averaged over
approximately one second (not confirmed GPU presentation/completion timing).
The counter is shown initially and can be hidden or restored with **F** or
its Diagnostics checkbox. When a round ends, the left part of the HUD
changes to `BONUS OVER - R` or `SURVIVED +5000` without overlapping the FPS
or score. All controls, animations, GPU assets and 320×200 scaling remain
otherwise unchanged.

**Stage 10:** the separate Diagnostics window no longer competes with the
50 Hz game loop by updating its labels every physics tick. During continuous
play, diagnostics refresh at **4 Hz** (every 250 ms) while the window is
visible. When hidden, all routine diagnostic formatting and GUI-label updates
are skipped. Explicit controls (e.g., pause, restart or selecting a ball)
update visible diagnostics immediately, and reopening the window with **F1**
forces a fresh snapshot. Neither the simulation's 50 Hz step nor rendering,
the FPS counter, the artwork, or the GPU surfaces were changed.

**Stage 11:** frame-pacing measurements now appear in the **RENDERER** section
of Diagnostics. A preallocated, fixed-size ring stores the last 256 gaps
between completed render callbacks (about five seconds at 50 Hz); only the
4 Hz Diagnostics update computes the 95th percentile and maximum. Additional
values show the maximum observed interval between the GUI timer callbacks,
the number of extra simulation ticks processed in catch-up bursts, CPU
milliseconds spent in Racket's garbage collector since the last R restart,
and how many render gaps longer than 30 ms coincided with an increase in GC
CPU time. That final count is *correlation*, not evidence of causation.
Telemetry is intentionally lightweight when Diagnostics is hidden. Pressing
**R** resets measurements after the deliberate startup garbage collection;
pausing excludes paused time from frame-gap statistics. Game behavior,
graphics, FPS overlay, renderer, and native 320×200 surface are unchanged.

**Stage 12:** adds an **opt-in GUI event profiler** for investigating windowed
stutter. When `--gui-events path.csv` is passed, tracing stays idle until
**R** restarts the game. After the restart's deliberate garbage collection,
R starts a fresh logging receiver, records five seconds of Racket GUI event
timing plus named IK+ timer, render, request, and Diagnostics spans, and then
saves automatically. A background Racket thread retains up to 16,384 completed
events in a preallocated ring; there are **no disk writes during the
five-second capture**. **L** saves an active capture early; closing the game
also saves one if active. Repeated R presses discard an unfinished in-memory
attempt and start a new session. Existing CSVs are never overwritten: repeated
captures use `-2`, `-3`, and so on. The CSV records start time, end time,
elapsed time, source, and event name. The `analyze_gui_events.py` script
summarizes two traces using only Python's standard library. The normal launch
without `--gui-events` does not install the logging receiver and behaves as
before. Tracing itself necessarily adds some overhead; compare
windowed/fullscreen using the *same trace mode*.

**Stage 13:** replaces the provisional **Atari ST development-art colors**
with the **actual 12-bit Amiga color-register values** recovered from the
released IK+ executable. The game's main Copper display list at unpacked
offset `0x05F0` changes colors during the raster scan, so the 320×200 stage
bitmap must be recolored *row by row*. The restored image has the original
pink/red sunset ramp, blue sea and reflection, yellow sun, green foliage and
grey stonework. The balls/head atlas, all four shield pictures and four
currently used fighter frames are recolored with the retail lower-screen
palette. Indices, animation masks, transparency, physics, controls, Metal
GPU presentation, raster presentation and frame pacing are unchanged.

The new `recover_retail_colors.py` documents and reproduces the extraction:
it can re-create all recolored assets using the bundled
`assets/retail_copper_palette.json` and indexed PNGs. The palette manifest
contains **101 Copper color-register writes**, extracted from the verified
retail executable; no executable is bundled. To verify the original palette
again against your own decompressed game image, use
`python3 recover_retail_colors.py --retail-image /path/to/IK+.Image.unpacked`.
Raw four-bit background indices are retained in
`assets/game_background_indexed.png`.

**Stage 14:** corrects a previously omitted **32-pixel leftward adjustment**
in the original Amiga fighter and shield drawing routines. The retail fighter
renderer addresses the framebuffer from `$3BFC = 96 × 160 − 4` bytes, and the
generic shield painter subtracts four bytes at `$1BB5C`. Since a byte covers
eight horizontal pixels of one bitplane, both corrections move the sprites
32 pixels left. All seven shield poses and four fighter poses now retain their
original relative arrangement at the corrected screen coordinates. The
provisional alpha-collision masks use those same corrected positions;
fixture balls in the shield collision tests have been translated accordingly.
No sprites were edited, and the colors, timing, inputs, GPU/raster pipelines,
and other gameplay logic remain unchanged.

One limitation: the screenshot of an emulator or YouTube recording may be
slightly brighter or more saturated than literal 4-bit-to-8-bit conversion,
depending on its output and video processing. The graphics here use exact
register nibbles expanded to 8-bit RGB (`n × 17`), **without** a guessed
gamma correction. The runtime's live color changes outside this fixed main
Copper list have not been studied, and the bonus-stage timing still awaits
emulator verification.

## Launch

Requires an installed current **Skia for Racket** collection, including
its working native Skia library, and Racket GUI.

From the unpacked demo directory:

```sh
racket main.rkt
```

This selects **GPU/Metal on macOS** and **CPU raster elsewhere**. Both modes
are explicitly selectable:

```sh
racket main.rkt --renderer raster
racket main.rkt --renderer gpu
racket main.rkt --renderer gpu --backend metal
racket main.rkt --renderer gpu --backend metal --fullscreen
```

### Capture and compare GUI events (Stage 12)

In a terminal, start the windowed run:

```sh
racket main.rkt --renderer gpu --backend metal --skip-title --gui-events windowed-events.csv
```

1. Keep the game windowed. Diagnostics starts hidden; click the game canvas
   and press **R**.
2. Play for five seconds. The trace saves automatically; the terminal reports
   its exact filename. Press **L** only to end a capture early.
3. Quit, then start a *fresh* run in fullscreen with a **different filename**:

```sh
racket main.rkt --renderer gpu --backend metal --fullscreen --skip-title --gui-events fullscreen-events.csv
```

Enter fullscreen *first*, click the game canvas, then press **R** and play for
five seconds. The CSV files are saved in the
working directory from which Racket was launched. Trace files are **never
silently overwritten**: repeated captures use a numbered suffix automatically.

Analyze both runs with:

```sh
python3 analyze_gui_events.py windowed-events.csv fullscreen-events.csv
```

The analyzer uses only events after the last **R**, excluding game startup
and its deliberate garbage collection. It reports callback intervals and
durations, an *approximation* of the delay from requesting a render to
entering its callback, and the slowest logged Racket GUI handlers. The
consumer can retain only the latest 16,384 completed events, and a build of
Racket that does not forward built-in GUI event records may produce only
IK+-marked spans. Those spans still allow timer/render comparisons.

These records measure **Racket event handling**, not actual Metal command
completion, VSync, or macOS WindowServer presentation. GUI logging adds
overhead, so the tracing runs are diagnostic rather than performance baselines.

For GPU, `--backend auto` (the default) selects Metal on macOS, Direct3D on
supported Windows, and desktop OpenGL on Linux. The GPU host and native Skia
backend must be available. A failed GPU initialization **does not** silently
fall back to CPU; exit and run `--renderer raster` to compare or recover.
The remaining explicit backend options are `opengl` and `direct3d`.

### Startup regression checklist

On the development Mac, run these from the unpacked demo directory:

```sh
raco test physics/ikplus-shield-tests.rkt
racket main.rkt --skip-title --mute --renderer raster
racket main.rkt --skip-title --mute --renderer gpu --backend metal
```

In either renderer, press **F1** to open Diagnostics. Confirm that
**Selected ball outline** is unchecked, **Show FPS counter** is checked,
and audio is off. Verify that **O** and **F** toggle their corresponding
checkboxes and that restarting preserves their settings.
These checks require Racket GUI and Skia locally. The packaged Python
validator checks data and source invariants.

In GPU mode, compare the on-screen FPS during gameplay with Diagnostics
**visible** and **hidden**. With Diagnostics open, the PAL tick value and
positions should change about four times per second, not on every frame.
Closing Diagnostics should leave gameplay uninterrupted; pressing **F1**
should reopen it with current values immediately. The on-screen FPS is still
an approximately one-second average of render callback invocations, not a
measurement of completed GPU presentation. It may vary depending on system
load; this change is intended to reduce UI overhead, not guarantee 50 FPS.

For Stage 11, measure one run with the game **windowed** and another run in
**fullscreen**. In each mode press **R** to reset the comparison window, play
for at least five seconds with Diagnostics hidden, then press **F1** to show
the latest readings. Record or screenshot `Gap p95`, `Gap max`, `Timer gap
max`, `Catch-up ticks`, `GC CPU since R`, and `Long gaps + GC`. Close
Diagnostics again during normal play. The GUI timer is requested at **16 ms**
intervals; a 20 ms fixed-step accumulator supplies the original 50 Hz game
updates. GUI timer callbacks, rendering callbacks, and actual Metal/display
presentations are distinct clocks.

### How the two renderers work

Both paths share `draw-scene`, the original 16×11 ball atlas, all four
original 80×100 fighter poses, the extracted shields, original 8×8 font, and
the state machine.

- **Raster:** `make-surface 320 200` → `surface-snapshot` → nearest-neighbour
  copy to a cached, window-sized Skia raster surface → GUI bitmap display.
  The native scene target is never enlarged or recreated on resize.
- **GPU:** `make-gpu-surface 320 200` → `gpu-surface-snapshot` →
  nearest-neighbour copy to `gpu-frame-canvas`. The full game atlas,
  background, fighters, shields, and the retail font atlas are each uploaded
  **only once** to the
  presenter's GPU context and retained across frames. Both the source surface
  and the final display surface remain GPU-backed.

The final presentation is letterboxed and scaled by an integer factor in
logical window coordinates. GPU mode accounts for Retina backing scales
when transferring to physical pixels. All sprite filtering and the final
upscale use `#:sampling 'nearest`, without blur or intermediate resampling.
Full 80×100 fighter frames preserve their original sprite offsets; negative
canvas scaling gives the mirrored poses without changing source assets.

To compare the two backends at the **same game state**, start each version,
pause with P, restart with R while paused, and advance the same number of
50 Hz steps using N. The simulation's fixed seed and update order are shared.
Compare fighter/shield alignment, the four ball slots, background pixel
edges and letterboxing (especially after resizing on a Retina Mac).

## Controls

| Key/button | Action |
| --- | --- |
| Arrow keys (hold) | Move the shield left/front/right and to three heights; diagonals work |
| P or Space | Pause/resume continuous playback |
| N | Pause and advance exactly one 50 Hz tick |
| S | Pause and step until the next ball spawn (at most 2,000 ticks) |
| R | Restart using the same deterministic demonstration seed; collect garbage before resuming |
| O | Show/hide selected-ball rectangle (initially off) |
| F | Show/hide the on-screen FPS counter (initially on) |
| B | Show/hide original IK+ stage scenery |
| 0, 1, 2, 3 | Select an active ball slot |
| Mouse click | Select a ball close to the cursor |
| C | Enable/disable **provisional** automatic collisions |
| H | Enable/disable **provisional** fighter silhouette collisions only |
| M | Toggle the extracted original Amiga sound effects (initially on) |
| D | **Inject a debug deflection** into the selected ball |
| F1 | Show/hide the separate diagnostics and controls window |
| L | Save the active trace started with --gui-events or --audio-trace |

**Click the game canvas after using diagnostics controls** to restore arrow-key
focus. A fighter hit is a **terminal round state**, not a renderer freeze:
the HUD changes to `BONUS OVER - R` and game updates stop until you
press R. The diagnostics window also identifies the `ROUND OVER (HIT)` state.
You can turn off *provisional* fighter hit detection with H to explore
trajectories indefinitely. There is currently no automatic restart after a
fighter hit.

The diagnostics window displays tick number, elapsed simulated seconds, spawn count,
current global speed and gravity, automatic deflections and bonus score, the
original fighter frame and shield position, and for the selected slot: screen
and raw positions, 8.8 velocities, design, phase, flags, and bounce count.
The additional rendering panel shows the backend, native scene resolution,
integer viewport scale, last render-callback wall time and callbacks per
second. These are **CPU-side callback measurements**, not GPU execution
completion timings; they are intended for simple before/after comparisons.
The diagnostics are refreshed at 4 Hz while visible and are not continually
recomputed when the window is hidden.
Stage 11 adds a fixed 256-sample window for render-callback *intervals*, a
maximum GUI-timer interval since R, extra catch-up simulation ticks since R,
and process-wide GC CPU time since R. Percentiles describe callback timing,
**not GPU-completion times or VSync presentation intervals**. Racket's
`current-gc-milliseconds` reports CPU milliseconds rather than an exact
stop-the-world pause duration.

### Authentic game text

The `assets/font/` directory contains the 128×32 transparent, 16-column
glyph atlas, all 512 original row bytes, and the source character manifest.
The font is a custom six-bit code page: digits map to slots 0–9, space to
10, `+` to 11, colon to 13, question mark to 15, letters A–Z to slots 17–42,
minus to 44, and slash to 45. There is no `=` or exclamation mark in the
retail table; the game-overlay status strings use only available symbols.
`draw-retail-text` maps characters to 8×8 atlas rectangles and uses
`draw-atlas!` with nearest sampling in both CPU and GPU modes. The debug
window deliberately retains the platform's readable GUI font.

Continuous playback accumulates real elapsed milliseconds but advances only
complete, fixed **20 ms** steps. Each repaint is separate from physics and
does not modify the simulated world. The renderer drops extreme catch-up
work after stalls instead of processing unlimited backlogged ticks.

## Original seven-pose shield state machine

`physics/ikplus-shield.rkt` reproduces the original joystick mapping at
`$C4BE`, seven-row transition table at `$C4CE`, shield graphic selector at
`$C50D`, position tables at `$C514` and `$C522`, fighter x origin table at
`$C51B`, mirrored-side flag at `$C529`, and **fighter pose table at `$C530`**.
The original `$C3EC` routine interprets these tables. All eight exact byte
sequences are verified against the unpacked retail executable.

The original tables select **raw blitter** x coordinates of 176 or 208 game
pixels and heights of 128, 149 or 170. There are seven shield poses and
three graphic views (left side, front, right side).
The saved shield PNGs crop transparent portions of the original 16-pixel
bitmap columns. The *visible* shield x coordinates must therefore include
source-column offsets of 0 for the left side, 4 for the front, and 12 for the
right side. With Stage 14's original four-byte destination correction,
the actual screen x coordinates are **144, 148, and 188 pixels**, respectively.
The source-column offsets follow the original sprite pointers in `$B9AE-$B9FA`;
the additional 32-pixel subtraction follows the painter at `$1BB5C`, not an
approximate visual adjustment. Both rendering and provisional collision
detection apply these positions consistently.
The shield updates on simulated 50 Hz ticks. Key releases are tracked;
opposite directions cancel.

### The original karate fighter

The original `$C530` table defines these seven corresponding fighter poses:

| Shield stance | Retail frame | Sprite reflection |
| --- | ---: | --- |
| Left, high | 24 | Mirrored |
| Left, middle | 35 | Mirrored |
| Left, low | 34 | Mirrored |
| Centre/front | 58 | Mirrored |
| Right, high | 24 | Unmirrored |
| Right, middle | 35 | Unmirrored |
| Right, low | 34 | Unmirrored |

The original graphic pointers at `$93C8` use the mirrored sprite table
`$57820` or normal table `$48220` according to the `$683` side flag.
Corresponding sprite base positions shift from x=144 to x=176, compensating
for reflection of the full 80×100 pose. The renderer's `$3BFC` framebuffer
offset additionally shifts both poses **32 pixels left**: the actual bases
are x=112 (mirrored) and x=144 (normal), and all seven visible fighter poses
occupy approximately x=144..191. The vertical screen origin is y=96.
Final placement should still be compared to a live emulator frame.

The four transparent pose PNGs in `assets/fighters/` are decoded directly
from the final Amiga release, **not** the unrelated C64 source file `MEN64.S`.

## Provisional pixel collisions

`physics/ikplus-shield-collision.rkt` supplies a **playable visible-pixel
approximation**, using the alpha of the extracted original ball, shield and
fighter PNGs. **The red rectangle of Stage 2 has been removed.** The fighter
can be hit wherever his currently displayed silhouette has opaque pixels,
including mirrored poses. The retail game actually uses separately initialized
in-memory collision buffers. We have **not** verified their complete layout,
mask offsets or initial contents against emulator RAM, so these are not yet
proof of pixel-perfect historical hit registration.

These elements are supported by the original game disassembly:

- Four ball slots, checked in descending slot order.
- Horizontal collision acceptance gate `[119, 270)` in game pixels.
- Shield hits take precedence over fighter hits.
- A shield hit reverses ball horizontal velocity and sets flags to `$13`;
  already deflected balls do not trigger another hit.

H disables fighter contact while retaining shield deflections.
`assets/provisional_collision_masks.json` contains masks for all **72** ball
frames, four shield graphics and the four real 80×100 fighter poses. The
alternate large-logo shield image is retained for future research.

## Scoring, ending and audio

The original executable awards **100 points per shield deflection** using a
BCD score increment in the `$BB28` branch. If all 64 balls have been launched
and departed without striking the fighter, the original `$B80E-$B81E` path
adds a **5,000-point survival bonus**. A hit stops spawning and the active
balls finish their trajectories before the result appears. This
standalone demo displays the bonus-round subtotal, not the full game's
accumulated score, fight progression or post-round ceremony.

The original Amiga collision dispatch uses `$0F` for ordinary shield hits,
`$0B` for graphic kind 7, `$11` for the first body hit, and `$03` for
eligible floor bounces and later body hits. The reaction poses queue `$0D`
and `$0E`. The extractor recovers each exact signed 8-bit PCM range
programmed into Paula. The simulation applies the request latches and
cooldowns at 50 Hz and calculates the programmed pitch with
`420 - 2 * balls_spawned + (tick & 7)`.

The racket-audio worker converts the samples to 48 kHz signed PCM and
streams them through a single voice. On macOS it keeps a short continuous
stream, writing silence between effects to avoid restarting the device.
The game sends a shield sound at the end of the collision tick if that
request survives the collision scan. It can take over the effects voice
from a sound that was already pending. Other effects use the next-tick
request service.
The original analog output and music-channel handoff are outside this model.

## Fidelity and caveats

- Ball movement, floor response, spawn speed/gravity tables, per-ball phase,
  and special projectile flags are taken from the retail game disassembly.
- Sprites and optional scenery are exact indexed-pixel extractions of the
  retail Amiga images. Stage 13 reconstructs their display RGB from the
  retail game's main Copper list, including its raster-height color changes.
  Fighter, shield and ball colors use the lower gameplay band's palette;
  the whole scene can still differ from a particular emulator recording's
  gamma or from other runtime palette configurations.
- The **default random source is a deterministic substitute**, because
  faithfully replaying the original requires mutable retail RAM and the
  stage-entry random state. This means that a particular run will not spawn
  the exact same balls in the same order as an observed YouTube video.
- The bonus uses original fighter art and recovery poses, mirrored
  animation selection, scoring and all six effects. Collision target
  coverage is generated from the packaged artwork.
  The D key remains a manual debug aid, with no automatic score credit.
- The game's candidate 16×12 pixel collision masks are research data, not
  authoritative until the initialized RAM bitmap is checked in an emulator.
- The optional background is the recovered stage bitmap; whether the original
  bonus stage displays it in that exact form must be checked in gameplay.
- CPU raster and GPU presentation are independent backends for the same game
  logic; game pixels and collisions remain in the 320×200 coordinate system.
- GPU rendering and device-specific colour/pixel parity have not yet been
  tested on macOS/Metal, Windows/Direct3D, or Linux/OpenGL in this environment.
  The supplied raster renderer remains the established visual baseline.

## Validation

Without Racket installed, the available static/numeric checks are:

```sh
python3 validate.py
```

On a machine with Racket and the Skia collection:

```sh
raco test physics/ikplus-ball-tests.rkt
raco test physics/ikplus-shield-tests.rkt
raco test physics/ikplus-bonus-score-tests.rkt
racket main.rkt --renderer raster
racket main.rkt --renderer gpu
```

The Python validator compares **eight** shield/fighter tables byte-for-byte
against the retail image and checks the sample PCM, when the independently
obtained unpacked image is present one directory above this demo. The retail
executable is not included in this ZIP.

The bundled `physics/ANNOTATED.md` documents addresses and original code
semantics. `physics/retail-ball-disassembly.asm` includes the annotated
retail disassembly. The original executable is **not distributed**.

For verification against an independently obtained unpacked final Amiga
`IK+.Image` (SHA-1 `87e53039e2330e6fc626e9938555745be88e71e6`):

```sh
python3 physics/verify_math.py /path/to/retail_ikplus_unpacked.bin
```

This is an independent preservation/reconstruction study, not an official
release or authorization by the game's copyright holders.
