#lang racket

;;; Diagnostics / Captures / Session
;; Reports whether a reference capture currently owns the scene service.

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

  ; capture-active? : -> any/c
  ;   Reports whether either showcase owns an active recording or export.
  (define (capture-active?)
    (or periscope-recording periscope-export-timer ambient-recording ambient-export-timer)))
