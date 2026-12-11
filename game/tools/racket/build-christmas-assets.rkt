#lang racket/base

;;; Tools / Racket / Christmas Asset Builder

;; Builds and validates the Christmas ball atlas from the original ball artwork and the maintained
;; seasonal art data. It also checks Santa-hat classifications against all decoded fighter poses.
;; Generated files belong in assets/christmas; this development tool is not part of game startup.
;;
;; Both atlases are 144 by 88 RGBA pixels: nine 16-pixel animation columns and eight 11-pixel design
;; rows. Recolouring changes only RGB bytes at originally opaque pixels. Caps, highlights and beard
;; details therefore preserve every original alpha mask, so festive balls keep the same collision
;; silhouette. Hat entries are either a placement patch or an explicit omission; their presence must
;; agree with the fighter pose classification.
;;
;; The command-line entry point normally writes the generated atlas and a manifest of provenance,
;; dimensions, hashes and artwork counts. --check instead compares those results with the packaged
;; assets and reports a mismatch. Skia is used only to decode and encode the artwork.

(require json racket/cmdline racket/file racket/runtime-path racket/match skia
         "../../christmas/assets.rkt" "../../fight/bank.rkt")

; original-path : path?
;   Original ball atlas supplying both base colors and immutable silhouette coverage.
(define-runtime-path original-path "../../assets/balls_and_head_atlas.png")

; manifest-path : path?
;   Destination manifest recording generated Christmas asset hashes and counts.
(define-runtime-path manifest-path "../../assets/christmas/manifest.json")

; atlas-width : exact-integer?
;   Width in pixels of the nine-frame-wide original and bauble sprite atlases.
(define atlas-width 144)

; atlas-height : exact-integer?
;   Height in pixels of the eight-design-tall sprite atlases.
(define atlas-height 88)

