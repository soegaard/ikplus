#lang racket/base

;;; Fight / Three-Slot Multiplayer Tests

;; Checks the fight model's local multiplayer extensions using the original bank and three-slot
;; neutral/control vectors. The same per-fighter input translation must work for white, red and blue
;; in both facings and in the close-threat context.
;;
;; Generated score patterns cover every ordering and tie arrangement. The tests verify that local
;; result processing retains all human slots, awards remaining time only to an outright winner and
;; gives blue the complete score-derived belt progression. These are headless RackUnit checks run
;; with raco test; the assertions distinguish local rules from the solo campaign's elimination
;; policy.

(require rackunit racket/list "../input.rkt" "../round.rkt" "../rules.rkt" "../session.rkt"
         "../state.rkt"
         "../bank.rkt" "../score.rkt" "../../game/players.rkt")

; bank : fight-bank?
;   Original fighter poses and tables shared by the deterministic fight fixtures.
(define bank (load-fight-bank))

; neutral : (vectorof (integer-in 0 31))
;   Active-low neutral control codes for all three local players.
(define neutral '#(15 15 15))

(test-case "All fighter slots translate inputs in both facings, including blue's context map"
  (define state (make-fight-session bank #:humans '#(1 1 1) #:rules 'local))
  (define fighters (fight-state-fighters state))
  (for ([f (in-vector fighters)]) (set-fighter-hold! f 1))
  (for* ([facing '(0 1)] [code (in-range 32)])
    (define codes (vector code (modulo (+ code 7) 32) (modulo (+ code 16) 32)))
    (for ([f (in-vector fighters)]) (set-fighter-facing! f facing) (set-fighter-turn! f 0))
    (translate-human-controls! state codes)
    (for ([f (in-vector fighters)] [actual-code (in-vector codes)])
      (check-equal? (fighter-request f) (input-move bank actual-code facing #f))))
  (define white (fighter-at state 0))
  (define red (fighter-at state 1))
  (define blue (fighter-at state 2))
  (set-fighter-x! blue 60)
  (set-fighter-facing! blue 0)
  (set-fighter-hold! blue 0)
  (set-fighter-x! white 114)
  (set-fighter-facing! white 1)
  (set-fighter-threat! white #x40)
  (set-fighter-x! red 72)
  (set-fighter-facing! red 1)
  (translate-human-controls! state '#(15 15 11))
  (check-equal? (fighter-request blue) 7 "distant facing white prevents fallback")
  (set-fighter-facing! white 0)
  (translate-human-controls! state '#(15 15 11))
  (check-equal? (fighter-request blue) #x14 "blue falls back to red")
  (set-fighter-threat! white 0)
  (translate-human-controls! state '#(15 15 11))
  (check-equal? (fighter-request blue) 7 "white's threat gates the context map")
  (check-exn exn:fail:contract? (lambda () (fight-service-step! state '#(15 15))))
  (check-exn exn:fail:contract? (lambda () (fight-service-step! state '#(15 15 32))))
  (check-equal? (fight-state-tick state) 0)
  (check-exn exn:fail:contract? (lambda () (make-fight-session bank #:humans '(1 1 1)))))

; orderings : (listof (listof (integer-in 0 2)))
;   Canonical three-fighter score patterns covering every ordering and tie arrangement without gaps in
;   rank values.
(define orderings
  (for*/list ([a (in-range 3)] [b (in-range 3)] [c (in-range 3)]
                               #:do [(define scores (list a b c))
                                     (define ranks (sort (remove-duplicates scores) <))]
                               #:when (equal? ranks (range (length ranks))))
    scores))

(test-case "Local results keep every human and award time only to a unique winner"
  (check-equal? (length orderings) 13)
  (for* ([count '(2 3)] [points (in-list orderings)])
    (define humans (player-roster count))
    (define state (make-fight-session bank #:humans humans #:rules 'local #:speed 0))
    (define r (fight-state-round state))
    (set-fight-round-number! r 2) ; idle humans are eligible for removal in the retail path
    (set-fight-round-time! r 3)
    (for ([f (in-vector (fight-state-fighters state))] [p (in-list points)])
      (set-fighter-points! f p))
    (define leaders
      (for/list ([p (in-list points)] [i (in-naturals)] #:when (= p (apply max
                                                                           points))) i))
    (begin-results! state)
    (check-equal? (fight-round-outcome r) (local-result leaders))
    (check-equal? (fight-round-hold r) 100)
    (define visited '())
    (define (trace event payload)
      (when (eq? event 'round-phase) (set! visited (cons (list (car payload) (caddr
                                                                              payload)) visited))))
    (for ([_ (in-range 800)] #:break (eq? (fight-round-phase r) 'fight))
      (fight-service-step! state neutral #:trace trace))
    (check-eq? (fight-round-phase r) 'fight)
    (check-equal? (for/vector ([f (in-vector (fight-state-fighters state))]) (fighter-human
                                                                              f)) humans)
    (define unique? (= (length leaders) 1))
    (check-equal? (map car (reverse visited))
                  (if unique? '(announce time-intro time-award final-hold
                                         continuation fight)
                      '(announce final-hold continuation fight)))
    (check-equal? (assq 'final-hold visited) '(final-hold 50))
    (check-equal? (assq 'continuation visited) '(continuation 20))
    (check-equal? (for/list ([f (in-vector (fight-state-fighters state))])
                    (fighter-total-score f))
                  (for/list ([i (in-range 3)]) (if (and unique? (= i (car
                                                                      leaders))) #x0300 0)))))

(test-case "Blue's belt uses white's complete rank sequence"
  (define white (make-fighter 0 1))
  (define blue (make-fighter 2 1))
  (for ([rank (in-range 24)])
    (define total
      (if (= rank 0) 0 (arithmetic-shift (bank-u16 bank 'belts (+ #xa9e4 (* 2
                                                                            (sub1 rank)))) 8)))
    (set-fighter-total-score! white total)
    (set-fighter-total-score! blue total)
    (check-equal? (belt-rank bank total) rank)
    (check-equal? (belt-color bank blue) (belt-color bank white))))
