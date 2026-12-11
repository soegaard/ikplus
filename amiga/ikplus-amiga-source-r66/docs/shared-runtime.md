# Shared artwork, frame services, bonus masks and validation

R4 names the common routines that connect the title sequence, ordinary
fighting and both bonus games. It also recovers the three mask operations
at `$1BEF0..$1C18E`, the disk-DMA interrupt at `$24850`, and a short
fight-frame entry at `$6530` that had remained raw data.

The maintained evidence is
[shared-runtime.cnf](../disassembly/annotations/shared-runtime.cnf) and the
preserved opcodes in [ikplus.asm](../source/ikplus.asm). Addresses below are
runtime addresses, with an image origin of `$600`. This chapter describes
static instruction and data analysis; it does not claim a new playthrough.

## Artwork changes layout during startup

R10's [artwork-preparation audit](artwork-preparation.md) supplies the exact
register contracts, finite arithmetic models and independent bank hashes
behind this overview. It also distinguishes the startup signature gate
from the packed-art wrapper's separate once flag. The
[counted-name record guide](counted-name-records.md) identifies loaded data
that the generated mirror bank overwrites, without treating its stored
names as established game routine names.

`ConvertPackedArtOnce` (`$1BCA`) checks the word `ArtConversionDone` at
`$1BC8`, then calls `ConvertPackedWordsToScanlinePlanes` (`$1BF8`) for three
32,000-byte banks:

| Bank | Address | Runtime use |
| --- | --- | --- |
| `BackgroundBitmap` | `$2C5CA` | Clean scene used for display initialization and restoration |
| Sprite sheet | `$1CA5C` | Fish, other scenery, bonus objects and small graphic elements |
| `TitleGraphicsSheet` | `$248CA` | Logo, credits, production card and controls/help panel |

Each bank has 200 rows of 160 bytes. In the stored image, each horizontal
16-pixel group has four adjacent words, one per plane. The converter sends
those words to offsets 0, 40, 80 and 120 in the 160-byte scratch row at
`$1C36`, advancing the destination word position for twenty groups. It then
copies all eighty scratch words back to the same source row.

This is a reversible word rearrangement, not image decompression. It
explains why decoding untouched file bytes as the runtime plane layout
produces misleading graphics. The title panels and mouth-opening visitor
were identified after reproducing the conversion. `A0` and `A5` finish at
the input bank's base plus 32,000. The wrapper sets its flag before the
three bank calls; later nonzero-flag entries return without converting.
The mirror builder has no such local flag. Startup's separate signature
gate protects both paths; deliberately invoking the mirror helper twice
changes already converted normal offsets, without establishing that an
ordinary startup repeats it.

`CopyBackgroundToBothScreens` (`$1CD6`) copies 16,000 words from the converted
background to both fixed framebuffer addresses, `$70000` and `$78000`.
It initializes their pixels without allocating memory, exchanging the
buffer pointers or clearing collision masks.

## Frame waits and drawing services

| Entry | Role | Important contract |
| --- | --- | --- |
| `$6530`, `DrawFightFrameWithoutMessages` | Restore, draw fighters and shadows, then publish a frame | Recovered body has no established direct caller in the current index |
| `$656C`, `DrawFightFramesUntilHoldExpires` | Keep refreshing during scene messages and result holds | Tests `SceneHoldVBlanks` after drawing, so it draws once even when the counter starts at zero |
| `$773C`, `WaitVBlankTicks` | Wait for changes of `MasterVBlankTick` | Mode zero returns immediately; otherwise a requested count of zero still waits for one counter change |
| `$6C22`, `DrawFightSpeedBadge` | Update the speed indicator in both framebuffers | Table index is `FightSpeedSelection - TimingAdjustment` |
| `$6C42`, `DrawFixedHudBadge` | Use fixed artwork with the same HUD copying body | Draws at a different horizontal offset |

The scene-hold byte is `$7D1`; VBlank decrements it. The foreground loop
continues to call the appropriate fighter/message path and paced frame
publication while waiting. This is distinct from the busy wait at `$773C`,
which watches the low refresh-counter byte while interrupt work continues.
For a positive count, that helper decrements after each observed change.
It uses `D0.B` and consumes `D1.W`, without saving registers.

The inner poll does not recheck mode. It counts unequal byte observations,
so several intervening increments can count once, 256 can alias the same
byte, and another routine's write can also release the wait. The R9
[timing guide](frame-timing.md) distinguishes this from elapsed VBlank counts
and records the separate active-service, fight-clock and publication gates.

