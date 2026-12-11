#lang racket/base

;;; Title / Original Animation Regression Tests

;; Checks the title's extracted assets, planar operations and staged timing against reconstruction
;; fixtures. Tests use the validated bank and deterministic random inputs, with pixel/card digests
;; where exact bitplane output matters.
;;
;; Cases cover transparent panel overlays, palette publication and copper rows, help-stream
;; termination, particle rejection sampling, puzzle reveal/slide/split edges, preview AI aliases and
;; miniature reduction/mirroring. The preview must advance every five VBlanks. Full-cycle replays
;; check every script stage and closing visit, with and without RGBA conversion, proving
;; repaint-independent progression and reset reproducibility.
;;
;; Run with raco test. Additional routing/release checks prevent held keys carrying across scene
;; changes, and damaged-asset tests verify that the packaged loader fails cleanly without needing a
;; research checkout.

(require "../../app/options.rkt" "../../input/scene-actions.rkt")

(require rackunit racket/file racket/runtime-path racket/list racket/vector
         "../bank.rkt" "../model.rkt" "../planar.rkt" "../palette.rkt" "../panels.rkt"
         "../particles.rkt" "../puzzle.rkt" "../fighter-preview.rkt" "../../game/random.rkt"
         "../replicas.rkt" "../../input/keyboard.rkt")

; bank : title-bank?
;   Validated original title artwork and tables shared by the title animation checks.
(define bank (load-title-bank))

; assets : path?
;   Title asset directory used for binary-bank and animation regression fixtures.
(define-runtime-path assets "../../assets/title")

; digest : bytes? -> string?
;   Encodes a SHA-256 digest as 64 lowercase hexadecimal digits for fixture comparisons.
(define (digest data)
  (apply string-append
         (for/list ([b (in-bytes (sha256-bytes data))])
           (define s (number->string b 16))
           (if (< b 16) (string-append "0" s) s))))

; card-digest : bytes? -> string?
;   Hashes the four bitplanes covering the 160-by-78-pixel puzzle card.
(define (card-digest screen)
  (digest
   (apply bytes-append
          (for*/list ([row (in-range 61 139)] [plane (in-range 4)])
            (define at (planar-offset row plane 10))
            (subbytes screen at (+ at 20))))))

