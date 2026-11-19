#lang racket/base

;;; Audio / Four-Channel MOD Player

;; Parses and plays the tracker scores used by Christmas mode, producing four voice samples for the
;; shared music mixer. It supports 31-instrument, four-channel MODs with note playback and Bxx jump,
;; Cxx volume, Dxx pattern-break and Fxx speed/tempo commands. E0x is accepted as a hardware filter
;; marker without changing the digital mix; other tracker effects are unsupported.
;;
;; A mod-score holds order bytes, decoded pattern/row/channel cells, instrument descriptors and
;; addressed signed sample memory. Instrument attack/repeat addresses are byte addresses and their
;; lengths are 16-bit word counts; periods and signed finetune set pitch. Each mod-voice combines a
;; Paula emulator with its selected instrument. Tracker tick boundaries accumulate exact rational
;; output-frame durations, avoiding drift when tempo does not divide the sample rate.
;;
;; load-mod validates and decodes a file. make-mod-player creates looping or one-pass playback;
;; mod-next-frame! services due ticks and returns four samples. One-pass mode detects revisited
;; order/row positions as completion. make-mod-playlist and mod-playlist-next-frame! play each score
;; once, advance at exact frame boundaries and wrap the list. Frame/finished accessors expose
;; progress without advancing it.

(require racket/file racket/format racket/match
         "music-bank.rkt" "paula-voice.rkt" "sample-bank.rkt")

(provide load-mod make-mod-player mod-next-frame! mod-player-frame mod-player-finished?
         make-mod-playlist mod-playlist-next-frame! mod-playlist-frame)

; channels : exact-integer?
;   Number of simultaneous voices in the supported four-channel MOD format.
(define channels 4)

; rows-per-pattern : exact-integer?
;   Number of tracker rows stored in each pattern.
(define rows-per-pattern 64)

; cells-per-pattern : exact-positive-integer?
;   Number of channel events in one pattern: four voices across sixty-four rows.
(define cells-per-pattern (* rows-per-pattern channels))

; pattern-bytes : exact-positive-integer?
;   Encoded pattern size, with four bytes per channel event.
(define pattern-bytes (* 4 cells-per-pattern))

; header-bytes : exact-integer?
;   Byte offset at which pattern data begins in a 31-instrument MOD.
(define header-bytes 1084)

; sample-count : exact-integer?
;   Number of instrument headers in the supported MOD format.
(define sample-count 31)

