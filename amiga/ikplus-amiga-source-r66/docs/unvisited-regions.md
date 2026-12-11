# R26 — the 63 unvisited instruction regions

This stage classifies the **450 decoded instructions** with zero dispatches in the retained 58 R21–R25 gameplay captures. It adds **no emulator run and no coverage**: the measured union remains **9,570 / 10,020 instruction starts (95.51%)** and **222 / 229 direct-call entries**.

The units below are contiguous coverage gaps, **not routine boundaries**. Several mix unrelated paths. Direct transfers are decoded from opcode bytes; source operands and all 68 stored dispatch pointers are checked independently of their address comments. Reviewed semantic judgments remain explicitly distinct from those mechanical facts.

## Classification

| Category | Instructions | Parts | Meaning |
| --- | ---: | ---: | --- |
| `normal_candidate` | 113 | 34 | Ordinary-input candidate; not established by this coverage union |
| `timing_candidate` | 3 | 2 | Timing/hardware candidate; exact preconditions still matter |
| `data_contract_gated` | 69 | 23 | Excluded by a reviewed producer, data or control-state contract |
| `residual_no_entry` | 189 | 12 | Residual island or internal helper with no established external entry into the island |
| `retail_variant` | 72 | 6 | Depends on the retail disk-check path omitted in the uploaded variant |
| `unresolved` | 4 | 2 | Producer or entry contract is not yet closed |

The 63 original runs are partitioned into 79 reviewed parts. Mixed runs are counted once in the inventory, while each instruction belongs to exactly one part. No region is called globally dead merely because it was not observed.

## Ten ranked follow-up groups

These are proposals, not results. Ordinary-input runs must use the unchanged observation runner and authentic checkpoints. Do not force PCs or rewrite game RAM to make a counter rise. Controls, planner branches and separate variants stay outside the canonical gameplay union.

### 1. Replay the four established scenery requests with counters

**Question:** Which request-store and event-selection instructions execute for PAC, FISH, BIRD and PERI, and when is each request consumed?

**Why:** R19 already records these behaviors. Reusing those authentic inputs should close a measurement gap cheaply and connect the visible event to its exact producer and consumer.

**Method (ordinary_input):** Replay the retained R19 command schedules from provenance-checked, unmodified checkpoints in the instruction-counting runner. Record each signature match, request word, selected event and event completion. Keep the four scripts separate even if they share a checkpoint; do not transfer old R19 observations into new counters.

**Success criterion:** For each command, retain its accepted signature, dispatch counts at the request store, the actual request-consumption path and a visible event frame. PAC/PERI must additionally distinguish the requested visitor/periscope selection from ambient selection.

**Stop rule:** One accepted request and completed event per command, with at most one bounded timing correction if an established script misses acceptance. An invalid starting state is a failed setup, not a reason to patch the request word.

Regions: `$0067B8`, `$0067D0`, `$0067E8`, `$006800`, `$019C2A`, `$019C46`.

### 2. Follow German text through scenes, ranked names and headings

**Question:** Does the ordinary GERM command reach the German scene widths, stream pointers, name substitutions, ignored-byte path and high-score headings?

**Why:** The earlier German Help capture exercised auxiliary text, not these consumers. This is a compact test of language selection across several real presentations.

**Method (ordinary_input):** Accept GERM through keyboard events, then record an ordinary result message with a ranked fighter name and a normal high-score browser entry. Select actual German streams containing a catalogued ignored byte such as $5F or $21. Trace token consumption and capture the rendered messages; do not insert the absent $9E command.

**Success criterion:** Language-selected width/pointer, ranked-name source and heading source agree with the rendered output. Distinguish dispatches at $8BFC/$8C00 from the separate normal-height handler beginning at $8C04.

**Stop rule:** Stop after one attributed witness for each consumer or two eligible result/browser cycles. Report any uncovered consumer rather than extending an undirected run.

Regions: `$007E86`, `$008A92`, `$008B20`, `$008BFC`, `$00AB6E`.

### 3. Check shadow-slant text and Help during round results

**Question:** How do ordinary auxiliary messages compose with shadows, recovery redraws and the remaining-time award?

**Why:** Three concrete consumer gates are missing from the corpus despite established ordinary keyboard producers. Their ordering explains what the player actually sees.

**Method (ordinary_input):** Case A: with no active auxiliary hold in mode 1 or 3, use the decoded SLAN signature sequence (S-up, L-up, A-up, N-down), verifying acceptance as ordinary ID19, and observe the color-15 pre-shadow call. Case B: finish a round normally with time remaining, accept the physical Help key near the start of mode 3 recovery, and trace both $6560 and $6044. Record any earlier key-down preparation explicitly.

**Success criterion:** ID19 is drawn through $1F08 before the shadow filter. Separately, an accepted ordinary Help message has nonzero hold at the recovery call and, if the result is eligible, at the nonzero-time preparation call; captured frames show the corresponding composition.

**Stop rule:** One attributable frame per call, or two bounded timing attempts for mode-3 acceptance. A zero-time result cannot test $6044. Never substitute retail special ID24.

Regions: `$001F08`, `$006044`, `$006560`.

### 4. Separate tie classification from inactive-player removal

**Question:** Which exact ranked keys select a top/all tie, and which ordered request-history tests remove one or both humans?

**Why:** A tie in displayed totals is not the round comparator's equality test, and a player disappearing does not identify the inactivity branch. These cases connect the result tables to understandable rules.

**Method (ordinary_input):** Use separate F2 trials for first-human neutral/second-human Up, the reverse, and both neutral. Record round-2-or-later eligibility, result messages, request histories and low-score prefixes before removal. Use separate controlled movement/award trials for an equal top pair or all-equal three-component round keys. Do not treat a lower-pair tie as an upper-pair witness.

**Success criterion:** Retain before/after flags, count, exact round keys, remembered requests and the taken removal/classification instructions. Distinguish message $24, $25 and combined-idle $23, and attribute any title transition to its actual branch.

**Stop rule:** At most three eligible rounds per targeted case. Stop a trial when its keys, scores or participant retention invalidate the intended gate. No score edits, AI freezing or request-history writes.

Regions: `$005DC8`, `$005F54`, `$005F9A`.

### 5. Complete the alternate high-score presentation paths

**Question:** What happens for the second human, a rejected score, a low qualifying score and the alternate fighter/text draw order?

**Why:** Several gaps are ordinary suffixes or table-position cases, not hidden modes. A small presentation matrix validates the score source, viewport clamp and layering together.

**Method (ordinary_input):** Retain separate natural game-over routes for the second human and an actively played low-score nonqualification. Record the current table before attempting a score placing the marker in rows 45..49 (5,200..5,600 against cold defaults). Continue each timed display into the browser. Try at most four naturally different browser entry timings to observe both random draw-order bits, without reseeding or writing the selection.

**Success criterion:** Candidate bytes come from the intended human; rejection completes its practice message; bottom selection uses first-visible row45 rather than workspace row50; and the actual draw-order calls match a published frame.

**Stop rule:** Stop each case after the first complete browser frame or a bounded post-elimination timeout. Do not edit the table, candidate marker or random bit. Record score-routing failure separately from a viewport test.

Regions: `$00A15A`, `$00A1C8`, `$00A220`, `$00A4B2`.

### 6. Observe speaker placement when no six-cell gap is free

**Question:** How does a scene message choose its speaker position when the three fighter footprints leave only narrow gaps?

**Why:** The 23-instruction adjustment is a coherent visible behavior. A static geometry witness gives the experiment a target without pretending that the whole game state has already been reached.

**Method (ordinary_input):** Use a fixed ordinary two-human checkpoint and a small predeclared movement/phase sweep to arrange the fighter footprints so that every free interval is shorter than six cells before an authentic message trigger. Log current X positions, visible poses/facings, occupied cell intervals and chosen free interval. The static witness X=[24,84,132], poses=[32,32,32], facings=[0,0,0] is a planner hint only; do not write it into RAM.

**Success criterion:** A recorded real frame has longest free interval below six cells, the relevant neighbor corrections execute, and the final speaker column agrees with the rendered message.

**Stop rule:** Stop on one full placement witness or after the predeclared small sweep. Also stop an observation at 512 iterations of either correction loop: termination is not proved for arbitrary geometry. If the geometry cannot be realized, report the producer constraint instead of expanding into random gameplay.

Regions: `$0080D6`.

### 7. Attribute the two special contact shapes and point saturation

**Question:** When do ordinary attack/target phases select special geometry, and what does a two-point award do to a five-point fighter?

**Why:** These cases test the distinction among move, pose, attack-type and contact-shape IDs. They are more informative than merely increasing fighter-play duration.

**Method (ordinary_input):** From an unmodified two-human checkpoint, sweep bounded attack timing/separation for attack pose $12 (move $06) against target pose $20 (move $05), then for target move $0A retracting through pose $1A with differing geometry values. In a separate earned-score case, reach five round points normally and land a verified class-two award. Use a planner only to select physical input schedules; replay independently.

**Success criterion:** Attribute shape $17->$23 at $790A, geometry-seven versus other outcomes at $793A/$793E, and points 5+2 stored as7 at $7CFC. Keep shape selection, later hit success, six-cell HUD rendering and round completion as separate observations.

**Stop rule:** Stop after the desired before/after witness or the declared finite phase/facing sweep. Do not patch poses, points, collision masks or AI state.

Regions: `$00790A`, `$00793A`, `$007CFC`.

### 8. Finish natural title, demonstration and difficulty cycles

**Question:** Does a dispatcher-entered title return normally, and when do demo difficulty wrap and human bonus difficulty saturation occur?

**Why:** These are explicit continuation/progression gates. Existing early checkpoints or short captures can stop before them without making them unreachable.

**Method (ordinary_input):** First reach title through a normal session end and confirm the $BE0 call, rather than startup's different title caller. Let it finish without restart. Separately follow genuine no-human round advances until difficulty3 increments and wraps to2. Replay the retained sustained F2/both-Up route, preferably from an authenticated late checkpoint, to a bonus transition from difficulty5.

**Success criterion:** Record $BE6 followed by mode1; a no-human store of2 at $6302; and a bonus increment to6 followed by cap5 at $638C, with the actual mode/participant history for each.

**Stop rule:** One complete title cycle and a predeclared finite number of eligible round/bonus cycles. Stop on an actual route change or lost eligibility. The unmatched-mode NOP at $BEA is not a required target.

Regions: `$000BE6`, `$006302`, `$00638C`.

### 9. Close the uncertain AI and bottom-clipping producer domains

**Question:** Can the real producers generate the states required by these unvisited branches, or are the guards outside the normal domain?

**Why:** A promising-looking conditional is not enough. In particular, stale AI threat alone does not supply a hold counter of at least four, and normal floor height alone does not prove a lifetime bound after byte normalization and slot reuse.

**Method (static_followup):** Audit all producer/consumer paths for AI threat and hold across controller handoffs and noncanonical moves, and for normalized restoration/collision Y and heights across object lifetimes. Enumerate finite tables and instruction arithmetic with signedness, truncation and reuse explicit. Use retained snapshots only as witnesses, not universal bounds. Reuse the existing bounded bonus-flag and A5 caller contracts; reopen them only on finding a new writer or caller. The residual coarse-X prologue is a separate entry-reference question. Select an ordinary-input experiment only after this audit exhibits an admissible producer path.

**Success criterion:** For each case, produce either a bounded invariant with complete stated assumptions or a concrete reachable-producer hypothesis with exact input/state observations. Synthetic arithmetic examples must stay labelled as such.

**Stop rule:** Stop each subcase at a closed contract or a named unresolved producer. Do not launch undirected emulator runs or introduce a RAM/PC patch to settle a static question.

Regions: `$007088`, `$01BCE8`, `$01BDFA`.

### 10. Establish a genuine retail disk-check setup before testing it

**Question:** With the actual retail boot environment, what succeeds or fails at the disk check, and which later failure presentation follows?

**Why:** The current uploaded variant executes three NOPs instead of the retail call at $180A. Its address coverage cannot stand in for this check. The live path, masked completion handler and residual pulse island must remain separate.

**Method (separate_variant):** First require a provenance-checked retail disk and boot route with the expected drive selection, motor, cylinder, side and rotational state. If available, run it as a separately labelled variant without changing the call site or CPU PC. Record disk status, drive state and any ID24 failure presentation, including the exact code-write boundaries. Preserve a fresh restorable snapshot before any special failure path.

**Success criterion:** An authentic retail call/return or attributed failure is recorded with its inherited machine state. Do not require the $24850 completion handler: IPL7 masks it on the reviewed cold path and the vector is replaced before lowering IPL. Do not attribute the separate $24890 residual island to a successful check.

**Stop rule:** Stop at the provenance/setup gate if the required retail inputs are unavailable; do not acquire them or expand scope silently. Otherwise stop after one controlled check result and its bounded presentation. Keep all variant/control counts separate from the 58-run uploaded-game baseline.

Regions: `$001188`, `$001F3A`, `$005EC0`, `$02475C`.

## Complete inventory

All ends are exclusive. Full instructions, exact incoming references, source counts and assessment evidence are in [unvisited-regions.json](unvisited-regions.json).

| # | Range | Instructions | Classification | Subject |
| ---: | --- | ---: | --- | --- |
| 1 | `$000BE6`–`$000BEC` | 2 | `data_contract_gated` + `normal_candidate` | Title return continuation and unmatched-mode retry are different paths |
| 2 | `$001188`–`$001194` | 2 | `retail_variant` | Failed retail disk status selects auxiliary message 24 |
| 3 | `$0012A8`–`$0012AE` | 1 | `timing_candidate` | Later Copper phase reprograms an effect unless the audio countdown equals one |
| 4 | `$001344`–`$001358` | 5 | `data_contract_gated` | Music service skipping requires an unestablished nonzero timing byte |
| 5 | `$00163C`–`$001648` | 3 | `data_contract_gated` | Sample programmer rejects IDs already excluded by the request API |
| 6 | `$0019AC`–`$0019C4` | 4 | `data_contract_gated` + `timing_candidate` | Level-three fallback and separately vectored interrupt acknowledgement |
| 7 | `$001F08`–`$001F0E` | 1 | `normal_candidate` | Color-fifteen auxiliary message deliberately precedes shadow filtering |
| 8 | `$001F3A`–`$001F4E` | 6 | `retail_variant` | Special retail message has a timer gate followed by image/code writes |
| 9 | `$001F6A`–`$001F76` | 3 | `data_contract_gated` | Null auxiliary pointer clears the pending message |
| 10 | `$00286A`–`$002890` | 10 | `residual_no_entry` | Residual title-history strip uses the narrow copy path |
| 11 | `$002E9C`–`$002EDC` | 17 | `residual_no_entry` | Residual sample-mixed value generator is separate from live randomness |
| 12 | `$00522C`–`$005230` | 1 | `data_contract_gated` | Alternate title tile map requires a nonzero layout selector |
| 13 | `$0053F8`–`$00540C` | 5 | `data_contract_gated` | Alternate title strip schedule shares the unestablished layout selector |
| 14 | `$005DC8`–`$005DEA` | 7 | `normal_candidate` | First-place ties split into all-tied and top-two-tied result classes |
| 15 | `$005EC0`–`$005EC6` | 1 | `retail_variant` | Retail failure rewrites the result routine's pending return address |
| 16 | `$005F54`–`$005F8A` | 12 | `normal_candidate` | First inactive human is dropped only after tied-result eligibility |
| 17 | `$005F9A`–`$006012` | 25 | `normal_candidate` | Second inactive-human removal and combined both-idle title return |
| 18 | `$006044`–`$006048` | 1 | `normal_candidate` | Remaining-time award preparation can retain auxiliary text |
| 19 | `$006302`–`$006308` | 1 | `normal_candidate` | No-human round advance wraps demonstration difficulty back to two |
| 20 | `$00638C`–`$006394` | 2 | `normal_candidate` | Bonus-transition difficulty saturates at five |
| 21 | `$006530`–`$006548` | 5 | `residual_no_entry` | Message-free fight-frame wrapper has no established external entry |
| 22 | `$006560`–`$006564` | 1 | `normal_candidate` | Recovery frame helper can draw an active auxiliary message |
| 23 | `$0066E4`–`$0066F2` | 3 | `residual_no_entry` | Skipped keyboard tick gate |
| 24 | `$0067B8`–`$0067C4` | 2 | `normal_candidate` | PAC scenery request store and command consumption |
| 25 | `$0067D0`–`$0067DC` | 2 | `normal_candidate` | FISH scenery request store and command consumption |
| 26 | `$0067E8`–`$0067F4` | 2 | `normal_candidate` | BIRD scenery request store and command consumption |
| 27 | `$006800`–`$00680C` | 2 | `normal_candidate` | PERI scenery request store and command consumption |
| 28 | `$007088`–`$00708E` | 1 | `data_contract_gated` | AI discards an aged threat through the idle-counter route |
| 29 | `$00790A`–`$00790E` | 1 | `normal_candidate` | Special contact shape for attack type two against pose $20 |
| 30 | `$00793A`–`$007942` | 2 | `normal_candidate` | Geometry-seven alternative for target contact shape $13 |
| 31 | `$007CFC`–`$007D02` | 1 | `normal_candidate` | Seven-point saturation after a two-point award |
| 32 | `$007E86`–`$007E8C` | 1 | `normal_candidate` | German scene-message width selection |
| 33 | `$007F56`–`$007F62` | 2 | `data_contract_gated` | Fixed speaker position conditional on pause mode |
| 34 | `$0080D6`–`$008132` | 23 | `normal_candidate` | Speaker correction when every free interval is narrower than six cells |
| 35 | `$008A42`–`$008A54` | 3 | `data_contract_gated` | Scene interpreter rejection of an out-of-range cached message ID |
| 36 | `$008A92`–`$008A98` | 1 | `normal_candidate` | German scene stream-pointer selection |
| 37 | `$008B20`–`$008B26` | 1 | `normal_candidate` | German ranked-fighter name substitution |
| 38 | `$008BFC`–`$008C1A` | 7 | `data_contract_gated` + `normal_candidate` | Mixed ignored-token test and unused normal-height command |
| 39 | `$00973E`–`$0097B0` | 27 | `residual_no_entry` | Residual collision-mask display wrappers and four-plane copier |
| 40 | `$009A8E`–`$009A92` | 1 | `data_contract_gated` | Forward pose clamp excluded by the unchanged byte-indexed data window |
| 41 | `$00A15A`–`$00A15E` | 1 | `normal_candidate` | Select fighter-one total as the high-score candidate |
| 42 | `$00A1C8`–`$00A1DE` | 4 | `normal_candidate` | Complete the nonqualification presentation and enter the common browser |
| 43 | `$00A1FC`–`$00A202` | 1 | `data_contract_gated` | Fallback when the sorted candidate marker cannot be found |
| 44 | `$00A220`–`$00A22C` | 3 | `normal_candidate` | Bottom-of-table candidate viewport |
| 45 | `$00A4B2`–`$00A4D0` | 6 | `normal_candidate` | Random high-score draw order with fighter two over the text |
| 46 | `$00AB6E`–`$00AB74` | 1 | `normal_candidate` | German high-score heading bytes |
| 47 | `$00BDA6`–`$00BDAC` | 1 | `data_contract_gated` | Extra vertical damping requires an unproduced flag bit |
| 48 | `$00BE50`–`$00BE5C` | 2 | `data_contract_gated` | Horizontal bounce damping requires flag $04 |
| 49 | `$00BF20`–`$00BF3E` | 9 | `data_contract_gated` | Signed split X-velocity halver has a gated caller |
| 50 | `$00C538`–`$00C5A4` | 32 | `residual_no_entry` | Residual hexadecimal HUD writers, not a discovered debug mode |
| 51 | `$00D310`–`$00D312` | 1 | `data_contract_gated` | Per-voice bypass return needs a nonzero state word |
| 52 | `$00D51A`–`$00D536` | 6 | `data_contract_gated` | Three absent music commands: early return and CIA bit control |
| 53 | `$00D5AA`–`$00D5B2` | 2 | `data_contract_gated` | Period-slide clear command is absent from loaded events |
| 54 | `$019C2A`–`$019C3C` | 3 | `normal_candidate` | Consume an ordinary PAC request at the scenery scheduler |
| 55 | `$019C46`–`$019C58` | 3 | `normal_candidate` | Consume an ordinary PERI request after visitor priority |
| 56 | `$019D7C`–`$019D82` | 1 | `normal_candidate` | Leaf drift can trigger a signed left-boundary nudge |
| 57 | `$01BCE8`–`$01BCEE` | 2 | `unresolved` | Bottom clipping in masked restoration needs a producer-bound audit |
| 58 | `$01BDCE`–`$01BDE0` | 5 | `residual_no_entry` | Alternate coarse-X collision prologue has no established caller |
| 59 | `$01BDFA`–`$01BE00` | 2 | `unresolved` | Collision bottom clipping requires ball Y=94..103 in the established caller |
| 60 | `$01BE5C`–`$01BE70` | 6 | `data_contract_gated` | Collision stencil path is disabled by the established caller's A5 contract |
| 61 | `$01BFA8`–`$01C076` | 60 | `residual_no_entry` | Standalone background-OR mask routine remains a residual island |
| 62 | `$01C18E`–`$01C1C8` | 15 | `residual_no_entry` | Residual pose-word patch, self-erasure and cold-entry transfer |
| 63 | `$02475C`–`$0248C8` | 87 | `data_contract_gated` + `residual_no_entry` + `retail_variant` | Retail startup check, masked completion vector, live finish and separate residual drive pulse |

