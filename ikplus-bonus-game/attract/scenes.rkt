#lang racket/base

;;; Attract / Scenes
;; Adapters that service title, computer fight and high-score attract scenes.

(require "session.rkt" "../title/model.rkt" "../fight/session.rkt" "../fight/state.rkt"
         "../fight/random.rkt" "../highscore/session.rkt")

(provide attract-title-step! make-attract-fight attract-fight-step!
         capture-attract-score make-attract-browser attract-browser-step!)

(struct attract-score (generation presentation))
;; generation : exact-nonnegative-integer?
;;   Attract-session generation captured with the fight presentation, used to reject a stale
;;   score-screen handoff.
;; presentation : fight-state?
;;   Independent fight-state copy used to present Top 50 after the demo.

; attract-title-step! : any/c any/c -> any/c
;   Advances the title once and requests a demo fight only if the title finishes in the current
;   generation.
(define (attract-title-step! attract title)
  (define generation (attract-session-generation attract))
  (title-step! title)
  (and (title-finished? title) (attract-complete! attract generation 'title-complete)))

; make-attract-fight : any/c any/c any/c boolean? -> any/c
;   Creates an all-computer fight using the attract seed and original rules, without a restart sound.
(define (make-attract-fight attract bank speed sounds?)
  (make-fight-session bank #:humans '(0 0 0) #:rules 'retail
                      #:speed speed #:seed (attract-session-seed attract)
                      #:effects? sounds? #:restart-effect? #f))

; attract-fight-step! : any/c any/c [#:scenery-step! any/c] [#:trace any/c] -> (values any/c any/c)
;   Services the computer fight with neutral human inputs, returning its sound intent and any
;   transition to score browsing.
(define (attract-fight-step! attract fight #:scenery-step! [scenery-step! void] #:trace [trace #f])
  (define generation (attract-session-generation attract))
  (define step (fight-service-step! fight '#(15 15 15) #:scenery-step! scenery-step! #:trace trace))
  (values (fight-step-intent step)
          (and (fight-demo-finished? (fight-step-scene-request step))
               (attract-complete! attract generation 'demo-complete))))

; capture-attract-score : any/c any/c -> attract-score?
;   Copies the finished fight presentation and tags it with the current attract generation.
(define (capture-attract-score attract fight)
  (attract-score (attract-session-generation attract) (copy-fight-presentation fight)))

; make-attract-browser : any/c any/c any/c -> any/c
;   Creates a Top 50 browser only when the captured handoff still belongs to the current scores phase.
(define (make-attract-browser attract handoff table)
  (and (attract-current? attract 'scores (attract-score-generation handoff))
       (make-highscore-browser table (attract-score-presentation handoff))))

; attract-browser-step! : any/c any/c any/c [#:scenery-step! any/c] -> any/c
;   Advances automatic score browsing and, on completion, carries its final random state into the next
;   title cycle.
(define (attract-browser-step! attract scores direction #:scenery-step! [scenery-step! void])
  (define generation (attract-session-generation attract))
  (and (eq? (highscore-step! scores #x0f #:scroll direction
                             #:scenery-step! scenery-step!) 'title)
       (attract-complete! attract generation 'scores-complete
                          #:next-seed (random-state (fight-state-random
                                                     (highscore-session-fight scores))))))
