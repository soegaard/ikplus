# Editorial conventions for the source listing

The listing should explain what the program currently is understood to do.
Research reports preserve how that understanding was reached. Better
commentary is measured by clarity and accuracy, not by its line count.

## Preserve the program

- Keep the complete assembly in original address order. Use a reading guide
  rather than moving code and tables to imitate a textbook's chapter order.
- A comments-only pass must preserve every noncomment assembly line,
  including labels, directives, operands and address/opcode annotations.
- A typography pass may change EQU separator whitespace and explicitly
  reviewed descriptive-comment prefixes. Audit each such change against the
  preceding edition before pinning the new exact listing hash; do not relax
  the checker to ignore arbitrary assembly whitespace or inline comments.
- Keep verified labels and constants stable. Do not rename an internal
  stage as a callable routine merely to make an index look more complete.
- Preserve unknown data and unresolved names. Readability is not permission
  to infer a purpose that the evidence does not establish.
- Do not fix unusual arithmetic, table values or rendering behaviour as
  part of editing their explanation.

Assembly/hash/symbol verification protects the image. It does not establish
the truth of every comment, so editorial review remains a separate check.

## Use three levels of explanation

### Subsystem introduction

At a useful boundary, explain:

1. **What the player sees:** the visible or audible effect and when it occurs.
2. **How the data is represented:** state, tables, index domains and units.
3. **How the work is ordered:** the main entries and important producer/consumer
   relationships.

Do not repeat this introduction at every inner-loop label. If a subsystem
has no direct visible effect, explain its role rather than inventing one.

### Major routine contract

Use only the fields that help a reader of that routine:

- Purpose and visible effect.
- Inputs, including shared state and incoming condition codes when relevant.
- Returned values and state changed.
- Register effects supported by the actual paths.
- Important boundary cases.
- A short link or path to detailed evidence.

A shared or alternate entry can have a different contract from the apparent
main entry. Do not infer a whole routine's bounds or register preservation
from the nearest label or one save/restore sequence.

### Local comment

Explain the non-obvious consequence: signedness, wrapping, an inclusive
endpoint, retained state, a producer assumption or a drawing-order effect.
A short description of why an operation matters is usually more useful
than a prose translation of its mnemonic.

Keep the instruction sequence visually continuous. A paragraph about the
history of a breakpoint experiment does not belong between each pair of
instructions.

An anonymous field normally needs only a short current-status note: what
writes it, what reads it, and what is not identified. Do not attach a diary
of unsuccessful investigations. A longer explanation is justified by a
genuine representation or aliasing complication, not by research effort.

## Describe data precisely

For a table, record or parallel array, state the useful combination of:

- Element count and element width.
- Index domain and whether bounds are established by the caller.
- Signedness, scale and coordinate origin.
- Sentinel values, flag masks and terminators.
- Producer, consumer and lifetime.
- Overlapping views or aliases that are part of the actual layout.

Use one row per logical record where the original layout permits it. A
derived combined view can explain separate parallel streams without
claiming that the program stores an array of combined records.

Apply the vocabulary in the [reader's guide](readers-guide.md). In
particular, distinguish a move from a pose, a pose from a contact shape,
round points from numerical score, and a fight update from a video frame.

## Separate facts from evidence scope

- State an established local source rule directly, with its input domain.
- Identify a runtime observation as an observation, not a universal result.
- A bounded miss is not proof of unreachability.
- A pre-dispatch breakpoint is not proof that its instruction executed.
- Equal RAM values do not prove that a store was skipped.
- A table-selected image and a numerical score need not represent the same
  number.
- Use the narrowest uncertainty statement that is useful locally. Link to
  [current status](current-status.md) and the detailed investigation for the
  full limitation.

Do not interleave superseded "still unobserved" notes with later positive
evidence. Preserve those notes in the research history, and write one
current explanation at the instruction.

Remove capture names, frame numbers, breakpoint histories and per-trial hit
counts from routine commentary. Keep a bounded observation only when it
materially limits the contract, and link to the evidence report. Do not turn
one successful case into a universal result, or one missed case into dead code.

## R63 whole-listing line contract

R63 applies the following mechanical rules to every maintained full-line
`BANNER` and `COMMENT` directive:

- Limit prose to 76 characters before the assembly comment prefix.
- Use uppercase banner headings without terminal punctuation.
- End explanatory paragraphs with punctuation.
- Use `framebuffer`, `drawing buffer`, `bitplane`, `longword`, `color` and
  mixed-case `VBlank` consistently in prose.
- Write dimensions as “N by M”, not compact “NxM”.
- Remove exact duplicate explanations and local meta-headings that repeat the
  distinction already made by the surrounding technical prose.

The measured before/after values and complete terminology contract are in
[editorial-style.json](editorial-style.json). The exact R62 text remains in the
research history.

## Keep navigation and typography predictable

Use a short source introduction, topic-oriented guide and stable label
references. Reserve prominent banners for logical sections and major
contracts; use whitespace and short comments for internal stages.

Use simple English, tab stops every eight columns and consistent terminology.
Align EQU definitions with spaces, at columns 41, 49 and 57 for the directive,
value and optional comment. This keeps these columns aligned even when an
editor displays tabs differently. Preserve expressions and comment content.
Use topic names, not research-round numbers, in generated section markers and
data descriptions. Keep release identity in the file header and archive name.
Keep original address/opcode comments available. Use hexadecimal for masks,
addresses and encoded identifiers; use decimal when explaining counts or
player-visible scores, making any conversion explicit.

## Edit the maintained commentary, not only its output

The source introduction is maintained in `tools/finish-source.py`.
Address-anchored commentary comes from `disassembly/ikplus.cnf` and the
fragments under `disassembly/annotations/`, merged by the regeneration
pipeline. Formatting tools can also supply data comments.

Keep these inputs and the shipped annotated listings synchronized. A local
edit only to `source/ikplus.asm` can disappear on regeneration. After changes,
check the comment source relationship, noncomment preservation, symbol and
code/data boundaries, generated indexes and reader-facing links. Reassemble
to confirm the unchanged image; do not label a static-only check as assembly
verification.

Preserve historical reports and their test records. The source edition can
refer to the separate evidence baseline without shipping every snapshot
again. No new emulator run is required solely to move or clarify an already
established explanation.
