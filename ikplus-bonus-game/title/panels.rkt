#lang racket/base

(require "planar.rkt")

(provide title-logo! title-upper-credits! title-lower-credits!
         title-isolated-credits! title-center! title-help! clear-logo-high-plane!)

(define zero-band (make-bytes 20))

(define (title-logo! dst art) (planar-rect-copy! dst 10 40 art 0 0 20 121))
(define (title-upper-credits! dst art)
  (planar-rect-copy! dst 10 62 art 0 120 20 41 #:masked? #t))
(define (title-lower-credits! dst art)
  (planar-rect-copy! dst 10 102 art 0 160 20 41 #:masked? #t))
(define (copy-full-credits! dst art)
  (planar-rect-copy! dst 10 62 art 0 120 20 81)
  (planar-rect-fill! dst 10 40 22 zero-band)
  (planar-rect-fill! dst 10 141 22 zero-band))

(define (title-isolated-credits! dst art install-palette!)
  (copy-full-credits! dst art)
  (install-palette!)
  (planar-promote! dst 10 62 20 81))

(define (title-center! dst black-palette)
  (planar-rect-fill! dst 10 40 120 (subbytes black-palette 0 20)))

(define (clear-logo-high-plane! dst)
  (planar-rect-fill! dst 10 40 120 zero-band '(3)))

(define (title-help! dst art) (planar-rect-copy! dst 10 40 art 20 0 20 120))