## Evidence and entry conditions

### 01. Title return continuation and unmatched-mode retry are different paths — `$000BE6`

**What the player sees:** A completed title entered from the mode dispatcher can return to ordinary play. The adjacent NOP is instead on the retry path for a mode byte not recognized by that dispatcher; it adds no visible operation.

**How the data is represented:** GameMode is byte $678. Dispatch recognizes 1,3,6,4,5,7,8. Mode 8 calls $24AC at $BE0, with return PC $BE6. The separate cold/warm startup wrapper calls the same title at $ACA and returns to $AD0, so observing startup title completion is not sufficient evidence for $BE6.

- `$000BE6`–`$000BEA`: **normal_candidate** (1 instructions; high confidence). Condition: The title call issued at $BE0 completes through $26EC without an intervening restart replacing the foreground continuation. Reason: BRA.W resumes the shared dispatcher retry at $BEC. Title completion calls StartFightGame, which sets mode 1 and returns; this is a normal return continuation, not a residual island.
- `$000BEA`–`$000BEC`: **data_contract_gated** (1 instructions; medium confidence). Condition: The dispatcher samples a GameMode byte outside {1,3,4,5,6,7,8}. Reason: The final BNE at $BDE enters this NOP. Reviewed setup uses mode 0 only while foreground initialization is in progress, then writes mode 1 before ordinary dispatch; no ordinary dispatched unmatched mode is established.

**Incoming references from outside the original region:**

- direct: `$000BDE` → `$000BEA`.
- sequential: `$000BE0` → `$000BE6`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The mode tests separate the title call's return continuation from the unmatched-mode branch.
- [source/ikplus.asm](../source/ikplus.asm): Startup has another title caller; the title finish invokes a returning game initializer that changes mode 0 to 1.
- [source/ikplus.asm](../source/ikplus.asm): The idle-results and high-score/title paths can select mode 8 for later dispatch.

**Follow-up (ordinary_input):** A title reached after a normal game/session end, rather than directly from startup, will execute the missing $BE6 continuation if allowed to finish. Use a recorded ordinary-input route back to title, confirm an entry at $BE0, then allow the complete title script and history drain with no restart key or fire. Keep the unmatched-mode NOP as a separate observation target, not a required hit.

Observe: Entry PC $BE0 versus $ACA; TitleScriptFinished $964 and TitleExitFrameCount $968; Dispatch of $BE6 and subsequent mode 1; Any actual unmatched GameMode sampled at $B4A.

Stop: Stop after one confirmed $BE0-to-$BE6 title completion, or after a bounded title attempt that records the actual restart/termination cause. Do not force mode 0 or the PC to cover $BEA.

**Limits:** No claim that the unmatched-mode NOP is universally unreachable. A title screenshot or a hit at $24AC alone does not identify its caller. Unvisited here means absent from the 58 R21-R25 counted runs, not absent from every earlier execution.

### 02. Failed retail disk status selects auxiliary message 24 — `$001188`

**What the player sees:** The failed-check path can schedule the English 'BUM COPY.....' auxiliary stream. Its later exceptional rendering path writes into the loaded image, so a definite final screen or crash is not established.

**How the data is represented:** FightTimeBcd is the packed-BCD byte $7DF. The gate compares it with $26, then reads word $61A through sign-extended absolute-short $FE4A plus displacement 2000. A nonzero status writes hold word 200 at $952 and message ID word 24 at $954.

- `$001188`–`$001194`: **retail_variant** (2 instructions; high confidence). Condition: The active VBlank service reaches $1172 with FightTimeBcd=$26 and StartupDiskCheckFailed.W nonzero. Reason: The uploaded runtime variant NOPs the sole retail disk-check call at $180A; the failure producer at $24822 belongs to the separate retained retail path. Repeated services while time remains $26 can refresh the hold.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$001184` → `$001188`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): These exact comparisons and the wrapped effective address guard the two missing stores.
- [source/ikplus.asm](../source/ikplus.asm): Retail scan writes failure/success; the hold decrements only on the separately gated mode-1 clock path.
- [docs/retail-disk-path.md](retail-disk-path.md): The runtime image bypass and inherited drive-state limitation are documented; restoring only the JSR is not a faithful successful retail boot.

**Follow-up (separate_variant):** A separately identified retail-failure replay should produce $61A=$FFFF and subsequently select auxiliary ID 24 when eligible fighting reaches BCD time $26. First preserve an exact retail/checkpoint provenance and document inherited selected drive, motor, side, cylinder and raw data. In a disposable separate-variant run allow the original check to report failure, then follow ordinary play to the $26 gate; do not write $61A to manufacture a normal-game hit.

Observe: Failure store $24822; FightTimeBcd $7DF; Hold/ID stores $1188/$118E; The distinction between timer refresh and later decrement.

Stop: Stop once the two stores and their upstream failure are recorded. Stop before the special code-writing renderer unless a separately bounded failure-path experiment explicitly covers it.

**Limits:** The loaded runtime variant and reconstructed retail source are distinct evidence domains. This is not a prediction of exact elapsed time or the final failure display. A synthetic nonzero status establishes only the local gate, not retail-path reachability.

### 03. Later Copper phase reprograms an effect unless the audio countdown equals one — `$0012A8`

**What the player sees:** A queued effect may be programmed again on audio channel 3 during the later Copper phase. Whether that changes the audible attack depends on actual chip timing.

**How the data is represented:** CopperAudioPhase at $15D8 and Audio3InterruptCountdown at $12CA are words. Signed phase greater than 1 and ActiveSoundRequest nonzero reach the countdown comparison. Phase one writes countdown 2 before programming; a qualifying audio interrupt decrements the word. Exactly countdown 1 suppresses this second programming call.

- `$0012A8`–`$0012AE`: **timing_candidate** (1 instructions; high confidence). Condition: Signed CopperAudioPhase>1, ActiveSoundRequest.W nonzero, and Audio3InterruptCountdown.W!=1. Reason: $12A4 skips the call only on equality with one. The earlier phase-one store and intervening audio handler make relative interrupt ordering the relevant live question, not a new sound-ID selector.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$0012A4` → `$0012A8`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The phase-one producer, later countdown gate and request consumption establish the bounded contract.
- [source/ikplus.asm](../source/ikplus.asm): The audio handler conditionally decrements the countdown and has a distinct stop/release path.
- [docs/effect-runtime-contracts.md](effect-runtime-contracts.md): Existing ordered-entry models describe one or two programmer calls without claiming hardware timing.

**Follow-up (hardware_control):** Some legitimate Copper/audio request ordering may leave countdown other than 1 at the later phase and execute the second programmer call. Record a small matrix of unmodified gameplay effect requests with cycle-level Copper and AUD3 interrupt traces. Vary ordinary request timing and supported emulator/chip timing configuration only in separately identified runs; never set the countdown, pending word or PC to obtain the hit.

Observe: Copper phase and pending word at each handler entry; Audio countdown before/after qualified AUD3 entries; Actual PC $12A8 dispatch; AUD3 register-write sequence and audio output.

Stop: Stop after a genuine hit with its complete ordering witness, or after the bounded request/configuration matrix is exhausted. A no-hit result is not proof of impossibility.

**Limits:** A high static confidence in the predicate is not high confidence that normal hardware can realize every word state. Signed phase semantics exclude negative word values from the later-phase path. The proposed run is not reported as already executed.

### 04. Music service skipping requires an unestablished nonzero timing byte — `$001344`

**What the player sees:** If the timing byte were nonzero, the regular counter cycle would omit every sixth music-service opportunity. The reviewed ordinary setup keeps that byte zero.

**How the data is represented:** TimingAdjustment is byte $612, initially zero and explicitly cleared at $17E6. With it nonzero, byte $902 increments modulo 256; signed new value less than 6 permits the later music-enable test, otherwise the counter is cleared and the service returns. This processing precedes MusicPlaybackEnabled.

- `$001344`–`$001358`: **data_contract_gated** (5 instructions; high confidence). Condition: TimingAdjustment.B is nonzero on entry at $133C. Reason: The only explicit writer found in the reviewed image clears $612, and its loaded value is zero. The coherent skip logic is known, but no ordinary nonzero setup or PAL/NTSC selector has been established.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$001340` → `$001344`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The source establishes zero setup and the signed-byte counter rule, including its position before playback enable.
- [source/ikplus.asm](../source/ikplus.asm): The same timing byte adjusts frame pacing and speed-badge indexing; these consumers are not writers.
- [docs/frame-timing.md](frame-timing.md): The prior audits explicitly leave physical PAL/NTSC meaning and nonzero initialization unestablished.

**Follow-up (static_followup):** A missing aliasing writer or a separately identified image variant, rather than ordinary keyboard input, would be needed to justify nonzero timing setup. Audit all immediate/indirect write ranges covering $612 and compare any independently supplied original image variant before scheduling a live-input probe. Keep existing synthetic counter cases in the bounded-model evidence set.

Observe: All proven stores overlapping $612; Whether an ordinary control path can retain a nonzero byte through startup; Any variant-specific producer and exact image hash.

Stop: Stop when the write inventory is exhausted without a producer; retain data-contract-gated classification and do not relabel it PAL/NTSC.

**Limits:** No nonzero producer found is a bounded source conclusion, not universal dead-code proof. Signed high-bit counter cases are model fixtures, not ordinary playback observations. Changing video standard alone is not justified as a way to reach this byte gate.

### 05. Sample programmer rejects IDs already excluded by the request API — `$00163C`

**What the player sees:** An invalid masked effect ID cancels active/main pending state without programming an audio sample. No normal request using this rejected domain is established.

**How the data is represented:** The programmer masks ActiveSoundId.W with 31 and rejects 18..31. The request API at $159A applies the same mask/range test before writing either source latch, and promotion copies those accepted IDs. This rejection clears active pending $15DC and main pending $15DA only; it retains the interrupt latch, IDs, owner and countdown.

- `$00163C`–`$001648`: **data_contract_gated** (3 instructions; high confidence). Condition: ActiveSoundId.W AND 31 is at least 18 when ProgramAudio3Sample runs. Reason: Ordinary calls through RequestSoundEffect admit only 0..17, and promotion copies their ID words. This is a defensive local guard unless another writer/caller violating that producer contract is established.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$001638` → `$00163C`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Both request-latch writes occur only after the matching 0..17 admission check.
- [source/ikplus.asm](../source/ikplus.asm): Promotion copies an admitted ID; the rejected programmer branch clears two pending words and skips hardware programming.

**Follow-up (static_followup):** Only a bypassing producer, variant or corruption could distinguish this guard from the already proved admitted-ID contract. Complete the write inventory for source/active effect ID words and enumerate established callers of the programmer. If no bypass is found, retain the existing synthetic invalid-ID fixtures and avoid gameplay trial-and-error aimed at rejected IDs.

Observe: ID writers outside $15B6/$15C8/$15F4/$1622; Direct or computed callers bypassing request/promotion; Whether any candidate writer can supply masked 18..31.

Stop: Stop after the bounded writer/caller audit; do not inject invalid IDs into a canonical run.

**Limits:** The predicate is exactly masked 18..31, not all incoming words numerically greater than 17. Rejection does not release Audio3EffectActive or clear every request field. The bounded contract does not exclude arbitrary patched or corrupted state.

### 06. Level-three fallback and separately vectored interrupt acknowledgement — `$0019AC`

**What the player sees:** These paths acknowledge pending custom-chip requests and return. They do not advance the game or intentionally draw a frame.

**How the data is represented:** Level-3 dispatch samples INTREQR/INTENAR, tests live COPER then VERTB, and falls back when both tests are zero. The adjacent $19B8 entry is installed separately for CPU autovector levels 1,2,5,6,7. Each body copies INTREQR to INTREQ and executes RTE; neither is an ordinary RTS-callable routine.

- `$0019AC`–`$0019B8`: **timing_candidate** (2 instructions; medium confidence). Condition: CPU entered the installed level-3 dispatcher, but its live COPER and VERTB tests both returned zero. Reason: A different level-3 source or a request-timing boundary would be required. The retained snapshots are diagnostic only; the branch tests reread the live request register.
- `$0019B8`–`$0019C4`: **data_contract_gated** (2 instructions; high confidence). Condition: An interrupt through one of the installed levels 1,2,5,6,7 vectors is accepted. Reason: There are established vector entries, so this is not a no-entry residual. The reviewed ordinary game enable path enables Copper/VBlank and later AUD3, while startup first disables the other custom-chip enables; a live trigger for these other vectors is not established by normal game input.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$0019A8` → `$0019AC`.
- computed candidates: none in the audited inventory.
- vector references: `$00194E` → `$0019B8`, `$001956` → `$0019B8`, `$00195E` → `$0019B8`, `$001966` → `$0019B8`, `$001976` → `$0019B8`.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Startup clears interrupt enables/requests and installs the distinct level-three, audio and shared-other vector destinations.
- [source/ikplus.asm](../source/ikplus.asm): The two live tests gate the fallback; an explicit RTE separates it from the shared-other entry.
- [source/ikplus.asm](../source/ikplus.asm): Ordinary re-enable writes $C030 for master/Copper/VBlank; sample programming separately enables AUD3.

**Follow-up (hardware_control):** A hardware-request trace can distinguish a legitimate level-three fallback from a vector whose ordinary trigger is absent. Instrument accepted CPU interrupt levels and live INTREQ/INTENA transitions in a disposable unmodified-game run. If an externally controlled interrupt source is tested, label it hardware-controlled, preserve the installed vectors, and keep it separate from ordinary-input coverage.

Observe: Accepted interrupt level and vector destination; Live request bits at both $1994 and $19A0; Snapshots $1980/$1982 versus live reads; Which of $19AC or $19B8 executes and which bits are acknowledged.

Stop: Stop on a complete cause/acknowledgement trace or at a fixed bounded run budget. Do not force a PC entry or assume enabled-vector installation proves execution.

**Limits:** The level-three fallback's hardware realizability remains conditional. The generic enable helper can preserve inherited bits; startup's preceding broad disable must be included in any ordinary-path argument. External NMI or manually enabled sources are not ordinary gameplay evidence.

### 07. Color-fifteen auxiliary message deliberately precedes shadow filtering — `$001F08`

**What the player sees:** The keyboard-selected shadow-slant example is drawn before floor-shadow filtering, unlike ordinary auxiliary text. Its stored wording is 'THIS IS AN EXAMPLE OF THE SHADOW SLANT'.

**How the data is represented:** The caller requires signed AuxiliaryMessageTicks.W>20 and directly indexes the color table with AuxiliaryMessageId.W. Within the declared 0..31 table, only ID 19 has color byte $0F. Its keyboard signature at $6AA4 is $9FA69E31, decoded as S-up, L-up, A-up, N-down; acceptance sets hold 250.

- `$001F08`–`$001F0E`: **normal_candidate** (1 instructions; high confidence). Condition: The auxiliary hold is signed greater than 20 and the selected color-table byte is $0F. Reason: Ordinary keyboard signature ID 19 is an explicit producer for this color. The BEQ at $1EEE takes the missing call, then falls through to shadow filtering at $1F0E.

**Incoming references from outside the original region:**

- direct: `$001EEE` → `$001F08`.
- sequential: none in the audited inventory.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The order gate clears the edge-highlight mask, tests hold and color, and calls text before the shadow filter for color 15.
- [source/ikplus.asm](../source/ikplus.asm): Mode/hold eligibility, the exact ID-19 signature, ID/hold stores and stored text provide an ordinary-input route.
- [docs/keyboard-commands.md](keyboard-commands.md): The keyboard guide decodes the positional event sequence without substituting another spelling.

**Follow-up (ordinary_input):** Accepting auxiliary ID 19 in ordinary fight mode will execute the color-fifteen draw-before-shadow path. Start from a fight with auxiliary hold zero. Send physical S press/release, L press/release, A press/release and N press, with releases/serial handling matching the existing native keyboard runner. Confirm ID 19 at $6960, then allow a fight frame to draw while hold>20.

Observe: Accepted D0.W=19 and $954=19; Palette selector byte $2497=$0F; PC $1F08 then $1F0E order; A captured frame of the shadow-slant text.

Stop: Stop after the accepted signature and ordered draw-call hit are recorded, or one bounded corrected key-sequence retry fails with a documented input-history trace.

**Limits:** The mnemonic typing SLAN is shorthand for the documented press/release signature, not a separate command API. Color index 15 is not a permanent RGB-color name. No runtime hit is claimed by this static proposal.

### 08. Special retail message has a timer gate followed by image/code writes — `$001F3A`

**What the player sees:** ID 24 initially uses the ordinary message pointer when its signed hold exceeds 50. At a lower hold it instead writes through the loaded image; the resulting visible failure remains unknown.

**How the data is represented:** DrawAuxiliaryMessage masks ID to five bits and scales it by four. Offset $60 identifies ID 24 before language-table selection. With signed hold<=50, A0 still equals $2484; full D0.L is stored sequentially while the longword spanning $1366..$1369 is decremented. Only D0.W is known to be $60; its upper word is retained.

- `$001F3A`–`$001F46`: **retail_variant** (3 instructions; high confidence). Condition: Masked auxiliary ID equals 24. Reason: This timer check is reached even while hold>50, when rendering then rejoins the normal pointer path. It must be distinguished from execution of the subsequent writes.
- `$001F46`–`$001F4E`: **retail_variant** (3 instructions; high confidence). Condition: Masked ID equals 24 and the signed hold word is at most 50. Reason: The loop stores D0.L through A0 and decrements an executable longword at $1366, not a dedicated counter. The ordinary frame caller additionally requires hold>20; direct helper callers only require nonzero.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$001F36` → `$001F3A`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): ID scaling, signed timer comparison and the exact sequential writes establish separate subparts.
- [source/ikplus.asm](../source/ikplus.asm): The retail-failure producer sets ID 24; the image base, code-longword target and less restrictive alternate callers explain the write domain.
- [docs/retail-disk-path.md](retail-disk-path.md): The retail disk-path audit leaves the final screen/crash and faithful retail replay unobserved.

