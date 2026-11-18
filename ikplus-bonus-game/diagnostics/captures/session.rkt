#lang racket

;;; Diagnostics / Captures / Session
;; Reports whether a reference capture currently owns the scene service.

(require racket/unit
         "../../app/interfaces.rkt"
         "../../app/state-link.rkt")

(provide captures@)

; captures@ : unit?
;   Owns captures state and callbacks for one application instance.
(define-unit captures@
  (import configuration^ ambient^ periscope^)
  (export captures^)

  ; ambient-export-timer : syntax
  ;   Reads and writes ambient export timer through its owning component; introduces no copied
  ;   state.
  (define-state-link ambient-export-timer ambient-export-timer-ref ambient-export-timer-set!)

  ; ambient-recording : syntax
  ;   Reads and writes ambient recording through its owning component; introduces no copied state.
  (define-state-link ambient-recording ambient-recording-ref ambient-recording-set!)

  ; periscope-export-timer : syntax
  ;   Reads and writes periscope export timer through its owning component; introduces no copied
  ;   state.
  (define-state-link periscope-export-timer periscope-export-timer-ref periscope-export-timer-set!)

  ; periscope-recording : syntax
  ;   Reads and writes periscope recording through its owning component; introduces no copied state.
  (define-state-link periscope-recording periscope-recording-ref periscope-recording-set!)

  ; capture-active? : -> any/c
  ;   Reports whether either showcase owns an active recording or export.
  (define (capture-active?)
    (or periscope-recording periscope-export-timer ambient-recording ambient-export-timer)))
