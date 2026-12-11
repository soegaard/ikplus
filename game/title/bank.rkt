#lang racket/base

;;; Title / Validated Original Artwork and Tables

;; Loads the original title assets and the fighter data needed for its miniature combat preview. The
;; runtime consumes this packaged bank rather than requiring the reconstructed source checkout.
;;
;; The bank maps source labels to immutable byte tables and caches selected big-endian word vectors
;; for palettes and scripts. Twenty-two replica records describe phase offsets, reflection, size and
;; planar destinations. Ninety-six body poses contain normal/mirrored lists of 16-pixel mask strips
;; with offsets in the original 160-byte row layout. A fingerprint identifies the validated binary
;; blob.
;;
;; load-title-bank verifies manifest layout, digests and expected table sizes, then decodes those
;; structures. title-bank-data and title-bank-words expose named tables; replica/pose/fingerprint
;; accessors supply preview composition and deterministic capture checks.

(require json racket/file racket/runtime-path
         "planar.rkt")

(provide load-title-bank title-bank? title-bank-data title-bank-words title-bank-fingerprint
         title-bank-replicas title-bank-poses
         (struct-out replica) (struct-out strip))

; default-assets : path?
;   Packaged title artwork, scripts, palettes and miniature-fighter tables.
(define-runtime-path default-assets "../assets/title")
(struct title-bank (tables words-table replicas poses fingerprint) #:transparent)
;; tables : (hash/c symbol? bytes?)
;;   Immutable extracted byte strings keyed by original title/fighter table name.
;; words-table : (hash/c symbol? (vectorof exact-nonnegative-integer?))
;;   Cached vectors of big-endian sixteen-bit entries for palettes and animation control tables.
;; replicas : (vectorof replica?)
;;   Twenty-two miniature-fighter placements decoded from the original title tables.
;; poses : (vectorof (cons/c (listof strip?) (listof strip?)))
;;   Pose-indexed pairs of normal and mirrored one-bit fighter strip lists.
;; fingerprint : string?
;;   SHA-256 digest of the validated title data blob, encoded as lowercase hexadecimal.
(struct replica (phase mirrored? height destination) #:transparent)
;; phase : exact-integer?
;;   Byte offset selecting this miniature's phase in the preview animation ring.
;; mirrored? : boolean?
;;   Selects the reflected miniature image when composing this replica.
;; height : exact-integer?
;;   Replica size in screen rows: twenty for the small copy or forty for the larger one.
;; destination : exact-integer?
;;   Byte offset in the row-interleaved four-plane title screen at which the replica is stamped.
(struct strip (offset rows) #:transparent)
;; offset : exact-integer?
;;   Offset of a sixteen-pixel mask column in the original fighter layout, using a 160-byte row
;;   stride.
;; rows : bytes?
;;   Consecutive big-endian sixteen-bit mask rows for one fighter strip.

; invalid : string? any/c ... -> none/c
;   Raises a title-bank loading error with a formatted asset-validation message.
(define (invalid format-string . args)
  (apply error 'load-title-bank format-string args))

; hex : bytes? -> string?
;   Encodes bytes as lowercase hexadecimal for asset digest comparisons.
(define (hex bs)
  (define digits "0123456789abcdef")
  (list->string
   (for*/list ([byte (in-bytes bs)] [shift (in-list '(4 0))])
     (string-ref digits (bitwise-and 15 (arithmetic-shift byte (- shift)))))))

; title-bank-data : title-bank? symbol? -> bytes?
;   Retrieves an extracted byte table by its original source label.
(define (title-bank-data bank name) (hash-ref (title-bank-tables bank) name))

; title-bank-words : title-bank? symbol? -> (vectorof (integer-in 0 #xffff))
;   Retrieves a predecoded sixteen-bit table by its original source label.
(define (title-bank-words bank name) (hash-ref (title-bank-words-table bank) name))
;; Symbols in this table follow the names in the R66 listing.

; palette-tables : (listof symbol?)
;   Source labels of the sixteen-color palettes required by title animation stages.
(define palette-tables
  '(TitleBlackPalette TitleParticleBasePalette TitleCurrentPalette
                      TitleParticleAccentPalette TitleParticleBlackTarget TitleLogoPalette1
                      TitleLogoPalette2
                      TitleLogoPalette3 TitlePreviewReadyPalette TitleRedCreditPalette
                      TitleHiddenCreditPalette
                      TitleIsolatedCreditPalette TitlePuzzlePalette))

; required-sizes : (listof (cons/c symbol? exact-positive-integer?))
;   Expected byte counts for every required title and preview table.
(define required-sizes
  (append (map (lambda (name) (cons name 32)) palette-tables)
          '((TitleArt . 32160) (TitleStageHandlers . 132)
                               (TitleWipeCopper . 340) (TitleParticleLatePalettes . 32)
                               (TitleParticleColorRamp . 68) (TitleParticleStartPatterns . 48)
                               (TitleParticleStartPatternPointers . 16)
                               (TitleParticleDirectionSetA . 16)
                               (TitleParticleDirectionSetB . 16) (TitleParticleBitMasks . 32)
                               (TitlePuzzleStrideChoices . 8) (TitlePuzzleTileMapA . 60)
                               (TitlePuzzleTileMapB . 60)
                               (TitlePuzzleMoveColumnsA . 28) (TitlePuzzleMoveRowsA . 28)
                               (TitlePuzzleMoveLengthsA . 28) (TitlePuzzleMoveDirectionsA . 28)
                               (TitlePuzzleMoveColumnsB . 30) (TitlePuzzleMoveRowsB . 30)
                               (TitlePuzzleMoveLengthsB . 30) (TitlePuzzleMoveDirectionsB . 30)
                               (TitleHelpColorLeadIn . 16) (TitleHelpColorStream . 324)
                               (TitleReplicaPhaseOffsets . 22) (TitleReplicaMirrorFlags . 22)
                               (TitleReplicaHeights . 22) (TitleReplicaDestinations . 88)
                               (FighterStart . 6) (FighterOpponents . 6) (FighterEdgeSpans . 80)
                               (FighterMoveStreams . #x312) (FighterAI . #x185))))

; word-tables : (listof symbol?)
;   Source tables decoded once into sixteen-bit vectors for repeated animation lookup.
(define word-tables
  (append palette-tables
          '(TitleParticleLatePalettes TitleParticleColorRamp TitleParticleDirectionSetA
                                      TitleParticleDirectionSetB TitleParticleBitMasks
                                      TitlePuzzleStrideChoices
                                      TitlePuzzleMoveColumnsA TitlePuzzleMoveRowsA
                                      TitlePuzzleMoveLengthsA
                                      TitlePuzzleMoveDirectionsA TitlePuzzleMoveColumnsB
                                      TitlePuzzleMoveRowsB
                                      TitlePuzzleMoveLengthsB TitlePuzzleMoveDirectionsB
                                      TitleHelpColorLeadIn
                                      TitleHelpColorStream)))

; load-strips : bytes? exact-nonnegative-integer? exact-nonnegative-integer? -> (cons/c (listof
;     strip?) (listof strip?))
;   Validates packed fighter strips and builds normal and horizontally mirrored mask lists.
(define (load-strips data start end)
  (let loop ([cursor start] [normal '()] [mirrored '()])
    (cond
      [(= cursor end) (cons (reverse normal) (reverse mirrored))]
      [else
       (unless (<= (+ cursor 4) end) (invalid "truncated fighter strip"))
       (define offset (be16 data cursor))
       (define rows (be16 data (+ cursor 2)))
       (define y (quotient offset 160))
       (define x (remainder offset 160))
       (define first (+ cursor 4))
       (define after (+ first (* 2 rows)))
       (unless (and (<= 1 rows 127) (<= (+ y rows) 96) (<= 0 x 8)
                    (even? x) (<= after end))
         (invalid "fighter strip out of bounds"))
       (define reflection (make-bytes (* 2 rows)))
       (for ([i (in-range 0 (* 2 rows) 2)])
         (be16-set! reflection i (reverse-word (be16 data (+ first i)))))
       (loop after (cons (strip offset (subbytes data first after)) normal)
             (cons (strip (+ (* y 160) (- 8 x)) reflection) mirrored))])))

; load-title-bank : [path-string?] -> title-bank?
;   Verifies manifest layout, hashes and table sizes, then decodes palettes, miniature placements and
;   all ninety-six fighter masks.
(define (load-title-bank [directory default-assets])
  (define manifest (call-with-input-file (build-path directory "manifest.json") read-json))
  (unless (and (equal? (hash-ref manifest 'schema #f) "ikplus.retail-title.v1")
               (equal? (hash-ref manifest 'layout #f) "320x200-row-interleaved-planar4"))
    (invalid "unsupported title manifest"))
  (define blob (file->bytes (build-path directory "data.bin")))
  (define fingerprint (hex (sha256-bytes blob)))
  (unless (equal? fingerprint (hash-ref manifest 'blob_sha256))
    (invalid "title data hash differs"))
  (define next 0)
  (define tables
    (for/hasheq ([row (in-list (hash-ref manifest 'segments))])
      (define name (hash-ref row 'name))
      (define offset (hash-ref row 'offset))
      (define size (hash-ref row 'length))
      (define address (hash-ref row 'address))
      (unless (and (exact-nonnegative-integer? offset) (= offset next)
                   (exact-positive-integer? size) (<= (+ offset size) (bytes-length blob))
                   (exact-nonnegative-integer? address))
        (invalid "segment bounds differ for ~a" name))
      (set! next (+ offset size))
      (define data (subbytes blob offset next))
      (unless (equal? (hex (sha256-bytes data)) (hash-ref row 'sha256))
        (invalid "segment hash differs for ~a" name))
      (values (string->symbol name) (bytes->immutable-bytes data))))
  (unless (and (= next (bytes-length blob))
               (= (hash-count tables) (length (hash-ref manifest 'segments))))
    (invalid "unmapped or duplicate title data"))
  (for ([entry (in-list required-sizes)])
    (unless (= (bytes-length (hash-ref tables (car entry) #"")) (cdr entry))
      (invalid "missing or incorrectly sized table ~a" (car entry))))
  (define words
    (for/hasheq ([name (in-list word-tables)])
      (define data (hash-ref tables name))
      (values name (vector->immutable-vector
                    (for/vector ([i (in-range 0 (bytes-length data) 2)]) (be16 data i))))))
  (define replica-rows (hash-ref manifest 'replicas))
  (unless (= (length replica-rows) 22) (invalid "expected 22 replica entries"))
  (define replicas
    (for/vector ([row (in-list replica-rows)] [i (in-naturals)])
      (define address (- (be32 (hash-ref tables 'TitleReplicaDestinations) (* i 4)) #x70000))
      (define phase (bytes-ref (hash-ref tables 'TitleReplicaPhaseOffsets) i))
      (define reflected (bitwise-bit-set? (bytes-ref (hash-ref tables
                                                               'TitleReplicaMirrorFlags) i) 7))
      (define height (bytes-ref (hash-ref tables 'TitleReplicaHeights) i))
      (define y (quotient address screen-row-bytes))
      (define line (remainder address screen-row-bytes))
      (define plane (quotient line plane-row-bytes))
      (define x (remainder line plane-row-bytes))
      (unless (and (>= address 0) (memv height '(20 40)) (<= (+ y height) raster-height)
                   (<= (+ x (quotient height 2)) plane-row-bytes)
                   (= (hash-ref row 'phase_byte) phase) (eq? (hash-ref row 'mirror) reflected)
                   (= (hash-ref row 'height) height) (= (hash-ref row 'screen_x) (* x 8))
                   (= (hash-ref row 'screen_y) y) (= (hash-ref row 'plane) plane))
        (invalid "invalid replica ~a" i))
      (replica phase reflected height address)))
  (define masks (hash-ref tables 'FighterMaskPackets))
  (define pose-rows (hash-ref manifest 'poses))
  (unless (= (length pose-rows) 96) (invalid "expected 96 fighter poses"))
  (define mask-end 0)
  (define poses
    (for/vector ([row (in-list pose-rows)] [i (in-naturals)])
      (define offset (hash-ref row 'offset))
      (define size (hash-ref row 'length))
      (unless (and (= i (hash-ref row 'id)) (exact-nonnegative-integer? offset) (= offset mask-end)
                   (exact-nonnegative-integer? size) (<= (+ offset size) (bytes-length masks)))
        (invalid "fighter pose ~a mask out of bounds" i))
      (set! mask-end (+ offset size))
      (load-strips masks offset mask-end)))
  (unless (= mask-end (bytes-length masks)) (invalid "unmapped fighter masks"))
  (title-bank tables words replicas poses fingerprint))
