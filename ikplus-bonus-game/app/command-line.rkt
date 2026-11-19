#lang racket/base

;;; Application / GUI Launch Dispatch

;; Bridges command-line execution to the desktop eventspace. Parsing is delegated to options.rkt so
;; invalid arguments are rejected before a launch callback creates native resources.
;;
;; The exported run function obtains a launch-command, which contains positional values and matching
;; sorted keyword/value lists. It then queues invoke-launch-command on the GUI eventspace with
;; app/launch.rkt's launch procedure.
;;
;; This small module deliberately owns no game loop or scene state. main.rkt calls it only from its
;; main submodule, while native tests can invoke the launcher directly with injected services.

(require racket/gui/base "launch.rkt" "options.rkt")
(provide run)

; run : -> run?
;   Parses the command line and queues launch on the GUI eventspace.
(define (run)
  (define command (parse-launch-command))
  (queue-callback (lambda () (invoke-launch-command launch command)) #f))
