#lang racket/base

;;; Christmas / Activation
;; Recognize the XMAS activation sequence and reset partial input.

(provide make-christmas-activation christmas-reset-prefix! christmas-key!)

(struct christmas-activation ([length #:mutable] [last-ms #:mutable]))
;; Fields are listed in constructor order.
;; length: Length retained by the christmas activation record.
;; last-ms: Last ms retained by the christmas activation record.
;; Mutable fields belong to the component that created the record.

; sequence : string?
;   Holds sequence for the operations in this module.
(define sequence "xmas")

; max-gap-ms : exact-integer?
;   Defines max gap ms in the representation used by this module.
(define max-gap-ms 2000)

; make-christmas-activation : -> christmas-activation?
;   Creates christmas activation for the supplied arguments.
(define (make-christmas-activation)
  (christmas-activation 0 #f))

; christmas-reset-prefix! : any/c -> any/c
;   Applies christmas reset prefix to the supplied mutable state.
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
