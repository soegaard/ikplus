#lang racket/base

;;; Audio / Tests / Music Sequencer Tests
;; Original score sequencing against R66 runtime reference contracts.

(require json rackunit racket/runtime-path "../music-bank.rkt" "../music-sequencer.rkt")

; contracts : path?
;   Anchors the contracts to this module, independent of the process working directory.
(define-runtime-path contracts
  "../../../amiga/ikplus-amiga-source-r66/docs/music-runtime-contracts.json")

(module+ test

  ; bank : any/c
  ;   Provides the bank fixture used by the checks below.
  (define bank (load-music-bank))

  ; player : any/c
  ;   Provides the player fixture used by the checks below.
  (define player (make-music-player bank))

  ; cycles : any/c
  ;   Provides the cycles fixture used by the checks below.
  (define cycles (hash-ref (hash-ref (call-with-input-file contracts read-json)
                                     'catalog_checks) 'cycles))

  ; paths : vector?
  ;   Provides the paths fixture used by the checks below.
  (define paths (for/vector ([_ (in-range 4)]) (make-hash)))

  ; writes : vector?
  ;   Provides the writes fixture used by the checks below.
  (define writes (for/vector ([_ (in-range 4)]) (make-hash)))

  ; bump! : any/c any/c -> any/c
  ;   Exercises bump using the explicit fixtures or arguments supplied by this check.
  (define (bump! table key)
    (hash-set! table key (add1 (hash-ref table key 0))))

  ; hex : any/c -> any/c
  ;   Exercises hex using the explicit fixtures or arguments supplied by this check.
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
