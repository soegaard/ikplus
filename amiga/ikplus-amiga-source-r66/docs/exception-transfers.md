# Exception vectors, rewritten returns and instruction writes

R7 audits control transfers that an ordinary subroutine index cannot show.
The recovered code contains **eleven vector-writing instructions covering
22 distinct vector slots, one `TRAP`, seven `RTE` instructions, three
explicit stack replacements, and three stores that demonstrably modify
instruction bytes**. Those categories overlap: the restart path replaces
the stack and then uses one of the seven `RTE` instructions.

The main new findings are the interrupt-mask qualification on the startup
disk check, its second consequence through auxiliary message 24, a
56-byte residual drive-control routine, and fourteen bytes of bonus tables
previously included in a code range. The table correction removes three
false instruction rows, including an apparent `MOVE SR,D0`.

The evidence is the preserved opcode stream in
[ikplus.asm](../source/ikplus.asm), the raw reference-image checks in
[analyze-exception-transfers.py](../tools/analyze-exception-transfers.py), and
the exact inventory in [exception-transfers.json](exception-transfers.json).
[exception-transfers.cnf](../disassembly/annotations/exception-transfers.cnf)
maintains the new boundaries, labels and comments. Addresses below are
hexadecimal runtime addresses; subtract `$600` for image offsets. Ranges
use an exclusive end unless stated otherwise.

## Scope and relationship to the call indexes

The [subroutine index](subroutine-index.md) follows direct `JSR` and `BSR`
destinations. The [computed-dispatch audit](dispatch-tables.md) separately
covers seven register-indirect transfers:

| Instruction | Existing coverage |
| --- | --- |
| `$2AFE`, `JSR (A0)` | Title-stage table |
| `$5458`, `JSR (A0)` | Title-puzzle direction table |
| `$938E`, `JSR (A0)` | Fighter painter table |
| `$A5CC`, `JSR (A6)` | Two immediate draw/restore callback bindings |
| `$C974`, `JSR (A0)` | Bomb-object state table |
| `$D4EC`, `JMP (A4)` | Music-command table |
| `$1922A`, `JMP (A0)` | Scenery-event table |

The present audit adds CPU-vector edges and transfers through changed
stack contents. It does not count a vector installation as a normal call
to its target. Likewise, identifying an interrupt entry does not establish
that the hardware invokes it on every startup.

The inventory is bounded by the maintained recovered instruction stream,
the explicitly recovered drive island, and the raw-reference search
described below. It is not a proof that every opaque image byte is data,
that arbitrary computed stores cannot reach code, or that corrupted state
cannot produce additional destinations.

## The vector stores

Eleven store instructions account for all identified vector writes. One
of those instructions executes a fourteen-entry loop.

| Store instruction | Vector slot or slots | Stored destination | When installed |
| --- | --- | --- | --- |
| `$0B22` | `$08,$0C,...,$3C` | `$0AD4`, `RestartGame` | First-startup work behind the `$64C` signature check |
| `$13EC` | `$70` | `$12CC`, `Audio3SampleInterrupt` | Audio-3 reset, including display enabling and fight initialization |
| `$17B2` | `$80` | `$17B8`, `InitializeGameMachine` | Every entry through `EnterSupervisorStartup` |
| `$1946` | `$6C` | `$1984`, `DispatchLevel3Interrupt` | One-time game interrupt installation |
| `$194E` | `$78` | `$19B8`, `AcknowledgeOtherInterrupt` | Same installation |
| `$1956` | `$64` | `$19B8` | Same installation; replaces the temporary disk handler |
| `$195E` | `$68` | `$19B8` | Same installation |
| `$1966` | `$74` | `$19B8` | Same installation |
| `$196E` | `$70` | `$12CC` | Same installation |
| `$1976` | `$7C` | `$19B8` | Same installation, level-7 autovector |
| `$2475C` | `$64` | `$24850`, `StartupDiskDmaInterrupt` | Temporary startup disk check |

