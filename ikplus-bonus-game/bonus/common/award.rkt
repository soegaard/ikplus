#lang racket/base

;;; Bonus / Campaign Award Value

;; Defines the score-transfer value shared by ball turns, bomb turns and campaign progression. A
;; bonus keeps its own decimal HUD tally but emits awards in the fight score's original decimal
;; encoding.
;;
;; The exported bonus-award structure contains a monotonically increasing sequence number, a symbolic
;; reason and packed-BCD hundreds. For example, one hundred points is represented by a hundreds value
;; of 1; campaign scoring appends two zero digits. The receiver uses the sequence within the active
;; turn/handoff to avoid duplicate credit.
;;
;; This module only defines the value interface. The bonus sessions enqueue awards, and the campaign
;; drains and validates them before applying fight scores.

(provide (struct-out bonus-award))

(struct bonus-award (sequence kind hundreds-bcd) #:transparent)
;; sequence : exact-nonnegative-integer?
;;   Monotonic award identifier used to avoid duplicate campaign credit.
;; kind : symbol?
;;   Symbol describing the bonus event that earned the award.
;; hundreds-bcd : exact-nonnegative-integer?
;;   Packed-BCD hundreds prefix; campaign scoring appends the two zero digits.
