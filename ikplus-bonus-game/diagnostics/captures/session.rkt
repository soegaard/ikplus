#lang racket

;;; Captures / Presentation Ownership Query

;; Combines the two capture controllers into the application's shared busy query. The exported
;; captures@ unit supplies captures^ and observes ambient/periscope recording and export-timer
;; references through state links.
;;
;; capture-active? reports whether either controller still owns an active recording or export.
;; Recording is represented by retained frame storage, while deferred export has its own GUI timer;
;; checking both covers the transition from simulation sampling to PNG writing.
;;
;; Other units use this query to suppress ordinary playback, input or cosmetic changes while
;; reference capture owns presentation. This module neither starts a capture nor allocates or retires
;; export resources.

(require racket/unit
         "../../app/interfaces.rkt"
         "../../app/state-link.rkt")

(provide captures@)

; captures@ : unit?
;   Combines ambient and periscope activity into the shared capture-busy query.
(define-unit captures@
  (import configuration^ ambient^ periscope^)
  (export captures^)

  ; ambient-export-timer : syntax
  ;   Shared access to the GUI timer that exports recorded ambient frames incrementally.
  (define-state-link ambient-export-timer ambient-export-timer-ref ambient-export-timer-set!)

  ; ambient-recording : syntax
  ;   Shared access to the recorded ambient frames awaiting playback or PNG export.
  (define-state-link ambient-recording ambient-recording-ref ambient-recording-set!)

  ; periscope-export-timer : syntax
  ;   Shared access to the GUI timer that exports recorded periscope frames incrementally.
  (define-state-link periscope-export-timer periscope-export-timer-ref periscope-export-timer-set!)

  ; periscope-recording : syntax
  ;   Shared access to the recorded periscope frames awaiting playback or PNG export.
  (define-state-link periscope-recording periscope-recording-ref periscope-recording-set!)

  ; capture-active? : -> (or/c #f (vectorof (or/c #f captured-periscope-frame?
  ;     captured-ambient-frame?)) (is-a?/c timer%))
  ;   Reports whether either showcase owns an active recording or export.
  (define (capture-active?)
    (or periscope-recording periscope-export-timer ambient-recording ambient-export-timer)))