`InstallRestartExceptionVectors` sets `D7.W=13` and `A0=$08`, then stores
`$00000AD4` fourteen times using `(A0)+` and `DBF`. It preserves `D7/A0/A1`.
The last destination slot is `$3C`; the memory written ends at `$40`.
These are CPU exception slots 2 through 15, distinct from the later
autovector slots and the software-trap vector.

`RestartGame` is a non-returning entry. It performs fight setup and enters
the mode loop; it does not execute `RTE` to resume the faulting instruction.
Entering `$AD4` through one of these vectors also does **not** run the stack
replacement at `$1092`. The vector store alone therefore cannot be read
as evidence of a general exception-unwinding or fault-recovery contract.

`InstallGameInterruptVectors` first clears custom interrupt enables and
pending requests at `$1936/$193E`, then writes the seven autovectors. Normal
display enabling later writes `INTENA=$C030`; audio-3 sample setup can add
its separate interrupt source. The other autovectors have installed
acknowledgment destinations, but that installation does not demonstrate
normal requests at every level.

## Startup uses TRAP zero and abandons its frame

The only recovered `TRAP` instruction is `$17B6`, encoded as `$4E40`, or
`TRAP #0`. Its vector is `$80`. The existing equate `TRAP_01` names that
address, but its spelling must not be mistaken for trap number 1.

The exact setup is:

| Instruction | Operation |
| --- | --- |
| `$17A2` | Push a zero longword on the current stack |
| `$17A4` | Push word `$0020` |
| `$17A8` | Load `$500` into **A0** |
| `$17AE` | Replace A0 with the PC-relative address `$17B8` |
| `$17B2` | Store A0 into vector `$80` |
| `$17B6` | Execute `TRAP #0` |
| `$17BA` | Replace the supervisor stack pointer with `$500` |
| `$17C0` | Set `SR=$2700` |

The load at `$17A8` does not initialize A7, and its A0 value is immediately
replaced. The two manual pushes do not form a frame that is consumed by
an `RTE` here. The trap destination abandons the trap frame and continues
initialization on its replacement supervisor stack. If entry began in
user mode, the manual pushes and the hardware trap frame can have used
different stack banks; this path still does not return through either.

Cold entry at `$AC0` clears the initialization signature before reaching
this sequence. The keyboard paths at `$6814/$697A` can enter it without
clearing that signature, so they retain the one-time tables and take the
common session-reset tail. Those warm entries still replace the stack.
See [program-services.md](program-services.md) and
[keyboard-commands.md](keyboard-commands.md) for their ordinary setup work.

## Interrupt dispatch and all seven RTE sites

The level-3 vector enters `$1984`. It snapshots `INTREQR` and `INTENAR`
into `$1980/$1982`, but its actual dispatch tests use two new accesses to
`INTREQR`. The `ANDI.W` instructions at `$1994/$19A0` are preserved as
encoded, including their read/modify/write addressing of that register.
They are not a computation of `saved_requests AND saved_enables`.

COPER bit 4 is tested first and branches to `$1228`; VERTB bit 5 is tested
second and branches to `$F8E`. These branches do not push subroutine return
addresses. Both destinations finish with the original CPU exception frame.
The fallback copies the live request word to `INTREQ` and executes `RTE`.

| RTE address | Entry or path | Stack contract |
| --- | --- | --- |
| `$10A2` | Synthetic restart | Consume the newly constructed six-byte frame at `$4FA` |
| `$120A` | VBlank normal exit | Restore `D0-D7/A0-A6`, then consume the interrupted frame, possibly with its PC changed |
| `$12C4` | Copper handler | Restore `D0-D7/A0-A6`, then consume the interrupted frame |
| `$133A` | Audio-3 handler | Restore `D0-D2`, then consume the interrupted frame |
| `$19B6` | Level 3 with neither tested source | No general-register save is required by this short acknowledgment path |
| `$19C2` | Other interrupt acknowledgment | Shared vector destination; no general-register save |
| `$24876` | Temporary disk completion | Restore `D0/A6`, then consume the interrupted frame |

