# Naming and uncertainty

The source uses reconstructed technical names. They are not recovered author
symbols. A good name says what the program establishes and stops before it
invents a purpose.

This audit removes the last **42 automatic `LAB_*` and `EXT_*` names** from the
maintained source. Seven are locations inside the loaded image. Thirty-five are
absolute addresses outside it. Every replacement is tied to an exact runtime
address and one of three evidence levels:

1. an exact physical allocation or screen coordinate;
2. an exact producer or address expression;
3. an address and operand width whose gameplay purpose remains unresolved.

The complete mapping is in
[`naming-audit.json`](naming-audit.json). The source authority is
`disassembly/annotations/editorial-naming-uncertainty.cnf`.

## How to read the names

### Descriptive names are claims with limits

`FramebufferA` means the fixed 32,000-byte allocation at `$70000`.
It does not mean that this buffer is always displayed, always drawn into, or
always owned by one subsystem. Runtime pointers decide those roles.

Likewise, `PrimaryContactMaskBufferA` and
`PrimaryContactMaskBufferB` identify two physical one-bit images. Which one is
read and which one is written can alternate. Title presentation also reuses
part of `PrimaryContactMaskBufferB` as history workspace. A physical name does
not promise exclusive ownership.

Names such as `TitleCardPlane2Row99` are coordinate aliases into
`FramebufferA`. They do not describe separately allocated buffers. The address
encodes the plane, row and x coordinate:

```text
screen address = framebuffer base + row*160 + plane*40 + x/8
```

For the title aliases in this pass, `x=80` pixels. For example,
`TitleCardPlane2Row99` is `$70000 + 99*160 + 2*40 + 10 = $73E3A`.

### `Unresolved` is deliberate

Six fields now have stable address-based names:

| Address | Name | Established fact | Not established |
| --- | --- | --- | --- |
| `$062C` | `UnresolvedStartupWord062C` | Startup clears a word | A field-specific reader or purpose |
| `$08DA` | `UnresolvedBonusByte08DA` | Ball-bonus setup stores byte value 3 | A dedicated reader or meaning |
| `$0903` | `UnresolvedSessionByte0903` | Session setup clears one byte | Membership of the following occupancy map |
| `$1885A` | `UnresolvedSceneryByte1885A` | Basic-event placement clears it | An event-specific role |
| `$1885B` | `UnresolvedSceneryByte1885B` | Scenery reset clears it | A dedicated reader or role |
| `$1885C` | `UnresolvedSceneryByte1885C` | Scenery reset clears it | A dedicated reader or role |

The prefix prevents a generated number from looking meaningful while also
preventing a guess such as “flag”, “counter”, or “timer”. The address remains in
the name because that is the stable identity of the storage.

`SceneryGroupDefaultByte` at `$1885D` is slightly different. Its producer is
known: the code stores `BasicSceneryGroupDefaults[group]`, and all four normally
loaded entries are zero. No dedicated reader establishes what that stored byte
was intended to control. The name therefore records the producer, not a
purpose.

A broad computed read, such as a random-memory sample, is not enough to assign
a field-specific role. Adjacency is also not evidence that neighbouring bytes
form one record.

## Physical framebuffer names

The two main screen allocations are:

| Name | Range | Shape |
| --- | --- | --- |
| `FramebufferA` | `$70000..$77CFF` | 200 rows × 160 bytes |
| `FramebufferB` | `$78000..$7FCFF` | 200 rows × 160 bytes |

Each row contains four consecutive 40-byte bitplanes. The A/B suffix identifies
physical storage only. It avoids misleading names such as “front”, “back”,
“display”, or “draw”, because those roles change when pointers are published.

`FramebufferAEnd` at `$77D00` is the exclusive end of the first allocation.
`FramebufferABaseMinus2` and `FramebufferBBaseMinus2` are intentional
arithmetic anchors used by the spider painter. They are not headers, guard
bytes, or hidden allocations.

The foam names use the same rule. For example,
`FramebufferAPairedFoamBase` and `FramebufferBPairedFoamBase` are corresponding
fixed destinations in the two physical screens. They do not imply separate
objects in memory.

## Contact-mask and title work buffers

Four 8,000-byte buffers store 320-by-200 one-bit images:

| Name | Address |
| --- | ---: |
| `PrimaryContactMaskBufferA` | `$66E20` |
| `PrimaryContactMaskBufferB` | `$68E20` |
| `SecondaryContactMaskBufferA` | `$6AE20` |
| `SecondaryContactMaskBufferB` | `$6CE20` |

The primary and secondary names describe the two collision-image classes used
by the bonus systems. A/B again identifies physical storage, not permanent
read/write ownership.

`TitlePreviewCaptureMaskBase` at `$67FA0` is a separate fixed title-preview
capture area. The preview loop clears 3,520 bytes there and later decimates its
one-bit fighter image into smaller title replicas.

## Signed address expression

`StartupDiskCheckFailedMinus2000` is not memory owned by the game. It is the
signed longword value `$FFFFFE4A`, written in the source because the original
instruction uses absolute-short addressing:

```asm
LEA     StartupDiskCheckFailedMinus2000.W,A0
LEA     (2000,A0),A0
```

The 68000 sign-extends `$FE4A` to `$FFFFFE4A`. Adding 2000 reaches
`StartupDiskCheckFailed` at `$061A`. Naming the expression makes the arithmetic
clear without pretending that `$FFFFFE4A` is a runtime object.

## Internal entries and residual code

Other descriptive labels in the source can name an internal loop, stage, gate,
join, or return. A label does not by itself claim an independent calling
contract. The direct-call and computed-transfer inventories remain the source
for established entry points.

Similarly, `Residual…` means that a coherent code path has no established
normal entry in the current analysis. It does not prove that the bytes are dead
or unreachable under every possible machine state.

## Historical names

The R15 label-audit files preserve `LAB_*` and `EXT_*` identifiers because they
are frozen provenance records for the earlier disassembly. They should be read
as historical identifiers, not as the current source vocabulary. The R62
mapping in `naming-audit.json` connects every one of the 42 remaining automatic
names to its stable current name.

The pre-normalization `disassembly/ikplus-annotated` listing still contains four
older `LAB_*` address-expression artifacts. The source finisher deterministically
rewrites those to `CallTitlePresentationFromModeDispatch+2`, `$3D52`,
`BackgroundBitmap-2`, and literal pointer values. They are not definitions in
`source/ikplus.asm` and are outside this 42-name inventory.

The exact comments replaced or extended by this audit are preserved in
[`research-history/naming-uncertainty-r61.json`](research-history/naming-uncertainty-r61.json).
