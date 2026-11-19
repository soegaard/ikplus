#lang racket/base

;;; Title / Player Setup
;; Multiplayer join/confirm/clear setup model.

(require "../input/players.rkt")

(provide make-player-setup player-setup-act player-setup-ready? player-setup-clear
         next-player-count (struct-out player-setup))

(struct player-setup (count sources) #:transparent)
;; count : (integer-in 1 3)
;;   Number of human slots to fill before starting a local two- or three-player match.
;; sources : (vectorof (or/c #f 'keyboard exact-nonnegative-integer?))
;;   Immutable white/red/blue input assignments; each is keyboard, a controller instance ID or #f when
;;   unassigned.

; make-player-setup : any/c [any/c] -> player-setup?
;   Creates a two- or three-human assignment screen, optionally assigning the initiating source to
;   white.
(define (make-player-setup count [source #f])
  (unless (memv count '(2 3)) (raise-argument-error 'make-player-setup "2 or 3 players" count))
  (player-setup count (vector-immutable source #f #f)))

; player-setup-ready? : any/c -> boolean?
;   Reports whether every requested human slot has an input source.
(define (player-setup-ready? setup)
  (null? (missing-source-slots (player-setup-count setup) (player-setup-sources setup))))

; player-setup-clear : any/c any/c -> any/c
;   Returns an assignment copy with the selected slot empty, or the existing setup if already empty.
(define (player-setup-clear setup slot)
  (if (vector-ref (player-setup-sources setup) slot)
      (struct-copy player-setup setup [sources (set-player-source (player-setup-sources
                                                                   setup) slot #f)])
      setup))

; player-setup-act : any/c any/c any/c -> (or/c (or/c (values any/c any/c) (values any/c boolean?))
;     (values any/c boolean?))
;   Applies a device's join, clear or confirm action and reports whether a fully assigned match should
;   start.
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
;   Cycles the title selection through one, two and three humans in the requested direction.
(define (next-player-count count action)
  (case action
    [(left) (if (= count 1) 3 (sub1 count))]
    [(right) (if (= count 3) 1 (add1 count))]
    [else count]))