These are exception-return contracts, not ordinary `JSR`-callable APIs.
The scenery routine named `ServiceSceneryInterrupt` at `$18952`, for
example, is instead an ordinary tail-jump stub whose destination returns
with `RTS`; it is not another RTE entry.

The five direct SR assignments also matter to reachability:

| Address | SR value | Consequence for the following code |
| --- | --- | --- |
| `$0F9A` | `$2200` | VBlank runs with CPU interrupt mask 2 after its register save |
| `$1230` | `$2000` | Copper lowers the CPU mask before its register save at `$1234` |
| `$17C0` | `$2700` | Startup masks ordinary interrupt levels |
| `$19C4` | `$2700` | Display enabling performs setup while masked |
| `$1A26` | `$2000` | The enabling tail admits interrupts |

The two video handlers do not keep the entry-level interrupt mask for
their whole execution. Accordingly, a saved PC edited by VBlank is
precisely the PC of the context it interrupted; the instructions do not
verify that the address belongs to the foreground mode loop. This is a
qualification on the existing `SavedMainProgramCounter` name, not evidence
that a particular nested-interrupt timing has been reproduced.

## Three different ways to redirect a return

### Freeze changes an existing interrupt frame

At `$F8E`, VBlank saves fifteen longword registers, occupying 60 bytes.
The interrupted SR is therefore at `60(A7)` and the interrupted PC at
`62(A7)` when the keyboard service returns.

If `MainExecutionFrozen` is already nonzero at `$1010`, the handler calls
the keyboard service at `$1018`. If that service clears the flag, `$1026`
copies the longword at `$648` back into `62(A7)`.

If the flag was zero, the service is called at `$1030`. A newly nonzero
flag causes `$103E` to save the interrupted PC at `$648`, followed by
`$1044` replacing the frame PC with `$F8A`. Only the PC changes; the saved
SR remains intact. The eventual `$120A` RTE reaches `ParkMainExecution`,
the two-instruction `NOP/BRA` loop. The reverse transition restores the
saved PC through the same frame layout.

`ScreenUpdatesSuppressed` has an earlier bypass at `$FE2`; this section
is not reached through that bypass. The ordinary mode-6 pause display is
a separate path and does not use this saved-PC mechanism.

### Restart constructs a new interrupt frame

After the keyboard/freeze work, `$104E` tests `GameRestartRequested`.
On its accepted path, title mode additionally selects the title Copper
list, writes the black palette, and sets screen suppression. The common
tail clears `InVBlankService`, then performs:

```text
$1092: A7 = $500
$1098: push longword $00000AD4  -> memory $4FC..$4FF
$109E: push word     $2000     -> memory $4FA..$4FB
$10A2: RTE                    -> PC=$AD4, SR=$2000, A7=$500
```

This abandons the previous call and interrupt stack. It does not merely
change the old frame's PC, and it does not restore the old saved general
registers before entering `RestartGame`. The fresh-game clear later resets
the request flag. This is the only identified synthesized RTE frame.

### The failed disk check rewrites an ordinary RTS address

`ResolveFightRound` is normally called at `$B6A`, so its return address is
`$B70`. During recovery, `$5EB4` loads A0 with `$BE2`; the signed displacement
`-1480` at `$5EB8` addresses word `$61A`, `StartupDiskCheckFailed`.

A nonzero word causes `$5EC0` to write `$00000F8A` directly to `(A7)`.
The routine continues its result work. Its eventual common `RTS` at
`$61D2` consumes the replacement address and enters the parking loop.
This is not an immediate call or jump at `$5EC0`.

