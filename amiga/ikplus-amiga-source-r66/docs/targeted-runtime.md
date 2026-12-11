# R22: targeted execution and the remaining coverage gaps

R22 adds **160 observed instruction addresses** to the R21 campaign. Nine
new native vAmiga runs exercise held fighting poses, bomb kicks, title start,
two-player help, a warning-triggered warm reset, manual score browsing and
initials timeout. Two independent audits explain limits of further ordinary
music playback and of restoring the skipped retail disk call.

The full source still reconstructs the 362,496-byte reference exactly. These
changes add measured explanations and comments; they add no routine names,
instruction ranges, guessed field meanings or executable changes. The emulator
is the locally built vAmigaWeb core, with the unchanged R21 native driver.
The new experiments use real emulated keyboard or joystick input from saved
gameplay checkpoints. They do not edit game RAM or jump into a desired mode.

## Measured progress

| Measure | R21 | R21 plus R22 |
|---|---:|---:|
| Recorded gameplay segments | 17 | 26 |
| Emulated frames across those segments | 49,097 | 63,924 |
| Actual instruction dispatches | 645,591,469 | 834,914,701 |
| Observed decoded instruction starts | 9,352 / 10,020 | **9,512 / 10,020** |
| Address coverage | 93.33% | **94.93%** |
| Unvisited decoded starts | 668 | **508** |
| Observed direct-call target entries | 222 / 229 | **222 / 229** |

Frames and dispatches are the sum of checkpoint branches, not the length of
one continuous game. The new workload is 14,827 frames and 189,323,232
dispatches. Address coverage counts each decoded start once even when a loop
executes it millions of times. It does not measure complete branch coverage,
full instruction operands, or the percentage of original source meaning
recovered.

The joined [coverage report](targeted-coverage.json) is recomputed from all
26 complete captures. It retains the R21 physical/dispatch fixture separately
and excludes it from gameplay. The wrapper links the existing evidence into
a temporary combined view; it does not copy or invent instruction records.
Its explicit `capture_locations` map identifies the real file for every run.

The supplied game variant still replaces the reference disk-check JSR at
`$180A..$180F` with three NOPs. Of the 9,512 observed listing starts, 9,511
retain the reference first opcode word. The variant's extra NOP starts are
reported separately. There are no unexpected in-image instruction starts or
other changed/mixed first-opcode records in this combined campaign.

### Contribution of each new run

| Run | Frames | New addresses in declared accumulation order | Established result |
|---|---:|---:|---|
| `title-start` | 1,400 | 8 | F1 during title reaches the title-specific Copper and black-palette restart body. |
| `auxiliary-arch` | 650 | 0 | ARCH accepts message ID4 and executes its hold setup; all addresses were already covered. |
| `two-player-help` | 900 | 6 | Help with two humans reaches the second fighter's belt-name text consumer. |
| `auxiliary-warning-reset` | 1,800 | 18 | A second weighted warning enters warm startup; a particle-velocity redirection body also runs. |
| `fighter-hold-walk` | 1,500 | 42 | Held-pose continuation/release and the facing-zero backward-walk exit execute. |
| `bomb-kick-pulses` | 2,000 | 75 | Three admitted bomb-kick bodies execute, plus moving-object shadow and clipping paths. |
| `browser-entry` | 1,927 | 0 | Ordinary attract play creates the pre-dispatch checkpoint for manual browsing. |
| `browser-manual` | 1,450 | 6 | Manual scrolling reaches both row bounds. |
| `initials-timeout` | 3,200 | 5 | Selection wraps, no character is accepted, and the timeout cleanup completes. |

The bomb run has 109 addresses absent from R21, but 34 also occur in the
preceding fighter run. Its incremental contribution is therefore 75. Both
zero-gain runs are retained: ARCH confirms a requested command, while the
browser-entry capture is the actual predecessor checkpoint of browser-manual.

## Fighter holds and three bomb kicks

The [fighter and bomb audit](fighter-bomb-probes.md) distinguishes entry to a
routine from execution of its relevant consumer. Holding Down without fire
reaches the held-pose handler. The fighter probe records 102 hold increments,
four release paths and one backward-walk exit with the source's facing-zero
negative-three coarse-X adjustment. It does not reach hold-counter saturation.

