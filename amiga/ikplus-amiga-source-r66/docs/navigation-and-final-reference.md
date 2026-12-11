# Navigation and final reference material

R64 adds one checked navigation layer over the completed subsystem commentary.
It does not add a new gameplay interpretation. The source remains in original
address order, while the new indexes connect subjects to exact labels, source
lines, physical ranges and the existing evidence boundary.

## New reference material

The main entry point is [final reference and navigation guide](reference-guide.md).
It links to:

- the [glossary](glossary.md), which keeps commonly confused terms separate;
- the [subsystem map](subsystem-map.md), which groups foreground, interrupt,
  drawing and data services around verified source landmarks;
- the [data-layout index](data-layout-index.md), which combines mutable state,
  external work memory and all 31 R61 static-table entries;
- the [recommended reading routes](reading-routes.md), which provide seven
  short paths through the larger documentation set;
- the [landmark index](landmark-index.tsv), which records exact addresses and
  source lines for the selected subsystem landmarks.

The machine-readable authority is
[navigation-reference.json](navigation-reference.json). The generated files
are rebuilt by `tools/build-navigation-reference.py` and checked by the R64
validator and regression suite.

## Preservation boundary

R64 changes the source front matter, reader navigation, generated indexes,
validation tools, tests and release metadata. It does not change an instruction,
operand, label, symbol value, stored game byte, inline address comment,
configured code/data boundary or maintained R63 full-line body comment.

The exact R63 navigation files and source front matter are retained under
`docs/research-history/`. The complete R63 release reports are retained under
`docs/research-history/r63-release/`.

No emulator capture or historical replay run is added. Native assembly remains
a separate R65 release-validation step.
