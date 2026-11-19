#lang racket/base

;;; Tools / Racket / Pause and Scenery Smoke Test

;; Exercises animated pause and scenery scheduling across model services and, optionally, a real game
;; window. The default run replays both pause clock branches headlessly. Sparse presentation reads
;; are included so that observation cannot silently become a second source of model advancement.
;;
;; The replay uses actual fight, pause and scenery state, then supplies service contexts for ball
;; bonus and Top 50 modes. Assertions cover paused service ordering, actor placement and the
;; admission of queued scenery events, including suppression while the initials border is active.
;; These checks distinguish the master 50 Hz service clock from fight movement and presentation
;; counters rather than treating every displayed frame as a simulation tick.
;;
;; The command-line entry point always performs the model replays. --native raster or --native metal
;; additionally opens the application through its test-support launcher, exercises pause and resume,
;; and checks responsiveness. It prints success only after the requested checks finish and exports no
;; game runtime API.

(require racket/class racket/cmdline racket/file racket/runtime-path
         "../../fight/bank.rkt" "../../fight/session.rkt" "../../fight/state.rkt"
         "../../scenery/session.rkt" "../../game/service-context.rkt"
         "../../scenery/ambient.rkt" "../../scenery/background.rkt"
         "../../scenery/water.rkt" "../../scenery/foam.rkt")

; game : path?
;   Game entry module whose test-support launcher opens an isolated native smoke-test window.
(define-runtime-path game "../../main.rkt")