**Follow-up (separate_variant):** An independently attributed failed retail check can reach the ID-24 timer guard; the code-writing branch requires a further observed countdown transition. Use only a disposable separate-variant checkpoint whose $61A failure has a real upstream trace. First stop at the timer guard. If testing the write branch, add a bounded first-write watchpoint and capture register/word values before allowing further execution; do not run the write loop to an assumed arithmetic completion.

Observe: ID24 source and countdown history; D0.L and A0 at $1F46; First store at $2484; First code-longword change at $1366; Whether an interrupt changes execution after that write.

Stop: Stop at the first confirmed code write or an earlier unexpected transfer. Do not allow uncontrolled sequential image modification merely to accumulate coverage.

**Limits:** A hit at $1F3A does not prove $1F46 ran. The original longword $4E7533FC spans an RTS and another opcode, so a billions-iteration completion prediction is invalid. No deterministic crash, reboot or visual effect is asserted.

### 09. Null auxiliary pointer clears the pending message — `$001F6A`

**What the player sees:** A selected null auxiliary pointer would suppress further display by clearing both hold and message ID. The established ordinary selectors choose non-null entries.

**How the data is represented:** After the ID-and-31 mask, the English pointer table has valid entries 0..24 and null entries 25..31. The German declared table has 24 pointers and is followed by other data, not a comparable eight-entry null reserve. Ordinary Help supplies 0..3, keyword matching 4..23 and the retained retail failure path 24.

- `$001F6A`–`$001F76`: **data_contract_gated** (3 instructions; high confidence). Condition: The chosen language-table pointer read at $1F62 returns zero. Reason: The clear path is a valid local fallback, but the reviewed ordinary selector domains do not choose the English null slots. The German overrun domain must not be described as equivalent null entries.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$001F66` → `$001F6A`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The zero test branches around both clears for non-null pointers; English ID25 begins at table base $200E+100.
- [source/ikplus.asm](../source/ikplus.asm): Help, twenty keyword entries and the retail special producer bound the established ID domain at 0..24.
- [docs/text-scripts.md](text-scripts.md): The audited English reserve and shorter German pointer-table boundaries are explicit.

**Follow-up (static_followup):** Any genuine null-pointer hit would require an additional ID producer, modified pointer data or a noncanonical participant count. Review all writes to $954 and declared pointer-table bytes, including aliasing write ranges and variant differences. Keep a synthetic English ID25 fixture separate if the local clear behavior needs regression testing; do not label it an ordinary keyboard command.

Observe: Any producer of IDs25..31; Any modification of a selected pointer to zero; Participant-count invariants for Help; Language-specific selected table address.

Stop: Stop after the bounded writer/table audit if no ordinary producer is found.

**Limits:** There is no assertion that all five-bit IDs are safe German pointer indexes. The special ID24 writes occur before pointer selection and are a different path. Loaded zero reserves alone do not prove a normal selector reaches them.

### 10. Residual title-history strip uses the narrow copy path — `$00286A`

**What the player sees:** No ordinary invocation is established. If invoked with initialized title history, it writes an 80-pixel-wide, 39-row strip in one plane at x16,y0 of the fixed $70000 buffer.

**How the data is represented:** The entry selects large history slot (TitlePreviewFrame+3)&15 from $26EE, then passes source A1, destination $70002 and D4.W=39 to $29E0. The copier's wide path requires height 40, so height 39 consumes ten bytes per row, not the normal large history's 20-byte rows.

- `$00286A`–`$002890`: **residual_no_entry** (10 instructions; high confidence). Condition: An as-yet unestablished external transfer enters this coherent routine. Reason: The preceding routine returns at $2868. Existing bounded raw/direct-reference audit establishes no external entry; identifying its helper call and output geometry does not make it part of ordinary title playback.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: none in the audited inventory.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The return boundary, pointer selection and height-sensitive copy determine the unusual strip representation.
- [docs/residual-code.md](residual-code.md): The bounded reference search found no external entry and explicitly excludes a universal computed-transfer impossibility claim.

**Follow-up (static_followup):** An undiscovered computed/patched transfer, not a longer ordinary title wait, is the remaining reachability question. Check known computed target sets and any variant address tables for entries into [$286A,$2890). Retain the isolated geometry contract; use a separately labeled synthetic invocation only if illustration of the residual body itself becomes useful.

Observe: Any established external edge; Whether a candidate numeric address is really a pointer; Exact height argument and selected copy width.

Stop: Stop once the finite target/reference audit is exhausted. Do not spend ordinary title-run time solely to execute an entry with no established path.

**Limits:** Residual means no established entry in the reviewed image, not universally dead code. Synthetic entry would not contribute ordinary-gameplay reachability evidence. Do not silently correct the preserved height 39 to 40.

### 11. Residual sample-mixed value generator is separate from live randomness — `$002E9C`

**What the player sees:** No direct visual or audible effect and no ordinary caller are established for this body. The nearby live title random wrapper calls a different generator.

**How the data is represented:** Words $2E90/$2E92 are an incrementing counter and accumulating word. A byte-only tick addition precedes unsigned multiplication; signed word indices read bytes relative to $343CA. Byte loads preserve the index high bytes for later word operations, and the product's upper word remains in D0.L. D3/A0 are saved and restored.

- `$002E9C`–`$002EDC`: **residual_no_entry** (17 instructions; high confidence). Condition: An unestablished transfer enters $2E9C or its interior. Reason: The live $2E94 wrapper calls $786A and returns at $2E9A. The reviewed reference audit finds no external entry and locates the state-word references inside this residual body.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: none in the audited inventory.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): These addresses separate the live wrapper from the residual state update and preserve its mixed byte/word/longword arithmetic.
- [docs/residual-code.md](residual-code.md): The prior audit records no external entry and no shared state with the live random generator.

**Follow-up (static_followup):** Only an additional proven target or variant can establish live use of this otherwise coherent generator. Search established computed-call target sets and separately identified variants for this body and its two state words. If none are present, keep its arithmetic in synthetic contract tests rather than equating it with the game's active random service.

Observe: External transfers into the interval; Dedicated reads/writes of $2E90/$2E92 outside it; Whether raw address matches are real references.

Stop: Stop after the bounded target/state-reference inventory. No blind long gameplay run is justified for this isolated entry.

**Limits:** No statistical randomness quality is inferred. Signed word lookups may read before the sample base. A plausible routine body does not establish a normal caller.

### 12. Alternate title tile map requires a nonzero layout selector — `$00522C`

**What the player sees:** A nonzero selector would reveal the alternate shuffled production-card arrangement. The reviewed startup/display setup selects layout A.

**How the data is represented:** AlternateTitlePuzzleLayout is word $62A. The reveal handler starts with map A at $518E, tests the word, and uses this LEA to substitute map B at $51CA when nonzero. Both maps contain 60 source-tile indexes; B repeats source 30 and omits source 10, whose prepared pixels are identical.

- `$00522C`–`$005230`: **data_contract_gated** (1 instructions; high confidence). Condition: AlternateTitlePuzzleLayout.W is nonzero at $5224. Reason: Loaded word zero and explicit clears at $18E2/$19E0 are the established setup. No ordinary input producer of nonzero $62A is established; the map is valid data but that does not establish its live selection.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$005228` → `$00522C`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The selector's zero setup and nonzero-only pointer substitution define the gate.
- [docs/title-presentation.md](title-presentation.md): The title audit independently characterizes both tile maps and their prepared-art equivalence.

**Follow-up (static_followup):** A separately identified selector writer or variant is needed before layout-B gameplay coverage is a meaningful input experiment. Complete the overlapping-write and variant audit for word $62A. Keep the existing bounded B-map rendering checks distinct from a real title execution; if a real producer is found, record its exact path before replaying the title.

Observe: Writes that can leave $62A nonzero after display setup; Selected tile map at $5232; Provenance of any variant containing such a writer.

Stop: Stop if the finite writer audit leaves only zero initialization; do not force the selector in a canonical replay.

**Limits:** The selector is sampled each reveal call, not latched for the complete presentation. The repeated tile number in map B is not proof of a corrupt image. No normal keyboard shortcut for layout B has been established.

### 13. Alternate title strip schedule shares the unestablished layout selector — `$0053F8`

**What the player sees:** Layout B would solve the title card with a fifteen-move schedule rather than layout A's fourteen. Both schedules reconstruct the prepared card under their bounded contracts.

**How the data is represented:** Word $62A chooses four parallel word arrays and the move limit. This branch replaces limit D7=14 and A arrays with D7=15 plus columns $5342, rows $5360, lengths $537E and directions $539C. The downstream dispatcher uses a word move index and a direction*4 callback table.

- `$0053F8`–`$00540C`: **data_contract_gated** (5 instructions; high confidence). Condition: AlternateTitlePuzzleLayout.W is nonzero at $53F0. Reason: This is the schedule counterpart of the missing B-map selection at $522C. The reviewed setup only establishes zero $62A, while bounded script validation establishes the data and callbacks independently.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$0053F4` → `$0053F8`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The branch replaces all four array bases and the move limit when the shared word is nonzero.
- [source/ikplus.asm](../source/ikplus.asm): Downstream word lengths/directions drive established strip callbacks; valid data do not supply a nonzero selector producer.
- [docs/title-presentation.md](title-presentation.md): The prior title audit checks A and B schedules separately, with 14 and 15 moves respectively.

**Follow-up (static_followup):** The same missing producer that would admit layout B's reveal should also admit its schedule selection. Share the $62A writer/variant audit with the $522C region. If a real selector path is found, check it stays consistent across reveal and strip stages and verify both selected array sets. Otherwise retain only the already bounded synthetic schedule evidence.

Observe: Selector value at $53F0; Array bases A3-A6 and move limit D7; A proven external producer, if any.

Stop: Stop after the shared selector audit; do not count a forced B-schedule invocation as ordinary title coverage.

**Limits:** The fifteen-move script is not an independently selectable public command. Negative or out-of-range move indices are outside the initialized schedule contract. No universal claim excludes patched or variant selectors.

### 14. First-place ties split into all-tied and top-two-tied result classes — `$005DC8`

**What the player sees:** Equal highest-ranked fighter keys can produce a top-two tie announcement or an all-three tie result. Equal attack points alone are insufficient when round-score bytes differ.

**How the data is represented:** The stable sorter initializes rank slots 0,1,2 and compares round points then high/low round-score bytes. With the first two keys equal, the third key is compared with the first. Full equality selects tie offset 21; inequality selects offset 14. Adding the saved ranked-human mask later indexes message/retention bytes.

- `$005DC8`–`$005DD6`: **normal_candidate** (3 instructions; high confidence). Condition: The first and second ranked keys compare equal at $5DBE. Reason: Load the third ranked slot and compare it with the first to decide which tie class applies.
- `$005DD6`–`$005DE0`: **normal_candidate** (2 instructions; high confidence). Condition: All three sorted keys are equal. Reason: Store class offset 21 in D0 and jump to the common class-byte store.
- `$005DE0`–`$005DEA`: **normal_candidate** (2 instructions; high confidence). Condition: The first two sorted keys are equal but the third differs. Reason: Store class offset 14 in D0 and jump to the common class-byte store; the sorted order makes this the top-two tie.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$005DC4` → `$005DC8`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Stable initialization and equal-key branches establish the two classes.
- [source/ikplus.asm](../source/ikplus.asm): The comparator's three-byte key and the result table distinguish round keys from total score.
- [docs/round-outcome-contracts.md](round-outcome-contracts.md): The finite weak-ordering audit permits ordinary top/all ties while excluding only specific mask/index combinations.

**Follow-up (ordinary_input):** Controlled two-human rounds can realize an equal top pair or all-equal keys and execute one of these currently uncounted branches. Use F2 and ordinary controller events. First try non-attacking movement while avoiding computer hits until time expires, and record actual three-component keys rather than assuming no-score success. For a top-pair witness, coordinate matching legal human awards while keeping the third key lower, then let the clock expire. End or reject an attempt if observed keys no longer meet the target.

Observe: Round points $7D2..$7D4; Round-score high $843..$845 and low $846..$848; Sorted slots $695..$697; Hits at $5DC8, $5DD6 or $5DE0; Outcome class and selected result message.

Stop: Stop on one fully recorded top/all-tie witness, or after a predeclared small number of rounds. Do not patch scores or freeze the computer to manufacture equality.

**Limits:** The experiment is a proposal, not proof these exact instructions have already run. A tie in total score does not establish the comparator gate. R19's sustained tied-human route often ties the lower pair, which does not imply this upper-pair branch.

### 15. Retail failure rewrites the result routine's pending return address — `$005EC0`

**What the player sees:** After a failed startup disk check, the foreground can eventually park instead of continuing after results; interrupt services can still run.

**How the data is represented:** The source forms $61A as absolute-short $BE2 minus 1480. A nonzero word writes longword $F8A over (A7), the result routine's pending caller return. It does not branch immediately and does not save the replaced PC in the keyboard freeze field.

- `$005EC0`–`$005EC6`: **retail_variant** (1 instructions; high confidence). Condition: ResolveFightRound reaches recovery with StartupDiskCheckFailed.W nonzero. Reason: The failed-check word is produced by the retained retail scan, bypassed by the uploaded runtime variant. This write changes the eventual ordinary RTS destination, not an interrupt-return frame.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$005EBC` → `$005EC0`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The exact aliasing address, conditional stack write and later RTS establish the transfer form.
- [source/ikplus.asm](../source/ikplus.asm): Failure/success producers belong to the distinct retained retail check.
- [docs/retail-disk-path.md](retail-disk-path.md): The existing exception-transfer and retail analysis distinguish this stack-return rewrite from freeze.

**Follow-up (separate_variant):** A real failed-check result in a separately attributed retail replay should replace the pending results return with $F8A. Use only a disposable retail-failure checkpoint with a trace of the original status producer. Observe the stack before/after $5EC0 and the eventual RTS, avoiding the separate ID24 code-writing loop if it would destroy the evidence first.

Observe: Upstream $61A failure witness; A7 and old/new longword at (A7); Continued recovery processing after the store; Eventual $61D2 return destination.

Stop: Stop when the write and actual delayed transfer are recorded, or at the first interference from the special renderer or another restart.

**Limits:** Writing $F8A does not prove the return is eventually executed; later control flow can intervene. This is not a normal freeze/unfreeze feature. Canonical runtime-variant coverage must not silently include a restored retail call.

### 16. First inactive human is dropped only after tied-result eligibility — `$005F54`

**What the player sees:** A qualifying inactive player 0 loses its human marker and receives scene message $24 before continuation. Movement by the other human can prevent the combined both-idle path while leaving this individual path eligible.

**How the data is represented:** Prerequisites are nonzero human count, outcome index not 1, result message 6 or 9, signed round byte>=2, failure of the both-idle expression, slot0 human flag nonzero, and remembered nonzero request $820 equal to zero. The top two packed-BCD total-score bytes form a signed word compared with $0050. At ordinary low scores this admits 0..4999. The removal clears only flag $609, not the saved ranked mask or current count.

- `$005F54`–`$005F66`: **normal_candidate** (5 instructions; high confidence). Condition: All earlier eligibility gates hold and human0's remembered request is zero. Reason: Build the score prefix and require it to be signed less than $0050 before removing the human.
- `$005F66`–`$005F8A`: **normal_candidate** (7 instructions; high confidence). Condition: The signed score-prefix test passes. Reason: Clear slot0's human flag, draw the inactive HUD marker, show message $24 with hold 200, then skip the slot1 check and enter remaining-time handling.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$005F50` → `$005F54`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The complete ordered gates precede the missing score test and removal; dropping slot0 bypasses slot1.
- [source/ikplus.asm](../source/ikplus.asm): New-round setup clears remembered requests; only a nonzero translated human request rewrites them.
- [docs/round-outcome-contracts.md](round-outcome-contracts.md): The earlier bounded audit proves the signed domains, including valid high-score BCD prefixes, without claiming those extremes occurred.

**Follow-up (ordinary_input):** In two-human play, keeping player0 neutral and player1 jumping should leave player0's history zero, avoid the both-idle test, and allow a round-2-or-later lower-pair tie to test this branch. Start F2. Keep player0's joystick neutral and fire released; hold Up without fire for player1 so its translated request is 1. Continue into round 2 while tracking that both humans remain tied behind the computer and player0 total score stays below 5000. Let a qualifying result resolve normally.

Observe: $820=0 and $821!=0 after the new-round clear; Message6 or9, outcome!=1, round BCD02..79; Player0 total-score prefix; Hits $5F54 and $5F66; Flag $609 cleared, count $60C retained at this point, inactive marker/message.

Stop: Stop after the qualified score/removal hit or once the observed round keys/result invalidate the intended trial. Do not claim success merely from a disappearing participant.

**Limits:** Remembered requests are translated-move history, not a complete physical input log. Ordinary low-score eligibility is conditional on the preceding tied-result gates. BCD80..99 fails the signed round gate; high-score signed behavior is a local contract, not a proposed exploit. R19's one-human idle loss alone does not identify this branch.

### 17. Second inactive-human removal and combined both-idle title return — `$005F9A`

**What the player sees:** One branch removes inactive player1 and shows message $25. A separate earlier branch reaches the later $5FD0 block when both ordinary human flags are one and both request-history bytes are zero, then shows message $23 and returns to title.

**How the data is represented:** The individual slot1 score prefix uses $7D9/$7DA and the same signed threshold $0050. It is reached only if slot0 was not removed. The combined path is entered from $5F40 and has no score-prefix test; it clears both human flags and HumanPlayerCount, sets mode8 and clears outside-fight computer control.

- `$005F9A`–`$005FAC`: **normal_candidate** (5 instructions; high confidence). Condition: Earlier tied-result/round gates hold; slot0 was not removed; human1 is enabled and $821 is zero. Reason: The signed two-byte total-score prefix determines whether individual slot1 removal is admitted.
- `$005FAC`–`$005FD0`: **normal_candidate** (7 instructions; high confidence). Condition: Human1's signed prefix is below $0050 after its other gates. Reason: Clear only human1's flag, draw its inactive marker, show scene message $25 for hold 200, and branch over the both-idle block to $6012.
- `$005FD0`–`$006012`: **normal_candidate** (13 instructions; high confidence). Condition: The earlier $5F40 test finds ((human0 AND human1) XOR 1) OR request0 OR request1 equal to zero after shared result/round eligibility. Reason: This independently entered block clears both flags and the count, draws both inactive markers, holds message $23, sets title mode8, clears $8F8 and jumps to the result return.

