# R34 — authentic fighting hit, packed-BCD score and round-point commit

R34 returns to the open **fighting/scoring path**, leaving the retail
disk-check investigation aside. The principal result is a **naturally earned
hit with an actual pre-commit CPU state and a zero-frame post-award machine
state**. We can now verify which fighter hit whom, the exact contact lane,
the inclusive reach test, the one-point award, the packed-BCD score change,
and the separate six-pip drawing loop.

The more restrictive **five-plus-two → seven** case remains **unobserved**.
Four predetermined physical continuations from a *genuine* five-point state
miss the class-two branch. Neither a schematic byte-add calculation nor a
different five-to-six sequence is presented as the missing runtime proof.

## Original machine and bounded procedure

The exact retained R33 baseline is `ikplus-amiga-source-r33.zip`,
377,920,828 bytes, SHA-256
`3b07e6b977c8993166c38adc04c54e53844f71ced3dfe6793672fdd940d0daa9`.
The original human-vs-human checkpoint is the preserved R30
`placement-two-human-root/final.vasnap` (SHA-256
`97121461dbbc2883af352bb74e9817887fe8789bd458e3b09c320f6598b58a31`).
The port-2 joystick controls **white (slot 0)**, and port 1 controls
**red (slot 1)**. No new emulated RAM, CPU registers, pose, score, collision
state, random seed, game code, PC, or AI state are written. The normal
runtime-only disk-check NOPs inherited from R30 are not present in the
reconstructed retail source or any distributed retail image.

The native observer was **freshly rebuilt** from vAmigaWeb commit
`42bdfa2f70c0f1a34d6bad74a378c021cf04e42a`, applying the retained
`vAmiga-core.patch`. Its 11,902,824-byte binary has SHA-256
`149bfddecf7b45bb12ec841b61e0f1c277c73f67664d377ef1d7e87409f28a98`:
**different binary hash** from the earlier R30/R31 native build. Before
the new tests, this rebuild independently replayed R31's complete
`contact-score-white` trial and exactly reproduced its retained state,
input and execution evidence; no historical observer identity was rewritten.

Six first-pass cases, physical scripts, frame bounds, and stop rules were
recorded in [the immutable initial protocol](../runtime/fighting/protocol-initial.json)
and [hash freeze](../runtime/fighting/frozen-provenance.json) before R34
gameplay. After those six results, but before any dependent capture, the
[continuation amendment](../runtime/fighting/continuations.json) selected
the **first actual hit** for a before/after award control and 25-frame visible
successor. The selected cases and all bounded misses are preserved in the
[canonical plan](../runtime/fighting-evidence/plan.json).

## A real attack connects at elapsed frame 117

The original R31 white-attack physical script is replayed from the genuine
two-human root, this time breaking at `$7B30` **before** the first
`CommitFighterContact` instruction. The stopped CPU has hit class `D0.W=1`,
target `D1.B=1`, attack index `D2.B=4`, and zero round points for all
three fighters. The state pins every relevant shape and reach input:

| Field | Actual value | Interpretation |
| --- | --- | --- |
| Attacker | slot 0, pose `$15`, X=55, facing=0 | White, recognized attack index 4 |
| Target | slot 1, pose `$20`, X=74, facing=0 | Red, contact shape `$17` (23) |
| Attack mask / live lane | `$0C` / lane 2 | Lanes 2 and 3 eligible; lane 2 passes first |
| Attack X offset / target-lane offset | 26 / 10 | Original retail contact tables |
| Attack/target anchors | 81 / 84 | Stored at `$83A` / `$83B` |
| Width / facing pair / geometry | 5 / 0 / 0 | No sign or byte-wrap ambiguity in this instance |
| Horizontal delta | 2 | `81 − 84 + 5 = 2`; accepted inclusively in `[0,5]` |
| Class-selection flag at geometry 0 | 1 | Original code selects class one, not class two |

The initial attack width, lane mask, offsets and pose-to-shape map match
the independently extracted
[retail contact tables](fighter-contact-tables.json) **byte for byte**
in the actual emulated Chip RAM. This is **not a pixel-mask collision**:
normal fighter contact uses six pose-dependent horizontal anchors and
an oriented byte difference, stopping at its first accepted lane.

## Zero-frame proof of hit and score stores

The selected checkpoint resumes with neutral physical input. It runs
the actual game instructions and stops at `$7D02`, *before* the first read
of the updated round-point count that starts pip drawing. It completes
**zero full frames** and has exactly these relevant game-state differences:

