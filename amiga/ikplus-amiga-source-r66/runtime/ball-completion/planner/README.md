# Ordinary-input shield/ball planner (R25)

This exploration program searches for a surviving ball-bonus turn by restoring
complete native vAmiga snapshots and applying ordinary joystick input. It does
not write game RAM, registers, instructions, saved PCs, or game snapshot bytes.
The emulator executes the game's own collision masks and physics. A candidate
schedule is not accepted runtime evidence until it has been replayed continuously
from the original checkpoint with the separate observation runner.

## Build

Use the exact vAmigaWeb checkout and unchanged native/observer patch documented
in [the coverage runner](../../coverage/README.md): commit
`42bdfa2f70c0f1a34d6bad74a378c021cf04e42a`, core 4.3.6, C++20, GCC and zlib.
No additional core patch is required. From this directory:

```sh
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=g++ -DVAMIGA_SOURCE_DIR=/absolute/path/to/prepared/vAmigaWeb
cmake --build build --target ikplus-ball-planner --parallel 4
```

The CMake target imports the existing coverage build, without changing its
sources. `planner.cpp` is compiled with its SHA-256 embedded in each run's
`configuration.json`. A native macOS build has not been verified here.

`build-native.sh` is an optional Linux shortcut for linking only the planner
against an already-built, unchanged observation core. A direct link and the
shortcut script produced byte-identical executables; identities and the budget check are
in `build-validation.json`. Full CMake configuration was checked, but the core
was not redundantly rebuilt in the planner's separate build directory.

## Search

The output directory must not exist. A bounded first exploration is:

```sh
./build/ikplus-ball-planner ../../checkpoints/shield-entry.vasnap search-01 --block 16 --width 7 --budget 50000 --max-frame 5000
```

The default selected human slot is 1. `--slot 0` can investigate a separately
established slot-0 checkpoint. The start must already be mode 5, the selected
turn, hit zero, and a state byte in 0..6. The supplied checkpoint is stopped
before `$B7A6`; its old requested-state byte is still zero, and the ordinary
initialization that later writes state 3 is allowed to execute normally.

Options:

| Option | Default | Meaning |
| --- | ---: | --- |
| `--prefix N` | 0 | Replay an ordinary input prefix for N elapsed frames before branching |
| `--prefix-keys FILE` | none | Frozen joystick schedule; otherwise neutral input |
| `--block N` | 16 | Maximum elapsed-frame span per candidate action |
| `--width N` | 7 | Maximum number of retained alternatives |
| `--budget N` | 150000 | Strict total `computeFrame` call budget, including the prefix |
| `--max-frame N` | 6000 | Maximum elapsed frame on any candidate timeline |
| `--slot N` | 1 | Human slot 0 or 1 |
| `--physical-actions` | off | Try nine fixed physical directions instead of seven shield targets |

The budget is checked before every `computeFrame` call. An interrupted frame
counts as one call. A stopped success breakpoint can occur within the currently
reported elapsed frame. Search returns exit status 0 for the success gate, 3
for a bounded search without success, and 2 for configuration/runtime errors.
A prefix that actually hits the fighter returns 1.

## Controller actions and exact exported input

Seven default actions ask the original controller to reach states 0..6. They do
not assign those state bytes. Six actions hold upper-left, left, lower-left,
upper-right, right, or lower-right. In the original seven-by-nine table, these
converge to states 0,1,2,4,5,6 in at most two selector calls from a valid state.
That is a table bound, **not** a two-frame bound. Foreground selection, displayed
body state and collision-mask publication have their own timing.

Neutral input holds the present shield state; it does not mean "center". The
center action uses right from states 0..2 or left from states 4..6. Once state 3
is observed at a frame boundary, it releases the joystick. This feedback is only
an exploration policy. Every resulting physical input transition and its elapsed
frame are recorded in `best.keys`, so independent replay requires no feedback.
The optional physical-action search instead holds each of the nine ordinary
joystick positions for the candidate block.

Both physical ports receive identical actions and fire is always released. Fire
is masked out by the shield selector. Prefix files use the observation runner's
`frame joy port ACTION` syntax, must leave both ports in matching positions after
each frame's events, and must not press fire. Keyboard inputs are not accepted.
Every restored candidate explicitly reapplies its desired physical input because
this core resets external joystick positions on snapshot restoration.

The table rules describe sampled input, not immediate external-controller
delivery. The recorded 160-frame neutral prefix ends in state 4, for example:
neutral is not an instruction to center the shield. Initial cached input,
foreground selection and VBlank sampling retain their real game ordering.

## Success and ranking

The fixed execution breakpoint is `$B80E`. Immediately before it, the foreground
has checked that the hit latch is zero, spawning is complete, and the counted
active-ball total is zero. The planner additionally verifies these values and
exactly 64 births before reporting success. It stops before the completion award
setup; the observation runner must continue through the award separately.

Surviving candidates are ranked primarily by actual birth count and completion.
A small distance/side/height heuristic helps choose among equal progress. It is
not a collision predictor and cannot declare an action safe. Actual game hits
and departures from the selected turn reject candidates. The beam retains
different real shield states first, then nearest-incoming-ball geometry
alternatives, before filling any remaining places by rank. All observations are
read-only. Four ball slots count toward drainage; shield slot 4 does not.

`best.keys`, `best.json`, and `best.vasnap` are rolling exploration checkpoints.
They are updated at new births or after 256 more elapsed frames. `result.json`
records the final result and work counts; `configuration.json` records arguments
and the compiled source identity. These files can change during a running search.
Copy a completed set to a new evidence directory before independent replay.
The `score` in `best.json` is the **search rank**, not the player's game score.

For a staged search, replay the last frozen `best.keys` from the **original**
checkpoint using `--prefix`, then continue branching. If a beam becomes trapped,
shorten the prefix by several blocks instead of asserting the turn impossible.
Do not substitute an exploratory `best.vasnap` for original-checkpoint provenance.

## Recorded successful exploration

The small-width search found a candidate with this exact command, run from this
directory with a built executable:

```sh
./build/ikplus-ball-planner ../../checkpoints/shield-entry.vasnap search-greedy --prefix 160 --block 8 --width 1 --budget 30000 --max-frame 5000
```

It reached `$B80E` at elapsed frame **3065**, with 64 births, completion 1,
active count 0, hit 0, and the first selected human turn still active. Exploration
used 20,388 `computeFrame` calls, 2,542 candidate blocks and 78 rejected blocks.
The frozen schedule is `solution.keys`, with 205 timed controller-state entries
(the initial state and subsequent changes).
Its SHA-256 is
`3bde9e31d107bfb1bbc0c5a55a75a568d987391cb05781918e0fdb0dad9d57d0`.
`search-result.json`, `search-configuration.json`, `search.log`, and
`provenance.json` retain the search evidence and identities.

The preceding width-7 exploration stopped at its strict 50,000-call budget,
elapsed frame 1074 and 14 births, without a hit or success. Its bounded result
is retained as `wide-stage-result.json`; it is not a failed-survival proof.

## Evidence boundary

Search can discover a useful input schedule; only an independent full-prefix
replay validates it. Compare all Chip RAM at a prefix boundary before relying on
snapshot branching. Success evidence should observe `$B80E`, the award call at
`$B81E`, and its return at `$B822`, as well as the count-completion gate at
`$BFA2/$BFA8`. Record actual score-byte deltas, active counts and selected slot.
No existing R19/R21/R24 evidence, core, or observation runner is modified here.
