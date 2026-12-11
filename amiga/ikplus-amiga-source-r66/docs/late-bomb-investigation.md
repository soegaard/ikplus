# R24: the complete bomb turn and the published collision mask

R24 establishes the late bomb-turn behavior that the R23 movement trials did
not reach. A bounded search in the locally compiled vAmiga core found ordinary
left/right/neutral inputs that survive all 32 bombs. The unchanged observation
runner then replayed those inputs continuously from the original checkpoint.
The successful turn reaches its foreground completion gate after 4,222 elapsed
frames and awards exactly 5,000 points to player slot 1.

The source remains a readable, byte-exact reconstruction of the unpacked retail
image. R24 adds evidence and explanatory comments; it does not add guessed data
names or alter the executable. The gameplay checkpoint retains the previously
documented uploaded variant's three NOPs at `$180A..$180F`; the reconstructed
source retains the retail JSR there.

## What is now established

| Question | R24 result | Detailed evidence |
| --- | --- | --- |
| Does ordinary play reach the count-27 change? | Yes. Birth 27 copies wait 2, then the shared wait changes from 2 to 0. | [Late bomb-runtime audit](late-bomb-runtime.md) |
| Does the next bomb receive zero initial wait? | Yes. A 64-frame authenticated continuation stops just after birth 28 copies 0. | [Late bomb-runtime audit](late-bomb-runtime.md) |
| Which wait controls the middle fuse? | The existing parent reloads the current shared base when its initial wait expires. Its middle wait becomes 0. | [Late bomb-runtime audit](late-bomb-runtime.md) |
| Is the early explosion branch executed? | Yes. Before/after snapshots isolate the first call; the successful turn executes it six times. | [Late bomb-runtime audit](late-bomb-runtime.md) |
| Can the player complete the turn without being hit? | Yes. There are 32 births, the completion latch is set, and all ten object slots are drained. | [Late bomb-runtime audit](late-bomb-runtime.md) |
| Is the success award actually applied? | Yes. Player 1 changes from 0 to 5,000 points; the other total and round scores stay unchanged. | [Late bomb-runtime audit](late-bomb-runtime.md) |
| Does collision use the current pose byte directly? | At the retained first-hit checkpoint, current pose `$3B` has a work mask while the published mask still matches pose `$0C`. | [Published-mask audit](published-bomb-mask.md) |
| Why is horizontal velocity halving still unvisited? | The reviewed normal flag writers preserve a clear `$04` bit, which the only caller requires. | [Bounded writer analysis](late-bomb-runtime.md#why-horizontal-damping-remains-unvisited) |

The successful turn uses horizontal movement only. It executes no bomb-kick
commit. Its 26 ordinary fuse explosions and six early explosions create 106
fragments: 22 parents create three fragments and ten create four. These counts
describe this recorded turn, not every possible successful strategy.

The longer exit capture continues through the other human player's turn. That
player fails after four births, then ordinary game mode is restored. The
5,000-point award remains present. The package proves one successful turn and
the subsequent round exit; it does not claim two successful player turns.

## Search and evidence are recorded separately

The [planner](../runtime/late-bomb/planner/README.md) restores complete snapshots
and tries controller actions. It never patches game RAM, CPU registers or code.
The successful run begins with the known 2,500-frame shuttle prefix, then uses
32-frame action blocks and a beam of four alternatives. It makes 21,938 calls to
`computeFrame`, including the final call interrupted at the success breakpoint.
That number is exploration effort, not completed frames or retained coverage.

The frozen input sequence is independently replayed with the exact R21 native
runner used for R22 and R23. Its success snapshot matches **all 2,097,152 chip
RAM bytes** in the exploratory result, with no normalization. The comparison
is reproducible with `tools/compare-planner-chipram.py`; its report is
[planner-chipram.json](planner-chipram.json). CPU, chipset, debugger and thumbnail
state outside chip RAM are outside this particular equality claim.

The retained runtime evidence consists of nine complete captures. Seven begin
at the original bomb-entry checkpoint. Two continue from a declared parent's
final snapshot, allowing a one-instruction clear and the following allocation
to be observed separately. The [replay script](../runtime/late-bomb/README.md)
restores newly produced parent snapshots during a fresh campaign and includes
all prerequisites when a dependent scenario is selected.

One first attempt at `success-ready` had an incomplete normal trace despite
producing later state files. It remains intact under `runtime/late-bomb/rejected`
and contributes no coverage or workload. A fresh run with the unchanged command
produced the complete canonical trace. No missing records were synthesized;
the cause of the incomplete publication is not established.

## Coverage and remaining limits

| Measurement | Through R23 | Through R24 |
| --- | ---: | ---: |
| Canonical gameplay segments | 43 | 52 |
| Executed listing starts | 9,529 | 9,546 |
| Listing-start coverage | 95.10% | 95.27% |
| Unvisited listing starts | 491 | 474 |
| Observed direct-call target entries | 222 / 229 | 222 / 229 |

The new captures execute 29,298 frames and 386,567,062 instruction dispatches.
The combined recorded workload is 122,693 frames and 1,614,694,260 dispatches.
Repeated checkpoint prefixes are counted as separate workloads. Search branches,
the incomplete attempt and the earlier isolated observer fixture are excluded.

The 17 new listing starts are:

```
$C6C2 $C6C6 $C6C8 $C6CC $C6D0 $C6D4 $C6D8 $C6DC
$C6E2 $C6E8 $C6EE $C6F4 $C9A8 $C9AE $CB14 $CC44 $CC4A
```

These cover completion admission, award setup/hold, the completion latch,
the shared-wait clear and the early-explosion call/return. A stopped instruction
is counted only if a replay actually dispatches it. The combined audit finds
no unexpected instruction start or additional changed first opcode. The one
known uploaded NOP remains distinguished from the retail reference opcode.

The [coverage report](late-bomb-coverage.json) contains the complete union and
unvisited inventory. Coverage is an execution measure, not a percentage of
recovered meaning and not proof that every branch has been exercised.

All **seven unresolved data-field meanings remain unresolved**. The nine
complete [physical-watch captures](late-bomb-physical.json) contain no transfers
to their eight watched bytes. That result is limited to those addresses and
these scenarios. R24 resolves the late gameplay behavior and the published-mask
distinction without giving unused or unobserved storage a speculative name.

The [verification record](../runtime/late-bomb/source-verification.txt) records
full regeneration, byte-exact assembly, the retained earlier gates and the new
runtime, mask, planner-state and coverage checks.
