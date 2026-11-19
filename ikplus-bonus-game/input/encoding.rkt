#lang racket/base

;;; Input / Original Direction and Fire Codes

;; Converts logical booleans into the small integer encodings consumed by the original fight and
;; ball-shield tables. This boundary lets keyboard and controller input share exactly the same model
;; behavior.
;;
;; fight-controller-code places Up, Down, Left and Right in active-low bits 0..3 and Fire in
;; active-high bit 4. Neutral is 15, and neutral with Fire is 31. Opposed directions cancel on each
;; axis instead of producing an impossible diagonal.
;;
;; joystick-nibble encodes directions alone using the JOYDAT interpretation at $1B8E: 15 is neutral;
;; 10/11/9 are left-up/middle/down; 6/7/5 are the corresponding right directions; 14 and 13 mean
;; vertical-only Up and Down. Both exported functions are pure conversions and keep no held-key
;; state.

(provide fight-controller-code joystick-nibble)

; fight-controller-code : boolean? boolean? boolean? boolean? boolean? -> (integer-in 0 31)
;   Encodes directions and Fire as the original fight control byte.
(define (fight-controller-code up? down? left? right? fire?)
  (+ (if (and up? (not down?)) 0 1)
     (if (and down? (not up?)) 0 2)
     (if (and left? (not right?)) 0 4)
     (if (and right? (not left?)) 0 8)
     (if fire? 16 0)))

;; Encode a digital keyboard direction as the active-low nibble produced by
;; the original JOYDAT decoding at $1B8E. Opposed directions cancel.
;; 15=neutral, 10/11/9=left up/middle/down,
;; 6/7/5=right up/middle/down, 14=up only, 13=down only.

; joystick-nibble : boolean? boolean? boolean? boolean? -> (integer-in 0 15)
;   Encodes held directions as the original active-low four-bit joystick value.
(define (joystick-nibble left? right? up? down?)
  (define h (cond [(and left? (not right?)) 'left]
                  [(and right? (not left?)) 'right]
                  [else 'center]))
  (define v (cond [(and up? (not down?)) 'up]
                  [(and down? (not up?)) 'down]
                  [else 'middle]))
  (case h
    [(left) (case v [(up) 10] [(down) 9] [else 11])]
    [(right) (case v [(up) 6] [(down) 5] [else 7])]
    [else (case v [(up) 14] [(down) 13] [else 15])]))
