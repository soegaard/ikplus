#lang racket/base

(require "session.rkt" "../title/model.rkt" "../fight/session.rkt" "../fight/state.rkt"
         "../fight/random.rkt" "../highscore/session.rkt")

(provide attract-title-step! make-attract-fight attract-fight-step!
         capture-attract-score make-attract-browser attract-browser-step!)

(struct attract-score (generation presentation))

(define (attract-title-step! attract title)
  (define generation (attract-session-generation attract))
  (title-step! title)
  (and (title-finished? title) (attract-complete! attract generation 'title-complete)))

(define (make-attract-fight attract bank speed sounds?)
  (make-fight-session bank #:humans '(0 0 0) #:rules 'retail
                      #:speed speed #:seed (attract-session-seed attract)
                      #:effects? sounds? #:restart-effect? #f))

(define (attract-fight-step! attract fight #:scenery-step! [scenery-step! void] #:trace [trace #f])
  (define generation (attract-session-generation attract))
  (define step (fight-service-step! fight '#(15 15 15) #:scenery-step! scenery-step! #:trace trace))
  (values (fight-step-intent step)
          (and (fight-demo-finished? (fight-step-scene-request step))
               (attract-complete! attract generation 'demo-complete))))

(define (capture-attract-score attract fight)
  (attract-score (attract-session-generation attract) (copy-fight-presentation fight)))

(define (make-attract-browser attract handoff table)
  (and (attract-current? attract 'scores (attract-score-generation handoff))
       (make-highscore-browser table (attract-score-presentation handoff))))

(define (attract-browser-step! attract scores direction #:scenery-step! [scenery-step! void])
  (define generation (attract-session-generation attract))
  (and (eq? (highscore-step! scores #x0f #:scroll direction
                             #:scenery-step! scenery-step!) 'title)
       (attract-complete! attract generation 'scores-complete
                          #:next-seed (random-state (fight-state-random (highscore-session-fight scores))))))
