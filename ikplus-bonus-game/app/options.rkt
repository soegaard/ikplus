#lang racket

;;; Application / Pure Launch Configuration

;; Parses and validates startup settings without opening a window, controller or audio device. This
;; keeps command-line errors and default selection testable separately from native application
;; startup.
;;
;; launch-command stores positional arguments plus sorted keyword and value lists for keyword-apply.
;; Options cover rendering/backend, initial scene, players/devices, audio, Christmas mode, tracing
;; and reference captures. Validation rejects incompatible direct modes, multiplayer combinations and
;; seasonal reference captures. initial-scene gives capture/preview requests precedence over ordinary
;; title/fight selection.
;;
;; parse-launch-command accepts an argument vector and returns the command value.
;; invoke-launch-command applies it to a supplied launcher, enabling tests to inspect arguments
;; without launching. check-christmas-options exposes the capture/theme compatibility check.

(provide initial-scene)

; initial-scene : boolean? boolean? boolean? boolean? [boolean?] -> symbol?
;   Selects bonus, fight or title from the launch flags; capture flags take precedence.
(define (initial-scene skip-title? periscope? ambient-capture? ambient-preview? [fight? #f])
  (cond [(or skip-title? periscope? ambient-capture? ambient-preview?) 'bonus]
        [fight? 'fight]
        [else 'title]))

(provide check-christmas-options)

; check-christmas-options : boolean? boolean? boolean? boolean? -> void?
;   Rejects seasonal rendering during reference captures and scenery previews.
(define (check-christmas-options enabled? preview? periscope? ambient?)
  (when (and enabled? (or preview? periscope? ambient?))
    (raise-user-error 'ikplus
                      "--christmas conflicts with scenery previews and reference captures")))

(require racket/cmdline "../game/players.rkt" "../input/controller.rkt"
         "../highscore/store.rkt")
(provide parse-launch-command invoke-launch-command (struct-out launch-command))

(struct launch-command (positional keywords arguments) #:transparent)
;; positional : list?
;;   Launch arguments in positional order.
;; keywords : (listof keyword?)
;;   Sorted launch keyword list.
;; arguments : list?
;;   Values paired one-for-one with keywords.

; invoke-launch-command : procedure? launch-command? -> any/c
;   Applies the parsed positional arguments and sorted keyword/value pairs to a launcher.
(define (invoke-launch-command launch command)
  (keyword-apply launch (launch-command-keywords command)
                 (launch-command-arguments command) (launch-command-positional command)))

; parse-launch-command : [(vectorof string?)] -> launch-command?
;   Validates CLI flags and returns their launch arguments without opening devices or windows.
(define (parse-launch-command [arguments (current-command-line-arguments)])
  (parameterize ([current-command-line-arguments arguments])
    (define selected-renderer 'auto)
    (define selected-backend 'auto)
    (define selected-trace-path #f)
    (define selected-audio-trace-path #f)
    (define selected-audio-gain 1/4)
    (define selected-music? #t)
    (define selected-music-gain 1)
    (define selected-sound? #t)
    (define selected-skip-title? #f)
    (define selected-fight? #f)
    (define selected-demo? #f)
    (define selected-highscores? #f)
    (define selected-scores-file #f)
    (define selected-bomb? #f)
    (define selected-bomb-difficulty 0)
    (define selected-bomb-seed #x1988)
    (define selected-player-count 1)
    (define selected-controller 'auto)
    (define selected-controller-guid #f)
    (define selected-controller-mappings #f)
    (define selected-fight-speed 2)
    (define selected-fight-seed #x1988)
    (define selected-fullscreen? #f)
    (define selected-christmas? #f)
    (define selected-auto-periscope-capture? #f)
    (define selected-auto-ambient-capture? #f)
    (define selected-auto-bird-capture? #f)
    (define selected-auto-pacman-capture? #f)
    (define selected-auto-leaf-capture? #f)
    (define selected-auto-regular-ambient-capture? #f)
    (define selected-ambient #f)
    (command-line
     #:once-each
     [("--renderer") mode "auto, raster, or gpu (auto chooses Metal on macOS)"
                     (set! selected-renderer (string->symbol mode))]
     [("--backend") mode "auto, metal, opengl, or direct3d (GPU only)"
                    (set! selected-backend (string->symbol mode))]
     [("--gui-events") path
                       "Save a bounded GUI event trace to the given new CSV file on game exit"
                       (set! selected-trace-path path)]
     [("--audio-trace") path "Record a five-second sound trace when R is pressed"
                        (set! selected-audio-trace-path path)]
     [("--audio-gain") gain "Sound volume from 0 to 1 when enabled (default 0.25)"
                       (define value (string->number gain))
                       (unless (and (real? value) (<= 0 value 1))
                         (raise-user-error 'ikplus "--audio-gain must be a number between 0 and 1"))
                       (set! selected-audio-gain value)]
     [("--mute") "Start with sound off"
                 (set! selected-sound? #f)]
     [("--no-music") "Start without music; effects remain enabled"
                     (set! selected-music? #f)]
     [("--music-gain") gain "Music volume from 0 to 1 (default 1)"
                       (define value (string->number gain))
                       (unless (and (real? value) (<= 0 value 1))
                         (raise-user-error 'ikplus "--music-gain must be a number between 0 and 1"))
                       (set! selected-music-gain value)]
     [("--fullscreen") "Start the game window in native fullscreen mode"
                       (set! selected-fullscreen? #t)]
     [("--christmas") "Start with the Christmas theme enabled"
                      (set! selected-christmas? #t)]
     [("--players") count "Choose 1, 2, or 3 human players (default 1)"
                    (set! selected-player-count (string->number count))]
     [("--controller") mode "auto, or off for keyboard only"
                       (set! selected-controller (string->symbol mode))]
     [("--controller-guid") guid "Only allow controllers with this SDL GUID"
                            (set! selected-controller-guid guid)]
     [("--controller-mappings") path "Load additional SDL3 controller mappings"
                                (set! selected-controller-mappings path)]
     [("--skip-title") "Start directly in ball-and-shield practice"
                       (set! selected-skip-title? #t)]
     [("--fight") "Start the solo campaign or open multiplayer setup"
                  (set! selected-fight? #t)]
     [("--demo") "Start the idle loop at the computer fight"
                 (set! selected-demo? #t)]
     [("--high-scores") "Open the Amiga Top 50 browser"
                        (set! selected-highscores? #t)]
     [("--high-scores-file") path "Read and save the Top 50 at this path"
                             (set! selected-scores-file path)]
     [("--bomb") "Start bomb bonus practice without the title"
                 (set! selected-bomb? #t)]
     [("--bomb-difficulty") value "Bomb difficulty from 0 to 7"
                            (define parsed (string->number value))
                            (unless (and (exact-integer? parsed) (<= 0 parsed 7))
                              (raise-user-error 'ikplus "--bomb-difficulty must be 0..7"))
                            (set! selected-bomb-difficulty parsed)]
     [("--bomb-seed") value "Unsigned 32-bit bomb practice seed"
                      (define parsed (string->number value))
                      (unless (and (exact-nonnegative-integer? parsed) (<= parsed #xffffffff))
                        (raise-user-error 'ikplus "--bomb-seed must be an unsigned 32-bit integer"))
                      (set! selected-bomb-seed parsed)]
     [("--fight-speed") speed "Fight speed from 0 to 4 (default 2)"
                        (define value (string->number speed))
                        (unless (memv value '(0 1 2 3 4))
                          (raise-user-error 'ikplus "--fight-speed must be an integer from 0 to 4"))
                        (set! selected-fight-speed value)]
     [("--fight-seed") seed "Unsigned 32-bit seed for the fight"
                       (define value (string->number seed))
                       (unless (and (exact-nonnegative-integer? value) (<= value #xffffffff))
                         (raise-user-error 'ikplus
                                           "--fight-seed must be an unsigned 32-bit integer"))
                       (set! selected-fight-seed value)]
     [("--periscope-capture")
      "Show all eight periscope scripts, capture 512 animation frames, then exit"
      (set! selected-auto-periscope-capture? #t)]
     [("--ambient-capture")
      "Capture 1024 frames of every fish, spider and crawler location, then exit"
      (set! selected-auto-ambient-capture? #t)
      (set! selected-auto-regular-ambient-capture? #t)]
     [("--bird-capture")
      "Capture 1024 frames of all eight retail bird sites and four variants, then exit"
      (set! selected-auto-ambient-capture? #t)
      (set! selected-auto-bird-capture? #t)]
     [("--pacman-capture")
      "Capture 256 frames of all four original Pac-Man passes, then exit"
      (set! selected-auto-ambient-capture? #t)
      (set! selected-auto-pacman-capture? #t)]
     [("--leaf-eater-capture")
      "Capture 768 frames of retail crawler leaf erasure and control paths, then exit"
      (set! selected-auto-ambient-capture? #t)
      (set! selected-auto-leaf-capture? #t)]
     [("--ambient") kind "Begin with fish, spider, crawler, leaf-eater, bird or pacman"
                    (unless (member kind '("fish" "spider" "crawler" "leaf-eater" "bird" "pacman"))
                      (raise-user-error 'ikplus
                                        "--ambient must be fish, spider, crawler, leaf-eat\
er, bird or \
pacman"))
                    (set! selected-ambient (string->symbol kind))]
     #:args () (void))
    (validate-player-options selected-player-count selected-controller
                             (or selected-skip-title? selected-bomb? selected-ambient
                                 selected-auto-periscope-capture?
                                 selected-auto-ambient-capture?))
    (check-christmas-options selected-christmas? selected-ambient
                             selected-auto-periscope-capture? selected-auto-ambient-capture?)
    (when (or (and selected-auto-periscope-capture?
                   selected-auto-ambient-capture?)
              (> (length (filter values
                                 (list selected-auto-regular-ambient-capture?
                                       selected-auto-bird-capture?
                                       selected-auto-pacman-capture?
                                       selected-auto-leaf-capture?))) 1))
      (raise-user-error 'ikplus
                        "choose only one capture: periscope, ambient, bird, pacman or leaf-eater"))
    (when (and selected-fight?
               (or selected-skip-title? selected-ambient
                   selected-auto-periscope-capture? selected-auto-ambient-capture?))
      (raise-user-error 'ikplus "--fight conflicts with direct bonus and scenery options"))
    (when (and selected-highscores?
               (or selected-fight? selected-bomb? selected-skip-title? selected-ambient
                   selected-auto-periscope-capture? selected-auto-ambient-capture?))
      (raise-user-error 'ikplus
                        "--high-scores conflicts with other direct scene or capture options"))
    (when (and selected-demo?
               (or selected-fight? selected-highscores? selected-bomb?
                   selected-skip-title? selected-ambient
                   selected-auto-periscope-capture? selected-auto-ambient-capture?))
      (raise-user-error 'ikplus "--demo conflicts with other direct scene or capture options"))
    (when (and selected-bomb?
               (or selected-fight? selected-skip-title? selected-ambient
                   selected-auto-periscope-capture? selected-auto-ambient-capture?))
      (raise-user-error 'ikplus "--bomb conflicts with other direct scene or capture options"))
    (when (and (not selected-bomb?)
               (or (not (= selected-bomb-difficulty 0))
                   (not (= selected-bomb-seed #x1988))))
      (raise-user-error 'ikplus "bomb tuning options require --bomb"))
    (define-values (guid mapping-path)
      (normalize-controller-options selected-controller selected-controller-guid
                                    selected-controller-mappings))
    (launch-command
     (list (if (and (or selected-auto-periscope-capture?
                        selected-auto-ambient-capture?)
                    (eq? selected-renderer 'auto))
               'raster selected-renderer)
           selected-backend
           selected-trace-path
           selected-fullscreen?
           selected-auto-periscope-capture?
           selected-ambient
           selected-auto-ambient-capture?
           selected-auto-bird-capture?
           selected-auto-pacman-capture?
           selected-auto-leaf-capture?)
     (list '#:audio-gain '#:audio-trace '#:bomb-difficulty '#:bomb-seed '#:bomb?
           '#:christmas? '#:controller '#:controller-guid '#:controller-mappings '#:demo?
           '#:fight-seed '#:fight-speed '#:fight? '#:high-scores-file '#:high-scores?
           '#:music-gain '#:music? '#:players '#:skip-title? '#:sound?)
     (list selected-audio-gain
           selected-audio-trace-path
           selected-bomb-difficulty
           selected-bomb-seed
           selected-bomb?
           selected-christmas?
           selected-controller
           guid
           mapping-path
           selected-demo?
           selected-fight-seed
           selected-fight-speed
           selected-fight?
           (or selected-scores-file (default-highscore-path))
           selected-highscores?
           selected-music-gain
           selected-music?
           selected-player-count
           selected-skip-title?
           selected-sound?))))
