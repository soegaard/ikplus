#lang racket/base

;;; Attract Mode / Native Interruption and Lifetime Checks

;; Exercises the actual desktop idle loop with synthetic key events, a fake controller driver and
;; controllable score-store replies. Windows use isolated temporary score/trace files and bounded
;; eventspace waits.
;;
;; Scenarios cover controller takeover into multiplayer, keyboard joining, paused-demo interruption
;; and fresh Fire near browser expiry. Delayed table loads must not install a browser after takeover
;; or close; disconnect/focus changes must not freeze passive browsing. Missing dependencies suspend
;; automatic looping until an explicit retry.
;;
;; Run this module directly in the native test group; ordinary raco test opens no window. Helpers
;; freeze and manually step scenes where needed, then close each window and remove its temporary
;; files.

(module+ main
  (require racket/async-channel racket/class racket/file racket/gui/base racket/list
           rackunit rackunit/text-ui
           (submod "../../main.rkt" test-support)
           "../session.rkt" "../../highscore/store.rkt"
           "../../input/controller.rkt" "../../input/profiles.rkt" "../../input/tests/fixtures.rkt")

  ; press : (is-a?/c canvas%) (or/c char? symbol?) -> void?
  ;   Activates the test window and delivers a synthetic key-down event to its canvas.
  (define (press canvas key)
    (send (send canvas get-top-level-window) on-activate #t)
    (send canvas on-char (new key-event% [key-code key])))

  ; release : (is-a?/c canvas%) (or/c char? symbol?) -> void?
  ;   Delivers a synthetic release event for the specified key.
  (define (release canvas key)
    (define event (new key-event% [key-code 'release]))
    (send event set-key-release-code key)
    (send canvas on-char event))

  ; tap : (is-a?/c canvas%) (or/c char? symbol?) -> void?
  ;   Sends one key-down and key-up pair through the canvas event handler.
  (define (tap canvas key)
    (press canvas key)
    (release canvas key))

  ; in-scene? : (is-a?/c frame%) regexp? -> boolean?
  ;   Matches the window title against a scene-identifying regular expression.
  (define (in-scene? window text)
    (regexp-match? text (send window get-label)))

  ; await : (-> any/c) string? [real?] -> void?
  ;   Yields to GUI events until a predicate succeeds or the deadline fails the test.
  (define (await predicate message [seconds 5])
    (define deadline (+ (current-inexact-monotonic-milliseconds) (* seconds 1000)))
    (let loop ()
      (unless (predicate)
        (when (>= (current-inexact-monotonic-milliseconds) deadline) (fail-check message))
        (sleep/yield 0.02)
        (loop))))

  ; step-through : (is-a?/c frame%) (is-a?/c canvas%) regexp? exact-nonnegative-integer? -> void?
  ;   Sends bounded manual-step key taps and verifies the expected scene appears.
  (define (step-through window canvas scene limit)
    (for ([_ (in-range limit)] #:break (in-scene? window scene)) (tap canvas #\n))
    (check-true (in-scene? window scene) (format "Expected ~a" scene)))

  ; freezes : (hash/c (is-a?/c frame%) (->* (boolean?) (#:reason symbol?) void?))
  ;   Associates live test windows with their explicit full-freeze controls.
  (define freezes (make-weak-hasheq))

  ; freeze-window! : (is-a?/c frame%) -> void?
  ;   Freezes a native test window independently of the animated P-key pause.
  (define (freeze-window! window)
    ((hash-ref freezes window) #t))

  ; with-window : (-> (is-a?/c frame%) (is-a?/c canvas%) (-> (listof attract-event?)) path? path?
  ;     any/c) [#:demo? boolean?] [#:players (integer-in 1 3)] [#:controller (or/c #f (-> #:mode (or/c
  ;     'auto 'off) #:guid (or/c #f string?) #:mappings (or/c #f path-string?) #:all? boolean?
  ;     controller?))] [#:store (-> path-string? (vectorof score-row?) (-> highscore-update? any/c)
  ;     async-channel?)] [#:damaged-scores? boolean?] -> any/c
  ;   Runs a test with an isolated score file, trace and configurable controller/store hooks, then
  ;   closes the window and removes its files.
  (define (with-window run #:demo? [demo? #t] #:players [players 1]
            #:controller [open-pad #f] #:store [open-store start-highscore-store]
            #:damaged-scores? [damaged-scores? #f])
    (define folder (make-temporary-file "ikplus-attract-window-~a" 'directory))
    (define path (build-path folder "scores.json"))
    (define trace (build-path folder "gui.csv"))
    (define events '())
    (define window #f)
    (define freeze #f)
    (dynamic-wind
     void
     (lambda ()
       (when damaged-scores? (display-to-file "interrupted{save" path))
       (set! window (launch 'raster 'auto trace
                            #:test-controls (lambda (control) (set! freeze control))
                            #:demo? demo? #:sound? #f #:players players #:high-scores-file path
                            #:controller (if (or open-pad (> players 1)) 'auto 'off)
                            #:open-controller (or open-pad open-controller)
                            #:start-score-store open-store
                            #:on-attract-event (lambda (event) (set! events (cons event events)))))
       (hash-set! freezes window freeze)
       (sleep/yield 0.08)
       (send window on-activate #t)
       (run window (car (send window get-children)) (lambda () (reverse events)) path trace))
     (lambda ()
       (when (and window (send window is-shown?))
         (send window on-close)
         (await (lambda () (not (send window is-shown?))) "Game did not close"))
       (delete-directory/files folder))))

  (struct pad-rig (device buttons last-sample [before-poll #:auto])
    #:mutable #:auto-value void)
  ;; device : (or/c #f controller-device?)
  ;;   Simulated connected controller descriptor, or #f to represent unplugging it.
  ;; buttons : exact-nonnegative-integer?
  ;;   Button mask returned by the fake driver's next sample.
  ;; last-sample : (or/c #f (cons/c exact-integer? exact-nonnegative-integer?))
  ;;   Last observed device ID and button mask; #f before the driver is polled.
  ;; before-poll : procedure?
  ;;   Callback invoked before each fake device poll, allowing tests to inject timed connection
  ;;   changes.

  ; opener : pad-rig? -> (-> #:mode (or/c 'auto 'off) #:guid (or/c #f string?) #:mappings (or/c #f
  ;     path-string?) #:all? boolean? controller?)
  ;   Builds a controller-opening procedure backed by the mutable fake device and button state.
  (define (opener rig)
    (lambda (#:mode mode #:guid guid #:mappings mappings #:all? all?)
      (open-controller
       #:mode mode #:guid guid #:mappings mappings #:all? all?
       #:driver
       (lambda (_)
         (controller-driver
          (controller-runtime "test" "NES30 fixture" #f #t 0)
          (lambda () ((pad-rig-before-poll rig)))
          (lambda () (if (pad-rig-device rig) (list (pad-rig-device rig)) '()))
          (lambda (device _) (controller-device-id device))
          (lambda (id) (and (pad-rig-device rig) (= id (controller-device-id
                                                        (pad-rig-device rig)))))
          (lambda (id)
            (define state (pad-rig-buttons rig))
            (set-pad-rig-last-sample! rig (cons id state))
            (values state (pad-mask 'up 'down 'left 'right 'south 'east 'start 'back)))
          (lambda (_) #f) void void)))))

  ; set-pad! : pad-rig? exact-nonnegative-integer? -> void?
  ;   Changes the fake button mask and waits until the game has sampled that exact device and mask.
  (define (set-pad! rig mask)
    (set-pad-rig-last-sample! rig #f)
    (set-pad-rig-buttons! rig mask)
    (await (lambda ()
             (equal? (pad-rig-last-sample rig) (cons (controller-device-id (pad-rig-device
                                                                            rig)) mask)))
           "Controller was not sampled"))

  ; start-event : (-> (listof attract-event?)) -> (or/c #f attract-event?)
  ;   Finds the first attract-start observation in the collected chronological event list.
  (define (start-event events)
    (findf (lambda (event) (eq? (attract-event-kind event) 'attract-start)) (events)))

  ; delay-store-load : async-channel? -> (-> path-string? (vectorof score-row?) (-> highscore-update?
  ;     any/c) async-channel?)
  ;   Wraps the score store so normal replies are queued as callbacks while shutdown replies pass
  ;   through immediately.
  (define (delay-store-load pending)
    (lambda (path defaults report)
      (start-highscore-store path defaults
                             (lambda (update)
                               (if (highscore-update-closing? update)
                                   (report update)
                                   (async-channel-put pending (lambda () (report update))))))))

  ; checks : rackunit-test-suite?
  ;   Checks native idle-loop interruption, multiplayer joining, asynchronous score loading and
  ;   recovery after missing assets.
  (define checks
    (test-suite
      "IK+ idle loop window"
      (test-case "The pad starts multiplayer from the demo and the keyboard joins red"
        (define rig (pad-rig nes30 0 #f))
        (with-window
            #:players 2 #:controller (opener rig)
          (lambda (window canvas events _path trace)
            (check-true (in-scene? window #rx"Amiga Demo"))
            ;; This case tests assignments. Control activation during the poll
            ;; so host window-manager timing cannot swallow the synthetic edge.
            (set-pad-rig-before-poll! rig (lambda () (send window on-activate #t)))
            (set-pad! rig 0)
            (set-pad! rig pad-start)
            (await (lambda () (in-scene? window #rx"Amiga Title"))
                   "Pad did not enter title")
            (check-equal? (attract-event-detail (start-event events)) 1)
            (freeze-window! window)
            ;; More than one full title behind the assignment screen.
            (for ([_ (in-range 3000)]) (tap canvas #\n))
            (check-true (in-scene? window #rx"Amiga Title"))
            (tap canvas #\space)
            (sleep/yield 0.08)
            (check-true (in-scene? window #rx"Amiga Title"))
            (set-pad! rig 0)
            (set-pad! rig pad-start)
            (check-true (in-scene? window #rx"Amiga Fight"))
            (set-pad! rig 0)
            (tap canvas #\r)
            (press canvas 'left)
            (set-pad! rig (pad-mask 'right 'south))
            (sleep/yield 0.1)
            (release canvas 'left)
            (tap canvas #\l)
            (check-regexp-match #rx"#[(]1 keyboard #f[)]" (file->string trace))
            (tap canvas 'escape)
            (check-eq? (attract-event-phase (last (events))) 'title))))
      (test-case "Enter interrupts a paused demo and a restart returns to the title"
        (with-window
            (lambda (window canvas events _path trace)
              (freeze-window! window)
              (tap canvas #\r)
              (check-true (in-scene? window #rx"Amiga Title"))
              (check-eq? (attract-event-kind (last (events))) 'attract-restart)
              (await (lambda () (file-exists? trace))
                     "R did not save its five-second recording" 8)
              (freeze-window! window)
              (step-through window canvas #rx"Amiga Demo" 3000)
              (tap canvas #\return)
              (check-true (in-scene? window #rx"Amiga Fight"))
              (check-equal? (attract-event-detail (start-event events)) 'keyboard))))
      (test-case "Starting from the loading browser invalidates its pending presentation"
        (define pending (make-async-channel))
        (with-window
            #:store (delay-store-load pending)
          (lambda (window canvas events _path _trace)
            (freeze-window! window)
            (step-through window canvas #rx"Amiga Top 50" 2200)
            (check-false (attract-event-tick (last (events)))) ; still loading
            (tap canvas #\return)
            (check-true (in-scene? window #rx"Amiga Fight"))
            (define release-load (sync/timeout 3 pending))
            (check-pred procedure? release-load)
            (release-load)
            (sleep/yield 0.1)
            (check-true (in-scene? window #rx"Amiga Fight"))
            (tap canvas 'escape)
            (tap canvas #\h)
            (check-true (in-scene? window #rx"Amiga Top 50"))
            (tap canvas #\return)
            (check-true (in-scene? window #rx"Amiga Title")))))
      (test-case "A fresh Fire press can take over just before the automatic browser expires"
        (define rig (pad-rig nes30 0 #f))
        (with-window
            #:controller (opener rig)
          (lambda (window canvas events _path _trace)
            (freeze-window! window)
            (step-through window canvas #rx"Amiga Top 50" 2200)
            (for ([_ (in-range 1270)]) (tap canvas #\n))
            (check-true (in-scene? window #rx"Amiga Top 50"))
            (send window on-activate #f)
            (set-pad! rig pad-south)
            (send window on-activate #t)
            (set-pad! rig (pad-mask 'south 'east))
            (check-true (in-scene? window #rx"Amiga Top 50"))
            (set-pad! rig 0)
            (set-pad! rig pad-east)
            (check-true (in-scene? window #rx"Amiga Fight"))
            (check-equal? (attract-event-detail (start-event events)) 1))))
      (test-case "Closing a pending browser leaves no scene for a late score load"
        (define pending (make-async-channel))
        (with-window
            #:store (delay-store-load pending)
          (lambda (window canvas events path _trace)
            (freeze-window! window)
            (step-through window canvas #rx"Amiga Top 50" 2200)
            (define release-load (sync/timeout 3 pending))
            (check-pred procedure? release-load)
            (send window on-close)
            (await (lambda () (not (send window is-shown?))) "Pending game did not close")
            (release-load)
            (sleep/yield 0.1)
            (check-false (send window is-shown?))
            (check-eq? (attract-event-detail (last (events))) 'close)
            (check-false (file-exists? path)))))
      (test-case "The browser keeps running after disconnect and focus loss"
        (define rig (pad-rig nes30 0 #f))
        (with-window
            #:controller (opener rig) #:damaged-scores? #t
          (lambda (window canvas events path _trace)
            (freeze-window! window)
            (step-through window canvas #rx"Amiga Top 50" 2200)
            (check-equal? (attract-event-tick (last (events))) 0)
            (for ([_ (in-range 1260)]) (tap canvas #\n))
            (tap canvas #\p)
            (set-pad-rig-device! rig #f)
            (send canvas on-focus #f)
            (send window on-activate #f)
            (await (lambda () (in-scene? window #rx"Amiga Title"))
                   "Background browse did not time out")
            (check-equal? (attract-event-cycles (last (events))) 1)
            (check-equal? (file->string path) "interrupted{save"))))
      (test-case "A missing dependency suspends the loop until an explicit retry"
        (define attempts 0)
        (define (store path defaults report)
          (set! attempts (add1 attempts))
          (if (= attempts 1) (error 'score-fixture "unavailable")
              (start-highscore-store path defaults report)))
        (with-window
            #:demo? #f #:store store
          (lambda (window canvas events _path _trace)
            (freeze-window! window)
            (for ([_ (in-range 3000)]) (tap canvas #\n))
            (check-equal? attempts 1)
            (check-true (in-scene? window #rx"Amiga Title"))
            (tap canvas #\r)
            (check-equal? attempts 2)
            (freeze-window! window)
            (step-through window canvas #rx"Amiga Demo" 3000))))))

  ; done : semaphore?
  ;   Semaphore posted when the GUI-eventspace test run finishes.
  (define done (make-semaphore))

  ; failures : (or/c #f exact-nonnegative-integer?)
  ;   Result of the GUI test-suite run, or #f before the queued callback completes.
  (define failures #f)
  (queue-callback
   (lambda ()
     (dynamic-wind void (lambda () (set! failures (run-tests checks)))
                   (lambda () (semaphore-post done))))
   #f)
  (yield (semaphore-peek-evt done))
  (exit (if (equal? failures 0) 0 1)))
