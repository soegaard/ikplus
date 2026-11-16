#lang racket/base

(provide initial-scene scene-key-action scene-click-action
         press-key! release-key! clear-shield-input! consume-control-keys! shield-key-down?)

(define (initial-scene skip-title? periscope? ambient-capture? ambient-preview? [fight? #f])
  (cond [(or skip-title? periscope? ambient-capture? ambient-preview?) 'bonus]
        [fight? 'fight]
        [else 'title]))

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
          [(#\t) 'trails]
          [(#\o) 'outline]
          [(#\b) 'scenery]
          [(#\c) (and (not campaign?) 'collisions)]
          [(#\h) (and (not campaign?) 'fighter-hit)]
          [(#\d) (and (not campaign?) 'deflect)]
          [(#\0 #\1 #\2 #\3) 'select]
          [else #f])])]))

(define (scene-click-action scene)
  (case scene [(title) 'play] [(bonus) 'inspect] [else #f]))

(define (press-key! held key)
  (cond [(hash-ref held key #f) #f]
        [else (hash-set! held key 'held) #t]))

(define (release-key! held key) (hash-remove! held key))

(define (clear-shield-input! held)
  ;; Ignore repeat events from directions down at a scene change until release.
  (consume-control-keys! held '(left right up down)))

(define (consume-control-keys! held keys)
  (for ([key (in-list keys)] #:when (hash-has-key? held key))
    (hash-set! held key 'consumed)))

(define (shield-key-down? held key) (eq? (hash-ref held key #f) 'held))
