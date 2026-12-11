# Editorial changes

## R66: ball/shield human-audio interpretation

R66 adds [ball/shield bonus sound design](ball-shield-sound-design.md), a
source-based account of how six sampled effects form the bonus game's audible
event grammar. It distinguishes silent shield control, ordinary and special
shield deflections, throttled floor bounces, the immediate body-hit thwack,
directional delayed cries, post-failure comic bonks, the rising mode-5 pitch,
AUD3 music thinning, and request-latch overwrites.

Perceptual terms such as *metallic clang*, *comic bonk*, *body thwack* and
*groan* are explicitly separated from code-established request identities.
The external 27-member listening package is pinned in
[ball-shield-audio-evidence.json](ball-shield-audio-evidence.json). Its WAV
files, simulated early/late variants and interactive HTML listener remain
outside the source/reference archive.

The navigation layer gains an eighth reading route and links the new chapter
from both the ball/shield and audio subsystems. Exact R65 front matter,
navigation authority, native records and release reports are preserved under
`research-history/`.

The pass changes reader documentation, navigation metadata, validation tools,
tests, release metadata and the source-edition line. It changes no instruction,
operand, maintained label value, stored game byte, inline address comment,
code/data boundary or maintained body-comment anchor. It adds no emulator
capture and does not rerun the historical evidence corpus.

## R65: native build and final release validation

R65 assembles the final maintained source with an external native
`vasmm68k_mot` toolchain and the pinned Amiga include revision. The resulting
362,496-byte image has the established SHA-256
`009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d`.
The assembler listing reproduces all 2,685 maintained runtime-address names,
39 local assembly constants, and ten selected include constants.

The verifier now supports both current VASM `A:`/`E:` symbol rows and the older
`EXPR(...) ABS/EQU` listing form. It requests `-Lall` first and falls back to
the default symbol table only when the assembler explicitly rejects that
option. This R65 build used VASM 1.8k, whose default listing contained 3,053
symbols.

Exact toolchain provenance is recorded in `native-toolchain.json`; the native
result is recorded in `native-build-verification.json`. External tool binaries
and include files are not included in the source release. Exact R64 front
matter, navigation authority, and release reports are preserved under
`research-history/`.

The pass changes release documentation, validation tools, tests, package
metadata, and the source-edition line in the generated front matter. It changes
no instruction, operand, maintained label value, stored game byte, inline
address comment, code/data boundary, or maintained body-comment anchor. It adds
no emulator capture and does not rerun historical evidence.

## R64: navigation and final reference material

R64 adds one checked navigation layer over the completed source commentary. A
machine-readable manifest generates a final reference guide, 51-term glossary,
17-subsystem map, combined data-layout index, seven reading routes, and a
92-row landmark table with exact addresses and source lines. The generated
Markdown contains 187 checked local links.

The source front matter now points directly to this reference layer. Exact R63
front matter and navigation files are preserved under `research-history/`, and
the complete R63 release reports remain under `research-history/r63-release/`.

The pass changes navigation documents, source front matter, tools, tests, and
release metadata. It changes no instruction, operand, label value, stored game
byte, inline address comment, code/data boundary, or maintained R63 body
comment. It adds no emulator capture and does not run historical replay.

## R63: whole-listing technical copyedit

R63 applies one style contract to all 1,873 configured full-line comment
anchors. The R62 plan contained 1,376 anchors. R63 adds 518 configured anchors
that were not previously planned and removes 21 old plan-only entries, giving a
net increase of 497 anchors.

The configured prose grows from 4,729 to 5,182 lines as long explanations are
reflowed. The maximum line length falls from 168 to 76 characters, and the 836
lines that exceeded 76 characters fall to zero. Banner headings, punctuation,
technical spelling and VBlank terminology are now consistent. Duplicate
explanatory paragraphs and old local meta-headings are removed.

The reader chapter is
[whole-listing-technical-copyedit.md](whole-listing-technical-copyedit.md), and
the machine-readable contract is [editorial-style.json](editorial-style.json).
Exact R62 comments are preserved in
[research-history/whole-listing-copyedit-r62.json](research-history/whole-listing-copyedit-r62.json),
and the old front matter is preserved in
[research-history/source-front-matter-r62.txt](research-history/source-front-matter-r62.txt).
The complete R62 release reports are retained under
`research-history/r62-release/`.

The pass changes comments, front matter, reader documentation, tests and
release metadata. It changes no instruction, operand, label, symbol value,
stored game byte, address comment or code/data boundary. No new emulator
capture or historical replay run is included.

## R62: naming and uncertainty audit

