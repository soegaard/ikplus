#lang racket/base

(provide make-attract-session attract-session-phase attract-session-generation
         attract-session-cycles attract-session-seed attract-current?
         attract-activate! attract-cancel! attract-reset! attract-complete!
         (struct-out attract-event))

(struct attract-session (initial-seed [phase #:mutable] [generation #:mutable]
                                      [cycles #:mutable] [seed #:mutable]))
(struct attract-event (kind phase generation cycles scene tick seed detail) #:transparent)

(define (make-attract-session seed)
  (attract-session seed 'inactive 0 0 seed))

(define (attract-current? session phase generation)
  (and (eq? (attract-session-phase session) phase)
       (= (attract-session-generation session) generation)))

(define (set-phase! session phase)
  (set-attract-session-phase! session phase)
  (set-attract-session-generation! session (add1 (attract-session-generation session))))

(define (attract-activate! session #:demo? [demo? #f])
  (set-phase! session (if demo? 'demo 'title)))

(define (attract-cancel! session)
  (set-phase! session 'inactive))

(define (attract-reset! session)
  (set-attract-session-seed! session (attract-session-initial-seed session))
  (set-attract-session-cycles! session 0)
  (attract-cancel! session))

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
              (raise-argument-error 'attract-complete! "unsigned 32-bit seed after browsing" next-seed))
            (set-attract-session-seed! session next-seed)
            (set-attract-session-cycles! session (add1 (attract-session-cycles session)))
            (set-phase! session 'title)
            'begin-title))]
    [else #f]))
