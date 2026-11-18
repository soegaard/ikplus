#lang racket/base

;;; Tools / Racket / Music Smoke
;; Render/probe the original score and individual music voices.

(require json racket/cmdline racket/file
         "../../audio/music-bank.rkt" "../../audio/music-mixer.rkt"
         "../../audio/pcm-backend.rkt" "../../audio/sample-bank.rkt")

; output : any/c
;   Initializes output before this component begins servicing events.
(define output #f)

; live? : any/c
;   Initializes live before this component begins servicing events.
(define live? #f)

; seconds : any/c
;   Initializes seconds before this component begins servicing events.
(define seconds #f)

; ticks : any/c
;   Initializes ticks before this component begins servicing events.
(define ticks #f)

; solo : any/c
;   Initializes solo before this component begins servicing events.
(define solo #f)

; trace-path : any/c
;   Initializes trace path before this component begins servicing events.
(define trace-path #f)

; effect-script : any/c
;   Initializes effect script before this component begins servicing events.
(define effect-script #f)

; gain : any/c
;   Holds gain for the operations in this module.
(define gain 1/4)

; music-gain : any/c
;   Defines music gain in the representation used by this module.
(define music-gain 1)
(command-line
 #:program "music-smoke.rkt"
 #:once-each
 [("--wav") path "Write a stereo WAV file" (set! output path)]
 [("--live") "Play through the default audio device" (set! live? #t)]
 [("--seconds") value "Duration in seconds" (set! seconds (string->number value))]
 [("--ticks") value "Duration in 50 Hz music services" (set! ticks (string->number value))]
 [("--solo") value "Hear music voice 0..3, or effects voice 4" (set! solo (string->number value))]
 [("--trace") path "Stream music register writes to CSV" (set! trace-path path)]
 [("--effect-script") path "JSON array of frame/id/period/volume effect events"
                      (set! effect-script path)]
 [("--gain") value "Master gain, 0..1" (set! gain (string->number value))]
 [("--music-gain") value "Music gain, 0..1" (set! music-gain (string->number value))])
(unless (and (not (eq? (and output #t) live?))
             (or output live?)
             (not (and seconds ticks))
             (or (not seconds) (and (real? seconds) (> seconds 0)))
             (or (not ticks) (and (exact-integer? ticks) (> ticks 0)))
             (or (not solo) (and (exact-integer? solo) (<= 0 solo 4)))
             (real? gain) (<= 0 gain 1)
             (real? music-gain) (<= 0 music-gain 1))
  (error 'music-smoke
         "choose exactly one of --wav or --live; use one positive duration and valid gains/solo"))
(when (and output (file-exists? output))
  (error 'music-smoke "refusing to overwrite ~a" output))
(when (and trace-path (or (file-exists? trace-path)
                          (and output (equal? (path->complete-path trace-path)
                                              (path->complete-path output)))))
  (error 'music-smoke "trace path exists or conflicts with WAV output: ~a" trace-path))

; frames : any/c
;   Holds frames for the operations in this module.
(define frames (if ticks (* ticks 960)
                   (inexact->exact (round (* (or seconds 30) output-rate)))))

; events : any/c
;   Holds events for the operations in this module.
(define events
  (if effect-script
      (call-with-input-file effect-script read-json)
      '()))
(unless (list? events) (error 'music-smoke "effect script must be a JSON array"))
(for ([row (in-list events)] [previous (in-list (cons -1 (map (lambda (e) (hash-ref e
                                                                                    'frame
                                                                                    -1))
                                                              events)))])
  (unless (and (hash? row)
               (let ([frame (hash-ref row 'frame #f)]
                     [id (hash-ref row 'id #f)]
                     [period (hash-ref row 'period #f)]
                     [volume (hash-ref row 'volume #f)])
                 (and (exact-integer? frame) (<= previous frame) (< frame frames)
                      (memv id effect-ids) (exact-integer? period) (<= 292 period 427)
                      (exact-integer? volume) (<= 0 volume 64))))
    (error 'music-smoke "invalid, unsorted, or out-of-range effect event: ~e" row)))

; effect-bank : any/c
;   Holds effect bank for the operations in this module.
(define effect-bank (and (pair? events) (prepare-effect-bank)))

; trace-port : any/c
;   Holds trace port for the operations in this module.
(define trace-port (and trace-path (open-output-file trace-path #:exists 'error)))

; trace-write : any/c any/c any/c any/c -> void?
;   Exercises trace write using the explicit fixtures or arguments supplied by this check.
(define (trace-write frame voice register value)
  (when trace-port (fprintf trace-port "~a,~a,~a,~a\n" frame voice register value)))

; mixer : any/c
;   Holds mixer for the operations in this module.
(define mixer
  (make-music-mixer (load-music-bank) #:solo solo
                    #:trace (and trace-port trace-write)))
(mixer-set-music-gain! mixer music-gain)

(dynamic-wind
 void
 (lambda ()
   (when trace-port (displayln "frame,voice,register,value" trace-port))
   (define backend (open-pcm-backend #:file output #:buffer-ms 180))
   (dynamic-wind
    void
    (lambda ()
      (define channels (pcm-backend-channels backend))
      (define write! (pcm-backend-write! backend))
      (define started (current-inexact-monotonic-milliseconds))
      (when live?
        (write! (make-bytes (* 2 channels pcm-block-frames 3))))
      (let loop ([frame 0] [pending events])
        (when (< frame frames)
          (define rest
            (let apply-events ([pending pending])
              (if (and (pair? pending) (= (hash-ref (car pending) 'frame) frame))
                  (let* ([row (car pending)]
                         [clip (hash-ref effect-bank
                                         (cons (hash-ref row 'id) (hash-ref row 'period)))])
                    (mixer-start-effect! mixer clip 0 (hash-ref row 'volume))
                    (trace-write frame 3 'effect-start (hash-ref row 'id))
                    (apply-events (cdr pending)))
                  pending)))
          (define next-event (if (pair? rest) (hash-ref (car rest) 'frame) frames))
          (define count (min pcm-block-frames (- frames frame) (- next-event frame)))
          (write! (mixer-render mixer count channels gain))
          (when live?
            (define deadline (+ started (/ (* (+ frame count) 1000.0) output-rate)))
            (sleep (max 0 (/ (- deadline (current-inexact-monotonic-milliseconds)) 1000.0))))
          (loop (+ frame count) rest)))
      (when live? (sleep 0.05)))
    (lambda () ((pcm-backend-close! backend)))))
 (lambda () (when trace-port (close-output-port trace-port))))
(printf "Music ~a: ~a frames (~a seconds)~n"
        (if live? "playback" "WAV") frames (/ frames output-rate))
