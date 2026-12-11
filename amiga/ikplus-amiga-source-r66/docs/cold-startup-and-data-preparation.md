# Cold startup and one-time data preparation

The program has a **common startup path** and a **cold-only preparation path**.
Both paths take control of the machine, reset session state and enter the title.
Only the cold path builds persistent tables and changes stored artwork.

## Cold and warm startup

`InitializeGameMachine` always performs these first steps:

1. replace the supervisor stack with `$500`;
2. mask CPU interrupts;
3. publish black colours;
4. disable game DMA and custom-chip interrupts;
5. clear `TimingAdjustment`.

It then tests `StartupInitializedSignature` against `$01010202`.

- A match skips the cold-only block.
- A mismatch stores the signature and runs the cold-only block.

The signature is written **before** the cold-only calls. It says that startup
was entered, not that every later conversion completed.

The original retail disk-signature call remains in this cold path. Its boot
behaviour is still a separate, deferred investigation.

## Cold-only order

The cold path performs these operations in order:

```text
build mirrored fighter data
initialize scenery state
reorder three stored art banks
clear the background floor-shadow rows
install game interrupt vectors
clear hardware colours 0..15
copy the background to both fixed screens
build the default high-score arrays
```

After this block, cold and warm startup join the same session reset.

## Default high-score rows

The stored initials input contains 51 records of three bytes. Cold startup
subtracts `$30` from each byte and writes the results to three parallel
51-byte glyph arrays.

```text
visible rows:     0..49
workspace row:       50
```

Byte `$3C` becomes font glyph `$0C`, which is the dot used in the message.
The converted bytes are font indexes, not ASCII.

The loop also clears every candidate marker and high score byte. Its packed-BCD
low-byte sequence is:

```text
00, 99, 98, 97, ... , 50
```

The table stores scores in hundreds, so those values represent 0, 9900,
9800, and so on. After the loop, row 0 is changed to high/low bytes `01/00`,
which represents 10000 points. The final row 50 remains the 5000-point
insertion workspace.

Seven further `ADM` records follow the 51 records. The initializer does not
read them, and no other normal consumer has been established.

## Reordering stored art

`ConvertPackedArtOnce` handles three banks:

| Bank | Address range | Size |
| --- | --- | ---: |
| Background | `$2C5CA..$342CA` | 32,000 bytes |
| Sprite bank | `$1CA5C..$2475C` | 32,000 bytes |
| Title sheet | `$248CA..$2C5CA` | 32,000 bytes |

Each bank is 200 rows of 160 bytes. A stored row contains twenty groups of
four words:

```text
P0 P1 P2 P3   P0 P1 P2 P3   ... twenty groups
```

The runtime layout needs four complete 40-byte plane spans:

```text
20 P0 words   20 P1 words   20 P2 words   20 P3 words
```

A 160-byte scratch row holds the full reordered row before it is copied back.
This prevents an early output write from destroying source words that have not
yet been read. The operation is a word permutation. It does not decompress or
recolour the artwork.

`ArtConversionDone` starts at zero. The converting path stores `$FFFF` before
changing the first bank. Any later nonzero value skips all three banks.

## Copying the prepared background

After conversion and the floor-shadow clear, `CopyBackgroundToBothScreens`
copies the complete 32,000-byte background to:

```text
$78000
$70000
```

The routine fills screen memory. It does not publish a display pointer and it
does not clear the separate one-bit contact images.

## Building the opposite fighter facing

`BuildMirroredFighterGraphics` performs three jobs.

### 1. Pose pointers

There are 96 pose-table entries. Zero entries stay zero. A nonzero normal
relative pointer receives `$F600` to name the generated mirror list. Both
normal and mirrored values are later resolved from base `$48220`.

### 2. Floor shadows

There are eight shadow rows for each of 96 pose slots: 768 rows in total.
Each row is five words, or 80 pixels. Mirroring reverses both:

- the order of the five words;
- the bit order inside every word.

### 3. Fighter packet lists

A nonzero pose pointer selects one packet list. For every packet header,
startup converts the normal offset in place, masks the row count with `$7F`,
and creates a mirrored header.

A zero masked count ends the list and creates a zero/zero mirrored terminator.
For a live row, the three plane words are bit-reversed independently. Their
plane order remains P0, P1, P2; the mirrored header supplies the horizontal
placement.

The generated mirror bank extends beyond the loaded executable image. It is
runtime output in RAM, not additional file data.

## Offset helpers

For a stored packet offset `o`, let:

```text
row, remainder = divmod(o, 160)
```

`ConvertFighterPacketOffset` returns:

```text
row * 160 + floor(remainder / 4)
```

Normal stored columns `0, 8, 16, 24, 32` therefore become runtime byte columns
`0, 2, 4, 6, 8`.

For those prepared offsets, `MirrorFighterPacketOffset` keeps the row and maps
column `c` to `8-c`.

`ReverseWordBits` reverses one 16-bit pixel word. It uses sixteen
`ROXR.W`/`ROXL.W` steps. Because the destination accumulator starts at zero,
the result does not depend on the incoming X flag.

## Persistence limits

The packed-art wrapper has its own guard. The mirror builder does not. A second
manual call would convert already converted normal packet offsets again. The
normal startup path avoids that by skipping the whole cold block when the
startup signature matches.

This chapter describes the instruction and table contracts. It does not claim
that an interrupted cold start, a repeated manual entry, or the deferred retail
disk path has been observed in normal play.
