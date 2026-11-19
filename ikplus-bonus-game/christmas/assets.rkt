#lang racket/base

;;; Christmas / Hat and Tree Art Specification

;; Loads and validates the seasonal decoration specification before any Skia image construction. The
;; data describes pose-specific Santa hats, ordered tree-light strands and snow ledges; bauble
;; artwork is supplied by a generated atlas with original ball coverage.
;;
;; ASCII hat templates decode to indexed pixels with a brim origin. Per-pose placement rotates around
;; that origin, removes exclusion rectangles and crops a tightly bounded hat-patch relative to the
;; fighter canvas. A christmas-art record contains ninety-six hat decisions, tree-light points with
;; hue/twinkle group, and (x y width) snow caps.
;;
;; load-christmas-art performs this decoding and validation. The exported structure accessors feed
;; renderer construction; christmas-bauble-path and hat-cell-size identify the packaged ball
;; replacement and atlas-cell convention. Animation timing remains in state.rkt.

(require racket/list racket/match racket/math racket/runtime-path
         "hats.rkt")

(provide (struct-out christmas-art) (struct-out tree-light)
         load-christmas-art christmas-bauble-path hat-cell-size)

; art-path : path?
;   Serialized Santa-hat placements and tree-light strand definitions.
(define-runtime-path art-path "../assets/christmas/art.rktd")

; christmas-bauble-path : path?
;   Generated Christmas ball atlas retaining the original collision coverage.
(define-runtime-path christmas-bauble-path "../assets/christmas/baubles.png")

; hat-cell-size : exact-integer?
;   Pixel width and height reserved for each hat in the decoration atlas.
(define hat-cell-size 24)

