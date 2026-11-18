#lang racket/base

;;; Main
;; Runs the desktop command line and preserves the test-support launch entry point.

(module+ main
  (require "app/command-line.rkt")
  (run))

(module+ test-support
  (require "app/launch.rkt")
  (provide launch))
