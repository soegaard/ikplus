#lang racket/base

;;; Input / Controller Actions by Scene

;; Translates fresh controller button edges into scene commands, and held logical controls into the
;; original fight/shield encodings. It is the policy layer between device-neutral input latches and
;; scene dispatch.
;;
;; A pad-observation contains newly pressed button bits and a pad-profile mapping physical
;; contributors to Fire, Start and Select. The current scene and pause state determine their meaning.
;; Each observation yields at most one command, so one press cannot both enter and leave a state;
;; held gameplay directions are handled separately from those command edges.
;;
;; controller-scene-action covers ordinary play and pause. The title, setup, attract and highscore
;; variants implement their distinct navigation rules. controls-fight-code and controls-shield-nibble
;; convert a controls record into the move-table code or shield joystick nibble consumed by the
;; models.

(require "state.rkt" "profiles.rkt" "encoding.rkt")
(provide controller-scene-action controller-title-action controller-setup-action
         controller-attract-action
         controller-highscore-action controls-fight-code controls-shield-nibble)

; pressed-action? : pad-observation? (-> pad-profile? exact-nonnegative-integer?) -> boolean?
;   Tests a newly pressed button against a profile action, ignoring missing profiles and lost-device
;   observations.
(define (pressed-action? event field)
  (define profile (pad-observation-profile event))
  (and profile (not (pad-observation-lost? event))
       (pad-pressed? (pad-observation-pressed event) (field profile))))

;; Take at most one action, using the scene and pause state at observation.
;; In particular, Fire is never a synthetic Space press in ball practice.

; controller-scene-action : pad-observation? symbol? boolean? -> (or/c #f 'title 'play 'pause
;     'pause-fire)
;   Chooses one scene command from fresh controller edges, including Fire during animated pause.
(define (controller-scene-action event scene paused?)
  (cond [(and (not (eq? scene 'title)) paused? (pressed-action? event pad-profile-select)) 'title]
        [(pressed-action? event pad-profile-start) (if (eq? scene 'title) 'play 'pause)]
        [(and (eq? scene 'title) (pressed-action? event pad-profile-fire)) 'play]
        [(and (eq? scene 'fight) paused? (pressed-action? event pad-profile-fire)) 'pause-fire]
        [else #f]))

; controller-title-action : pad-observation? -> (or/c #f 'play 'highscores 'left 'right)
;   Maps title-screen edges to play, scores or an unambiguous left/right player-count selection.
(define (controller-title-action event)
  (define left? (pressed-action? event (lambda (_) pad-left)))
  (define right? (pressed-action? event (lambda (_) pad-right)))
  (or (controller-scene-action event 'title #f)
      (cond [(pressed-action? event pad-profile-select) 'highscores]
            [(and left? (not right?)) 'left]
            [(and right? (not left?)) 'right]
            [else #f])))

; controller-attract-action : pad-observation? -> (or/c #f 'title 'play)
;   Maps Select to the title and Start or Fire to human play during the idle demo.
(define (controller-attract-action event)
  (cond [(pressed-action? event pad-profile-select) 'title]
        [(or (pressed-action? event pad-profile-start) (pressed-action? event
                                                                        pad-profile-fire)) 'play]
        [else #f]))

; controller-highscore-action : pad-observation? boolean? boolean? -> (or/c #f 'title 'pause)
;   Lets Select or Fire leave browsing, while other commands follow normal score-scene pause rules.
(define (controller-highscore-action event browsing? paused?)
  (cond [(and browsing? (or (pressed-action? event pad-profile-select)
                            (pressed-action? event pad-profile-fire)))
         'title]
        [else (controller-scene-action event 'highscores paused?)]))

; controller-setup-action : pad-observation? -> (or/c #f 'clear 'confirm 'join)
;   Maps Select to clear, Start to confirm and Fire to join during player assignment.
(define (controller-setup-action event)
  (cond [(pressed-action? event pad-profile-select) 'clear]
        [(pressed-action? event pad-profile-start) 'confirm]
        [(pressed-action? event pad-profile-fire) 'join]
        [else #f]))

; controls-fight-code : controls? -> (integer-in 0 31)
;   Encodes one assigned player’s held controls for the fight service.
(define (controls-fight-code c)
  (fight-controller-code (controls-up? c) (controls-down? c)
                         (controls-left? c) (controls-right? c) (controls-fire? c)))

; controls-shield-nibble : controls? -> (integer-in 0 15)
;   Encodes one assigned player’s held directions for the ball shield state machine.
(define (controls-shield-nibble c)
  (joystick-nibble (controls-left? c) (controls-right? c) (controls-up? c) (controls-down? c)))
