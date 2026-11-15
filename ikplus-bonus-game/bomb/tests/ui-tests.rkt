#lang racket/base

(require rackunit racket/class racket/list racket/runtime-path)

;; Read the actual nested GUI callback, then replace only its drawing and
;; window dependencies. This lets the FPS branch run without opening a GUI.
(define-runtime-path main-path "../../main.rkt")
(define-runtime-path game-root "../..")
(define source
  (call-with-input-file main-path
    (lambda (in) (parameterize ([read-accept-reader #t]) (read in)))))
(define (definition name value)
  (and (pair? value)
       (or (and (eq? (car value) 'define) (pair? (cdr value))
                (pair? (cadr value)) (eq? (caadr value) name) value)
           (for/or ([part (in-list value)]) (definition name part)))))

(test-case "Bomb FPS callback renders in practice and campaign, and F toggles it"
  (define ns (make-base-namespace))
  (parameterize ([current-namespace ns])
    (namespace-require 'racket/class)
    (for ([path '("bomb/bank.rkt" "bomb/session.rkt" "fight/bank.rkt"
                  "fight/state.rkt")])
      (namespace-require `(file ,(path->string (build-path game-root path)))))
    (eval '(define-syntax-rule (with-canvas-state canvas body ...) (begin body ...)))
    (eval '(define bomb-current (make-bomb-session (load-bomb-bank) (load-fight-bank))))
    (for ([binding '((campaign #f) (fight-error #f) (fight-fps-visible? #f)
                     (fps-visible? #f) (title-fps-visible? #f) (fps-control #f)
                     (paused? #f) (scene-width 320) (scene-height 200)
                     (callback-rate 49.6) (bomb-renderer #f)
                     (seen-round #f) (seen-labels (quote ())))])
      (eval `(define ,(car binding) ,(cadr binding))))
    (eval '(define (title-scene?) #f))
    (eval '(define (fight-scene?) #f))
    (eval '(define (bomb-scene?) #t))
    (eval '(define (highscore-scene?) #f))
    (eval '(define (practice-bomb?) (not campaign)))
    (eval '(define (request-frame!) (void)))
    (eval '(define (campaign-round-number c) c))
    (eval '(define (fight-presented-frame f) f))
    (eval '(define fight
             (fight-display #f
                            (fight-hud 'bonus 0 1 1 0 '(1 0 0) '(0 0 0)
                                       '(0 0 0) '(0 0 0) '(#x888 #x888)))))
    (for ([name '(art-set-background art-set-font draw-water-effects
                  draw-foam-effects draw-background-effects draw-retail-ambient)])
      (eval `(define (,name . args) #f)))
    (eval '(define (draw-retail-text canvas font label x y)
             (set! seen-labels (cons label seen-labels))))
    (eval '(define (bomb-renderer-image! renderer s hud round-number paused? context)
             (set! seen-round round-number) #f))
    (eval '(define (canvas-clip-rect! . args) (void)))
    (eval '(define (draw-image-rect a b c d e f #:sampling sampling) (void)))
    (for ([name '(draw-fight-backdrop! bomb-practice-score-bcd active-fps-visible?
                  set-fps-visible! draw-bomb-scene)])
      (eval (definition name source)))
    (eval '(set-fps-visible! #t))
    (check-true (eval '(active-fps-visible?)))
    (check-true (eval 'fight-fps-visible?))
    (eval '(draw-bomb-scene #f #f))
    (check-equal? (eval 'seen-round) 1)
    (check-not-false (member "50 FPS" (eval 'seen-labels)))
    (eval '(set! campaign 6))
    (eval '(set! seen-labels (quote ())))
    (eval '(draw-bomb-scene #f #f))
    (check-equal? (eval 'seen-round) 6)
    (check-not-false (member "50 FPS" (eval 'seen-labels)))
    (eval '(set-fps-visible! #f))
    (eval '(set! seen-labels (quote ())))
    (eval '(draw-bomb-scene #f #f))
    (check-false (member "50 FPS" (eval 'seen-labels)))))
