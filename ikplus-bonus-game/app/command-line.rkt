#lang racket/base

;;; App / Command Line
;; Schedules the parsed launch command on the GUI eventspace.
(require racket/gui/base "launch.rkt" "options.rkt")
(provide run)

; run : -> run?
;   Parses the command line and queues launch on the GUI eventspace.
(define (run)
  (define command (parse-launch-command))
  (queue-callback (lambda () (invoke-launch-command launch command)) #f))
