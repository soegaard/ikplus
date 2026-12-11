# Glossary

These terms describe this reconstructed Amiga program. Several ordinary words
have narrower meanings here, so the contrast line is part of each definition.

## Execution and timing

### Foreground service

One non-interrupt activity selected by GameMode.

**Keep separate from:** A VBlank service or one animation entry.

### Fight pass

One paced visit to StepFightRound and its update/draw/contact sequence.

**Keep separate from:** A video frame; one pass can span several VBlanks.

### VBlank

The vertical-blanking interrupt and its display-refresh clock.

**Keep separate from:** Every foreground update or every animation step.

### Video frame

One display refresh shown by the hardware.

**Keep separate from:** A fight pass or a stored animation entry.

### Animation entry

One indexed pose, X-step and flag tuple in the parallel streams.

**Keep separate from:** Elapsed time measured in display frames.

### Interrupt service

Code entered through an installed exception vector and returned with RTE.

**Keep separate from:** An ordinary JSR subroutine.

### Frame publication

The pointer/state change that makes a completed framebuffer the display source.

**Keep separate from:** Drawing into the other physical allocation.

### Computed transfer

A JSR or JMP whose target is loaded from a table or register.

**Keep separate from:** A direct call whose target is encoded in the instruction.

### Callback

A routine address selected and called through a register for a local role.

**Keep separate from:** Proof that the target is a general public API.

## Fighter and scoring

### Fighter slot

Index 0, 1 or 2 used across the fighter parallel arrays.

**Keep separate from:** A pointer to one packed fighter structure.

### Move ID

Selector for a move sequence or request.

**Keep separate from:** A visible pose or an animation-stream cursor.

### Animation cursor

Index into the pose, displacement and flag streams for the active move.

**Keep separate from:** A video-frame count.

### Pose ID

Selector for visible fighter artwork and pose-dependent tables.

**Keep separate from:** The move that produced the pose.

### Contact-shape ID

Selector for up to six target contact anchors.

**Keep separate from:** The target sprite or visible pose itself.

### Pair geometry

Encoded distance/facing relationship for one fighter pair.

**Keep separate from:** A successful hit or a contact-shape selector.

### Hit class

One- or two-point consequence selected after contact reach succeeds.

**Keep separate from:** The earlier working-register branch class.

### Reaction move

Move request installed after an accepted blow.

**Keep separate from:** The sound ID or floating award image.

### Round points

Ordinary byte count used for pips and round completion.

**Keep separate from:** The packed-BCD numerical score.

### Numerical score

Three packed-BCD byte pairs used for digits and standings.

**Keep separate from:** Round points or a floating award selector.

### Floating award

Temporary image selector and screen state shown after a hit.

**Keep separate from:** Proof that the numerical increment has the same printed value.

### Coarse X

Fighter and bonus horizontal unit equal to two screen pixels before painter offsets.

**Keep separate from:** A raw byte offset in a 40-byte bitplane row.

## Graphics and display

### Framebuffer

One physical 32,000-byte four-plane screen allocation.

**Keep separate from:** Its temporary display or drawing role.

### Drawing buffer

The framebuffer currently receiving new drawing.

**Keep separate from:** A permanent physical allocation; the role alternates.

### Display buffer

The framebuffer currently published to the bitplane pointers.

**Keep separate from:** A permanently front-named allocation.

### Bitplane

One one-bit component of the Amiga planar image.

**Keep separate from:** A packed pixel byte containing all colors.

### Planar scanline

A prepared 160-byte row: four consecutive 40-byte plane rows.

**Keep separate from:** A one-bit contact row, which is only 40 bytes.

### Contact image

A one-bit 40-byte-per-row mask used for overlap tests.

**Keep separate from:** The visible four-plane fighter artwork.

### Restoration record

Six-byte entry describing a screen strip to copy back from the clean background.

**Keep separate from:** A complete saved bitmap.

### Copper list

Stored coprocessor instructions that wait on raster positions and write hardware registers.

**Keep separate from:** 68000 code or a CPU-side palette table.

### Palette patch

A CPU write to mutable color words that a later Copper MOVE can publish.

**Keep separate from:** An immediate hardware color change in every case.

### Glyph index

Game-specific font-table selector.

**Keep separate from:** ASCII or another external character encoding.

## Data and tables

### Parallel array

One field stored for several slots in a separate array.

**Keep separate from:** A packed array of multi-field records.

### Split 8.8

Integer and fractional bytes stored in separate parallel arrays.

**Keep separate from:** One adjacent signed 16-bit word.

### Q6 coordinate

Word with six fractional bits used by title particles.

**Keep separate from:** The bonus-object split 8.8 representation.

### Packed BCD

Two decimal digits encoded in the high and low nibbles of one byte.

**Keep separate from:** A binary integer with the same printed digits.

### Selector domain

The values a documented consumer can legally use to choose records or handlers.

**Keep separate from:** Every physically stored slot.

### Stored slot

A physical table position present in the image.

**Keep separate from:** Proof that normal control flow selects it.

### Exclusive boundary

The first value or address after a range.

**Keep separate from:** A terminator consumed as part of the range.

### Sentinel

A distinguished value tested by a consumer to change or stop processing.

**Keep separate from:** Any zero, padding byte or final boundary.

### Terminator

A sentinel that ends a scanned stream or list.

**Keep separate from:** A fixed-count table end or unused slot.

### Padding byte

Stored byte retained for alignment or shape but not selected as a logical entry.

**Keep separate from:** A terminator unless the consumer tests it.

### Null pointer slot

A fixed pointer-table entry whose value is zero.

**Keep separate from:** The end of the table unless scanning code says so.

### Physical allocation

A fixed memory range identified independently of its current role.

**Keep separate from:** A front/back, read/write or display/draw ownership claim.

## Evidence and naming

### Source label

Maintained symbolic name attached to an exact runtime address.

**Keep separate from:** Proof of the original author name or intent.

### Reconstructed name

Editorial name based on established storage or control-flow behavior.

**Keep separate from:** Recovered author source.

### Established address role

A name limited to a verified physical location or producer/consumer relationship.

**Keep separate from:** A stronger gameplay purpose not shown by the code.

### Static candidate

Target or table entry present in decoded data and reachable by the documented selector arithmetic.

**Keep separate from:** Proof that normal gameplay selects it.

### Observed runtime behavior

Effect recorded by a retained emulator experiment.

**Keep separate from:** A conclusion established only by static analysis.

### Unresolved field

Address and access width are known, but a narrower purpose is not established.

**Keep separate from:** An invitation to infer a flag, timer or counter from adjacency.

### Evidence baseline

Separate historical archive containing raw captures and replay artifacts.

**Keep separate from:** The lean source/reference package.

### Source edition

Complete reconstructed assembly plus maintained comments, indexes and source-only checks.

**Keep separate from:** A bootable ADF or the historical evidence archive.
