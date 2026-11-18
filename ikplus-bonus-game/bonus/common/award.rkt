#lang racket/base

;;; Bonus / Common / Award
;; Defines the award value shared by both bonus games and campaign progression.

(provide (struct-out bonus-award))

(struct bonus-award (sequence kind hundreds-bcd) #:transparent)
;; Fields are listed in constructor order.
;; sequence: Monotonic award identifier used to avoid duplicate campaign credit.
;; kind: Symbol describing the bonus event that earned the award.
;; hundreds-bcd: Packed-BCD hundreds prefix; campaign scoring appends the two zero digits.