The HUD copying body draws two adjacent word columns, **five scanlines
high**, into both buffers. `$6C54` supplies D6=5 and the shared painter
subtracts one before its DBF loop; R8 corrects the earlier six-row wording.
The byte at `$612` is now named `TimingAdjustment`: its loaded and explicitly
startup-cleared value is zero. No nonzero setup or hardware-standard identity
is established by the reviewed paths.

## The random generator reads live memory

`RetailRandomByte` (`$785C`) calls `AdvanceRetailRandomWord` (`$786A`) and
masks all but the lowest eight bits of D0. The title wrapper at `$2E94`
uses the same core without that byte mask. R8's [random-service audit](random-service.md)
checks all 38 decoded calls to these three entries and gives exact pseudocode.

The word cursor at `$92E` increments, and state words at `$7856/$7858/$785A`
add `$1B1/$23B/$2B3`. Both indexed byte reads use signed word indices, with
bases `$785C` and `$785C+100`. Their possible addresses are not confined to
a 256-byte table or even to the supplied loaded image. Mutable state can
itself be read: for example, cursor `$FFFF` addresses the newly updated low
byte of state C. A loaded-file snapshot is therefore not a complete replay.

The first byte load and subsequent byte arithmetic retain the cursor's
high byte in D0.W. `SUB.B RandomLookupCursor.W,D0` at `$789C` subtracts the
**high** cursor byte at `$92E`, not its low byte at `$92F`. Unsigned word
multiplication and word-sized state operations follow, and the core clears
D0 bits 16..31 before returning. D3/A0 are saved and restored.

The session clear of `$650..$98B` resets the cursor but excludes the three
seed words. The core does not exclude interrupts. Its bounded arithmetic
model assumes an uninterrupted call and supplied memory; call order,
refresh timing, live contents and possible interleavings remain relevant.
The stores change data words, not the generator's own opcodes.

## Shared bonus state and velocity helpers

Both bonus games use the same ten-entry parallel arrays. Ball creation
uses four slots, while slot 4 carries the shield through shared physics;
the bomb game assigns two slots to parent bombs
and eight to fragments. Position and velocity halves live in separate byte
arrays, as detailed in [bomb-bonus.md](bomb-bonus.md).

`InitializeBonusState` (`$BA02`) takes the **highest slot index, inclusive**,
in `D1.W` and clears ten fields for that prefix:

| Cleared fields | Byte arrays per slot |
| --- | ---: |
| Active flags | 1 |
| X and Y velocity, integer and fractional halves | 4 |
| Sprite kind and gravity | 2 |
| X integer, X fraction and Y integer | 3 |

**Y fraction is left untouched.** Floor height, sprite phase, bomb state
and saved drawing pointers are also outside this selective reset. A general
zero-initialization of an imagined object structure would change its behavior.

The negation helpers at `$BEB2/$BEDA` complement the fractional and integer
bytes and propagate the add-one carry into the integer byte. The halving
helpers at `$BF02/$BF20` perform `ASR` on the signed integer byte followed
by `ROXR` on the fraction. Together these implement an arithmetic right
shift of the signed 16-bit value. A negative odd raw value rounds downward.
The slot index in `D1` is unchanged by these four helpers.

`ClearBonusPresentation` (`$B8FE`) sets the three fighters to empty pose
`$57`, sets their anchors, hides the message and shield display, clears the
hold byte and calls the frame service twice. Both services can call
`SelectShieldPose` when `BonusPlayerHit` is zero, so they can overwrite
the poses/positions that the helper just initialized. At the early call
from `$B714`, this occurs before the turn initializes its player slot and
shield state. The exact inherited-slot aliases and later pointer clear
are documented in [ball-bonus-contracts.md](ball-bonus-contracts.md).

`QueueBonusReactionSound` (`$BA5A`) maps pose `$2E` to sound `$0D` and pose
`$2A` to sound `$0E`, with a three-service-tick delay. The sample IDs remain
numerical.

## Sprite drawing, floor shadows and restoration are separate

The entry at `$C164` is now named **`DrawAllBallShadows`**. R3 called it
`DrawBonusBall`, but its instructions visit slots 3 through 0 and invoke the
floor-shadow helper. `DrawAllBallSprites` at `$C2C6` is the separate loop
that paints the actual ball graphics.

| Entry | Actual operation |
| --- | --- |
| `$C164` | Draw four floor marks with base `VBlankFramebufferPtr + 30720 - 4` |
| `$C188` | Restore a saved shadow's eight four-byte strips in one plane, then enter the shadow drawing path |
| `$C1E4` | Select an eight-row floor mask from object height, align it to X and clip it at the edges |
| `$C2C6` | Select ball art using sprite-kind stride `$6E0` and phase stride 2; draw eleven rows |
| `$B97A` | Draw the shield in 23-row columns, with a possible second adjacent column |
| `$1BC16` | Append a six-byte restoration record, then fall through into `ComposeMaskedPixels` |