**Incoming references from outside the original region:**

- direct: `$005F40` → `$005FD0`.
- sequential: `$005F96` → `$005F9A`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The shared eligibility and separate entry edges distinguish the individual and combined paths.
- [source/ikplus.asm](../source/ikplus.asm): Individual removal skips the combined block; combined removal clears the count and selects title.
- [source/ikplus.asm](../source/ikplus.asm): Per-round clear and nonzero-only input-history store provide ordinary input control over the inactivity predicate.

**Follow-up (ordinary_input):** Two complementary F2 input trials can separate individual player1 removal from the combined both-idle title route. Trial A: hold Up without fire for player0 and leave player1 neutral through a qualifying round2-or-later tied result with low player1 total score. Trial B: leave both neutral after a fresh F2 start, allow round1 to pass, and trace the next eligible message6/9 result. Record the actual histories/keys; do not assume every idle loss is this rule.

Observe: Trial A $820!=0/$821=0 and hits $5F9A/$5FAC; Trial B $609=$60A=1, $820=$821=0 and branch $5F40->$5FD0; Count/flags before and after; Scene messages $25 versus $23; Combined transition mode3->8 and its actual dispatcher entry.

Stop: Stop each trial after a fully attributed branch outcome or a result/retention change that removes eligibility. Keep both trials and their hits distinct.

**Limits:** The combined block does not fall through from the individual block. Dropping player0 first prevents the slot1 score check in that invocation. The both-idle predicate uses exact byte bit patterns; arbitrary nonzero flags are not normalized. No exact frame count is predicted.

### 18. Remaining-time award preparation can retain auxiliary text — `$006044`

**What the player sees:** An accepted Help or other ordinary auxiliary message can still be drawn while the remaining-time score announcement is prepared.

**How the data is represented:** The time-award preparation requires nonzero FightTimeBcd at $6012 and surviving earlier participant/outcome gates. After restoring fighters, selecting scene message $10 and filtering shadows, it tests hold word $952 for nonzero and calls the auxiliary renderer. This caller does not enforce the >20 hold threshold used by $1EA2.

- `$006044`–`$006048`: **normal_candidate** (1 instructions; high confidence). Condition: The remaining-time award preparation is reached with AuxiliaryMessageTicks.W nonzero. Reason: Ordinary Help/keyword acceptance is enabled in mode3 and writes hold250. Hold decrement is restricted to mode1, so a correctly timed accepted result-time message can persist into this call.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$006040` → `$006044`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Nonzero remaining time and the local nonzero auxiliary-hold test guard the call.
- [source/ikplus.asm](../source/ikplus.asm): Keyboard acceptance in results mode supplies the hold; the fight-only clock gate prevents ordinary decrement there.

**Follow-up (ordinary_input):** Accepting Help early in a mode3 result with remaining time should reach both the result recovery auxiliary call and this time-award preparation call. Cause a normal six-point round finish before the timer reaches zero. When mode3 begins and auxiliary hold is zero, send the physical Help key. Confirm acceptance and nonzero remaining time, then let recovery, result hold and award preparation proceed without further input.

Observe: Mode3 acceptance at $6960/$697E; FightTimeBcd nonzero at $6012; $952 nonzero at $603C; PC $6044 dispatch and a frame of the overlapping/retained auxiliary message.

Stop: Stop after the hit and rendered-frame witness, or when an earlier outcome/inactivity gate legitimately skips the time award. Retry only with a documented eligible result.

**Limits:** A zero-time tie result cannot cover this call because $6016 exits first. This input proposal uses ordinary non-special IDs, not retail ID24. Nonzero hold here is a different predicate from signed hold>20 in the ordinary fight-frame renderer.

### 19. No-human round advance wraps demonstration difficulty back to two — `$006302`

**What the player sees:** During continuing demonstration play, the difficulty can cycle back to its lower demonstration value instead of increasing without bound.

**How the data is represented:** AdvanceRoundCycle ORs human flags0/1. If both are zero it resets round/bonus counters and nine total-score bytes, increments FightDifficultyIndex.B, then compares the new byte signed with4. A value not less than4 writes2. This region is the one final wrap store, not the preceding score-clear loop.

- `$006302`–`$006308`: **normal_candidate** (1 instructions; high confidence). Condition: No human flags in slots0/1, AdvanceRoundCycle is reached, and signed incremented FightDifficultyIndex.B>=4. Reason: Ordinary no-human progression establishes the predecessor work and supplies a bounded difficulty cycle. The navigation anchor near the earlier clear loop must not obscure this store's actual purpose.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$0062FE` → `$006302`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Human-presence test, demo resets, byte increment and signed threshold guard the missing store.
- [source/ikplus.asm](../source/ikplus.asm): Mode/results continuation ultimately uses the common round-advance service; actual entry provenance must be recorded rather than inferred from an idle screen.

**Follow-up (ordinary_input):** Letting a verified no-human demonstration continue through enough actual round advances should execute the difficulty wrap. Begin an unmodified no-human game/attract phase, leave fire and F1/F2 released, and record every genuine AdvanceRoundCycle entry with human flags and difficulty. Continue until an eligible entry increments difficulty3 to4 and stores2, or the real control path changes to title/another mode.

Observe: Actual $623C entries; Human flags $609/$60A; Difficulty before $62F4 and at $6302; Displayed round/score reset and mode sequence.

Stop: Stop at the first witnessed wrap or after a predeclared number of complete no-human cycles with their termination paths recorded.

**Limits:** The missing range contains only the difficulty store, not all demo reset instructions. A long idle wait without evidence of round-advance calls is not a sufficient experiment. Signed behavior outside the initialized small difficulty domain is not claimed to occur normally.

### 20. Bonus-transition difficulty saturates at five — `$00638C`

**What the player sees:** After enough normal progress through bonus transitions, the configured fight difficulty stays at its maximum value5 rather than advancing to6.

**How the data is represented:** RoundsSinceBonus increments after AI configuration; exactly3 selects the next bonus, resets that cycle count, chooses mode5 or7 and toggles the next-bonus bit. The code then increments FightDifficultyIndex.B and uses signed BLT6; this missing block writes5 and branches to the common return.

- `$00638C`–`$006394`: **normal_candidate** (2 instructions; high confidence). Condition: A normal bonus-selection transition reaches the difficulty increment and its new signed byte is at least6. Reason: This is ordinary high-progression saturation, not a separate bonus-mode selector or unused fallback. The existing earlier long human run makes a bounded instrumented replay more useful than a synthetic difficulty change.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$006388` → `$00638C`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The cycle gate, bonus selection and difficulty increment immediately precede the cap.
- [docs/native-runtime.md](native-runtime.md): R19 documents an authentic two-human held-Up continuation through round61, but it predates the R21-R25 per-instruction coverage inventory; it is not an exact hit count for this address.

**Follow-up (ordinary_input):** Replaying the established sustained two-human route far enough for a bonus transition from difficulty5 should record this cap directly. Reuse the authentic F2/both-Up progression script, reapply physical controller inputs after any snapshot restore, and instrument round-cycle entry, difficulty and bonus selection. No game-state write is required. Prefer a provenance-checked late checkpoint if available.

Observe: Difficulty5 before $637E; New value6 and failing BLT at $6388; Store5 at $638C; Mode5/7 and both human flags through the transition.

Stop: Stop on the first fully observed cap, or when the bounded progression attempt loses its human eligibility or otherwise leaves the documented route.

**Limits:** The old long-run description is supporting feasibility evidence, not a new exact instruction counter. Do not merge uncounted R19/R20 evidence into the 58-run coverage total. The signed threshold is retained; arbitrary high-bit difficulty bytes are outside this ordinary small-value proposal.

### 21. Message-free fight-frame wrapper has no established external entry — `$006530`

**What the player sees:** If invoked, the wrapper restores the background, draws all fighters, filters floor shadows and publishes a paced frame without either message path.

**How the data is represented:** Five instructions form four helper calls and RTS. It follows DrawPauseFighterCopies' RTS at $652E and ends before the actively called $6548 wrapper. The shared helpers are live, but that does not establish entry into this specific wrapper.

- `$006530`–`$006548`: **residual_no_entry** (5 instructions; high confidence). Condition: An as-yet unestablished transfer enters $6530 or its body. Reason: No direct caller is established; the preceding RTS prevents fallthrough. Identical/live callees elsewhere are not evidence that this enclosing routine is selected.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: none in the audited inventory.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The return boundary, complete helper sequence and adjacent separately callable wrapper delimit this body.
- [source/ikplus.asm](../source/ikplus.asm): The maintained source labels its direct-caller status as unestablished; this R26 category remains a bounded reachability conclusion.

**Follow-up (static_followup):** Only an overlooked computed/aliased target or distinct variant would establish the wrapper's ordinary use. Include $6530..$6548 in the finite direct/known-computed/vector target audit and inspect any raw numeric matches in context. Keep a possible synthetic screenshot demonstration separate from live-entry evidence.

Observe: External entry edge, if any; Whether a proposed target belongs to code or data; Distinction from neighboring live entry $6548.

Stop: Stop after the target inventory finds no established edge; do not run ordinary fights indefinitely merely because its callees execute.

**Limits:** No universal dead-code assertion is made. Callee coverage does not imply caller coverage. Do not redirect a live call to this wrapper to count it as ordinary reachability.

### 22. Recovery frame helper can draw an active auxiliary message — `$006560`

**What the player sees:** An accepted auxiliary message can remain visible during the post-round recovery redraw before the result/time-award sequence.

**How the data is represented:** The live wrapper at $6548 restores background, draws fighters and filters shadows, then tests hold word $952. A nonzero value calls $1F1C at this missing instruction. The post-round loop calls this wrapper at $5ED2. Mode3 permits ordinary Help acceptance but does not run the mode1 hold decrement.

- `$006560`–`$006564`: **normal_candidate** (1 instructions; high confidence). Condition: DrawFightFrameAndWait is entered while AuxiliaryMessageTicks.W is nonzero. Reason: The local test is a nonzero-word test, with ordinary keyboard Help/keyword stores supplying the hold during mode3. This is distinct from the uncalled message-free wrapper and from the signed >20 ordinary-frame gate.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$00655C` → `$006560`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The recovery-loop call and the helper's exact local gate establish a normal caller.
- [source/ikplus.asm](../source/ikplus.asm): Result-time Help acceptance supplies hold250, whereas only eligible mode1 decrements it.

**Follow-up (ordinary_input):** A Help request accepted near the start of mode3 recovery should execute this auxiliary-render call before recovery ends. Trigger an ordinary round finish, and when mode3 starts with auxiliary hold zero send the physical Help key. Confirm ID/hold acceptance, then allow the recovery loop to redraw. This can share a run with the nonzero-time $6044 proposal, but record both call sites separately.

Observe: $5ED2 recovery calls before the scene hold expires; Accepted ordinary auxiliary ID and hold250; Nonzero $952 at $6558; PC $6560 hit and the resulting frame.

Stop: Stop on a confirmed call/frame witness; if Help is accepted only after recovery ends, report that timing miss and use at most a bounded corrected retry.

**Limits:** An accepted key alone does not prove this particular renderer caller executed. A message active in mode1 may expire before recovery unless its actual hold history is tracked. Do not use special ID24 to establish this otherwise ordinary-input path.

### 23. Skipped keyboard tick gate — `$0066E4`

**What the player sees:** No established ordinary visible effect; an explicit entry would either return or test joystick start without human players.

**How the data is represented:** Compare MasterVBlankTick as a signed byte with 25, then branch to the existing no-human joystick-start path.

- `$0066E4`–`$0066F2`: **residual_no_entry** (3 instructions; high confidence). Condition: Requires an entry not established by the reviewed keyboard dispatch flow. Reason: The preceding unconditional JMP at $66DE returns; the earlier delay branch goes to $66F2, beyond this island. This is a bounded entry finding, not a universal dead-code claim.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: none in the audited inventory.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Delay-complete path skips to $66F2; delay-incomplete path jumps to $6A4A. The isolated gate compares a signed tick and branches to $6A2E only when the comparison permits it.

**Follow-up (static_followup):** The known keyboard controller has no incoming edge into this three-instruction island. Include these instructions in the complete direct/fallthrough/known-computed/vector incoming-edge audit; do not force PC here for gameplay coverage.

Observe: incoming references to $66E4,$66EA,$66EE; mode and counter preconditions of any newly established caller.

Stop: Stop after the bounded edge audit; reopen only if an actual external entry is found.

**Limits:** No claim about every possible computed address or modified executable. A satisfied tick predicate alone does not establish entry.

### 24. PAC scenery request store and command consumption — `$0067B8`

**What the player sees:** Typing PAC requests the visitor scenery event through the normal scheduler; it does not draw the event immediately.

**How the data is represented:** Recognize low 24 bits $999E2E; store word $FFFF at 0x018912, then branch to ConsumeKeyboardCommand. These are translated key-history bytes, not ASCII.

**Earlier evidence:** This scenario was already observed in an earlier capture without instruction counters. It is not a new R26 execution discovery.

- `$0067B8`–`$0067C4`: **normal_candidate** (2 instructions; high confidence). Condition: The eligible keyboard command service sees the PAC signature. Reason: R19 already observed this authentic request store and its event lifecycle; it is only absent from the 58 R21–R25 coverage-instrumented runs. The branch after the store should be verified by replay rather than inferred from the stopped post-store PC.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$0067B4` → `$0067B8`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Signature comparison gates the request-word store and branch to shared command consumption.
- [docs/native-runtime.md](native-runtime.md): The pac run records the post-store breakpoint at elapsed frame 141; the event is observed complete by frame 305. Completion is a sampled upper bound, not an exact instruction timestamp.
- [runtime/evidence/pac/trace.jsonl](../runtime/evidence/pac/trace.jsonl): Retained R19 raw capture contains the non-mutating post-store observation and subsequent lifecycle samples.
- [docs/native-runtime.json](native-runtime.json): Manifest independently records the request observation, completion interval and capture hashes.

**Follow-up (ordinary_input):** Repeating the already successful PAC request with instruction coverage will close a known replay gap. Restore runtime/checkpoints/human-fight.vasnap and replay runtime/inputs/pac.keys through the emulated keyboard, keeping original hardware input and the command-service gates. The final key-down completes the recognized signature. Attach dispatch coverage without editing RAM or PC.

Observe: dispatch of 0x0067B8 and 0x0067C0; request word 0x018912 becomes $FFFF; request consumption and scheduler event-ID return to zero.

Stop: Stop after request recognition and lifecycle completion, or the existing 4,500-frame bound; retain failures separately.

**Limits:** Previously observed in R19, not newly established by this static audit. A post-store breakpoint proves arrival after the store, not dispatch of the breakpoint instruction itself. Current coverage denominator excludes these earlier uncaptured instruction streams. PAC's original trace was truncated; the retained repaired trace and capture-provenance.json document recovery from separately captured console output.

### 25. FISH scenery request store and command consumption — `$0067D0`

**What the player sees:** Typing FISH requests the fish scenery event through the normal scheduler; it does not draw the event immediately.

**How the data is represented:** Recognize full translated history $A1979F23; store word $FFFF at 0x018914, then branch to ConsumeKeyboardCommand. These are translated key-history bytes, not ASCII.

**Earlier evidence:** This scenario was already observed in an earlier capture without instruction counters. It is not a new R26 execution discovery.

- `$0067D0`–`$0067DC`: **normal_candidate** (2 instructions; high confidence). Condition: The eligible keyboard command service sees the FISH signature. Reason: R19 already observed this authentic request store and its event lifecycle; it is only absent from the 58 R21–R25 coverage-instrumented runs. The branch after the store should be verified by replay rather than inferred from the stopped post-store PC.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$0067CC` → `$0067D0`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Signature comparison gates the request-word store and branch to shared command consumption.
- [docs/native-runtime.md](native-runtime.md): The fish run records the post-store breakpoint at elapsed frame 161; the event is observed complete by frame 225. Completion is a sampled upper bound, not an exact instruction timestamp.
- [runtime/evidence/fish/trace.jsonl](../runtime/evidence/fish/trace.jsonl): Retained R19 raw capture contains the non-mutating post-store observation and subsequent lifecycle samples.
- [docs/native-runtime.json](native-runtime.json): Manifest independently records the request observation, completion interval and capture hashes.

**Follow-up (ordinary_input):** Repeating the already successful FISH request with instruction coverage will close a known replay gap. Restore runtime/checkpoints/human-fight.vasnap and replay runtime/inputs/fish.keys through the emulated keyboard, keeping original hardware input and the command-service gates. The final key-down completes the recognized signature. Attach dispatch coverage without editing RAM or PC.

Observe: dispatch of 0x0067D0 and 0x0067D8; request word 0x018914 becomes $FFFF; request consumption and scheduler event-ID return to zero.

Stop: Stop after request recognition and lifecycle completion, or the existing 4,500-frame bound; retain failures separately.

**Limits:** Previously observed in R19, not newly established by this static audit. A post-store breakpoint proves arrival after the store, not dispatch of the breakpoint instruction itself. Current coverage denominator excludes these earlier uncaptured instruction streams.

### 26. BIRD scenery request store and command consumption — `$0067E8`

**What the player sees:** Typing BIRD requests the bird scenery event through the normal scheduler; it does not draw the event immediately.

**How the data is represented:** Recognize full translated history $B0979320; store word $FFFF at 0x018916, then branch to ConsumeKeyboardCommand. These are translated key-history bytes, not ASCII.

**Earlier evidence:** This scenario was already observed in an earlier capture without instruction counters. It is not a new R26 execution discovery.

