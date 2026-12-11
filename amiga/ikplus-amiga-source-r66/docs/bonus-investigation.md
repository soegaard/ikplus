# Bomb inputs, fragment contact and residual mask code (R23)

R23 adds **17 instruction starts** to the recorded execution union and supplies
direct snapshot evidence for the opposite-facing bomb kick. The full source
still reconstructs the same 362,496-byte retail image. No routine name, CPU
range, game instruction or data byte is changed by this stage.

The combined R21–R23 evidence visits **9,529 of 10,020 decoded instruction
starts (95.10%)** and **222 of 229 direct-call target entries**. Coverage is a
measurement of these experiments. It is not a percentage of recovered source
meaning, a branch-completeness claim, or proof that unvisited code is dead.

The machine-readable union is [bonus-coverage.json](bonus-coverage.json).
Its 43 gameplay segments contain 93,395 emulated frames and 1,228,127,198
instruction dispatches. The 17 new R23 segments account for 29,471 frames and
393,212,497 dispatches. Repeated checkpoint prefixes remain separate measured
workloads; they are not presented as one continuous playthrough.

## The new evidence

| Investigation | New segments | Emulated frames | Result |
| --- | ---: | ---: | --- |
| Opposite-facing low kick | 3 | 4,211 | Actual turn animation, facing-zero strip, positive-X object state, and the full replay's score award |
| Edge positions and held/pulsed actions | 6 | 8,640 | Up to nine births; random-column selection, interval floor and right-edge clipping |
| First fragment contact and traversal timing | 8 | 16,620 | Contact-time snapshot before the hit latch; best tested traversal reaches 17 births |

All segments start from the same unmodified bomb-entry snapshot at `$C5AC`.
They use normal joystick actions and the unchanged local R21 native runner.
The emulator core is the pinned vAmigaWeb checkout at
`42bdfa2f70c0f1a34d6bad74a378c021cf04e42a`, reporting version 4.3.6.
The run plan and exact schedules are in [runtime/bonus](../runtime/bonus/README.md).

### Turning is an animation action

Walking alone does not flip the fighter's facing. Down+Fire selects move `$0D`;
its animation flags reach the existing facing-toggle instruction. Releasing
fire and pulsing Down then exposes the other side of the low-kick strip.

The positioning trial draws that strip but does not kick a bomb. Moving farther
left before turning produces one admitted kick in the full replay. A separate
short replay of the same input prefix stops at `$D21A`, after the direction
branch and before the score setup.

The independently decoded short snapshot records fighter slot 1 at coarse
X=46, facing 0, pose `$20`, hold count 1, and bomb slot 0 at X=80/Y=86. The
bomb has flags `$13`, gravity `$30`, horizontal velocity **+1.0** and vertical
velocity **−3.0**. The source branch at `$D210` executes; its X-negation call
at `$D214` does not. The later score-award call executes once in the full
replay and zero times in the short stopped replay.

This distinction matters: the short snapshot verifies object bytes before
the award. The full replay supplies the subsequent execution evidence. They
are two observations of a repeated prefix, not two independent kicks in one
game timeline. See [opposite-kick.md](opposite-kick.md).

### Longer survival reaches new spawn behavior

The first six birth columns are prescribed by the source table. Staying near
the right edge lasts long enough to reach births seven through nine and the
random-column selection consumer. It also reaches the spawn-interval clamp.
Down at the edge exercises the clip-mask loads and X-limit comparisons in
both the silhouette renderer and the contact painter.

A diagnostic repetition stops before `$CEBE`, the first-fragment-hit body.
At that instant the hit flag is still zero. The active contact object is
fragment slot 6 with integer coordinates X=151/Y=59, while fighter slot 1 is
at X=134. The full split values are `$97B1` and `$3B60`. The contact
helper returned nonzero first-mask overlap in D3. This is an event-time
observation; it is stronger evidence than trying to infer contact positions
from the later failed-turn snapshot.

Moving left before that burst, then alternating direction every 300 frames,
extends the attempt to **17 births**. Six further periods—180, 220, 260, 340,
380 and 420 frames—reach between 10 and 12 births. None succeeds. Seventeen
is the best result among these tested schedules, not a maximum imposed by
the game and not evidence that the remaining turn is impossible.

The completed survival attempts stop before `$C766`, with the player hit, spawning
incomplete and all ten objects drained. A requested success breakpoint at
`$C6C8` was not reached. The count-27 fuse-wait removal, early-fuse explosion,
32-birth completion and 5,000-point award still have no gameplay observation
in this campaign. See [bomb-survival.md](bomb-survival.md) and
[bomb-contact.md](bomb-contact.md) for every successful and unsuccessful probe.

