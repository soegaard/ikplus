#lang racket/base

;;; IK+ / Desktop Entry Point

;; Starts the desktop game when executed as a program while keeping ordinary module loading free of
;; window creation. Application composition and command-line parsing live under app/ rather than in
;; this entry module.
;;
;; The main submodule loads app/command-line.rkt and calls run, which parses options and schedules
;; launch on the GUI eventspace. The test-support submodule re-exports launch from app/launch.rkt so
;; native tests can supply renderer settings, fixture services and inspection callbacks through the
;; same application entry point.
;;
;; This module owns no game state; each launch constructs an independent set of application components
;; and
;; resources for one window.

(module+ main
  (require "app/command-line.rkt")
  (run))

(module+ test-support
  (require "app/launch.rkt")
  (provide launch))