R62 replaces the last 42 automatic names in the maintained source: seven
in-image `LAB_*` labels and 35 external `EXT_*` symbols. Six unresolved fields
receive stable address-and-width names that explicitly avoid guessing a flag,
counter, timer or gameplay role. A seventh scenery byte is named for its known
table producer. The external symbols now identify physical contact buffers,
fixed framebuffers, exact title and foam coordinates, or one signed address
expression.

The pass makes ownership limits explicit. `FramebufferA` and `FramebufferB`
identify physical allocations, not permanent front/back or display/draw roles.
The A/B contact-mask suffixes likewise identify storage, while read/write roles
can alternate. Fixed title names are coordinate aliases into one framebuffer,
not independent buffers.

The reader chapter is
[naming-and-uncertainty.md](naming-and-uncertainty.md), and the machine-readable
mapping is [naming-audit.json](naming-audit.json). The maintained authority is
`disassembly/annotations/editorial-naming-uncertainty.cnf`. Exact R61 comments
replaced or extended at the 14 edited anchors are preserved in
[research-history/naming-uncertainty-r61.json](research-history/naming-uncertainty-r61.json).
The complete R61 release reports are retained under
`research-history/r61-release/`.

The pass changes label and symbol spellings, comments, reader documentation,
tests and release metadata. Numeric label values, instructions, operands,
stored bytes and code/data boundaries are unchanged. No new emulator capture
or historical replay run is included.

## R61: static tables and stored asset catalog

R61 consolidates 31 static-table anchors across seven categories. It adds a
single reader chapter and a machine-readable catalog that record each table's
exclusive address range, physical storage, logical record shape, selector,
unit, and marker or boundary rule.

The pass makes several distinctions explicit: move value 243 is an exclusive
boundary rather than a terminator; pose zero pointers are absent slots rather
than an end marker; `$80` is a missing contact lane; fixed message-pointer
slots are not scanned sentinels; sample tails are stored bytes rather than
padding; and music list terminators, trailer longwords, event-view endings and
envelope hold markers have separate meanings.

The authoritative comments are in
`disassembly/annotations/editorial-static-tables.cnf`. Exact R60 comments that
were replaced or consolidated are retained in
`research-history/static-tables-r60.json`.

## R60: shared low-level utility routines

R60 rewrites 34 anchors covering timing waits, fixed copies and clears,
bit/offset transformations, address helpers, the shared four-plane byte
painter, split 8.8 velocity operations, and masked background/contact helpers.

The reader chapter is
[shared-low-level-utilities.md](shared-low-level-utilities.md). The maintained
authority is
`disassembly/annotations/editorial-shared-utilities.cnf`. Exact R59 comments
are preserved in
[research-history/shared-utilities-r59.json](research-history/shared-utilities-r59.json).
The R59 release reports are retained under `research-history/r59-release/`.

At the edited anchors, 218 previous rendered comment lines become 237 current
lines. The pass removes 160 superseded annotation directives. It changes no
instruction, operand, label, stored game byte or code/data boundary.

## R59: cold startup and one-time data preparation

R59 rewrites 30 anchors covering the cold/warm signature split, 51 default
high-score rows, the three in-place art-bank conversions, both fixed background
copies, and generation of opposite-facing fighter pointers, shadows and packet
lists.

The reader chapter is
[cold-startup-and-data-preparation.md](cold-startup-and-data-preparation.md).
The maintained authority is
`disassembly/annotations/editorial-cold-startup.cnf`. Exact R58 comments are
preserved in
[research-history/cold-startup-r58.json](research-history/cold-startup-r58.json).
The R58 release reports are retained under `research-history/r58-release/`.

At the edited anchors, 135 previous rendered comment lines become 137 current
lines. The pass removes 97 superseded annotation directives. It changes no
instruction, operand, label, stored data byte or code/data boundary.

## R58: water and ambient scenery

R58 rewrites the detailed water and ambient-scenery subsystem. It covers the
selective reset, 21 water rows, shoreline, foam, sun reflection, event selection,
and the bird, spider, crawler, fish, leaf, visitor and periscope handlers. The
reader chapter is [water-and-ambient-scenery.md](water-and-ambient-scenery.md).
The maintained authority is
`disassembly/annotations/editorial-water-scenery.cnf`. Exact R57 comments are
preserved in
[research-history/water-scenery-r57.json](research-history/water-scenery-r57.json),
and the R57 release reports are preserved under
[research-history/r57-release/](research-history/r57-release/).

# Source/reference edition: editorial changes

## R57: bomb bonus detail

