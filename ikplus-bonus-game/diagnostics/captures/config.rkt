#lang racket

;;; Captures / Output Paths and Frozen Frame Values

;; Defines shared capture sizes, output/viewer locations and the snapshot records used between
;; real-time recording and deferred PNG export. Exporters need copied scene values so later
;; simulation cannot alter an earlier recorded frame.
;;
;; captured-periscope-frame contains frozen views and reflection/shore variants.
;; captured-ambient-frame adds ordered panel views and optional surviving leaf parts. Panel-name/site
;; lists distinguish ordinary creatures, bird variants, four Pac-Man paths and leaf-eater/control
;; sites. Frame counts are 512 for periscopes, 1024 for ordinary/bird captures, 256 for Pac-Man and
;; 768 for leaf captures, all sampled at 50 Hz.
;;
;; Exported paths locate capture roots and HTML viewers. Batch limits bound PNG work per GUI callback
;; to four periscope or two four-panel ambient frames, allowing event handling between batches.

(require racket/runtime-path)
(provide periscope-capture-root periscope-viewer-path ambient-capture-root
         ambient-viewer-path bird-capture-root bird-viewer-path pacman-capture-root
         pacman-viewer-path leaf-capture-root leaf-viewer-path periscope-capture-length
         periscope-export-batch ambient-capture-length pacman-capture-length
         leaf-capture-length ambient-export-batch standard-ambient-panels
         bird-ambient-panels pacman-ambient-panels leaf-ambient-panels leaf-ambient-sites
         (struct-out captured-periscope-frame) (struct-out captured-ambient-frame))

; periscope-capture-root : path?
;   Destination root for timestamped periscope PNG capture sessions.
(define-runtime-path periscope-capture-root "../../periscope-captures")

; periscope-viewer-path : path?
;   Packaged HTML playback page copied into each periscope capture session.
(define-runtime-path periscope-viewer-path "viewers/periscope-viewer.html")

; ambient-capture-root : path?
;   Destination root for timestamped fish/spider/crawler PNG capture sessions.
(define-runtime-path ambient-capture-root "../../ambient-captures")

; ambient-viewer-path : path?
;   Packaged HTML playback page copied into each fish/spider/crawler capture session.
(define-runtime-path ambient-viewer-path "viewers/ambient-viewer.html")

; bird-capture-root : path?
;   Destination root for timestamped bird PNG capture sessions.
(define-runtime-path bird-capture-root "../../bird-captures")

; bird-viewer-path : path?
;   Packaged HTML playback page copied into each bird capture session.
(define-runtime-path bird-viewer-path "viewers/bird-viewer.html")

; pacman-capture-root : path?
;   Destination root for timestamped Pac-Man PNG capture sessions.
(define-runtime-path pacman-capture-root "../../pacman-captures")

; pacman-viewer-path : path?
;   Packaged HTML playback page copied into each Pac-Man capture session.
(define-runtime-path pacman-viewer-path "viewers/pacman-viewer.html")

; leaf-capture-root : path?
;   Destination root for timestamped leaf-eater PNG capture sessions.
(define-runtime-path leaf-capture-root "../../leaf-captures")

; leaf-viewer-path : path?
;   Packaged HTML playback page copied into each leaf-eater capture session.
(define-runtime-path leaf-viewer-path "viewers/leaf-viewer.html")

; periscope-capture-length : exact-integer?
;   Number of 50 Hz frames retained to cover the periscope showcase.
(define periscope-capture-length 512)

; periscope-export-batch : exact-integer?
;   Maximum periscope PNGs written by one export callback before yielding to GUI events.
(define periscope-export-batch 4)

; ambient-capture-length : exact-integer?
;   Number of 50 Hz frames retained for ordinary creature and bird showcases.
(define ambient-capture-length 1024)

; pacman-capture-length : exact-integer?
;   Number of 50 Hz frames retained for the four Pac-Man paths.
(define pacman-capture-length 256)

; leaf-capture-length : exact-integer?
;   Number of 50 Hz frames retained for leaf-eating crawler comparisons.
(define leaf-capture-length 768)

; ambient-export-batch : exact-integer?
;   Maximum four-panel ambient PNGs written by one export callback.
(define ambient-export-batch 2)

; standard-ambient-panels : (listof symbol?)
;   Four-panel ordering for left/right fish, spiders and crawlers.
(define standard-ambient-panels '(fish-left fish-right spider crawler))

; bird-ambient-panels : (listof symbol?)
;   Four-panel ordering of bird art variants.
(define bird-ambient-panels '(bird-0 bird-1 bird-2 bird-3))

; pacman-ambient-panels : (listof symbol?)
;   Four-panel ordering of Pac-Man traversal paths.
(define pacman-ambient-panels '(pacman-0 pacman-1 pacman-2 pacman-3))

; leaf-ambient-panels : (listof symbol?)
;   Four-panel ordering for the leaf-eater and comparison crawler sites.
(define leaf-ambient-panels '(leaf-0 leaf-1 leaf-2 leaf-3))

; leaf-ambient-sites : (listof (integer-in 0 7))
;   Original crawler sites shown in leaf-panel order: two leaf-eating sites followed by two controls.
(define leaf-ambient-sites '(3 6 4 7))

(struct captured-periscope-frame (views reflection shore) #:transparent)
;; views : (listof periscope-view?)
;;   Frozen periscope views for this service tick.
;; reflection : (vectorof exact-nonnegative-integer?)
;;   Frozen sun-reflection variants.
;; shore : (vectorof exact-nonnegative-integer?)
;;   Frozen shoreline mask phases.

(struct captured-ambient-frame (panels reflection shore leaf-parts) #:transparent)
;; panels : (listof (listof ambient-view?))
;;   Frozen views in the selected panel order.
;; reflection : (vectorof exact-nonnegative-integer?)
;;   Frozen sun-reflection variants.
;; shore : (vectorof exact-nonnegative-integer?)
;;   Frozen shoreline mask phases.
;; leaf-parts : (or/c #f (listof list?))
;;   Visible grounded-leaf runs per panel, or #f when unused.
