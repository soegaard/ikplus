# Ordinary-input bomb-turn planner

This is a separate exploration program. It restores full vAmiga snapshots,
tries ordinary joystick inputs, and keeps a small set of surviving alternatives.
It does not change game RAM, registers, code, or saved PCs. Game execution only
advances through the unchanged core's `computeFrame` method.

The successful search used only left, right and neutral on both joystick ports.
Every trial reapplies `RELEASE_XY`, `RELEASE_FIRE` and the desired direction after
restoring its parent snapshot. The exported schedule contains these same events
and can run continuously from the original bomb-entry checkpoint.

## Build

Prepare the pinned vAmigaWeb checkout and observer patch as described in
[the R21 coverage build instructions](../../coverage/README.md). The checkout is
commit `42bdfa2f70c0f1a34d6bad74a378c021cf04e42a`, core 4.3.6. This directory's
CMake file imports the unchanged coverage build and links the same `VACore`.
From this directory, with the prepared checkout in `../../coverage/vendor`:

```sh
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=g++
cmake --build build --target ikplus-planner --parallel 4
```

For an existing prepared checkout, add
`-DVAMIGA_SOURCE_DIR=/absolute/path/to/vAmigaWeb` to the configuration command.
The demonstrated native toolchain is Linux x86-64 with GCC and C++20; a native
macOS build has not been tested. No additional core patch is required. A fresh
CMake build and a 2,500-frame ordinary-prefix replay succeeded; details and the
resulting executable hash are in `build-validation.json`.

## Reproduce the successful search

From this directory:

```sh
./build/ikplus-planner ../../checkpoints/bomb-entry.vasnap search \
  2500 32 4 3 50000 6000 shuttle-prefix.keys
```

The positional arguments after the output directory are the prefix duration,
action-block duration, beam width, number of available actions, total candidate
frame budget, maximum elapsed frame, and optional prefix input schedule.
Here they select a 2,500-frame prefix, 32-frame blocks, four retained alternatives,
and three actions: left, right and neutral. The budget counts calls to `computeFrame`, including prefix execution,
rejected candidates and the final interrupted frame. It is checked before each
candidate block, so a final block can exceed the budget by at most its remaining
length. The 6,000-frame limit applies to each surviving game timeline.

The prefix moves right initially, left at 1,300, right at 1,600, left at 1,900,
and right at 2,200. The ordinary game reaches 16 bomb births at frame 2,500.
The planner then rejects alternatives after the hit latch becomes nonzero or
the active turn leaves slot 1. The initial inherited hit latch is ignored only
until ordinary round initialization clears it. A surviving alternative is
ranked using birth count and a rough distance heuristic; position diversity
keeps the beam from collapsing to one location. Collision decisions always
come from the game itself, not that heuristic.

The recorded search made **21,938 calls to `computeFrame`**, including the
final frame interrupted by the breakpoint. Its winning
ordinary-input timeline reached the foreground breakpoint at **`$C6C8` after
4,222 elapsed frames**, with 32 births, completion 1, fighter X 0 and pose `$3B`.
The exact exported schedule is `solution.keys`; its SHA-256 is
`f3ef0928fd0a891902d32b4513334bfd0a6b4b3bf7f8e6614fe232b583f07048`.
`search-result.json` and `search.log` preserve the exploration result and timing.

## Evidence boundary

Search snapshots are candidate states, not the final runtime evidence. R24
replays the frozen `solution.keys` continuously from the original bomb-entry
checkpoint using the separate immutable R21 runner. That replay establishes
actual late-gate, completion and award behavior. In particular, 32 births alone
is not treated as success: the planner continues until the foreground success
breakpoint. The R24 capture manifest and reports contain the independent replay
results and any retained limitations.

A 1,540-frame prefix from the earlier horizontal search was independently
replayed before the later search was accepted. The complete Chip RAM matched
byte for byte, providing a direct check that branching/restoring had not changed
that input sequence's game state. It is a check of that sequence, not a general
proof of all possible restored states.

## Performance and limitations

Candidates use uncompressed in-memory `Snapshot(Amiga&)` snapshots. The core
still validates serialized state on restoration, which dominated this search's
runtime. Full disk checkpoints are exported at birth changes or after 128 more
elapsed frames, plus the final result. Read-only game observation, native
snapshot operations, and the success breakpoint are the only instrumentation.

The search is bounded and heuristic. Failure to find a path would not establish
that a turn is impossible. The demonstrated solution covers the first bomb turn
from this exact checkpoint and game variant; it does not prove all later turns
or alternate difficulty settings. Additional actions are present for separate
experiments, but the successful command above selects only the first three.
