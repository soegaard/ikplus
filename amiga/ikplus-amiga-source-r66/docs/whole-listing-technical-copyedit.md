# Whole-listing technical copyedit

R63 applies one style contract to every maintained full-line source comment.
It changes explanation and layout, not the reconstructed program.

## Scope

The maintained annotation files contain 1,873 configured comment anchors. R62's
editorial plan covered 1,376 anchors. R63 adds the 518 configured anchors that
were not previously planned and removes 21 old plan-only entries that no longer
correspond to configured annotations. The result is a net increase of 497
planned anchors, from 1,376 to 1,873.

The exact pre-copyedit comments are preserved in
[whole-listing-copyedit-r62.json](research-history/whole-listing-copyedit-r62.json).
The previous generated source front matter is preserved in
[source-front-matter-r62.txt](research-history/source-front-matter-r62.txt).

## Style contract

The machine-readable contract is [editorial-style.json](editorial-style.json).
Its main rules are:

- Full-line maintained prose is at most 76 characters, excluding the comment
  prefix.
- Banner headings are uppercase phrases without terminal punctuation.
- Explanations end with punctuation.
- Technical spellings are consistent: `framebuffer`, `drawing buffer`,
  `bitplane`, `longword`, and `VBlank` in ordinary prose.
- Dimensions use “N by M” rather than compact “NxM” spelling.
- Comments state observed storage, control flow, and visible effects without
  turning uncertainty into a stronger claim.

The pass also removes repeated explanatory paragraphs and the old local
meta-headings “WHAT THE PLAYER SEES” and “HOW THE DATA IS REPRESENTED.” The
player-visible and representation facts remain in ordinary technical prose.

## Measured change

Before R63, the configured directives contained 4,729 prose lines. Their
maximum length was 168 characters, and 836 lines exceeded 76 characters. After
the copyedit there are 5,182 prose lines, the maximum is 76 characters, and no
line exceeds the limit. In total, 1,117 anchors have changed prose.

The line count grows because dense long lines were reflowed and because the
editorial plan now records every configured anchor. It does not indicate new
program behavior.

## What remains unchanged

R63 does not change instructions, operands, labels, symbol values, stored game
bytes, address comments, code/data boundaries, or the 362,496-byte reference
image. The source, upstream listing, and configuration have the same
non-comment identities as R62.

Inline disassembler address/byte comments remain part of the byte-preserving
listing. This pass covers maintained full-line prose and the generated source
front matter; it is not a new gameplay investigation. It adds no emulator
capture and reruns no historical evidence suite.

## Validation

[validate-editorial-style.py](../tools/validate-editorial-style.py) checks the
complete configured-anchor population, line width, heading form, terminology,
punctuation, duplicate paragraphs, generated-listing synchronization, and
front matter. [test-whole-listing-copyedit.py](../tests/test-whole-listing-copyedit.py)
keeps these release-level facts under regression tests.
