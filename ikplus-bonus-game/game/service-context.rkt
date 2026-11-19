#lang racket/base

;;; Game / Scenery Service Context

;; Carries the timing and mode information a scene publishes to the shared scenery scheduler. Passing
;; this record prevents scenery from guessing its own clock phase or starting animations that the
;; active scene should suppress.
;;
;; The exported service-context structure contains the owner's master byte after its 50 Hz increment,
;; the original numeric game-mode code and a high-score-border flag. Scenery uses the byte for parity
;; and bit-mask timing gates. Modes 5 and 7 identify ball and bomb bonuses, and the border flag
;; blocks new scenery events while the high-score decoration is active.
;;
;; Scene service functions construct this value once per tick; scenery consumers inspect it without
;; changing the owning scene's counters.

(provide (struct-out service-context))

;; The master byte is the value *after* the owner's 50 Hz increment.
(struct service-context (master mode border-enabled?) #:transparent)
;; master : byte?
;;   Master update counter used for original parity and bit-mask timing gates.
;; mode : exact-nonnegative-integer?
;;   Original game-mode code; scenery selection is blocked in ball mode 5 and bomb mode 7.
;; border-enabled? : boolean?
;;   #t while the high-score border is active, preventing new scenery events from starting.