(struct christmas-art (hats strands caps) #:transparent)
;; hats : (vectorof (or/c #f hat-patch?))
;;   Pose-indexed vector of positioned hat patches; #f entries identify poses intentionally drawn
;;   without a hat.
;; strands : (listof (listof tree-light?))
;;   Lists of ordered tree-light points; adjacent points are connected by painted wires.
;; caps : (listof (list/c exact-integer? exact-integer? exact-positive-integer?))
;;   Snow ledges encoded as screen X, screen Y and horizontal width triples.
(struct tree-light (x y hue group) #:transparent)
;; x : exact-integer?
;;   Bulb position in native courtyard screen pixels from the left edge.
;; y : exact-integer?
;;   Bulb position in native courtyard screen pixels from the top edge.
;; hue : symbol?
;;   Color family: red, amber, green or white; selects dim and bright palette entries.
;; group : exact-integer?
;;   Twinkle group from 0 through 3, compared with the current light phase.
(struct template (width rows origin-x origin-y) #:transparent)
;; width : exact-integer?
;;   Number of pixels per row in the flattened hat template.
;; rows : bytes?
;;   Row-major ink indices, with zero transparent and positive values selecting hat colors.
;; origin-x : exact-integer?
;;   Template column used as the brim attachment point and rotation origin.
;; origin-y : exact-integer?
;;   Template row used as the brim attachment point and rotation origin.

; hat-inks : (hash/c char? (integer-in 0 4))
;   Mapping from ASCII-art characters to transparency or one of the four hat ink indices.
(define hat-inks (hash #\. 0 #\R 1 #\r 2 #\w 3 #\g 4))

; require-art : any/c string? any/c ... -> void?
;   Raises a named asset-loading error when an artwork invariant fails.
(define (require-art ok? message . args)
  (unless ok? (apply error 'load-christmas-art message args)))

; decode-template : (listof (or/c symbol? exact-integer? string?)) -> (values symbol? template?)
;   Validates an ASCII hat template and returns its name and flattened ink pixels with a brim origin.
(define (decode-template spec)
  (match-define (list name x y rows ...) spec)
  (define w (string-length (car rows)))
  (require-art (and (symbol? name) (<= 1 w 17) (<= 1 (length rows) 10)
                    (exact-integer? x) (<= 0 x (sub1 w))
                    (exact-integer? y) (<= 0 y (sub1 (length rows)))
                    (andmap (lambda (row) (= (string-length row) w)) rows))
               "invalid template ~a" name)
  (values name
          (template w (list->bytes
                       (for*/list ([row (in-list rows)] [ch (in-string row)])
                         (hash-ref hat-inks ch))) x y)))

; in-clear-rect? : exact-integer? exact-integer? (listof (list/c exact-integer? exact-integer?
;     exact-positive-integer? exact-positive-integer?)) -> boolean?
;   Reports whether a pixel lies inside any half-open exclusion rectangle.
(define (in-clear-rect? x y rectangles)
  (for/or ([r (in-list rectangles)])
    (match-define (list left top width height) r)
    (and (<= left x) (< x (+ left width)) (<= top y) (< y (+ top height)))))

; position-hat : template? exact-integer? exact-integer? real? (listof (list/c exact-integer?
;     exact-integer? exact-positive-integer? exact-positive-integer?)) -> hat-patch?
;   Rotates a hat about its brim, removes excluded pixels and returns a tightly bounded patch relative
;   to the fighter art.
(define (position-hat source brim-x brim-y degrees rectangles)
  (define w (template-width source))
  (define rows (template-rows source))
  (define h (quotient (bytes-length rows) w))
  (define radians (degrees->radians degrees))
  (define sine (sin radians))
  (define cosine (cos radians))
  ;; Sample the template in reverse so diagonal versions keep solid trim.
  (define pixels
    (for*/list ([dy (in-range -16 17)] [dx (in-range -16 17)]
                                       #:do [(define sx (+ (template-origin-x source)
                                                           (inexact->exact
                                        (round (+ (* dx cosine) (* dy sine))))))
                                             (define sy (+ (template-origin-y source)
                                                           (inexact->exact
                                        (round (- (* dy cosine) (* dx sine))))))
                                             (define x (+ brim-x dx))
                                             (define y (+ brim-y dy))]
                                       ;; The last eight scene rows belong to the floor shadows.
                                       #:when (and (< -1 sx w) (< -1 sy h) (< y 96)
                                                   (not (in-clear-rect? x y rectangles)))
                                       #:do [(define ink (bytes-ref rows (+ sx (* sy w))))]
                                       #:when (positive? ink))
      (list x y ink)))
  (require-art (pair? pixels) "empty painted hat at (~a, ~a)" brim-x brim-y)
  (define left (apply min (map car pixels)))
  (define top (apply min (map cadr pixels)))
  (define width (add1 (- (apply max (map car pixels)) left)))
  (define height (add1 (- (apply max (map cadr pixels)) top)))
  (require-art (and (<= width hat-cell-size) (<= height hat-cell-size)
                    (< -17 left 80) (< -17 top 96))
               "hat outside the pose's artwork at (~a, ~a)" brim-x brim-y)
  (define inks (make-bytes (* width height)))
  (for ([p (in-list pixels)])
    (match-define (list x y ink) p)
    (bytes-set! inks (+ (- x left) (* (- y top) width)) ink))
  (hat-patch left top width height (bytes->immutable-bytes inks)))

; load-christmas-art : [path-string?] -> christmas-art?
;   Validates the asset specification and decodes the ninety-six hat decisions, light strands and snow
;   ledges.
(define (load-christmas-art [path art-path])
  (match-define
    (list 'christmas-art 1 (list 'hats template-specs ...)
          (list 'poses poses ...) (list 'lights strands ...) (list 'caps caps ...))
    (call-with-input-file path read))
  (define templates
    (for/hash ([spec (in-list template-specs)]) (decode-template spec)))
  (require-art (= (length poses) 96) "expected 96 hat placement decisions")
  (define hats
    (for/vector #:length 96 ([entry (in-list poses)] [pose (in-naturals)])
      (require-art (eqv? (car entry) pose) "missing pose ~a" pose)
      (match (cdr entry)
        [(list 'none reason)
         (require-art (case reason
                        [(explosion) (<= #x49 pose #x51)]
                        [(empty) (<= #x55 pose #x5f)]
                        [else #f])
                      "unexpected skipped pose ~a" pose)
         #f]
        [(list style (? exact-integer? x) (? exact-integer? y)
               (? exact-integer? angle) rectangles ...)
         (require-art (and (not (<= #x49 pose #x51)) (< pose #x55)
                           (<= 0 x 79) (<= 0 y 95) (<= -180 angle 180)
                           (for/and ([r (in-list rectangles)])
                             (match r
                               [(list (? exact-integer?) (? exact-integer?)
                                      (? exact-positive-integer?) (? exact-positive-integer?)) #t]
                               [_ #f])))
                      "bad hat placement for pose ~a" pose)
         (position-hat (hash-ref templates style) x y angle rectangles)])))
  (define decoded-strands
    (for/list ([strand (in-list strands)] [shift (in-naturals)])
      (require-art (and (>= (length strand) 2) (apply < (map car strand)))
                   "bulb positions must increase in X")
      (for/list ([point (in-list strand)] [i (in-naturals shift)])
        (match-define (list (? exact-integer? x) (? exact-integer? y) hue) point)
        (require-art (and (<= 229 x 318) (<= 17 y 87) (memq hue '(red amber green white)))
                     "bad tree bulb ~a" point)
        (tree-light x y hue (modulo i 4)))))
  (for ([cap (in-list caps)])
    (match-define (list (? exact-integer? x) (? exact-integer? y)
                        (? exact-positive-integer? width)) cap)
    (require-art (and (<= 0 x) (<= (+ x width) 320) (<= 16 y 189))
                 "bad snow cap ~a" cap))
  (christmas-art (vector->immutable-vector hats) decoded-strands caps))
