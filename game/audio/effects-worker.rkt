#lang racket/base

;;; Audio / PCM Rendering Place

;; Runs audio independently of GUI callbacks, preloading sample variants and music before opening the
;; racket-audio backend. It owns the device and maintains the playback submission clock, normally
;; writing 10 ms PCM blocks with limited headroom.
;;
;; Incoming playback-state snapshots carry generation, gain, music/pause settings and an optional
;; timestamped effect. Older generations and duplicate sequences are ignored. Ordinary lateness up to
;; 30 ms preserves a sample's attack; after a larger stall the cursor catches up to the intended
;; position, discarding effects already over. Restart prefill temporarily queues a larger reserve of
;; upcoming music or silence before acknowledging that garbage collection may begin.
;;
;; start-effects-worker prepares resources and guarantees device cleanup. run-effects-worker services
;; channel messages and output deadlines, with a fallback effect path if music rendering fails.
;; load-christmas-mods reads the packaged Rudolph, Jingle Bells and Good King Wenceslas scores in
;; playlist order, reporting and skipping failed loads.

(require (for-syntax racket/base)
         racket/place racket/runtime-path
         "pcm-backend.rkt"
         "protocol.rkt"
         "sample-bank.rkt"
         "mod-player.rkt"
         "music-bank.rkt"
         "music-mixer.rkt")

(provide start-effects-worker run-effects-worker load-christmas-mods)

;; Restart's full GC can take over 100 ms. Leave room for a device callback
;; while filling the silence reserve.

; restart-lookahead-ms : exact-integer?
;   Temporary silence reserve, in milliseconds, requested before restart garbage collection.
(define restart-lookahead-ms 160)

; device-buffer-ms : number?
;   Device buffer capacity covering the restart reserve plus two normal PCM blocks.
(define device-buffer-ms (+ restart-lookahead-ms (* 2 pcm-block-ms)))

; christmas-mod-paths : (listof path?)
;   Packaged Rudolph, Jingle Bells and Good King Wenceslas MOD paths in playlist order.
(define-runtime-path-list christmas-mod-paths
  '("../assets/rudolph.mod"
    "../assets/jingle-bells.mod"
    "../assets/good-king-wenceslas.mod"))