(test-case "prepared panels honor transparent zero and the lower-credit boundary row"
  (define screen (make-bytes raster-bytes #xff))
  (define art (make-bytes 32160 0))
  (bytes-set! art (planar-offset 200 1 0) #xff)
  (title-lower-credits! screen art)
  (check-equal? (bytes-ref screen (planar-offset 141 0 10)) #xff)
  (check-equal? (bytes-ref screen (planar-offset 142 0 10)) 0)
  (check-equal? (bytes-ref screen (planar-offset 142 1 10)) #xff)
  (check-equal? (bytes-ref screen (planar-offset 142 2 10)) 0)
  (title-isolated-credits! screen art void)
  (check-equal? (bytes-ref screen (planar-offset 142 1 10)) 0)
  (check-equal? (bytes-ref screen (planar-offset 40 3 10)) 0)
  (bytes-set! art (planar-offset 120 1 0) #x40)
  (title-isolated-credits! screen art void)
  (check-equal? (bytes-ref screen (planar-offset 62 3 10)) #x40))

(test-case "palette publication separates RAM from immediate writes and preserves fade metadata"
  (define p (make-title-palette bank))
  (define colors (make-vector 16 0))
  (vector-set! colors 13 #xa002)
  (palette-install! p colors)
  (check-equal? (vector-ref (title-palette-visible p) 13) 0)
  (check-false (palette-fade! p (make-vector 16 0) 1))
  (check-equal? (vector-ref (title-palette-current p) 13) #xa001)
  (palette-publish! p (title-palette-current p))
  (check-false (palette-fade! p (make-vector 16 0) 1))
  (check-equal? (vector-ref (title-palette-visible p) 13) #xa001)
  (check-true (palette-fade! p (make-vector 16 0) 1))
  (palette-direct! p 13 #x7020)
  (check-equal? (vector-ref (title-palette-visible p) 13) #x7020))

(test-case "Copper band uses visible line $34 as row zero and persists after the last MOVE"
  (define p (make-title-palette bank))
  (define initial (make-vector 16 0))
  (define screen (make-bytes raster-bytes 0))
  (define rgba (make-bytes (* 320 200 4)))
  (vector-set! initial 1 #xfff)
  (vector-set! initial 8 #x00f)
  (palette-publish! p initial)
  (palette-set-wipe! p #x23)
  (for ([y (in-range 200)])
    (bytes-set! screen (planar-offset y 0 0) #x80)
    (bytes-set! screen (planar-offset y 3 0) #x40))
  (palette-write-rgba! p screen rgba)
  (define (pixel x y)
    (define start (* 4 (+ x (* y 320))))
    (subbytes rgba start (+ start 4)))
  (check-equal? (pixel 0 35) (bytes 255 255 255 255))
  (check-equal? (pixel 0 36) (bytes 102 0 0 255))
  (check-equal? (pixel 0 37) (bytes 85 0 0 255))
  (check-equal? (pixel 0 44) (bytes 0 0 0 255))
  (check-equal? (pixel 1 44) (bytes 0 0 255 255)))

(test-case "the R66 help timeline consumes 154 words and completes before the last token rotates"
  (define p (make-title-palette bank))
  (define prefix (title-bank-words bank 'TitleHelpColorLeadIn))
  (define stream (title-bank-words bank 'TitleHelpColorStream))
  (define rotations 0)
  (for ([visit (in-range 1 911)])
    (define cursor (title-palette-help-cursor p))
    (define rotating? (and (< cursor 154) (positive? (title-palette-help-cycles p))
                           (= (bitwise-and (title-palette-help-delay p) 15) 1)))
    (define done? (palette-step-help! p prefix stream))
    (check-equal? done? (= visit 910))
    (when rotating?
      (check-equal? (title-palette-help-cursor p) cursor)
      (set! rotations (add1 rotations))))
  (check-equal? (title-palette-help-cursor p) 154)
  (check-equal? (title-palette-help-cycles p) 3)
  (check-equal? (title-palette-help-steps p) 8)
  (check-equal? rotations 144))

(test-case "particle rejection uses the signed low product and samples the source pattern order"
  (define draws 0)
  (define rng
    (make-title-random 0 (lambda ()
                           (set! draws (add1 draws))
                           (cond [(<= draws 2) 0] [(odd? draws) #x8000] [else #x8070]))))
  (define points (make-particles))
  (particles-reset! points bank rng 1)
  (check-equal? draws 602)
  (check-equal? (for/list ([p (in-vector points 0 4)])
                  (list (particle-x p) (particle-y p) (particle-dx p) (particle-dy p)))
                '((13440 5120 -128 -72) (13440 5120 -128 -72)
                                        (6400 5120 -128 -72) (6400 5120 -128 -72)))
  (define first (vector-ref points 0))
  (set-particle-x! first #x1540)
  (define screen (make-bytes raster-bytes))
  (particles-step! points bank screen 299)
  (check-equal? (particle-x first) #x1540)
  (check-equal? (particle-dx first) 128)
  (define later (vector-ref points 25))
  (define old (particle-x later))
  (particles-step! points bank screen 300)
  (check-equal? (particle-x later) old)
  (check-exn #rx"random draw budget"
             (lambda () (particles-reset! points bank (make-title-random 0 (lambda
                                                                               () 0)) 0))))

(test-case "puzzle reveal and strip schedules match the R66 card hashes"
  ;; R66 title-puzzle-contracts.json, model_checks.reveal and .schedules.
  (define reveal-hashes
    '("e882de0569e4a2fa11591c0d07baf58778cc4cc45c834663af5d320c560bc89c"
      "7fde0f213f004aef1a979f3c2801337e79c9cf0df57d801de5982aef9d5c387e"))
  (for ([layout (in-list '(A B))]
        [reveal-hash (in-list reveal-hashes)]
        [steps (in-list '(203 216))])
    (define screen (make-bytes raster-bytes))
    (define p (make-puzzle bank))
    (puzzle-reset! p 7)
    (for ([i (in-range 60)])
      (check-equal? (puzzle-reveal! p screen bank layout) (= i 59)))
    (check-equal? (card-digest screen) reveal-hash)
    (for ([_ (in-range steps)]) (check-false (puzzle-slide! p screen layout)))
    (check-true (puzzle-slide! p screen layout))
    (check-equal? (card-digest screen)
                  "24a72cb73ba8a1d95105073e948781243dcc89429475eb7e635f0adae3777e44")))

(test-case "split keeps the second plane's extra source row and zeros its inner edge"
  (define screen (make-bytes raster-bytes))
  (define p (make-puzzle bank))
  (define at (lambda (y) (planar-offset y 2 10)))
  (bytes-set! screen (at 139) 193)
  (bytes-set! screen (at 61) 17)
  (for ([i (in-range 160)])
    (check-equal? (puzzle-split! p screen i) (= 159 i)))
  (check-equal? (bytes-ref screen (at 139)) 193)
  (check-equal? (bytes-ref screen (at 101)) 193)
  (check-equal? (bytes-ref screen (at 100)) 0)
  (check-equal? (bytes-ref screen (at 61)) 0))

(test-case "preview starts in the original positions and preserves the title setup alias"
  (define preview (make-fighter-preview bank))
  (define rng (make-title-random 0 (lambda () 1)))
  (fighter-preview-reset! preview rng)
  (fighter-preview-release! preview)
  (define snapshot (fighter-preview-snapshot preview))
  (for ([key (in-list '(x facing move cursor pose idle))]
        [expected (in-list '((37 81 121) (0 1 1) (87 87 0) (23 23 0) (87 87 87)
                                         (87 87 0)))])
    (check-equal? (map (lambda (f) (hash-ref f key)) snapshot) expected))
  (for ([tick (in-list '(0 8 64 72))]
        [expected (in-list '((5 6 1 5) (5 0 1 5) (5 6 5 5) (5 0 5 5)))])
    (check-equal? (call-with-values (lambda () (title-ai-settings tick)) list) expected))
  (check-equal? (fighter-displaced-x 0 1 2 20) 16)
  (check-equal? (response-move bank (make-title-random 0 (lambda () 17)) 0 #x28 5) #xb0)
  (define draws 0)
  (define responses (make-title-random 0 (lambda () (set! draws (add1 draws))
                                           (if (= draws 1) 0 255))))
  (check-equal? (response-move bank responses 0 #x02 1) 11)
  (check-equal? draws 2))

(test-case "miniatures sample odd columns and even rows, mirror the whole image, and erase"
  (define src (make-bytes (* 40 88)))
  (define history (make-replica-history))
  (define screen (make-bytes raster-bytes #xff))
  (replicas-capture! history src 0)
  ;; R66 title-replica-contracts.json, zero fixture.
  (check-equal? (digest (subbytes (replica-history-large history) 0 800))
                "67042dfda5683aead81b6055d19c4dba238341f9dd82f49c0e7cc0c19c5f10d1")
  (check-equal? (digest (subbytes (replica-history-small history) 0 200))
                "6d9c54dee5660c46886f32d80e57e9dd0ffa57ee0cd2a762b036d9c8e0c3a33a")
  (bytes-set! src 0 #x90) ; x=0 is discarded, x=3 survives both reductions
  (bytes-set! src 40 #xff) ; y=1 is discarded
  (replicas-capture! history src 0)
  (check-equal? (bytes-ref (replica-history-large history) 0) #x40)
  (check-equal? (bytes-ref (replica-history-large-reflected history) 19) 2)
  (check-equal? (bytes-ref (replica-history-small history) 0) #x80)
  (check-equal? (bytes-ref (replica-history-small-reflected history) 9) 1)
  (replicas-draw! history (title-bank-replicas bank) 0 screen)
  (check-equal? (bytes-ref screen 0) #x40)
  (check-equal? (bytes-ref screen 39) 2)
  (check-equal? (bytes-ref screen 40) 0)
  (check-equal? (bytes-ref screen 120) #xff))

(test-case "preview advances every five VBlanks after its release"
  (define state (make-title-state bank))
  (for ([_ (in-range 670)]) (title-step! state))
  (check-equal? (title-state-preview-frame state) 0)
  (title-step! state)
  (check-equal? (title-state-preview-frame state) 1)
  (define first (hash-ref (title-snapshot state) 'fighters))
  (for ([_ (in-range 4)])
    (title-step! state)
    (check-equal? (title-state-preview-frame state) 1)
    (check-equal? (hash-ref (title-snapshot state) 'fighters) first))
  (title-step! state)
  (check-equal? (title-state-preview-frame state) 2)
  (check-equal? (title-state-service-count state) 676))

; run-cycle! : title-state? [boolean?] -> void?
;   Runs a complete title sequence and checks all stage visits and the closing replica drain,
;   optionally exercising RGBA conversion.
(define (run-cycle! state [paint? #f])
  (define visited '(0))
  (define before-drain #f)
  (define output (and paint? (make-bytes (* 320 200 4))))
  (for ([i (in-range 3000)] #:break (title-finished? state))
    (define stage (title-state-stage state))
    (define frame (title-state-preview-frame state))
    (title-step! state)
    (when (and paint? (zero? (modulo i 31))) (title-write-rgba! state output))
    (unless (= stage (title-state-stage state))
      (set! visited (cons (title-state-stage state) visited))
      (when (= (title-state-stage state) 32)
        (set! before-drain frame))))
  (check-true (title-finished? state))
  (check-equal? (reverse visited) (range 33))
  (check-equal? (title-state-exit-visits state) 19)
  (check-equal? (- (title-state-preview-frame state) before-drain) 18))

(test-case "full title runs without paints, resets, and reproduces the same visible outcome"
  (define state (make-title-state bank))
  (run-cycle! state)
  (define first (hash-remove (title-snapshot state) 'revision))
  (define final (title-frame-bytes state))
  (check-equal? (title-state-service-count state) 2866)
  (title-reset! state)
  (run-cycle! state #t)
  (check-equal? (hash-remove (title-snapshot state) 'revision) first)
  (check-equal? (title-frame-bytes state) final)
  (define alternate (make-title-state bank #:layout 'B #:particle-start 3))
  (run-cycle! alternate)
  (check-equal? (title-state-service-count alternate) 2876))

(test-case "the dispatcher publishes the old stage palette before selecting a handler"
  (define state (make-title-state bank))
  (let loop ()
    (unless (and (= (title-state-stage state) 10) (zero? (title-state-tick state)))
      (title-step! state)
      (loop)))
  (check-true (andmap zero? (title-visible-words state)))
  (check-equal? (list-ref (hash-ref (title-snapshot state) 'palette_ram) 3) #x110)
  (title-vblank! state #:frozen? #t)
  (check-equal? (list-ref (title-visible-words state) 3) #x110)
  (check-equal? (list-ref (hash-ref (title-snapshot state) 'palette_ram) 3) #x110))

(test-case "held Space and Escape cannot trigger a second action after a scene change"
  (define held (make-hasheq))
  (check-true (press-key! held #\space))
  (check-eq? (scene-key-action 'title #\space #f) 'play)
  (check-false (press-key! held #\space))
  (release-key! held #\space)
  (check-true (press-key! held #\space))
  (check-eq? (scene-key-action 'bonus #\space #f) 'pause)
  (check-true (press-key! held 'escape))
  (check-eq? (scene-key-action 'bonus 'escape #f) 'title)
  (check-false (press-key! held 'escape))
  (check-true (press-key! held 'left))
  (clear-shield-input! held)
  (check-false (shield-key-down? held 'left))
  (check-false (press-key! held 'left))
  (release-key! held 'left)
  (check-true (press-key! held 'left))
  (check-true (shield-key-down? held 'left))
  (check-false (scene-key-action 'title #\s #t))
  (check-eq? (scene-key-action 'title #\n #t) 'step)
  (check-false (scene-key-action 'title #\n #f))
  (check-eq? (scene-click-action 'title) 'play)
  (check-eq? (initial-scene #f #f #f #f) 'title)
  (for ([flags (in-list '((#t #f #f #f) (#f #t #f #f) (#f #f #t #f) (#f #f #f fish)))])
    (check-eq? (apply initial-scene flags) 'bonus)))

(test-case "the packaged loader rejects damaged data without a research checkout"
  (define copy (make-temporary-file "title-bank~a" 'directory))
  (dynamic-wind
   void
   (lambda ()
     (copy-file (build-path assets "manifest.json") (build-path copy "manifest.json"))
     (define data (file->bytes (build-path assets "data.bin")))
     (bytes-set! data 0 (bitwise-xor 1 (bytes-ref data 0)))
     (call-with-output-file (build-path copy "data.bin") (lambda (out)
                                                           (write-bytes data out)))
     (check-exn #rx"title data hash differs" (lambda () (load-title-bank copy))))
   (lambda () (delete-directory/files copy))))