R57 rewrites the bomb bonus from player-turn setup through spawning, fuse states, kick detection, central blasts, fragment creation, movement, contact and cleanup. The reader chapter is [bomb-bonus.md](bomb-bonus.md). The maintained authority is `disassembly/annotations/editorial-bomb-bonus.cnf`. Exact R56 comments are preserved in [research-history/bomb-bonus-r56.json](research-history/bomb-bonus-r56.json), and the previous bomb chapter is preserved in [research-history/bomb-bonus-r56.md](research-history/bomb-bonus-r56.md).

The pass changes comments and reader documentation only. It changes no instruction, operand, label, stored data byte or code/data boundary.

This edition improves how the existing program is explained. It adds no
gameplay capture, new behavioural claim, instruction, label or original data.
The original disk-check investigation remains deferred.


## R56: ball-and-shield bonus detail

R56 rewrites 64 anchors covering turn setup, foreground presentation, VBlank
physics, the seven-state shield controller, contact order, split 8.8 motion,
bounce flags, spawning, ball drawing, contact images and completion.

The reader chapter is [ball-and-shield-bonus.md](ball-and-shield-bonus.md). The
maintained authority is
`disassembly/annotations/editorial-ball-shield-bonus.cnf`. Exact R55 comments
are preserved in
[research-history/ball-shield-bonus-r55.json](research-history/ball-shield-bonus-r55.json).
The R55 release reports are retained under `research-history/r55-release/`.

At the edited anchors, 397 previous rendered comment lines become 300 current
lines. The pass removes 313 superseded annotation directives. It changes no
instruction, operand, label, stored game byte or code/data boundary.

## R55: title preview, particles, puzzle and panels

R55 rewrites 43 anchors covering title mask history, replicas,
particle motion, stage selection, the production-card puzzle, palette effects,
logo, credits and help-panel copies.

The reader chapter is [title-animation-and-panels.md](title-animation-and-panels.md).
The maintained authority is `disassembly/annotations/editorial-title-presentation.cnf`. Exact R54 comments are preserved in
[research-history/title-presentation-r54.json](research-history/title-presentation-r54.json).
The R54 release reports are retained under `research-history/r54-release/`.

At the edited anchors, 553 previous rendered comment lines become
322 current lines. The pass removes 467 superseded
annotation directives. It changes no instruction, operand, label, stored game
byte or code/data boundary.

## R54: Copper display programs and palette changes

R54 rewrites 43 anchors covering the main scene Copper program, the plain list,
the title-wipe list, their WAIT/MOVE encoding, three sampled-sound requests,
six mutable scene-colour words, direct bitplane-pointer writes and CPU list
selection.

The reader chapter is
[copper-display-and-palettes.md](copper-display-and-palettes.md). The maintained
authority is `disassembly/annotations/editorial-copper-display.cnf`. Exact R53
comments are preserved in
[research-history/copper-display-r53.json](research-history/copper-display-r53.json).
The R53 release reports are retained under `research-history/r53-release/`.

At the edited anchors, 79 previous rendered comment lines become 126 current
lines. The increase gives the three Copper programs one coherent local model
and distinguishes CPU hardware writes from list patches. The pass removes 57
superseded annotation directives. It changes no instruction, operand, label,
stored game byte or code/data boundary.

## R53: fighter body drawing, contact masks and restoration

R53 rewrites 48 anchors covering fighter draw order, the three fixed body
painters, pose packet decoding, fighter-specific plane mappings, restoration
records, lower-scene restoration and the one-bit bonus contact images.

The reader chapter is
[fighter-drawing-and-restoration.md](fighter-drawing-and-restoration.md). The
maintained authority is
`disassembly/annotations/editorial-fighter-rendering.cnf`. Exact R52 comments
are preserved in
[research-history/fighter-rendering-r52.json](research-history/fighter-rendering-r52.json).
The R52 release reports are retained under `research-history/r52-release/`.

At the edited anchors, 260 previous rendered comment lines become 201 current
lines. The pass removes 218 superseded annotation directives. It changes no
instruction, operand, label, stored game byte or code/data boundary.

## R52 runtime state layout and ownership

R52 rewrites 46 anchors in the mutable state declaration block. The new comments
separate global state below `$0650`, the session clear at `$0650..$098B`, and
the high-score arrays beginning at `$098E`.

The pass presents fighter, bonus, message and score values as parallel arrays
where the code indexes them that way. It also avoids deriving field width from
`DS.W` or `DS.L` alone. Exact R51 text is retained in
`docs/research-history/runtime-state-r51.json`.