Unlike the freeze transition, this store does not preserve `$B70` at `$648`
or set `MainExecutionFrozen`. The ordinary freeze/unfreeze bookkeeping
therefore does not supply a saved continuation back to that result caller.
The [round-result guide](round-results.md) covers the work that can occur
between this rewrite and the final return.

## The startup disk handler is masked on its sole decoded call

`CheckStartupDiskSignature` installs `$24850` in vector `$64`, clears the
completion word at `$248C8`, and enables custom disk-block interrupts
with `INTENA=$C002` at `$24790`. That establishes the intended interrupt
structure. It does not establish that the handler executes during the
normal call.

The only decoded caller is `$180A`. Startup has already written
`SR=$2700` at `$17C0`, and neither the intervening setup calls nor the disk
routine lower the CPU interrupt mask. Level 1 remains masked throughout
this call. Enabling the custom-chip interrupt source does not itself
change that CPU mask.

The routine nevertheless has a finite polling path. The buffer-clear
loop leaves `D1.W=$FFFF`; `$247C2` sets `D2.W=20`. If the completion word
stays zero, the nested `DBNE` sequence at `$247CC/$247D0` performs
**21 × 65,536 = 1,376,256 tests** before falling through. This is an
instruction-count bound, not a measured duration. DMA can operate while
the CPU interrupt remains masked, and the following signature comparisons
can inspect the resulting memory without that handler having run.

Before returning, the routine clears the disk interrupt enable at `$247E6`.
Later startup installs `$19B8` into `$64` at `$1956`, and only subsequently
lowers the CPU mask at `$1A26`. Thus the sole established startup call does
not expose an interval in which this temporary level-1 handler is both
the installed destination and admitted by the CPU mask.

If entered through an unproved alternate context with an appropriate
interrupt state, `$24850` is still a coherent handler: save `D0/A6`,
acknowledge bit 1, write `$FFFF` to the completion word, restore those
registers, and `RTE`. Its initial `INTREQR` read and mask do not select the
acknowledgment value; `$24862` replaces D0 with the constant 2.

## A second failed-disk path selects auxiliary message 24

The disk result has two separated consumers. The ordinary-return rewrite
above was already established in R5. The VBlank consumer gives a second
route with different consequences.

At `$1172`, the code requires `FightTimeBcd=$26`. It then uses:

```text
$117C: LEA $FE4A.W,A0     -> A0=$FFFFFE4A
$1180: TST.W (2000,A0)   -> effective address $0000061A
```

The absolute-short base is sign-extended, and adding decimal 2000 wraps
the 32-bit effective address to `$61A`. If the word is nonzero, `$1188`
writes auxiliary hold 200 and `$118E` writes message ID 24. This can repeat
while the displayed time byte remains `$26`.

The later decrement at `$11D8` remains conditional on mode 1 and slot 0's
active move being different from `$1C`, after the earlier screen-suppression
and freeze gates. Consequently the hold is not an unconditional wall-clock
countdown. The surrounding path also does not guarantee that drawing reaches
the dangerous message gate before a round ends or another state change
occurs.

## The special auxiliary path writes instructions

`DrawAuxiliaryMessage` loads its ID into **D0.W**, masks that word with 31,
and shifts the word left by two. The special branch requires the resulting
word to be `$60`, equivalent to masked ID 24. It then compares
`AuxiliaryMessageTicks.W` with 50 using signed `BGT`; values at most 50
enter `AuxiliarySpecialWriteLoop` at `$1F46`.

The caller tests are not identical:

| Calls to the renderer | Prior hold test |
| --- | --- |
| `$1EFE`, `$1F08` | Signed hold greater than 20 at `$1ED4` |
| `$6044`, `$6560` | Hold nonzero at the respective caller |

The intrinsic special-path test is signed `<=50`; negative words satisfy
it as well. The outer and inner hold reads are separate accesses with
interrupts enabled, so even the first caller pair does not atomically
establish one shared hold value between 21 and 50.

