#lang racket/base

;;; Title / Player Setup
;; Multiplayer join/confirm/clear setup model.

(require "../input/players.rkt")

(provide make-player-setup player-setup-act player-setup-ready? player-setup-clear
         next-player-count (struct-out player-setup))

(struct player-setup (count sources) #:transparent)
;; count : (integer-in 1 3)
;;   Count retained by the player setup record.
;; sources : (vectorof (or/c #f 'keyboard exact-nonnegative-integer?))
;;   Sources retained by the player setup record.

; make-player-setup : any/c [any/c] -> player-setup?
;   Creates player setup for the supplied arguments.
(define (make-player-setup count [source #f])
  (unless (memv count '(2 3)) (raise-argument-error 'make-player-setup "2 or 3 players" count))
  (player-setup count (vector-immutable source #f #f)))

; player-setup-ready? : any/c -> boolean?
;   Tests whether player setup ready holds for the supplied state.
(define (player-setup-ready? setup)
  (null? (missing-source-slots (player-setup-count setup) (player-setup-sources setup))))

; player-setup-clear : any/c any/c -> any/c
;   Returns player setup clear for the supplied state or lookup arguments.
(define (player-setup-clear setup slot)
  (if (vector-ref (player-setup-sources setup) slot)
      (struct-copy player-setup setup [sources (set-player-source (player-setup-sources
                                                                   setup) slot #f)])
      setup))

; player-setup-act : any/c any/c any/c -> (or/c (or/c (values any/c any/c) (values any/c boolean?))
;     (values any/c boolean?))
;   Returns player setup act for the supplied state or lookup arguments.
(define (player-setup-act setup source action)
  (define sources (player-setup-sources setup))
  (define assigned (source-slot sources source))
  (case action
    [(clear) (values (if assigned (player-setup-clear setup assigned) setup) #f)]
    [(join confirm)
     (define missing (missing-source-slots (player-setup-count setup) sources))
     (cond [assigned (values setup (and (null? missing) (eq? action 'confirm)))]
           [(pair? missing)
            (values (struct-copy player-setup setup [sources (set-player-source sources
                                                                                (car
                                                                                 missing)
                                                                                source)]) #f)]
           [else (values setup #f)])]
    [else (values setup #f)]))

; next-player-count : any/c any/c -> any/c
;   Returns next player count for the supplied state or lookup arguments.
(define (next-player-count count action)
  (case action
    [(left) (if (= count 1) 3 (sub1 count))]
    [(right) (if (= count 3) 1 (add1 count))]
    [else count]))
