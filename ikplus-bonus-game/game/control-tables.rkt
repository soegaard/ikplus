#lang racket/base

;;; Game / Control Tables
;; Reads shared original control tables without depending on fight or scenery state.

(require json racket/runtime-path)

(provide scenery-table scenery-table-ref scenery-reference-sha256)

; manifest-path : path?
;   Anchors the manifest path to this module, independent of the process working directory.
(define-runtime-path manifest-path "../assets/scenery/manifest.json")

; scenery-reference-sha256 : string?
;   Holds scenery reference sha256 for the operations in this module.
(define scenery-reference-sha256
  "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d")

; listing-sha256 : string?
;   Holds listing sha256 for the operations in this module.
(define listing-sha256
  "0c5ffe2b9b9e9338105b836083e682f9dc2b8a12a07f75623a4ca1e574ef667f")

; manifest : any/c
;   Holds manifest for the operations in this module.
(define manifest (call-with-input-file manifest-path read-json))
(unless (and (equal? (hash-ref manifest 'schema #f) "ikplus.retail-scenery.v1")
             (equal? (hash-ref manifest 'reference_image_sha256 #f) scenery-reference-sha256)
             (equal? (hash-ref manifest 'source_listing_sha256 #f) listing-sha256))
  (error 'scenery-bank "unexpected or damaged R66 scenery manifest"))

; tables : any/c
;   Holds tables for the operations in this module.
(define tables (hash-ref manifest 'tables))

; scenery-table : any/c -> vector?
;   Returns scenery table for the supplied state or lookup arguments.
(define (scenery-table name)
  (define values (hash-ref tables name (lambda () (error 'scenery-bank
                                                         "missing R66 table ~a" name))))
  (unless (and (list? values)
               (andmap (lambda (n) (and (exact-integer? n) (<= 0 n #xffffffff))) values))
    (error 'scenery-bank "invalid R66 table ~a" name))
  (list->vector values))

; scenery-table-ref : any/c any/c -> any/c
;   Returns scenery table ref for the supplied state or lookup arguments.
(define (scenery-table-ref name index) (vector-ref (scenery-table name) index))

; required-lengths : symbol?
;   Holds required lengths for the operations in this module.
(define required-lengths
  '#hash((PauseStartPositions . 3) (PauseMoveSequence . 13)
                                   (ExtendedSceneryChoiceTable . 16)
                                   (BirdInitialX . 8) (BirdInitialY . 8) (BirdEndXPositions . 8)
                                   (BirdTravelDirections . 8) (SceneryCandidateColor . 32)
                                   (SceneryCandidateX . 32) (SceneryCandidateY . 32)
                                   (SpiderPhaseLimits . 8) (CrawlerAnimationEndX . 8)
                                   (FishStartXPositions . 16) (FishStartYPositions . 16)
                                   (FishRepeatCounts . 16) (LeafInitialXPositions . 16)
                                   (LeafInitialYPositions . 16) (LeafDriftDeltas . 16)
                                   (PacmanStartXPositions . 4) (PacmanEndXPositions . 4)
                                   (PacmanYPositions . 4) (PeriscopeXPositions . 8)
                                   (PeriscopeYPositions . 8)))
(for ([(name count) (in-hash required-lengths)])
  (unless (= (vector-length (scenery-table name)) count)
    (error 'scenery-bank "invalid R66 table length for ~a" name)))
