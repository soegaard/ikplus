#lang racket/base

;;; Fight / Original Asset Bank

;; Loads the extracted Amiga fighter artwork and lookup tables into the representations used by
;; simulation and drawing. This is the boundary between packaged files and the fight model; other
;; fight modules query the bank instead of decoding assets themselves.
;;
;; Named segments pair immutable byte strings with their original Amiga base addresses. pose-data
;; contains availability metadata and an 80-by-96 row-major palette-index canvas; sprite-data adds
;; dimensions for auxiliary artwork. The bank also retains the shadow-filter widths. Loading checks
;; the source-image identity, asset hashes and segment layout before exposing them.
;;
;; load-fight-bank constructs a validated bank. bank-u8 and bank-u16 read bytes and big-endian words
;; using original addresses, while bank-bytes returns a whole segment. bank-pose, bank-sprites and
;; bank-shadow-filter-widths supply decoded presentation data. Address translation keeps the
;; reconstructed routines' table references recognizable.

(require json racket/file racket/runtime-path)

(provide load-fight-bank bank-bytes bank-u8 bank-u16
         bank-pose bank-sprites bank-shadow-filter-widths
         (struct-out pose-data) (struct-out sprite-data))

; default-directory : path?
;   Packaged manifest and binary bank for original fighter poses, scripts and tables.
(define-runtime-path default-directory "../assets/fight")

; reference-image : string?
;   SHA-256 identity of the original Amiga image from which the packaged fight assets were extracted.
(define reference-image "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d")

(struct fight-bank (segments poses sprites shadow-filter-widths) #:transparent)
;; segments : (hash/c symbol? segment?)
;;   Named original byte tables paired with their Amiga base addresses.
;; poses : (vectorof pose-data?)
;;   The 96 decoded body-pose records, including empty and null-pointer entries.
;; sprites : (hash/c symbol? sprite-data?)
;;   Named auxiliary sprites with dimensions and decoded palette-index pixels.
;; shadow-filter-widths : (listof (listof exact-nonnegative-integer?))
;;   Extracted filter widths used when projecting fighter masks into floor shadows.
(struct segment (address bytes) #:transparent)
;; address : exact-nonnegative-integer?
;;   Original Amiga base address used to translate table lookups into byte offsets.
;; bytes : bytes?
;;   Immutable bytes extracted from the original memory range.
(struct pose-data (state pixels bounds) #:transparent)
;; state : symbol?
;;   Original pose availability: drawn, empty_list or zero_pointer.
;; pixels : bytes?
;;   Row-major palette indices for an 80-by-96-pixel body canvas.
;; bounds : (or/c 'null (listof exact-nonnegative-integer?))
;;   Extracted occupied-pixel bounds from the pose manifest, or its empty-pose value.
(struct sprite-data (width height pixels) #:transparent)
;; width : exact-nonnegative-integer?
;;   Number of pixels per row in the decoded auxiliary sprite.
;; height : exact-nonnegative-integer?
;;   Number of rows in the decoded auxiliary sprite.
;; pixels : bytes?
;;   Row-major palette-index bytes, one byte per sprite pixel.

; digest-hex : bytes? -> string?
;   Encodes a byte string's SHA-256 digest as lowercase hexadecimal text.
(define (digest-hex data)
  (define digits "0123456789abcdef")
  (list->string
   (for*/list ([b (in-bytes (sha256-bytes data))]
               [n (in-list (list (arithmetic-shift b -4) (bitwise-and b 15)))])
     (string-ref digits n))))

; validate : any/c string? any/c ... -> void?
;   Raises a load-fight-bank error with the supplied explanation when an asset check fails.
(define (validate ok? message . args)
  (unless ok? (apply error 'load-fight-bank message args)))

; load-fight-bank : [path-string?] -> fight-bank?
;   Validates the reference image, hashes and segment layout, then loads original tables, body poses
;   and auxiliary sprites.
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

; bank-bytes : fight-bank? symbol? -> bytes?
;   Returns the immutable bytes of a named original asset segment.
(define (bank-bytes bank key)
  (segment-bytes (hash-ref (fight-bank-segments bank) key)))

; bank-u8 : fight-bank? symbol? exact-nonnegative-integer? -> byte?
;   Reads one unsigned table byte using its original Amiga address.
(define (bank-u8 bank key address)
  (define s (hash-ref (fight-bank-segments bank) key))
  (bytes-ref (segment-bytes s) (- address (segment-address s))))

; bank-u16 : fight-bank? symbol? exact-nonnegative-integer? -> (integer-in 0 #xffff)
;   Reads an unsigned big-endian word using its original Amiga address.
(define (bank-u16 bank key address)
  (+ (arithmetic-shift (bank-u8 bank key address) 8) (bank-u8 bank key (add1 address))))

; bank-pose : fight-bank? (integer-in 0 95) -> pose-data?
;   Returns a decoded body pose by ID, rejecting IDs outside the packaged pose table.
(define (bank-pose bank index)
  (unless (< -1 index (vector-length (fight-bank-poses bank)))
    (error 'fighter-pose "unsupported Amiga pose $~x" index))
  (vector-ref (fight-bank-poses bank) index))

; bank-sprites : (-> fight-bank? (hash/c symbol? sprite-data?))
;   Public accessor for the hash of named auxiliary sprite records.
(define bank-sprites fight-bank-sprites)

; bank-shadow-filter-widths : (-> fight-bank? (listof (listof exact-nonnegative-integer?)))
;   Public accessor for the extracted fighter-shadow filter widths.
(define bank-shadow-filter-widths fight-bank-shadow-filter-widths)
