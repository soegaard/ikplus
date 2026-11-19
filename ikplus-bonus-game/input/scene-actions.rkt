#lang racket/base

;;; Input / Keyboard and Click Command Routing

;; Maps keyboard keys and scene clicks to symbolic application commands without performing the
;; commands. Keeping this policy pure makes the differences between title, fight, scores and bonus
;; scenes testable without a window.
;;
;; Inputs are the scene symbol, key, pause state and optional campaign/attract flags. A result is a
;; command symbol or #f. Global toggles are checked first; scene-specific rules preserve Space as
;; fight Fire, restrict bonus debugging during campaigns and distinguish starting human play from
;; leaving a manually opened score browser.
;;
;; scene-key-action implements that dispatch, including pause-only stepping and the trousers request.
;; scene-click-action starts play from the title or selects ball inspection in the bonus scene. Held
;; directions are translated elsewhere and do not pass through these command mappings.

(provide scene-key-action scene-click-action)

; scene-key-action : symbol? (or/c char? symbol?) boolean? [#:campaign? boolean?] [#:attract?
;     boolean?] -> (or/c #f symbol?)
;   Maps a key to a global or scene-specific command, applying pause, campaign and attract-mode
;   restrictions.
(define (scene-key-action scene key paused? #:campaign? [campaign? #f] #:attract? [attract? #f])
  (case key
    [(#\r) 'restart]
    [(#\p) 'pause]
    [(#\m) 'sound]
    [(f1) 'diagnostics]
    [(f3) 'music]
    [(#\f) 'fps]
    [(#\l) 'save-trace]
    [else
     (case scene
       [(title)
        (case key
          [(#\space #\return #\newline numpad-enter) 'play]
          [(#\h) 'highscores]
          [(#\b) 'bonus]
          [(#\o) 'bomb]
          [(escape) 'close]
          [(#\n) (and paused? 'step)]
          [else #f])]
       [(fight)
        (case key
          [(escape) 'title]
          [(#\space #\return #\newline numpad-enter) (if attract? 'play (and paused? 'pause-fire))]
          [(#\s) (and paused? 'pause-effects)]
          [(#\n) (and paused? 'step)]
          [(f6 f7 f8 f9 f10) 'speed]
          [(#\b) 'belt]
          [(#\t) (and (not paused?) 'trousers)]
          [else #f])]
       [(highscores)
        (case key
          [(escape) 'title]
          [(#\space #\return #\newline numpad-enter) (if attract? 'play 'leave-score-browser)]
          [(#\n) (and paused? 'step)]
          [else #f])]
       [(bomb)
        (case key
          [(escape) 'title]
          [(#\n) (and paused? 'step)]
          [else #f])]
       [(bonus)
        (case key
          [(#\space) (and (not campaign?) 'pause)]
          [(escape) 'title]
          [(#\n) (and (or paused? (not campaign?)) 'step)]
          [(#\s) (and (not campaign?) 'next-spawn)]
          [(#\o) 'outline]
          [(#\b) 'scenery]
          [(#\c) (and (not campaign?) 'collisions)]
          [(#\h) (and (not campaign?) 'fighter-hit)]
          [(#\d) (and (not campaign?) 'deflect)]
          [(#\0 #\1 #\2 #\3) 'select]
          [else #f])])]))

; scene-click-action : symbol? -> (or/c #f 'play 'inspect)
;   Maps a title click to play and a ball-bonus click to inspection; other scenes ignore clicks.
(define (scene-click-action scene)
  (case scene [(title) 'play] [(bonus) 'inspect] [else #f]))