At the first loop instruction, A0 is still `$2484`, the start of
`AuxiliaryMessageColors`. D0.W is `$0060`, but the operations on D0.W have
not cleared its upper word. The actual loop is:

```text
write32(A0, D0.L)
A0 = A0 + 4
write32($1366, read32($1366) - 1)
repeat while the last longword result is nonzero
```

The source value is therefore the incoming D0 upper word followed by
`$0060`, not an established constant `$00000060`.

The second store is a direct write to executable bytes. In the supplied
image, the longword at `$1366` is `$4E7533FC`:

| Bytes | Original meaning |
| --- | --- |
| `$1366..$1367`, `$4E75` | The `RTS` at `MusicServiceReturn` |
| `$1368..$1369`, `$33FC` | First opcode word of `StopAllAudioAndMusic` |

The first subtraction makes the longword `$4E7533FB`, already changing
the second routine's first opcode while initially retaining the RTS word.
This is not an ordinary counter allocated beside the music code.

The sequential store at `$1F46` also enters executable memory: if its
eleventh iteration is reached, its destination is `$24AC`, the entry to
`RunTitlePresentation`. There is no image-end bound on A0. Interrupt service
and later stores can alter execution before any nominal arithmetic
countdown could finish. The evidence establishes the writes and gates;
it does not establish a particular crash, reset sequence, final screen,
or successful continuation to the ordinary message pointer fetch.

The [text-script manifest](text-scripts.json) separately preserves the
message bytes and language-table boundaries. Its static script decoding
does not imply this special runtime path safely renders the corresponding
text under every hold value.

## The residual self-erasing restart remains a separate case

The R5 routine at `$1C18E` still has no established external entry. Its
data changes are detailed in [residual-code.md](residual-code.md). For this
control-transfer audit, its significant operations are:

| Instruction | Effect |
| --- | --- |
| `$1C1AA` | Replace A7 with `$528`, abandoning any caller stack |
| `$1C1B0` | Load `$1234` into A2; this is not a jump to the instruction at that address |
| `$1C1B4` | Load its own start address `$1C18E` into A3 |
| `$1C1BE/$1C1C0` | Clear ten longwords, exactly `[$1C18E,$1C1B6)` |
| `$1C1C4` | `JMP $600`, entering the loaded-image cold-start stub |

The 40 erased bytes are behind the active loop. The loop and final jump
remain outside that prefix. The preceding pose-data patch, altered stack,
and self-erasure all remain original behavior. No normal key command or
protection trigger is assigned to this residual entry, and it does not
execute the CPU `RESET` instruction.

## A new residual drive-control island

R7 recovers **`[$24890,$248C8)`, 56 bytes and fifteen instructions**. The
preceding live helper returns at `$2488E`; the completion word at `$248C8`
remains data. The new labels are:

| Address | Label | Contract |
| --- | --- | --- |
| `$24890` | `ResidualPulseStartupDriveLines` | No register inputs; writes CIAB port B, clobbers A5/D1 and condition codes, returns with RTS |
| `$248C0` | `ResidualStartupDriveDelay` | No input; sets D1 to `$FFFFFFFF`, executes 65,536 DBF iterations, returns D1 unchanged at `$FFFFFFFF` |

The entry loads `A5=$BFD100`, `CIAB_PRB`, then performs this sequence of
byte-sized bit operations:

| Order | Operation |
| --- | --- |
| 1 | Set bit 3 |
| 2 | Clear bit 7 |
| 3 | Clear bit 3 |
| 4 | Set bit 2 |
| 5 | Clear bit 1 |
| 6 | Call the delay at `$248C0` |
| 7 | Clear step bit 0 |
| 8 | Call the same delay |
| 9 | Set step bit 0 |
| 10 | Call the delay and return |

The three BSRs are at `$248AA/$248B2/$248BA`. The delay's `DBF` at `$248C2`
branches to itself, not back to its `MOVEQ`. Each call therefore performs
65,536 decrement-and-branch instructions. This is a software delay count;
no disk position or wall-clock delay is inferred.