The bomb probe briefly moves both controllers left and then pulses Down.
The low-kick contact strip is available only during the first few hold ticks,
so this input repeatedly creates that window. There are **101 strip-painter
calls**, seven nonzero contacts reaching the already-kicked latch test, and
**three complete admitted-kick bodies**. Each of the 25 instructions in the
commit body executes three times, including the flag and velocity stores,
the mirrored X-speed negation and the hundred-point award call.

The source contract supplies the meaning of those stores. Aggregate dispatch
counts establish their execution, but do not identify the bomb slot or exact
coordinates of each kick. The physical watcher is deliberately narrow and
does not record those object fields. No event-time object values or particular
player attribution are inferred from the final snapshot. The run ends in
bomb mode after the active turn has been hit; it does not demonstrate a
32-bomb completion or the 5,000-point success award.

## Manual high-score browsing

An ordinary attract replay reaches `$A3B4` after 1,927 frames and stops
**before** that instruction. Its dispatch count is zero. The saved first
visible row is 49, the last of the fifty visible table rows. The second replay
resumes that checkpoint and dispatches `$A3B4` once.

The manual input first requests Down at the last row, then holds Up long
enough to reach row zero, and finally holds Down long enough to return to
row 49. The game's key table translates raw Up/Down `$4C/$4D` into history
bytes `$48/$50`. The browser tests those bytes and bounds the row at zero
and `$31`.

The captured body counts are:

- 58 lower-bound tests and **49 row decrements**: nine requests are rejected
  at the lower bound.
- 68 upper-bound tests and **49 row increments**: nineteen requests are
  rejected at the upper bound.
- **Zero automatic row decrements** at `$A3E0` in the manual capture.
- One browser cleanup at `$A3EC`, followed by return to title mode eight.

Independent snapshot decoding confirms final row 49 and equality of every
field in all six score arrays before and after browsing. The probe does not
establish both possible fighter/text drawing orders; the alternate drawing
order is a separate coverage question.

## Initials timeout saves the buffer

The timeout experiment reuses R21's normal-play qualification checkpoint:
8,900 points at zero-based row 12, immediately after an older equal score.
It enters the initials routine through the saved call, moves right for
220 frames, releases the direction and never presses fire.

The selection increment executes 43 times. The Z-to-blank wrap executes
once, and selection finishes at **Q, glyph `$21`**. The acceptance store at
`$A848` has **zero dispatches**. The accepted-character buffer therefore
retains three dot glyphs, `$0C,$0C,$0C`.

On timeout the three array stores at `$A8A2`, `$A8AA` and `$A8B4` each execute
once. They actively rewrite the three placeholder initials. The final row
is still **8,900 / `...`**, with its candidate marker, and all six score
arrays have the same final values as the pre-entry checkpoint. Equality of
those final values does not mean no stores occurred.

The later cleanup clears the border word and outside-fight control, restores
the scene and returns to mode eight with all human flags clear. The selected
glyph and the accepted buffer are separate data. The current selection is
painted by the finish routine but is not automatically accepted on timeout;
no permanent mismatch in the later display is asserted.

## Title and auxiliary keyboard consumers

F1 during title execution reaches `$1060..$1086` once. That body switches to
the plain Copper list, applies the black palette and suppresses display
updates before the game's restart. F1/F2 accepted after title execution can
take another branch, which explains the earlier gap.

The auxiliary probes pause immediately before `$6960` and resume normally.
The stopped register values identify message ID4 for ARCH, ID3 for Help with
two humans, and ID5 twice for the weighted warning. Those stops are
pre-instruction observations. Separate coverage counts confirm that the
message store executes after each stop.

The two-player Help probe then reaches `$1FE0` and its belt-name painter call
45 times. Here “player1” in existing labels means zero-based fighter slot 1,
the second fighter. Seeing the message ID alone would not establish that the
second belt-name insertion had executed.

The repeated-warning probe uses the existing four-key signature twice. It
records two warning additions, one warm-start entry, and only one message-hold
initialization. The second warning branches to startup instead of initializing
a second hold. Startup clears the warning word. This run also reaches the
18-instruction particle-velocity redirection body at `$3024..$306A`.

The input files record requested scheduling precisely. Native keyboard hold
values are converted to seconds using the emulator refresh rate; release is
not promised at `requested_frame + hold_frames`. The raw key-down/up records
observe the emulator keyboard state, while the game's executed consumers
provide the evidence of command acceptance. Joystick changes in these probes
are applied at their recorded requested frames.

## Four missing music commands are now explained