; ensure : any/c string? -> void?
;   Raises a named smoke-test error when a pause or scenery invariant fails.
(define (ensure condition message)
  (unless condition (error 'pause-scenery-smoke "~a" message)))

; replay : (integer-in 0 #xffff) -> void?
;   Checks each pause-stagger branch, clock/placement preservation and scenery admission across pause,
;   bonus and Top-50 modes.
(define (replay branch)
  (define fight
    (make-fight-session (load-fight-bank) #:humans '(1 1 1) #:rules 'local
                        #:random-source (lambda () branch)
                        #:effects? #f #:restart-effect? #f))
  (define scenery (make-scenery-world (make-background-world) (make-ambient-world)
                                      #:random-source (lambda () #x31)))
  (define water (make-water-world))
  (define foam (make-foam-world))
  (define services 0)
  (define pause-mode-services 0)
  (define (scenery-step! context)
    (set! services (add1 services))
    (when (= (service-context-mode context) 6)
      (set! pause-mode-services (add1 pause-mode-services)))
    (scenery-service! scenery context water foam))
  (define (step!)
    (fight-service-step! fight #(#x0f #x0f #x0f) #:scenery-step! scenery-step!))
  (define original-x
    (for/vector ([f (in-vector (fight-state-fighters fight))]) (fighter-x f)))
  (define original-facing
    (for/vector ([f (in-vector (fight-state-fighters fight))]) (fighter-facing f)))
  (scenery-request! scenery 'visitor)
  (ensure (fight-request-pause! fight) "pause entry was rejected")
  (for ([_ (in-range 20)] #:break (fight-pause-active? fight)) (step!))
  (ensure (fight-pause-active? fight) "pause did not enter after publication")
  (ensure (not (fight-pause-effects? fight)) "pose effects were enabled on entry")
  (define held-clock (fight-round-time (fight-state-round fight)))
  (for ([n (in-range 48)])
    (step!)
    (when (zero? (modulo n 13))
      (define before (fight-state-frame-counter fight))
      (fight-presented-frame fight)
      (fight-presented-frame fight)
      (ensure (= before (fight-state-frame-counter fight)) "render read advanced the fight")))
  (ensure (= held-clock (fight-round-time (fight-state-round fight)))
          "fight clock advanced during animation")
  (ensure (positive? pause-mode-services) "scenery did not receive mode 6")
  (ensure (= services (scenery-world-tick scenery))
          "scenery was skipped or double-serviced")
  (ensure (= (length (fight-picture-bodies
                      (fight-display-picture (fight-presented-frame fight)))) 6)
          "pause did not publish six bodies")
  (fight-toggle-pause-effects! fight)
  (ensure (fight-pause-effects? fight) "pose effect toggle failed")
  (ensure (fight-request-pause! fight) "pause exit was rejected after cooldown")
  (for ([_ (in-range 20)] #:break (not (fight-pause-active? fight))) (step!))
  (ensure (not (fight-pause-active? fight)) "pause did not leave")
  (ensure (equal? original-x
                  (for/vector ([f (in-vector (fight-state-fighters fight))]) (fighter-x f)))
          "pause did not restore positions")
  (ensure (equal? original-facing
                  (for/vector ([f (in-vector (fight-state-fighters fight))]) (fighter-facing f)))
          "pause did not restore facings")
  (scenery-cancel-event! scenery)
  (scenery-request! scenery 'fish)
  (scenery-service! scenery (service-context 100 5 #f) water foam)
  (ensure (and (zero? (scenery-world-event scenery))
               (vector-ref (scenery-world-requests scenery) 2))
          "ball mode lost a blocked request")
  (scenery-service! scenery (service-context 101 4 #t) water foam)
  (ensure (zero? (scenery-world-event scenery))
          "initials border admitted a new event")
  (scenery-service! scenery (service-context 102 4 #f) water foam)
  (ensure (= (scenery-world-event scenery) 4)
          "ordinary Top 50 did not admit the pending fish")
  (printf "branch ~a: ~a fight services, ~a pause scenery services, ~a draws\n"
          branch services pause-mode-services (scenery-world-draws scenery)))

; run-native : (or/c 'raster 'metal) -> void?
;   Opens a native fight window, sends pause/effect-toggle/resume input and verifies that the window
;   remains responsive.
(define (run-native kind)
  (define sleep/yield (dynamic-require 'racket/gui/base 'sleep/yield))
  (define queue-callback (dynamic-require 'racket/gui/base 'queue-callback))
  (define yield (dynamic-require 'racket/gui/base 'yield))
  (define key-event% (dynamic-require 'racket/gui/base 'key-event%))
  (define launch (dynamic-require `(submod ,game test-support) 'launch))
  (define directory (make-temporary-file "ikplus-pause-scenery-smoke-~a" 'directory))
  (define done (make-semaphore))
  (define failure #f)
  (dynamic-wind
   void
   (lambda ()
     (queue-callback
      (lambda ()
        (define window #f)
        (with-handlers ([exn:fail? (lambda (e) (set! failure e))])
          (dynamic-wind
           void
           (lambda ()
             (define canvas #f)
             (define (tap key)
               (define release (new key-event% [key-code 'release]))
               (send canvas on-char (new key-event% [key-code key]))
               (send release set-key-release-code key)
               (send canvas on-char release))
             (set! window
                   (launch (if (eq? kind 'metal) 'gpu 'raster)
                           (if (eq? kind 'metal) 'metal 'auto) #f #f
                           #:fight? #t #:sound? #f #:controller 'off
                           #:high-scores-file (build-path directory "scores.json")))
             (set! canvas (car (send window get-children)))
             (sleep/yield 0.3)
             (tap #\p)
             (sleep/yield 0.7)
             (tap #\s)
             (sleep/yield 0.2)
             (tap #\p)
             (sleep/yield 0.6)
             (ensure (send window is-shown?) "native window closed unexpectedly"))
           (lambda () (when window (send window on-close)))))
        (semaphore-post done))
      #f)
     (yield (semaphore-peek-evt done))
     (when failure (raise failure))
     (printf "~a native pause window opened, received controls, and closed\n" kind))
   (lambda () (delete-directory/files directory))))

(module+ main

  ; native : (or/c #f 'raster 'metal)
  ;   Optional native renderer selection; #f leaves the test in headless replay mode.
  (define native #f)
  (command-line #:once-each
                [("--headless") "Run model replay" (void)]
                [("--native") kind "Also open a native raster or metal window"
                              (set! native (string->symbol kind))
                              (unless (memq native '(raster metal))
                                (raise-user-error 'pause-scenery-smoke
                                                  "--native requires raster or metal"))]
                #:args () (void))
  (replay 0)
  (replay 1)
  (when native (run-native native))
  (displayln "pause/scenery smoke passed"))
