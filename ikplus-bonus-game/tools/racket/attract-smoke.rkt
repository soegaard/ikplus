#lang racket/base

;;; Tools / Racket / Idle Demo Smoke Test

;; Exercises the complete title, computer-fight and Top 50 idle loop without human input. The default
;; command runs the scene models headlessly; --native raster or --native metal opens a bounded game
;; window to check the same transitions through the application.
;;
;; The replay uses real title, fight, score-browser and scenery state, with a supplied fight seed and
;; speed. It records attract-event values containing scene, phase, generation, cycle, tick and seed.
;; Optional presentation reads are interleaved with services to check that observing a frame does not
;; advance the models. A service limit catches a loop that never returns to the title.
;;
;; The exported replay-idle-loop returns the ordered event list and can report each event to an
;; observer. The command-line entry point prints transitions and accepts --cycles to bound the run.
;; Native runs create an isolated saved-score fixture, verify scene order and ensure the demo leaves
;; that file unchanged.

(require racket/async-channel racket/class racket/cmdline racket/file racket/list
         racket/runtime-path
         "../../attract/session.rkt" "../../attract/scenes.rkt" "../../title/bank.rkt"
         "../../title/model.rkt"
         "../../fight/bank.rkt" "../../fight/session.rkt" "../../fight/state.rkt"
         "../../highscore/bank.rkt" "../../highscore/session.rkt"
         "../../highscore/store.rkt" "../../highscore/table.rkt"
         "../../scenery/session.rkt" "../../scenery/ambient.rkt" "../../scenery/background.rkt"
         "../../scenery/water.rkt" "../../scenery/foam.rkt")

(provide replay-idle-loop)

; game : path?
;   Game entry module whose test-support launcher opens an isolated native smoke-test window.
(define-runtime-path game "../../main.rkt")

