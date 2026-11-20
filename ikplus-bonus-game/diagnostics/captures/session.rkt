#lang racket

;;; Captures / Presentation Ownership Query

;; Combines the two capture controllers into the application's shared busy query. make-capture-status
;; accepts four queries for ambient/periscope recording and export-timer references and returns a
;; capture-active? operation. It retains the queries rather than snapshots, so every call observes
;; current activity.
;;
;; capture-active? reports whether either controller still owns an active recording or export.
;; Recording is represented by retained frame storage, while deferred export has its own GUI timer;
;; checking both covers the transition from simulation sampling to PNG writing.
;;
;; Other components use this query to suppress ordinary playback, input or cosmetic changes while
;; reference capture owns presentation. This module neither starts a capture nor allocates or retires
;; export resources.

(provide make-capture-status
         (struct-out capture-status))

(struct capture-status (capture-active?) #:transparent)
;; capture-active? : (-> (or/c #f (vectorof (or/c #f captured-periscope-frame?
;;     captured-ambient-frame?)) (is-a?/c timer%)))
;;   Reports whether either showcase owns an active recording or export.

; make-capture-status : #:ambient-export-timer-ref (-> (or/c #f (is-a?/c timer%)))
;     #:ambient-recording-ref (-> (or/c #f (vectorof (or/c #f captured-ambient-frame?))))
;     #:periscope-export-timer-ref (-> (or/c #f (is-a?/c timer%))) #:periscope-recording-ref (-> (or/c
;     #f (vectorof (or/c #f captured-periscope-frame?)))) -> capture-status?
;   Builds a live busy query over both capture controllers without retaining their snapshots.
(define (make-capture-status #:ambient-export-timer-ref ambient-export-timer-ref
                             #:ambient-recording-ref ambient-recording-ref
                             #:periscope-export-timer-ref periscope-export-timer-ref
                             #:periscope-recording-ref periscope-recording-ref)

  ; capture-active? : -> (or/c #f (vectorof (or/c #f captured-periscope-frame?
  ;     captured-ambient-frame?)) (is-a?/c timer%))
  ;   Reports whether either showcase owns an active recording or export.
  (define (capture-active?)
    (or (periscope-recording-ref)
        (periscope-export-timer-ref)
        (ambient-recording-ref)
        (ambient-export-timer-ref)))
  (capture-status capture-active?))
