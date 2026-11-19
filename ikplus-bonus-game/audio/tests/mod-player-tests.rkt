#lang racket/base

;;; Audio / MOD Sequencing Fixtures

;; Checks the supported MOD subset using a small binary score constructed in the test. Its two
;; patterns combine a looping sample, volume cut, break into a nonzero row and jump to the beginning,
;; making control-flow boundaries observable in generated samples.
;;
;; The fixture is parsed through a temporary file so validation and playback use the public load-mod
;; path. Tests check tracker timing, sample loops and order control, then verify one-pass completion
;; on revisited rows, order-list exhaustion and F00. Truncated or malformed pattern/sample data must
;; fail before streaming.
;;
;; Run with raco test; temporary files are removed even on parsing failure, and no audio device is
;; opened.

(require rackunit racket/file
         "../mod-player.rkt")

;; Two patterns with a looping sample, a cut, a break into a nonzero row,
;; and a jump back to the start. The tempo and speed are set independently.

; fixture : -> bytes?
;   Two patterns with a looping sample, a cut, a break into a nonzero row, and a jump back to the
;   start.
(define (fixture)
  (define data (make-bytes (+ 1084 (* 2 1024) 8)))
  (define (cell! pattern row channel lead period command parameter)
    (define offset (+ 1084 (* pattern 1024) (* row 16) (* channel 4)))
    (bytes-copy! data offset (bytes lead period command parameter)))
  (bytes-copy! data 1080 #"M.K.")
  (bytes-copy! data 42 (bytes 0 4 0 64 0 1 0 2))
  (bytes-copy! data 950 (bytes 2 #x7F 0 1))
  (cell! 0 0 0 4 0 #x1F 2)
  (cell! 0 0 3 0 0 #x0F 150)
  (cell! 0 1 0 0 0 #x0C 0)
  (cell! 0 1 1 0 0 #x0D 5)
  (cell! 1 5 0 4 0 #x0C 32)
  (cell! 1 5 3 0 0 #x0B 0)
  (bytes-copy! data (+ 1084 (* 2 1024)) (bytes 16 16 32 32 32 32 96 96))
  data)

; read-fixture : bytes? -> mod-score?
;   Loads test bytes through a temporary MOD file and deletes the file even if parsing fails.
(define (read-fixture data)
  (define path (make-temporary-file "ikplus-mod-~a.mod"))
  (dynamic-wind
   void
   (lambda ()
     (call-with-output-file path (lambda (out) (write-bytes data out)) #:exists 'truncate)
     (load-mod path))
   (lambda () (delete-file path))))

(module+ test
  (test-case "MOD clock, sample loop, volume and order control"
    (define player (make-mod-player (read-fixture (fixture))))
    (define actual
      (for/list ([i (in-range 4801)]
                 #:do [(define-values (left c1 c2 c3) (mod-next-frame! player))]
                 #:when (memv i '(0 128 1599 1600 3199 3200 4800)))
        (list left c1 c2 c3)))
    (check-equal? actual '((4096 0 0 0) (8192 0 0 0) (8192 0 0 0)
                                        (0 0 0 0) (0 0 0 0) (2048 0 0 0)
                                        (4096 0 0 0)))
    (check-equal? (mod-player-frame player) 4801))

  (test-case "One-pass playback finishes on the loop, order-list end, or F00"
    (for ([ending (in-list '((#x0B 4800) (#x0D 4800) (#x0F 3200)))])
      (define data (fixture))
      ;; Change the last row's B00 to D00 (past the last order) or F00.
      (bytes-set! data (+ 1084 1024 (* 16 5) (* 4 3) 2) (car ending))
      (define frames (cadr ending))
      (define player (make-mod-player (read-fixture data) #:loop? #f))
      (for ([_ (in-range frames)])
        (define-values (c0 c1 c2 c3) (mod-next-frame! player))
        (void))
      (check-false (mod-player-finished? player))
      (check-equal? (call-with-values (lambda () (mod-next-frame! player)) list)
                    '(0 0 0 0))
      (check-true (mod-player-finished? player))
      (check-equal? (mod-player-frame player) frames)))

  (test-case "MOD validates the pattern and sample data before streaming"
    (define data (fixture))
    (check-exn #rx"does not match the header"
               (lambda () (read-fixture (subbytes data 0 (sub1 (bytes-length data))))))
    (bytes-set! data (+ 1084 2) #x11)
    (check-exn #rx"unsupported effect 102 in pattern 0, row 0"
               (lambda () (read-fixture data)))))
