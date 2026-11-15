#lang racket/base

;; Run directly to exercise the real GUI without opening windows in raco test.
(module+ main
  (require racket/async-channel racket/class racket/file racket/gui/base racket/list
           rackunit rackunit/text-ui
           (submod "../../main.rkt" test-support)
           "../session.rkt" "../../highscore/store.rkt"
           "../../input/controller.rkt" "../../input/profiles.rkt" "../../input/tests/fixtures.rkt")

  (define (press canvas key)
    (send canvas on-char (new key-event% [key-code key])))

  (define (release canvas key)
    (define event (new key-event% [key-code 'release]))
    (send event set-key-release-code key)
    (send canvas on-char event))

  (define (tap canvas key)
    (press canvas key)
    (release canvas key))

  (define (in-scene? window text)
    (regexp-match? text (send window get-label)))

  (define (await predicate message [seconds 5])
    (define deadline (+ (current-inexact-monotonic-milliseconds) (* seconds 1000)))
    (let loop ()
      (unless (predicate)
        (when (>= (current-inexact-monotonic-milliseconds) deadline) (fail-check message))
        (sleep/yield 0.02)
        (loop))))

  (define (step-through window canvas scene limit)
    (for ([_ (in-range limit)] #:break (in-scene? window scene)) (tap canvas #\n))
    (check-true (in-scene? window scene) (format "Expected ~a" scene)))

  (define (with-window run #:demo? [demo? #t] #:players [players 1]
                       #:controller [open-pad #f] #:store [open-store start-highscore-store]
                       #:damaged-scores? [damaged-scores? #f])
    (define folder (make-temporary-file "ikplus-attract-window-~a" 'directory))
    (define path (build-path folder "scores.json"))
    (define trace (build-path folder "gui.csv"))
    (define events '())
    (define window #f)
    (dynamic-wind
      void
      (lambda ()
        (when damaged-scores? (display-to-file "interrupted{save" path))
        (set! window (launch 'raster 'auto trace
                             #:demo? demo? #:sound? #f #:players players #:high-scores-file path
                             #:controller (if (or open-pad (> players 1)) 'auto 'off)
                             #:open-controller (or open-pad open-controller) #:start-score-store open-store
                             #:on-attract-event (lambda (event) (set! events (cons event events)))))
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
          (lambda (id) (and (pad-rig-device rig) (= id (controller-device-id (pad-rig-device rig)))))
          (lambda (id)
            (define state (pad-rig-buttons rig))
            (set-pad-rig-last-sample! rig (cons id state))
            (values state (pad-mask 'up 'down 'left 'right 'south 'east 'start 'back)))
          (lambda (_) #f) void void)))))

  (define (set-pad! rig mask)
    (set-pad-rig-last-sample! rig #f)
    (set-pad-rig-buttons! rig mask)
    (await (lambda ()
             (equal? (pad-rig-last-sample rig) (cons (controller-device-id (pad-rig-device rig)) mask)))
           "Controller was not sampled"))

  (define (start-event events)
    (findf (lambda (event) (eq? (attract-event-kind event) 'attract-start)) (events)))

  (define (delay-store-load pending)
    (lambda (path defaults report)
      (start-highscore-store path defaults
       (lambda (update)
         (if (highscore-update-closing? update)
             (report update)
             (async-channel-put pending (lambda () (report update))))))))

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
          (check-true (in-scene? window #rx"Amiga Title"))
          (check-equal? (attract-event-detail (start-event events)) 1)
          (tap canvas #\p)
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
          (tap canvas #\p)
          (tap canvas #\r)
          (check-true (in-scene? window #rx"Amiga Title"))
          (check-eq? (attract-event-kind (last (events))) 'attract-restart)
          (await (lambda () (file-exists? trace)) "R did not save its five-second recording" 8)
          (tap canvas #\p)
          (step-through window canvas #rx"Amiga Demo" 3000)
          (tap canvas #\return)
          (check-true (in-scene? window #rx"Amiga Fight"))
          (check-equal? (attract-event-detail (start-event events)) 'keyboard))))
     (test-case "Starting from the loading browser invalidates its pending presentation"
       (define pending (make-async-channel))
       (with-window
        #:store (delay-store-load pending)
        (lambda (window canvas events _path _trace)
          (tap canvas #\p)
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
          (tap canvas #\p)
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
          (tap canvas #\p)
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
          (tap canvas #\p)
          (step-through window canvas #rx"Amiga Top 50" 2200)
          (check-equal? (attract-event-tick (last (events))) 0)
          (for ([_ (in-range 1260)]) (tap canvas #\n))
          (tap canvas #\p)
          (set-pad-rig-device! rig #f)
          (send canvas on-focus #f)
          (send window on-activate #f)
          (await (lambda () (in-scene? window #rx"Amiga Title")) "Background browse did not time out")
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
          (tap canvas #\p)
          (for ([_ (in-range 3000)]) (tap canvas #\n))
          (check-equal? attempts 1)
          (check-true (in-scene? window #rx"Amiga Title"))
          (tap canvas #\r)
          (check-equal? attempts 2)
          (tap canvas #\p)
          (step-through window canvas #rx"Amiga Demo" 3000))))))

  (define done (make-semaphore))
  (define failures #f)
  (queue-callback
   (lambda ()
     (dynamic-wind void (lambda () (set! failures (run-tests checks)))
                   (lambda () (semaphore-post done))))
   #f)
  (yield (semaphore-peek-evt done))
  (exit (if (equal? failures 0) 0 1)))
