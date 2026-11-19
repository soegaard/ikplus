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

Put the module description before the imports. Group related definitions
under a section heading when it helps a reader find them.

Give each top-level function and constant a contract comment and a brief
purpose sentence. Leave a blank line above the contract and keep the
contract, purpose, and definition together. Use one semicolon on every
comment line in the block, with three spaces before the purpose text.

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

;; Converts ticks from the 50 Hz simulation to elapsed time.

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