(struct mod-score (orders restart cells instruments bank) #:transparent)
;; orders : bytes?
;;   Pattern numbers in playback order, one byte per order.
;; restart : exact-nonnegative-integer?
;;   Order index used when looping reaches the end of the order list.
;; cells : (vectorof mod-cell?)
;;   Decoded cells in pattern, row and channel order.
;; instruments : (vectorof (or/c #f mod-instrument?))
;;   32 slots indexed by MOD instrument number; slot zero is #f.
;; bank : music-bank?
;;   Addressed sample memory shared by the four Paula voices.
(struct mod-instrument (address attack-words loop-address loop-words volume finetune)
  #:transparent)
;; address : exact-nonnegative-integer?
;;   Sample attack byte address.
;; attack-words : exact-nonnegative-integer?
;;   Attack span in 16-bit words.
;; loop-address : exact-nonnegative-integer?
;;   Repeat byte address.
;; loop-words : exact-nonnegative-integer?
;;   Repeat span in 16-bit words.
;; volume : exact-nonnegative-integer?
;;   Tracker volume from 0 through 64.
;; finetune : (integer-in -8 7)
;;   Signed tracker finetune nibble.
(struct mod-cell (instrument period effect parameter) #:transparent)
;; instrument : exact-nonnegative-integer?
;;   Tracker instrument number, zero meaning no change.
;; period : exact-nonnegative-integer?
;;   Tracker note period, zero meaning no note.
;; effect : exact-nonnegative-integer?
;;   Four-bit effect command.
;; parameter : exact-nonnegative-integer?
;;   Eight-bit effect parameter.
(struct instrument-header (words repeat repeat-words volume finetune) #:transparent)
;; words : exact-nonnegative-integer?
;;   Sample length in 16-bit words.
;; repeat : exact-nonnegative-integer?
;;   Loop start measured in words from the sample beginning.
;; repeat-words : exact-nonnegative-integer?
;;   Loop length in 16-bit words; 0 or 1 selects a one-shot sample.
;; volume : exact-nonnegative-integer?
;;   Initial tracker volume, from 0 through 64.
;; finetune : (integer-in -8 7)
;;   Signed finetune nibble, in eighths of a semitone.

;; The reader accepts 31-instrument, four-channel MODs with note playback
;; and the Bxx, Cxx, Dxx and Fxx effects. E0x is the Amiga's analogue
;; filter switch. It is accepted as a hardware marker in the digital mix.

; load-mod : path-string? -> mod-score?
;   The reader accepts 31-instrument, four-channel MODs with note playback and the Bxx, Cxx, Dxx and
;   Fxx effects.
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
  (define-values (patterns excess) (quotient/remainder (- sample-offset header-bytes)
                                                       pattern-bytes))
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
                  (memv effect '(#xB #xC #xD #xF))
                  (and (= effect #xE) (< parameter #x10)))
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
;; paula : paula-voice?
;;   Emulated Paula channel state: sample cursor, DMA reload range, period and volume.
;; instrument : (or/c #f mod-instrument?)
;;   Selected MOD instrument, including sample/loop addresses and finetune; #f until selected.

(struct mod-player (score voices visited [frame #:mutable]
                          [order #:mutable] [row #:mutable] [ticks-left #:mutable]
                          [speed #:mutable] [tick-duration #:mutable]
                          [tick-position #:mutable] [next-tick #:mutable]
                          [finished? #:mutable]) #:transparent)
;; score : mod-score?
;;   Parsed MOD data being played.
;; voices : (vectorof mod-voice?)
;;   Four MOD channels, each retaining its Paula state and selected instrument.
;; visited : (or/c #f bytes?)
;;   One byte per order-row to detect a completed pass; #f for unrestricted looping.
;; frame : exact-nonnegative-integer?
;;   Number of PCM frames generated at output-rate.
;; order : exact-nonnegative-integer?
;;   Next order-list position; may equal the order count when a nonlooping pass ends.
;; row : exact-nonnegative-integer?
;;   Next pattern row, from 0 through 63.
;; ticks-left : exact-nonnegative-integer?
;;   Remaining tracker ticks before reading the next row.
;; speed : exact-nonnegative-integer?
;;   Tracker ticks per row, initially six.
;; tick-duration : (and/c rational? exact? positive?)
;;   Exact number of output sample frames per tracker tick.
;; tick-position : (and/c rational? exact? (>=/c 0))
;;   Exact accumulated tick boundary in output sample frames.
;; next-tick : exact-nonnegative-integer?
;;   Ceiling of tick-position; the output frame at which the next tick is due.
;; finished? : boolean?
;;   Whether playback has stopped or completed its nonlooping pass.

;; MOD tempo is expressed in beats per minute with 2.5 / BPM seconds per tick.

; tick-duration : exact-positive-integer? -> (and/c rational? exact? positive?)
;   MOD tempo is expressed in beats per minute with 2.5 / BPM seconds per tick.
(define (tick-duration bpm) (/ (* 5 output-rate) (* 2 bpm)))

; make-mod-player : mod-score? [#:loop? boolean?] -> mod-player?
;   Creates four Paula voices at speed 6 and tempo 125; nonlooping playback tracks visited rows to
;   detect the end.
(define (make-mod-player score #:loop? [loop? #t])
  (mod-player score
              (for/vector ([_ (in-range channels)])
                (mod-voice (make-paula-voice (mod-score-bank score)) #f))
              (and (not loop?) (make-bytes (* rows-per-pattern (bytes-length
                                                                (mod-score-orders score)))))
              0 0 0 0 6 (tick-duration 125) 0 0 #f))

; set-loop! : paula-voice? mod-instrument? -> void?
;   Programs the sample address and word count that the Paula voice reloads after its current segment.
(define (set-loop! voice instrument)
  (paula-write! voice 'address (mod-instrument-loop-address instrument))
  (paula-write! voice 'length (mod-instrument-loop-words instrument)))

; start-note! : paula-voice? mod-instrument? exact-positive-integer? -> void?
;   Applies instrument finetune to the period, starts the attack segment, then programs the repeat
;   segment.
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

; play-row! : mod-player? -> void?
;   Applies all four channel events, handles jump, volume, break and tempo commands, and advances the
;   pattern cursor.
(define (play-row! player)
  (define score (mod-player-score player))
  (define orders (mod-score-orders score))
  (define order (mod-player-order player))
  (define row (mod-player-row player))
  (define offset (+ (* cells-per-pattern (bytes-ref orders order)) (* row channels)))
  (define jump #f)
  (define break-row 0)
  (for ([voice (in-vector (mod-player-voices player))] [index (in-naturals offset)])
    (match-define (mod-cell slot period effect parameter) (vector-ref (mod-score-cells
                                                                       score) index))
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
       (cond [(zero? parameter) (set-mod-player-finished?! player #t)]
             [(< parameter 32) (set-mod-player-speed! player parameter)]
             [else (set-mod-player-tick-duration! player (tick-duration parameter))])]))
  (cond
    [(or jump (= row (sub1 rows-per-pattern)))
     (define next-order (or jump (add1 order)))
     (set-mod-player-order! player
                            (cond [(< next-order (bytes-length orders)) next-order]
                                  [(mod-player-visited player) (bytes-length orders)]
                                  [else (mod-score-restart score)]))
     (set-mod-player-row! player break-row)]
    [else (set-mod-player-row! player (add1 row))])
  (set-mod-player-ticks-left! player (sub1 (mod-player-speed player))))

; advance-tick! : mod-player? -> void?
;   Counts down row ticks, processes the next row when due and schedules the next PCM-frame boundary.
(define (advance-tick! player)
  (cond
    [(positive? (mod-player-ticks-left player))
     (set-mod-player-ticks-left! player (sub1 (mod-player-ticks-left player)))]
    [else
     (define visited (mod-player-visited player))
     (cond
       [visited
        ;; Track order positions because several orders can share a pattern.
        ;; Check at tick zero so the last row plays for its full duration.
        (define row (+ (* (mod-player-order player) rows-per-pattern) (mod-player-row player)))
        (cond [(or (>= row (bytes-length visited)) (positive? (bytes-ref visited row)))
               (set-mod-player-finished?! player #t)]
              [else
               (bytes-set! visited row 1)
               (play-row! player)])]
       [else (play-row! player)])])
  ;; Carry the fractional sample position across ticks and order jumps.
  (define next (+ (mod-player-tick-position player) (mod-player-tick-duration player)))
  (set-mod-player-tick-position! player next)
  (set-mod-player-next-tick! player (ceiling next)))

; mod-next-frame! : mod-player? -> (values (integer-in -32768 32767) (integer-in -32768 32767)
;     (integer-in -32768 32767) (integer-in -32768 32767))
;   Services a due tracker tick and returns one sample from each voice, or four zeros after playback
;   finishes.
(define (mod-next-frame! player)
  (define position (mod-player-frame player))
  (when (and (not (mod-player-finished? player)) (= position (mod-player-next-tick player)))
    (advance-tick! player))
  (cond
    [(mod-player-finished? player) (values 0 0 0 0)]
    [else
     (define voices (mod-player-voices player))
     (set-mod-player-frame! player (add1 position))
     (values (paula-frame (mod-voice-paula (vector-ref voices 0)))
             (paula-frame (mod-voice-paula (vector-ref voices 1)))
             (paula-frame (mod-voice-paula (vector-ref voices 2)))
             (paula-frame (mod-voice-paula (vector-ref voices 3))))]))

(struct mod-playlist (scores [index #:mutable] [player #:mutable] [completed-frames #:mutable])
  #:transparent)
;; scores : (vectorof mod-score?)
;;   Nonempty vector of parsed MOD tunes in playlist order.
;; index : exact-nonnegative-integer?
;;   Index of the current tune.
;; player : (or/c #f mod-player?)
;;   Nonlooping player for that tune; #f if every tune stopped without producing a frame.
;; completed-frames : exact-nonnegative-integer?
;;   PCM frames already emitted by preceding tunes.

; make-mod-playlist : (and/c pair? (listof mod-score?)) -> mod-playlist?
;   Starts the first score of a nonempty playlist, with each tune played once before advancing.
(define (make-mod-playlist scores)
  (unless (pair? scores)
    (raise-argument-error 'make-mod-playlist "nonempty list of MOD scores" scores))
  (mod-playlist (list->vector scores) 0 (make-mod-player (car scores) #:loop? #f) 0))

; mod-playlist-frame : mod-playlist? -> exact-nonnegative-integer?
;   Returns total PCM frames played across completed tunes and the current tune.
(define (mod-playlist-frame playlist)
  (define player (mod-playlist-player playlist))
  (+ (mod-playlist-completed-frames playlist) (if player (mod-player-frame player) 0)))

; mod-playlist-next-frame! : mod-playlist? -> (values (integer-in -32768 32767) (integer-in -32768
;     32767) (integer-in -32768 32767) (integer-in -32768 32767))
;   Produces four voice samples, moving to the next tune at completion and wrapping the playlist.
(define (mod-playlist-next-frame! playlist)
  (define scores (mod-playlist-scores playlist))
  (define count (vector-length scores))
  (let next ([remaining count])
    (define player (mod-playlist-player playlist))
    (cond
      [(not player) (values 0 0 0 0)]
      [else
       (define-values (c0 c1 c2 c3) (mod-next-frame! player))
       (cond
         [(not (mod-player-finished? player)) (values c0 c1 c2 c3)]
         [(zero? remaining)
          ;; Every new pass stopped on its first row.
          (set-mod-playlist-player! playlist #f)
          (values 0 0 0 0)]
         [else
          (define index (modulo (add1 (mod-playlist-index playlist)) count))
          (set-mod-playlist-completed-frames! playlist (mod-playlist-frame playlist))
          (set-mod-playlist-index! playlist index)
          (set-mod-playlist-player! playlist
                                    (make-mod-player (vector-ref scores index) #:loop? #f))
          ;; Start the next tune at this output frame, including mid-block.
          (next (sub1 remaining))])])))
