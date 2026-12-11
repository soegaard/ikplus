#lang racket/base

;;; Tools / Racket / Christmas Integration Smoke Test

;; Checks that enabling seasonal artwork leaves gameplay unchanged and that the application can
;; switch the theme during play. With no native option, the command runs the deterministic Christmas
;; replay suite. --native raster or --native metal instead exercises a real game window through the
;; test-support launcher.
;;
;; Native checks drive theme shortcuts and scene changes and inspect weather continuity using
;; application snapshots. They use an isolated score file and keep captures in a requested --out
;; directory, or a temporary directory otherwise. The optional benchmark records thirty seconds with
;; the theme off and thirty seconds with it on, allowing frame timing to be compared under the same
;; test workload.
;;
;; The command-line entry point selects the replay, native smoke run or --benchmark mode; a benchmark
;; requires both --native and --out. --fullscreen applies to native runs. These are explicitly
;; invoked checks with GUI/Skia requirements in native mode, rather than services used by the running
;; game.

(require racket/class racket/cmdline racket/file racket/runtime-path
         skia "../../christmas/state.rkt")

; game : path?
;   Game entry module whose test-support launcher opens an isolated native smoke-test window.
(define-runtime-path game "../../main.rkt")

; replay : path?
;   Headless Christmas regression suite run before optional native checks.
(define-runtime-path replay "../../christmas/tests/replay-tests.rkt")

