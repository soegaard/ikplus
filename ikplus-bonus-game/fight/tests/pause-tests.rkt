#lang racket/base

;;; Fight / Animated Pause Regression Tests

;; Checks that the pause dance uses publication boundaries without consuming fight time or losing the
;; fighters' original placement. A deterministic fight session is advanced with neutral controls,
;; with positions and facings captured before pause.
;;
;; Assertions follow entry, six-body publication, debounce cooldown, restoration and safety-freeze
;; behavior. They distinguish the continuing service/publication clocks from the held round clock,
;; catching accidental treatment of animated pause as either ordinary fighting or a completely
;; stopped renderer. Run the fixture through raco test; no controller or window interaction is
;; required.

(require rackunit "../bank.rkt" "../session.rkt" "../state.rkt")

; bank : fight-bank?
;   Original fighter poses and tables shared by the deterministic fight fixtures.
(define bank (load-fight-bank))

; neutral : (vectorof (integer-in 0 31))
;   Active-low neutral control codes for the original two human input slots.
(define neutral #(#x0f #x0f))

; step! : fight-state? -> fight-step?
;   Advances one 50 Hz fight service with neutral input for every player.
(define (step! s) (fight-service-step! s neutral))

(test-case "Pause enters after publication, draws six bodies, and retains fight time"
  (define s (make-fight-session bank #:effects? #f #:restart-effect? #f))
  (define original-x (for/vector ([f (in-vector (fight-state-fighters s))]) (fighter-x f)))
  (define original-facing (for/vector ([f (in-vector (fight-state-fighters s))])
                            (fighter-facing f)))
  (check-true (fight-request-pause! s))
  (for ([_ (in-range 20)] #:break (fight-pause-active? s)) (step! s))
  (check-true (fight-pause-active? s))
  (check-equal? (fight-state-pause-cooldown s) 25)
  (define held-time (fight-round-time (fight-state-round s)))
  (for ([_ (in-range 30)]) (step! s))
  (check-equal? (fight-round-time (fight-state-round s)) held-time)
  (check-equal? (length (fight-picture-bodies (fight-display-picture
                                               (fight-presented-frame s)))) 6)
  (check-equal? (map fight-body-slot (fight-picture-bodies
                                      (fight-display-picture (fight-presented-frame s))))
                '(2 2 1 1 0 0))
  (check-true (fight-request-pause! s))
  (for ([_ (in-range 20)] #:break (not (fight-pause-active? s))) (step! s))
  (check-false (fight-pause-active? s))
  (check-equal? (fight-state-pause-cooldown s) 25)
  (check-equal? (for/vector ([f (in-vector (fight-state-fighters s))]) (fighter-x
                                                                        f)) original-x)
  (check-equal? (for/vector ([f (in-vector (fight-state-fighters s))]) (fighter-facing f))
                original-facing)
  (check-false (fight-request-pause! s)))