- `$0067E8`–`$0067F4`: **normal_candidate** (2 instructions; high confidence). Condition: The eligible keyboard command service sees the BIRD signature. Reason: R19 already observed this authentic request store and its event lifecycle; it is only absent from the 58 R21–R25 coverage-instrumented runs. The branch after the store should be verified by replay rather than inferred from the stopped post-store PC.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$0067E4` → `$0067E8`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Signature comparison gates the request-word store and branch to shared command consumption.
- [docs/native-runtime.md](native-runtime.md): The bird run records the post-store breakpoint at elapsed frame 161; the event is observed complete by frame 845. Completion is a sampled upper bound, not an exact instruction timestamp.
- [runtime/evidence/bird/trace.jsonl](../runtime/evidence/bird/trace.jsonl): Retained R19 raw capture contains the non-mutating post-store observation and subsequent lifecycle samples.
- [docs/native-runtime.json](native-runtime.json): Manifest independently records the request observation, completion interval and capture hashes.

**Follow-up (ordinary_input):** Repeating the already successful BIRD request with instruction coverage will close a known replay gap. Restore runtime/checkpoints/human-fight.vasnap and replay runtime/inputs/bird.keys through the emulated keyboard, keeping original hardware input and the command-service gates. The final key-down completes the recognized signature. Attach dispatch coverage without editing RAM or PC.

Observe: dispatch of 0x0067E8 and 0x0067F0; request word 0x018916 becomes $FFFF; request consumption and scheduler event-ID return to zero.

Stop: Stop after request recognition and lifecycle completion, or the existing 4,500-frame bound; retain failures separately.

**Limits:** Previously observed in R19, not newly established by this static audit. A post-store breakpoint proves arrival after the store, not dispatch of the breakpoint instruction itself. Current coverage denominator excludes these earlier uncaptured instruction streams.

### 27. PERI scenery request store and command consumption — `$006800`

**What the player sees:** Typing PERI requests the periscope scenery event through the normal scheduler; it does not draw the event immediately.

**How the data is represented:** Recognize full translated history $99929397; store word $FFFF at 0x018918, then branch to ConsumeKeyboardCommand. These are translated key-history bytes, not ASCII.

**Earlier evidence:** This scenario was already observed in an earlier capture without instruction counters. It is not a new R26 execution discovery.

- `$006800`–`$00680C`: **normal_candidate** (2 instructions; high confidence). Condition: The eligible keyboard command service sees the PERI signature. Reason: R19 already observed this authentic request store and its event lifecycle; it is only absent from the 58 R21–R25 coverage-instrumented runs. The branch after the store should be verified by replay rather than inferred from the stopped post-store PC.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$0067FC` → `$006800`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Signature comparison gates the request-word store and branch to shared command consumption.
- [docs/native-runtime.md](native-runtime.md): The peri run records the post-store breakpoint at elapsed frame 171; the event is observed complete by frame 505. Completion is a sampled upper bound, not an exact instruction timestamp.
- [runtime/evidence/peri/trace.jsonl](../runtime/evidence/peri/trace.jsonl): Retained R19 raw capture contains the non-mutating post-store observation and subsequent lifecycle samples.
- [docs/native-runtime.json](native-runtime.json): Manifest independently records the request observation, completion interval and capture hashes.

**Follow-up (ordinary_input):** Repeating the already successful PERI request with instruction coverage will close a known replay gap. Restore runtime/checkpoints/human-fight.vasnap and replay runtime/inputs/peri.keys through the emulated keyboard, keeping original hardware input and the command-service gates. Include the final I release: it completes PERI. Attach dispatch coverage without editing RAM or PC.

Observe: dispatch of 0x006800 and 0x006808; request word 0x018918 becomes $FFFF; request consumption and scheduler event-ID return to zero.

Stop: Stop after request recognition and lifecycle completion, or the existing 4,500-frame bound; retain failures separately.

**Limits:** Previously observed in R19, not newly established by this static audit. A post-store breakpoint proves arrival after the store, not dispatch of the breakpoint instruction itself. Current coverage denominator excludes these earlier uncaptured instruction streams.

### 28. AI discards an aged threat through the idle-counter route — `$007088`

**What the player sees:** If reached, the computer stops using the immediate threat-response route and checks its own idle state before choosing initiative.

**How the data is represented:** The selected opponent supplies threat byte $817+slot and a zero-extended hold byte $802+slot; hold>=4 takes this JMP to $7160, unlike the direct initiative gate at $7176.

- `$007088`–`$00708E`: **data_contract_gated** (1 instructions; medium confidence). Condition: Opponent threat is nonzero while its zero-extended pose-hold count is at least four. Reason: The nominal flag streams have no entry combining threat bit $40 and hold bit $08. Forward load refreshes threat before hold increments; move initialization clears hold even though it retains threat. This excludes the simple nominal held-pose explanation, not every out-of-nominal transition.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$007084` → `$007088`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Exact decision chain requires both nonzero threat and a hold count of 4..255.
- [source/ikplus.asm](../source/ikplus.asm): Move setup clears hold; frame load refreshes threat; the human-held-pose path increments hold. Retained threat across setup does not also retain a nonzero hold.
- [docs/fighter-animation-tables.json](fighter-animation-tables.json): Extracted nominal frame flags contain $08/$09 held frames and $40..$46 threat frames, but no flag byte with both bits.
- [docs/ai-runtime-contracts.md](ai-runtime-contracts.md): Existing local fixtures establish the predicate and distinguish idle-threshold routing from direct initiative routing; they do not prove reset reachability.

**Follow-up (static_followup):** A nominal-frame hold/threat invariant explains this gap; aliased move IDs and mode changes require a separate closure check. Enumerate hold/threat writers, human/AI handoffs, pause transitions and out-of-nominal active-move intervals. Track state at AI-call boundaries rather than treating independent byte fixtures as gameplay states.

Observe: whether any normal caller preserves hold>=4 while loading threat; out-of-nominal flag bytes reached by bounded cursor rules; proof or counterexample with an actual producer chain.

Stop: Stop once the nominal invariant and every identified exception are documented; do not launch a blind long gameplay run for this predicate.

**Limits:** Out-of-nominal active moves are already documented in this program, so nominal flag-table exclusion is not a universal reachability proof. Raw high-bit hold bytes compare as 128..255, not negative. No new runtime observation is claimed.

### 29. Special contact shape for attack type two against pose $20 — `$00790A`

**What the player sees:** The same visible target pose can be tested with a different collision shape against this particular attack; this substitution alone does not award a hit.

**How the data is represented:** Target pose $20 maps through $7544+$20=$7564 to shape $17. AttackTypeIndex=2 comes from attack pose $12 at $74B2. The branch substitutes shape $23 before storing it at $835.

- `$00790A`–`$00790E`: **normal_candidate** (1 instructions; medium confidence). Condition: Target shape=$17 and recognized attack type=2, after the ordinary attack-hold and target-hit-state gates. Reason: Both relevant poses occur in nominal move streams, and the substitution is directly gated by those small table indices. Simultaneous valid contact processing remains a proposed ordinary-input test.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$007906` → `$00790A`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Attack recognition writes type 2 for pose $12; target pose $20 supplies shape $17; two comparisons guard the $23 replacement.
- [docs/fighter-animation-tables.json](fighter-animation-tables.json): Nominal move $05 contains pose $20 and move $06 contains attack pose $12; this is table availability, not an observed contact pair.

**Follow-up (ordinary_input):** An ordinary two-human setup can expose the special attack/target contact-shape pairing. Use verified controller mappings to put one fighter into the pose-$12 phase of move $06 while the other holds/reaches pose $20 (move $05, or the corresponding turn-kick sequence). Sweep small start-time and separation offsets from a fixed unmodified checkpoint; preserve the snapshot hold gate.

Observe: attacker/target slots, poses and hold snapshot; AttackTypeIndex=2 and target pre-substitution shape=$17; dispatch $790A and stored $835=$23; subsequent lane/contact result, recorded separately from substitution.

Stop: Stop after the substitution and its following contact result are captured, or after the predeclared phase/separation sweep.

**Limits:** Move IDs, visible pose IDs, attack types and contact-shape IDs are four distinct domains. The source tables establish eligibility, not the success of a planned controller script.

### 30. Geometry-seven alternative for target contact shape $13 — `$00793A`

**What the player sees:** A target in the relevant pose may use shape zero in one relative facing/position arrangement.

**How the data is represented:** Target pose $1A maps to shape $13 at $755E. Geometry byte $68C contains relative signed-byte X ordering and two facing bits. Geometry zero already reaches the clear at $7942; this gap tests the nonzero geometry against seven.

- `$00793A`–`$007942`: **normal_candidate** (2 instructions; medium confidence). Condition: TargetContactShapeIndex=$13 and FighterPairGeometry!=0; the local compare distinguishes geometry7 from 1..6. Reason: Shape $13 is a nominal target-pose mapping, and normalized binary facings produce geometry0..7. The gap is the second geometry branch, not the already-covered clear instruction at $7942.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$007936` → `$00793A`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Shape-$13 gate precedes the zero shortcut and geometry-seven test.
- [source/ikplus.asm](../source/ikplus.asm): Geometry is derived from byte-wrapped reference X and facing bits rather than an arbitrary direction enumeration.
- [docs/fighter-animation-tables.json](fighter-animation-tables.json): Move $0A supplies target pose $1A during release/retraction; the pose is not a held frame.

**Follow-up (ordinary_input):** A phase-controlled release of the target's move can encounter nonzero geometry, including seven, during contact scanning. From an ordinary two-human checkpoint, time a recognized attack while the target retracts move $0A through pose $1A. Vary separation and both facings. Capture both a geometry-seven case and a nonzero non-seven case if found.

Observe: target pose=$1A and shape=$13; $68C before $793A; branch outcome at $793E; whether $7942 clears the shape and whether a later lane actually contacts.

Stop: Stop after the two branch outcomes or a bounded input-phase/facing sweep; keep absence as a bounded negative result.

**Limits:** Reaching the geometry branch does not establish a successful attack. No independent arbitrary-state geometry fixture counts as gameplay evidence.

### 31. Seven-point saturation after a two-point award — `$007CFC`

**What the player sees:** The six pip cells can all be filled while the stored round-point count is seven.

**How the data is represented:** PendingRoundPointIncrement at $842 is added modulo256 to a binary point byte. Signed results7..127 are replaced by7; high-bit results are not clamped by this instruction.

- `$007CFC`–`$007D02`: **normal_candidate** (1 instructions; high confidence). Condition: The just-added round-point byte compares signed >=7. Reason: An ordinary two-point hit from five points can produce seven before the next round-termination check. The accepted-hit path supplies increments1 or2 and calls the pip updater.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$007CFA` → `$007CFC`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Accepted hit classes produce increments1/2; wrapped addition and signed compare gate the saturation store.
- [source/ikplus.asm](../source/ikplus.asm): Round continuation is checked before this iteration's contacts, leaving a terminal contact able to increase a five-point total.

**Follow-up (ordinary_input):** A five-point fighter receiving a class-two hit award will dispatch the saturation store. Use ordinary attacks to obtain five round points in a preserved checkpoint, then land a verified class-two contact. Observe the pending increment and score update; do not assign the point byte directly.

Observe: round points before hit=5; pending increment=2; dispatch $7CFC and stored points=7; six filled cells and subsequent round exit.

Stop: Stop after the saturation store and round result, or after a bounded attack-timing sweep.

**Limits:** The display still has six pip cells. The numeric guard includes arbitrary signed-positive totals beyond ordinary play; they are not the proposed experiment.

### 32. German scene-message width selection — `$007E86`

**What the player sees:** A newly selected German scene announcement receives its German-specific panel width.

**How the data is represented:** UseGermanText is a word; nonzero selects GermanSceneMessageWidths at $1B844. Changed nonnegative message IDs below40 index one byte, then add2 modulo256.

- `$007E86`–`$007E8C`: **normal_candidate** (1 instructions; high confidence). Condition: An eligible changed scene ID is processed while UseGermanText!=0. Reason: The ordinary GERM signature writes the language word at $6888. The same-ID shortcut bypasses this width selection, so a new or changed announcement is required.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$007E82` → `$007E86`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Language store and changed-ID gates lead to a table-specific width, rather than the Help auxiliary path.

**Follow-up (ordinary_input):** GERM followed by ordinary result/failure announcements will exercise German scene widths. Enter GERM through the emulated keyboard, verify its word store, and continue to an ordinary round-result or high-score failure message with a changed scene ID. Use the same campaign for German streams, ranked names and ignored glyphs.

Observe: UseGermanText=1; old/new message IDs; A0=$1B844 at $7E86; stored width equals selected byte+2.

Stop: Stop after width selection and the completed corresponding scene-message render, or one bounded round/end-of-game progression.

**Limits:** R21's GERM/Help capture observed an auxiliary-text consumer, not these scene/high-score consumers. This audit proposes ordinary-input replay and adds no runtime coverage.

### 33. Fixed speaker position conditional on pause mode — `$007F56`

**What the player sees:** If this placement routine is called in mode6, the figure is fixed at column34 instead of being fitted between fighters.

**How the data is represented:** Exact GameMode byte6 causes MessageSpeakerColumn=$22 and jumps to common text-left placement at $8146.

- `$007F56`–`$007F62`: **data_contract_gated** (2 instructions; medium confidence). Condition: ChooseMessageSpeakerColumn must be entered while GameMode=6, after a new nonvisible scene message selects it. Reason: The mode predicate is easy to satisfy in isolation, but the reviewed pause loop draws through $64C8 and never calls UpdateSceneMessage. Ordinary pausing alone therefore does not establish this call/mode combination.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$007F52` → `$007F56`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The only reviewed placement call requires a nonvisible changed message; mode6 selects fixed column34.
- [source/ikplus.asm](../source/ikplus.asm): Normal pause entry writes mode6, but the pause draw/exit flow does not itself call scene placement.

**Follow-up (static_followup):** The fixed pause-mode placement is gated out by the currently established scene-message callers. Audit call/mode combinations for UpdateSceneMessage and its hold-loop callers, including interrupt-mediated mode stores. Establish a genuine caller chain in mode6 before designing any key replay.

Observe: caller at $7EAA; mode producers between call and placement; message visibility and changed-ID state.

Stop: Stop after each established caller's possible mode states are bounded; retain uncertainty for unresolved computed entry.

**Limits:** This is not residual_no_entry: there is an ordinary direct caller to the containing routine. A forced PC or mode-byte fixture would demonstrate local semantics only.

### 34. Speaker correction when every free interval is narrower than six cells — `$0080D6`

**What the player sees:** A crowded scene can place the message figure at an adjusted gap edge rather than center it in a wide free interval.

**How the data is represented:** The40-byte occupancy map $904 contains zero/free or fighter slot+1. $87F/$880 hold the first longest free run's byte start/length. The correction checks neighboring cells for value>=3, adjusts start with byte arithmetic, enforces signed start<34, then clears length.

- `$0080D6`–`$008132`: **normal_candidate** (23 instructions; medium confidence). Condition: A new nonvisible message outside mode6 invokes placement, and the longest recorded free run is0..5 cells. Reason: The ordinary pose-span/X/facing producer can construct a narrow gap in a bounded static model. The loop contains unchecked neighboring-cell reads and repeated byte adjustments; entry feasibility is not a claim of termination for every raw state.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$0080D2` → `$0080D6`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Fighter positions, pose edge spans and facings construct three occupied intervals; slot2 has additional edge corrections.
- [source/ikplus.asm](../source/ikplus.asm): The scan retains the first strictly longest free interval and takes the correction only below length6.
- [source/ikplus.asm](../source/ikplus.asm): Left negative index is skipped before loading; right-neighbor indexing has no complete0..39 bound. Adjustments retry without a local iteration cap, then clear length.
- [docs/fighter-animation-tables.json](fighter-animation-tables.json): Pose32 has edge span36. Static values X=[24,84,132], poses=[32,32,32], facings=[0,0,0] produce occupied [2,12),[17,27),[29,39), with first longest free run start17,length5. This is a table-derived planning witness, not a gameplay observation.

**Follow-up (ordinary_input):** A genuine result/announcement frame with sufficiently spread, wide poses can enter the narrow-gap correction. Use ordinary two-human movement and attack timing to collect unmodified checkpoints with wide occupied spans; trigger or wait for a new scene announcement. Select only states whose freshly computed occupancy map has maximum gap<6. Instrument instruction dispatch and non-mutating reads around placement, including loop iteration count.

Observe: 40 occupancy bytes and their X/pose/facing producers; $87F/$880 on entry and after each correction; actual neighbor indices including any index>=40; dispatch of the correction branches and eventual $8132 return path; final speaker and text columns.

Stop: Stop on a completed narrow-gap placement; bound each attempted correction to512 observed iterations and the overall input sweep to a declared finite set. A nonreturn is evidence to preserve, not a reason to edit state.

**Limits:** The static witness is not asserted to co-occur with a naturally selected scene message. Reachability of one correction branch does not cover all23 instructions. Byte arithmetic, signed comparisons and slot2-specific corrections must be preserved.

### 35. Scene interpreter rejection of an out-of-range cached message ID — `$008A42`

**What the player sees:** An explicitly out-of-range cached message would restore a small panel area instead of decoding its stream.

**How the data is represented:** PreviousSceneMessageId is zero-extended to D0.W; values40..255 set SceneMessageWidth=3, restore both buffers, and return.

- `$008A42`–`$008A54`: **data_contract_gated** (3 instructions; high confidence). Condition: InterpretSceneMessage is entered with cached ID>=40. Reason: Reviewed ordinary selectors choose0..39 or suppression. Changed invalid IDs are rejected by UpdateSceneMessage before the interpreter; its same-ID shortcut means arbitrary cached invalid IDs cannot be dismissed solely from that earlier range check.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$008A3E` → `$008A42`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Two distinct checks and the unchanged-ID bypass establish the exact cached-state condition.
- [docs/text-scripts.json](text-scripts.json): The scene catalog lists accepted IDs without selectors and physically stored rejected IDs40/41; table presence is not evidence of ordinary selection.

**Follow-up (static_followup):** The ordinary selector/cache invariant excludes this defensive interpreter path. Check every cache/request writer and caller against the decoded selector tables. If a synthetic invalid-ID contract test is added later, isolate it from gameplay coverage and account for panel/speaker accesses before and after the interpreter.

Observe: all writes to $691/$692; range of indirect result/demo selectors; whether cached equality can arise at an invalid ordinary ID.

Stop: Stop after the bounded writer/selector audit or a concrete producer counterexample.

**Limits:** The earlier changed-ID check is not a universal bound on the whole rendering pipeline. No claim that arbitrary invalid-ID entry is safe.

### 36. German scene stream-pointer selection — `$008A92`

**What the player sees:** The announcement text is decoded from the German scene-message stream.

**How the data is represented:** UseGermanText!=0 selects the longword pointer table at $1B86E; accepted cached ID0..39 is multiplied by4 in a byte and fetched through D2.W.

- `$008A92`–`$008A98`: **normal_candidate** (1 instructions; high confidence). Condition: A scene interpreter call with ID<40 follows an ordinary GERM selection. Reason: The existing language command supplies this predicate; the missing observation is a scene interpreter call while German remains enabled, not a new localization mechanism.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$008A8E` → `$008A92`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Ordinary language store feeds the gated pointer-table choice.

**Follow-up (ordinary_input):** GERM plus an ordinary scene announcement exercises the German stream pointer. Reuse the German scene/result/high-score campaign; verify the request-store and selected cached scene ID before interpreter entry.

Observe: dispatch $8A92; A0=$1B86E; A4 equals that ID's catalogued German stream; stream terminates normally.

Stop: Stop after a completed scene interpreter call or the bounded campaign limit.

**Limits:** R21's GERM/Help capture observed an auxiliary-text consumer, not these scene/high-score consumers. This audit proposes ordinary-input replay and adds no runtime coverage.

### 37. German ranked-fighter name substitution — `$008B20`

**What the player sees:** German announcements name the fighter occupying the referenced result rank, using that fighter's temporary text color.

**How the data is represented:** Tokens$0A..$0C resolve through FighterStandings to a slot, then shared name-length/offset/color tables. UseGermanText selects name bytes at $1BA0A, while the surrounding message color is saved/restored.

- `$008B20`–`$008B26`: **normal_candidate** (1 instructions; high confidence). Condition: A German scene stream emits at least one ranked-name token. Reason: German result messages and high-score failure/qualification messages contain these tokens; literal-only messages will not cover this consumer.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$008B1C` → `$008B20`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Rank-to-slot/name offset and temporary color are established before the language-specific name load.
- [docs/text-scripts.md](text-scripts.md): German IDs8,18,19 have ranked-name substitutions.

