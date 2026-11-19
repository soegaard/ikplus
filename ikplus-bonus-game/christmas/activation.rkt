#lang racket/base

;;; Christmas / Activation
;; Recognize the XMAS activation sequence and reset partial input.

(provide make-christmas-activation christmas-reset-prefix! christmas-key!)

(struct christmas-activation ([length #:mutable] [last-ms #:mutable]))
;; length : exact-nonnegative-integer?
;;   Number of consecutive characters already matched in the XMAS activation sequence.
;; last-ms : (or/c #f real?)
;;   Timestamp of the last matched character, or #f before a sequence starts; used to expire a partial
;;   match.

; sequence : string?
;   Case-normalized characters that toggle the Christmas easter egg.
(define sequence "xmas")

; max-gap-ms : exact-integer?
;   Maximum milliseconds allowed between characters before a partial activation expires.
(define max-gap-ms 2000)

; make-christmas-activation : -> christmas-activation?
;   Creates an empty keyboard-sequence matcher with no previous key timestamp.
(define (make-christmas-activation)
  (christmas-activation 0 #f))

; christmas-reset-prefix! : any/c -> any/c
;   Discards a partial XMAS match and its timing reference.
(define (christmas-reset-prefix! activation)
  (set-christmas-activation-length! activation 0)
  (set-christmas-activation-last-ms! activation #f))

;; Call for fresh key-down events. 'prefix and 'toggle consume the key;
;; 'pass sends it to the ordinary scene shortcuts.

; christmas-key! : any/c any/c any/c [#:modified? boolean?] -> symbol?
;   Call for fresh key-down events.
(define (christmas-key! activation raw-key now #:modified? [modified? #f])
  (define last (christmas-activation-last-ms activation))
  (when (and last (> (- now last) max-gap-ms))
    (christmas-reset-prefix! activation))
  (define key (if (char? raw-key) (char-downcase raw-key) raw-key))
  (define length (christmas-activation-length activation))
  (cond
    [(memq key '(shift rshift control rcontrol alt ralt meta rmeta menu release))
     'pass]
    [modified?
     (christmas-reset-prefix! activation)
     'pass]
    [(eqv? key (string-ref sequence length))
     (define next (add1 length))
     (cond [(= next (string-length sequence))
            (christmas-reset-prefix! activation)
            'toggle]
           [else
            (set-christmas-activation-length! activation next)
            (set-christmas-activation-last-ms! activation now)
            'prefix])]
    [(eqv? key #\x)
     (set-christmas-activation-length! activation 1)
     (set-christmas-activation-last-ms! activation now)
     'prefix]
    [else
     (christmas-reset-prefix! activation)
     'pass]))