The reader-facing explanation is
[Runtime state layout](runtime-state-layout.md). No instruction, data byte,
label or code/data boundary changed.

## R51 fight HUD, feedback, belts and floor shadows

R51 rewrites 62 anchors covering the top fight HUD, human-player markers,
reaction marks, floating score awards, the optional hit burst, belt names,
score-derived lower-scene colors and floor-shadow drawing/filtering.

The source now keeps presentation separate from contact decisions. It documents
packed-BCD HUD digits, the two blink clocks, visual-only feedback overlays,
signed belt-threshold behavior, one-plane shadow composition and the nested
edge deformation. The reader chapter is
[fight-hud-feedback-and-shadows.md](fight-hud-feedback-and-shadows.md).

The maintained authority is
`disassembly/annotations/editorial-fight-presentation.cnf`. Exact R50 comments
are preserved in
[research-history/fight-presentation-r50.json](research-history/fight-presentation-r50.json),
and the R50 release reports are retained under `research-history/r50-release/`.

At the edited anchors, 253 previous rendered comment lines become 188 current
lines. No instruction, operand, label, stored data byte or code/data boundary
changes. The package uses the fixed timestamp `2026-10-31 14:30:00`.

## R49: shared randomness and unresolved state

This pass rewrites 43 anchors covering the live random byte/word entries, their
four state words, the two signed live-memory reads, the AI bounded-choice
helper, the separate residual mixer and seven unresolved fields.

The local comments now follow this model:

```text
shared state -> two live-memory samples -> word result
sample -> five-bit candidate -> four-bit candidate -> retry if needed
known write -> unresolved field (no invented purpose)
```

The text keeps the live generator and residual mixer separate. It explains that
new-session setup resets the cursor but not the three main state words, and
that byte operations retain the cursor high byte for the later multiplication.
It also states that a computed read can create a data dependency without
establishing the sampled field's intended ownership.

The reader chapter is
[randomness-and-unresolved-state.md](randomness-and-unresolved-state.md). The
maintained authority is
`disassembly/annotations/editorial-random-unresolved-state.cnf`. Exact R48
comments and removed directives are preserved in
[research-history/random-state-r48.json](research-history/random-state-r48.json).

At the 43 edited anchors, 130 old rendered comment lines become 113 current
lines. No instruction, operand, label, stored byte or code/data boundary
changes. The package metadata uses R49 names and the fixed release timestamp
`2026-10-31 13:10:00`.

## R48: fighter contact, reactions and scoring

R48 rewrites 52 anchors covering fighter pair geometry, the ten attack poses,
target contact shapes, the six directed pair tests, lane and reach arithmetic,
hit-class selection, reaction setup, round pips and packed-BCD numerical score.

The reader chapter is
[fighter-contact-and-scoring.md](fighter-contact-and-scoring.md). The maintained
authority is `disassembly/annotations/editorial-fighter-contact-scoring.cnf`.
Exact R47 comments are preserved in
[research-history/fighter-contact-scoring-r47.json](research-history/fighter-contact-scoring-r47.json).
The R47 release reports are retained under `research-history/r47-release/`.

At the edited anchors, 242 previous rendered comment lines become 183 current
lines. No instruction, operand, label, stored data byte or code/data boundary
changes. The package uses the fixed timestamp `2026-10-31 12:45:00`.

## R47: scene messages, auxiliary text and localization

R47 rewrites 80 anchors covering scene-message caching, the 40-column speaker
search, speaker and decoration drawing, both message bytecode grammars, the
language word and the English/German pointer tables.

The comments keep the two systems separate:

```text
scene message     → bordered panel + text + speaking fighter
auxiliary message → small text over the current scene
```

The reader chapter is
[messages-and-localization.md](messages-and-localization.md). The maintained
authority is `disassembly/annotations/editorial-messages-localization.cnf`.
Exact R46 comments are preserved in
[research-history/messages-localization-r46.json](research-history/messages-localization-r46.json).
The R46 release reports are retained under `research-history/r46-release/`.

At the edited anchors, 355 previous rendered comment lines become 248 current
lines. No instruction, operand, label, stored data byte or code/data boundary
changes. The package uses the fixed timestamp `2026-10-31 12:15:00`.

## R46: game modes, fight passes and round flow

R46 edits 66 locations in the foreground control and session-setup path. It
connects `DispatchGameMode`, `StepFightRound`, `FightRoundContinues`,
`AdvanceRoundCycle`, `InitializeFightersForRound`, `StartFightGame` and
`ClearAndInitializeGameState`.

