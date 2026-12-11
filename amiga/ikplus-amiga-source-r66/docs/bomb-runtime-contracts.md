# Bomb object service, fuse control and fragment contracts (R11)

The bomb service observes and changes its ten slots **in order**, then attempts
one new allocation. A parent allocated after that scan is neither counted nor
drawn by the scan that allocated it. Fragments created by parent slot 0 or 1
can, however, move, spin and draw when their later slots are reached in that
same scan. The active flags, state selector, retained fields and saved drawing
pointers are separate parts of this contract.

R11 adds **36 internal stage labels** and comments inside already recovered
code. It adds **no executable bytes, CODE ranges, PTRS ranges or changed
code/data classifications**. The maintained evidence is
[ikplus.asm](../source/ikplus.asm),
[bomb-runtime-contracts.cnf](../disassembly/annotations/bomb-runtime-contracts.cnf),
[bomb-runtime-contracts.json](bomb-runtime-contracts.json), and
[analyze-bomb-runtime-contracts.py](../tools/analyze-bomb-runtime-contracts.py).
Addresses below are hexadecimal runtime addresses; range ends are exclusive.
Subtract `$600` for a reference-file offset.

This is an instruction and finite-model audit. It supplies drawing/contact
outcomes and random selectors explicitly; it does not emulate collision
bitmaps, a whole game, foreground/interrupt interleaving or Amiga timing.
Nothing here establishes a new playthrough, unpacking observation, visible
fault or attack identity.

## What the player sees

Bombs have a waiting fuse, an early burning stage, an optional second wait and
a final burning stage. A kick changes the bomb's motion and awards its score
without restarting those stages. A burst keeps its parent slot for the
foreground central blast while a separate group of fragments moves under
gravity. The first admitted fragment/body contact starts the failed-turn
reaction; it does not itself delete that fragment. These presentation roles
follow the existing entry points and caller order, rather than measured
animation rates. See [bomb-bonus.md](bomb-bonus.md) for the foreground round
and central-blast overview.

## How the data is represented

