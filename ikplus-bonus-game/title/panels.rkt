#lang racket/base

;;; Title / Original Planar Panel Operations

;; Paints the fixed logo, credits and help artwork into the title's row-interleaved four-plane
;; screen. These operations are called by script stages; they do not own animation timing or Skia
;; resources.
;;
;; The central panel is 160 pixels wide, represented as twenty bytes per bitplane row. Logo/help
;; copying replaces the relevant region, while upper/lower credit overlays preserve destination
;; pixels where the source's four planes are all zero. Isolated credits also install their palette
;; and promote nonzero indices into the upper palette half.
;;
;; The title-logo!, title-upper-credits!, title-lower-credits!, title-isolated-credits! and
;; title-help! painters implement those stage operations. title-center! fills the middle region and
;; clear-logo-high-plane! clears only plane 3. The application's current help text is overlaid later
;; by title/render.rkt.

(require "planar.rkt")

(provide title-logo! title-upper-credits! title-lower-credits!
         title-isolated-credits! title-center! title-help! clear-logo-high-plane!)

; zero-band : bytes?
;   Twenty blank bytes spanning the central 160-pixel-wide title panel in one bitplane.
(define zero-band (make-bytes 20))

; title-logo! : any/c any/c -> any/c
;   Copies the original 160-pixel-wide logo panel into the center of the planar screen.
(define (title-logo! dst art) (planar-rect-copy! dst 10 40 art 0 0 20 121))

; title-upper-credits! : any/c any/c -> any/c
;   Overlays the upper credit artwork while preserving destination pixels under transparent source
;   pixels.
(define (title-upper-credits! dst art)
  (planar-rect-copy! dst 10 62 art 0 120 20 41 #:masked? #t))

; title-lower-credits! : any/c any/c -> any/c
;   Overlays the lower credit artwork while preserving destination pixels under transparent source
;   pixels.
(define (title-lower-credits! dst art)
  (planar-rect-copy! dst 10 102 art 0 160 20 41 #:masked? #t))

; copy-full-credits! : any/c any/c -> any/c
;   Replaces the center with the full credits and clears the strips above and below them.
(define (copy-full-credits! dst art)
  (planar-rect-copy! dst 10 62 art 0 120 20 81)
  (planar-rect-fill! dst 10 40 22 zero-band)
  (planar-rect-fill! dst 10 141 22 zero-band))

; title-isolated-credits! : any/c any/c any/c -> any/c
;   Copies the credits, installs their palette and promotes nonzero pixels into the upper palette
;   half.
(define (title-isolated-credits! dst art install-palette!)
  (copy-full-credits! dst art)
  (install-palette!)
  (planar-promote! dst 10 62 20 81))

; title-center! : any/c any/c -> any/c
;   Fills the central title rectangle using the first twenty bytes of the supplied black-palette
;   pattern.
(define (title-center! dst black-palette)
  (planar-rect-fill! dst 10 40 120 (subbytes black-palette 0 20)))

; clear-logo-high-plane! : any/c -> any/c
;   Clears only bitplane 3 of the central title rectangle.
(define (clear-logo-high-plane! dst)
  (planar-rect-fill! dst 10 40 120 zero-band '(3)))

; title-help! : any/c any/c -> any/c
;   Copies the original help-card panel from the right half of the title artwork into the screen
;   center.
(define (title-help! dst art) (planar-rect-copy! dst 10 40 art 20 0 20 120))