The revised comments distinguish a foreground fight pass from VBlank and from
one animation entry. They state the mode table, fight-pass order, signed clock
and point gates, round-state reset, bonus alternation, fighter start tables and
exact session clear span. The round-number note records that `ABCD` consumes X
and that the routine does not clear X locally.

The pass uses
`disassembly/annotations/editorial-game-flow.cnf` as its maintained authority.
The exact R45 comments replaced at those locations are stored in
`docs/research-history/game-flow-r45.json`. The reader-facing explanation is
`docs/game-modes-and-round-flow.md`.

R46 changes 115 old rendered comment lines into 144 current lines. The increase
comes from joining previously scattered control-flow facts into one local model,
not from adding research chronology. It changes no instruction, operand, label,
stored data byte or code/data boundary.

The release uses a fixed timestamp of `2026-10-31 11:50:00` for every ZIP
member. Static source verification runs 472 tests across 15 suites; a fresh
native assembly remains a separate check when the pinned assembler and include
checkout are available.

## R45: physical input, global commands and pause

This pass rewrites 61 anchors from the CIA keyboard event and joystick ports
through translated key history, global keyboard options and the animated pause
display. The local comments now follow this model:

```text
physical keyboard or joystick state
    → translated game codes
    → key history or joystick code
    → global command service or fighter-input service
```

The text explains release-bit handling, the five-byte history, the four-byte
packed signature, keyboard acknowledgement, controller-slot order, command
repeat delay, freeze, speed/scenery options, auxiliary messages, deferred game
restart and pause-state limits.

The reader chapter is
[keyboard-input-and-pause.md](keyboard-input-and-pause.md). The maintained
authority is `disassembly/annotations/editorial-keyboard-pause.cnf`. Exact R44
comments are preserved in
[research-history/keyboard-pause-r44.json](research-history/keyboard-pause-r44.json).
The R44 release reports are retained under `research-history/r44-release/`.

The package metadata uses R45 names and the fixed release timestamp
`2026-10-31 02:00:00`. No machine snapshot or new gameplay capture is added.

## R44: packed artwork, text and shared CPU graphics

This pass rewrites 72 anchors covering startup art conversion, mirrored fighter
art, the HUD/scene/small-font painters, the masked object compositor, restore
records, masked background restoration and one-plane contact tests.

The source now uses one consistent model:

```text
stored artwork → prepared four-plane rows → aligned opacity mask
               → screen composition / background restoration / contact test
```

The comments distinguish CPU drawing from hardware Blitter work, palette
indices from RGB values, full-cell text replacement from transparent text,
and restore-list recording from contact-mask capture.

At the edited anchors, 482 old rendered explanation lines become 301 current
lines. The reader chapter is
[graphics-text-and-packed-art.md](graphics-text-and-packed-art.md). The
maintained authority is
`disassembly/annotations/editorial-graphics-text.cnf`. Exact previous comments
are preserved in
[research-history/graphics-text-r43.json](research-history/graphics-text-r43.json).

The package metadata uses R44 names and the fixed release timestamp
`2026-10-31 01:15:00`. No machine snapshot or new gameplay capture is added.

## R43: startup, interrupts and frame publication

This pass rewrites 76 anchors from image entry and restart through supervisor
startup, vector installation, level-3 dispatch, the main VBlank service,
foreground freeze/restart, Copper/display setup and fight-frame publication.
The local comments now keep these execution domains separate:

```text
foreground code draws and selects RAM pointers
VBlank advances services and writes display pointers to hardware
Copper changes registers while the raster moves down the screen
```

The text explains cold versus warm startup, the separate fight-restart entry,
interrupt ownership, early VBlank order, the suppressed-display path,
exception-frame editing, four-plane pointer layout, Copper color patches,
frame pacing, double-buffer publication and the two wait helpers.

At the 76 edited anchors, 425 old rendered explanation lines become 265
current lines. The reader chapter is
[startup-interrupts-and-frames.md](startup-interrupts-and-frames.md). The
maintained authority is
`disassembly/annotations/editorial-startup-interrupts.cnf`. Exact R42 comments
are preserved in
[research-history/startup-interrupts-r42.json](research-history/startup-interrupts-r42.json).

The package metadata uses R43 names and the fixed release timestamp
`2026-10-31 00:45:00`. No machine snapshot or new gameplay capture is added.

## R42: title presentation, scenery and bonus games

This pass rewrites 94 anchors across the title foreground loop and VBlank
stages, fighter replicas, particles, puzzle, palette work, water, ambient
events, ball bonus and bomb bonus. The local comments now follow four paths:

