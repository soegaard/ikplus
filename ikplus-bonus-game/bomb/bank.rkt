#lang racket/base

(require json racket/file racket/runtime-path)

(provide load-bomb-bank bomb-bank? bomb-bytes bomb-u8 bomb-s16
         bomb-body bomb-kick-strip bomb-fuse bomb-fragment)

(define-runtime-path default-directory "../assets/bomb")
(struct bomb-bank (segments) #:transparent)

(define (hex-digest data)
  (define digits "0123456789abcdef")
  (list->string
   (for*/list ([b (in-bytes (sha256-bytes data))]
               [n (in-list (list (arithmetic-shift b -4) (bitwise-and b 15)))])
     (string-ref digits n))))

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
                                            (string->symbol (format "fragment-~a-~a" kind phase)))) 144)))
    (error 'load-bomb-bank "incomplete bomb asset bank"))
  (bomb-bank segments))

(define (bomb-bytes bank name) (hash-ref (bomb-bank-segments bank) name))
(define (bomb-u8 bank name index) (bytes-ref (bomb-bytes bank name) index))
(define (bomb-s16 bank name index)
  (define b (bomb-bytes bank name))
  (define raw (+ (arithmetic-shift (bytes-ref b index) 8) (bytes-ref b (add1 index))))
  (if (>= raw #x8000) (- raw #x10000) raw))
(define (bomb-body bank) (bomb-bytes bank 'body))
(define (bomb-kick-strip bank) (bomb-bytes bank 'kick-strip))
(define (bomb-fuse bank phase)
  (bomb-bytes bank (string->symbol (format "fuse-~a" (min 35 (bitwise-and phase 63))))))
(define (bomb-fragment bank kind phase)
  (bomb-bytes bank (string->symbol (format "fragment-~a-~a" (bitwise-and kind 3)
                                      (bitwise-and phase 7)))))