The nineteen byte arrays at `$6BB..$779` each contain ten parallel slot fields.
Position and velocity integer/fraction halves are separated by ten bytes;
they are not adjacent big-endian words. `BonusObjectFlags` at `$70B` admits
the slot when its **entire byte is nonzero**. `BombObjectStates` at `$747`
selects a handler through its low three bits. The saved framebuffer and
shadow arrays at `$77A` and `$7A2` instead have ten **longword** entries.
The [ball-bonus contracts](ball-bonus-contracts.md#4-split-arithmetic-and-branch-order)
establish the shared split arithmetic, floor branch order and selective
retirement used here.

| State low bits | Handler | Control on an ordinary admitted visit |
| --- | --- | --- |
| 0 | `$C92E` | Return without object work. |
| 1 | `$CB1C` | Restore/test kick; decrement first wait; perhaps enter 2; move; draw if active. |
| 2 | `$CBFC` | Restore/test kick; perhaps advance phase; enter 3 or explode at its threshold; move/draw only if not exploding. |
| 3 | `$CC66` | Restore/test kick; decrement middle wait; perhaps enter 4; move; draw if active. |
| 4 | `$CCA4` | Restore/test kick; perhaps advance phase; explode at its threshold; otherwise move/draw. |
| 5 | `$C92E` | Return here; the separate foreground blast path owns parent retirement. |
| 6 | `$CDDA` | Restore/test old fragment; check flags; move; check flags again; spin and draw. |
| 7 | `$C92E` | Return without object work. |

The dispatch table is the original eight longwords at `$C90E..$C92E`.
Masking the state means, for example, `$0D` dispatches like state 5. A nonzero
flags byte with a no-op state still contributes to the active observation;
state zero alone does not make a slot vacant (`$C954..$C974`).

## 1. Service order is part of the interface

`ServiceBombBonusObjects` at `$C930` is called from `$11B2`. It first tests
`BombBonusEnabled != 0` and `GameMode == 7`. Rejected calls do not reset the
old active count or scan cursor. An admitted call clears both, visits slots
0 through 9, increments the count **before** invoking each active handler,
and leaves `CurrentBonusObjectSlot` at 10. Only then does a zero
`BonusPlayerHit` allow the call to `SpawnBombWhenReady`
(`$C930..$C990`).

Consequently `BonusActiveObjectCount` is a count of the slots observed active
at their individual visit times. It is neither a snapshot taken at entry nor
a recount of final flags. The following fixtures make the consequences
concrete; handler survival, retirement and hit outcomes are explicitly supplied.

| Supplied event sequence | Observed active count | Active slots on return |
| --- | ---: | --- |
| Empty scan, then allocate parent 0 | 0 | 0 |
| Parent 0 creates four fragments; all survive | 5 | 0, 2, 3, 4, 5 |
| Both parents explode; both retain active flags | 8 | 0, 1, 2, 3, 4, 6, 7, 8 |
| Parent 0 retires before parent 1 explodes | 6 | 1, 6, 7, 8, 9 |
| Parent 0 creates four fragments; all retire when visited | 5 | 0 |
| Last old fragment retires, then its group is allocated again | 1 | 0 |

The two-parent case produces three pieces for each because state 5 leaves
parent flags active. In the preceding-retirement case, parent 1 sees the
now-zero flag of parent 0 and creates four. The count still includes the
retired parent 0. These are ordered control examples, not proof that a
particular pair of trajectories reaches the fixture simultaneously.

A hit during the scan does not abort later handlers. Later fragments restore
and move, although the global hit latch suppresses another hit reaction.
The latch blocks the **post-scan spawn call**. The foreground success check
separately requires `BonusSpawningComplete != 0` and the observed count zero
at `$C6BC..$C6C6`.

## 2. Scheduler gates, reservations and partial initialization

### Completion, message, deadline, interval, vacancy

The order in `$C99E..$CA2A` is exact:

1. Compare the count byte with 32 using signed `BLT`. If the comparison does
   not branch, set completion and return before examining the message or
   countdown. Normal initialized count values stay in 0..32; the instruction
   is not an unsigned saturation check for arbitrary RAM bytes.
2. If a scene message is visible, return without changing the countdown.
3. Decrement the countdown **as a byte** and attempt only when the result is
   zero. An incoming zero becomes `$FF`; it takes 256 eligible decrements to
   reach zero, rather than causing an immediate attempt.
4. Zero-extend the interval byte, floor it to 16, subtract eight, and copy it
   into the countdown. This produces `max(oldInterval,16)-8` for all 256
   possible interval bytes.
5. Prefer reservation `{0,2,3,4,5}` when all five flags are zero. Otherwise try
   `{1,6,7,8,9}`. If neither is free, return with the shortened interval and
   reloaded countdown already committed.

This differs from the ball scheduler's placement of its completion test;
the two schedulers should retain their own contracts. The bomb entry itself
does not examine `BonusPlayerHit`; its service caller owns that gate.

The first countdown is 25 (`$C680`). The stored difficulty intervals are
`150,120,90,50,50,50,50,25` at `$C5A4`. Repeated **attempts**, including busy
attempts, reach the minimum reload eight after respectively
`18,14,11,6,6,6,6,3` interval reductions. Those values count scheduler
operations, not elapsed frames or successful births.

### The selected parent is initialized after the scan

`D1.W` holds parent 0/1 and `D2.W` the start of its fragment group, 2/6.
The allocator increments the successful count, writes parent flags/state
one, and initializes motion and fuse fields. It does not assign
`CurrentBonusObjectSlot` and does not call a painter. The first service of
the new parent therefore runs with no saved old body image
(`$CA2A..$CAFA`).

| Selected parent fields | Allocation writes |
| --- | --- |
| X integer | Selected column times 8 plus 16, stored as a byte. |
| X fraction, Y fraction | Zero. |
| Y integer and floor | 86. |
| Both X-velocity halves, both Y-velocity halves, gravity | Zero. |
| Shared sprite phase, bounce count, fuse phase, explosion cursor | Zero. |
| Flags, bomb state | One each. |
| Fuse wait | Current global base, before its subsequent reduction. |
| Shared sprite kind, fragment graphic kind | No write here. |

The allocator clears **flags only** in all four reserved fragment slots, then
clears five saved framebuffer longwords: the selected parent's and those
four fragments'. It does not clear their position fractions, bounce counts,
state bytes or other fields, and it does not clear shadow pointers. Stale
fragment states do not dispatch while the flags are zero.

`InitializeBonusState`, called for slots 9 down to 0 at `$C634`, also has a
selective write set. It clears X fraction but leaves Y fraction, bounce
count and the bomb-only state fields. A whole-record reset would erase
retained state that the original instructions preserve
(`$BA02..$BA5A`).

### Column reads and wait-base copies happen before their tests

The spawn cursor is a word at `$C992`; it is read and incremented before
`BombInitialSpawnColumns[cursor]` is read. Only **after that read** does the
signed word comparison with six decide whether to replace the result with
`(randomByte & 15)+3` (`$CA86..$CAAE`).

The first six stored columns are `8,7,6,12,13,14`, giving coarse X values
`80,72,64,112,120,128`. The subsequent masked choices give X values
40 through 160 in steps of eight. Normal cursor values 6..31 still perform
the eager discarded read; some read following instruction bytes. The JSON
records those exact 26 addresses and file bytes. This does not turn those
instructions into an extended spawn table. For arbitrary negative cursor
words, the indexed address and signed comparison have different behavior;
the initialized turn does not reach that domain.

The per-bomb wait is copied **before** the global base changes. From base 48:

| Successful spawns | Wait copied into the new parent | Global-base consequence |
| --- | --- | --- |
| 1..23 | 48, 46, ..., 4 | Subtract two after each copy. |
| 24..26 | 2 | Keep base two. |
| 27 | 2 | Then clear the base because the new count is 27. |
| 28..32 | 0 | Keep base zero. |

The comparison against four and the comparison against 27 are signed byte
comparisons (`$CAFC..$CB14`). State 1 later samples the global base again;
its reloaded middle wait can therefore differ from the wait copied at birth.

## 3. Fuse transitions preserve byte widths and call order

### Wait tests are N/Z tests on the result

Both waiting states execute `SUBQ.B #1` followed by `BMI` and `BEQ`
(`$CB2C..$CB38`, `$CC76..$CC82`). They advance when the **wrapped result**
is zero or has bit 7 set. Across all incoming bytes, the advancing inputs
are `$00,$01,$81..$FF`. Input `$80` becomes `$7F` and continues waiting.
Replacing this with a signed comparison of the original wait would change
the `$80` case.

State 1 changes state to 2 and copies the current global base into its wait;
state 3 changes state to 4 without a reload. Both still call shared movement
and conditionally draw during that same visit. A zero initial wait therefore
still consumes one visit in state 1 before the early-fuse handler starts.

### Phase comparisons are signed, after the increment

States 2 and 4 first restore the old body/fuse and test kicking. A phase
increment occurs only when `MasterVBlankTick & 3` is zero. The increment is
eight-bit and wraps before comparison:

| State | Actual threshold | Consequence |
| --- | --- | --- |
| 2 | Signed new phase at least 26 | Nonzero saved wait enters state 3 and still moves/draws; zero wait explodes. |
| 4 | Signed new phase greater than 35 | Explode. |

The ordinary phase sequence therefore explodes at 26 when the saved middle
wait is zero, or at 36 after the middle/late path. Arbitrary new phases
`$80..$FF` are negative for these comparisons; the renderer's separate
phase mask/clamp does not change the state-machine comparison.

Both explosion branches return without that visit's `AdvanceBallFixedPoint`
call or bomb-body redraw (`$CC44..$CC4A`, `$CCCE..$CCD4`). Their preceding
restore/kick call has already run. A kick admitted on the exploding visit
can therefore supply the parent velocity used for fragment creation without
an intervening parent movement step. Whether the collision masks produce
that overlap is outside this audit.

## 4. Fragment creation has a partial write set and a parent side effect

`ExplodeBombIntoFragments` at `$CFCC` accepts only current slots 0 and 1;
other byte values return before writing object fields. It selects slots
2..5 or 6..9, then examines the **other parent's flags**, without examining
that parent's state. Nonzero means three pieces, zero means four
(`$CFCC..$D006`). An active central blast therefore affects this count.

The initializer performs no independent vacancy check for the target group.
Its normal caller lifecycle relies on the earlier whole-group reservation
and framebuffer-pointer clearing. Calling it in isolation does not provide
those preconditions.

| Created fragment fields | Value or operation |
| --- | --- |
| Flags and state | One and six. |
| Gravity and floor | 24 and 116. |
| Spin phase and graphic kind | Seven and piece ordinal 0..2/3. |
| X integer | Original parent X for ordinal 0; aligned parent X plus `0,4,4` for later ordinals. |
| Y integer | Parent Y plus `−2,+2,−2,+2`, modulo 256. |
| X velocity | Copy both parent halves, then add two selected adjustment bytes separately. |
| Y velocity | Copy a word selected by a separate random call into the split halves. |
| X/Y fractions, bounce count, shared sprite kind | **Retained from the target slot.** |
| Fuse phase/wait, explosion cursor | Retained; fragment state 6 does not use them for its drawing. |
| Saved framebuffer/shadow pointers | No write in this initializer. |

The manifest derives the twelve changed byte-array fields from fourteen
actual indexed store/add destinations, using their original extension words.
The retained-field fixture varies all incoming byte values and both group
and piece-count choices. This distinguishes a partial initializer from a
newly allocated packed object record (`$D00C..$D0A8`).

### The first X read precedes the alignment

At `$D020`, the current parent X is loaded into a register. Only then does
`ANDI.B #$F8` change the parent X in memory. The first piece uses the already
loaded value; later iterations reread the aligned parent value. For example,
parent X=83 produces fragment X integers `83,80,84,84`, and leaves parent
X=80. This is a side effect on the parent as well as a fragment layout rule.
The offsets are byte additions, so their arithmetic remains modulo 256.

### Two random calls and two ordinary byte additions

Each piece consumes two separate `RetailRandomByte` calls, X before Y.
Both use `(byte & $1E)/2`, hence bits 1..4, to select one of sixteen words.
The X-adjustment raw signed values are:

```text
-191, -176, -160, -128, -96, -64, -32, -16,
   0,   16,   32,   48,  80, 128, 160, 191
```

The Y table stores sixteen entries from `$FD00` through `$FE80`, with
duplicates: −3.0 through −1.5 in signed 8.8 representation. These are table
choices, not a claim of uniform distribution. The shared generator preserves
the other general registers, so the loop retains its parent, target, table
and ordinal registers across the calls. Its shared state and memory reads
are covered by [random-service.md](random-service.md); separate calls do not
establish statistical independence.

The X initializer executes low-byte `ADD`, shifts the table word, then
executes high-byte `ADD` (`$D082..$D088`). It does not use `ADDX` for the high
half. For any parent word and table word:

```text
actual = (ordinary_word_sum - $0100 * carry_from_low_byte_sum) & $FFFF
```

Across all 65,536 parent words and sixteen adjustments, 471,040 of the
1,048,576 pairs differ from ordinary word addition. A synthetic parent
`$0120` and adjustment `$FFF0` yield `$0010`, whereas a single word addition
would yield `$0110`.

There is also a useful narrower result: the audited spawn/kick/floor path
keeps bomb X velocity in `{0,+$0100,-$0100}`. The parent fraction is zero,
so **all 48** parent/table pairs in that domain agree with ordinary word
addition. Preserve the byte instructions without inferring a visible carry
fault in that ordinary domain.

Finally `$D0B0` sets parent state 5, leaving its flags, velocity fields and
explosion cursor unchanged. The spawn cleared that cursor earlier. The
foreground blast owns the parent's later removal; fragments have their own
lifetimes.

## 5. Fragment restoration, first hit and retirement

`StepBombFragment` restores/tests its old image before checking flags again.
`RestoreBombFragmentAndCheckPlayer` reads the saved framebuffer; zero returns
without contact work. A nonzero pointer is cleared **before** the nine-row
OR/background/contact helper runs (`$CE54..$CEAA`). The helper uses the old
position and current retained phase/kind. Its first-mask result is `D3`;
`D4` is not the body-hit test in this path.

The first nonzero `D3` while `BonusPlayerHit` is zero requests sound `$11`,
queues the same ID with delay three, sets impact cooldown 50, and latches
the hit. The original X-velocity integer's sign bit, XOR the selected
fighter's facing low bit, selects reaction `$11` or `$12`. Both split
velocities are then negated. Flags and state are not replaced
(`$CEB0..$CF1A`).

The caller subsequently integrates movement, including adding gravity to
the reversed Y velocity. A retirement result skips spin and redraw;
otherwise phase changes modulo eight and the new silhouette is drawn.
Later overlaps still restore, but the global hit latch suppresses further
reaction and reversal.

The spin table rows, indexed by `slot & 3`, are:

| Row | Tick 0 | Tick 1 | Tick 2 | Tick 3 |
| --- | ---: | ---: | ---: | ---: |
| 0 | 0 | +1 | 0 | +1 |
| 1 | 0 | −1 | 0 | −1 |
| 2 | 0 | 0 | 0 | +1 |
| 3 | 0 | −1 | 0 | 0 |

Both reserved groups map ordinals 0..3 to rows `2,3,0,1`. Because newly
created fragments have later slot numbers, their initial phase seven can
change before their **first** draw in the creation scan. Their old framebuffer
pointers were cleared at parent allocation, so the ordinary first fragment
visit has no old drawing to test.

Shared movement first integrates Y and tests the floor. Only the
**no-floor-crossing branch** tests Y integer at least 104 for retirement.
If Y survives, X is integrated; integer X outside 3..182 retires. Retirement
clears flags, X integer and bomb state, leaving other fields intact
(`$BCDC..$BEB2`). A stored fragment floor of 116 therefore does not by itself
prove that a particular fragment bounces at 116.

The bounded vertical fixture starts with a resting parent Y integer 86,
fragment Y integer 84/88, each of 256 retained fractions and each of sixteen
stored VY choices. It supplies X survival, gravity 24, floor 116 and no
contacts. All **8,192** trajectories retire through the Y test in **40..70
eligible movement calls**, with no floor reflection. This is a conditional
arithmetic result. Kicked-parent origins, body contacts, X retirement and
interrupt scheduling are not modeled by that fixture.

## 6. Kick admission and drawing-helper contracts

`RestoreBombAndCheckKick` requires active flags and a saved framebuffer
before calling the ten-row body OR/contact helper. It tests the **second**
mask in `D4`, then checks object flag bit 1. There is no global
`BonusPlayerHit` test inside this helper (`$D15A..$D1C2`). The normal service
still advances existing states after a hit; that observation does not
establish another geometrically reachable kick.

An admitted kick replaces flags with `$13`, sets gravity `$30`, assigns
VY=`$FD00` and VX=`$0100`, and negates VX for any nonzero facing byte. The
earlier VX-integer store four at `$D1CE` is overwritten by the later store
one. It preserves the fuse phase, wait and state. Score staging uses packed
BCD `$01` hundreds, temporarily selects `SequenceFighterSlot`, calls the
normal score helper, copies its current selection back, and restores the
saved selection (`$D1C6..$D238`).

On the audited normal path, the first floor crossing changes `$13` to `$03`
by halving **Y** velocity once. The flags contain no `$04` horizontal-halving
bit. Thus this spawn/kick/floor path does not subsequently damp the kick's
horizontal velocity; it remains ±1.0 coarse unit per movement call until
another relevant lifecycle change.

The drawing interfaces remain those established in
[sprite-contracts.md](sprite-contracts.md). They use CPU bitmap operations
and the VBlank framebuffer snapshot, rather than hardware-sprite channels.

| Caller | Source and coordinates | Request and caller-specific behavior |
| --- | --- | --- |
| `$CF1C` fragment draw | `$1DC94 + $640*(kind&3) + 2*(phase&7)`; pixel X from split position; Y integer+96 | Save framebuffer before raw nine-row silhouette clear. |
| `$CE46` fragment restore/contact | Same source formula and old position | Clear saved pointer before nine-row OR/contact; test `D3`. |
| `$D0B8` body/fuse draw | Body `$22E7C`; Y integer+96. Fuse pointer at `min(phase&63,35)`; body Y−8. | Ten-row body clear, thirteen-row colored fuse; save framebuffer afterward; then service the separate floor mark. |
| `$D15A` body/fuse restore | Same old geometry and fuse index rule | Ten-row OR/contact; test `D4`; restore thirteen-row colored fuse; clear saved pointer afterward. |

Pixel X is `2*Xinteger + (Xfraction>>7)`. Fragment routines do not clear all
old high bits in D1 before their rotations, but the raw helper's nine-bit
normalization discards those bits. The outgoing extend bit from the fraction
rotation is the original fraction bit 7; the incoming extend value cannot
change the normalized X. This is an argument about the supplied X parameter,
not the final visible left edge after the shared destination correction.

The body callers explicitly preserve D1/D2/D6/D7/A1 around raw silhouette
and contact helpers. The raw helpers may overwrite working registers; the
public colored painter has a broader preservation contract. These routines
are shared scratch-register interfaces, not reentrant object methods.

All 39 stored fuse pointers are extracted, but draw and restore use only
indices 0..35. The mask/clamp is separate from the signed phase thresholds.
A direct inactive call to `$D0B8` skips body/fuse work, stores a zero
framebuffer and still reaches the shadow helper. Its ordinary state callers
only call it after movement leaves flags active. No conclusion about a visible
artifact follows from the direct-entry edge case.

## 7. Reproduction, complete ranges and finite domains

```sh
python3 tools/analyze-bomb-runtime-contracts.py \
  --image build/reconstructed.bin --source source/ikplus.asm --check
```

The input must be exactly 362,496 bytes, loaded at `$600`, with SHA-256:

```text
009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d
```

The analyzer checks **93 literal opcode anchors**, **676 instruction rows**
including caller anchors, and gap-free coverage of **669 rows / 2,600
instruction bytes** in the following complete ranges. It extracts eleven
original table/data ranges totaling 298 bytes and rejects any instruction
row placed within those tables.

| Complete instruction range | Bytes | Role |
| --- | ---: | --- |
| `$C92E..$C992` | 100 | No-op and ten-slot service. |
| `$C99E..$CB60` | 450 | Scheduler and initial wait. |
| `$CBFC..$CCF2` | 246 | Early, middle and late fuse handlers. |
| `$CDDA..$CE36` | 92 | Fragment step. |
| `$CE46..$CF84` | 318 | Fragment restoration/contact and drawing. |
| `$CFCC..$D284` | 696 | Creation, body/fuse drawing and kick restoration. |
| `$BA02..$BA5A` | 88 | Reused selective initializer. |
| `$BCDC..$BF3E` | 610 | Reused complete movement and velocity helpers. |

The primary six ranges total the same **1,902 bytes** recovered earlier.
The 698 support bytes are already known shared code. Sprite primitives and
random-service behavior are reused from their existing audits; no additional
whole-subsystem emulator is introduced.

The manifest records 24 named finite check domains. The major domains are:

| Check | Domain |
| --- | --- |
| Active/state dispatch | All 65,536 flags/state byte pairs. |
| Scheduler priority | All 131,072 count/message/countdown combinations; interval and vacancy supplied separately. |
| Reservations and intervals | 1,024 occupancy masks; every interval and initial countdown byte. |
| Fuse control | 512 wait decrements, 256 reload bytes, 4,096 phase/tick/wait cases. |
| Fuse progression fixtures | 1,208 value-domain traces using even waits 0..48, reload values no larger than the local post-spawn base, all four initial tick residues, supplied survival and no contacts. |
| Fragment X-velocity addition | 1,048,576 arbitrary word/table pairs plus 48 normal-parent pairs. |
| Fragment initialization | All byte X/Y origins; 1,024 retained-field/group/cardinality patterns; 256 random selector bytes. |
| Spin and vertical lifecycle | 8,192 spin cases and 8,192 explicitly bounded no-contact vertical trajectories. |
| Contact arithmetic | 65,536 VX-integer/facing pairs; all 65,536 split negations; eight first-hit gate cases; 262,144 kick gate/facing cases. |
| Drawing parameters | 262,144 stale-register/fraction-bit/extend/X cases; all 256 fuse phase bytes. |
| Scan ordering | Seven explicit handler-outcome fixtures. |

The fuse progression fixtures increment their supplied tick once per
eligible visit and assume all nonexploding motion survives. Their wait/reload
pairs obey the local reduction range, but a full scheduler is **not** claimed
to realize every pair. Likewise, enumerating random selectors independently
does not establish the reachability or distribution of their combinations.

Default execution rewrites only `docs/bomb-runtime-contracts.json`.
`--check` compares the existing deterministic JSON and makes no writes.
Listing evidence excludes symbol spellings, so the check remains stable when
the new annotation labels are integrated and the single source is regenerated.
Package regeneration and binary assembly remain separate verification steps.