; replay-idle-loop : exact-positive-integer? [#:seed (integer-in 0 #xffffffff)] [#:speed (integer-in 0
;     4)] [#:sound? boolean?] [#:observe (-> attract-event? any/c)] [#:sample-frames? boolean?] ->
;     (listof attract-event?)
;   Runs deterministic title/demo/Top-50 cycles headlessly, returning transition events and optionally
;   sampling presentation reads.
(define (replay-idle-loop cycles #:seed [seed #x1988] #:speed [speed 2] #:sound? [sound? #f]
                          #:observe [observe void] #:sample-frames? [sample-frames? #f])
  (define title (make-title-state (load-title-bank)))
  (define bank (load-fight-bank))
  (define table (make-default-highscore-table (load-highscore-bank)))
  (define attract (make-attract-session seed))
  (define scenery (make-scenery-world (make-background-world) (make-ambient-world)))
  (define water (make-water-world))
  (define foam (make-foam-world))
  (define (step-scenery! context) (scenery-service! scenery context water foam))
  (define fight #f)
  (define scores #f)
  (define image (and sample-frames? (make-bytes (* 320 200 4))))
  (define events '())
  (define (record! kind scene tick [detail #f])
    (define event (attract-event kind (attract-session-phase attract)
                                 (attract-session-generation attract)
                                 (attract-session-cycles attract)
                                 scene tick (attract-session-seed attract) detail))
    (set! events (cons event events))
    (observe event))
  (attract-activate! attract)
  (record! 'attract-scene 'title 0)
  (for ([service (in-range (* cycles 8000))]
        #:break (= cycles (attract-session-cycles attract)))
    (define sample? (and image (zero? (modulo service 31))))
    (case (attract-session-phase attract)
      [(title)
       (when sample? (title-write-rgba! title image))
       (when (eq? (attract-title-step! attract title) 'begin-demo)
         (record! 'attract-complete 'title (title-state-service-count title) 'title)
         (set! fight (make-attract-fight attract bank speed sound?))
         (set-fight-state-master! fight (title-state-master title))
         (record! 'attract-scene 'fight 0))]
      [(demo)
       (when sample? (fight-presented-frame fight))
       (define-values (_ transition)
         (attract-fight-step! attract fight #:scenery-step! step-scenery!))
       (when (eq? transition 'begin-score-browser)
         (record! 'attract-complete 'fight (fight-state-tick fight) 'demo)
         (set! scores (make-attract-browser attract (capture-attract-score attract fight) table))
         (set! fight #f)
         (record! 'attract-scene 'highscores 0))]
      [(scores)
       (when sample? (highscore-presented-view scores))
       (when (eq? (attract-browser-step! attract scores #f
                                         #:scenery-step! step-scenery!) 'begin-title)
         (define master (highscore-session-master scores))
         (record! 'attract-complete 'highscores (highscore-session-tick scores) 'scores)
         (set! scores #f)
         (scenery-cancel-event! scenery)
         (title-reset! title #:master master)
         (record! 'attract-scene 'title 0))]))
  (unless (= cycles (attract-session-cycles attract))
    (error 'attract-smoke "service limit reached in ~a" (attract-session-phase attract)))
  (reverse events))

; print-event : attract-event? -> void?
;   Prints one attract-loop transition with its generation, cycle, clock and seed, then flushes the
;   output.
(define (print-event event)
  (printf "~a ~a / ~a  generation ~a  cycle ~a  tick ~a  seed $~x  ~a\n"
          (attract-event-kind event) (attract-event-scene event) (attract-event-phase event)
          (attract-event-generation event) (attract-event-cycles event)
          (attract-event-tick event) (attract-event-seed event) (or (attract-event-detail
                                                                     event) ""))
  (flush-output))

; seed-score-file! : path-string? -> void?
;   Creates a saved high-score fixture and waits for its asynchronous store to finish writing and
;   close.
(define (seed-score-file! path)
  (define updates (make-async-channel))
  (define store (start-highscore-store path (make-default-highscore-table (load-highscore-bank))
                                       (lambda (update) (async-channel-put updates update))))
  (highscore-store-submit! store 1 (score-attempt "smoke-score" #x123 #"\21\22\23"))
  (highscore-store-close! store 1)
  (let loop ()
    (define update (sync/timeout 5 updates))
    (unless update (error 'attract-smoke "the score fixture did not close"))
    (when (highscore-update-error update) (error 'attract-smoke "~a"
                                                 (highscore-update-error update)))
    (unless (highscore-update-closing? update) (loop))))

; run-native! : (or/c 'raster 'metal) exact-positive-integer? boolean? (integer-in 0 #xffffffff)
;     (integer-in 0 4) boolean? -> void?
;   Launches the requested native renderer, verifies idle-scene order over complete cycles and checks
;   that saved scores remain unchanged.
(define (run-native! kind cycles fullscreen? seed speed sound?)
  (define sleep/yield (dynamic-require 'racket/gui/base 'sleep/yield))
  (define queue (dynamic-require 'racket/gui/base 'queue-callback))
  (define yield (dynamic-require 'racket/gui/base 'yield))
  (define launch (dynamic-require `(submod ,game test-support) 'launch))
  (define directory (make-temporary-file "ikplus-attract-smoke-~a" 'directory))
  (define path (build-path directory "scores.json"))
  (define done (make-semaphore))
  (define failure #f)
  (define (wait-until predicate seconds message)
    (define deadline (+ (current-inexact-monotonic-milliseconds) (* seconds 1000)))
    (let loop ()
      (unless (predicate)
        (when (>= (current-inexact-monotonic-milliseconds) deadline) (error 'attract-smoke
                                                                            "~a" message))
        (sleep/yield 0.05)
        (loop))))
  (dynamic-wind
   void
   (lambda ()
     (seed-score-file! path)
     (define before (file->bytes path))
     (queue
      (lambda ()
        (define window #f)
        (define entered '())
        (define completed 0)
        (with-handlers ([exn:fail? (lambda (e) (set! failure e))])
          (dynamic-wind
           void
           (lambda ()
             (set! window
                   (launch (if (eq? kind 'metal) 'gpu 'raster) (if (eq? kind 'metal) 'metal 'auto)
                           #f fullscreen?
                           #:controller 'off #:high-scores-file path
                           #:fight-seed seed #:fight-speed speed #:sound? sound?
                           #:on-attract-event
                           (lambda (event)
                             (print-event event)
                             (when (eq? (attract-event-kind event) 'attract-scene)
                               (set! entered (cons (attract-event-scene event) entered))
                               (set! completed (attract-event-cycles event))))))
             (wait-until (lambda () (= completed cycles)) (+ 15 (* cycles 150))
                         "native idle loop timed out")
             (define expected (cons 'title (append* (make-list cycles '(fight highscores title)))))
             (unless (equal? (reverse entered) expected)
               (error 'attract-smoke "unexpected native scene order ~a" (reverse entered)))
             (sleep/yield 0.2))
           (lambda ()
             (when window
               (send window on-close)
               (wait-until (lambda () (not (send window is-shown?))) 8
                           "native game did not close")))))
        (semaphore-post done))
      #f)
     (yield (semaphore-peek-evt done))
     (when failure (raise failure))
     (unless (bytes=? before (file->bytes path)) (error 'attract-smoke
                                                        "native replay changed saved scores"))
     (printf "~a native idle loop passed (~a cycles, saved scores unchanged)\n" kind cycles))
   (lambda () (delete-directory/files directory))))

(module+ main

  ; cycles : exact-positive-integer?
  ;   Requested number of complete title-to-demo-to-scores idle cycles.
  (define cycles 1)

  ; native : (or/c #f 'raster 'metal)
  ;   Optional native renderer selection; #f chooses the headless replay.
  (define native #f)

  ; fullscreen? : boolean?
  ;   Whether a native smoke-test window should start in fullscreen.
  (define fullscreen? #f)

  ; sound? : boolean?
  ;   Whether the idle-loop smoke test enables sound effects.
  (define sound? #f)

  ; seed : (integer-in 0 #xffffffff)
  ;   Initial random seed for deterministic demo-fight selection.
  (define seed #x1988)

  ; speed : (integer-in 0 4)
  ;   Fight speed-table index used during the demo portion of the test.
  (define speed 2)
  (command-line
   #:once-each
   [("--cycles") n "Number of complete loops"
                 (set! cycles (string->number n))
                 (unless (exact-positive-integer? cycles) (raise-user-error 'attract-smoke
                                                                            "--cycles requ\
ires a positive integer"))]
   [("--native") kind "Present a real game window with raster or metal"
                 (set! native (string->symbol kind))
                 (unless (memq native '(raster metal)) (raise-user-error 'attract-smoke
                                                                         "--native require\
s raster or metal"))]
   [("--fullscreen") "Show the native test window in fullscreen" (set! fullscreen? #t)]
   [("--sound") "Enable sound during replay" (set! sound? #t)]
   [("--fight-seed") n "Unsigned 32-bit fight seed"
                     (set! seed (string->number n))
                     (unless (and (exact-nonnegative-integer? seed) (<= seed #xffffffff))
                       (raise-user-error 'attract-smoke
                                         "--fight-seed requires an unsigned 32-bit number"))]
   [("--fight-speed") n "Fight speed from 0 to 4"
                      (set! speed (string->number n))
                      (unless (memv speed '(0 1 2 3 4)) (raise-user-error 'attract-smoke
                                                                          "--fight-speed r\
equires 0..4"))]
   #:args () (void))
  (if native
      (run-native! native cycles fullscreen? seed speed sound?)
      (void (replay-idle-loop cycles #:seed seed #:speed speed #:sound? sound? #:observe
                              print-event))))
