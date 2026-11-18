#lang racket/base

;;; Title / Bank
;; Original title art, tables, poses and integrity metadata.

(require json racket/file racket/runtime-path
         "planar.rkt")

(provide load-title-bank title-bank? title-bank-data title-bank-words title-bank-fingerprint
         title-bank-replicas title-bank-poses
         (struct-out replica) (struct-out strip))

; default-assets : path?
;   Anchors the default assets to this module, independent of the process working directory.
(define-runtime-path default-assets "../assets/title")
(struct title-bank (tables words-table replicas poses fingerprint) #:transparent)
;; tables : (hash/c symbol? bytes?)
;;   Tables retained by the title bank record.
;; words-table : (hash/c symbol? (vectorof exact-nonnegative-integer?))
;;   Words table retained by the title bank record.
;; replicas : (vectorof replica?)
;;   Replicas retained by the title bank record.
;; poses : (vectorof (cons/c (listof strip?) (listof strip?)))
;;   Poses retained by the title bank record.
;; fingerprint : string?
;;   Fingerprint retained by the title bank record.
(struct replica (phase mirrored? height destination) #:transparent)
;; phase : exact-integer?
;;   Phase retained by the replica record.
;; mirrored? : boolean?
;;   Whether mirrored.
;; height : exact-integer?
;;   Height in the coordinate system of this record’s producer.
;; destination : exact-integer?
;;   Destination retained by the replica record.
(struct strip (offset rows) #:transparent)
;; offset : exact-integer?
;;   Offset retained by the strip record.
;; rows : bytes?
;;   Rows retained by the strip record.

; invalid : any/c ... -> any/c
;   Holds invalid for the operations in this module.
(define (invalid format-string . args)
  (apply error 'load-title-bank format-string args))

; hex : any/c -> any/c
;   Returns hex for the supplied state or lookup arguments.
(define (hex bs)
  (define digits "0123456789abcdef")
  (list->string
   (for*/list ([byte (in-bytes bs)] [shift (in-list '(4 0))])
     (string-ref digits (bitwise-and 15 (arithmetic-shift byte (- shift)))))))

; title-bank-data : any/c any/c -> any/c
;   Returns title bank data for the supplied state or lookup arguments.
(define (title-bank-data bank name) (hash-ref (title-bank-tables bank) name))

; title-bank-words : any/c any/c -> any/c
;   Returns title bank words for the supplied state or lookup arguments.
(define (title-bank-words bank name) (hash-ref (title-bank-words-table bank) name))
;; Symbols in this table follow the names in the R66 listing.

; palette-tables : list?
;   Holds palette tables for the operations in this module.
(define palette-tables
  '(TitleBlackPalette TitleParticleBasePalette TitleCurrentPalette
                      TitleParticleAccentPalette TitleParticleBlackTarget TitleLogoPalette1
                      TitleLogoPalette2
                      TitleLogoPalette3 TitlePreviewReadyPalette TitleRedCreditPalette
                      TitleHiddenCreditPalette
                      TitleIsolatedCreditPalette TitlePuzzlePalette))

; required-sizes : list?
;   Holds required sizes for the operations in this module.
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

; word-tables : list?
;   Holds word tables for the operations in this module.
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

; load-strips : any/c any/c any/c -> any/c
;   Loads strips for the supplied arguments.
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

; load-title-bank : [any/c] -> title-bank?
;   Loads title bank for the supplied arguments.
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
