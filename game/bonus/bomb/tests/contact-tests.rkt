#lang racket/base

;;; Bomb Bonus / Blitter Contact Edge Cases

;; Tests bomb-mask overlap at positions where a simple geometric rectangle would differ from the
;; original blitter addressing. A fixture helper marks chosen bits in a 40-byte-stride one-bit plane,
;; and real bomb silhouettes supply source pixels.
;;
;; Cases cover the left-edge address behavior, interior and horizontally clipped alignment,
;; raw-coordinate normalization/rejection and clipping at the bottom of the screen. These assertions
;; protect the address arithmetic independently of the turn scheduler and fighter animation.
;;
;; Run with raco test. All contacts are computed from in-memory masks; no renderer or GUI is
;; required.

(require rackunit "../bank.rkt" "../contact.rkt")

; bank : bomb-bank?
;   Validated original bomb artwork and motion tables shared by the test fixtures.
(define bank (load-bomb-bank))

; mark! : bytes? (integer-in 0 319) (integer-in 0 199) -> void?
;   Sets a fixture pixel in a 40-byte-stride, one-bit collision plane.
(define (mark! plane x y)
  (define offset (+ (* y 40) (quotient x 8)))
  (bytes-set! plane offset
              (bitwise-ior (bytes-ref plane offset)
                           (arithmetic-shift #x80 (- (remainder x 8))))))

(test-case "Source left-edge address reads three rows below the geometric mask"
  ;; $1C10C: normalized X=31, Y=150 gives display offset 23998,
  ;; DIVU160 -> quotient 149, remainder 158, mask offset 6118.
  ;; The surviving low word therefore begins at (0,153).
  (define sprite (bomb-fragment bank 0 1))
  (define plane (make-bytes 8000))
  (mark! plane 3 161)
  (check-true (bomb-overlap? plane sprite -1 150 9))
  (bytes-fill! plane 0)
  (mark! plane 3 153)
  (check-false (bomb-overlap? plane sprite -1 150 9)))

(test-case "Interior and clipped contact preserves each source pixel's alignment"
  (for ([x0 '(-17 -16 -15 -8 -1 0 1 15 16 271 303 304 311 319 320)])
    (for ([source-x (in-range 16)])
      (define sprite (make-bytes 16))
      (bytes-set! sprite source-x 1)
      (define plane (make-bytes 8000))
      (define pixel-x (+ x0 source-x))
      (define visible? (and (<= -16 x0 319) (<= 0 pixel-x 319)))
      (when visible? (mark! plane pixel-x (if (< x0 0) 103 100)))
      (check-equal? (bomb-overlap? plane sprite x0 100 1) visible?
                    (format "origin ~a, source column ~a" x0 source-x)))))

(test-case "Raw coordinates normalize, reject and bottom-clip before contact"
  (define sprite (make-bytes 32))
  (bytes-set! sprite 0 1)
  (define plane (make-bytes 8000))
  (mark! plane 0 0)
  (check-true (bomb-overlap? plane sprite 512 256 2))
  (check-false (bomb-overlap? plane sprite 0 -1 2))
  (check-false (bomb-overlap? plane sprite 0 200 2))
  ;; The Y=0 left-edge pointer is 8286, outside the captured mask plane.
  (check-false (bomb-overlap? (make-bytes 8000 #xff) sprite -1 0 2))
  (bytes-fill! plane 0)
  (mark! plane 0 199)
  (check-true (bomb-overlap? plane sprite 0 199 2))
  (bytes-fill! sprite 0)
  (bytes-set! sprite 16 1)
  (check-false (bomb-overlap? plane sprite 0 199 2)))
