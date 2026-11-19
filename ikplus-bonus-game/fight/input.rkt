#lang racket/base

;;; Fight / Human Move Translation

;; Converts a tick's human controls into move requests understood by the original animation
;; interpreter. Device polling and player assignment happen upstream; this module deals only with
;; fighter slots and game control codes.
;;
;; Each control code uses active-low direction bits 0..3 and active-high Fire bit 4, with 15 meaning
;; neutral. Four original lookup maps cover the two facings and normal versus close-threat
;; situations. pair-geometry and the ordered opponent checks select the close-threat map; recent
;; turning affects the normal map's facing. Results phases force idle requests.
;;
;; fight-controller-code re-exports the boolean-to-code encoder. input-move performs one table
;; lookup. translate-human-controls! first normalizes the input vector, and
;; translate-fighter-controls! consumes an already validated snapshot to update human fighters'
;; current and last nonzero move requests.

(require "../input/encoding.rkt")

(require "bank.rkt" "state.rkt" "../game/players.rkt")

(provide fight-controller-code translate-human-controls! translate-fighter-controls! input-move)

; input-move : fight-bank? (integer-in 0 31) (integer-in 0 1) boolean? -> byte?
;   Maps a five-bit control code to a move using facing and the normal or close-threat control table.
(define (input-move bank code facing context?)
  (unless (and (exact-integer? code) (<= 0 code 31))
    (raise-argument-error 'input-move "integer in [0,31]" code))
  (bank-u8 bank 'controls (+ #x6e6c code (* facing 32) (if context? 64 0))))

; ordered-opponents : (vectorof (vector/c (integer-in 0 2) (integer-in 0 2)))
;   The two other fighter slots, in the order used by close-threat input lookup.
(define ordered-opponents '#(#(1 2) #(0 2) #(0 1)))

; context-map? : fight-state? fighter? -> boolean?
;   Reports whether a nearby facing opponent's threat should select the alternate human control table.
(define (context-map? state f)
  (define opponents (vector-ref ordered-opponents (fighter-slot f)))
  (define other (fighter-at state (vector-ref opponents 0)))
  (and (zero? (fighter-hold f)) (not (zero? (fighter-threat other)))
       (let-values ([(geometry q) (pair-geometry other f)])
         (if (fighters-facing? geometry)
             (< q 8)
             (let-values ([(g q) (pair-geometry f (fighter-at state (vector-ref opponents 1)))])
               (and (fighters-facing? g) (< q 8)))))))

; translate-human-controls! : fight-state? (vectorof (integer-in 0 31)) [#:results? boolean?] -> void?
;   Normalizes controller codes into fighter slots and translates them into move requests for play or
;   results.
(define (translate-human-controls! state controller-codes #:results? [results? #f])
  (translate-fighter-controls! state
                               (normalize-player-codes 'translate-human-controls! controller-codes
                                                       (positive? (fighter-human
                                                                   (fighter-at state 2))))
                               #:results? results?))

;; The simulation calls this only after validating the tick snapshot.

; translate-fighter-controls! : fight-state? (vector/c (integer-in 0 31) (integer-in 0 31) (integer-in
;     0 31)) [#:results? boolean?] -> void?
;   The simulation calls this only after validating the tick snapshot.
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
