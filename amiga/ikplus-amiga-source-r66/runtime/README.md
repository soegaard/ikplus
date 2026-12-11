# Native vAmiga investigation runner

For the current R23 bonus experiments, use [bonus/README.md](bonus/README.md).
It reuses the R21 native observer and provides the 17-run plan, exact inputs,
retained evidence validation and replay commands. The original R19 runner
and its evidence are documented below.

This directory contains the complete C++ runner, build wrapper, input scripts,
checkpoints and recorded evidence used for R19. The game runs in a local native
process. Keyboard and joystick events enter through the emulator's device APIs.
The runner does not write game RAM, force the program counter or edit game code.

The results and their limits are described in
[native-runtime.md](../docs/native-runtime.md). The input strategy is derived in
[native-input-paths.md](../docs/native-input-paths.md).

## Build

The tested environment is Linux x86-64, GCC 13, C++20, CMake and zlib development
headers. The official vAmigaWeb source is pinned to commit
`42bdfa2f70c0f1a34d6bad74a378c021cf04e42a`, core version **4.3.6**.
The web fork's Clang branch includes Emscripten flags; a native macOS build has
not been tested here.

Run from this directory:

```sh
git clone https://github.com/vAmigaWeb/vAmigaWeb.git vendor/vAmigaWeb
git -C vendor/vAmigaWeb checkout 42bdfa2f70c0f1a34d6bad74a378c021cf04e42a
git -C vendor/vAmigaWeb apply "$PWD/native-build.patch"
cmake -S . -B build -DVAMIGA_SOURCE_DIR="$PWD/vendor/vAmigaWeb" -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=g++
cmake --build build --parallel 4
```

The patch adds `<cmath>` for `std::round`; the wrapper links native zlib.
The emulator's CPU and chipset execution logic is unchanged. Because this web
fork does not launch its usual background emulator thread, the runner drives
`update()` and `computeFrame()` synchronously and handles debugger stops.

## Replay the investigations

The named scenarios use the supplied checkpoints, so each can be replayed
independently. Output directories must be new; the script does not overwrite
earlier evidence.

```sh
python3 replay.py bird fish pac peri
python3 replay.py shield-entry bomb-entry
python3 replay.py long-session
```

Use `--runner /absolute/path/to/ikplus-trace` to select an existing build and
`--out /absolute/path/to/new-directory` to choose the result directory.
`human-idle` and `shield-then-idle` reproduce the diagnostic cases in which idle
human players are eliminated. `startup`, `human-start`, `shield-visible` and
`bomb-visible` are also available.

All six supplied checkpoints are version 4.3.6. `ikplus-unpacked-entry.vAmiga`
is paused at `$0600`; the other checkpoints were produced by the native core.
The `.vAmiga` extension is accepted because the runner reads snapshot bytes
directly. The restored image is the uploaded disk variant described in
`provenance.json`, differing from the assembly reference only at `$180A..$180F`.

## Keyboard and joystick scripts

The same script accepts two forms. Blank lines and `#` comments are allowed.

```text
# frame raw_Amiga_key hold_nominal_frames phase_ms
500 0x51 30 5
# frame joy physical_port ACTION
540 joy 1 PULL_UP
540 joy 2 PULL_UP
```

The first line presses F2 to start two humans. Raw keys are physical Amiga key
codes, not ASCII. Key duration is converted from nominal frames to the core's
timing units. The default 5 ms phase avoids the observed frame-boundary serial
delivery failure. Scheduled and observed key transitions have separate records
and input IDs. The older single-key `--key` options still work.

Joystick actions persist within a running process until changed or released.
Physical port 2 controls human slot 0; physical port 1 controls slot 1. Available
actions include `PULL_UP`, `PULL_DOWN`, `PULL_LEFT`, `PULL_RIGHT`, `RELEASE_X`,
`RELEASE_Y`, `RELEASE_XY`, `PRESS_FIRE` and `RELEASE_FIRE`; `--help` lists all
accepted actions.

**Snapshot restoration resets the external joystick positions in this core.**
Every continuation that requires held input therefore uses `inputs/hold-up.keys`
to apply both Up positions at elapsed frame zero. The trace records the reset
positions and the actual device actions; this is peripheral input, not a game
memory patch.

## Breakpoints and samples

`--break-at 0xB7A6` stops before the shield setup store. Breakpoints can be
repeated. The runner writes a checkpoint and exits with `finish_reason=breakpoint`.
It also handles a restored checkpoint already at the requested PC. Breakpoint
records explicitly say `instruction_executed=false`.

`--resume-breakpoints` changes execution breakpoints into logged checkpoints
that automatically resume; it does not create a snapshot at each hit. The
scenery runs use this to record the exact command-recognition PCs. Watchpoint
stops always resume automatically within the frame and stop limits.

`--sample-every N` records state every N emulated frames. Samples include mode,
human flags, round points and remembered moves, BCD round/time bytes, bonus
counter, scenery requests, keyboard history, joystick positions, random cursor
and the watched bytes. Fields ending in `_bcd` contain the stored byte, not a
converted decimal number. `$18854` is correctly named `scenery_tick`; the three
retained earlier traces used the misleading name `scenery_group` for this byte.
Their raw evidence is preserved, and this correction is recorded in provenance.

## What the watchpoints establish

Eight byte watches cover seven unresolved fields: `$062C/$062D`, `$08DA`,
`$0903`, and `$1885A..$1885D`. They are reinstalled after every restore.
The core checks overlap for byte, word and longword logical accesses, including
ordinary stack and instruction-fetch paths. The runner classifies the stopped
instruction as a known initializer, generic random-memory sampler, or unexpected
access. All unexpected records remain available for review.

The callback does not distinguish read/write bus cycles. The 68000's `CLR`
reads its operand before zeroing it, and several hits within one instruction
can coalesce. Consequently, counts are **instruction-level debugger pauses**.
Logical watches do not cover all physical-address aliases, Chip RAM mirrors
or chipset DMA. See the detailed scope audit in the runtime guide.

## Outputs and verification

Each run writes `trace.jsonl`, `summary.json`, `framebuffer.ppm` and
`final.vasnap`. Optional `--dump-restored-image` writes `$0600..$58DFF` before
execution. At the entry checkpoint its SHA-256 is
`0040eb10593d1c8884506f952e6659c530554c3550498071c9e9fa0828d8f863`.

From the project root, reproduce the evidence summary without emulation:

```sh
python3 tools/analyze-native-runtime.py --check
```

The analyzer checks trace/summary agreement, classifies the known instruction
sites, verifies recorded random-read address arithmetic, hashes the raw evidence
and reports sampled scenery completion bounds. The original emulator repository,
compiler tools, ADF and standalone unpacked game binary are not duplicated here.