```text
title foreground + title VBlank stages
water service + one scenery event
ball foreground + ball VBlank service
bomb foreground + bomb VBlank service
```

The text keeps foreground calls, VBlank services, animation entries and video
frames separate. It records exact buffer sizes, particle formats, event order,
collision-mask use and object-state transitions. It also preserves the
intentional scenery-stencil alias at `$1A324` without treating it as an error.

At the 94 edited anchors, 893 old rendered explanation lines become 541
current lines. The reader chapter is
[title-scenery-and-bonus.md](title-scenery-and-bonus.md). The maintained
authority is
`disassembly/annotations/editorial-title-scenery-bonus.cnf`. Exact R41
comments and removed directives are preserved in
[research-history/title-scenery-bonus-r41.json](research-history/title-scenery-bonus-r41.json).

The package metadata uses R42 names and the fixed release timestamp
`2026-10-31 00:15:00`. No machine snapshot or new gameplay capture is added.

## R41: music and sampled sound

This pass rewrites 108 anchors across VBlank audio ordering, delayed and
pose-selected effects, the two pending-effect latches, Copper/AUD3 handoff,
the audio completion interrupt, four music voices, notes, commands, slides,
modulation and envelopes. The local comments now follow two flows:

```text
request -> latch -> promote -> Copper/AUD3 -> completion
service -> voice -> event -> pitch/envelope -> hardware
```

The text keeps effect ID, request latch, active request, channel ownership,
voice record, event cursor, sample phase and hardware channel separate. It
explains that music voice 3 continues into dummy registers while a sampled
effect owns AUD3. It also records the exact writes to voice words +58/+60
without inventing a reader or audible purpose.

The reader chapter is [music and sampled sound](music-and-sound.md). The
maintained authority is
`disassembly/annotations/editorial-music-audio.cnf`. The exact R40 comments
replaced here are in
[research-history/music-audio-r40.json](research-history/music-audio-r40.json).

The package metadata uses R41 names and the fixed release timestamp
`2026-10-30 23:40:00`. No machine snapshot or new gameplay capture is added.

## R40: round results, continuation and high scores

This pass rewrites 83 source anchors from the three-fighter standings sort
through result messages, inactivity handling, remaining-time awards,
continuation, match over, high-score qualification, initials entry and TOP 50
browsing. The local comments now follow two models:

```text
rank -> outcome -> continuation
candidate -> qualification -> initials or browser
```

The text keeps fighter slot, rank position, round points, round-score BCD,
total score, human flag and continuation bit separate. It states the stable
sort rules, the four tie offsets, the packed message/retention byte, the exact
inactivity inputs and the first-place time-award recipient.

The high-score section now explains that rows 0..49 are visible and row 50 is
a workspace. It records strict qualification, the wrapped-byte zero-sum
bypass, the stable 51-row sort, marker tracking, viewport rules, direct fighter
poses and fire-edge initials input.

The reader chapter is
[round-results-and-highscores.md](round-results-and-highscores.md). The current
annotation authority is
`disassembly/annotations/editorial-round-highscore.cnf`. Exact R39 comments
and removed directives are preserved in
[research-history/round-highscore-r39.json](research-history/round-highscore-r39.json).
No instruction, operand, label, stored byte or code/data boundary changes. No
emulator capture or historical replay suite is added.

The package metadata now uses R40 names and a fixed release timestamp of
30 October 2026, 23:15 CET.

## R39: computer target and move selection

This pass rewrites 70 source anchors from the title-presentation AI setup
through round configuration, target choice, threat response, initiative,
distance-based move choice and bounded random indexing. The local comments now
follow one decision model:

```text
may choose -> target -> threat response or initiative -> move ID -> animation
```

The new text uses short sentences and keeps target slot, pair geometry,
quarter-distance, response class, random-list index, move ID and pose ID
separate. It states the important random-call order directly: response gates
draw before their negative-selector test, while the initiative gate tests its
negative selector before drawing.

The unusual move `$28` overlap remains explicit. The comments explain that
unchecked class `$1A` can leave the normal response grid and read nearby bytes
as move requests. They do not assign a player-visible effect that has not been
established.

The reader chapter is [fighter-ai.md](fighter-ai.md). The current annotation
authority is `disassembly/annotations/editorial-fighter-ai.cnf`. Exact R38
comments and removed directives are preserved in
[research-history/fighter-ai-r38.json](research-history/fighter-ai-r38.json).
No instruction, operand, label, stored byte or code/data boundary changes. No
emulator capture or historical replay suite is added.

