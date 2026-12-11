# R33 — producer domains, ownership and bottom clipping

Date: 2026-10-28 (Europe/Copenhagen). R26 follow-up **group 9**.

R33 is a **static follow-up**, not a gameplay experiment. It enumerates the
original retail bytes, source instructions, initialized slot lifetimes and
established caller parameters for three previously unvisited regions:
`$7088` (AI response), `$1BCE8` (masked sprite-background restoration) and
`$1BDFA` (collision-plane intersection). The machine-checkable result is
[`producer-domains.json`](producer-domains.json); its extractor and 62 isolated
adversarial tests are `tools/analyze-producer-domains.py` and
`tests/test-producer-domains.py`. Every cited instruction anchor is checked
against both its source-record encoding and the SHA-pinned, unpacked retail
image. There are **48** independently checked instruction anchors.

## Outcome, with its exact boundary

| Region | R33 result | Remaining question |
| --- | --- | --- |
| `$7088` | **Conditional data-contract gate.** No nominal move supplies a hold-then-threat history inside its own move; no fetched frame combines the two bits. | An upper-approximate AI request set includes two *aliased* move bytes that permit a forward hold/threat sequence on paper. No ordinary source path establishes the necessary preserved human hold and handoff. |
| `$1BCE8` | **Excluded for all four established initialized restoration call families**, including all 256 integrated Y bytes, inactive slots and 16-bit D2 carry through the four-ball loop. | Unknown/foreign RAM writers, altered floors, noncanonical entry/callback parameters and new callers are outside the claim. |
| `$1BDFA` | **Excluded for the established initialized ball-collision caller** with height 11, including stale inactive slot Y. | A new caller or writes outside the initialized object contract would require reopening the proof. |

None of these instruction starts was observed executing in R33. A closed
**initialized-caller** contract is not a declaration of universal
unreachability, and no disassembly boundary or coverage category was rewritten.

## 1. AI threat and hold: different producers

At `$705C`–`$7088`, the AI tests the selected opponent's nonzero threat
byte at `$817+slot` and compares the **zero-extended** hold byte at
`$802+slot` with 4. `$7088` jumps to an alternate response if both tests
succeed. These are *two state fields*, not synonyms for one animation flag.

Producer audit:

- `$9AAE` loads the frame flag at `$A01C+cursor`. `$9ACE` overwrites the
  threat byte with `flag & $40` on every fresh forward-frame load. This
  means a previously threatening pose does not survive an ordinary reload
  of a nonthreatening pose.
- The hold counter is cleared at move initialization `$987C` and at held
  release `$9B1E`. `$9B74` increments it (up to 120) only when the frame
  has bit `$08`, the slot is human-controlled, and its requested move
  matches the active move. That same forward frame load has just written
  threat zero, unless it has both flag bits.
- Move initialization deliberately **does not clear** the *separate* threat
  byte. A fresh frame load does. Thus stale threat across a move switch is
  real, but the initializer's hold clear blocks the tempting conclusion
  that stale threat automatically satisfies `$7088`.
- Forward cursor and the next-offset table are byte based, and move IDs
  beyond `$28` are **not** rejected. Both of the offset bytes are read via
  `$9E0A+move` and `$9E0B+move`; beyond the nominal 41 entries they alias
  the adjacent pose bytes. The cursor is checked against the exclusive
  end at `$9A68` before any frame flag is read.

The audit enumerates **all 256 move bytes** against the actual retail
image: 128 have a nonempty start/end interval, 87 of those are outside
the nominal 41. Every possible fetched cursor is in **0–242** (exclusive
end at most 243). The raw 256-byte flag read window has one byte with
both bits `$08|$40`, `$5A` at cursor 255, but **no move byte can fetch
cursor 255** through the established offset/end gates. None of the
41 nominal moves contains a held frame followed *later* by a threat frame
inside the same initialized move.

The retained R6 AI-table closure contains **54 candidate request IDs**.
It is explicitly an *upper approximation*: membership does not mean the
live AI has actually chosen a particular ID. Two candidates, `$48`
(span `[12,59)`) and `$54` (`[22,69)`), admit a theoretical first
`hold -> later threat` cursor pair **19 -> 22** and **23 -> 26**. Such
a trace would still need a human to increment the hold, then an AI to
observe the threat without the normal restart/move initialization clearing
the relevant state. The source does not establish such an in-place
AI-to-human-to-AI sequence. The ordinary F1/F2 controller switch stores
human flags at `$6A06/$6A0A` and immediately requests restart at `$6A0E`;
the VBlank service tests it at `$104E`. Results/inactivity and high-score
paths also clear human ownership before later round initialization.

Consequently `$7088` is **not proven reachable**, but the proof is scoped:
ordinary forward playback, source-established ownership transitions and
initialized RAM. Direct alternate entries, external/aliased writes or an
unestablished preserved-state control handoff remain a **named unresolved
producer**, not a synthetic gameplay witness. The model does not treat an
artificially assembled threat=64/hold=4 pair as an observed fight.

## 2. Shared vertical physics produces a finite post-update domain

All values below are integers in stored coarse Y bytes. At `$BD38`, D0
contains the **zero-extended byte** integrated Y and D3 the
zero-extended byte floor. `$BD50` therefore implements the exact
post-update projection, even if the incoming 8.8 velocity or Y fraction
has wrapped:

