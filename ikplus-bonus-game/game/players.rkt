#lang racket/base

;;; Game / Player Slots and Rule Validation

;; Defines the shared roster conventions used by startup, input assignment and fight progression.
;; Human counts range from one to three, and slots always follow white, red, blue order. Solo play
;; uses original campaign elimination; local multiplayer retains its human participants.
;;
;; Rosters are three-element vectors of human flags, normalized to immutable vectors. Control
;; snapshots carry five-bit integers: the low four direction bits are active-low and bit 4 is
;; active-high Fire. Two-element legacy snapshots receive a neutral blue entry when permitted; an
;; active third human requires its own input.
;;
;; player-roster, player-rules and player-color derive settings from counts or slots.
;; validate-player-options rejects unsupported launch combinations. normalize-roster and
;; normalize-player-codes validate the vectors at subsystem boundaries rather than leaving malformed
;; input to individual fighter routines.

(provide player-count? player-roster player-rules player-color validate-player-options
         normalize-roster normalize-player-codes)

; player-count? : any/c -> any/c
;   Accepts exact integer human-player counts from one through three.
(define (player-count? n) (and (exact-integer? n) (<= 1 n 3)))

; player-roster : any/c -> any/c
;   Builds the white, red and blue human flags for the requested number of players.
(define (player-roster count)
  (case count
    [(1) '#(1 0 0)] [(2) '#(1 1 0)] [(3) '#(1 1 1)]
    [else (raise-argument-error 'player-roster "player count from 1 to 3" count)]))

; player-rules : any/c -> symbol?
;   Selects original elimination rules for solo play and persistent local-player rules for
;   multiplayer.
(define (player-rules count) (if (= count 1) 'retail 'local))

; player-color : any/c -> any/c
;   Returns the displayed gi color name for a fighter slot: white, red or blue.
(define (player-color slot) (vector-ref '#("WHITE" "RED" "BLUE") slot))

; validate-player-options : any/c any/c boolean? -> void?
;   Rejects invalid player counts and multiplayer combinations with practice, capture or disabled
;   controllers.
(define (validate-player-options count controller-mode practice-or-capture?)
  (unless (player-count? count)
    (raise-user-error 'ikplus "--players must be 1, 2, or 3"))
  (when (> count 1)
    (when practice-or-capture?
      (raise-user-error 'ikplus "practice and scenery capture options require --players 1"))
    (when (eq? controller-mode 'off)
      (raise-user-error 'ikplus "local multiplayer needs --controller auto"))))

; normalize-roster : any/c any/c -> vector?
;   Validates human flags against the selected rules and returns an immutable three-slot vector.
(define (normalize-roster humans rules)
  (define allowed
    (case rules
      [(retail) '(#(1 0 0) #(0 1 0) #(1 1 0) #(0 0 0))]
      [(local) '(#(1 1 0) #(1 1 1))]
      [else (raise-argument-error 'make-fight-session "'retail or 'local" rules)]))
  (define flags (if (list? humans) (list->vector humans) humans))
  (unless (member flags allowed)
    (raise-arguments-error 'make-fight-session "invalid human roster for these rules"
                           "rules" rules "humans" humans))
  (vector->immutable-vector flags))

; normalize-player-codes : any/c any/c boolean? -> any/c
;   Validates five-bit controller codes and adds a neutral blue code when only two inputs are
;   supplied.
(define (normalize-player-codes who codes blue-human?)
  (unless (and (vector? codes)
               (or (= (vector-length codes) 3)
                   (and (not blue-human?) (= (vector-length codes) 2)))
               (for/and ([code (in-vector codes)])
                 (and (exact-integer? code) (<= 0 code 31))))
    (raise-argument-error who
                          (if blue-human? "three controller codes from 0 to 31"
                              "two or three controller codes from 0 to 31")
                          codes))
  (if (= (vector-length codes) 3) codes
      (vector (vector-ref codes 0) (vector-ref codes 1) #x0f)))