The package metadata now uses R39 names and a fixed release timestamp of
30 October 2026, 22:45 CET.

## R38: human input, fighter animation and contact eligibility

This pass rewrites 37 source anchors from joystick sampling through human move
translation, move setup, animation control and the ordinary contact gate. The
comments use short sentences and keep move IDs, cursor indices, pose IDs,
frame flags and contact shapes separate.

The 16 standard human moves `$01..$10` now carry their help-screen names in
all three generated stream tables. Move `$14` is labelled “Context move
(original name unknown).” The maintained formatter produces those headings,
so regeneration does not remove them.

The flag descriptions now use the established effects:

- `$01` requests drawing priority for slots 0/1;
- `$02` turns before the frame's X step;
- `$04` permits reverse playback;
- `$08` permits a human hold;
- `$10` permits a move transition;
- `$20` enters recovery; and
- `$40` supplies a threat hint to input and AI.

The source states directly that `$01` is not attack priority and `$40` is not
hit permission. Ordinary contact starts from the ten pose IDs in
`AttackPoseIds`, then checks hold state, target state, target shape, lane,
facing and reach.

The reader-facing explanation is
[fighter-input-and-animation.md](fighter-input-and-animation.md). The new
annotation authority is
`disassembly/annotations/editorial-input-animation.cnf`. The exact replaced
R37 comments and directives are retained in
[research-history/input-animation-r37.json](research-history/input-animation-r37.json).

The package metadata now uses R38 names and a fixed release timestamp of
30 October 2026, 22:08 CET. This keeps the ZIP reproducible without making
all extracted files appear to have the old arbitrary 12:00 time.

## R37: current contracts instead of research chronology

This pass edits 216 anchors: 210 carrying research-round commentary and six
adjacent notes whose wording needed the same treatment. Their **1,643 old
explanatory lines become 700 current lines**, excluding banner separators.
Edited text is at most 76 characters per line, excluding the comment prefix.
The [comparison record](historical-editorial-pass.json) records the counts
and unchanged listing content.

The replacements describe current behaviour, representation, conditions and
side effects. They remove capture counts, failed-attempt narratives and stale
zero-visit summaries while retaining the distinctions that matter:

- An instruction-derived contract is not a new gameplay observation.
- Later observations can resolve an old coverage gap; a remaining unknown
  stays unknown.
- Initialized-caller exclusions do not establish universal unreachability.
- An unresolved field or residual routine is not assigned an invented purpose.
- Original widths, signedness, cross-record reads, side effects and unusual
  control flow remain explicit where they affect interpretation.

The pass extends the maintained
[editorial comment plan](editorial-comment-plan.json) from 44 to **260 anchors**
in both listings. The new annotation authority is
`disassembly/annotations/editorial-current-contracts.cnf`; the earlier
contact/scoring and low-state annotations remain in place. Banner-before-label
and comment-after-label placement are retained.

The R36a edition and its archives remain unchanged. Exact replaced text and
annotation provenance are preserved in
[historical-comments-r36a.json](research-history/historical-comments-r36a.json).
The historical reports remain the home for investigation details and evidence.
R37 changes no instruction or data line, label, inline comment or EQU layout.
It introduces no emulator campaign and does not rerun the historical
regression suite. The generated verification records report the source-only
checks and assembly comparisons actually completed, without reusing old test
totals as new results.

## R36a corrections from reader review

R36a gave the three generated equate sections topic-only headings. All 130
EQU definitions use space-aligned columns; symbols and expressions are
unchanged. Their maintained generators and the final formatting step follow
the same rule, including replacement of old generated blocks.

The 1,999 generated inline descriptions no longer include research-round
prefixes. For example, `R16 music:` becomes `music:`. The original address,
topic and technical description are retained. These are presentation changes,
not changes to any instruction or stored data.

The long banner and four historical notes at `LAB_001A` are replaced by two
lines stating the current understanding: no dedicated use is identified;
startup clears it, and the random routine samples its bytes. This does not
assert that the word is never read or can be removed. Detailed evidence
remains in the [low-state](unresolved-low-state.md),
[native](native-runtime.md) and [physical](physical-runtime.md) reports.

R36 and its archive remain unchanged. Its completion records are also
retained under `docs/research-history/r36/`. The
[R36a verification record](research-history/r36a/editorial-verification.json)
covers that correction; it does not relabel the old results as new runs.

R36a was a targeted correction. R37 performs the broader consolidation
described above, checking historical notes against later evidence rather than
merely removing their round numbers.

## Reader-first navigation introduced in R36

