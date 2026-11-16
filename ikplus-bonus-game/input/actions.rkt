#lang racket/base

(require "state.rkt" "profiles.rkt" "../fight/input.rkt" "../physics/ikplus-shield.rkt")
(provide controller-scene-action controller-title-action controller-setup-action controller-attract-action
         controller-highscore-action controls-fight-code controls-shield-nibble)

(define (pressed-action? event field)
  (define profile (pad-observation-profile event))
  (and profile (not (pad-observation-lost? event))
       (pad-pressed? (pad-observation-pressed event) (field profile))))

;; Take at most one action, using the scene and pause state at observation.
;; In particular, Fire is never a synthetic Space press in ball practice.
(define (controller-scene-action event scene paused?)
  (cond [(and (not (eq? scene 'title)) paused? (pressed-action? event pad-profile-select)) 'title]
        [(pressed-action? event pad-profile-start) (if (eq? scene 'title) 'play 'pause)]
        [(and (eq? scene 'title) (pressed-action? event pad-profile-fire)) 'play]
        [(and (eq? scene 'fight) paused? (pressed-action? event pad-profile-fire)) 'pause-fire]
        [else #f]))

(define (controller-title-action event)
  (define left? (pressed-action? event (lambda (_) pad-left)))
  (define right? (pressed-action? event (lambda (_) pad-right)))
  (or (controller-scene-action event 'title #f)
      (cond [(pressed-action? event pad-profile-select) 'highscores]
            [(and left? (not right?)) 'left]
            [(and right? (not left?)) 'right]
            [else #f])))

(define (controller-attract-action event)
  (cond [(pressed-action? event pad-profile-select) 'title]
        [(or (pressed-action? event pad-profile-start) (pressed-action? event pad-profile-fire)) 'play]
        [else #f]))

(define (controller-highscore-action event browsing? paused?)
  (cond [(and browsing? (or (pressed-action? event pad-profile-select)
                             (pressed-action? event pad-profile-fire)))
         'title]
        [else (controller-scene-action event 'highscores paused?)]))

(define (controller-setup-action event)
  (cond [(pressed-action? event pad-profile-select) 'clear]
        [(pressed-action? event pad-profile-start) 'confirm]
        [(pressed-action? event pad-profile-fire) 'join]
        [else #f]))

(define (controls-fight-code c)
  (fight-controller-code (controls-up? c) (controls-down? c)
                         (controls-left? c) (controls-right? c) (controls-fire? c)))

(define (controls-shield-nibble c)
  (joystick-nibble (controls-left? c) (controls-right? c) (controls-up? c) (controls-down? c)))
