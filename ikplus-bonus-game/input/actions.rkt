#lang racket/base

(require "state.rkt" "profiles.rkt" "../fight/input.rkt" "../physics/ikplus-shield.rkt")
(provide controller-scene-action controls-fight-code controls-shield-nibble)

;; Take at most one action, using the scene and pause state at observation.
;; In particular, Fire is never a synthetic Space press in ball practice.
(define (controller-scene-action event scene paused?)
  (define profile (pad-observation-profile event))
  (define pressed (pad-observation-pressed event))
  (and profile (not (pad-observation-lost? event))
       (cond [(and (not (eq? scene 'title)) paused?
                   (pad-pressed? pressed (pad-profile-select profile))) 'title]
             [(pad-pressed? pressed (pad-profile-start profile))
              (if (eq? scene 'title) 'play 'pause)]
             [(and (eq? scene 'title) (pad-pressed? pressed (pad-profile-fire profile))) 'play]
             [else #f])))

(define (controls-fight-code c)
  (fight-controller-code (controls-up? c) (controls-down? c)
                         (controls-left? c) (controls-right? c) (controls-fire? c)))

(define (controls-shield-nibble c)
  (joystick-nibble (controls-left? c) (controls-right? c) (controls-up? c) (controls-down? c)))