- The source front matter is reduced from 433 to 68 lines, including its
  unchanged hardware includes and base-address equates. It now introduces
  the image, address convention, reading route, data conventions and limits.
- The R36 README became 127 lines, with **Start here at line 8**, instead of line 724.
  Assembly, static checks, independent regeneration and evidence validation
  have separate commands and prerequisites.
- The [reader's guide](readers-guide.md) supplies topic-based routes and
  terminology. [Current status](current-status.md) distinguishes source
  contracts from demonstrated gameplay and remaining unknowns.
- The fighting-engine and data-representation introductions describe the
  current program rather than a sequence of release additions.

## Contact/scoring pilot

Two bounded source windows were edited: `$78D2..$7C32` for contact and
reaction setup, and `$7CC6..$7E32` for pip data, point awards, packed-BCD
scoring and the preserving wrapper. End addresses are exclusive.

The two windows now contain **151 current explanatory comment lines instead
of 313**, excluding the banner separator lines. Major entries describe
purpose, data, shared inputs, state changes and important boundaries.
Local comments explain signedness, inclusive reach, retained state and
other non-obvious consequences. Chronological attempt/capture descriptions
are removed from these windows, not from the preserved evidence.

The explanation keeps the distinctions that matter:

- Move, animation cursor, visible pose and contact-shape identifiers.
- Shape selection, lane acceptance and hit-class selection.
- Round points, numerical score and floating-score graphics.
- Wrapped signed-byte arithmetic and a six-cell display.
- A human three-plus-two observation versus the AI five-plus-two example.
- Reaction setup versus the later visible pose change.
- Pending values, score latches, register effects and display side effects.

The maintained authority for that pilot is
`disassembly/annotations/editorial-contact-scoring.cnf`. Its 43 old/new
anchors, including 33 populated anchors, remain in
[the expanded editorial comment plan](editorial-comment-plan.json).
Both listings follow the same directive order and preserve
BANNER-before-label / COMMENT-after-label placement.
The source introduction is maintained in `tools/finish-source.py`.

## History and evidence are preserved

The previous README is retained verbatim at
[README-RESEARCH-HISTORY-R35.md](../README-RESEARCH-HISTORY-R35.md), where its
relative links keep their historical meaning. The old
[source introduction](research-history/source-front-matter-r35.txt) and
[contact/scoring commentary](research-history/contact-scoring-r35.txt)
remain available as historical text. The R36a historical-comment record
likewise preserves the text replaced by R37; no research result is deleted
because it no longer belongs in a local source comment.

The complete R35 evidence archive remains unchanged. Its exact identity and
download location are in [the evidence baseline](evidence-baseline.json).
The recorded R35 tests and replays are not relabelled as new executions.

The default source archive contains the complete source and maintained inputs,
source-generation/checking tools, source-only test suites, current
guides and compact research references. It does not contain machine
snapshots, raw traces, large cumulative coverage reports or evidence-dependent
historical tests. Selected previews remain available. Some historical
research links intentionally require the full R35 baseline.

## Verification boundary

The source-only check verifies the pinned noncomment assembly, upstream
listing and semantic configuration directives; maintained symbols and
constants; the introduction and maintained-comment synchronization; and bounded
source/model tests. In normal mode it then assembles the complete image and
checks the reference hash and actual assembled symbol values.

An explicit `--static-only` mode records assembly as **not run**.
`regenerate.py` normally regenerates and checks source without loading the
runtime corpus. Its optional `--with-evidence` mode preflights the required
historical files before changing outputs; missing evidence is an error,
not a silently skipped passing test.

The [verification record](editorial-verification.json) and
[source-check report](editorial-source-check.json) record checks actually
performed, including their assembly and preservation outcomes. The historical
suite and native replays are separate operations, not implied by a passing
source-only check. Consult the current records for any regeneration result;
source comparison or assembly alone is not independent IRA regeneration.

## Deliberately limited scope

The R37 consolidation is complete for its selected anchors, extending the
earlier contact/scoring pilot across the listing. It is not a claim that
every paragraph has received a final edit. Future work can improve remaining
routine introductions, local phrasing, repeated caveats and navigation, using
the same byte-preservation and evidence safeguards. Such editing does not
itself require new snapshots or make an unresolved interpretation certain.

## R50 residual and diagnostic code

R50 replaces commentary at 21 addresses with one current explanation of
residual code and its reachability limits. The pass covers the title-history
strip, skipped keyboard tick gate, contact-image display, fixed-width
hexadecimal HUD writers and the self-erasing data-patch transfer. The retail
disk-check path remains deferred. No instruction or stored data changes.
