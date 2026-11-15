#lang racket/base

(require "bank.rkt" "state.rkt" "../game/players.rkt")

(provide fight-controller-code translate-human-controls! translate-fighter-controls! input-move)

(define (fight-controller-code up? down? left? right? fire?)
  (+ (if (and up? (not down?)) 0 1)
     (if (and down? (not up?)) 0 2)
     (if (and left? (not right?)) 0 4)
     (if (and right? (not left?)) 0 8)
     (if fire? 16 0)))

(define (input-move bank code facing context?)
  (unless (and (exact-integer? code) (<= 0 code 31))
    (raise-argument-error 'input-move "integer in [0,31]" code))
  (bank-u8 bank 'controls (+ #x6e6c code (* facing 32) (if context? 64 0))))

(define ordered-opponents '#(#(1 2) #(0 2) #(0 1)))

(define (context-map? state f)
  (define opponents (vector-ref ordered-opponents (fighter-slot f)))
  (define other (fighter-at state (vector-ref opponents 0)))
  (and (zero? (fighter-hold f)) (not (zero? (fighter-threat other)))
       (let-values ([(geometry q) (pair-geometry other f)])
         (if (fighters-facing? geometry)
             (< q 8)
             (let-values ([(g q) (pair-geometry f (fighter-at state (vector-ref opponents 1)))])
               (and (fighters-facing? g) (< q 8)))))))

(define (translate-human-controls! state controller-codes #:results? [results? #f])
  (translate-fighter-controls! state
                               (normalize-player-codes 'translate-human-controls! controller-codes
                                                       (positive? (fighter-human (fighter-at state 2))))
                               #:results? results?))

;; The simulation calls this only after validating the tick snapshot.
(define (translate-fighter-controls! state controller-codes #:results? [results? #f])
  (for ([f (in-vector (fight-state-fighters state))] [code (in-vector controller-codes)])
    (unless (zero? (fighter-human f))
      (define context? (and (not results?) (context-map? state f)))
      (define facing (if context? (fighter-facing f)
                         (bitwise-xor (fighter-facing f) (fighter-turn f))))
      (define move
        (if results? 0
            (input-move (fight-state-bank state) code facing context?)))
      (set-fighter-request! f move)
      (unless (zero? move) (set-fighter-last-request! f move)))))