## Exactly which instruction starts were added

| Source operation | New starts | Count |
| --- | --- | ---: |
| Mirrored context input-map selection | `$6DD8`, `$6DDE`, `$6DE2` | 3 |
| Facing-zero kick-strip placement | `$C8DC`, `$C8E0`, `$C8E2` | 3 |
| Spawn-interval clamp store | `$C9D0` | 1 |
| Random-column consumer | `$CAA4`, `$CAA8`, `$CAAC`, `$CAAE` | 4 |
| Silhouette right-edge clipping | `$1BF70`, `$1BF76`, `$1BF7A` | 3 |
| Contact-painter right-edge clipping | `$1C0F6`, `$1C0FC`, `$1C100` | 3 |

Per-investigation gains overlap and must not be added. The union analyzer
compares all new raw captures with all 26 R21/R22 gameplay captures and
deduplicates addresses. Of the 9,529 visited listing starts, 9,528 retain the
reference first opcode. The remaining start is the established uploaded NOP
at `$180A`, replacing the retail disk-check JSR; the two following NOP starts
inside that retail instruction are accounted for separately. There are no
additional unexpected image PCs, changed/mixed first opcodes, odd PCs or
upper-address aliases in the retained dispatch evidence.

## Why another 87 instructions remain unvisited

The [mask reachability audit](mask-reachability.md) examines two residual
regions: `$973E..$97B0` and `$1BFA8..$1C076`. Their 27 and 60 decoded
instructions have no external incoming edge in the established unchanged-code
control-flow inventory. Immediately preceding `RTS` instructions prevent
normal fall-through. The known computed destinations and exception/return
anchors do not enter either region.

The audit also searches every aligned image word for relevant direct-transfer
forms and PC-relative address construction. It retains all 23 exact numeric
longword matches rather than suppressing asset coincidences. Two matches are
internal call operands; the other 21 have established artwork/packet contexts
and no demonstrated code-pointer consumer.

Normal bomb play uses `OrBackgroundAndTestSpriteContacts` at `$1C076`. Its
46-byte background-OR row body is byte-identical to a portion of the residual
standalone helper, but it is stored and executed separately. Thus ordinary
play performs the operation without visiting the residual instructions.

This explains their absence under the audited roots and known graph. It does
not establish the original author's intent, rule out execution after code or
saved PCs are changed, or identify an undocumented debug command. The mask
audit independently checks the retained 26-run R21/R22 baseline; the combined
R23 coverage report separately confirms that all 87 remain unvisited.

## The seven data fields remain unresolved

The word at `$62C` and bytes at `$8DA`, `$903`, and `$1885A..$1885D` retain
their automatic names. The complete R23 physical captures contain zero
transfers to these eight watched bytes, with zero dropped records or output
errors. This establishes absence in these observation intervals, not absence
of all possible consumers. It supplies no basis for guessing new names.

The next runtime target is responsive movement before fragment contact, to
reach the later fuse and turn-completion conditions. The seven field meanings
are a separate question: more gameplay may still reveal a consumer, but the
absence of such a consumer in these experiments cannot recover an original
source name or prove that a field had an active role.

## Capture and source verification

One initial 420-frame-period attempt produced an incomplete normal trace.
It was quarantined intact under `runtime/bonus/rejected/` and excluded from
the gameplay evidence. The replacement was rerun with the
same input schedule and observation settings. No missing rows were synthesized
from its separate stdout log. Every included capture must pass the same
normal/coverage/physical completeness checks.

The per-run invocation manifests record configured breakpoint addresses,
including targets never reached. The raw runner header alone records only
their count. Inputs are validated as an exact delivered prefix: a terminal
breakpoint legitimately leaves later scheduled actions pending. Breakpoints
stop before dispatch, so arrival alone is not counted as executed coverage.

The full regeneration command is documented in the project README. It
independently reassembles the annotated source, rebuilds its index and runs
all retained R19–R22 gates plus the new audits. The individual R23 commands are:

```sh
python3 tools/analyze-bonus-coverage.py --check
python3 tools/analyze-opposite-kick.py --check
python3 tools/analyze-bomb-survival.py --check
python3 tools/analyze-bomb-contact.py --check
python3 tools/analyze-mask-reachability.py --image build/reconstructed.bin --check
python3 tools/analyze-physical-runtime.py --evidence-dir runtime/bonus-evidence --output docs/bonus-physical.json --check
python3 runtime/bonus/replay.py --validate-only
```

See [source-verification.txt](../runtime/bonus/source-verification.txt) for the
completed result and [provenance.json](../runtime/bonus/provenance.json) for
source, runner, checkpoint, input, capture and report hashes.
