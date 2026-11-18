#lang racket/base

;;; Title / Panels
;; Title logo, credit panels and source panel operations.

(require "planar.rkt")

(provide title-logo! title-upper-credits! title-lower-credits!
         title-isolated-credits! title-center! title-help! clear-logo-high-plane!)

; zero-band : bytes?
;   Holds zero band for the operations in this module.
(define zero-band (make-bytes 20))

; title-logo! : any/c any/c -> any/c
;   Applies title logo to the supplied mutable state.
(define (title-logo! dst art) (planar-rect-copy! dst 10 40 art 0 0 20 121))

; title-upper-credits! : any/c any/c -> any/c
;   Applies title upper credits to the supplied mutable state.
(define (title-upper-credits! dst art)
  (planar-rect-copy! dst 10 62 art 0 120 20 41 #:masked? #t))

; title-lower-credits! : any/c any/c -> any/c
;   Applies title lower credits to the supplied mutable state.
(define (title-lower-credits! dst art)
  (planar-rect-copy! dst 10 102 art 0 160 20 41 #:masked? #t))

; copy-full-credits! : any/c any/c -> any/c
;   Applies copy full credits to the supplied mutable state.
(define (copy-full-credits! dst art)
  (planar-rect-copy! dst 10 62 art 0 120 20 81)
  (planar-rect-fill! dst 10 40 22 zero-band)
  (planar-rect-fill! dst 10 141 22 zero-band))

; title-isolated-credits! : any/c any/c any/c -> any/c
;   Applies title isolated credits to the supplied mutable state.
(define (title-isolated-credits! dst art install-palette!)
  (copy-full-credits! dst art)
  (install-palette!)
  (planar-promote! dst 10 62 20 81))

; title-center! : any/c any/c -> any/c
;   Applies title center to the supplied mutable state.
(define (title-center! dst black-palette)
  (planar-rect-fill! dst 10 40 120 (subbytes black-palette 0 20)))

; clear-logo-high-plane! : any/c -> any/c
;   Clears logo high plane in the supplied mutable state.
(define (clear-logo-high-plane! dst)
  (planar-rect-fill! dst 10 40 120 zero-band '(3)))

; title-help! : any/c any/c -> any/c
;   Applies title help to the supplied mutable state.
(define (title-help! dst art) (planar-rect-copy! dst 10 40 art 20 0 20 120))
