#lang racket/base

(provide make-christmas-activation christmas-reset-prefix! christmas-key!)

(struct christmas-activation ([length #:mutable] [last-ms #:mutable]))

(define sequence "xmas")
(define max-gap-ms 2000)

(define (make-christmas-activation)
  (christmas-activation 0 #f))

(define (christmas-reset-prefix! activation)
  (set-christmas-activation-length! activation 0)
  (set-christmas-activation-last-ms! activation #f))

;; Call for fresh key-down events. 'prefix and 'toggle consume the key;
;; 'pass sends it to the ordinary scene shortcuts.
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