**Follow-up (ordinary_input):** A German round-result or high-score announcement can cover the name consumer with a real standings permutation. Continue the German campaign until a catalogued message with $0A/$0B/$0C appears; record rank mapping, slot and emitted name instead of assuming the name token directly denotes a player slot.

Observe: rank token and standings bytes; name offset/length/color; dispatch $8B20 and A0=$1BA0A; restored outer message color.

Stop: Stop after one complete name substitution and surrounding message return.

**Limits:** R21's GERM/Help capture observed an auxiliary-text consumer, not these scene/high-score consumers. This audit proposes ordinary-input replay and adds no runtime coverage.

### 38. Mixed ignored-token test and unused normal-height command — `$008BFC`

**What the player sees:** Some German source glyph bytes are silently skipped; a separate $9E control would turn off doubled text if such a token were supplied.

**How the data is represented:** The two leading instructions compare an otherwise unhandled byte with$9E. A mismatch consumes it unchanged. Equality clears double-height and, only at stream offset0, restores the saved line. The cursor's separate $80 bound lies outside this gap.

- `$008BFC`–`$008C04`: **normal_candidate** (2 instructions; high confidence). Condition: An ordinary stream contains a byte not handled by blank/name/literal/$9A/$9B/$9C/$9D paths. Reason: Catalogued German scene bytes$5F and$21 reach this comparison and take its mismatch branch; treating the whole region as an unused$9E handler would misclassify these instructions.
- `$008C04`–`$008C1A`: **data_contract_gated** (5 instructions; high confidence). Condition: The decoded byte is exactly$9E; offset0 additionally reaches saved-line restoration. Reason: The extracted scene streams contain no$9E. Every extracted stream reaches$9B by57 bytes at most, so the offset128 escape also is not an ordinary-content completion mechanism.

**Incoming references from outside the original region:**

- direct: `$008BC2` → `$008BFC`.
- sequential: none in the audited inventory.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Actual control-flow split at$8C04 separates ignored-token handling from the$9E-specific state changes.
- [docs/text-scripts.json](text-scripts.json): German messages8,19,20 contain ignored$5F; German message12 contains ignored$21. The catalog reports zero normal-height command occurrences.
- [docs/text-scripts.md](text-scripts.md): Stream end/bounds analysis records maximum extracted length57 including$9B and no$9E token.

**Follow-up (ordinary_input):** A German failure/result message can cover$8BFC/$8C00 without ever executing the$9E handler. Use GERM and an ordinary result or nonqualifying-score message containing catalogued$5F/$21. Record token fetch and skip. Leave$8C04..$8C1A outside the gameplay target; any later$9E fixture must be explicitly synthetic.

Observe: actual fetched byte and stream address; dispatch$8BFC/$8C00; unchanged column/height on ignored byte; absence of$9E-handler dispatch in the same stream.

Stop: Stop at the message's normal$9B return; do not extend the stream or edit its bytes to close coverage.

**Limits:** Mixed-purpose region deliberately partitioned at instruction$8C04. German umlaut bytes are not rendered by this scene literal path; the separate small-font path has different bounds. An offset128 or$9E synthetic test would establish local behavior only.

### 39. Residual collision-mask display wrappers and four-plane copier — `$00973E`

**What the player sees:** Explicit entry could display a full-width palette-index 0/15 mask band; normal bonus mask capture does not by itself display it.

**How the data is represented:** Two word-enabled wrappers take the fighter/secondary mask pointers, skip4480 bytes to source row112, and copy80 rows into fixed framebuffer destinations. The helper expands each source word into all four planes40 bytes apart.

- `$00973E`–`$009764`: **residual_no_entry** (8 instructions; high confidence). Condition: Requires an established entry to the fighter-mask display wrapper; its enable word must then be nonzero. Reason: R23's bounded entry audit found no external call/vector/computed target to this wrapper; prior code ends in RTS.
- `$009764`–`$00978A`: **residual_no_entry** (8 instructions; high confidence). Condition: Requires an entry to the secondary-mask wrapper and nonzero enable word. Reason: This is a second callable-shaped wrapper, not fallthrough from the first wrapper's RTS. Normal secondary mask capture satisfies only its local flag gate.
- `$00978A`–`$0097B0`: **residual_no_entry** (11 instructions; high confidence). Condition: Requires one of the residual wrapper calls or another newly established entry. Reason: The two known JSRs are internal to this island. Internal loop edges and helper calls do not establish an ordinary gameplay entry.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: none in the audited inventory.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): First wrapper follows an RTS and copies an80-row mask band only when its word enable is nonzero.
- [source/ikplus.asm](../source/ikplus.asm): Second wrapper uses the secondary mask and separate destination.
- [source/ikplus.asm](../source/ikplus.asm): The shared helper copies20 words per row to four planes and uses raw DBF counts supplied by wrappers.
- [docs/mask-reachability.json](mask-reachability.json): R23 records the whole-island direct/computed/vector entry audit rather than promoting capture-enable state to a display trigger.

**Follow-up (static_followup):** The known reference-image graph still has no external entry into this diagnostic-style display island. Reconcile the existing R23 mask-entry report with R26's whole-image edge inventory. If no new external edge is found, retain the local display contract and defer runtime work; do not invent a debug hotkey.

Observe: external versus internal incoming edges to all three parts; separate capture-flag producers; any newly established vector or computed entry.

Stop: Stop after reconciliation; no ordinary-input search is justified without an entry lead.

**Limits:** Bounded no-entry conclusion, not universal dead-code proof. The secondary mask also represents bomb-kick data in mode7. A forced-entry demonstration would be synthetic and not added to normal-play coverage.

### 40. Forward pose clamp excluded by the unchanged byte-indexed data window — `$009A8E`

**What the player sees:** If entered, the selected pose is replaced by empty pose$57 before drawing.

**How the data is represented:** The preceding signed-byte BLE allows0..$57 and$80..$FF; only values$58..$7F fall through. With a zero high index byte, any cursor0..255 fetches within$9E34..$9F34.

- `$009A8E`–`$009A92`: **data_contract_gated** (1 instructions; high confidence). Condition: Fetched pose byte is$58..$7F. Reason: All243 nominal pose bytes are0..69; padding iszero. The twelve extra bytes in the full byte-cursor window are X deltas0,0,1,2,1,1,0,1,6,$FF,1,$FB. None takes this signed clamp, even if the cursor is outside nominal243 entries.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$009A8A` → `$009A8E`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Ordinary animation entry clears D1.W; the byte cursor and signed comparison define the fetch/clamp predicate.
- [source/ikplus.asm](../source/ikplus.asm): The declared pose stream, padding and first12 following delta bytes cover the complete zero-high-byte index envelope.
- [docs/fighter-animation-tables.json](fighter-animation-tables.json): Nominal frame-table extraction records243 used poses and244 allocated entries.

**Follow-up (static_followup):** An exhaustive256-byte unchanged-image fetch check certifies that this clamp has no satisfying value under the ordinary index-width precondition. Record the256 fetched bytes, exact signed compare, and index-high-byte precondition in the static analyzer; audit any alternative direct caller that could supply nonzero D1 bits8..15.

Observe: absence of fetched values$58..$7F; D1.W high-byte initialization on each established entry; any writer to the pose/delta data window.

Stop: Stop after the finite data-window and caller-width audit; do not alter a pose byte merely to gain gameplay coverage.

**Limits:** Direct entry with a dirty index high byte or modified stream data is outside this bounded result. High-bit bytes are not clamped by signed BLE. This is not a universal statement about arbitrary machine states.

### 41. Select fighter-one total as the high-score candidate — `$00A15A`

**What the player sees:** An eliminated second human can qualify with that fighter's own score rather than fighter zero's total.

**How the data is represented:** Nonzero ThirdPlaceFighterSlot selects byte offset3 in FighterTotalScoresBcd; zero uses offset0. InitialsPlayerSlot selects the controller separately.

- `$00A15A`–`$00A15E`: **normal_candidate** (1 instructions; high confidence). Condition: Candidate processing has nonnegative InitialsPlayerSlot and ThirdPlaceFighterSlot!=0. Reason: Ordinary match-over preparation copies the eliminated slot into InitialsPlayerSlot. Two-human play can supply slot1; the source intentionally selects offset3 for every nonzero slot rather than multiplying arbitrary IDs.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$00A156` → `$00A15A`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Match-over controller selection and candidate score-source selection are distinct accesses.

**Follow-up (ordinary_input):** Eliminating human slot1 in a two-human session will exercise the alternate score-source offset. Start two humans normally, keep slot1 active with ordinary movement, and let that human be eliminated with a recorded total. Follow the real match-over path into high-score processing.

Observe: $697 and$85A at match-over; dispatch$A15A; candidate high/low bytes equal fighter-one total bytes3/4; controller port used if qualification proceeds.

Stop: Stop after candidate copy and qualification decision, or a bounded match progression.

**Limits:** No claim that arbitrary slot2 or invalid slot values are meaningful candidates. Score source and initials controller must not be conflated.

### 42. Complete the nonqualification presentation and enter the common browser — `$00A1C8`

**What the player sees:** The game advises more practice after a rejected or zero-sum candidate, then shows the sorted high-score list.

**How the data is represented:** Write scene ID$14 and hold150 VBlanks, call the frame-hold renderer, then jump to the common51-row sort/browser. Human flags and inactive markers are processed immediately before this range.

- `$00A1C8`–`$00A1DE`: **normal_candidate** (4 instructions; high confidence). Condition: The qualification-failure tail returns from its two inactive-marker painters. Reason: A zero byte-sum or candidate no better than row49 reaches the failure tail. The missing suffix should not be interpreted as a separate rare mode; the existing covered prefix may simply not have been followed through its return and timed display.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$00A1C4` → `$00A1C8`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Two qualification gates converge on the common tail; it sets practice-message ID20 and eventually sorts all51 rows.
- [docs/highscore-contracts.md](highscore-contracts.md): The byte-sum gate is addition modulo256, not OR. The high-score contract separately documents exceptional nonzero BCD sums; they are not needed for the easy low-score replay.

**Follow-up (ordinary_input):** A low-scoring active human's ordinary elimination can complete the already identified failure path. Use an unmodified session where an active human loses with a score below the current last visible row; keep normal movement to distinguish elimination from inactivity removal. Continue beyond inactive-marker calls and the complete scene hold into the browser.

Observe: candidate bytes and failure predicate; $A1C8..$A1D8 dispatch; scene ID20 and hold countdown; arrival at common sort/browser without initials entry.

Stop: Stop after the browser's first published frame or a bounded post-elimination timeout.

**Limits:** A short capture ending inside a called painter or hold does not show that its suffix is unreachable. The extreme nonzero byte-sum anomalies remain separate static cases.

### 43. Fallback when the sorted candidate marker cannot be found — `$00A1FC`

**What the player sees:** If taken, the game would display the did-not-qualify message even after entering the qualifying-sort branch.

**How the data is represented:** Visible marker bytes0..49 are cleared, workspace row50 is marked1, and the six-array sort moves the marker with its score. This JMP is reached only if the post-sort scan finds no marker among visible rows.

- `$00A1FC`–`$00A202`: **data_contract_gated** (1 instructions; high confidence). Condition: After a qualifying sort, all50 visible candidate-marker bytes arezero. Reason: Under the reviewed intact-array contract, qualification requires candidate>old row49, so the candidate beats at least one of50 visible rows and cannot finish at row50. Stable paired score/marker swaps therefore place the sole marker in rows0..49. This guard needs an invariant violation or an unreviewed writer.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$00A1FA` → `$00A1FC`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Marker clearing/creation, strict qualification and scan extent together establish the bounded impossibility argument.
- [docs/highscore-contracts.md](highscore-contracts.md): Existing sort contract carries all six row fields together over51 rows; equal scores retain order.

**Follow-up (static_followup):** The sole-marker and strict-qualification invariant excludes this fallback on intact normal tables. Check marker writers and all six swap arrays, then prove that candidate>at least one existing row implies final marker row<=49. Separate corrupt/mutated-array fixtures from normal-input evidence.

Observe: row50 marker creation and visible-row clearing; marker conservation through every swap; strict score inequality at the qualifying branch; any asynchronous marker/score writer.

Stop: Stop after invariant validation or a concrete writer counterexample; avoid blind score grinding.

**Limits:** The proof assumes the reviewed arrays are not changed between comparison, sort and scan. A synthetic missing marker only tests this fallback's local behavior.

### 44. Bottom-of-table candidate viewport — `$00A220`

**What the player sees:** A new qualifier near the bottom of the list appears in a window anchored at rank46; the insertion workspace is not drawn.

**How the data is represented:** Candidate absolute row45..49 selects first-visible row45 and visible selection=candidateRow-45. Only five rankings remain; row50 is reserved workspace.

- `$00A220`–`$00A22C`: **normal_candidate** (3 instructions; high confidence). Condition: The located candidate marker is at zero-based sorted row45..49. Reason: Ordinary scores just above the minimum can qualify in these rows. With cold defaults, candidate5,200..5,600 points provides a practical targeted range; exact row depends on ties and retained table history.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$00A21C` → `$00A220`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Two viewport thresholds distinguish top rows, general rows and the five-row bottom window.
- [docs/highscore-contracts.md](highscore-contracts.md): Cold defaults and strict/stable qualification include a5,200-point candidate at row49.

**Follow-up (ordinary_input):** A normally earned low qualifying score can exercise the clamped bottom viewport. Restore a checkpoint whose unmodified high-score table is recorded. Earn5,200..5,600 points against cold defaults, then let the active human be eliminated. Use the actual current threshold if table history differs.

Observe: pre-sort candidate and table snapshot; marker row45..49; first-visible row45 and selected row0..4; rendered five valid rankings, never workspace50; normal initials acceptance.

Stop: Stop after the viewport stores and one rendered selection frame, or the bounded score/round campaign.

**Limits:** The numeric score range is conditional on unchanged cold-default rows. Candidate absolute row and highlighted visible-row index are distinct bytes.

### 45. Random high-score draw order with fighter two over the text — `$00A4B2`

**What the player sees:** Fighter two can overlap score rows rather than being covered by them.

**How the data is represented:** A random byte masked with1 is stored in HighScoreFighter2OverRows at$82A on browser initialization. Nonzero selects rows, fighter2, shadow filtering, frame publication, return.

- `$00A4B2`–`$00A4D0`: **normal_candidate** (6 instructions; high confidence). Condition: High-score browser initialization stores random low bit1 at$82A. Reason: The normal browser producer at$A362..$A36A supplies this bit; repeated entries can choose the other draw order. One sampled random bit is not an established probability distribution.

**Incoming references from outside the original region:**

- direct: `$00A490` → `$00A4B2`.
- sequential: none in the audited inventory.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Ordinary random producer controls the complete alternative draw-order suffix.

**Follow-up (ordinary_input):** A naturally selected browser bit1 will cover the alternate draw-order path. Enter the high-score browser through normal presentation/game-over paths at several controlled input timings or naturally different checkpoints. Observe the retail random result and$82A without reseeding or writing them.

Observe: random result at$A362 and stored low bit; dispatch$A4B2 through$A4CE; ordered row/fighter/shadow/publish calls; captured overlap frame when geometry makes the order visible.

Stop: Stop after one complete bit1 frame and its bit0 comparison, or a declared finite number of browser entries.

**Limits:** A draw-order branch can execute without a visibly overlapping fighter in that frame. Changing the random cursor directly would be a synthetic intervention, not the proposed test.

### 46. German high-score heading bytes — `$00AB6E`

**What the player sees:** The high-score list uses German column headings.

**How the data is represented:** UseGermanText!=0 selects the28-byte heading payload at$1BA22. The painter visits27 positions, skips$40 blanks and converts other bytes to small-font indices.

- `$00AB6E`–`$00AB74`: **normal_candidate** (1 instructions; high confidence). Condition: The high-score row painter runs while German remains selected. Reason: The ordinary GERM command sets the flag, and DrawVisibleHighScoreRows calls the heading painter; no additional language or mode gate exists here.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$00AB6A` → `$00AB6E`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The current-buffer high-score draw calls headings; the language choice affects bytes, not column count or font grammar.

**Follow-up (ordinary_input):** A German game-over/browser session exercises headings together with the scene-name and ignored-glyph campaign. Retain the authentic GERM selection through ordinary high-score browser entry. Record flag state before the first heading draw instead of assuming it survives a reset path.

Observe: dispatch$AB6E and A0=$1BA22; 27 visited heading indices; small-font rendering and retained blank columns.

Stop: Stop after one complete German high-score frame.

**Limits:** R21's GERM/Help capture observed an auxiliary-text consumer, not these scene/high-score consumers. This audit proposes ordinary-input replay and adds no runtime coverage.

### 47. Extra vertical damping requires an unproduced flag bit — `$00BDA6`

**What the player sees:** If admitted, this call reduces the next upward bounce before the separate alternating or one-shot damping rules run. It is not the ordinary first-contact damping call, which is reached elsewhere.

**How the data is represented:** The selected object's byte at BonusObjectFlags is tested with mask $08 after floor reflection. HalveBonusVelocityY operates on the separate signed-8.8 integer and fractional velocity arrays, using ASR.B and ROXR.B.

- `$00BDA6`–`$00BDAC`: **data_contract_gated** (1 instructions; high confidence). Condition: Floor reflection has completed and the selected, valid object's flags contain bit 3 ($08). Reason: The reviewed normal assignments {0,1,$13,$31} and transformations OR $10/$30 and AND $EF never introduce $08. R24's overapproximated flag closure, although presented for horizontal damping, also has every member's bit 3 clear. This is a bounded writer-domain exclusion, not merely an unvisited call.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$00BDA2` → `$00BDA6`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The floor path reflects the integer coordinate, negates Y velocity, reloads the object index, tests $08, and conditionally calls the signed halver. The different calls at $BDCA/$BE2A are not this optional flag-3 route.
- [docs/late-bomb-runtime.md](late-bomb-runtime.md): The reviewed assignment/OR/AND closure is $00,$01,$03,$10,$11,$13,$20,$21,$23,$30,$31,$33. Checking $08 against those members independently excludes this additional vertical damping option under the same assumptions.

**Follow-up (static_followup):** Only a newly identified flag writer, invalid index, alias, or external rewrite can admit this call outside the reviewed ordinary flag domain. Extend the flag-producer audit only if a new writer or aliased slot is found; explicitly track bit $08 as well as $04. Do not spend ordinary survival replays attempting to manufacture an absent flag.

Observe: All stores that can affect the selected flags byte; Whether a reachable producer sets $08 before the $BD9E test.

Stop: Retain the bounded exclusion if the writer inventory and valid-slot assumptions remain unchanged; synthetic flag injection is not ordinary coverage.

**Limits:** Assumes valid initialized object slots and the reviewed flag writers; unknown indirect aliases are not globally excluded. No instruction execution was added by this review.

### 48. Horizontal bounce damping requires flag $04 — `$00BE50`

