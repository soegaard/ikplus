# Title preview, particles, puzzle and panels

This chapter explains the title presentation below the top-level stage dispatcher.
It covers the miniature fighters, particle field, production-card puzzle, palette
animation, logo, credits and help panel.

The title uses several independent clocks and counters. Do not treat one call to a
stage handler as one displayed video frame.

## Preview fighters and history masks

The foreground title loop updates three ordinary fighter slots. It captures a
one-bit fighter mask after selected updates and stores the result in a sixteen-slot
ring at two sizes:

| Form | Size | Bytes per slot | Normal bank |
| --- | ---: | ---: | --- |
| Large | 160×40 | 800 | `$68E20..$6C01F` |
| Small | 80×20 | 200 | `$6C020..$6CC9F` |

The matching reflected banks begin `$F1E0` bytes later. The capture routine writes
slot `TitlePreviewFrame AND 15`.

`InitializeTitleHistoryStorage` clears 4001 longwords. The useful normal banks need
4000 longwords, so the loop also clears four bytes at `$6CCA0`. The preceding
screen clear has already blanked the reflected banks.

Capture is enabled progressively. The unsigned group `TitlePreviewFrame>>4`
admits slot 0 at frame word 0, slot 1 at 16 and slot 2 at 32. Group 4 and later
admit all three. This gate affects only mask capture; the full fighter body still
draws.

After the VBlank title script finishes, the foreground loop stops creating new
captures. It performs 18 drain visits, allowing blank ring entries to replace old
silhouettes, and exits on visit 19. This is a visit count, not an exact video-frame
duration.

## Replica description tables

Twenty-two entries describe eleven normal and eleven reflected copies. Each entry
selects:

- a ring phase;
- normal or reflected history;
- large or small rows;
- one destination bitplane;
- a fixed destination address.

The selected slot is:

```text
(TitlePreviewFrame + phase) AND 15
```

Height 40 uses the large mask and copies 20 bytes per source row. The ordinary
small entries have height 20 and copy 10 bytes per row. Destination rows remain
160 bytes apart because the title screen uses the normal four-plane screen stride.
There is no clipping and no background-restoration record.

### Down-sampling and reflection

`CompressTitleMaskWords` keeps every other source pixel. It selects bits
14,12,...,0 from two adjacent words and packs them into one word. This is point
sampling, not averaging.

`ReverseTitleMaskWord` reverses all sixteen bits. The capture path also reverses
word order across a row, producing a complete horizontal reflection.

## Title particles

The title has 300 six-word records:

```text
X, Y, dX, dY, previous pixel mask, previous byte offset
```

X and Y use six fractional bits. This format is separate from the bonus games'
split 8.8 fields.

### Choosing velocity

A random word supplies a signed candidate in an unusual way:

```text
bit 15 clear: v = low8
bit 15 set:   v = low8 - 256
```

The range is therefore -256..255, not the range of a sign-extended byte. The code
rejects pairs whose combined magnitude is too small. Its product test compares the
signed low word only; it is not a general speed normalization. The accepted values
are divided by two with `ASR.W`, giving stored velocities -128..127.

### Erase, move and plot

Every visited record first erases its previous plane-3 pixel. A signed stage tick
then controls how many records move:

| Tick | Records moved |
| --- | --- |
| negative or 0..299 | all 300 |
| 300..389 | records 0..24 |
| 390..32767 | records 0..24; their old pixel is restored before movement |

The tick is read separately for each record. The code has no pixel ownership
count, so two particles sharing a bit can erase each other.

Coordinates use fixed bounds:

```text
X = $1540..$397F  → pixel 85..229
Y = $0B40..$257F  → pixel 45..149
```

When an addition leaves a bound, the velocity is negated and added to the failed
candidate. For a normal record this cancels the attempted movement for that visit;
it does not preserve an overshoot distance.

The plotter sets one bit in plane 3 of the fixed `$70000` screen. It remembers the
mask and byte offset needed for the next erase, but does not save the background
colour.

## Stage selection and palette publication

`ResetTitleStageState` clears the stage index, advance request, finished word and
preview-ready word, then copies the 32-byte black palette into the current palette.
It does not clear every title timing field.

