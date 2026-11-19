#lang racket/base

;;; Bomb Bonus / Original Tables and Artwork

;; Loads the packaged bomb-specific data separately from the shared fighter bank. Manifest schema,
;; file/segment digests, layout and required lengths are checked before the turn can use the assets.
;;
;; A bomb-bank maps segment names to immutable byte strings. Table access uses offsets within those
;; segments; signed words are big-endian. Decoded artwork includes the 16-by-10 monochrome bomb body,
;; a kick-contact strip, fuse frames and four fragment designs with spin phases.
;;
;; load-bomb-bank validates and constructs the bank. bomb-bytes, bomb-u8 and bomb-s16 expose table
;; data. bomb-body and bomb-kick-strip supply fixed masks, while bomb-fuse and bomb-fragment select
;; animation artwork with the original phase masking/clamping rules.

(require json racket/file racket/runtime-path)

(provide load-bomb-bank bomb-bank? bomb-bytes bomb-u8 bomb-s16
         bomb-body bomb-kick-strip bomb-fuse bomb-fragment)

; default-directory : path?
;   Packaged bomb manifest and binary asset bank.
(define-runtime-path default-directory "../../assets/bomb")
(struct bomb-bank (segments) #:transparent)
;; segments : hash?
;;   Immutable asset byte strings indexed by names from the validated bomb manifest.

; hex-digest : bytes? -> string?
;   Encodes a byte string's SHA-256 digest as lowercase hexadecimal text.
(define (hex-digest data)
  (define digits "0123456789abcdef")
  (list->string
   (for*/list ([b (in-bytes (sha256-bytes data))]
               [n (in-list (list (arithmetic-shift b -4) (bitwise-and b 15)))])
     (string-ref digits n))))

; load-bomb-bank : [path-string?] -> bomb-bank?
;   Loads bomb assets after validating schema, whole-file and segment hashes, layout and required
;   sizes.
(define (load-bomb-bank [directory default-directory])
  (define manifest (call-with-input-file (build-path directory "manifest.json") read-json))
  (define blob (file->bytes (build-path directory "data.bin")))
  (unless (and (equal? (hash-ref manifest 'schema #f) "ikplus.retail-bomb.v1")
               (equal? (hex-digest blob) (hash-ref manifest 'blob_sha256 #f)))
    (error 'load-bomb-bank "invalid bomb asset bank"))
  (define end 0)
  (define segments
    (for/fold ([parts (hash)]) ([row (in-list (hash-ref manifest 'segments))])
      (define start (hash-ref row 'offset))
      (define stop (+ start (hash-ref row 'length)))
      (define name (string->symbol (hash-ref row 'name)))
      (unless (and (= start end) (<= start stop (bytes-length blob))
                   (not (hash-has-key? parts name)))
        (error 'load-bomb-bank "invalid segment layout: ~a" name))
      (set! end stop)
      (define data (bytes->immutable-bytes (subbytes blob start stop)))
      (unless (equal? (hex-digest data) (hash-ref row 'sha256))
        (error 'load-bomb-bank "invalid segment hash: ~a" name))
      (hash-set parts name data)))
  (unless (= end (bytes-length blob))
    (error 'load-bomb-bank "trailing bomb asset data"))
  (unless (and (= (bytes-length (hash-ref segments 'BombFuseSpritePointers)) 156)
               (= (bytes-length (hash-ref segments 'body)) 160)
               (= (bytes-length (hash-ref segments 'kick-strip)) 16)
               (for*/and ([kind (in-range 4)] [phase (in-range 8)])
                 (= (bytes-length (hash-ref segments
                                            (string->symbol (format "fragment-~a-~a" kind
                                                                    phase)))) 144)))
    (error 'load-bomb-bank "incomplete bomb asset bank"))
  (bomb-bank segments))

; bomb-bytes : bomb-bank? symbol? -> bytes?
;   Retrieves a named immutable asset segment from the bomb bank.
(define (bomb-bytes bank name) (hash-ref (bomb-bank-segments bank) name))

; bomb-u8 : bomb-bank? symbol? exact-nonnegative-integer? -> byte?
;   Reads one unsigned byte at a segment-relative offset.
(define (bomb-u8 bank name index) (bytes-ref (bomb-bytes bank name) index))

; bomb-s16 : bomb-bank? symbol? exact-nonnegative-integer? -> (integer-in -32768 32767)
;   Reads a signed, big-endian 16-bit value at a segment-relative byte offset.
(define (bomb-s16 bank name index)
  (define b (bomb-bytes bank name))
  (define raw (+ (arithmetic-shift (bytes-ref b index) 8) (bytes-ref b (add1 index))))
  (if (>= raw #x8000) (- raw #x10000) raw))

; bomb-body : bomb-bank? -> bytes?
;   Returns the decoded 16-by-10-pixel monochrome bomb silhouette.
(define (bomb-body bank) (bomb-bytes bank 'body))

; bomb-kick-strip : bomb-bank? -> bytes?
;   Returns the 16-pixel strip used to mark the fighter's bomb-kicking contact area.
(define (bomb-kick-strip bank) (bomb-bytes bank 'kick-strip))

; bomb-fuse : bomb-bank? exact-integer? -> bytes?
;   Selects decoded fuse artwork using the phase's low six bits, clamped to frame 35.
(define (bomb-fuse bank phase)
  (bomb-bytes bank (string->symbol (format "fuse-~a" (min 35 (bitwise-and phase 63))))))

; bomb-fragment : bomb-bank? exact-integer? exact-integer? -> bytes?
;   Selects one of four fragment designs and eight spin frames using the low kind and phase bits.
(define (bomb-fragment bank kind phase)
  (bomb-bytes bank (string->symbol (format "fragment-~a-~a" (bitwise-and kind 3)
                                           (bitwise-and phase 7)))))
