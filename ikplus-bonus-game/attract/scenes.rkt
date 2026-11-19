#lang racket/base

;;; Attract Mode / Scene Model Adapters

;; Connects the idle-loop state machine to the existing title, fight and high-score models. The
;; adapters service those models rather than maintaining a separate demonstration implementation, so
;; ordinary animation and result timing also apply during idle playback.
;;
;; The demo is an all-computer fight with neutral human input and no human restart sound. Its
;; finished presentation is copied into an attract-score handoff tagged with the current generation.
;; Score browsing uses that isolated copy and never creates a qualifying score entry. Final browser
;; random state seeds the next loop.
;;
;; attract-title-step!, attract-fight-step! and attract-browser-step! advance each phase and validate
;; completion. make-attract-fight creates the demo; capture-attract-score and make-attract-browser
;; transfer presentation only while the matching scores phase is still current.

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

; attract-title-step! : attract-session? title-state? -> (or/c #f 'begin-demo)
;   Advances the title once and requests a demo fight only if the title finishes in the current
;   generation.
(define (attract-title-step! attract title)
  (define generation (attract-session-generation attract))
  (title-step! title)
  (and (title-finished? title) (attract-complete! attract generation 'title-complete)))

; make-attract-fight : attract-session? fight-bank? (integer-in 0 4) boolean? -> fight-state?
;   Creates an all-computer fight using the attract seed and original rules, without a restart sound.
(define (make-attract-fight attract bank speed sounds?)
  (make-fight-session bank #:humans '(0 0 0) #:rules 'retail
                      #:speed speed #:seed (attract-session-seed attract)
                      #:effects? sounds? #:restart-effect? #f))

; attract-fight-step! : attract-session? fight-state? [#:scenery-step! (or/c (-> any/c) (->
;     service-context? any/c))] [#:trace (or/c #f (-> symbol? any/c void?))] -> (values (or/c #f
;     effect-intent?) (or/c #f 'begin-score-browser))
;   Services the computer fight with neutral human inputs, returning its sound intent and any
;   transition to score browsing.
(define (attract-fight-step! attract fight #:scenery-step! [scenery-step! void] #:trace [trace #f])
  (define generation (attract-session-generation attract))
  (define step (fight-service-step! fight '#(15 15 15) #:scenery-step! scenery-step! #:trace trace))
  (values (fight-step-intent step)
          (and (fight-demo-finished? (fight-step-scene-request step))
               (attract-complete! attract generation 'demo-complete))))

; capture-attract-score : attract-session? fight-state? -> attract-score?
;   Copies the finished fight presentation and tags it with the current attract generation.
(define (capture-attract-score attract fight)
  (attract-score (attract-session-generation attract) (copy-fight-presentation fight)))

; make-attract-browser : attract-session? attract-score? (vectorof score-row?) -> (or/c #f
;     highscore-session?)
;   Creates a Top 50 browser only when the captured handoff still belongs to the current scores phase.
(define (make-attract-browser attract handoff table)
  (and (attract-current? attract 'scores (attract-score-generation handoff))
       (make-highscore-browser table (attract-score-presentation handoff))))

; attract-browser-step! : attract-session? highscore-session? (or/c 'up 'down #f) [#:scenery-step!
;     (or/c (-> any/c) (-> service-context? any/c))] -> (or/c #f 'begin-title)
;   Advances automatic score browsing and, on completion, carries its final random state into the next
;   title cycle.
(define (attract-browser-step! attract scores direction #:scenery-step! [scenery-step! void])
  (define generation (attract-session-generation attract))
  (and (eq? (highscore-step! scores #x0f #:scroll direction
                             #:scenery-step! scenery-step!) 'title)
       (attract-complete! attract generation 'scores-complete
                          #:next-seed (random-state (fight-state-random
                                                     (highscore-session-fight scores))))))