**What the player sees:** If admitted, a floor bounce would also reduce sideways speed. Ordinary observed bomb kicks retain their horizontal speed through the audited floor path.

**How the data is represented:** The shared object flags byte uses bit 2 ($04) as an optional horizontal-damping switch. This call halves the signed split X velocity, then jumps to ordinary X integration.

- `$00BE50`–`$00BE5C`: **data_contract_gated** (2 instructions; high confidence). Condition: The shared physics service takes floor reflection and the post-vertical-damping flags retain bit $04. Reason: The direct mask test is $BE48/$BE4C. The bounded R24 closure of the ordinary spawn/contact/kick/retire/OR/AND writers contains no value with $04, so longer unchanged ordinary bomb or ball runs do not supply this option.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$00BE4C` → `$00BE50`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The mask-$04 branch skips both the halving call and its explicit jump; the target helper is not selected by time, collision-mask shape, or an X-speed threshold.
- [docs/late-bomb-runtime.md](late-bomb-runtime.md): R24 gives the complete reviewed flag-value closure and its valid-slot/no-outside-writer qualifications; bit 2 is clear in every member.

**Follow-up (static_followup):** A contrary ordinary execution would require a missing flags producer or violated slot/alias assumption, rather than simply more time in a bonus round. Review any newly discovered writes to BonusObjectFlags before scheduling runtime work. If none expands the closure, retain the contract and leave the route outside ordinary replay targets.

Observe: Selected slot and exact flag producer; Whether $04 can survive to $BE48.

Stop: Stop once the closed flag domain is re-established; injected flags must remain an explicitly synthetic test.

**Limits:** The exclusion is conditional on the reviewed initialized-slot writer domain, not a universal dead-code statement. The R21–R25 absence does not itself prove the flag invariant; the static closure is the evidence.

### 49. Signed split X-velocity halver has a gated caller — `$00BF20`

**What the player sees:** This helper would slow horizontal travel if invoked; its absence does not leave the arithmetic interpretation unresolved.

**How the data is represented:** D1 indexes X-velocity integer bytes at $6F7 and fractional bytes at $701. ASR.B shifts the signed high byte, then ROXR.B moves its low bit through X into the fractional high bit. The combined 16-bit result is an arithmetic right shift, including rounding negative odd values downward.

- `$00BF20`–`$00BF3E`: **data_contract_gated** (9 instructions; high confidence). Condition: An actual call reaches this entry with the selected object index in D1; the established direct caller is the flag-$04 floor path at $BE50. Reason: There is a decoded caller, so this is not an isolated residual entry. That caller's required flag is excluded by the bounded normal flag closure. The helper itself has no additional conditional gate.

**Incoming references from outside the original region:**

- direct: `$00BE50` → `$00BF20`.
- sequential: none in the audited inventory.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The caller tests $04. The helper loads, shifts, and stores the two separated bytes before RTS; it preserves D1 and uses D0/A0 as working registers.
- [docs/ball-bonus-contracts.md](ball-bonus-contracts.md): The existing arithmetic model checks all 65,536 combined input values; raw $FFFD halves to $FFFE, not toward-zero $FFFF. Those model checks are not native entries.
- [docs/late-bomb-runtime.md](late-bomb-runtime.md): R24 ties the missing native call to the specific bit-$04 gate and enumerates the reviewed producer closure.

**Follow-up (defer):** The exact arithmetic is already characterized; genuine entry needs new producer or call-graph evidence. Retain the exhaustive arithmetic contract. Reopen runtime work only when a valid ordinary caller or flag producer is demonstrated; do not count calling the helper directly as gameplay.

Observe: A new authenticated incoming call or a valid $04 producer.

Stop: Defer while the only established caller remains the excluded $BE50 path.

**Limits:** Exhaustive helper arithmetic does not establish an actual game invocation. The incoming-reference and flag conclusions are bounded by the decoded unchanged-code inventory.

### 50. Residual hexadecimal HUD writers, not a discovered debug mode — `$00C538`

**What the player sees:** If called with valid HUD state, these entries paint eight, four, or two uppercase hexadecimal digits into both fixed framebuffers, including leading zeroes. No ordinary screen or key command invoking them has been established.

**How the data is represented:** D0 carries a 32-, 16-, or 8-bit bit pattern and D1.W is the HUD character-cell cursor. The wrappers preserve D0/D2 and advance D1 by the digit count. Nibbles 10..15 gain seven to select font indices 17..22; they are not packed-BCD score formatting.

- `$00C538`–`$00C5A4`: **residual_no_entry** (32 instructions; high confidence). Condition: An external entry to one of the nested printers would be needed; all established calls into this interval come from its own wrappers. Reason: R6 establishes the instruction boundaries, four internal wrapper calls, preceding padding/data, and terminating RTSs. No external direct or stored-pointer entry has been established in the audited reference image.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: none in the audited inventory.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): SWAP and word-byte rotations visit high portions first. The byte printer makes the two calls to DrawHudGlyphBothBuffers. The block ends at RTS before the bomb-spawn interval table at $C5A4.
- [docs/residual-print.md](residual-print.md): The dedicated audit records exact contracts, internal references and the absence of an established external entry without claiming universal unreachability.

**Follow-up (defer):** The semantics are useful as documentation but a runtime gameplay probe has no supported trigger. Reopen only on concrete evidence of a new code-pointer consumer or an external transfer to this interval. A direct synthetic call could test glyph output but is not evidence for a hidden retail debugger.

Observe: Origin and use of any newly identified entry address.

Stop: Keep deferred while only the four internal wrapper calls are established.

**Limits:** No universal exclusion of arbitrary computed or patched transfers is claimed. The output description is conditional on invocation, not a claimed observed game display.

### 51. Per-voice bypass return needs a nonzero state word — `$00D310`

**What the player sees:** A bypassed voice would stop advancing its music state during that call; this return does not itself stop existing audio DMA or set volume to zero.

**How the data is represented:** The first word of each 62-byte record is tested before duration, sample phase, envelopes or register writes. All four loaded bypass words are zero at $D5D4/$D612/$D650/$D68E.

- `$00D310`–`$00D312`: **data_contract_gated** (1 instructions; high confidence). Condition: StepMusicChannel receives a valid voice base in A0 whose word at offset zero is nonzero. Reason: The four established callers select the four loaded zero-valued records. The decoded music player contains no store to their bypass words; normal music enable/volume/FAST controls do not create such a store. This excludes the return under the audited state-producer domain.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$00D30C` → `$00D310`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The four explicit record bases feed CMPI.W #0,(A0); equality branches over the RTS. Their first words are DC.W $0000 in the reference image.
- [docs/music-data.md](music-data.md): The field read/write inventory finds no bypass-word writer inside the decoded player; cross-record +62 reads copy to +60, not to the next record's bypass word.
- [docs/music-runtime-contracts.md](music-runtime-contracts.md): Bypass is the first service priority and preserves general registers and voice/audio state on this local return.

**Follow-up (static_followup):** Ordinary entry would require a writer outside the decoded player or a different A0 producer. If new memory-alias evidence appears, check writes to all four exact first words and all callers of StepMusicChannel. Do not equate global music disable or effect-channel borrowing with this per-voice bypass.

Observe: Actual A0 at the service call; Any nonzero-producing write to a record's first word.

Stop: Retain the bounded zero-word result if no new producer is found; a manually set bypass word is a synthetic contract fixture.

**Limits:** No whole-program proof excludes every unknown aliasing write into these words. Bypassing music state updates is not equivalent to silencing the already programmed hardware channel.

### 52. Three absent music commands: early return and CIA bit control — `$00D51A`

**What the player sees:** If selected, command zero ends the current voice service without committing its temporary event cursor. Commands $24/$28 clear or set CIAA port bit 1; no audible or visible effect from those music commands is established by the retained gameplay runs.

**How the data is represented:** Small event words are byte offsets into the longword command table at $D4EE. Variable-width event parsing, not a raw word search, identifies commands. The four loaded list cycles and all seven unlisted physical fragments contain no $00, $24, or $28 event boundary.

- `$00D51A`–`$00D51E`: **data_contract_gated** (2 instructions; high confidence). Condition: The decoder reads event word $0000 at an actual command boundary and dispatches table slot $D4EE. Reason: No such command exists in the audited physical events or closed loaded-list graph. A zero longword pattern-list terminator goes through $D56A/$D570 restart, not this handler. NOP/RTS leaves the saved event cursor unchanged.
- `$00D51E`–`$00D52A`: **data_contract_gated** (2 instructions; high confidence). Condition: An actual event word $0024 selects table slot $D512. Reason: All 1,054 parsed physical event records lack command $24. The BCLR then branches back to decoding, but no ordinary cycle of the unchanged four lists selects it.
- `$00D52A`–`$00D536`: **data_contract_gated** (2 instructions; high confidence). Condition: An actual event word $0028 selects table slot $D516. Reason: The same bounded event/list audit lacks command $28. The keyboard FILT path writes the same hardware bit through separate instructions and does not enter this music handler.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: none in the audited inventory.
- computed candidates: `$00D4EC` → `$00D51A`, `$00D4EC` → `$00D51E`, `$00D4EC` → `$00D52A`.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The computed dispatcher and table establish each handler. The two CIA handlers change CIAA_PRA then continue decoding; independent keyboard bit writes are not incoming edges to them. The list zero test precedes event decoding.
- [docs/music-reachability.md](music-reachability.md): R22 parses the 4,400-byte physical event area into 1,054 records, including unlisted fragments, and closes the four loaded list cycles. Each of the three commands is absent at every parsed boundary; zero R21 entry counts only corroborate that data result.

**Follow-up (defer):** Extra unchanged music cycles or FAST scheduling cannot introduce an event word absent from the closed lists. Reopen on an alternate legitimate event stream, a demonstrated cursor/event rewrite, or a different initialized voice setup. Use a separately labelled synthetic stream only if command semantics need an emulator contract test.

Observe: New event source and genuine event boundaries; Saved versus temporary event cursor for command zero; CIAA_PRA and cursor continuation for $24/$28.

Stop: Do not run more ordinary music solely for these targets while the loaded-list graph is unchanged.

**Limits:** The original dispatcher lacks a general table-alignment/bounds check; corrupt event words are outside this bounded graph. An injected event validates a handler but does not add authentic gameplay reachability.

### 53. Period-slide clear command is absent from loaded events — `$00D5AA`

**What the player sees:** If selected, this command disables further per-call period sliding for the voice. It does not reset the current period or independently trigger a new note.

**How the data is represented:** Command $18 indexes table slot $D506 and clears the word at voice offset +8, MusicVoiceSlideMode. It immediately resumes DecodeMusicEventWord using the temporary A1 cursor.

- `$00D5AA`–`$00D5B2`: **data_contract_gated** (2 instructions; high confidence). Condition: The event decoder selects command word $0018 at a physical event boundary. Reason: R22 finds no $18 command in any of the 1,054 records, including unlisted fragments. Existing $10 period-slide setup records do not imply a later clear event.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: none in the audited inventory.
- computed candidates: `$00D4EC` → `$00D5AA`.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The defined command slot points to CLR.W (8,A0); setup is the separate $10 handler and does not call this clear handler.
- [docs/music-reachability.md](music-reachability.md): There are 75 aligned raw $0018 words but zero command-boundary occurrences. Parsing and closed cursor transitions, not the raw search or finite zero coverage, establish the exclusion.

**Follow-up (defer):** The unchanged loaded sequences cannot issue this clear command regardless of playback duration. Reuse the bounded list audit. Reopen only if an alternate event stream or ordinary cursor/event writer is identified; a synthetic $18 event is a separate handler contract test.

Observe: Actual source of a $0018 command event; Voice+8 before and after a genuine command dispatch.

Stop: Defer ordinary replay work until the loaded event-source assumptions change.

**Limits:** No statement is made about fabricated state or arbitrary outside event-memory rewrites. A numeric $0018 payload is not evidence that the command executes.

### 54. Consume an ordinary PAC request at the scenery scheduler — `$019C2A`

**What the player sees:** The circular mouth-opening visitor is selected through the ordinary scenery scheduler after the PAC key sequence; it does not appear directly inside the keyboard handler.

**How the data is represented:** The keyboard path writes $FFFF to the word VisitorEventRequested at $18912. When event ID zero may select a new event, this branch clears that word, stores event byte 6 at $18850, and joins the shared initialization-word store. A periscope request remains pending if both were set.

**Earlier evidence:** This scenario was already observed in an earlier capture without instruction counters. It is not a new R26 execution discovery.

- `$019C2A`–`$019C3C`: **normal_candidate** (3 instructions; high confidence). Condition: PAC's P-up,A-up,C-down history has produced a visitor request; the ID-zero scheduler is serviced outside bonus modes 5/7 with the high-score border disabled. Reason: The exact producer is $67B8. Scheduler tests $1924E/$19254 enter the extended selector and $19C20/$19C26 admits consumption. R19 already recorded the request and subsequent ID 6 lifecycle; this is a missing R21–R25 instruction-union scenario, not a newly discovered possible command.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$019C26` → `$019C2A`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): These addresses connect keyboard recognition, pending request, mode/border gates, priority, clearing, event-ID selection, and shared initialization. No random choice is needed on the admitted request route.
- [docs/native-runtime.md](native-runtime.md): R19 observed the PAC post-store PC at elapsed frame 141, event ID 6 at 142, and completion by 305 in its documented keyboard replay. It did not provide the R21–R25 full-PC capture now being partitioned.

**Follow-up (ordinary_input):** Replaying the already successful R19 PAC scenario with the coverage observer should enter these three instructions without changing game memory. Start from the verified human-fight checkpoint and reproduce R19's P,A,C key press/release schedule through the native keyboard path. Keep ordinary scenery service running and capture request consumption plus event ID 6 initialization.

Observe: $67B8 request producer; $19C2A/$19C30/$19C38 dispatches; VisitorEventRequested clearing and SceneryEventId becoming 6; No fixture or game-memory write marker.

Stop: Stop after consumption and the first ID 6 handler entry, or after the retained 4,500-frame scenario bound; report any remaining mode/active-event gate rather than forcing the request fields.

**Limits:** Prior request/event observations do not substitute for a new complete instruction trace. A still-active scenery event can delay consumption; a new request does not pre-empt its handler.

### 55. Consume an ordinary PERI request after visitor priority — `$019C46`

**What the player sees:** The periscope is requested by the PERI key sequence and begins on a later scenery dispatch, not directly on key recognition.

**How the data is represented:** PeriscopeEventRequested is a word at $18918. The winning branch clears it, sets event byte 7, and joins the shared word initialization flag at $19BD4. The final I release, unlike PAC's final key press, completes the keyboard signature.

**Earlier evidence:** This scenario was already observed in an earlier capture without instruction counters. It is not a new R26 execution discovery.

- `$019C46`–`$019C58`: **normal_candidate** (3 instructions; high confidence). Condition: The ordinary PERI producer has set its request, visitor request is zero, and the ID-zero scheduler passes the mode-5/7 and border gates. Reason: Store $6800 supplies the tested state. The visitor test at $19C20 has priority; $19C3C/$19C42 then admits this branch. R19 already recorded the PERI request followed by ID 7 and completion, outside the R21–R25 instruction union.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$019C42` → `$019C46`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Packed P-up,E-up,R-up,I-up writes the request; extended selection consumes it only after the visitor-priority test and does not call the new handler in the same selector body.
- [docs/native-runtime.md](native-runtime.md): R19 observed post-store PC $6808 at elapsed frame 171, event ID 7 at 172, and completion by 505. These event/state observations are earlier evidence, not new R26 instruction execution.

**Follow-up (ordinary_input):** The retained R19 PERI scenario should fill this instruction-union gap when rerun with the existing coverage observer. Replay the documented P,E,R,I native keyboard schedule from the human-fight checkpoint, including the final release. Capture the pending request and subsequent selection without changing mode or scenery RAM.

Observe: $6800 request producer; $19C46/$19C4C/$19C54 dispatches; PeriscopeEventRequested clearing, event ID 7 and initialization; Any visitor request that temporarily wins priority.

Stop: Stop after consumption and first ID 7 handler entry, or at the existing 4,500-frame bound; retain a failed/gated replay rather than force selection.

**Limits:** A pending visitor request delays the periscope request rather than discarding it. The earlier event-ID evidence does not alone record each instruction of this branch.

### 56. Leaf drift can trigger a signed left-boundary nudge — `$019D7C`

**What the player sees:** A falling leaf that drifts far enough left receives a three-pixel push right. The operation is a nudge, not a clamp, and there is no corresponding right-boundary correction here.

**How the data is represented:** ExtendedSceneryX is a word. Each leaf call adds one signed word from the sixteen-entry {-2,-1,0,1,2} drift table modulo 65536, stores it, and compares signed X with 242. Initial X is a table word plus 32, with the smallest initial value 267. Y advances only on sampled odd master ticks, so horizontal drift has more opportunities than vertical descent.

- `$019D7C`–`$019D82`: **normal_candidate** (1 instructions; medium confidence). Condition: An ordinary active leaf survives long enough for its freshly drifted signed X word to be below 242 at $19D70/$19D78. Reason: The table admits negative drift and the ordinary leaf initializer/dispatcher supplies the entry state; there is no absent flag or unreferenced entry. However, an arbitrary chosen sequence of table indices is not proof that the game's stateful random generator realizes it before landing, and the retained union did not observe this nudge.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$019D78` → `$019D7C`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Site selection initializes X/Y together; drift draws a separate random value on every call. ADD.W precedes the signed BGE, and only the subsequent master-tick test gates Y advancement.
- [docs/leaf-visitor-contracts.md](leaf-visitor-contracts.md): The existing leaf contract separates drift calls, signed boundary adjustment, newly sampled landing thresholds and landed-mark history; it is not an empirical probability of leftward excursions.

**Follow-up (ordinary_input):** A different ordinary random/tick history may move an early-site leaf below 242 while it is still active. Run a bounded set of ordinary human-fight scenery continuations from authentic checkpoints. Record each leaf's site, actual random indices, X/Y, tick parity and termination; vary only real gameplay/key timing, never install a chosen X or RNG sequence.

Observe: $19D70 X before the gate; $19D7C execution and exact +3 word result; Leaf initialization site and actual drift indices; Landing/clear event that ends each attempt.

Stop: Stop on one authenticated nudge or a predeclared finite leaf/run budget. If no crossing occurs, retain the minimum observed X and treat reachability as conditional rather than keep extending indefinitely.

**Limits:** The random index history is not assumed independent or arbitrarily controllable. Signed wrapped-word edge cases are helper semantics, not claimed normal leaf positions. This review proposes an experiment; it adds no observed entry.

### 57. Bottom clipping in masked restoration needs a producer-bound audit — `$01BCE8`

**What the player sees:** If an old sprite footprint extends below row 199, only its visible rows are restored. Whether an ordinary caller can present that geometry remains a narrower question than the already understood clipping algorithm.

**How the data is represented:** This helper normalizes D2 with $FFF, rejects Y>=200, tests the word sum Y+D6 against 201, and sets D6=200-Y on this branch. The public positive height is decremented afterward for DBF. Unlike collision testing, restoration uses a twelve-bit rather than eight-bit Y mask.

