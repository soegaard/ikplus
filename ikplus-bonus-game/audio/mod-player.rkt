#lang racket/base

(require racket/file racket/format racket/match
         "music-bank.rkt" "paula-voice.rkt" "sample-bank.rkt")

(provide load-mod make-mod-player mod-next-frame! mod-player-frame)

(define channels 4)
(define rows-per-pattern 64)
(define cells-per-pattern (* rows-per-pattern channels))
(define pattern-bytes (* 4 cells-per-pattern))
(define header-bytes 1084)
(define sample-count 31)

(struct mod-score (orders restart cells instruments bank) #:transparent)
(struct mod-instrument (address attack-words loop-address loop-words volume finetune)
  #:transparent)
(struct mod-cell (instrument period effect parameter) #:transparent)
(struct instrument-header (words repeat repeat-words volume finetune) #:transparent)

;; The reader accepts 31-instrument, four-channel MODs with note playback
;; and the Bxx, Cxx, Dxx and Fxx effects. Check commands before streaming.
(define (load-mod path)
  (define file (file->bytes path))
  (define (invalid fmt . args) (error 'load-mod "~a: ~a" path (apply format fmt args)))
  (unless (and (>= (bytes-length file) header-bytes)
               (member (subbytes file 1080 header-bytes) '(#"M.K." #"M!K!" #"4CHN")))
    (invalid "expected a 31-instrument, four-channel MOD"))
  (define (word at) (integer-bytes->integer file #f #t at (+ at 2)))
  (define length (bytes-ref file 950))
  (unless (<= 1 length 128) (invalid "invalid order count ~a" length))
  (define orders (subbytes file 952 (+ 952 length)))
  (define restart (bytes-ref file 951))
  (define headers
    (for/list ([slot (in-range sample-count)])
      (define at (+ 20 (* 30 slot)))
      (define words (word (+ at 22)))
      (define tune (bitwise-and (bytes-ref file (+ at 24)) #xF))
      (define volume (bytes-ref file (+ at 25)))
      (define repeat (word (+ at 26)))
      (define repeat-words (word (+ at 28)))
      (when (or (> volume 64)
                (and (> repeat-words 1) (> (+ repeat repeat-words) words)))
        (invalid "invalid volume or loop in instrument ~a" (add1 slot)))
      (instrument-header words repeat repeat-words volume (if (< tune 8) tune (- tune 16)))))
  (define pcm-bytes (* 2 (for/sum ([sample (in-list headers)]) (instrument-header-words sample))))
  (define sample-offset (- (bytes-length file) pcm-bytes))
  (define-values (patterns excess) (quotient/remainder (- sample-offset header-bytes) pattern-bytes))
  (unless (and (zero? excess) (<= 1 patterns 128)
               (for/and ([order (in-bytes orders)]) (< order patterns)))
    (invalid "pattern or sample data does not match the header"))
  (define cells
    (for/vector ([at (in-range header-bytes sample-offset 4)] [index (in-naturals)])
      (define lead (bytes-ref file at))
      (define command (bytes-ref file (+ at 2)))
      (define instrument (bitwise-ior (bitwise-and lead #xF0) (arithmetic-shift command -4)))
      (define period (+ (* 256 (bitwise-and lead #xF)) (bytes-ref file (+ at 1))))
      (define effect (bitwise-and command #xF))
      (define parameter (bytes-ref file (+ at 3)))
      (when (> instrument sample-count)
        (invalid "invalid instrument ~a in pattern ~a, row ~a" instrument
                 (quotient index cells-per-pattern)
                 (quotient (remainder index cells-per-pattern) channels)))
      (unless (or (and (zero? effect) (zero? parameter))
                  (memv effect '(#xB #xC #xD #xF)))
        (invalid "unsupported effect ~x~a in pattern ~a, row ~a"
                 effect (~r parameter #:base 16 #:min-width 2 #:pad-string "0")
                 (quotient index cells-per-pattern)
                 (quotient (remainder index cells-per-pattern) channels)))
      (mod-cell instrument period effect parameter)))
  ;; Paula needs word-aligned data and a silent word to reload after a
  ;; one-shot instrument. Offset every sample by that first word.
  (define memory (make-vector (+ 2 pcm-bytes) 0))
  (for ([byte (in-bytes file sample-offset)] [at (in-naturals 2)])
    (vector-set! memory at byte))
  (define instruments (make-vector (add1 sample-count) #f))
  (for/fold ([address 2]) ([sample (in-list headers)] [slot (in-naturals 1)])
    (match-define (instrument-header words repeat repeat-words volume finetune) sample)
    (define loop? (> repeat-words 1))
    (vector-set! instruments slot
                 (mod-instrument (if (zero? words) 0 address)
                                 (cond [(and loop? (positive? repeat)) (+ repeat repeat-words)]
                                       [else (max 1 words)])
                                 (if loop? (+ address (* 2 repeat)) 0)
                                 (if loop? repeat-words 1)
                                 volume finetune))
    (+ address (* 2 words)))
  (mod-score orders (if (< restart length) restart 0) cells instruments (music-bank memory)))

(struct mod-voice (paula [instrument #:mutable]) #:transparent)

(struct mod-player (score voices [frame #:mutable]
                          [order #:mutable] [row #:mutable] [ticks-left #:mutable]
                          [speed #:mutable] [tick-duration #:mutable]
                          [tick-position #:mutable] [next-tick #:mutable]
                          [stopped? #:mutable]) #:transparent)

;; MOD tempo is expressed in beats per minute with 2.5 / BPM seconds per tick.
(define (tick-duration bpm) (/ (* 5 output-rate) (* 2 bpm)))

(define (make-mod-player score)
  (mod-player score
              (for/vector ([_ (in-range channels)])
                (mod-voice (make-paula-voice (mod-score-bank score)) #f))
              0 0 0 0 6 (tick-duration 125) 0 0 #f))

(define (set-loop! voice instrument)
  (paula-write! voice 'address (mod-instrument-loop-address instrument))
  (paula-write! voice 'length (mod-instrument-loop-words instrument)))

(define (start-note! voice instrument period)
  (define finetune (mod-instrument-finetune instrument))
  (define tuned-period
    (if (zero? finetune) period
        (inexact->exact (round (* period (expt 2.0 (/ (- finetune) 96)))))))
  (paula-stop! voice)
  (paula-write! voice 'period tuned-period)
  (paula-write! voice 'address (mod-instrument-address instrument))
  (paula-write! voice 'length (mod-instrument-attack-words instrument))
  (paula-start! voice)
  (set-loop! voice instrument))

(define (play-row! player)
  (define score (mod-player-score player))
  (define orders (mod-score-orders score))
  (define order (mod-player-order player))
  (define row (mod-player-row player))
  (define offset (+ (* cells-per-pattern (bytes-ref orders order)) (* row channels)))
  (define jump #f)
  (define break-row 0)
  (for ([voice (in-vector (mod-player-voices player))] [index (in-naturals offset)])
    (match-define (mod-cell slot period effect parameter) (vector-ref (mod-score-cells score) index))
    (define paula (mod-voice-paula voice))
    (when (positive? slot)
      (define instrument (vector-ref (mod-score-instruments score) slot))
      (set-mod-voice-instrument! voice instrument)
      (paula-write! paula 'volume (mod-instrument-volume instrument)))
    (define instrument (mod-voice-instrument voice))
    (cond [(and (positive? period) instrument) (start-note! paula instrument period)]
          [(positive? slot) (set-loop! paula instrument)])
    (case effect
      [(#xB) (set! jump parameter) (set! break-row 0)]
      [(#xC) (paula-write! paula 'volume (min 64 parameter))]
      [(#xD)
       (unless jump (set! jump (add1 order)))
       (define destination (+ (* 10 (quotient parameter 16)) (remainder parameter 16)))
       (set! break-row (if (< destination rows-per-pattern) destination 0))]
      [(#xF)
       (cond [(zero? parameter) (set-mod-player-stopped?! player #t)]
             [(< parameter 32) (set-mod-player-speed! player parameter)]
             [else (set-mod-player-tick-duration! player (tick-duration parameter))])]))
  (cond
    [(or jump (= row (sub1 rows-per-pattern)))
     (define next-order (or jump (add1 order)))
     (set-mod-player-order! player
                            (if (< next-order (bytes-length orders)) next-order
                                (mod-score-restart score)))
     (set-mod-player-row! player break-row)]
    [else (set-mod-player-row! player (add1 row))])
  (set-mod-player-ticks-left! player (sub1 (mod-player-speed player))))

(define (advance-tick! player)
  (if (zero? (mod-player-ticks-left player))
      (play-row! player)
      (set-mod-player-ticks-left! player (sub1 (mod-player-ticks-left player))))
  ;; Carry the fractional sample position across ticks and order jumps.
  (define next (+ (mod-player-tick-position player) (mod-player-tick-duration player)))
  (set-mod-player-tick-position! player next)
  (set-mod-player-next-tick! player (ceiling next)))

(define (mod-next-frame! player)
  (define position (mod-player-frame player))
  (when (and (not (mod-player-stopped? player)) (= position (mod-player-next-tick player)))
    (advance-tick! player))
  (cond
    [(mod-player-stopped? player) (values 0 0 0 0)]
    [else
     (define voices (mod-player-voices player))
     (set-mod-player-frame! player (add1 position))
     (values (paula-frame (mod-voice-paula (vector-ref voices 0)))
             (paula-frame (mod-voice-paula (vector-ref voices 1)))
             (paula-frame (mod-voice-paula (vector-ref voices 2)))
             (paula-frame (mod-voice-paula (vector-ref voices 3))))]))