```text
R_f(y) = y                    if y < f
         (2*f - y) mod 256   if y >= f
       where y is any byte 0..255
```

R33 exhaustively applies this expression to **all 256 possible incoming
Y integers**, not just sampled trajectories or plausible velocities.

| Slot family | Ordinary initialized floor | Exact post-physics Y image |
| --- | ---: | --- |
| Ball slots 0–3 | 85 (`$55`, `$BFCC`) | `0..85 ∪ 171..255` |
| Bomb parent slots 0–1 | 86 (`$56`, `$CA62`) | `0..86 ∪ 173..255` |

`$B766` initializes the five ball slots via `$BA02`, and `$C634`
initializes the ten bomb slots using the same routine. A ball spawn at
`$BFF6` or `$C11C` overwrites Y with 32, 48 or 64 and resets its floor
to 85. A bomb parent spawn at `$CA62/$CABE` writes floor=Y=86; the kick
at `$D1E4` changes flags/velocity/gravity, not its floor. Fragments live
in slots 2–9 at floor 116 and do **not** call the parent's fuse-restoration
site. Retirement at `$BE72` clears flags and X but **retains Y**. The
subsequent inactive-slot drawing/contact loops are included in the bound:
they see either initialized zero/spawn Y or the last post-physics Y; reuse
overwrites Y before activation. It is not valid to ignore inactive slots.

## 3. Exact normalization at the actual callers

Both helpers reject normalized Y `>=200`; their bottom clip body is
selected only when `normalizedY + height >= 201`. Sprite restoration at
`$1BCCE` masks D2 to **12 bits**; collision at `$1BDE0` masks it to
**8 bits**. The distinction matters, so R33 evaluates each caller in its
own register-width domain.

| Entry / family | Y and height supplied | Largest admitted bottom sum | Bottom clip? |
| --- | --- | ---: | --- |
| `$7F06/$7F10`, scene pointer | Y=138, h=7 | 145 | No |
| `$A5CC` via A6, high-score border | Y=120..184, h=3 | 187 | No |
| `$C3A2`, four ball sprite restorations | per-slot Y+96 in 16-bit D2, h=11 | 192 | No |
| `$D272`, old bomb fuse | parent Y+96−8, h=13 | 187 | No |
| `$C3C0`, ball collision | `(Y+96) mod 256`, h=11 | 192 | No |

For the collision caller, normalized Y is `(ballY+96) & $FF`.
Bottom clipping would require stored ball Y **94–103**, none of which is
in the exact floor-85 image or the initial spawn values. For the bomb
fuse, the required parent Y **100–111** is likewise absent from floor-86
image and the spawn value 86.

For the *sprite-restore* ball loop, `$C2C8` clears D2.W only once.
Each of four slots does `MOVE.B slotY,D2; ADDI.W #96,D2` at `$C2FA/$C2FE`;
the **upper byte persists** and can carry across slots. R33 does not
discard this detail: a finite dynamic program enumerates every allowed Y
at each of the four positions, including old inactive-slot positions.
The possible high bytes after each iteration are respectively
`{0,1}`, `{0,1,2}`, `{0,1,2,3}`, `{0,1,2,3,4}`. With D2 masked
to `$0FFF`, admitted Y is 96–181; larger D2 states are rejected. No
admitted position has a bottom sum over 192. A carried high byte may
*suppress* a draw; it cannot create a lower-edge clip in this domain.

These are **bounded exclusions**, not statements about arbitrary injected
Y=190, malformed heights, a patched floor or direct calls with invented
register contents. The tests include positive synthetic counterexamples
outside the domain to confirm that the clipping predicate itself works;
these do not add instruction dispatch or gameplay captures.

## 4. Reproduction and preservation

R33 does not execute an emulator, create a new gameplay capture, write game
RAM, change a byte of the retail executable, or relabel any unvisited
instruction. It retains all **191** prior canonical captures and their
**277,610** frames, **3,651,069,794** in-image dispatches,
**9,653/10,020** visited instruction starts (96.34%),
**367** unvisited starts in **41** gaps and **222/229** direct-call
entries. The three inspected starts still have **zero** cumulative
dispatches. Instruction-start coverage is not branch coverage.

From the full project, after assembling the byte-identical source:

```sh
python3 tools/analyze-producer-domains.py --check
python3 tests/test-producer-domains.py
```

The analyzer also accepts `--image /path/to/unpacked-retail.bin` and checks
its exact SHA before extracting the data-contract report. The entire normal
regeneration and independent assembler verification are recorded separately
in [`producer-verification.txt`](producer-verification.txt), with full
per-file historical preservation proof in
[`producer-preservation.json`](producer-preservation.json).

## Next decision: R26 group 10 is provenance-gated

R34, if undertaken, would begin with **provenance verification**, not
restarting a runtime experiment from the inherited bypass variant. The
available runtime image replaces the original retail disk-check JSR at
`$180A` with three NOPs; the correct source listing **retains** that JSR.
Group 10 needs an independently attributed retail disk/boot route with
correct drive selection, motor, side, cylinder and rotation state **before**
any original-check or failure-presentation experiment. Without that
material, this stage stops at the documented gate. The earlier no-human
wrap, special contact shapes, score saturation, narrow scene placement,
exact ties and high-score lower-edge cases remain separately open.
