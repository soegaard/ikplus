# Physical Chip RAM observation for R20

This directory contains the native runner and emulator patch used to observe
the eight physical Chip RAM bytes corresponding to the seven unresolved fields.
It extends the earlier logical-address watchpoint work. The R19 runner and its
evidence remain in the parent `runtime` directory.

Normal runs restore a supplied checkpoint, execute the original game through
the emulator, and record reads and writes at the actual Chip RAM accessors.
Keyboard and joystick inputs use the emulator's device interfaces. The
explicit `--physical-probe` option instead runs an isolated synthetic fixture;
its purpose and output are described below.

## Build from the pinned emulator source

The tested environment is Linux x86-64 with GCC 13, C++20, CMake and zlib
development headers. The emulator is the official
[vAmigaWeb repository](https://github.com/vAmigaWeb/vAmigaWeb), commit
`42bdfa2f70c0f1a34d6bad74a378c021cf04e42a`, core version 4.3.6.

Run these commands from this directory, using a fresh checkout:

```sh
git clone https://github.com/vAmigaWeb/vAmigaWeb.git vendor/vAmigaWeb
git -C vendor/vAmigaWeb checkout 42bdfa2f70c0f1a34d6bad74a378c021cf04e42a
git -C vendor/vAmigaWeb apply --check "$PWD/core-observer.patch"
git -C vendor/vAmigaWeb apply "$PWD/core-observer.patch"
cmake -S . -B build -DVAMIGA_SOURCE_DIR="$PWD/vendor/vAmigaWeb" -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=g++
cmake --build build --parallel 4
```

The patch contains all three required changes: the `<cmath>` include in
`PixelEngine.cpp`, the observer hooks in `Memory.cpp`, and the new
`ChipRamObserver.h` interface. The CMake wrapper links native zlib. The patch
was checked against pristine copies of the affected files from the pinned
commit, applied, and compared byte for byte with the working source. The new
header is part of the patch; no separately copied emulator file is required.

A native macOS build has not been tested. The pinned web fork's Clang branch
contains Emscripten-specific flags, so the demonstrated build explicitly uses
GCC. An already patched checkout can be selected with `VAMIGA_SOURCE_DIR`.

## Run a physical gameplay trace

Use a fresh output directory for each run. For example, this resumes the
supplied bomb-entry checkpoint and reapplies both held-Up joystick inputs:

```sh
./build/ikplus-trace --snapshot ../checkpoints/bomb-entry.vasnap --out output-gameplay --frames 80000 --input-script ../inputs/hold-up.keys --sample-every 100 --physical-watch
```

Frame numbers in input scripts are relative to the restored checkpoint.
Restoring a snapshot resets the external joystick positions in this core;
`hold-up.keys` reapplies both inputs at elapsed frame zero. See the parent
[runtime guide](../README.md) for keyboard scripting and the earlier scenarios.

`--no-watch` disables the eight logical CPU watchpoints. Physical gameplay
observation still enables the instruction dispatch log, even with
`--no-watch`, because it supplies the instruction context described below.
Leaving logical watches enabled produces both kinds of evidence, with their
different counting rules preserved.

The recorded R20 scenarios leave logical watches enabled. To reproduce the
complete matrix, build the retained R19 runner in the parent directory using
its own pristine core checkout, then run:

```sh
python3 replay.py --runner ./build/ikplus-trace \
  --baseline-runner ../build/ikplus-trace --output replay-r20
```

The replay script resolves checkpoints and input scripts from the package,
requires new per-scenario output directories, and checks complete captures
after each process exits. It then runs the physical evidence analyzer and the
original/observed state comparison. Use `--only bird peri`, for example, for
a selected subset; a subset without `control-original` needs no baseline
binary. The normal comparison ignores wall-clock performance fields because
the runs can have different host scheduling and instrumentation costs.

All four virtual hard drives must be disconnected. The runner checks this
before enabling physical observation and rejects a connected device. Virtual
hard-drive services use `patch` and `spypeek` memory paths, which are outside
this observer. The header records the four connection states.

## What is covered

The patch observes these eight `Memory.cpp` specializations:

| Accessor | Reads | Writes |
| --- | --- | --- |
| CPU, Chip RAM | Byte, word and native longword | Byte, word and native longword |
| Agnus, Chip RAM | Word | Word |

CPU memory-source selection has already folded addresses to 24 bits. Both
`CHIP` and `CHIP_MIRROR` routes reach the same Chip RAM accessor. Agnus has
already applied its pointer mask. The observer records the backing allocation
offset, `address & chipMask`, and checks the whole transferred byte span.
Thus a logical alias or a wider transfer overlapping a target can produce a
record even when the old low-address CPU watchpoint would not match.

The Agnus path includes audio, bitplane, hardware-sprite, Copper, disk and
Blitter memory transfers. The fast Blitter and turbo floppy paths also call
these central accessors. The observer identifies these transfers as `AGNUS`;
it does not assign an individual DMA channel or device owner. Several DMA
helpers update their bus-owner field only after the memory call, so that field
would not reliably identify the current transfer inside the hook.

A 68000 longword normally produces two word transfers. The native wide-port
Chip RAM path produces one width-four transfer when that path is used. These
are memory-accessor transfer counts, distinct from logical watchpoint pauses
or CPU instruction counts. The 68000 `CLR` implementation reads its memory
operand before writing zero; both transfers are visible.

The observer binds one exact `Memory` instance. Run-ahead clones and independent
VMs do not contribute to its counters. Install or remove it only while that
instance is stopped. The runner's callback does not execute emulation or write
emulated memory, and catches exceptions before returning to the core.

### Exclusions

The observer excludes debugger `spypeek` calls, explicit `patch` calls,
snapshot and clone copies, initial RAM filling, and non-Chip allocations.
An Agnus Slow RAM mirror remains a separate allocation and is not counted as
Chip RAM. Copper writes to custom registers are also outside the Chip RAM
write hook.

This scope is CPU and Agnus execution accesses in the observed VM, with the
virtual hard-drive backend disconnected. It is not a log of every host-side
operation that can inspect or alter an emulator snapshot. Nor does any finite
set of runs establish that a field is unused in all game states.

## Physical output fields

Normal runs retain `trace.jsonl`, `summary.json`, `framebuffer.ppm` and
`final.vasnap`. Physical observation additionally writes `physical.jsonl` and
`physical-summary.json`.

The runner retains the exact emitted ordinary JSONL records and publishes a
complete, closed `trace.jsonl` through a temporary-file rename before emulator
teardown. Incremental output and stdout are useful diagnostics; the completed
trace is the evidence to validate. Its final record must equal `summary.json`
for a gameplay run. Physical validation likewise requires the final record in
`physical.jsonl` to equal `physical-summary.json`.

`physical.jsonl` begins with `physical_start`, containing the initial frame,
Chip/Slow RAM sizes, Chip and Agnus masks, virtual hard-drive connection states,
and the ordered target list. Its subsequent access records use these fields:

| Field | Meaning |
| --- | --- |
| `sequence` | One-based number of a target-overlapping transfer |
| `accessor` | `CPU` or `AGNUS` |
| `operation` | `read` or `write`, as established by the accessor hook |
| `bus_address` | Address presented to the Chip RAM leaf, after CPU 24-bit or Agnus pointer masking and before `chipMask` |
| `physical_address` | Byte offset in the backing Chip RAM allocation |
| `width` | Transfer width in bytes: 1, 2 or 4 |
| `value` | Numeric transferred value, with bytes interpreted in big-endian order |
| `target_mask` | Bits identifying every watched byte overlapped by this transfer |
| `instruction_attribution` | `logged_dispatch` for ordinary CPU gameplay records with a dispatch log; otherwise `unavailable` for CPU records |
| `instruction_pc` | The most recent logged CPU instruction dispatch address; present when attribution is available |
| `instruction` | Disassembly at that logged address, read from the current emulated memory |
| `cpu_pc_context` | Contemporaneous CPU PC0 at the memory hook; context only for an Agnus transfer |
| `cpu_clock`, `frame`, `vpos`, `hpos` | Emulator time and beam position when the hook runs |
| `elapsed_frames` | Current frame minus the restored starting frame |
| `d_in_flight`, `a_in_flight` | CPU registers at the hook, while the instruction or exception processing may still be in progress |

The target-mask mapping is fixed:

| Bit | Physical byte |
| ---: | --- |
| 0 | `$062C` |
| 1 | `$062D` |
| 2 | `$08DA` |
| 3 | `$0903` |
| 4 | `$1885A` |
| 5 | `$1885B` |
| 6 | `$1885C` |
| 7 | `$1885D` |

One word record can therefore carry several target bits. The callbacks run
after the underlying transfer, but they run before the enclosing CPU instruction
necessarily completes. The transfer's `value` is the direct read/write evidence;
the register snapshots are not guaranteed to contain the instruction's final
destination values.

**Use the logged dispatch and the live PC context for their separate purposes.**
Moira may advance PC0 during prefetch before a later write. A `CLR` read and
write can consequently have different `cpu_pc_context` values while belonging
to the same logged instruction dispatch. `instruction_pc` records that latest
dispatch; it is not a separately inferred owner of every exception, fetch or
DMA operation. Agnus records do not attribute their transfers to a CPU
instruction. If self-modifying code changes instruction bytes, the live
disassembly may also differ from the instruction originally fetched.

The physical summary separates target transfers from all Chip RAM transfers:

- `target_cpu_reads`, `target_cpu_writes`, `target_agnus_reads` and
  `target_agnus_writes` count transfers overlapping the watched bytes.
- `all_chip_*` counts every transfer through the corresponding bound Chip RAM
  accessor while observation is enabled, before target filtering. These totals
  show that an accessor was exercised even when it never touched a target.
- `target_chip_mirror_transfers` counts target transfers whose recorded
  `bus_address` differs from `physical_address`. Upper bits already removed
  by the CPU or Agnus masks cannot be reconstructed from this count.
- `recorded`, `dropped` and `io_failed` describe capture completeness. The
  runner fails if output cannot be completed or the 100,000-record target
  limit is exceeded.

## Isolated observer probe

Run the probe in its own process and output directory:

```sh
./build/ikplus-trace --snapshot ../checkpoints/bomb-entry.vasnap --out output-probe --physical-probe
```

The probe deliberately changes RAM bytes, CPU registers, code and hardware
state. It tests byte/word/long transfers, real Chip RAM mirrors when available,
upper-address masking, direct Agnus access, and actual 68000 move, clear and
read-modify-write instructions. It also checks that `patch` and debugger
`spypeek` calls do not contribute observer traffic. A missing Chip RAM mirror
is recorded as a skipped control rather than silently assumed to exist.

`fixture.jsonl` records each operation, expected read/write counts and value
checks. Its operation numbers are also attached to physical access records as
`fixture_operation`. `fixture_summary` reports value-check results and explicitly
states that observer event counts require separate validation against the
physical trace. Successful exit alone is therefore not a complete event-count
validation.

The probe finishes without continuing the game and without saving a gameplay
checkpoint. Its `gameplay_evidence` value is false. These synthetic controls
validate instrumentation paths; they do not establish that IK+ naturally
accesses a field through any of those paths.