In bomb mode the shadow helper records its destination only when the
object's horizontal velocity is nonzero. Vertical movement alone does not
satisfy that test. The ball-painting loop stores its **input framebuffer
base** in `BonusObjectPreviousFramebuffers`; the shared painter restores
`A1` before returning, so that stored value is not the adjusted destination.

The shared sprite painters perform CPU word/longword pixel operations;
their retained `BlitMaskedObject`/`ApplyBlitterXCorrection` spellings do
not indicate hardware Blitter use. They take a row count in `D6` and
subtract one before their `DBF` loop. Ball painting with `D6=11` paints
eleven rows. The separate
collision routine also subtracts one before its loop, so its ball caller
tests eleven rows before clipping. R7 corrects the earlier twelve-row claim;
[collision-contracts.md](collision-contracts.md) follows the exact caller,
clipping and return paths. Scenery
cleanup uses a different contract: `RestoreSceneryStrip` takes a raw DBF
count and restores `D6+1` rows. The detailed examples are in
[scenery-control.md](scenery-control.md).

`RecordRestoreEntryAndComposePixels` receives the already adjusted loop
count. It writes destination `A1.L` and height `D6.W+1` at the current list
cursor, advances by six bytes and falls straight into the painter. Outside
`InVBlankService`, incoming nonzero `D0.W` selects recording independently
of secondary-mask capture. The interrupt-context gate disables both;
the outer routine preserves D0–D7/A0–A6, including the input A1 and D6.

The list reader has a different counter contract. It stops on a zero
destination or zero whole row word, then uses `word & $7F` directly in DBF:
it restores `(word & $7F)+1` rows. For ordinary recorded heights 1–127,
that is one more row than was painted. It processes at most 59 records
and clears a 360-byte prefix afterward. Neither append path checks
capacity or writes a following terminator. Clearing the prefix does not
reset `RestoreListCursor`; publication at `$6602` does that separately.

`RestoreLowerSceneAndResetLists` (`$ADAE`) restores both lower screens
and clears only the first six bytes of each list. The larger stored zero
areas are not evidence of a checked allocation. R8's
[sprite-contracts.md](sprite-contracts.md) gives the pointer pairs,
record lifecycle, exact clipping/rotation formulas and caller examples.

## Four physical collision masks and three newly decoded operations

`ClearAllBonusCollisionMasks` (`$96E0`) clears four 8,000-byte blocks at
`$66E20`, `$68E20`, `$6AE20` and `$6CE20`. Each one is a 320-by-200 one-bit
bitmap with a 40-byte row stride. They form two buffer pairs; the active
read pointers are at `$96CC/$96D0`.

The first active mask represents the fighter. The second represents the
shield in the ball bonus and the kick strip in the bomb bonus. The existing
name `ShieldCollisionBufferPtr` reflects the first mode; its storage is
reused in mode 7. Clearing is explicit: `ClearFortyByteRows` (`$9722`) writes
ten zero longwords per row, and each caller supplies `D7=199`.

The three recovered routines below take `A0` as a one-word-wide mask,
`A1` as the destination framebuffer base, `D1` as pixel X, `D2` as Y and
`D6` as the **number of rows**. They read only the word at A0 per row,
with source and four-plane display rows advancing by 160 bytes. They use
fixed edge clipping and the four-byte left correction; A5 does not select
a stencil. The clear entry masks Y to twelve bits, while the OR entries
mask it to eight. They clobber working registers rather than saving the
caller's coordinates and pointers.

| Entry | Effect |
| --- | --- |
| `$1BEF0`, `ClearSpriteSilhouette` | Invert the shifted mask and AND it into all four planes, clearing selected pixels |
| `$1BFA8`, `OrBackgroundThroughSpriteMask` | Select original background pixels through the mask and OR them into the destination |
| `$1C076`, `OrBackgroundAndTestSpriteContacts` | Perform that same OR operation while accumulating intersections with the two active collision masks |

The OR operation has no destination-clearing step and cannot be substituted
for a general masked copy. Clearing then ORing with matching geometry can
perform that copy; the standalone `$1BFA8` entry has no identified decoded
direct caller. In the third helper, `D3` accumulates fighter-mask bits and
`D4` accumulates shield/kick-mask bits. These are bitwise results, not pixel
counts. Fully rejected offscreen draws return both as zero; partially
clipped draws still test the retained pixels. The one-bit contact pointers
advance by 40 bytes per row. D2 is scratch because the early rejected path
does not consistently return the combined contact value there.