; load-christmas-mods : [(-> exn:fail? any/c)] -> (listof mod-score?)
;   Loads the seasonal scores in playlist order, reporting and skipping any score that fails to load.
(define (load-christmas-mods [on-error raise])
  (for/list ([path (in-list christmas-mod-paths)]
             #:do [(define score
                     (with-handlers ([exn:fail? (lambda (e) (on-error e) #f)])
                       (load-mod path)))]
             #:when score)
    score))

; start-effects-worker : place-channel? -> void?
;   Prepares samples and music, opens and primes the audio device, then runs the worker with
;   guaranteed device cleanup.
(define (start-effects-worker channel)
  (with-handlers ([exn:fail?
                   (lambda (e)
                     (place-channel-put channel (list 'unavailable (exn-message e))))])
    (define bank (prepare-effect-bank #:fight? #t))
    (define mixer
      (with-handlers ([exn:fail? (lambda (e)
                                   (place-channel-put channel
                                                      (list 'music-unavailable (exn-message e)))
                                   #f)])
        (define music (load-music-bank))
        (define holiday
          (load-christmas-mods
           (lambda (e)
             (place-channel-put channel (list 'christmas-music-unavailable (exn-message e))))))
        (make-music-mixer music #:christmas-mods holiday)))
    (define backend (open-pcm-backend #:buffer-ms device-buffer-ms))
    (dynamic-wind
     void
     (lambda ()
       (define prime-ms (pcm-backend-prime-ms backend))
       (when (positive? prime-ms)
         ;; Start Core Audio with silence, then leave two device callbacks
         ;; worth of headroom. Use the native stream as the playback clock.
         (define channels (pcm-backend-channels backend))
         (define elapsed (+ prime-ms pcm-block-ms))
         ((pcm-backend-write! backend)
          (make-bytes (* (quotient (* elapsed output-rate) 1000) 2 channels)))
         (sleep (/ (- elapsed 30) 1000.0)))
       (run-effects-worker channel backend bank mixer))
     (pcm-backend-close! backend))))

;; Normal GUI timer jitter plus one PCM block fits in 30 ms. Preserve
;; transients in that window. Catch up to the intended sample position
;; after a real stall, and discard clips that would already be over.

; start-frame : play-effect? real? -> exact-nonnegative-integer?
;   Normal GUI timer jitter plus one PCM block fits in 30 ms.
(define (start-frame command time)
  (define late (- time (play-effect-due-ms command)))
  (if (<= late 30)
      0
      (inexact->exact (floor (* late (/ output-rate 1000))))))

;; The worker owns the device and writes one block per service during play.

; run-effects-worker : place-channel? pcm-backend? (hash/c (cons/c (integer-in 0 17) (integer-in 292
;     427)) bytes?) [(or/c #f music-mixer?)] -> void?
;   The worker owns the device and writes one block per service during play.
(define (run-effects-worker channel backend bank [mixer #f])
  (define write! (pcm-backend-write! backend))
  (define channels (pcm-backend-channels backend))
  (define generation 0)
  (define gain 1/4)
  (define tracing? #f)
  (define play #f)
  (define last-sequence 0)
  (define samples #f)
  (define cursor 0)
  (define prime-ms (pcm-backend-prime-ms backend))
  (define continuous? (positive? prime-ms))
  (define submitted-through
    (+ (current-inexact-monotonic-milliseconds) (if continuous? 30 pcm-block-ms)))
  (define music-start-reported? #f)
  (define tail 0)
  (define silence (make-bytes (* pcm-block-frames 2 channels)))
  (define (now) (current-inexact-monotonic-milliseconds))
  (define (next-write) (- submitted-through (if continuous? 20 pcm-block-ms)))
  (define (write-block! block [duration-ms pcm-block-ms])
    (define block-start (max submitted-through (now)))
    (write! block)
    ;; Supply one block of headroom for a device callback. Use the stream
    ;; clock to avoid accumulating a gap every time an alarm wakes late.
    (set! submitted-through (+ block-start duration-ms))
    (when (and (not music-start-reported?) mixer (positive? (mixer-music-frame mixer)))
      (set! music-start-reported? #t)
      (place-channel-put channel (list 'music-started block-start))))
  (define (render-music frames)
    (define previous-effect-cursor
      (and mixer (mixer-current-effect-cursor mixer)))
    (with-handlers ([exn:fail?
                     (lambda (e)
                       (place-channel-put channel
                                          (list 'music-unavailable (exn-message e)))
                       ;; The current block was not submitted. Keep any
                       ;; effect at its pre-render cursor for the legacy path.
                       (when (and samples previous-effect-cursor)
                         (set! cursor previous-effect-cursor))
                       (set! mixer #f)
                       #f)])
      (mixer-render mixer frames channels gain)))
  (define (prefill-restart! request)
    (define started (now))
    (define deadline (restart-prefill-deadline-ms request))
    (define expired? #f)
    (when (and continuous? (< started deadline))
      (define target-ms (min restart-lookahead-ms (- prime-ms pcm-block-ms)))
      (define remaining-ms (max 0 (- submitted-through started)))
      (define blocks (inexact->exact (ceiling (/ (- target-ms remaining-ms) pcm-block-ms))))
      (when (positive? blocks)
        (define payload
          (if mixer
              (or (render-music (* blocks pcm-block-frames))
                  (make-bytes (* blocks (bytes-length silence))))
              (make-bytes (* blocks (bytes-length silence)))))
        (if (< (now) deadline)
            (write-block! payload (* blocks pcm-block-ms))
            (set! expired? #t))))
    (place-channel-put (restart-prefill-reply request)
                       (if (or expired? (>= (now) deadline))
                           '(restart-expired #f)
                           (list 'ready-for-gc (and continuous? submitted-through)))))
  (define (trace! phase command detail)
    (when (and tracing? command)
      (place-channel-put channel (audio-output-event phase command (now) detail))))
  (define (receive! message)
    (cond
      [(eq? message 'shutdown) #f]
      [(playback-state? message)
       (define new-generation (playback-state-generation message))
       (define new-play (playback-state-play message))
       (define prefill (playback-state-prefill message))
       (when (>= new-generation generation)
         (set! tracing? (playback-state-tracing? message))
         (set! gain (playback-state-gain message))
         (when mixer
           (mixer-set-music-enabled! mixer (playback-state-music? message))
           (mixer-set-music-gain! mixer (playback-state-music-gain message))
           (mixer-set-paused! mixer (playback-state-paused? message))
           (mixer-set-christmas! mixer (playback-state-christmas? message)))
         (when (> new-generation generation)
           (trace! 'cleared play new-generation)
           (set! generation new-generation)
           (set! play #f)
           (set! samples #f)
           (when mixer (mixer-clear-effect! mixer))
           (when prefill (prefill-restart! prefill)))
         (when (and new-play (= (play-effect-generation new-play) generation)
                    (> (play-effect-sequence new-play) last-sequence))
           (set! last-sequence (play-effect-sequence new-play))
           (trace! 'received new-play #f)
           (trace! 'replaced play (play-effect-sequence new-play))
           (set! play new-play)
           (set! samples #f)
           (when mixer (mixer-clear-effect! mixer))
           (set! cursor 0)))
       (place-channel-put channel 'accepted)
       #t]
      [else (error 'run-effects-worker "bad playback message: ~e" message)]))

  (define (service!)
    (define first? (and play (not samples)))
    (when first?
      (define intent (play-effect-intent play))
      (set! samples (hash-ref bank (cons (effect-intent-id intent)
                                         (effect-intent-period intent))))
      (set! cursor (start-frame play (now)))
      (when (>= (* 2 cursor) (bytes-length samples))
        (trace! 'stale play cursor)
        (set! samples #f)
        (set! play #f))
      (when (and mixer samples)
        (mixer-start-effect! mixer samples cursor
                             (effect-intent-volume (play-effect-intent play)))))
    (cond
      [mixer
       (when (and first? samples) (trace! 'submit play cursor))
       (write-block! (or (render-music pcm-block-frames) silence))
       (when (and mixer samples (not (mixer-effect-active? mixer)))
         (set! samples #f)
         (set! play #f))]
      [samples
       (define block
         (scale-pcm-block samples cursor pcm-block-frames channels
                          (* gain (/ (effect-intent-volume (play-effect-intent play)) 64))
                          #:pad? #t))
       (when first? (trace! 'submit play cursor))
       (write-block! block)
       ;; Allow the native renderer to consume a partial device callback
       ;; at the end of the sample, including when it is replaced or muted.
       (set! tail 10)
       (set! cursor (+ cursor pcm-block-frames))
       (when (>= (* 2 cursor) (bytes-length samples))
         (set! play #f)
         (set! samples #f))]
      [(or continuous? (positive? tail))
       (write-block! silence)
       (when (positive? tail) (set! tail (sub1 tail)))]))

  ;; The first playback state decides whether to start the score.
  (when mixer (mixer-set-music-enabled! mixer #f))
  (place-channel-put channel (list 'ready (pcm-backend-driver backend) channels))
  (let loop ()
    (define due
      (cond [(or mixer continuous? (positive? tail)) (next-write)]
            [play (max (next-write) (play-effect-due-ms play))]
            [else #f]))
    (define message
      (if due
          (sync (handle-evt (alarm-evt due #t) (lambda (_) #f)) channel)
          (sync channel)))
    (define keep-going?
      (let drain ([message message])
        (cond [(not message) #t]
              [(receive! message) (drain (sync/timeout 0 channel))]
              [else #f])))
    (when keep-going?
      (when (and (>= (now) (next-write))
                 (or (and play (>= (now) (play-effect-due-ms play)))
                     mixer continuous? (and (not play) (positive? tail))))
        (if (and play (> (play-effect-due-ms play) (now)))
            (write-block! silence)
            (service!)))
      (loop))))