; ensure : any/c string? -> void?
;   Raises a named smoke-test error when an expected condition is false.
(define (ensure ok? message)
  (unless ok? (error 'christmas-smoke "~a" message)))

; verify-window : (-> (or/c char? symbol?) void?) (->* ((-> any/c) string?) (real?) void?) (->
;     (vector/c symbol? christmas-view? boolean? boolean?)) (->* (string?) ((or/c #f char? symbol?))
;     void?) -> void?
;   Exercises XMAS activation, stepping, sound shortcuts and scene transitions while checking
;   weather-clock continuity.
(define (verify-window tap await sample capture!)
  (define (scene) (vector-ref (sample) 0))
  (define (view) (vector-ref (sample) 1))
  (define (sound?) (vector-ref (sample) 2))
  (define (animated?) (vector-ref (sample) 3))
  (define (tick) (christmas-view-weather-tick (view)))
  (define (xmas!)
    (for ([key (in-string "XMAS")]) (tap key)))
  (define (await-scene name)
    (await (lambda () (eq? (scene) name)) (format "did not enter ~a" name)))
  (define (advance-by n)
    (define target (+ (tick) n))
    (await (lambda () (>= (tick) target)) "Christmas clock did not advance"))

  (await-scene 'title)
  (ensure (not (christmas-view-enabled? (view))) "a fresh title should start without the theme")
  (tap #\p)
  (xmas!)
  (await (lambda () (christmas-view-enabled? (view))) "the title did not accept XMAS")
  (ensure (not (sound?)) "XMAS fired the M shortcut")
  (ensure (zero? (tick)) "the frozen title aged during activation")
  (tap #\n)
  (await (lambda () (= (tick) 1)) "manual single-step did not advance the weather exactly once")
  (capture! "title" #\n)

  (for ([revision (in-range 2 9)])
    (xmas!)
    (await (lambda () (= (christmas-view-revision (view)) revision)) "toggle did not repaint")
    (ensure (equal? (christmas-view-enabled? (view)) (odd? revision)) "toggle did not reverse"))
  (xmas!)
  (await (lambda () (christmas-view-enabled? (view))) "could not re-enable Christmas")

  (tap #\m)
  (tap #\n)
  (await sound? "standalone M did not enable sound")
  (tap #\m)
  (tap #\n)
  (await (lambda () (not (sound?))) "standalone M did not mute")

  (define before-practice (tick))
  (tap #\b)
  (await-scene 'bonus)
  (ensure (>= (tick) before-practice) "entering ball practice reset the weather")
  (advance-by 155)
  (capture! "ball-bonus")
  (define before-restart (tick))
  (tap #\r)
  (advance-by 15)
  (ensure (> (tick) before-restart) "R reset the weather")

  (tap 'escape)
  (await-scene 'title)
  (tap #\return)
  (await-scene 'fight)
  (advance-by 100)
  (capture! "fight")
  (tap #\p)
  (await animated? "the fight did not enter the animated pause")
  (advance-by 35)
  (capture! "animated-pause")

  (tap 'escape)
  (await-scene 'title)
  (tap #\h)
  (await-scene 'highscores)
  (advance-by 135)
  (capture! "top-50")
  (tap 'escape)
  (await-scene 'title)
  (ensure (christmas-view-enabled? (view)) "the theme did not survive returning to the title")

  (tap #\o)
  (await-scene 'bomb)
  (advance-by 185)
  (capture! "bomb-bonus")
  (tap 'escape)
  (await-scene 'title)
  (tap #\p)
  (define before-cycle (tick))
  ;; Run the actual automatic scene changes through the same single-step
  ;; shortcut used by the desktop, without waiting for a full idle cycle.
  (for ([next '(fight highscores title)])
    (await (lambda ()
             (cond [(eq? (scene) next) #t]
                   [else (for ([i (in-range 64)]) (tap #\n)) #f]))
           (format "idle loop did not enter ~a" next) 15)
    (ensure (christmas-view-enabled? (view)) "idle transition dropped the theme"))
  (ensure (> (- (tick) before-cycle) 5000) "idle loop reset or skipped the weather clock"))

; run-native : (or/c 'raster 'metal) path-string? boolean? boolean? -> void?
;   Runs GUI Christmas checks with captures, or compares 30-second regular/Christmas timing traces on
;   the requested renderer.
(define (run-native kind directory benchmark? fullscreen?)
  (define gui 'racket/gui/base)
  (define sleep/yield (dynamic-require gui 'sleep/yield))
  (define queue-callback (dynamic-require gui 'queue-callback))
  (define yield (dynamic-require gui 'yield))
  (define key-event% (dynamic-require gui 'key-event%))
  (define launch (dynamic-require (list 'submod game 'test-support) 'launch))
  (define done (make-semaphore))
  (define failure #f)
  (define (await pred message [seconds 6])
    (define deadline (+ (current-inexact-monotonic-milliseconds) (* 1000 seconds)))
    (let loop ()
      (unless (pred)
        (ensure (< (current-inexact-monotonic-milliseconds) deadline) message)
        (sleep/yield 0.02)
        (loop))))

  (define (with-window run #:benchmark? [measure? #f] #:christmas? [enabled? #f])
    (define renderer (if (eq? kind 'metal) 'gpu 'raster))
    (define backend (if (eq? kind 'metal) 'metal 'auto))
    (define basename (if enabled? "christmas" "regular"))
    (define trace (and measure? (build-path directory (format "~a-~a.csv" kind basename))))
    (define audio-trace (and measure? (build-path directory (format "~a-~a-audio.csv" kind
                                                                    basename))))
    (define latest #f)
    (define capture-path #f)
    (define (watch scene snapshot sound? animated? read-pixels)
      (set! latest (vector scene snapshot sound? animated?))
      (when (and capture-path read-pixels)
        (define rgba (read-pixels))
        (define height (quotient (bytes-length rgba) (* 320 4)))
        (with-skia ([im (rgba-bytes->image 320 height rgba)])
          (call-with-output-file capture-path (lambda (out) (write-bytes (image->png-bytes im) out))
            #:exists 'replace))
        (set! capture-path #f)))
    (define window #f)
    (dynamic-wind
     void
     (lambda ()
       (set! window
             (launch renderer backend trace fullscreen?
                     #:sound? measure? #:audio-gain 0 #:audio-trace audio-trace
                     #:christmas? enabled? #:fight? measure? #:fight-seed 49
                     #:controller 'off #:trace-ms (if measure? 30000 5000)
                     #:inspect-frame (and (not measure?) watch)
                     #:high-scores-file (build-path directory "smoke-scores.json")))
       (define canvas (car (send window get-children)))
       (sleep/yield 0.15)
       (send window on-activate #t)
       (define (tap key)
         ;; These events bypass Cocoa's focus routing. Mirror delivery to
         ;; an active window even if the desktop switches focus mid-probe.
         (send window on-activate #t)
         (send canvas on-char (new key-event% [key-code key]))
         (define release (new key-event% [key-code 'release]))
         (send release set-key-release-code key)
         (send canvas on-char release))
       (define (capture! name [key #f])
         (unless (and (eq? kind 'metal) (equal? name "title"))
           (set! capture-path (build-path directory (format "~a-~a.png" kind name)))
           (when key (tap key))
           (await (lambda () (not capture-path)) (format "could not capture ~a" name))))
       (run tap (lambda () latest) capture! trace)
       (ensure (send window is-shown?) "native window closed unexpectedly"))
     (lambda ()
       (when window
         (send window on-close)
         (await (lambda () (not (send window is-shown?))) "native window did not close")))))

  (queue-callback
   (lambda ()
     (with-handlers ([exn:fail? (lambda (e) (set! failure e))])
       (cond
         [benchmark?
          (for ([enabled? '(#f #t)])
            (with-window
                (lambda (tap _sample _capture trace)
                  (sleep/yield 0.4)
                  (tap #\r)
                  (await (lambda () (file-exists? trace)) "30-second trace did not save" 38)
                  (sleep/yield 0.15)
                  (printf "~a recorded ~a\n" kind trace))
              #:benchmark? #t #:christmas? enabled?))]
         [else
          (with-window
              (lambda (tap sample capture! _trace)
                (await sample "no native frame was presented")
                (verify-window tap await sample capture!)))
          (printf "~a window passed Christmas input and scene checks\n" kind)]))
     (semaphore-post done))
   #f)
  (yield (semaphore-peek-evt done))
  (when failure (raise failure)))

(module+ main

  ; native : (or/c #f 'raster 'metal)
  ;   Native renderer selected for the GUI check or timing benchmark.
  (define native #f)

  ; out : (or/c #f path-string?)
  ;   Requested output directory for captures, traces and the isolated score file.
  (define out #f)

  ; benchmark? : boolean?
  ;   Whether to collect regular-versus-Christmas timing traces instead of running the interaction
  ;   checks.
  (define benchmark? #f)

  ; fullscreen? : boolean?
  ;   Whether the native test windows should start in fullscreen.
  (define fullscreen? #f)
  (command-line
   #:once-each
   [("--headless") "Run the deterministic campaign comparison" (void)]
   [("--native") kind "Run a native raster or Metal window" (set! native (string->symbol kind))]
   [("--out") directory "Keep PNGs or benchmark traces in this directory" (set! out directory)]
   [("--benchmark") "Record 30 seconds each with Christmas off and on" (set! benchmark? #t)]
   [("--fullscreen") "Use native fullscreen" (set! fullscreen? #t)]
   #:args () (void))
  (when (and native (not (memq native '(raster metal))))
    (raise-user-error 'christmas-smoke "use --native raster or --native metal"))
  (when (and benchmark? (not (and native out)))
    (raise-user-error 'christmas-smoke "--benchmark requires --native and --out"))
  (cond
    [native
     (define directory (or out (make-temporary-file "ikplus-christmas-smoke-~a" 'directory)))
     (dynamic-wind
      (lambda () (make-directory* directory))
      (lambda () (run-native native directory benchmark? fullscreen?))
      (lambda () (unless out (delete-directory/files directory))))]
    [else (dynamic-require replay #f)]))