`PublishTitlePalette` writes all sixteen current words directly to the hardware
colour registers. The selected stage handler runs afterward. A palette change made
by the handler is therefore published on a later service call.

Normal stage indices 0..31 select handlers. Index 32 marks completion. The table
offset is formed with 16-bit arithmetic and checked as a signed word; malformed
raw indices can therefore alias other addresses. Freeze suppresses the handler
call after the pointer read.

Simple hold handlers compare `TitleStageTicks` as a signed word against 300, 50 or
20. They request advance but do not increment the tick themselves.

## Production-card puzzle

The production card is a 10×6 grid of 60 tiles. Each tile is 16 pixels wide,
13 rows high and has four bitplanes.

Initialization clears the puzzle state and chooses destination stride 7, 37, 13
or 17. All four values are coprime to 60, so repeated addition modulo 60 visits
every destination exactly once.

One reveal call copies one 16×13 tile from the prepared title sheet to the fixed
screen rectangle X80..239,Y61..138. The copy replaces all four planes and uses no
opacity mask.

### Strip scripts

Four parallel arrays supply column, row, length and direction. The direction table
contains absolute pointers in this order:

```text
right, down, left, up
```

A horizontal helper moves one pixel per call and requires sixteen calls for one
tile width. A vertical helper requires thirteen calls for one tile height. The
helpers include the receiving neighbouring tile in their touched range.

When a strip finishes, the dispatcher advances its script index. It detects the
end of the script on the next visit, so a complete script has one final dispatch
visit after its last movement.

Horizontal carries are restarted for every plane and every scanline. Bits never
carry between planes or rows. Vertical movement copies four independent plane
words per scanline.

### Palette and split effects

Puzzle palette entries 9..15 rotate when `MasterVBlankTick AND 3` is zero. Seven
admitted calls restore the original order. The stage dispatcher publishes the
palette before running this update.

The later card split has two 80-call passes:

1. plane 1 moves horizontally outward; plane 0 separates vertically;
2. plane 3 moves horizontally inward; plane 2 moves vertically inward.

Horizontal work runs on every call. Vertical work additionally requires master
tick bit 0. The local 80-call counter does not itself guarantee alternating parity.
The vertical helper has two boundary details: the center source row can feed both
halves, and the second pass reads row 78 without clearing or rewriting that row.

## Palette fade and help-colour stream

The palette fade visits blue, green and red nibbles of all sixteen colour words.
Each differing component moves by one step. A later admitted pass with no remaining
difference requests stage advance.

The help-colour system is a separate eight-word sliding window for palette entries
8..15. Seven zero words before the named stream supply the first window. Ordinary
progression consumes 154 words and stops by cursor limit; eight stored zero words
at the end are not consumed.

A window command uses the high nibble of its final word as a rotation-cycle count.
Each cycle contains eight rotations. The two effective commands request 14 cycles
and 4 cycles. A final stored command sets 3 cycles, but the following cursor-limit
check completes the stage before those rotations run.

## Logo, credits and help panel

These helpers write fixed addresses in the `$70000` title screen. They do not use
the current draw/display pointers.

### Logo

The prepared left half of the title sheet, X0..159,Y0..120, is copied to
X80..239,Y40..160. The copy includes 121 rows and replaces all four planes,
including source colour zero.

### Credits

Two masked credit entries treat source colour zero as transparent. Each draws
41 rows, and the two entries share one boundary row at screen Y102.

The full-credit helper instead copies 81 opaque rows to Y62..142. It then clears
22-row bands at Y40..61 and Y141..162. The lower band overwrites two copied rows,
leaving 79 copied rows.

A later promotion pass ORs planes 0..2 into plane 3. Colour zero stays zero; every
other index becomes `oldIndex OR 8`, selecting the upper half of the palette.

### Help panel

The prepared right half of the title sheet, X160..319,Y0..119, is copied to
X80..239,Y40..159. It is an opaque 120-row, four-plane replacement copy. It does
not use clipping, the scene stencil or restoration records.

## Limits

This chapter describes instruction and table behaviour. It does not turn service
visits into exact elapsed time, prove cycle-exact CPU/Copper interaction or assign
new author names to the title effects. Detailed extraction reports remain in the
older title contract documents.
