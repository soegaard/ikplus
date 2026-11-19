#lang racket/base

;;; Audio / Original IK+ Score Interpreter

;; Reconstructs the original music service, translating score commands and instrument evolution into
;; Paula-style register writes. It does not render PCM or own an output device; the mixer supplies
;; the 50 Hz service clock and register sink.
;;
;; music-player holds four mutable 62-byte channel records in the Amiga layout, plus enable, volume
;; and timing controls. Fields contain big-endian pointers, periods, counters and envelope/pitch
;; state. The interpreter advances pattern lists and command streams, applies pitch/envelope changes
;; and programs note starts while retaining the original word arithmetic. A borrowed-channel option
;; exposes the original fourth-channel effect-sharing behavior through dummy register writes; normal
;; game mixing uses an independent effect voice.
;;
;; make-music-player copies initial channel records from a music-bank. music-service! advances one
;; service and sends channel/register/value triples to its sink. Enable and volume-scale setters
;; configure playback; music-player-state-bytes returns a copy for reference-trace comparisons.

(require "music-bank.rkt")

(provide make-music-player music-service! music-player-state-bytes
         music-player-enabled? music-player-set-enabled! music-player-set-volume-scale!)

(struct music-player (bank states [enabled? #:mutable] [volume-scale #:mutable]
                           [timing-adjustment #:mutable] [skip #:mutable]) #:transparent)
;; bank : music-bank?
;;   Addressed score, instrument and sample data used by the original sequencer.
;; states : (vectorof bytes?)
;;   Four 62-byte channel-state records in the original Amiga layout.
;; enabled? : boolean?
;;   Whether the sequencer advances and emits register writes.
;; volume-scale : exact-integer?
;;   Integer multiplier used when converting score volumes to Paula register values.
;; timing-adjustment : exact-integer?
;;   Zero for the normal service rate; a nonzero value enables periodic service skipping.
;; skip : exact-integer?
;;   Byte counter used by the timing-adjustment service-skipping rule.

; u16 : exact-integer? -> (integer-in 0 #xffff)
;   Wraps an integer to its low sixteen bits, matching unsigned word arithmetic.
(define (u16 n) (bitwise-and n #xffff))

; read-word : bytes? exact-nonnegative-integer? -> (integer-in 0 #xffff)
;   Reads an unsigned big-endian sixteen-bit field from a channel-state byte string.
(define (read-word s offset) (integer-bytes->integer s #f #t offset (+ offset 2)))

; read-long : bytes? exact-nonnegative-integer? -> (integer-in 0 #xffffffff)
;   Reads an unsigned big-endian thirty-two-bit field from a channel-state byte string.
(define (read-long s offset) (integer-bytes->integer s #f #t offset (+ offset 4)))

; put-word! : bytes? exact-nonnegative-integer? exact-integer? -> bytes?
;   Stores the low sixteen bits in big-endian order in a channel-state byte string.
(define (put-word! s offset value)
  (integer->integer-bytes (u16 value) 2 #f #t s offset))

; put-long! : bytes? exact-nonnegative-integer? (integer-in 0 #xffffffff) -> bytes?
;   Stores an unsigned thirty-two-bit field in big-endian order in a channel-state byte string.
(define (put-long! s offset value)
  (integer->integer-bytes value 4 #f #t s offset))

; make-music-player : music-bank? -> music-player?
;   Copies the four original 62-byte channel records and enables the sequencer at full volume scale.
(define (make-music-player bank)
  (music-player bank
                (for/vector ([voice (in-range 4)])
                  (define state (make-bytes 62))
                  (for ([i (in-range 62)])
                    (bytes-set! state i (music-byte bank (+ #xD5D4 (* voice 62) i))))
                  state)
                #t 15 0 0))

; music-player-state-bytes : music-player? (integer-in 0 3) -> bytes?
;   Returns a copy of one channel's state bytes for inspection without exposing mutable playback
;   state.
(define (music-player-state-bytes player voice)
  (bytes-copy (vector-ref (music-player-states player) voice)))

; music-player-set-enabled! : music-player? boolean? -> void?
;   Sets whether the sequencer advances and emits Paula register writes.
(define (music-player-set-enabled! player value)
  (set-music-player-enabled?! player value))

; music-player-set-volume-scale! : music-player? (integer-in 0 15) -> void?
;   Changes the sequencer's global volume multiplier used when programming voice volumes.
(define (music-player-set-volume-scale! player value)
  (set-music-player-volume-scale! player value))

;; The sink accepts a channel, register symbol and value. Borrowed AUD3
;; register writes are sent with a 'dummy- prefix; its DMA bits are omitted.

; music-service! : music-player? (-> (integer-in 0 3) symbol? exact-nonnegative-integer? any/c)
;     [#:borrowed-3? boolean?] -> void?
;   The sink accepts a channel, register symbol and value.
(define (music-service! player sink #:borrowed-3? [borrowed? #f])
  (define skip?
    (and (not (zero? (music-player-timing-adjustment player)))
         (let ([next (bitwise-and (add1 (music-player-skip player)) #xff)])
           (if (and (< next 128) (>= next 6))
               (begin (set-music-player-skip! player 0) #t)
               (begin (set-music-player-skip! player next) #f)))))
  (when (and (not skip?) (music-player-enabled? player))
    (for ([voice (in-range 4)])
      (define bank (music-player-bank player))
      (define states (music-player-states player))
      (define state (vector-ref states voice))
      (define dummy? (and borrowed? (= voice 3)))
      (define (emit kind value)
        (sink voice (if dummy? (case kind
                                 [(address) 'dummy-address]
                                 [(length) 'dummy-length]
                                 [(period) 'dummy-period]
                                 [(volume) 'dummy-volume]
                                 [else kind]) kind) value))
      (define (envelope!)
        (define cursor (read-long state 18))
        (define next (music-word bank cursor))
        (define value (if (= next 255) (music-word bank (- cursor 2)) next))
        (unless (= next 255) (put-long! state 18 (+ cursor 2)))
        (emit 'volume (bitwise-and (arithmetic-shift
                                    (bitwise-and (* value (music-player-volume-scale
                                                           player)) #xffff)
                                    -4) #x7f)))
      (define (pitch-and-envelope!)
        (define period (read-word state 6))
        (define changed? #f)
        (define mode (read-word state 8))
        (when (positive? mode)
          (define delay (read-word state 14))
          (if (positive? delay)
              (put-word! state 14 (sub1 delay))
              (let* ([step (read-word state 10)]
                     [limit (read-word state 12)]
                     [candidate (u16 ((if (= mode 1) + -) period step))])
                (set! changed? #t)
                (if (if (= mode 1) (<= candidate limit) (> candidate limit))
                    (set! period candidate)
                    (begin (set! period limit) (put-word! state 8 0))))))
        (define phase (read-word state 16))
        (when (positive? phase)
          (define countdown (read-word state 50))
          (if (positive? countdown)
              (put-word! state 50 (sub1 countdown))
              (begin
                (put-word! state 50 (read-word state 52))
                (set! changed? #t)
                (set! period (u16 ((if (< phase 3) - +)
                                   period (read-word state (if (< phase 3) 56 54)))))
                (let ([next (u16 (add1 phase))])
                  (put-word! state 16 (if (= next 5) 1 next))))))
        (when changed? (put-word! state 6 period) (emit 'period period))
        (envelope!))
      (when (zero? (read-word state 0))
        (define duration (read-word state 2))
        (cond
          [(zero? duration)
           (let loop ([cursor (read-long state 22)] [fuel 512])
             (unless (positive? fuel) (error 'music-service! "music command chain too long"))
             (define event (music-word bank cursor))
             (define next (+ cursor 2))
             (if (> event 100)
                 (begin
                   (put-word! state 6 event)
                   (emit 'period event)
                   (put-word! state 2 (sub1 (music-word bank next)))
                   (put-long! state 22 (+ next 2))
                   (put-long! state 18 (read-long state 34))
                   (put-word! state 60 (if (= voice 3) 0
                                           (read-word (vector-ref states (add1 voice)) 0)))
                   (when (positive? (read-word state 16)) (put-word! state 16 1))
                   (if (zero? (read-word state 4))
                       (unless dummy? (emit 'dma-on 1))
                       (begin
                         (put-word! state 4 3)
                         (emit 'address (read-long state 38))
                         (emit 'length (read-word state 42))
                         (unless dummy? (emit 'dma-on 1))))
                   (envelope!))
                 (case event
                   [(0) (void)]
                   [(4)
                    (define desc (music-long bank next))
                    (define mode (music-word bank desc))
                    (put-word! state 4 mode)
                    (if (zero? mode)
                        (begin (emit 'address (music-long bank (+ desc 2)))
                               (emit 'length (music-word bank (+ desc 6))))
                        (begin
                          (put-long! state 38 (music-long bank (+ desc 2)))
                          (put-word! state 42 (music-word bank (+ desc 6)))
                          (put-long! state 44 (music-long bank (+ desc 8)))
                          (put-word! state 48 (music-word bank (+ desc 12)))))
                    (loop (+ next 4) (sub1 fuel))]
                   [(8)
                    (define pointer (read-long state 26))
                    (define list-pointer (if (zero? (music-long bank pointer))
                                             (read-long state 30) pointer))
                    (put-long! state 26 (+ list-pointer 4))
                    (loop (music-long bank list-pointer) (sub1 fuel))]
                   [(12)
                    (put-long! state 34 (music-long bank next))
                    (loop (+ next 4) (sub1 fuel))]
                   [(16)
                    (for ([offset (in-list '(8 10 12 14))] [pos (in-range next (+ next 8) 2)])
                      (put-word! state offset (music-word bank pos)))
                    (loop (+ next 8) (sub1 fuel))]
                   [(20)
                    (put-word! state 16 1)
                    (for ([offset (in-list '(50 52 54 56 58 60))]
                          [pos (in-range next (+ next 12) 2)])
                      (put-word! state offset (music-word bank pos)))
                    (loop (+ next 12) (sub1 fuel))]
                   [(24) (put-word! state 8 0) (loop next (sub1 fuel))]
                   [(28) (put-word! state 16 0) (loop next (sub1 fuel))]
                   [(32)
                    (put-word! state 2 (sub1 (music-word bank next)))
                    (put-long! state 22 (+ next 2))
                    (put-long! state 18 (read-long state 34))
                    (put-word! state 60 (if (= voice 3) 0
                                            (read-word (vector-ref states (add1 voice)) 0)))
                    (emit 'volume 0)
                    (put-long! state 18 #xD4C2)]
                   [(36 40) (loop next (sub1 fuel))]
                   [else (error 'music-service! "unknown command $~x at $~x" event cursor)])))]
          [(= duration 1)
           (unless (or (zero? (read-word state 4)) dummy?) (emit 'dma-off 0))
           (put-word! state 2 0)
           (pitch-and-envelope!)]
          [else
           (when (= (read-word state 4) 3)
             (emit 'address (read-long state 44))
             (emit 'length (read-word state 48))
             (put-word! state 4 1))
           (put-word! state 2 (sub1 duration))
           (pitch-and-envelope!)])))))
