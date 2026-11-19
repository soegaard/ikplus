#lang racket/base

;;; Audio / Addressed Original Music Data

;; Loads the original IK+ score, instrument descriptors and samples into an address space usable by
;; the reconstructed sequencer. Preserving original addresses makes pointer-based score and
;; instrument operations directly comparable with the Amiga source.
;;
;; music-bank contains a vector indexed by byte address, with #f for unmapped locations. Loading
;; verifies the manifest hashes, segment coverage, pattern lists and sample descriptors before
;; constructing that memory. An unmapped byte is an error rather than implicit silence, so bad
;; pointers are detected close to their use.
;;
;; load-music-bank creates the validated bank. music-byte reads one mapped byte; music-word and
;; music-long assemble unsigned big-endian 16-bit and 32-bit values. The structure interface also
;; supports small synthetic banks for voice tests and decoded MOD samples.

(require json racket/file racket/runtime-path)

(provide (struct-out music-bank) load-music-bank music-byte music-word music-long)

; music-assets : path?
;   Packaged original IK+ score, instruments and addressed sample data.
(define-runtime-path music-assets "../assets/music")
(struct music-bank (memory) #:transparent)
;; memory : (vectorof (or/c #f byte?))
;;   Address-indexed sample/score bytes; #f marks an unmapped address.

; hex : bytes? -> string?
;   Encodes bytes as lowercase hexadecimal for comparison with manifest digests.
(define (hex bs)
  (define digits "0123456789abcdef")
  (list->string
   (for*/list ([b (in-bytes bs)] [v (in-list (list (quotient b 16) (remainder b 16)))])
     (string-ref digits v))))

; load-music-bank : [path-string?] -> music-bank?
;   Validates manifest hashes, segment coverage, pattern lists and sample descriptors, then
;   reconstructs the original addressed music memory.
(define (load-music-bank [directory music-assets])
  (define manifest (call-with-input-file (build-path directory "manifest.json") read-json))
  (unless (= (hash-ref manifest 'schema_version 0) 1)
    (error 'load-music-bank "unsupported music manifest"))
  (define blob (file->bytes (build-path directory "music.bin")))
  (unless (equal? (hex (sha256-bytes blob)) (hash-ref manifest 'blob_sha256))
    (error 'load-music-bank "music blob hash differs"))
  (define memory (make-vector #x19000 #f))
  (define expected-offset 0)
  (for ([row (in-list (hash-ref manifest 'segments))])
    (define address (hash-ref row 'address))
    (define count (hash-ref row 'length))
    (define offset (hash-ref row 'offset))
    (unless (and (exact-nonnegative-integer? address)
                 (exact-positive-integer? count)
                 (exact-nonnegative-integer? offset)
                 (= offset expected-offset)
                 (<= (+ address count) (vector-length memory))
                 (<= (+ offset count) (bytes-length blob)))
      (error 'load-music-bank "music segment out of range"))
    (define data (subbytes blob offset (+ offset count)))
    (unless (equal? (hex (sha256-bytes data)) (hash-ref row 'sha256))
      (error 'load-music-bank "music segment hash differs: ~a" (hash-ref row 'role)))
    (for ([b (in-bytes data)] [i (in-naturals address)])
      (when (vector-ref memory i)
        (error 'load-music-bank "overlapping music bytes at $~x" i))
      (vector-set! memory i b))
    (set! expected-offset (+ offset count)))
  (unless (= expected-offset (bytes-length blob))
    (error 'load-music-bank "unmapped bytes in music blob"))
  (define bank (music-bank memory))
  (for ([row (in-list (hash-ref manifest 'pattern_lists))])
    (define start (hash-ref row 'address))
    (define count (hash-ref row 'pointer_count))
    (unless (and (exact-positive-integer? count) (> count 1))
      (error 'load-music-bank "invalid pattern pointer count"))
    (for ([index (in-range count)])
      (define pointer (music-long bank (+ start (* 4 index))))
      (unless (positive? pointer)
        (error 'load-music-bank "null pattern pointer before list terminator"))
      (music-word bank pointer))
    (unless (and (zero? (music-long bank (+ start (* 4 count))))
                 (= 1 (music-long bank (+ start (* 4 (+ count 1))))))
      (error 'load-music-bank "invalid pattern list terminator")))
  (for ([row (in-list (hash-ref manifest 'descriptors))])
    (define address (hash-ref row 'address))
    (define mode (hash-ref row 'mode))
    (unless (= mode (music-word bank address))
      (error 'load-music-bank "instrument mode differs at $~x" address))
    (for ([range (in-list (hash-ref row 'ranges))]
          [offset (in-list (if (zero? mode) '(2) '(2 8)))])
      (define start (hash-ref range 'address))
      (define size (hash-ref range 'requested_bytes))
      (unless (and (exact-positive-integer? size)
                   (= start (music-long bank (+ address offset)))
                   (= size (* 2 (music-word bank (+ address offset 4)))))
        (error 'load-music-bank "instrument sample range differs at $~x" address))
      (music-byte bank (bitwise-and start (bitwise-not 1)))
      (music-byte bank (+ start size -1))))
  bank)

; music-byte : music-bank? exact-nonnegative-integer? -> byte?
;   Reads one mapped music byte, rejecting out-of-range or unmapped addresses.
(define (music-byte bank address)
  (define memory (music-bank-memory bank))
  (unless (and (exact-integer? address) (<= 0 address) (< address (vector-length memory))
               (vector-ref memory address))
    (error 'music-byte "no music data at $~x" address))
  (vector-ref memory address))

; music-word : music-bank? exact-nonnegative-integer? -> (integer-in 0 #xffff)
;   Reads an unsigned big-endian sixteen-bit value from the reconstructed music memory.
(define (music-word bank address)
  (+ (* 256 (music-byte bank address)) (music-byte bank (+ address 1))))

; music-long : music-bank? exact-nonnegative-integer? -> (integer-in 0 #xffffffff)
;   Reads an unsigned big-endian thirty-two-bit value from the reconstructed music memory.
(define (music-long bank address)
  (+ (* 65536 (music-word bank address)) (music-word bank (+ address 2))))
