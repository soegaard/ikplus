#lang racket/base

;;; Attract Mode / Idle-Loop State Machine

;; Owns the automatic title -> computer fight -> Top 50 -> title cycle independently of any GUI or
;; scene implementation. Human takeover cancels the loop; a reset restores its initial deterministic
;; seed and cycle count.
;;
;; An attract-session stores inactive/title/demo/scores phase, a generation incremented at every
;; phase change, completed cycles and the seed carried forward. Completion must match both phase and
;; generation, preventing a delayed score-load or scene callback from resurrecting an older loop.
;; attract-event is an immutable trace value carrying phase/generation and optional scene
;; timing/detail.
;;
;; make-attract-session creates an inactive loop. attract-activate!, attract-cancel! and
;; attract-reset! control its lifetime. attract-current? validates pending work, and
;; attract-complete! accepts a current completion and returns the next scene action. Accessors let
;; adapters observe progression without owning its transitions.

(provide make-attract-session attract-session-phase attract-session-generation
         attract-session-cycles attract-session-seed attract-current?
         attract-activate! attract-cancel! attract-reset! attract-complete!
         (struct-out attract-event))

(struct attract-session (initial-seed [phase #:mutable] [generation #:mutable]
                                      [cycles #:mutable] [seed #:mutable]))
;; initial-seed : exact-nonnegative-integer?
;;   Original random seed restored when the idle-demo loop is reset.
;; phase : symbol?
;;   Current loop phase: inactive, title, demo or scores.
;; generation : exact-nonnegative-integer?
;;   Counter incremented on every phase change to reject delayed work from an earlier phase.
;; cycles : exact-nonnegative-integer?
;;   Number of completed title, computer-fight and score-browser cycles since reset.
;; seed : exact-nonnegative-integer?
;;   Random state carried into the next computer fight and updated after score browsing.
(struct attract-event (kind phase generation cycles scene tick seed detail) #:transparent)
;; kind : symbol?
;;   Trace event name identifying a start, transition, cancellation or other attract-loop observation.
;; phase : symbol?
;;   Attract-loop phase at the time the trace observation was recorded.
;; generation : exact-nonnegative-integer?
;;   Phase-change counter attached to the observation for matching transitions and delayed callbacks.
;; cycles : exact-nonnegative-integer?
;;   Number of completed idle-demo cycles at the time of the observation.
;; scene : (or/c #f symbol?)
;;   Application scene visible when the observation was recorded, or #f if unavailable.
;; tick : (or/c #f exact-nonnegative-integer?)
;;   Scene tick associated with the observation, or #f when no scene tick applies.
;; seed : exact-nonnegative-integer?
;;   Attract random state recorded for reproducibility.
;; detail : (or/c #f (or/c symbol? string? exact-integer? list?))
;;   Event-specific reason or diagnostic payload, or #f when the event needs no extra context.

; make-attract-session : (integer-in 0 #xffffffff) -> attract-session?
;   Creates an inactive demo loop with the supplied seed and no completed cycles.
(define (make-attract-session seed)
  (attract-session seed 'inactive 0 0 seed))

; attract-current? : attract-session? symbol? exact-nonnegative-integer? -> boolean?
;   Checks both phase and generation so delayed work cannot affect a newer scene.
(define (attract-current? session phase generation)
  (and (eq? (attract-session-phase session) phase)
       (= (attract-session-generation session) generation)))

; set-phase! : attract-session? (or/c 'inactive 'title 'demo 'scores) -> void?
;   Changes the loop phase and increments its generation even when re-entering the same phase.
(define (set-phase! session phase)
  (set-attract-session-phase! session phase)
  (set-attract-session-generation! session (add1 (attract-session-generation session))))

; attract-activate! : attract-session? [#:demo? boolean?] -> void?
;   Starts the idle loop at the title, or directly at the computer fight when requested.
(define (attract-activate! session #:demo? [demo? #f])
  (set-phase! session (if demo? 'demo 'title)))

; attract-cancel! : attract-session? -> void?
;   Marks the loop inactive and invalidates pending work by advancing its generation.
(define (attract-cancel! session)
  (set-phase! session 'inactive))

; attract-reset! : attract-session? -> void?
;   Restores the initial random seed, clears the cycle count and cancels the current loop.
(define (attract-reset! session)
  (set-attract-session-seed! session (attract-session-initial-seed session))
  (set-attract-session-cycles! session 0)
  (attract-cancel! session))

; attract-complete! : attract-session? exact-nonnegative-integer? symbol? [#:next-seed (or/c #f
;     (integer-in 0 #xffffffff))] -> (or/c #f 'begin-demo 'begin-score-browser 'begin-title)
;   Accepts a completion only for the matching phase and generation, then returns the next scene
;   action.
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