The [music reachability audit](music-reachability.md) parses all **1,054
physical event records** and follows the four loaded voice sequences until
each state repeats. Commands `$00`, `$18`, `$24` and `$28` are absent at every
event boundary, including the 24 unlisted records in seven fragments.

All four voice sequences close. A zero longword in a pattern list invokes
the list restart before the event decoder; it is not command `$00`. Word
matches inside durations, pointers and parameters do not count as command
events. The analyzer pins the event widths, cursor updates and restart code.

This is stronger than merely waiting longer without hitting a handler:
the audited transitions cannot generate a missing command from the unchanged
loaded data. It is still bounded by those data and transitions. An alternate
event source, an outside rewrite or another entry path would need separate
evidence. Synthetic commands could test handler semantics, but would not
establish their use in original gameplay.

## The retail disk path needs earlier machine state

The [disk-path audit](retail-disk-path.md) checks the original instruction
contract and independently decodes the available entry checkpoint. DF0 is
inserted, but the controller has **no selected drive**. The retail check
does not select one before requesting DMA. In the pinned core an unselected
drive provides zero data bytes, so restoring the six-byte JSR alone would
not recreate the inherited state of the original loader.

The audit also corrects the R21 explanation of `$248C0`. The live
`FinishStartupDriveSelection` routine returns at `$2488E`. The three callers
of the delay at `$248C0` belong to the separate residual island beginning at
`$24890`, whose external entry remains unestablished. Restoring the retail
check would not by itself reach that island.

The static audit specifies the polling count, scan alignment, boundary reads
and immediate failure on a wrong first predecessor. Its twenty constructed
scan fixtures verify that model. They are not emulator observations and add
no gameplay coverage. A faithful retail-success experiment needs an original
boot path or a verified pre-check checkpoint with the expected disk and
controller state.

## What is still unknown

There remain 508 unvisited decoded instruction starts. Their detailed
contiguous groups, nearest navigation labels, per-span counts and computed
entry observations are in [targeted-coverage.json](targeted-coverage.json).
The seven unvisited direct-call entries are unchanged: the residual mask
copy helper, optional horizontal-velocity halving, two residual hexadecimal
HUD writers, the retail disk check and its live drive-finishing helper,
and the separately classified residual drive delay.

These seven call entries are distinct from the **seven unresolved data
fields**: the word at `$62C`, bytes `$8DA` and `$903`, and bytes
`$1885A..$1885D`. All remain unnamed. The nine new physical captures contain
72 target transfers: 45 established initialization writes and 27 reads made
by memory-clear instructions. There are no target DMA accesses, no generic
random-memory reads in these new captures, and no unclassified CPU transfers.
All captures are complete, with no dropped records or output failures.

The earlier R19/R20 evidence of generic random-memory sampling is retained.
Neither a CLR read nor generic sampling establishes a dedicated use of the
old field value. The new modes therefore narrow the observed search without
proving that a field can never be used.

Further useful experiments have concrete prerequisites: a longer surviving
bomb turn for later spawn/fuse/completion branches, the opposite kick-facing
path, and authentic earlier disk state for the retail check. The four absent
music commands do not need more unchanged playback cycles. Residual code and
unresolved storage should keep explicit limits until an incoming path or a
dedicated consumer is found.

## Reproduction and byte preservation

The [targeted runner guide](../runtime/targeted/README.md) gives the nine input
schedules, checkpoint dependencies and commands. The runner's core sources,
patch and native executable identity are the same as the accepted R21 atomic
publication build. Original R22 captures were run individually; the supplied
orchestration script is separately checked against their metadata and its
dependency rules.

The new offline checks are:

```sh
python3 tools/analyze-targeted-coverage.py --check
python3 tools/analyze-targeted-runtime.py --check
python3 tools/analyze-fighter-bomb-probes.py --check
python3 tools/analyze-music-reachability.py --check
python3 tools/analyze-retail-disk-path.py --check
python3 tools/analyze-physical-runtime.py --evidence-dir runtime/targeted-evidence --output docs/targeted-physical.json --check
```

`tools/regenerate.py` incorporates these checks after full disassembly,
source formatting, independent assembly, symbol validation and all retained
audits. The [verification record](../runtime/targeted/source-verification.txt)
records the resulting source and binary hashes. Commentary is excluded from
the instruction/data audit hashes, so adding an explanation cannot silently
change the pinned executable contract.
