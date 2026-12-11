# Reader's guide

Use the [final reference and navigation guide](reference-guide.md) as the main
entry point. It explains the evidence levels and links every R66 index.

## A quick route through the program

1. Read [game modes, fight passes and round flow](game-modes-and-round-flow.md).
   Start in the source at `DispatchGameMode` and follow `StepFightRound`.
2. Read [startup, interrupts and frame publication](startup-interrupts-and-frames.md).
   This separates foreground work from VBlank service and display publication.
3. Read [runtime state layout](runtime-state-layout.md) before interpreting
   mutable fields. Most fighter state is stored in parallel arrays.
4. Read [fighter input and animation](fighter-input-and-animation.md),
   [fighter drawing and restoration](fighter-drawing-and-restoration.md), and
   [fighter contact and scoring](fighter-contact-and-scoring.md) as three
   separate stages.
5. Use [title, scenery and bonus games](title-scenery-and-bonus.md) for the
   non-fight modes, then open the detailed ball, bomb, title, and water chapters.

For a task-specific path, use [recommended reading routes](reading-routes.md).
The focused sound route connects the low-level audio machinery to the
[ball/shield bonus sound design](ball-shield-sound-design.md) and its separate
[evidence record](ball-shield-audio-evidence.json).
For exact entry labels and source lines, use the
[subsystem map](subsystem-map.md) or [landmark index](landmark-index.tsv).

## Reading rules

The source is in original address order, not conceptual order. A label can name
an internal stage or data item and is not automatically a public subroutine.
Inline hexadecimal comments preserve original addresses and encodings.

Keep these distinctions while reading:

- foreground service, fight pass, VBlank service, animation entry, and display
  frame;
- physical framebuffer allocation and its current display/drawing role;
- move, animation cursor, visible pose, and contact shape;
- round points, packed-BCD numerical score, and score graphics;
- stored record, valid selector, final exclusive boundary, terminator, padding,
  and null entry.

The checked definitions are in the [glossary](glossary.md). Exact physical
ranges and record shapes are in the [data-layout index](data-layout-index.md).

## Evidence and uncertainty

Comments combine exact storage facts, code-established behavior, and selected
runtime observations. These are not the same kind of evidence. Names beginning
with `Unresolved` deliberately stop where the evidence stops. Read
[naming and uncertainty](naming-and-uncertainty.md) and
[current status and limits](current-status.md) before turning an interpretation
into a stronger claim.

## Detailed lookup

- [Address map](address-map.md) — large address ranges and stored regions.
- [Subroutine index](subroutine-index.md) — callable and subroutine-like labels.
- [Control-flow index](control-flow-index.md) — direct calls and computed
  transfers.
- [Source index](source-index.json) — machine-readable labels and source lines.
- [Symbol index](symbol-index.tsv) — maintained symbol inventory.
- [Static-table catalog](static-table-catalog.json) — exact stored shapes,
  selector domains, markers, and boundaries.
