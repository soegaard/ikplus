#lang racket/base

;;; Scenery / Selection and Draw-Order Tests

;; Tests production scenery scheduling with a finite scripted random source that fails on unexpected
;; extra draws. A helper supplies explicit game mode and border state with fresh water/foam models,
;; making timing and suppression gates deterministic.
;;
;; Cases verify retained requests during bonuses or initials borders, the discarded draw before an
;; unsuccessful tick gate, and deferred initialization draws for fish. They also cover invisible
;; fish-repeat boundaries, periscope script/location selection, leaf-site indexing and cancellation
;; of retained marks. Forced diagnostic previews must still own only one event while bypassing
;; ordinary ball-practice selection gates.
;;
;; Run with raco test; no graphics backend or native window is required.

(require rackunit "../session.rkt" "../../game/service-context.rkt"
         "../ambient.rkt" "../background.rkt"
         "../water.rkt" "../foam.rkt")

; world : [(listof byte?)] -> scenery-world?
;   Creates an idle scheduler with a finite scripted random stream that fails on unexpected extra
;   draws.
(define (world [draws '(0 0 0 0)])
  (define left (box draws))
  (define (next)
    (unless (pair? (unbox left)) (error 'fixture "unexpected scenery random draw"))
    (begin0 (car (unbox left)) (set-box! left (cdr (unbox left)))))
  (make-scenery-world (make-background-world) (make-ambient-world)
                      #:random-source next))

; service! : scenery-world? byte? byte? [boolean?] -> void?
;   Runs one scheduler update with the requested mode and border flag, using fresh water and foam
;   models.
(define (service! s master mode [border? #f])
  (scenery-service! s (service-context master mode border?)
                    (make-water-world) (make-foam-world)))

(test-case "Bonus and initials border gate selection, retaining requests"
  (define s (world))
  (scenery-request! s 'bird)
  (scenery-request! s 'fish)
  (scenery-request! s 'periscope)
  (scenery-request! s 'visitor)
  (service! s 1 5)
  (service! s 2 4 #t)
  (check-equal? (scenery-world-event s) 0)
  (check-equal? (scenery-world-draws s) 0)
  (service! s 3 1)
  (check-equal? (scenery-world-event s) 6)
  (check-equal? (scenery-world-draws s) 0)
  (check-equal? (vector->list (scenery-world-requests s)) '(#f #t #t #t)))

(test-case "An ordinary attempt draws before its tick gate and defers initialization"
  (define s (world '(123 0 128 8 0 0 0 0)))
  (service! s 1 1)
  (check-equal? (list (scenery-world-event s) (scenery-world-draws s)) '(0 1))
  (service! s 2 1)
  (check-equal? (list (scenery-world-event s) (scenery-world-draws s)) '(6 4))
  (check-false (scenery-world-initialized? s))
  (service! s 3 5) ; active visitor continues despite a bonus selection gate
  (check-true (scenery-world-initialized? s))
  (check-equal? (scenery-world-draws s) 4))

(test-case "Fish request uses one selection draw and two deferred initialization draws"
  (define s (world '(64 0 32 0)))
  (scenery-request! s 'fish)
  (service! s 1 1)
  (check-equal? (list (scenery-world-event s) (scenery-world-draws s)) '(4 1))
  (service! s 2 5)
  (check-equal? (scenery-world-draws s) 3)
  (check-false (vector-ref (scenery-world-requests s) 2))
  (check-equal? (ambient-view-kind (ambient-current-view (scenery-world-ambient
                                                          s))) 'fish))

(test-case "A repeating fish has an invisible cycle-boundary visit"
  (define s (world '(0 0 #xc5))) ; period 3, site 5, repeats enabled
  (scenery-request! s 'fish)
  (service! s 1 1)
  (for ([tick (in-range 2 62)]) (service! s tick 5))
  (check-equal? (scenery-world-event s) 4)
  (check-false (ambient-current-view (scenery-world-ambient s)))
  (service! s 62 5)
  (check-equal? (ambient-view-kind (ambient-current-view (scenery-world-ambient
                                                          s))) 'fish))

(test-case "Periscope location uses bits 1 through 3 after the script draw"
  (define s (world '(0 14)))
  (scenery-request! s 'periscope)
  (service! s 1 1)
  (check-equal? (scenery-world-draws s) 0)
  (service! s 2 5)
  (check-equal? (background-periscope-location-index (scenery-world-background s)) 7)
  (check-equal? (scenery-world-draws s) 2))

(test-case "Leaf site uses even byte offsets and title hides retained marks"
  (define s (world '(0 0 128 0 30 0 0)))
  (service! s 1 1)
  (service! s 2 1)
  (check-equal? (scenery-world-event s) 5)
  (service! s 3 1)
  (define leaf (car (background-world-flying (scenery-world-background s))))
  (check-equal? (list (flying-leaf-x leaf) (flying-leaf-y leaf)) '(310 84))
  (define grounded (grounded-leaf 267 110 #xffffffff))
  (set-background-world-grounded! (scenery-world-background s) (list grounded))
  (scenery-cancel-event! s)
  (check-equal? (scenery-visible-grounded s) '())
  (check-eq? (car (background-world-grounded (scenery-world-background s))) grounded)
  (set-background-world-grounded! (scenery-world-background s)
                                  (list grounded (grounded-leaf 280 111 #xffffffff)))
  (check-equal? (length (scenery-visible-grounded s)) 1))

(test-case "Diagnostics preview owns one event even in ball practice"
  (for ([kind '(bird spider crawler fish visitor)]
        [id '(1 2 3 4 6)])
    (define s (world '(0 0 0 0)))
    (scenery-force-preview! s kind)
    (check-equal? (scenery-world-event s) id)
    (service! s 1 5)
    (check-true (scenery-world-initialized? s))
    (check-equal? (scenery-world-event s) id)))