| Field | Before → after | Meaning |
| --- | --- | --- |
| `$80C` | `0 → 1` | Red's hit class becomes one |
| `$80E` | `0 → 1` | White marked as successful attacker this pass |
| `$842` | `0 → 1` | Pending round-point increment is one |
| `$7D2` | `0 → 1` | White earns one round point |
| `$846`, `$7D7` | `00 → 02` each | White round and total packed-BCD hundred-point score become **200** |
| `$7D5` | `00 → 02` | BCD score latch records the awarded hundreds byte |
| `$8CB`, `$8CE` | `0 → 86`, `0 → 125` | Red's floating award position |
| `$699` | `0 → 255` | Target recovery/wait field |
| `$92D` | `6 → 1` | Current HUD text color |

Exactly **85 of 2,097,152 Chip RAM bytes** differ between the machine
snapshots: 50 saved CPU-stack bytes, these 11 game-state bytes, and 24
score-glyph bytes. The 24 glyph bytes form **12 identical pairs** separated
by `$8000`, one per screen buffer. Every other Chip RAM byte is unchanged.
It would be incorrect to say that the pip paint has already executed at
this breakpoint; `$7D02` is still *pre-dispatch*.

A separate 25-frame ordinary-input successor actually executes the
`$7D24` pip painter six times and the return at `$7D36` once. White's
round point stays at one. In the image, white stands beside the fallen red
fighter and the floating **200** appears. This later image is a
**gameplay successor**, not an isolated image-difference caused only by
the earlier two stores:

![Authentic hit and 200-point label after 25 more frames](../runtime/fighting-evidence/fight-first-visible/framebuffer.png)

The PPM is the original machine framebuffer. This PNG is a strictly
lossless derivative, checked against its exact RGB payload.

## Four bounded tests from five earned points

The existing R31 white-attack input script is run for exactly **1,025
frames**, giving white **five points**, red zero, AI fighter two two,
while still in fight mode 1. All four new trials restore this exact,
independently verified parent snapshot and use frozen physical joystick
schedules. Each runs for at most 350 frames and stops early only if
the class-two branch `$7AF4` is reached.

| Physical continuation | Actual frames | Actual white points | End mode | `$7AF4` dispatch |
| --- | ---: | ---: | ---: | ---: |
| Repeat Down+Right | 350 | 5 | 1 | 0 |
| Switch to Down+Left | 350 | 6 | 3 | 0 |
| Red pivots left; white attacks right | 350 | 6 | 3 | 0 |
| White Up+Right+Fire | 350 | 5 | 1 | 0 |

Every trial is **complete**, including all four negative results. None
dispatches the point-clamp store `$7CFC`, either. The source says
`(points + pending) & $FF` is compared as a signed byte and set to seven
if that result is in `7..127`, so for the ordinary `5 + 2` case it
**would** store seven; six visible pip cells are separate. That conditional
arithmetic is established statically, but **R34 does not exhibit a live
five-plus-two award**. The two six-point outcomes also coincide with
an actual transition to game mode 3, not a pre-award class-two witness.

## Coverage, replay and preservation

| Measurement | R33 retained gameplay | R34 cumulative |
| --- | ---: | ---: |
| Canonical complete gameplay captures | 191 | **199** |
| Total emulated frames | 277,610 | **280,177** |
| Total instruction dispatches | 3,651,069,794 | **3,687,015,289** |
| Visited decoded instruction starts | 9,653 / 10,020 | **9,653 / 10,020** |
| Unvisited starts / regions | 367 / 41 | **367 / 41** |
| Visited direct-call targets | 222 / 229 | **222 / 229** |

Eight canonical captures add 2,567 frames and **35,945,495** dispatches,
but no new decoded starts. The counters are instruction dispatches, **not
branch coverage**. The 199-run union contains no unexpected instructions,
odd PC executions or upper-address aliases.

All **eight new canonical captures** have full **PASS** independent replay:
freshly reconstructed dependent checkpoints, normalized complete trace
events, per-PC coverage counts, physical-access logs, full decoded and
timestamp-normalized encoded machine snapshots, CPU state and exact PPM
framebuffers match. No replay attempt or the earlier native-toolchain
control is added to the 199 canonical gameplay captures.

The [runtime semantic audit](fighting-runtime.json),
[combined coverage](fighting-coverage.json),
[replay record](../runtime/fighting/replay-verification.json) and
[reproduction instructions](../runtime/fighting/README.md) permit independent
checks. The modified assembly source and its annotation upstream retain
the exact 39,240 noncomment lines, all 10,020 instruction records and
every original byte. vasm 2.0f independently assembles the 362,496-byte
unpacked image to SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`;
all **2,643** maintained addresses, 39 local constants and 10 selected
Amiga audio include constants agree.

**Next open questions:** obtain a real geometry-seven/non-seven pair for
shape `$13` (`$793A`), obtain a genuine five-point *class-two* award and
its `$7CFC` store without state injection, or investigate a distinct
non-disk game subsystem. The retail disk-check remains explicitly deferred.
