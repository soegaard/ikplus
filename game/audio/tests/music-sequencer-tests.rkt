#lang racket/base

;;; Audio / Amiga Sequencer Reference Replay

;; Compares the reconstructed music interpreter with the R66 runtime contracts for original channel
;; state and register writes. The fixture advances the packaged music bank through the reference
;; service sequence while a sink records per-voice operations.
;;
;; Expected cycle/path counts, write counts and final 62-byte channel records come from the
;; reconstruction data. State bytes are compared through deterministic hexadecimal representations,
;; while counters establish that the relevant interpreter paths were actually visited.
;;
;; Run with raco test. This validates the score interpreter independently of sample resampling,
;; stereo mixing and output-device timing, so a mismatch can be traced to command execution or
;; channel-state updates.

(require json rackunit racket/runtime-path "../music-bank.rkt" "../music-sequencer.rkt")

; contracts : path?
;   Reconstruction reference traces for original Amiga music register writes and channel state.
(define-runtime-path contracts
  "../../../amiga/ikplus-amiga-source-r66/docs/music-runtime-contracts.json")

(module+ test

  ; bank : music-bank?
  ;   Original addressed score and sample bank shared by the music test cases.
  (define bank (load-music-bank))

  ; player : music-player?
  ;   Original score sequencer advanced through the reference service trace.
  (define player (make-music-player bank))

  ; cycles : (listof jsexpr?)
  ;   Per-voice expected execution counts and final states from the reconstruction's runtime
  ;   contracts.
  (define cycles (hash-ref (hash-ref (call-with-input-file contracts read-json)
                                     'catalog_checks) 'cycles))

  ; paths : (vectorof (hash/c (or/c 'decode 'finish 'loop 'continue) exact-positive-integer?))
  ;   Per-voice counters recording which sequencer execution paths the replay visits.
  (define paths (for/vector ([_ (in-range 4)]) (make-hash)))

  ; writes : (vectorof (hash/c symbol? exact-positive-integer?))
  ;   Per-voice counters of emitted Paula register writes for comparison with the reference trace.
  (define writes (for/vector ([_ (in-range 4)]) (make-hash)))

  ; bump! : (hash/c any/c exact-nonnegative-integer?) any/c -> void?
  ;   Increments a hash counter, treating an absent key as zero.
  (define (bump! table key)
    (hash-set! table key (add1 (hash-ref table key 0))))

  ; hex : bytes? -> string?
  ;   Encodes bytes as lowercase hexadecimal for deterministic output comparisons.
  (define (hex bs)
    (define digits "0123456789abcdef")
    (list->string
     (for*/list ([b (in-bytes bs)] [v (in-list (list (quotient b 16) (remainder b 16)))])
       (string-ref digits v))))
  (for ([i (in-range 22849)])
    (for ([voice (in-range 4)])
      (define state (music-player-state-bytes player voice))
      (define duration (integer-bytes->integer state #f #t 2 4))
      (define mode (integer-bytes->integer state #f #t 4 6))
      (bump! (vector-ref paths voice)
             (cond [(zero? duration) 'decode]
                   [(= duration 1) 'finish]
                   [(= mode 3) 'loop]
                   [else 'continue])))
    (music-service! player
                    (lambda (voice register _value)
                      (bump! (vector-ref writes voice) register))))
  (for ([voice (in-range 4)])
    (check-equal? (hex (music-player-state-bytes player voice))
                  (hash-ref (list-ref cycles voice) 'final_state_hex))
    (define cycle (list-ref cycles voice))
    (for ([(path expected) (in-hash (hash-ref cycle 'path_counts))])
      (check-equal? (hash-ref (vector-ref paths voice) path 0) expected))
    (define required (hash-ref cycle 'write_counts))
    (define (count kind) (hash-ref required kind 0))
    (for ([register (in-list '(address length period volume dma-on dma-off))]
          [expected (in-list (list (+ (count 'attack_address)
                                      (count 'direct_descriptor_address)
                                      (count 'loop_address))
                                   (+ (count 'attack_length)
                                      (count 'direct_descriptor_length)
                                      (count 'loop_length))
                                   (+ (count 'note_period) (count 'pitch))
                                   (+ (count 'envelope) (count 'rest_zero))
                                   (count 'note_enable)
                                   (count 'duration_finish)))])
      (check-equal? (hash-ref (vector-ref writes voice) register 0) expected))))
