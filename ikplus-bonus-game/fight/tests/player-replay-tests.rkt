#lang racket/base

;;; Fight / Scoring Input Replay

;; Runs a deterministic keyboard-direction control sequence through a real fight session to check
;; that player input can still score and qualify white for another round. The replay uses the
;; packaged fighter bank and the same five-bit control encoding consumed by normal service ticks.
;;
;; The test observes model contact, score and progression rather than rendered pixels. It therefore
;; covers the connection between input translation, animation, hit detection and round results that
;; isolated lookup tests cannot establish. Run with raco test; no physical keyboard events or GUI are
;; needed.

(require rackunit racket/list
         "../bank.rkt" "../contact.rkt" "../session.rkt" "../state.rkt")

(test-case "Keyboard-direction replay scores with white and qualifies for the next round"
  ;; Fixed desktop seed and joystick bytes for a bow, right walk, then
  ;; repeated down-right shin kicks. This goes through the ordinary fight
  ;; service; the test never injects points, moves or a hit.
  (define s (make-fight-session (load-fight-bank) #:seed 49))
  (define r (fight-state-round s))
  (define hits '())
  (for ([tick (in-range 1050)] #:break (not (eq? (fight-round-phase r) 'fight)))
    (define code
      (cond [(< tick 76) #x0f] [(< tick 190) 7]
            [(< (modulo tick 35) 23) 5] [else #x0f]))
    (fight-service-step! s (vector code #x0f)
                         #:trace (lambda (kind value)
                                   (when (eq? kind 'contact)
                                     (set! hits (cons value hits))))))
  (check-eq? (fight-round-phase r) 'recover)
  (check-equal? (map (lambda (h) (list (fight-contact-attacker h) (fight-contact-target h)
                                       (fight-contact-class h)))
                     (reverse hits))
                '((2 0 2) (0 2 2) (0 2 2) (0 1 2)))
  (check-equal? (fight-round-standings r) '(0 2 1))
  (for ([_ (in-range 800)] #:break (= (fight-round-number r) 2))
    (fight-service-step! s #(#x0f #x0f)))
  (check-equal? (fight-round-number r) 2)
  (check-equal? (fighter-human (fighter-at s 0)) 1)
  (check-equal? (fighter-points (fighter-at s 0)) 0)
  (check-true (> (fighter-total-score (fighter-at s 0)) #x1200)))