The raw-image search checks all even-address candidates for direct
absolute/PC-relative calls and jumps, relative branches, DBcc, and
PC-relative LEA/PEA, plus every byte alignment for stored 32-bit address
values into this island. It finds exactly the three internal BSR targets
and the self-branching DBF. It finds no full-address value into the island
and no external candidate from the tested instruction forms.

Together with the fixed hardware address, coherent line changes, nested
calls and complete return boundaries, this supports decoding the bytes as
instructions. It does not establish a live entry or visible effect. The
name retains `Residual` for that reason.

## Bonus tables that only looked like instructions

The control-register scan initially encountered `MOVE SR,D0` at `$BC62`.
Its surrounding flow proves a data use. R7 removes these two ranges from
the code map:

| Data range | Contents and consumers |
| --- | --- |
| `[$BC5E,$BC60)` | Reaction IDs `$11,$12`, read at `$BC1E` and `$CF08` into `$8D8` |
| `[$BC60,$BC62)` | Facing-indexed X-velocity integer bytes `$00,$FF`, read at `$BBCA` into `$6FB` |
| `[$BC62,$BC64)` | Matching fraction bytes `$40,$C0`, read at `$BBD6` into `$705` |
| `[$BCD4,$BCDC)` | Eight-byte kind map `1,0,2,3,4,5,6,7`, read at `$BCCC` |

The first three arrays follow the RTS at `$BC5C`; code resumes at `$BC64`.
The velocity destinations are the integer and fractional fields of
object slot 4. Together their facing alternatives are `$0040` and `$FFC0`,
or +0.25 and −0.25 in signed 8.8 X units.

The eight-byte map follows the RTS at `$BCD2`; code resumes at `$BCDC`.
Its reader is gated by object flag bit 5 and `(MasterVBlankTick AND 7)=0`.
It swaps stored kinds 0 and 1 while preserving 2 through 7. The indexed
read itself has no newly imposed bound check.

Fourteen bytes leave the CODE declarations, but ten of those bytes already
appeared as data directives in the old listing. Only these three rows were
false decoded instructions:

| Address | Bytes | Previous appearance |
| --- | --- | --- |
| `$BC5E` | `$1112` | `MOVE.B (A2),-(A0)` |
| `$BC62` | `$40C0` | `MOVE SR,D0` |
| `$BCD4` | `$0100` | `BTST D0,D0` |

The correction removes **three instruction rows and six instruction
bytes**. Combined with the 56-byte drive island, this audit adds a net
**twelve instruction rows and fifty instruction bytes** to the listing.
The original fourteen table bytes are preserved exactly.

## Validation and deliberate non-additions

Run the reproducible inventory against the independently supplied retail
image:

```sh
python tools/analyze-exception-transfers.py --original /path/to/reference.bin --check
```

The tool requires the 362,496-byte reference hash, checks listing opcode
bytes against that image, checks 130 explicit instruction anchors, verifies
the RTE/TRAP/SR/rebase sets, decodes the immediate vector stores, verifies
the table bytes and drive instructions, and repeats the bounded raw
reference search. It compares the resulting inventory with the saved JSON.
It makes no runtime emulation claim.

The new 56-byte range was also disassembled in isolation with IRA and
reassembled with vasm using `-m68000 -Fbin -no-opt`; all 56 bytes matched.
Whole-image regeneration and fidelity checking remain part of the project
verification workflow.

Two superficially suspicious cases are deliberately not additional
control transfers. The pops at `$1BEE6/$1BEE8` discard saved D0/D1 so that
collision results can remain in those registers. The following MOVEM
restores the other thirteen registers, consuming the same total 60 saved
bytes and leaving the caller's return PC untouched. Also, the six bytes
at `$B32..$B38` resemble `NOP/RTS/RTS`, but opcode plausibility alone gives
no established entry or useful routine contract; they remain data.
