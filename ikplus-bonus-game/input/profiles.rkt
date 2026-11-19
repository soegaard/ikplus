#lang racket/base

;;; Input / Logical Button Layouts

;; Defines the stable button-mask vocabulary shared by the SDL adapter, input latches and scene
;; command mapping. Physical contributors remain separate bits until release/consumption handling,
;; even when two face buttons both mean Fire.
;;
;; pad-profile contains a diagnostic name and masks for Fire, Start and Select. The standard and
;; NES30 profiles use the lower/right face buttons for Fire, Start for play/pause and Back for
;; Select. Direction bits belong to the common layout; Guide is excluded from normal gameplay
;; commands.
;;
;; pad-mask constructs masks from names, pad-buttons decodes a mask and pad-pressed? tests
;; membership. profile-for-device selects the supported layout using identity information, including
;; the NES30 identities macOS may expose. profile-action-mask gives the relevant direction/action
;; bits for input gating.

(require racket/list)
(provide (struct-out pad-profile) pad-mask pad-buttons pad-pressed?
         pad-up pad-down pad-left pad-right pad-start pad-back pad-south pad-east pad-guide
         profile-for-device profile-action-mask)

;; Keep physical contributors distinct until after release/scene gating.

; button-names : (vectorof symbol?)
;   Standardized button order; each index is the bit position used in controller masks.
(define button-names '#(up down left right south east west north start back guide))

; pad-mask : symbol? ... -> exact-nonnegative-integer?
;   Combines named standardized buttons into one bit mask, rejecting unknown names.
(define (pad-mask . names)
  (for/fold ([mask 0]) ([name (in-list names)])
    (define index (index-of (vector->list button-names) name))
    (unless index (raise-argument-error 'pad-mask "standardized pad button" name))
    (bitwise-ior mask (arithmetic-shift 1 index))))

; pad-buttons : exact-nonnegative-integer? -> (listof symbol?)
;   Keep physical contributors distinct until after release/scene gating.
(define (pad-buttons mask)
  (for/list ([name (in-vector button-names)] [i (in-naturals)] #:when (bitwise-bit-set? mask i))
    name))

; pad-pressed? : exact-nonnegative-integer? exact-nonnegative-integer? -> boolean?
;   Keep physical contributors distinct until after release/scene gating.
(define (pad-pressed? mask buttons) (not (zero? (bitwise-and mask buttons))))

; pad-up : exact-nonnegative-integer?
;   Bit mask for the D-pad's upward direction.
(define pad-up (pad-mask 'up))

; pad-down : exact-nonnegative-integer?
;   Bit mask for the D-pad's downward direction.
(define pad-down (pad-mask 'down))

; pad-left : exact-nonnegative-integer?
;   Bit mask for the D-pad's leftward direction.
(define pad-left (pad-mask 'left))

; pad-right : exact-nonnegative-integer?
;   Bit mask for the D-pad's rightward direction.
(define pad-right (pad-mask 'right))

; pad-south : exact-nonnegative-integer?
;   Bit mask for the lower face button in the standardized layout.
(define pad-south (pad-mask 'south))

; pad-east : exact-nonnegative-integer?
;   Bit mask for the right face button in the standardized layout.
(define pad-east (pad-mask 'east))

; pad-start : exact-nonnegative-integer?
;   Bit mask for the standardized Start button.
(define pad-start (pad-mask 'start))

; pad-back : exact-nonnegative-integer?
;   Bit mask for the standardized Back/Select button.
(define pad-back (pad-mask 'back))

; pad-guide : exact-nonnegative-integer?
;   Bit mask for the system Guide button, excluded from normal gameplay actions.
(define pad-guide (pad-mask 'guide))

(struct pad-profile (name fire start select) #:transparent)
;; name : symbol?
;;   Diagnostic name identifying the selected button layout.
;; fire : exact-nonnegative-integer?
;;   Mask of buttons accepted as the game's single Fire action.
;; start : exact-nonnegative-integer?
;;   Mask of buttons accepted for starting or pausing play.
;; select : exact-nonnegative-integer?
;;   Mask of buttons accepted for Select/Back scene actions.

; standard-profile : pad-profile?
;   Maps either lower/right face button to Fire, Start to pause/play and Back to Select.
(define standard-profile (pad-profile 'standard (pad-mask 'south 'east) pad-start pad-back))

; nes30-profile : pad-profile?
;   NES30-labelled profile using the same standardized Fire, Start and Select masks.
(define nes30-profile (struct-copy pad-profile standard-profile [name 'nes30]))

; profile-for-device : string? (integer-in 0 #xffff) (integer-in 0 #xffff) -> pad-profile?
;   macOS's Game Controller driver can report Apple's IDs for this pad.
(define (profile-for-device name vendor product)
  ;; macOS's Game Controller driver can report Apple's IDs for this pad.
  ;; The name check avoids identifying every Apple mapped device as a NES30.
  (if (and (regexp-match? #px"(?i:\\bNES30\\b)" name)
           (or (and (= vendor #x2dc8) (= product #xab12))
               (and (= vendor #x1235) (= product #xab12))
               (and (= vendor #x05ac) (= product #x0004))))
      nes30-profile
      standard-profile))

; profile-action-mask : pad-profile? -> exact-nonnegative-integer?
;   Combines directional and mapped action buttons, excluding unrelated system buttons.
(define (profile-action-mask profile)
  (bitwise-ior pad-up pad-down pad-left pad-right
               (pad-profile-fire profile) (pad-profile-start profile) (pad-profile-select profile)))
