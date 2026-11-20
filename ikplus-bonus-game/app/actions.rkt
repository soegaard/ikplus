#lang racket

;;; Application / User Command Coordination

;; Coordinates normalized keyboard/controller commands across application components. Input handling
;; supplies an action symbol and an optional key; this module decides which scene, pause, display or
;; audio operation to request. Device polling and held-key state remain in the input controller.
;;
;; make-game-actions captures explicit operations over one window's components. Its command record
;; contains dispatch-scene-action! and restart!. Restart consumes held input before replacing the
;; scene, preserving the release gate and restart trace order. Constructors only connect callbacks;
;; commands run after all components have been constructed.

(require racket/class
         "../fight/session.rkt"
         "../highscore/session.rkt")

(provide make-game-actions
         (struct-out game-actions))

(struct game-actions (dispatch-scene-action! restart!) #:transparent)
;; dispatch-scene-action! : (->* ((or/c #f symbol?)) ((or/c #f char? symbol?)) (or/c boolean? void?))
;;   Executes a normalized scene command, updating the corresponding model, diagnostics or window
;;   state.
;; restart! : (-> void?)
;;   Consumes held controls before asking the scene owner to perform its scene-specific restart.

; make-game-actions : #:advance-one! (-> void?) #:close-window! (-> void?) #:consume-scene-input! (->*
;     () (symbol?) void?) #:debug-window-ref (-> (or/c #f (is-a?/c frame%))) #:deflect-selected! (->
;     void?) #:enter-bomb! (-> void?) #:enter-bonus! (->* () (#:fallback? boolean?) void?)
;     #:enter-highscores! (->* () ((or/c symbol? exact-positive-integer?) #:origin (or/c 'manual
;     'campaign 'attract) #:handoff (or/c #f campaign-match-over? attract-score?)) void?)
;     #:enter-title! (->* () (#:automatic? boolean? #:setup (or/c #f player-setup?) #:reason (or/c
;     symbol? exact-positive-integer?) #:fresh? boolean?) void?) #:fight-ref (-> (or/c #f
;     fight-state?)) #:next-spawn! (-> void?) #:refresh-labels! (-> void?) #:restart-scene! (-> void?)
;     #:save-event-trace! (-> void?) #:score-session-ref (-> (or/c #f highscore-session?))
;     #:select-ball! (-> (integer-in 0 3) void?) #:set-fight-speed! (-> (integer-in 0 4) void?)
;     #:start-selected-game! (-> (or/c 'keyboard exact-positive-integer?) void?) #:toggle-collisions!
;     (-> void?) #:toggle-fps-visible! (-> void?) #:toggle-music! (-> void?) #:toggle-pause! (->
;     void?) #:toggle-player-hit! (-> void?) #:toggle-scenery! (-> void?) #:toggle-selection-box! (->
;     void?) #:toggle-sounds! (-> void?) -> game-actions?
;   Builds a command dispatcher that sequences requests to scene, input and display owners.
(define (make-game-actions #:advance-one! advance-one!
                           #:close-window! close-window!
                           #:consume-scene-input! consume-scene-input!
                           #:debug-window-ref debug-window-ref
                           #:deflect-selected! deflect-selected!
                           #:enter-bomb! enter-bomb!
                           #:enter-bonus! enter-bonus!
                           #:enter-highscores! enter-highscores!
                           #:enter-title! enter-title!
                           #:fight-ref fight-ref
                           #:next-spawn! next-spawn!
                           #:refresh-labels! refresh-labels!
                           #:restart-scene! restart-scene!
                           #:save-event-trace! save-event-trace!
                           #:score-session-ref score-session-ref
                           #:select-ball! select-ball!
                           #:set-fight-speed! set-fight-speed!
                           #:start-selected-game! start-selected-game!
                           #:toggle-collisions! toggle-collisions!
                           #:toggle-fps-visible! toggle-fps-visible!
                           #:toggle-music! toggle-music!
                           #:toggle-pause! toggle-pause!
                           #:toggle-player-hit! toggle-player-hit!
                           #:toggle-scenery! toggle-scenery!
                           #:toggle-selection-box! toggle-selection-box!
                           #:toggle-sounds! toggle-sounds!)

  ; dispatch-scene-action! : (or/c #f symbol?) [(or/c #f char? symbol?)] -> (or/c boolean? void?)
  ;   Executes a normalized scene command, updating the corresponding model, diagnostics or window
  ;   state.
  (define (dispatch-scene-action! action [key #f])
    (case action
      [(play) (start-selected-game! 'keyboard)]
      [(bonus) (enter-bonus!)]
      [(bomb) (enter-bomb!)]
      [(highscores) (enter-highscores!)]
      [(leave-score-browser)
       (when (highscore-browsing? (score-session-ref))
         (enter-title!))]
      [(belt)
       (when (fight-ref)
         (fight-report-belt! (fight-ref)))]
      [(trousers)
       (when (fight-ref)
         (fight-request-trousers! (fight-ref)))]
      [(speed) (set-fight-speed! (index-of '(f6 f7 f8 f9 f10) key))]
      [(title) (enter-title!)]
      [(close) (close-window!)]
      [(pause) (toggle-pause!)]
      [(pause-fire)
       (when (and (fight-ref) (fight-pause-active? (fight-ref)))
         (toggle-pause!))]
      [(pause-effects)
       (when (fight-ref)
         (fight-toggle-pause-effects! (fight-ref)))]
      [(step) (advance-one!)]
      [(next-spawn) (next-spawn!)]
      [(restart) (restart!)]
      [(outline) (toggle-selection-box!)]
      [(fps) (toggle-fps-visible!)]
      [(scenery) (toggle-scenery!)]
      [(collisions) (toggle-collisions!)]
      [(fighter-hit) (toggle-player-hit!)]
      [(sound) (toggle-sounds!)]
      [(music) (toggle-music!)]
      [(deflect) (deflect-selected!)]
      [(save-trace) (save-event-trace!)]
      [(diagnostics)
       (when (debug-window-ref)
         (define reopen? (not (send (debug-window-ref) is-shown?)))
         (send (debug-window-ref) show reopen?)
         (when reopen?
           (refresh-labels!)))]
      [(select) (select-ball! (- (char->integer key) (char->integer #\0)))]))

  ; restart! : -> void?
  ;   Consumes held controls before asking the scene owner to perform its scene-specific restart.
  (define (restart!)
    (consume-scene-input! 'restart)
    (restart-scene!))
  (game-actions dispatch-scene-action! restart!))
