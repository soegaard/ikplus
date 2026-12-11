# R19: native execution of the remaining unknowns

R19 establishes real execution coverage for the remaining seven unnamed data
fields. The local vAmiga runner reaches all seven scenery handlers, the shield
bonus, the bomb bonus and a sustained two-human game. The generic random-number
routine naturally reads every audited low-memory byte. No new dedicated field
consumer is established, and the seven semantic names remain unresolved.

This stage adds execution evidence and source comments. The reconstructed
instructions, data, 2,643 maintained runtime-address names, 39 local constants
and byte-exact reference image are unchanged.

## What ran

The official vAmigaWeb repository was cloned and built as a native Linux C++
program at commit `42bdfa2f70c0f1a34d6bad74a378c021cf04e42a`, core version 4.3.6.
The build adds a missing `<cmath>` include and native zlib linkage. The runner
drives the existing emulator core synchronously, with its normal CPU, custom
chips and input devices. No browser interaction is required for these runs.

Keyboard events enter the emulated keyboard and CIA serial path. Joystick
events enter the controller devices. The runner does not change game data,
set the game's random cursor, force a bonus mode, or move the program counter.
It installs debugger guards and inspects state through non-mutating peek calls.

The game image comes from the uploaded **International Karate + (System 3)**
disk. Its unpacked image matches the assembly reference everywhere except the
six-byte region `$180A..$180F`: three NOPs replace the reference's call to
`CheckStartupDiskSignature`. All game addresses discussed here therefore retain
their reference positions. The exact hashes and replacement bytes are in
[runtime/provenance.json](../runtime/provenance.json).

The complete runner, six checkpoints, input scripts, raw traces and
replay commands are in [runtime/README.md](../runtime/README.md). The generated
[evidence manifest](native-runtime.json) independently checks the traces and
records their hashes, counts, transitions and register evidence.

## Requested and ordinary scenery

Each requested event starts from the same verified human-fight checkpoint.
Characters are pressed at elapsed frames 100, 120, 140 and, for four-letter
commands, 160. Each is held for ten nominal frames, with a 5 ms serial phase.
The last I **release** completes PERI; BIRD, FISH and PAC use the final key-down
event. The request words receive `$FFFF`.

| Command | Request post-store PC | Recognition frame | First observed requested event | Event observed complete by frame |
| --- | --- | ---: | --- | ---: |
| BIRD | `$67F0` | 161 | ID 1 at 161, basic choice 7 | 845 |
| FISH | `$67D8` | 161 | ID 4 at 161, basic choice 24 | 225 |
| PAC | `$67C0` | 141 | ID 6 at 142 | 305 |
| PERI | `$6808` | 171 | ID 7 at 172 | 505 |

Recognition is recorded at an execution breakpoint immediately after the
request store. These are exact stopped-frame observations. Completion is
observed through the event ID returning to zero; the longer-running portions
are sampled every five frames, so the table's completion column is an upper
observation bound, not an exact instruction timestamp. The manifest retains
the preceding contrary observation and its interval.

Every command run executes 4,500 frames. Together the four runs also observe
ordinary spiders, crawlers and leaves, completing coverage of scenery IDs 1–7.
This covers the observed selections and lifecycles, not every random placement,
script variant, animation phase or combination with another subsystem.

The scenery watchpoints find the already-known default copy at `$192CC` and
clear at `$19328`. The earlier startup trace supplies the cold-reset clears at
`$18986/$1898C`. No additional dedicated consumer of `$1885A..$1885D` is
identified in these runs.

## Authentic progression through both bonuses

An idle one-human test loses its human participant after 2,046 frames and
eventually returns to attract mode. Running that case longer does not provide
human bonus coverage.

The successful sequence starts two humans with F2, then holds Up without fire
on both controller ports. Up selects a non-attacking jump in all four input
maps. Both humans retain zero round attack points and remain tied; their
remembered nonzero move requests prevent the inactivity-removal path. The
source-level argument and its exact addresses are in
[native-input-paths.md](native-input-paths.md).

Measured checkpoints are:

| Run | Starting checkpoint | Frames executed | Stopped state |
| --- | --- | ---: | --- |
| `shield-entry` | Native startup after 3,000 frames | 4,398 | Mode 5, round `$03`, PC `$B7A6` before the setup store |
| `bomb-entry` | `shield-entry` | 4,209 | Mode 7, round `$06`, PC `$C5AC` before bomb entry |

Both human flags remain set at both checkpoints. In the `bomb-entry` run,
the two human shield turns execute `$B7A6` at elapsed frames **0 and 612**,
each writing byte **3** to `$08DA`. The write is a genuine game instruction,
executed after normal round progression. It establishes initialization of the
byte, without identifying why that separate byte was retained by the author.

External joystick positions reset when this core restores a snapshot. A
continuation without reapplying Up reaches the shield turns but later loses
the humans. The successful continuation explicitly reapplies both physical
inputs at elapsed frame zero. The diagnostic run is retained as
`shield-then-idle`; it is not counted as successful bomb coverage.

The longer continuation begins at the first bomb entry and uses the same held
inputs. It executes both bonuses and subsequent fighting through ordinary
mode dispatch, without a session restart. It executes **80,000 frames** in
**369.81 seconds**, reaches displayed round **61** (stored BCD byte `$61`),
and retains both humans. Its 140 watchpoint pauses comprise 132 known
initialization/selection instructions and eight generic random-memory reads.
There are **zero unexpected watched instructions** in this continuation.

