#lang racket

;;; Diagnostics / Captures / Config
;; Defines capture lengths, portable output/viewer paths and immutable frame records.
(require racket/runtime-path)
(provide periscope-capture-root periscope-viewer-path ambient-capture-root
         ambient-viewer-path bird-capture-root bird-viewer-path pacman-capture-root
         pacman-viewer-path leaf-capture-root leaf-viewer-path periscope-capture-length
         periscope-export-batch ambient-capture-length pacman-capture-length
         leaf-capture-length ambient-export-batch standard-ambient-panels
         bird-ambient-panels pacman-ambient-panels leaf-ambient-panels leaf-ambient-sites
         (struct-out captured-periscope-frame) (struct-out captured-ambient-frame))

; periscope-capture-root : path?
;   Anchors the periscope capture root to this module, independent of the process working directory.
(define-runtime-path periscope-capture-root "../../periscope-captures")

; periscope-viewer-path : path?
;   Anchors the periscope viewer path to this module, independent of the process working directory.
(define-runtime-path periscope-viewer-path "viewers/periscope-viewer.html")

; ambient-capture-root : path?
;   Anchors the ambient capture root to this module, independent of the process working directory.
(define-runtime-path ambient-capture-root "../../ambient-captures")

; ambient-viewer-path : path?
;   Anchors the ambient viewer path to this module, independent of the process working directory.
(define-runtime-path ambient-viewer-path "viewers/ambient-viewer.html")

; bird-capture-root : path?
;   Anchors the bird capture root to this module, independent of the process working directory.
(define-runtime-path bird-capture-root "../../bird-captures")

; bird-viewer-path : path?
;   Anchors the bird viewer path to this module, independent of the process working directory.
(define-runtime-path bird-viewer-path "viewers/bird-viewer.html")

; pacman-capture-root : path?
;   Anchors the pacman capture root to this module, independent of the process working directory.
(define-runtime-path pacman-capture-root "../../pacman-captures")

; pacman-viewer-path : path?
;   Anchors the pacman viewer path to this module, independent of the process working directory.
(define-runtime-path pacman-viewer-path "viewers/pacman-viewer.html")

; leaf-capture-root : path?
;   Anchors the leaf capture root to this module, independent of the process working directory.
(define-runtime-path leaf-capture-root "../../leaf-captures")

; leaf-viewer-path : path?
;   Anchors the leaf viewer path to this module, independent of the process working directory.
(define-runtime-path leaf-viewer-path "viewers/leaf-viewer.html")

; periscope-capture-length : exact-integer?
;   Defines periscope capture length in the representation used by this module.
(define periscope-capture-length 512)

; periscope-export-batch : exact-integer?
;   Defines periscope export batch in the representation used by this module.
(define periscope-export-batch 4)

; ambient-capture-length : exact-integer?
;   Defines ambient capture length in the representation used by this module.
(define ambient-capture-length 1024)

; pacman-capture-length : exact-integer?
;   Defines pacman capture length in the representation used by this module.
(define pacman-capture-length 256)

; leaf-capture-length : exact-integer?
;   Defines leaf capture length in the representation used by this module.
(define leaf-capture-length 768)

; ambient-export-batch : exact-integer?
;   Defines ambient export batch in the representation used by this module.
(define ambient-export-batch 2)

; standard-ambient-panels : list?
;   Holds standard ambient panels for the operations in this module.
(define standard-ambient-panels '(fish-left fish-right spider crawler))

; bird-ambient-panels : list?
;   Holds bird ambient panels for the operations in this module.
(define bird-ambient-panels '(bird-0 bird-1 bird-2 bird-3))

; pacman-ambient-panels : list?
;   Holds pacman ambient panels for the operations in this module.
(define pacman-ambient-panels '(pacman-0 pacman-1 pacman-2 pacman-3))

; leaf-ambient-panels : list?
;   Holds leaf ambient panels for the operations in this module.
(define leaf-ambient-panels '(leaf-0 leaf-1 leaf-2 leaf-3))

; leaf-ambient-sites : list?
;   Holds leaf ambient sites for the operations in this module.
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
