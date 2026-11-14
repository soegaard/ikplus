#lang racket/base

(provide initial-scene scene-key-action scene-click-action
         press-key! release-key! clear-shield-input! shield-key-down?)

(define (initial-scene skip-title? periscope? ambient-capture? ambient-preview?)
  (if (or skip-title? periscope? ambient-capture? ambient-preview?) 'bonus 'title))

(define (scene-key-action scene key paused?)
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
          [(escape) 'close]
          [(#\n) (and paused? 'step)]
          [else #f])]
       [(bonus)
        (case key
          [(#\space) 'pause]
          [(escape) 'title]
          [(#\n) 'step]
          [(#\s) 'next-spawn]
          [(#\t) 'trails]
          [(#\o) 'outline]
          [(#\b) 'scenery]
          [(#\c) 'collisions]
          [(#\h) 'fighter-hit]
          [(#\d) 'deflect]
          [(#\0 #\1 #\2 #\3) 'select]
          [else #f])])]))

(define (scene-click-action scene) (if (eq? scene 'title) 'play 'inspect))

(define (press-key! held key)
  (cond [(hash-ref held key #f) #f]
        [else (hash-set! held key 'held) #t]))

(define (release-key! held key) (hash-remove! held key))

(define (clear-shield-input! held)
  ;; Ignore repeat events from directions down at a scene change until release.
  (for ([key (in-list '(left right up down))] #:when (hash-has-key? held key))
    (hash-set! held key 'consumed)))

(define (shield-key-down? held key) (eq? (hash-ref held key #f) 'held))
