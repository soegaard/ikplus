#lang racket/base

(provide player-count? player-roster player-rules player-color validate-player-options
         normalize-roster normalize-player-codes)

(define (player-count? n) (and (exact-integer? n) (<= 1 n 3)))

(define (player-roster count)
  (case count
    [(1) '#(1 0 0)] [(2) '#(1 1 0)] [(3) '#(1 1 1)]
    [else (raise-argument-error 'player-roster "player count from 1 to 3" count)]))

(define (player-rules count) (if (= count 1) 'retail 'local))
(define (player-color slot) (vector-ref '#("WHITE" "RED" "BLUE") slot))

(define (validate-player-options count controller-mode practice-or-capture?)
  (unless (player-count? count)
    (raise-user-error 'ikplus "--players must be 1, 2, or 3"))
  (when (> count 1)
    (when practice-or-capture?
      (raise-user-error 'ikplus "practice and scenery capture options require --players 1"))
    (when (eq? controller-mode 'off)
      (raise-user-error 'ikplus "local multiplayer needs --controller auto"))))

(define (normalize-roster humans rules)
  (define allowed
    (case rules
      [(retail) '(#(1 0 0) #(0 1 0) #(1 1 0) #(0 0 0))]
      [(local) '(#(1 1 0) #(1 1 1))]
      [else (raise-argument-error 'make-fight-session "'retail or 'local" rules)]))
  (define flags (if (list? humans) (list->vector humans) humans))
  (unless (member flags allowed)
    (raise-arguments-error 'make-fight-session "invalid human roster for these rules"
                           "rules" rules "humans" humans))
  (vector->immutable-vector flags))

(define (normalize-player-codes who codes blue-human?)
  (unless (and (vector? codes)
               (or (= (vector-length codes) 3)
                   (and (not blue-human?) (= (vector-length codes) 2)))
               (for/and ([code (in-vector codes)])
                 (and (exact-integer? code) (<= 0 code 31))))
    (raise-argument-error who
                          (if blue-human? "three controller codes from 0 to 31"
                              "two or three controller codes from 0 to 31")
                          codes))
  (if (= (vector-length codes) 3) codes
      (vector (vector-ref codes 0) (vector-ref codes 1) #x0f)))
