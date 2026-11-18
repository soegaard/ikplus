#lang racket/base

;;; Attract / Session
;; Idle-loop phases, delays, generations and interruption state.

(provide make-attract-session attract-session-phase attract-session-generation
         attract-session-cycles attract-session-seed attract-current?
         attract-activate! attract-cancel! attract-reset! attract-complete!
         (struct-out attract-event))

(struct attract-session (initial-seed [phase #:mutable] [generation #:mutable]
                                      [cycles #:mutable] [seed #:mutable]))
;; initial-seed : exact-nonnegative-integer?
;;   Initial seed retained by the attract session record.
;; phase : symbol?
;;   Phase retained by the attract session record.
;; generation : exact-nonnegative-integer?
;;   Generation identifying the current state/publication.
;; cycles : exact-nonnegative-integer?
;;   Cycles retained by the attract session record.
;; seed : exact-nonnegative-integer?
;;   Seed retained by the attract session record.
(struct attract-event (kind phase generation cycles scene tick seed detail) #:transparent)
;; kind : symbol?
;;   Kind retained by the attract event record.
;; phase : symbol?
;;   Phase retained by the attract event record.
;; generation : exact-nonnegative-integer?
;;   Generation identifying the current state/publication.
;; cycles : exact-nonnegative-integer?
;;   Cycles retained by the attract event record.
;; scene : (or/c #f symbol?)
;;   Scene retained by the attract event record.
;; tick : (or/c #f exact-nonnegative-integer?)
;;   Tick in this model’s service ticks.
;; seed : exact-nonnegative-integer?
;;   Seed retained by the attract event record.
;; detail : (or/c #f (or/c symbol? string? exact-integer? list?))
;;   Detail retained by the attract event record.

; make-attract-session : any/c -> attract-session?
;   Creates attract session for the supplied arguments.
(define (make-attract-session seed)
  (attract-session seed 'inactive 0 0 seed))

; attract-current? : any/c any/c any/c -> any/c
;   Tests whether attract current holds for the supplied state.
(define (attract-current? session phase generation)
  (and (eq? (attract-session-phase session) phase)
       (= (attract-session-generation session) generation)))

; set-phase! : any/c any/c -> any/c
;   Updates phase in the supplied mutable state.
(define (set-phase! session phase)
  (set-attract-session-phase! session phase)
  (set-attract-session-generation! session (add1 (attract-session-generation session))))

; attract-activate! : any/c [#:demo? boolean?] -> any/c
;   Applies attract activate to the supplied mutable state.
(define (attract-activate! session #:demo? [demo? #f])
  (set-phase! session (if demo? 'demo 'title)))

; attract-cancel! : any/c -> any/c
;   Applies attract cancel to the supplied mutable state.
(define (attract-cancel! session)
  (set-phase! session 'inactive))

; attract-reset! : any/c -> any/c
;   Applies attract reset to the supplied mutable state.
(define (attract-reset! session)
  (set-attract-session-seed! session (attract-session-initial-seed session))
  (set-attract-session-cycles! session 0)
  (attract-cancel! session))

; attract-complete! : any/c any/c any/c [#:next-seed any/c] -> any/c
;   Applies attract complete to the supplied mutable state.
(define (attract-complete! session generation event #:next-seed [next-seed #f])
  (case event
    [(title-complete)
     (and (attract-current? session 'title generation)
          (begin (set-phase! session 'demo) 'begin-demo))]
    [(demo-complete)
     (and (attract-current? session 'demo generation)
          (begin (set-phase! session 'scores) 'begin-score-browser))]
    [(scores-complete)
     (and (attract-current? session 'scores generation)
          (begin
            (unless (and (exact-nonnegative-integer? next-seed) (<= next-seed #xffffffff))
              (raise-argument-error 'attract-complete!
                                    "unsigned 32-bit seed after browsing" next-seed))
            (set-attract-session-seed! session next-seed)
            (set-attract-session-cycles! session (add1 (attract-session-cycles session)))
            (set-phase! session 'title)
            'begin-title))]
    [else #f]))