The conversion to a one-bit address uses the **flat adjusted display
pointer**: `o=destination & $7FFE`, followed by
`40*floor(o/160)+(o%160)`. At accepted left-edge coordinates this differs
from a simple `40*Y+column` formula because the four-byte correction has
already crossed the display-row boundary. The exact consequences and
bounded arithmetic checks are in [sprite-contracts.md](sprite-contracts.md);
they are not a claim of an observed gameplay defect.

## Startup disk service

`CheckStartupDiskSignature` (`$2475C`) installs a level-1 disk-DMA completion
handler, reads raw data into `$78000` and examines aligned variants of
the word patterns `$8944` and preceding `$2444`. The status word at `$61A`
becomes zero on a match and `$FFFF` otherwise. The listing preserves the
check. R7's [exception-transfer audit](exception-transfers.md) qualifies
the interrupt path: its sole decoded caller at `$180A` inherits
`SR=$2700`, and no intervening code lowers that CPU mask. The disk source's
`INTENA=$C002` does not admit level 1 while the CPU remains masked.

If the completion word stays zero, the nested polling counters perform
21 × 65,536 tests before falling through. DMA can operate during that
interval, so the later signature tests do not require the completion
handler to have executed. The routine disables the disk interrupt source
at `$247E6`; startup replaces vector `$64` at `$1956` before lowering the
CPU mask at `$1A26`. The source establishes an installed handler and a
bounded wait, not a demonstrated interrupt-driven completion on this call.

`StartupDiskDmaInterrupt` (`$24850`) saves `D0/A6`, acknowledges interrupt
bit 1, sets `StartupDiskDmaComplete` at `$248C8`, restores registers and
returns with `RTE`. The apparently redundant initial request-register read
is retained; D0 is subsequently replaced by the constant 2. This is the
contract if the handler is entered, not an ordinary `RTS` subroutine.

The status word has two later consumers. R5 established the round-result
path: `$5EB8` tests `$61A`, and failure causes `$5EC0` to replace the pending
ordinary return address with `$F8A`. When `ResolveFightRound` eventually
returns at `$61D2`, it enters `ParkMainExecution`; interrupt services remain
possible. This store neither saves the old return address in `$648` nor
sets the freeze flag. See [round-results.md](round-results.md) for the work
between the status test and that delayed return.

R7 also follows `$117C/$1180`: sign-extended absolute-short `$FE4A` plus
decimal 2000 addresses `$61A`. After a `FightTimeBcd=$26` comparison,
nonzero status writes auxiliary hold 200 and message ID 24. These stores
can repeat while the time byte stays `$26`; decrementing the hold still
requires mode 1 and slot 0's move other than `$1C`.

The special message renderer has its own gate, masked word ID 24 and
signed hold at most 50. At `$1F46/$1F48` it writes successive longwords from
`$2484` and decrements four instruction bytes at `$1366`, initially
`$4E7533FC`. D0's upper word is retained in the sequential writes. These
are code-modifying operations; a precise visible outcome or elapsed-time
trigger has not been proved. The full gate, caller and write inventory is
in [exception-transfers.md](exception-transfers.md).

The same audit recovers the adjacent residual drive-line sequence at
`$24890..$248C8`, with three internal calls to a 65,536-iteration delay.
It follows the live helper's RTS at `$2488E`, and no external entry has
been established. The completion word at `$248C8` remains data.

## Why the new symbol-address check matters

The periscope cleanup ends with a six-byte `CLR.L` at `$1A320` and an
`RTS` at `$1A326`. Three real drawing instructions nevertheless address the
stencil at **`$1A324`**, inside that final instruction sequence. Its bulk
bitmap follows at `$1A328`.

IRA moves the interior label to `$1A320` and compensates each use with
`+4`. That output can reassemble perfectly while the label itself denotes
the wrong address. R4 therefore emits `SceneryScreenStencil EQU $1A324`
and normalizes the three audited references. The explanatory stencil
banner is attached to `$1A328`, where IRA can preserve it outside an opcode.

`verify.py` now asks vasm for its complete symbol listing and compares
every maintained `LABEL` or `SYMBOL` against the value actually assembled.
The test accepts both address labels and equates. Whole-image length,
SHA-256 and optional byte comparison remain separate requirements. Together
the checks protect the original bytes and the public address map; they do
not prove every gameplay interpretation.

The memory-rotate finishing pass also now decodes seventeen verified title
instructions in addition to the 333 shadow-filter instructions retained
from R3. It is restricted to four audited intervals and expected counts.
It does not scan arbitrary graphic data for instruction-like words.