; read-atlas : path-string? -> bytes?
;   Validates an atlas's expected dimensions and returns decoded RGBA pixels.
(define (read-atlas path)
  (with-skia ([im (image-from-file path)])
    (unless (and (= (image-width im) atlas-width) (= (image-height im) atlas-height))
      (error 'build-christmas-assets "expected a 144x88 atlas at ~a" path))
    (image->rgba-bytes im)))

; offset : (integer-in 0 143) (integer-in 0 87) -> exact-nonnegative-integer?
;   Computes the first RGBA byte offset of a pixel in the 144-pixel-wide atlas.
(define (offset x y) (* 4 (+ x (* y atlas-width))))

; lerp-rgb : (integer-in 0 #xffffff) (integer-in 0 #xffffff) (integer-in 0 8) -> (integer-in 0
;     #xffffff)
;   Interpolates RGB components with an integer weight measured in eighths.
(define (lerp-rgb from to amount)
  (for/fold ([out 0]) ([shift '(16 8 0)])
    (define (component rgb) (bitwise-and (arithmetic-shift rgb (- shift)) #xff))
    (define a (component from))
    (define b (component to))
    (bitwise-ior out (arithmetic-shift (+ a (quotient (* (- b a) amount) 8)) shift))))

; base-colour : (integer-in 0 7) (integer-in 0 #xffffff) (integer-in 0 15) (integer-in 0 10) ->
;     (integer-in 0 #xffffff)
;   Maps original ball colors to festive colors, with design-specific shading and face details.
(define (base-colour design rgb x y)
  (case rgb
    [(#x000000) (case design [(0) #x20203e] [(2) #x4c1326] [(4) #x293033] [else #x222137])]
    [(#x0000ff) #x244cdb]
    [(#xcc0000) (if (= design 7) #xc92739 #xcf273d)]
    [(#xcccccc) #xe8ddd8]
    [(#xcccc00) #xe2bd24]
    [(#x888888) #x8c8eab]
    [(#x000066) #x21206d]
    [(#xaa6644 #xcc8888)
     ;; The head design keeps its face. A few lower face pixels
     ;; become beard trim without filling holes in the silhouette.
     (if (and (>= y 8) (<= 3 x 12)) #xeaddd6
         (if (= rgb #xaa6644) #xb07562 #xe8a18e))]
    [else (error 'build-christmas-assets "unexpected opaque atlas colour #x~x" rgb)]))

; make-bauble-rgba : bytes? -> bytes?
;   Recolors opaque ball pixels and adds caps and highlights while preserving every frame's original
;   alpha coverage.
(define (make-bauble-rgba original)
  (define pixels (bytes-copy original))
  (for* ([design (in-range 8)] [phase (in-range 9)])
    (define origin-x (* phase 16))
    (define origin-y (* design 11))
    (define (at x y) (offset (+ origin-x x) (+ origin-y y)))
    (define (solid? x y) (positive? (bytes-ref original (+ 3 (at x y)))))
    (define rim-y (for*/first ([y (in-range 11)] [x (in-range 16)] #:when (solid? x y)) y))
    (define rim-x
      (for/fold ([best #f]) ([x (in-range 16)] #:when (solid? x rim-y))
        (if (or (not best) (< (abs (- x 7)) (abs (- best 7)))) x best)))
    (for* ([y (in-range 11)] [x (in-range 16)] #:when (solid? x y))
      (define i (at x y))
      (define raw (integer-bytes->integer original #f #t i (+ i 4)))
      (define base (base-colour design (arithmetic-shift raw -8) x y))
      (define rgb
        (cond
          [(and (= y rim-y) (<= (abs (- x rim-x)) 1))
           (if (= x rim-x) #xffe49d #xb7823a)]
          [(and (= y (add1 rim-y)) (= x rim-x)) #x98632c]
          [(and (< design 7) (= y 2) (= x 5)) #xfff0da]
          [(and (< design 7) (= y 3) (<= 4 x 6)) (lerp-rgb base #xffe8d6 3)]
          [(and (< design 7) (<= 5 y 7) (= (modulo (+ x phase (* 3 y)) 9) 0))
           (lerp-rgb base #xffd477 4)]
          [(and (< design 7) (>= y 8)) (lerp-rgb base #x171029 2)]
          [else base]))
      (for ([j (in-range 3)] [shift '(16 8 0)])
        (bytes-set! pixels (+ i j) (bitwise-and (arithmetic-shift rgb (- shift)) #xff)))))
  pixels)

; hex-digest : bytes? -> string?
;   Encodes SHA-256 bytes as lowercase hexadecimal text for the generated asset manifest.
(define (hex-digest bytes)
  (define chars "0123456789abcdef")
  (list->string
   (for*/list ([b (in-bytes (sha256-bytes bytes))]
               [n (in-list (list (arithmetic-shift b -4) (bitwise-and b 15)))])
     (string-ref chars n))))

(module+ main

  ; check? : boolean?
  ;   Whether to verify generated assets against existing files instead of writing replacements.
  (define check? #f)
  (command-line #:once-each [("--check") "Verify the packaged Christmas assets"
                                         (set! check? #t)] #:args () (void))

  ; art : christmas-art?
  ;   Loaded Santa-hat placements and tree-light strands validated alongside the bauble atlas.
  (define art (load-christmas-art))

  ; bank : fight-bank?
  ;   Original fighter-pose bank used to validate Christmas hat placement data.
  (define bank (load-fight-bank))
  (for ([patch (in-vector (christmas-art-hats art))] [id (in-naturals)])
    (unless (eq? (and patch #t)
                 (and (eq? (pose-data-state (bank-pose bank id)) 'drawn)
                      (not (<= #x49 id #x51))))
      (error 'build-christmas-assets "hat classification disagrees with pose ~a" id)))

  ; original : bytes?
  ;   Decoded RGBA pixels from the original ball atlas.
  (define original (read-atlas original-path))

  ; festive : bytes?
  ;   Generated RGBA bauble atlas with the original ball masks preserved.
  (define festive (make-bauble-rgba original))

  ; art-manifest : (hash/c symbol? jsexpr?)
  ;   Provenance, dimensions, hashes and artwork counts written with the generated Christmas assets.
  (define art-manifest
    (hasheq 'schema "ikplus.christmas.v1"
            'provenance "Original IK+ port Christmas artwork using the original ball atlas coverage"
            'designs 8 'phases 9 'frame_pixels '(16 11)
            'original_atlas_sha256 (hex-digest (file->bytes original-path))
            'bauble_rgba_sha256 (hex-digest festive)
            'hat_poses (for/sum ([p (in-vector (christmas-art-hats art))] #:when p) 1)
            'bulbs (for/sum ([strand (in-list (christmas-art-strands art))]) (length strand))))
  (cond
    [check?
     (define actual (read-atlas christmas-bauble-path))
     ;; PNG decoding can zero RGB on fully transparent pixels. Compare
     ;; those pixels by alpha alone, and every visible pixel by all channels.
     (unless (and (equal? (call-with-input-file manifest-path read-json) art-manifest)
                  (for/and ([i (in-range 0 (bytes-length actual) 4)])
                    (define a (bytes-ref actual (+ i 3)))
                    (and (= a (bytes-ref original (+ i 3)))
                         (or (zero? a)
                             (for/and ([j (in-range i (+ i 3))])
                               (= (bytes-ref actual j) (bytes-ref festive j)))))))
       (error 'build-christmas-assets "the packaged bauble atlas or manifest is out of date"))]
    [else
     (with-skia ([im (rgba-bytes->image atlas-width atlas-height festive)])
       (call-with-output-file christmas-bauble-path
         (lambda (out) (write-bytes (image->png-bytes im) out))
         #:exists 'replace))
     (call-with-output-file manifest-path
       (lambda (out) (write-json art-manifest out) (newline out))
       #:exists 'replace)])
  (displayln "Christmas artwork verified: 96 pose decisions and 72 bauble frames."))
