#lang racket/base

;;; Application / Launch Parsing Tests

;; Checks launch defaults and option combinations without creating native resources. A helper reads
;; values from the launch-command's sorted keyword/value lists, keeping assertions independent of
;; keyword ordering.
;;
;; Cases cover sound, gain, title and solo defaults; requested game settings surviving parsing;
;; renderer selection for captures; and rejection of incompatible direct modes. Tests call the pure
;; parser/selection functions rather than app/launch.rkt, so they remain safe in the ordinary
;; headless test group.
;;
;; Run with raco test. A failure identifies a configuration contract change before window, controller
;; or audio startup is attempted.

(require rackunit racket/list "../options.rkt")

; option : launch-command? keyword? -> any/c
;   Looks up a parsed launch argument by its position in the matching keyword list.
(define (option command key)
  (list-ref (launch-command-arguments command)
            (index-of (launch-command-keywords command) key)))

(test-case "Launch defaults preserve sound, title, one player and gain"
  (define command (parse-launch-command #()))
  (check-equal? (take (launch-command-positional command) 4) '(auto auto #f #f))
  (check-true (option command '#:sound?))
  (check-true (option command '#:music?))
  (check-equal? (option command '#:audio-gain) 1/4)
  (check-equal? (option command '#:players) 1)
  (check-false (option command '#:skip-title?)))

(test-case "Requested game settings survive command parsing"
  (define command (parse-launch-command
                   #("--fight" "--players" "2" "--fullscreen" "--christmas" "--mute")))
  (check-true (option command '#:fight?))
  (check-true (option command '#:christmas?))
  (check-equal? (option command '#:players) 2)
  (check-false (option command '#:sound?))
  (check-true (list-ref (launch-command-positional command) 3)))

(test-case "Capture selection and incompatible direct modes are validated"
  (define command (parse-launch-command #("--bird-capture")))
  (check-eq? (car (launch-command-positional command)) 'raster)
  (check-true (list-ref (launch-command-positional command) 6))
  (check-true (list-ref (launch-command-positional command) 7))
  (for ([arguments (in-list '(#("--fight" "--bomb") #("--players" "4")
                                                    #("--ambient-capture" "--bird-capture")
                                                    #("--bomb-difficulty" "3")
                                                    #("--christmas"
                                                      "--periscope-capture")))])
    (check-exn exn:fail? (lambda () (parse-launch-command arguments)))))
