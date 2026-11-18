#lang racket/base

;;; Fight / Bank
;; Original fighter art, move tables and addressed data access.

(require json racket/file racket/runtime-path)

(provide load-fight-bank bank-bytes bank-u8 bank-u16
         bank-pose bank-sprites bank-shadow-filter-widths
         (struct-out pose-data) (struct-out sprite-data))

; default-directory : path?
;   Anchors the default directory to this module, independent of the process working directory.
(define-runtime-path default-directory "../assets/fight")

; reference-image : string?
;   Holds reference image for the operations in this module.
(define reference-image "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d")

(struct fight-bank (segments poses sprites shadow-filter-widths) #:transparent)
;; segments : (hash/c symbol? segment?)
;;   Segments retained by the fight bank record.
;; poses : (vectorof pose-data?)
;;   Poses retained by the fight bank record.
;; sprites : (hash/c symbol? sprite-data?)
;;   Sprites retained by the fight bank record.
;; shadow-filter-widths : (listof (listof exact-nonnegative-integer?))
;;   Shadow filter widths retained by the fight bank record.
(struct segment (address bytes) #:transparent)
;; address : exact-nonnegative-integer?
;;   Address retained by the segment record.
;; bytes : bytes?
;;   Bytes retained by the segment record.
(struct pose-data (state pixels bounds) #:transparent)
;; state : symbol?
;;   State retained by the pose data record.
;; pixels : bytes?
;;   Pixels retained by the pose data record.
;; bounds : (or/c 'null (listof exact-nonnegative-integer?))
;;   Bounds retained by the pose data record.
(struct sprite-data (width height pixels) #:transparent)
;; width : exact-nonnegative-integer?
;;   Width in the coordinate system of this record’s producer.
;; height : exact-nonnegative-integer?
;;   Height in the coordinate system of this record’s producer.
;; pixels : bytes?
;;   Pixels retained by the sprite data record.

; digest-hex : any/c -> any/c
;   Returns digest hex for the supplied state or lookup arguments.
(define (digest-hex data)
  (define digits "0123456789abcdef")
  (list->string
   (for*/list ([b (in-bytes (sha256-bytes data))]
               [n (in-list (list (arithmetic-shift b -4) (bitwise-and b 15)))])
     (string-ref digits n))))

; validate : any/c ... -> any/c
;   Holds validate for the operations in this module.
(define (validate ok? message . args)
  (unless ok? (apply error 'load-fight-bank message args)))

; load-fight-bank : [any/c] -> fight-bank?
;   Loads fight bank for the supplied arguments.
(define (load-fight-bank [directory default-directory])
  (define manifest (call-with-input-file (build-path directory "manifest.json") read-json))
  (define blob (file->bytes (build-path directory "data.bin")))
  (validate (equal? (hash-ref manifest 'schema) "ikplus.retail-fight.v1")
            "unsupported fight asset format")
  (validate (equal? (hash-ref manifest 'reference_image_sha256) reference-image)
            "unexpected Amiga reference image")
  (validate (equal? (digest-hex blob) (hash-ref manifest 'blob_sha256))
            "fight data.bin does not match its manifest")
  (define end 0)
  (define segments
    (for/fold ([parts (hash)]) ([row (in-list (hash-ref manifest 'segments))])
      (define start (hash-ref row 'offset))
      (define name (string->symbol (hash-ref row 'name)))
      (define stop (+ start (hash-ref row 'length)))
      (validate (and (= start end) (<= start stop (bytes-length blob))
                     (not (hash-has-key? parts name)))
                "bad segment layout for ~a" name)
      (set! end stop)
      (define bytes (bytes->immutable-bytes (subbytes blob start stop)))
      (validate (equal? (digest-hex bytes) (hash-ref row 'sha256))
                "bad segment hash for ~a" name)
      (hash-set parts name (segment (hash-ref row 'address) bytes))))
  (validate (= end (bytes-length blob)) "trailing bytes in fight asset bank")
  (define bodies (segment-bytes (hash-ref segments 'bodies)))
  (define poses
    (vector->immutable-vector
     (for/vector ([row (in-list (hash-ref manifest 'poses))] [id (in-naturals)])
       (define start (hash-ref row 'offset))
       (define length (hash-ref row 'length))
       (define state (string->symbol (hash-ref row 'state)))
       (validate (and (= id (hash-ref row 'id)) (= start (* id 80 96))
                      (= length (* 80 96)) (<= (+ start length) (bytes-length bodies))
                      (memq state '(drawn empty_list zero_pointer)))
                 "bad record for pose ~a" id)
       (define pixels (bytes->immutable-bytes (subbytes bodies start (+ start length))))
       (validate (equal? (digest-hex pixels) (hash-ref row 'sha256))
                 "bad raster hash for pose ~a" id)
       (pose-data state pixels (hash-ref row 'bounds)))))
  (validate (and (= (vector-length poses) 96)
                 (= (for/sum ([p (in-vector poses)] #:when (eq? (pose-data-state p) 'drawn)) 1)
                    85))
            "unexpected fighter pose count")
  (define sprites
    (for/hash ([row (in-list (hash-ref manifest 'sprites))])
      (define name (string->symbol (hash-ref row 'name)))
      (define width (hash-ref row 'width))
      (define height (hash-ref row 'height))
      (define pixels (segment-bytes (hash-ref segments name)))
      (validate (= (* width height) (bytes-length pixels)) "bad sprite bounds for ~a" name)
      (values name (sprite-data width height pixels))))
  (fight-bank (hash-remove segments 'bodies) poses sprites
              (hash-ref manifest 'shadow_filter_widths)))

; bank-bytes : any/c any/c -> any/c
;   Returns bank bytes for the supplied state or lookup arguments.
(define (bank-bytes bank key)
  (segment-bytes (hash-ref (fight-bank-segments bank) key)))

; bank-u8 : any/c any/c any/c -> byte?
;   Returns bank u8 for the supplied state or lookup arguments.
(define (bank-u8 bank key address)
  (define s (hash-ref (fight-bank-segments bank) key))
  (bytes-ref (segment-bytes s) (- address (segment-address s))))

; bank-u16 : any/c any/c any/c -> number?
;   Returns bank u16 for the supplied state or lookup arguments.
(define (bank-u16 bank key address)
  (+ (arithmetic-shift (bank-u8 bank key address) 8) (bank-u8 bank key (add1 address))))

; bank-pose : any/c any/c -> any/c
;   Returns bank pose for the supplied state or lookup arguments.
(define (bank-pose bank index)
  (unless (< -1 index (vector-length (fight-bank-poses bank)))
    (error 'fighter-pose "unsupported Amiga pose $~x" index))
  (vector-ref (fight-bank-poses bank) index))

; bank-sprites : any/c
;   Holds bank sprites for the operations in this module.
(define bank-sprites fight-bank-sprites)

; bank-shadow-filter-widths : any/c
;   Holds bank shadow filter widths for the operations in this module.
(define bank-shadow-filter-widths fight-bank-shadow-filter-widths)