Across all 13 evidence runs, including branches and retained diagnostics,
the package records **136,007 executed frames**, **254 watchpoint pauses**
and **six execution-breakpoint pauses**. These are sums across separate runs,
not the length of a single uninterrupted playthrough. Of the watchpoint
pauses, 246 are known writes and eight are generic random-memory reads.

## Natural reads of the low-memory fields

R16 established mathematical and synthetic witnesses for generic sampling of
the unresolved low state. R19 observes that sampling in a continuous native
session, with neither the memory bytes nor random state supplied artificially.

The first lookup is at `$788E`:

```text
address = $785C + s16(incremented cursor)
```

The stopped registers and stored cursor reproduce these four reads:

| Byte | Elapsed frame in `long-session` | Incremented cursor | Observed byte |
| --- | ---: | --- | ---: |
| `$062C` | 55,161 | `$8DD0` | 0 |
| `$062D` | 55,161 | `$8DD1` | 0 |
| `$08DA` | 56,524 | `$907E` | 3 |
| `$0903` | 56,550 | `$90A7` | 0 |

For example, `$785C + s16($907E) = $08DA`. The instruction copies the loaded
byte into D0.B; the saved D0 value is `$00009003`, independently corroborating
the nonzero byte observed at `$08DA`.

The second lookup at `$7896` also reaches `$062C` twice and `$08DA` twice:

| Target | Elapsed frames | D0.W used as index | Destination |
| --- | --- | --- | --- |
| `$062C` | 55,018 and 55,098 | `$8D6C` | D3.B = 0 |
| `$08DA` | 56,152 and 56,176 | `$901A` | D3.B = 3 |

Its base is `$785C + $64 = $78C0`; thus `$78C0 + s16($901A) = $08DA`.
The analyzer verifies both address arithmetic and the destination register's
low byte for every recorded random hit.

These are **generic memory-sampling reads**, not newly discovered field-specific
consumers. The routine samples a broad address range as its cursor advances.
Actual reachability now has evidence, but calling the bytes flags, counters,
animation state or deliberate random seeds would still assign unsupported
semantics. The four scenery bytes remain outside these lookup envelopes.

## Scope of the observation

Eight byte watches cover seven fields: the word at `$062C/$062D`, bytes `$08DA`
and `$0903`, and four bytes `$1885A..$1885D`. The core's `Guard::eval` compares
the watched byte against the entire logical access span, so byte, word and
longword overlaps are checked. Ordinary stack accesses and instruction-word
fetches also pass through guarded CPU paths.

Several qualifications affect interpretation:

- **Stops are instruction-level pauses.** The core records one watchpoint
  reason after executing an instruction. Multiple accesses can coalesce, and
  the callback does not report bus direction, width or a transaction count.
- **CLR reads before it writes.** The 68000 implementation reads the old
  operand as part of its bus behavior, then writes zero. A stop at that known
  instruction is not evidence that the old value has a gameplay purpose.
- **Watches compare logical effective addresses.** Matching precedes the
  24-bit address mask and the Chip RAM mirror mapping. Other logical aliases
  of the same physical storage can escape these low-address guards.
- **Chipset DMA is separate.** CPU watchpoints do not log Agnus, audio or
  Copper memory transfers. The runner's debugger inspections do not produce
  game-access hits either.

These details are grounded in the pinned core's `MoiraDebugger.cpp`,
`MoiraDataflow_cpp.h`, `MoiraExec_cpp.h`, `CPU.cpp`, `Amiga.cpp`, `Memory.cpp`
and `Memory.h`. They prevent treating a quiet watchpoint as a global proof
that a byte is unused.

The established DMA contracts also narrow the scenery question. The Copper
lists occupy `$BF0..$E74`, `$E74..$EBC` and `$2D3C..$2E90`; the ordinary display
bases are `$70000/$78000`. The highest catalogued music sample endpoint is
`$187C8` exclusive, **146 bytes before** `$1885A`: descriptor
`MusicInstrumentDescriptorF954` requests 2,704 words beginning at `$172A8`.
The effect bank is `$343CA..$481F8`. These established ranges do not overlap
the four bytes. The supporting catalogs are [music-data.json](music-data.json),
[effect-samples.json](effect-samples.json),
[display-copper.json](display-copper.json) and [frame-timing.json](frame-timing.json).
Mutable or unexamined pointer paths are not globally excluded by this check.

## Reproduction and evidence integrity

Run `python3 tools/analyze-native-runtime.py --check` from the project root to
reproduce the manifest. The analyzer derives classifications from known
instruction/target pairs, checks summary counts and final records, verifies
random-read arithmetic, and keeps all unexpected records. It reports validation
failures rather than silently accepting incomplete evidence.

The PAC trace file ended six records early. Its separately captured stdout
copy contains the entire sequence and final summary. The shorter trace is an
exact byte prefix of stdout; no records were synthesized. The package retains
both originals and the prefix/hash proof in
`runtime/evidence/pac/capture-provenance.json`, while `trace.jsonl` uses the
complete stdout copy. This affects capture bookkeeping, not the game input or
the observed command path.

Three retained earlier traces called `$18854` `scenery_group`; this is corrected
to `scenery_tick` in the new runner. The raw earlier records are preserved and
the correction is explicit in provenance. Basic scenery group selection is
derived from `$18862 >> 3`, not from the tick byte.

R19 substantially improves the executed-path evidence. It does not recover
the original author's names, prove whole-program dead storage, or turn the
seven unresolved field meanings into established facts.