- `$01BCE8`–`$01BCEE`: **unresolved** (2 instructions; high confidence). Condition: Normalized Y is below 200 and the signed word-sized Y+height is at least 201; for reviewed positive small heights this means the footprint crosses the bottom edge. Reason: Message pointers use Y=138, height=7 and high-score border pieces remain at or above row 120 and at or below 184, height=3, so those callers cannot admit the branch in their initialized domains. Remaining callers use ball positions or old bomb-fuse positions. Existing local contracts do not establish a complete invariant for all producer, contact, reflection, retirement/reuse and partial-register histories, so a closed-domain exclusion would be premature.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$01BCE4` → `$01BCE8`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): These instructions establish the exact Y normalization, signed comparison and clipping write; this is an input-domain gate, not a timer.
- [source/ikplus.asm](../source/ikplus.asm): The decoded direct calls and bound border callback establish the fixed geometry and the two bonus-derived cases. Ball D2 is initially cleared once before the slot loop, then updated with MOVE.B and ADDI.W; preserve that partial-register behavior in any producer closure. Bomb-fuse restoration passes old body Y minus 8 and height 13.
- [docs/sprite-contracts.md](sprite-contracts.md): The positive-height clipping contract is already exhaustively checked as arithmetic. It does not prove that the game produces every accepted Y/height pair.

**Follow-up (static_followup):** The initialized caller domains may exclude bottom clipping, but this needs a complete producer argument rather than a nominal floor-height assumption. Close the Y/height domain separately for the four caller families. For balls retain byte wrapping, reflection before retirement, old-slot rendering and the D2 byte/word update order; for bombs retain old coordinates across the kick helper and fuse offset. If a valid crossing remains, use that state history to design an ordinary replay.

Observe: Reachable normalized (Y,height) pairs at $1BCCE; Whether any admissible pair satisfies Y<200 and Y+height>=201; Exact producer path for a crossing, or an explicit bounded invariant excluding it.

Stop: Stop when each initialized caller domain is closed or a concrete unmodeled writer prevents closure; report the remaining uncertainty instead of fabricating a lower-screen sprite.

**Limits:** High confidence applies to the precise gate and identified proof gap, not to ordinary reachability or unreachability. Zero/large malformed heights and outside state rewrites are not ordinary positive-height evidence.

### 58. Alternate coarse-X collision prologue has no established caller — `$01BDCE`

**What the player sees:** If entered, it tests the same opaque pixels against fighter and shield masks using a two-pixels-per-unit X argument. It is not a different collision rule or a demonstrated mode.

**How the data is represented:** The alternate prologue preserves D0-D7/A0-A6, normalizes D1 to 8 bits and forms rotation 2*(X&7). The ordinary pixel-X entry instead uses 9 bits and X&15, then halves X before reaching the shared clipping body.

- `$01BDCE`–`$01BDE0`: **residual_no_entry** (5 instructions; high confidence). Condition: A distinct incoming transfer must select this alternate prologue; ordinary $1BDBA entry explicitly branches over it. Reason: The established direct ball caller at $C3C0 targets $1BDBA. Its BRA at $1BDCC jumps to $1BDE0, so reaching the normal collision helper does not cover or fall through these five instructions. No alternate-entry caller is established in the reviewed inventory.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: none in the audited inventory.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The caller and explicit skip distinguish the active pixel prologue from the coarse-coordinate alternative. Both share the same row-count and mask-intersection body.
- [docs/collision-contracts.md](collision-contracts.md): R7 records the alternate argument contract and its missing caller separately from the established eleven-row ball path.

**Follow-up (defer):** This is an unused alternative interface within the known unchanged-code entry inventory, not a collision edge reached by choosing another ordinary X coordinate. Reopen only if a new direct transfer or demonstrated code-pointer producer selects an instruction in this prologue. A coordinate-equivalence fixture may test semantics but must remain synthetic.

Observe: Origin and validity of a new external incoming reference.

Stop: Defer while all established ball calls continue to select the pixel-X entry.

**Limits:** No claim excludes arbitrary external or patched entry. Coarse-X painter and restoration entries elsewhere do not establish a caller of this collision entry.

### 59. Collision bottom clipping requires ball Y=94..103 in the established caller — `$01BDFA`

**What the player sees:** If admitted, the contact test uses only the rows still inside the 200-row masks. This is distinct from whether a visible collision occurs: an admitted clipped test may still return zero contact.

**How the data is represented:** The established caller supplies height 11 and a Y argument whose low byte is ball Y.integer+96. The helper masks Y to 8 bits, rejects values>=200, and clips only for Y+11>=201. Thus its exact clipping window is normalized Y=190..199, corresponding to ball integer 94..103.

- `$01BDFA`–`$01BE00`: **unresolved** (2 instructions; high confidence). Condition: A ball slot reaches $C3C0 with a nonzero saved framebuffer and admissible contact prefilter, and its byte Y.integer is 94..103; the helper's established height is 11. Reason: Normal ball floor is 85, suggesting a bounded geometry exclusion, but floor reflection is byte-wrapped, precedes the Y>=104 retirement test, and the drawing/contact loops do not simply gate on active flags. The existing helper arithmetic and nominal floor value alone do not close all ordinary lifetime/retired-slot coordinate producers.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: `$01BDF6` → `$01BDFA`.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): Height 11 and the byte-based Y producer establish the 94..103 condition. Before the first player hit, X must additionally satisfy 119<=X<270; afterward that extra contact prefilter is bypassed. The two clipping instructions execute before later horizontal clipping.
- [docs/ball-bonus-contracts.md](ball-bonus-contracts.md): Normal floor 85, coarse-only modulo-byte reflection, conditional Y retirement, retained fields and flag-independent four-slot drawing must all be retained when proving a stronger coordinate invariant.
- [docs/collision-contracts.md](collision-contracts.md): R7 establishes the sole decoded direct caller and row outcomes: 11 rows for normalized Y=0..189, 200-Y rows for Y=190..199, and no rows for Y>=200. This is a helper contract, not a reachability enumeration of caller positions.

**Follow-up (static_followup):** A precise initialized-ball coordinate closure may rule out Y94..103 at the contact call; any counterexample should identify a real producer sequence before runtime work. Track ordinary spawn Y/fractions, velocity/gravity, shield/body contacts, alternating damping, reflection and slot retirement/reuse through the ball-only caller. Preserve saved-framebuffer and player-hit prefilters. If the domain admits 94..103, derive a bounded ordinary-input replay from that exact state history.

Observe: Y.integer at each admissible $C3C0 call; How any 94..103 value was produced; Saved framebuffer and player-hit/X eligibility at the same call.

Stop: Finish with either a bounded invariant, a concrete candidate history, or an explicitly missing producer assumption; do not treat synthetic helper Y190 as ordinary evidence.

**Limits:** The exact gate is known; the unresolved item is its ordinary input-domain reachability. A future new caller or coarse-entry reference would require redoing this caller-specific reduction.

### 60. Collision stencil path is disabled by the established caller's A5 contract — `$01BE5C`

**What the player sees:** If selected, a scenery stencil would restrict the projectile silhouette before fighter/shield overlap is accumulated. Normal ball contact uses fixed edge masks instead.

**How the data is represented:** A5 is a zero/nonzero mode/row-step input, not the stencil base pointer. This path computes a word offset from (Y-16)*40 plus aligned X/4 and loads the fixed SceneryScreenStencil base at $1A324 into A4. Word arithmetic and ADDA.W sign extension are retained.

- `$01BE5C`–`$01BE70`: **data_contract_gated** (6 instructions; high confidence). Condition: An admitted IntersectCollisionBitplanes call reaches $1BE1E with A5 nonzero. Reason: The sole established direct caller's setup executes SUBA.L A5,A5 at $C34E. Its preceding restoration helper preserves A5, and no intervening call establishes another value. This selects the fixed-mask path on the known ball route regardless of collision geometry or longer play.

**Incoming references from outside the original region:**

- direct: `$01BE22` → `$01BE5C`.
- sequential: none in the audited inventory.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): A5 is zeroed at the caller, preserved by the intervening MOVEM-protected restorer, then compared with zero at the collision gate. The alternate path explicitly constructs A4 from the fixed stencil symbol.
- [docs/collision-contracts.md](collision-contracts.md): The R7 caller contract already distinguishes the possible nonzero-A5 helper mode from the demonstrated A5=0 ball call. Other scenery painters' A5=40 contracts do not transfer to this collision caller.

**Follow-up (static_followup):** A legitimate runtime entry needs another caller or A5 producer, not a different ball/shield overlap. Check any newly established incoming reference to either collision prologue for its A5 contract. If all known callers still establish zero, retain the exclusion. Keep direct nonzero-A5 invocation as a labelled synthetic graphics test only if needed.

Observe: Each actual caller's A5 producer and preservation chain; Whether any ordinary route reaches the gate with nonzero A5.

Stop: Stop once the unchanged caller contract is re-established; do not modify A5 in an ordinary-coverage replay.

**Limits:** This is conditional on the established caller inventory and unchanged code/state flow. The exact stencil-offset semantics do not establish a presently used scenery collision mode.

### 61. Standalone background-OR mask routine remains a residual island — `$01BFA8`

**What the player sees:** If called, it ORs selected stored-background bits into all four display planes. Unlike the active contact helper immediately afterward, it reports no fighter or shield collision and is not established as an ordinary eraser.

**How the data is represented:** One 16-bit source word per 160-byte row supplies the mask; the four source planes are not ORed together. Pixel X uses 9 bits, Y uses 8 bits, and height is clipped then decremented for DBF. Destination planes are at offsets 0/40/80/120 bytes; background comes from $2C5CA plus the adjusted framebuffer address masked with $7FFE. A5 is ignored.

- `$01BFA8`–`$01C076`: **residual_no_entry** (60 instructions; high confidence). Condition: A new external transfer or genuine code-pointer consumer must select some instruction in this interval. Reason: R23 checks targets throughout the whole interval, not just its public label: all eight decoded incoming direct edges are internal. The preceding RTS at $1BFA6 prevents fallthrough; known computed destinations, vector writes and rewritten return targets do not select it. Raw asset address matches have no established code-pointer consumer.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: none in the audited inventory.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The residual body is bounded by a preceding return and its own RTS; the active OrBackgroundAndTestSpriteContacts entry begins only at $1C076. Calling the latter does not imply falling into the former.
- [docs/mask-reachability.md](mask-reachability.md): R23 establishes the bounded absence of external incoming edges through decoded direct transfers, all known computed tables/callbacks, vectors/rewritten returns and selected raw-image scans, while retaining apparent asset matches as data evidence. It also documents the one-word mask and four-plane OR semantics.

**Follow-up (defer):** Changing joystick input cannot select this island through any currently established unchanged-code entry path. Retain the R23 semantics and reference inventory. Reopen only if new code or a demonstrated consumer of an apparent asset address supplies a genuine incoming path; do not call the helper directly merely to lower the unvisited count.

Observe: A new external transfer with authenticated producer and target; Whether any newly found address-like asset value is actually consumed as code.

Stop: Defer while the current bounded reference inventory remains unchanged.

**Limits:** The result is bounded to established unchanged-code references, not every conceivable patched or corrupt transfer. Synthetic OR-mask semantics and arithmetic tests do not constitute ordinary game execution.

### 62. Residual pose-word patch, self-erasure and cold-entry transfer — `$01C18E`

**What the player sees:** No player command or ordinary visible effect is established. If entered, it changes pose-related data, discards the caller's stack and transfers to the cold entry; describing it as an available game reset option would be unsupported.

**How the data is represented:** The 96-iteration loop subtracts $20 separately from the two words of entries at $48220+4*i and from the word at $4C224+4*i after A2's two postincrements. It then sets A7=$528, erases ten longwords (40 bytes) from its own already-passed prefix, and JMPs $600. Separate word subtraction is not a 32-bit pointer relocation.

- `$01C18E`–`$01C1C8`: **residual_no_entry** (15 instructions; high confidence). Condition: An external entry would be required; the preceding routine returns and the only established materialized entry address is this body's own erase target. Reason: The RTS at $1C18C prevents fallthrough. R5 found no external direct entry or table pointer. LEA $1C18E at $1C1B4 is used as a destination to clear, not as a call target. The tail transfer to $600 supplies an outgoing edge, not a reason the body is entered.

**Incoming references from outside the original region:**

- direct: none in the audited inventory.
- sequential: none in the audited inventory.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The instruction widths/postincrements establish the exact three word writes, 96 iterations, stack replacement, 40-byte erasure and nonreturning JMP. No 68000 RESET instruction is executed.
- [docs/residual-code.md](residual-code.md): The bounded reference audit distinguishes this self-clear reference from external entry; the following zero-filled data is outside the recovered instruction interval.

**Follow-up (defer):** No ordinary-input experiment is justified without a real incoming path to this destructive local code/data transformation. Do not invoke this routine in a gameplay checkpoint. Reopen on concrete external-reference evidence; if semantics need further testing, use an explicitly isolated synthetic copy and never merge its changed image or coverage into ordinary runs.

Observe: A newly established authentic incoming entry; For a separate synthetic contract only, exact write set and erased-prefix boundary.

Stop: Remain deferred until entry evidence exists; never treat the self-reference or outgoing cold jump as proof of entry.

**Limits:** No universal dead-code claim is made for arbitrary self-modified or externally entered states. The instruction effect is established, but its intended historical purpose and ordinary visible outcome remain unknown.

### 63. Retail startup check, masked completion vector, live finish and separate residual drive pulse — `$02475C`

**What the player sees:** The retail check precedes normal title/game execution and records a failure word used by later game paths. The supplied gameplay image skips its call. A separate drive-pulse island has no established player trigger; neither successful original-disk startup nor execution of that island has been demonstrated.

**How the data is represented:** The check installs level-1 vector $24850, clears 12,288 bytes at $78000, requests 14,848 raw-DMA bytes, polls word $248C8 and scans for aligned $8944 with preceding $2444. Success/failure stores 0/$FFFF at $61A. Its finish helper returns at $2488E. The later island changes CIAB_PRB bits and owns three software-delay calls, each with 65,536 DBF executions.

- `$02475C`–`$024850`: **retail_variant** (57 instructions; high confidence). Condition: The original retail call at $180A executes with appropriate inherited disk/loader state, rather than the supplied gameplay image's three NOPs. Reason: The known six-byte variant removes the only established direct caller. Restoring the call alone in the retained checkpoint does not establish authentic disk input: the decoded controller has selected=-1 and PRB=$FF, so the pinned core supplies zero bytes despite a disk being inserted.
- `$024850`–`$024878`: **data_contract_gated** (9 instructions; high confidence). Condition: A level-1 interrupt is actually accepted while AUTO_INT1 still points here; installing the vector is insufficient. Reason: The sole cold-start caller follows SR=$2700 at $17C0. Neither the check nor its intervening helpers lowers IPL; $247E6 disables the disk source, and startup replaces the vector at $1956 before lowering IPL at $1A26. Thus the established retail caller does not itself admit this completion handler, even though DMA may run.
- `$024878`–`$024890`: **retail_variant** (6 instructions; high confidence). Condition: Either the retail scan failure or success exit reaches its BSR at $24828 or $2484A. Reason: Both scan exits call this live drive-finish helper. Its RTS at $2488E is a hard local boundary: the following residual pulse sequence is not its fallthrough or part of the called finish sequence.
- `$024890`–`$0248C8`: **residual_no_entry** (15 instructions; high confidence). Condition: A new external entry must select the pulse routine or its delay; the preceding live helper returns before it. Reason: The only established delay calls, $248AA/$248B2/$248BA, are inside this separate island. Restoring the retail JSR cannot by ordinary fallthrough reach it. Raw/reference audits establish no external entry into this interval.

**Incoming references from outside the original region:**

- direct: `$00180A` → `$02475C`.
- sequential: none in the audited inventory.
- computed candidates: none in the audited inventory.
- vector references: none in the audited inventory.
- rewritten returns: none in the audited inventory.

**Evidence:**

- [source/ikplus.asm](../source/ikplus.asm): The startup SR store, vector replacement and final IPL lowering delimit possible interrupt entry. The failure/success stores and BSRs establish the live finish route. Its RTS separates the residual bit-manipulation sequence and its internal delay calls.
- [docs/retail-disk-path.md](retail-disk-path.md): R22 independently checks the call-site variant and checkpoint controller state. It derives 1,376,256 possible polling tests, 7,425 overlapping candidate reads per alignment, the scan/lookback boundary reads, immediate first-predecessor failure, and the masked completion-handler limitation. These are static/model/checkpoint results, not an authentic retail execution.

**Follow-up (separate_variant):** An authentic pre-check loader/disk state with the original call may execute the retail scan and finish helper; it does not imply accepted level-1 entry or execution of the residual pulse island. First obtain and verify a legitimate original-path boot/checkpoint with the necessary selected drive, motor, track/side, rotation and raw-data provenance. Run it under a separately labelled retail-variant harness with the exact image difference recorded. Keep any deliberate IPL or drive-state changes as distinct hardware/synthetic probes; do not silently relax the ordinary NOP-variant checks.

Observe: Image identity and bytes at $180A; Inherited drive selection/PRB, motor, cylinder/side and raw track position; DMA request, transferred bytes and scan result at $61A; SR/IPL and active vector if $24850 is reported; $24828/$2484A to $24878 return, with the $24890 boundary preserved.

Stop: Do not begin an authenticity claim without the missing loader/disk-state evidence. Once available, stop after one complete check outcome and retain failure as failure; do not inject signatures, force completion, unmask interrupts or call the residual island to inflate retail coverage.

**Limits:** The supplied ordinary runtime image intentionally differs at the caller; variant runs must remain separate from R21–R25 ordinary coverage. The interrupt classification is conditional on the audited cold-start SR/vector sequence, not a claim about arbitrary entry states. A disk in DF0 alone does not establish usable inherited raw-read state. The live check and finish do not give an external incoming edge to $24890..$248C8.

## Reproduce and interpret the audit

```sh
python3 tools/analyze-unvisited-regions.py --check
python3 tests/test-unvisited-regions.py
```

The audit revalidates every retained R21–R25 coverage/trace pair before comparing the saved baseline, reconstructs the 63 zero-count runs, checks all review boundaries and evidence paths, and regenerates the reference inventory and this report. The full regeneration also reassembles the source against the exact retail reference.

The immutable input manifests predate R26. Natural-language classifications are maintained in `docs/unvisited-reviews/*.json`; the ten-group order is in `docs/unvisited-priorities.json`. The generated comment fragment contains audit markers only and changes no instruction.

Graph limits:

- Only decoded instruction starts, six audited pointer tables, two callback assignments and the established vector/return stores are inventoried.
- Sequential successors are possible continuations, not proved paths. A call may never return to its following instruction.
- Source address dispatch is not edge coverage. At $180A the captured instruction is NOP, not the retail JSR.
- Stored computed candidates need selector/producer validation; some table entries are unused under normal data contracts.
- Vector assignment is not exception execution; interrupt masks, enabled sources and replacement vectors matter.
- The thaw path restores a previously saved PC; its unknown value is not treated as a new independent entry selector.
- Uncatalogued computed pointers, arbitrary data writes, corrupt return stacks, code overwrites and changed executable variants are outside the static graph.
