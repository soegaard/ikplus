#lang racket/base

;;; Application / GUI Launch Dispatch

;; Bridges command-line execution to the desktop eventspace. Parsing is delegated to options.rkt
;; before the GUI is loaded, so help and invalid arguments work in terminals without a display.
;;
;; The exported run function obtains a launch-command, which contains positional values and matching
;; sorted keyword/value lists. It then queues invoke-launch-command on the GUI eventspace with
;; app/launch.rkt's launch procedure.
;;
;; This small module deliberately owns no game loop or scene state. main.rkt calls it only from its
;; main submodule, while native tests can invoke the launcher directly with injected services.

(require racket/runtime-path "options.rkt")
(provide run)

; launch-module : path?
;   Locates the native application composition module loaded after parsing succeeds.
(define-runtime-path launch-module "launch.rkt")

; run : -> void?
;   Parses the command line, then queues launch on the GUI eventspace.
(define (run)
  (define command (parse-launch-command))
  (define queue-callback (dynamic-require 'racket/gui/base 'queue-callback))
  (define launch (dynamic-require launch-module 'launch))
  (queue-callback (lambda () (invoke-launch-command launch command)) #f))
