# IK+ House Style

Use these conventions for new and substantially revised Racket game code,
tools, examples, and documentation. Preserve existing public names and
behavior unless the change calls for updating them. Keep unrelated
reformatting separate from functional changes.
[Skia for Racket house style](https://github.com/soegaard/skia-for-racket/blob/main/house-style.md)

## Racket code

- Use spaces and DrRacket-compatible indentation. Keep Racket source lines
  at or below 102 characters.
- Use descriptive kebab-case names such as `shield-screen-y`. Use `?` for
  predicates and `->` for conversions. Follow the naming of the surrounding
  API for mutating operations, as in `fight-service-step!`.
- Prefer small functions. Keep helpers near the operations they support and
  use ordinary internal definitions in forms that permit them.
- Use ordinary modules for application components. Keep per-window state inside
  constructors and pass dependencies as explicit arguments. Wire callbacks in
  the launch module; keep native startup separate from component construction.
- Use focused imports and explicit exports. Qualify imports when that makes
  it easier to tell where a name comes from.
- Use `#lang racket` for complete tutorial programs unless the example needs
  another language.

## Comments

| Prefix | Purpose |
| --- | --- |
| `;;;` | Module titles and section headings |
| `;;` | Explanations and structure field descriptions |
| `;` | Function and constant contracts |
| `;   ` | Short purpose sentence following a contract |

Put a substantive module introduction before the imports. Explain the file's
purpose and its role in the surrounding subsystem, rather than only expanding
the filename into a sentence. Give readers enough context to understand the
code before they work through individual definitions:

- Describe the important data representations, including types, units,
  encodings, coordinate systems, sentinel values and mutable versus published
  state where these affect behavior. Explain imported representations when
  understanding them is necessary to use this module.
- Explain the significant algorithms and ordering rules: how the result is
  obtained, why a particular step matters, and any assumptions or limitations.
  Preserve verified Amiga provenance and distinguish reconstruction from
  emulator observations or deliberate local adaptations.
- Introduce the main exported operations and how a caller uses them together.
  Describe their results and significant side effects. For component constructors,
  explain what state they create, which callbacks they accept, which operations
  they return, and when native resources are acquired.
- For tests, describe the scenarios, fixtures and invariants being checked.
  For executable tools, describe inputs, outputs and invocation or resource
  requirements. Do not invent a public API for a module that has none.

Scale the introduction to the module. Small conversion or value modules may
need only a few paragraphs; interpreters, state machines and service loops
need more detail. Avoid filler sections or a mechanical list of every export.
Keep the introduction consistent with the implementation when changing it.
Group related definitions under section headings when they help navigation.

Give each top-level function and constant a contract comment and a brief
purpose sentence. Leave a blank line above the contract and keep the
contract, purpose, and definition together. Use one semicolon on every
comment line in the block, with three spaces before the purpose text.

Describe the actual inputs and results in these contracts. Name structure
predicates, collection element types, optional `#f` values and callback
arguments/results. Use `(values ...)` for multiple results. State useful
integer bounds and explain units or relationships between arguments and
results in the purpose text. For example, a random table index may be both
in `0..31` and below the supplied bound.

Reserve `any/c` for operations that truly accept arbitrary values, opaque
values passed through unchanged, or callback results that are ignored.
Do not use `any/c`, `procedure?`, `list?` or `vector?` as placeholders when
the implementation establishes a more useful type. These comments describe
the supported inputs and results; they do not add runtime enforcement.

Explain each structure field immediately after its definition. Write
`;; field : type`, followed by a `;;   ` purpose sentence. Use actual Racket
predicates or contract notation, including collection element types and
alternatives such as `(or/c #f mod-instrument?)`. These are documentation,
not enforced runtime contracts; a predicate may belong to another module.
Use five spaces after `;;` to continue a type that needs another line.

Describe what the value represents, its units, and the meaning of special
values such as `#f`. Mention ownership or lifetime only when it explains a
specific constraint. Omit boilerplate about constructor order or generic
ownership of mutable fields. For a structure with no own fields, explain
its purpose or the parent whose documented fields it inherits.

```racket
(struct mod-voice (paula [instrument #:mutable]) #:transparent)
;; paula : paula-voice?
;;   Emulated Paula channel state: sample cursor, DMA reload range, period and volume.
;; instrument : (or/c #f mod-instrument?)
;;   Selected MOD instrument, including sample/loop addresses and finetune; #f until selected.
```

Use explanatory comments to record reasons, constraints, and assumptions.
Do not merely repeat an identifier in prose, such as "Sway retained by the
flying leaf record" or "Updates state for this component." Explain what the
value means or what the operation does. For unused fields, say that they are
unused; do not invent a purpose from the name. Describe test fixtures by the
scenario or invariant they exercise.

```racket
#lang racket/base

;;;
;;; Game Timing
;;;

;; Converts the game model's 50 Hz tick counts to elapsed milliseconds for
;; diagnostics and scheduling. It does not read a clock or advance simulation.
;;
;; Tick counts are exact nonnegative integers. Each tick represents 20 ms;
;; these values are distinct from the speed-dependent fighter picture count.
;;
;; ticks->milliseconds performs the conversion by multiplication, returning an
;; exact millisecond count. Callers supply elapsed service ticks, not a frame
;; counter or an absolute wall-clock timestamp.

(provide ticks->milliseconds)

; tick-duration-ms : exact-positive-integer?
;   Gives the duration of one simulation tick in milliseconds.
(define tick-duration-ms 20)

; ticks->milliseconds : exact-nonnegative-integer? -> exact-nonnegative-integer?
;   Converts a count of simulation ticks to elapsed milliseconds.
(define (ticks->milliseconds ticks)
  (* ticks tick-duration-ms))
```

## Amiga behavior

When a rule comes from the original game, cite the verified routine address
or table beside the code that uses it and explain the behavior it establishes.
Describe inferred behavior and deliberate differences in the relevant feature
documentation.

Name units and representations wherever they affect the result. For example,
distinguish 50 Hz simulation ticks from published fighter frames, and give the
fixed-point format or coordinate system used by positions and velocities.
Document update order and integer wrapping where the game depends on them.

## Documentation and checks

Lead with the observable behavior and when to use a feature. Document defaults,
accepted inputs, restrictions, and resource lifetimes where they matter to a
caller. Use ordinary Racket terms such as structure, vector, and byte string.
Define a project term in one place and link back to that explanation.

Use the same Racket installation and collection paths as the game launcher
for checks. Run the checks for the component you changed.
[Game validation](ikplus-bonus-game/README.md#validation)
