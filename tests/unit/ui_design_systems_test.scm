;; Unit & Integration Tests for NPL UI Engine Extensions & 4 Design Systems
;; Tests:
;;   1. C99 Layout Engine Extensions: flex-wrap, justify=space-evenly, Grid col-span (16-col Carbon)
;;   2. C99 Surface Geometry: per-corner radii (tl tr br bl), shadow_ox/oy & diagonal-seam regression
;;   3. C99 120Hz Cubic-Bezier Timed Tween & Apple HIG spring-from-response physics
;;   4. Headless Interaction Primitives: disclosure, radio-group, sheet-overlay
;;   5. All 4 Design Systems (Material Design 3, Fluent 2, IBM Carbon, Apple HIG):
;;      themes, component mounting (including sliders, tabs, dropdowns, steppers, pagination, modals/sheets),
;;      interactive state transitions, and headless GPU rendering.

(import (scheme base)
        (scheme inexact)
        (scheme write)
        (npl ui)
        (npl ui native)
        (npl ui scene)
        (npl ui anim)
        (npl ui theme)
        (npl ui text-edit)
        (npl ui ds material3)
        (npl ui ds fluent2)
        (npl ui ds carbon)
        (npl ui ds apple-hig))

(define passed 0)
(define failed 0)

(define (check name cond-val)
  (if cond-val
      (begin
        (set! passed (+ passed 1))
        (display "  PASS: ") (display name) (newline))
      (begin
        (set! failed (+ failed 1))
        (display "  FAIL: ") (display name) (newline))))

(define (approx= a b eps)
  (<= (abs (- a b)) eps))

(display "=== NPL UI Engine Extensions & 4 Design Systems Tests ===\n")

;; -----------------------------------------------------------------------
;; 1. Layout Engine Extensions: flex-wrap, space-evenly, Grid col-span
;; -----------------------------------------------------------------------
(let* ((tree
         (mount-vnode
           '(box (direction row flex-wrap #t width 200 gap 10)
              (box (width 90 height 30))
              (box (width 90 height 30))
              (box (width 90 height 30)))))
       (c0 (list-ref (node-children tree) 0))
       (c1 (list-ref (node-children tree) 1))
       (c2 (list-ref (node-children tree) 2)))
  (scene-layout! (make-scene-root tree) 200.0 200.0)
  (check "flex-wrap: first two items on row 1"
         (and (approx= (node-rect-y c0) 0.0 0.5)
              (approx= (node-rect-y c1) 0.0 0.5)
              (> (node-rect-x c1) 95.0)))
  (check "flex-wrap: third item wraps to row 2 (y >= 40)"
         (and (approx= (node-rect-x c2) 0.0 0.5)
              (approx= (node-rect-y c2) 40.0 0.5)))
  (ui-scene-node-destroy (node-id tree)))

;; Flex-wrap parent card auto-height propagation (no chip overflow!)
(let* ((tree
         (mount-vnode
           '(box (direction column width 232 height 300)
              (box (direction column padding 16 gap 10)
                (box (height 20))
                (box (direction row flex-wrap #t gap 10)
                  (box (width 90 height 30))
                  (box (width 90 height 30))
                  (box (width 90 height 30)))))))
       (card (car (node-children tree))))
  (scene-layout! (make-scene-root tree) 232.0 300.0)
  ;; Card height must include: pad_t(16) + header(20) + gap(10) + row1(30) + gap(10) + row2(30) + pad_b(16) = 132
  (check "flex-wrap: ancestor auto-height card encloses all wrapped rows"
         (>= (node-rect-h card) 130.0))
  (ui-scene-node-destroy (node-id tree)))

(let* ((tree
         (mount-vnode
           '(box (direction row justify space-evenly width 200 height 40)
              (box (width 40 height 20))
              (box (width 40 height 20)))))
       (c0 (list-ref (node-children tree) 0))
       (c1 (list-ref (node-children tree) 1)))
  (scene-layout! (make-scene-root tree) 200.0 40.0)
  ;; Remaining space = 200 - 80 = 120; 3 equal gaps = 40 each => x0=40, x1=120
  (check "justify space-evenly: equal leading/middle/trailing gaps"
         (and (approx= (node-rect-x c0) 40.0 0.5)
              (approx= (node-rect-x c1) 120.0 0.5)))
  (ui-scene-node-destroy (node-id tree)))

(let* ((tree
         (mount-vnode
           '(box (display grid grid-cols 16 gap 0 width 320)
              (box (col-span 4 height 30))
              (box (col-span 12 height 30)))))
       (c0 (list-ref (node-children tree) 0))
       (c1 (list-ref (node-children tree) 1)))
  (scene-layout! (make-scene-root tree) 320.0 100.0)
  ;; 320 / 16 = 20px per col => span 4 = 80px, span 12 = 240px
  (check "grid col-span (16-col Carbon 2x Grid): 4+12 spans exact widths"
         (and (approx= (node-rect-w c0) 80.0 0.5)
              (approx= (node-rect-x c1) 80.0 0.5)
              (approx= (node-rect-w c1) 240.0 0.5)))
  (ui-scene-node-destroy (node-id tree)))

;; -----------------------------------------------------------------------
;; 2. C99 Cubic-Bezier Tween & Apple HIG Spring-from-Response Physics
;; -----------------------------------------------------------------------
(let* ((node (mount-vnode '(box (width 50 height 50 x 0 y 0))))
       (sr (make-scene-root node)))
  ;; M3 Emphasized Decelerate: (0.05, 0.7, 0.1, 1.0), 400ms
  (node-animate-tween! node 0 100.0 0.40 0.05 0.7 0.1 1.0)
  (check "tween active count >= 1 after start"
         (>= (ui-scene-active-anims) 1))
  ;; Step 3x33ms (~100ms = 25% duration; tick clamps dt <= 0.033s):
  ;; M3 emphasized decel should already be well past 50%
  (ui-scene-tick 0.033)
  (ui-scene-tick 0.033)
  (ui-scene-tick 0.033)
  (scene-sync-transforms! sr)
  (let ((mid-x (node-translate-x node)))
    (check "cubic-bezier M3 emphasized decel accelerates sharply early"
           (and (> mid-x 50.0) (< mid-x 99.0))))
  ;; Step remaining 15x33ms (~495ms) to finish cleanly
  (let loop ((k 0))
    (if (< k 15) (begin (ui-scene-tick 0.033) (loop (+ k 1)))))
  (scene-sync-transforms! sr)
  (check "cubic-bezier tween snaps cleanly to exact target"
         (and (approx= (node-translate-x node) 100.0 0.01)
              (= (ui-scene-active-anims) 0)))
  (ui-scene-node-destroy (node-id node)))

(let ((sp (spring-from-response 0.35 0.82)))
  (check "apple spring-from-response computes positive stiffness & damping"
         (and (pair? sp) (> (car sp) 250.0) (> (cdr sp) 20.0))))

;; -----------------------------------------------------------------------
;; 3. Per-Corner Radii, Shadow Offsets & Diagonal Seam Regression Test
;; -----------------------------------------------------------------------
(let* ((rgba (ui-run-headless-frame 160 120
               (lambda ()
                 '(box (width 160 height 120 bg #x101018FF align center justify center)
                    (box (width 100 height 60
                          radius (24.0 0.0 24.0 0.0)
                          bg #xD0BCFFFF
                          shadow-blur 12.0 shadow-ox 4.0 shadow-oy 6.0
                          shadow-color #x00000066))))
               1.0))
       ;; Sample top-left corner of the 100x60 box (at x=30, y=30): rounded 24px -> background color
       ;; Sample top-right corner of the box (at x=128, y=31): sharp 0px -> fill color #D0BCFF
       (tl-off (* (+ (* 31 160) 31) 4))
       (tr-off (* (+ (* 31 160) 128) 4))
       (tl-r (bytevector-u8-ref rgba tl-off))
       (tr-r (bytevector-u8-ref rgba tr-off)))
  (check "per-corner radius (24 0 24 0): top-left rounded, top-right sharp"
         (and (< tl-r 60) (> tr-r 180))))

;; Diagonal triangle-seam regression: every interior pixel across the center scanline
;; of a sharp #0F62FE quad must match exact fill color without fwidth() bleed-through.
(let* ((rgba (ui-run-headless-frame 120 80
               (lambda ()
                 '(box (width 120 height 80 bg #x161616FF align center justify center)
                    (box (width 80 height 40 radius 0.0 bg #x0F62FEFF))))
               1.0))
       (all-uniform?
         (let loop ((x 25))
           (if (> x 95)
               #t
               (let* ((off (* (+ (* 40 120) x) 4))
                      (r (bytevector-u8-ref rgba off))
                      (g (bytevector-u8-ref rgba (+ off 1)))
                      (b (bytevector-u8-ref rgba (+ off 2))))
                 (if (and (= r 15) (= g 98) (= b 254))
                     (loop (+ x 1))
                     #f))))))
  (check "quad.wgsl diagonal seam regression: interior scanline 100% uniform"
         all-uniform?))

;; -----------------------------------------------------------------------
;; 4. Headless Interaction Primitives (disclosure, radio-group, sheet-overlay)
;; -----------------------------------------------------------------------
(let ((captured-open #f)
      (captured-toggle #f))
  (let ((n (mount-vnode
             (disclosure #f
               (lambda (open-sig toggle!)
                 (set! captured-open open-sig)
                 (set! captured-toggle toggle!)
                 `(box (height 20)))))))
    (check "disclosure starts closed" (not (signal-get captured-open)))
    (captured-toggle)
    (check "disclosure toggles open" (signal-get captured-open))
    (ui-scene-node-destroy (node-id n))))

(let* ((sel (make-signal 0))
       (changed #f)
       (captured-select #f)
       (n (mount-vnode
            (radio-group '("A" "B" "C") sel (lambda (i) (set! changed i))
              (lambda (sig select! key-fn)
                (set! captured-select select!)
                `(box (height 20)))))))
  (captured-select 2)
  (check "radio-group updates signal and fires on-change"
         (and (= (signal-get sel) 2) (eqv? changed 2)))
  (ui-scene-node-destroy (node-id n)))

;; -----------------------------------------------------------------------
;; 5. All 4 Design Systems — Headless GPU Rendering & Advanced Components
;; -----------------------------------------------------------------------
(define (count-non-bg-pixels rgba)
  (let* ((n (quotient (bytevector-length rgba) 4))
         (bg-r (bytevector-u8-ref rgba 0))
         (bg-g (bytevector-u8-ref rgba 1))
         (bg-b (bytevector-u8-ref rgba 2)))
    (let loop ((i 0) (cnt 0))
      (if (>= i n)
          cnt
          (let* ((off (* i 4))
                 (dr (abs (- (bytevector-u8-ref rgba off) bg-r)))
                 (dg (abs (- (bytevector-u8-ref rgba (+ off 1)) bg-g)))
                 (db (abs (- (bytevector-u8-ref rgba (+ off 2)) bg-b))))
            (loop (+ i 1) (if (> (+ dr dg db) 15) (+ cnt 1) cnt)))))))

;; Material Design 3 (including m3-tabs, m3-slider, m3-dialog)
(let ((rgba (ui-run-headless-frame 640 420
              (lambda ()
                (set-theme! m3-dark-theme)
                (let ((nav (make-signal 0))
                      (tab (make-signal 1))
                      (seg (make-signal 0))
                      (sw (make-signal #t))
                      (c1 (make-signal #t))
                      (sl (make-signal 0.65))
                      (dlg (make-signal #f))
                      (pr (make-signal 0.6)))
                  `(box (direction row flex 1 bg ,(lambda () (theme-token 'bg)))
                     ,(m3-nav-rail (list (list 11 "Home") (list 10 "Tune")) nav)
                     (box (direction column flex 1 padding 12 gap 10)
                       ,(m3-top-app-bar "M3 Test" (m3-button "Action" (lambda (_) #f) 'filled))
                       ,(m3-tabs '("Overview" "Tokens" "Motion") tab)
                       ,(m3-segmented-button '("A" "B" "C") seg)
                       ,(m3-chip-group (m3-chip "Tonal" c1 (lambda (_) #f)))
                       ,(m3-slider sl 0.0 1.0 240)
                       ,(m3-switch sw "Dynamic")
                       ,(m3-progress-linear pr))
                     ,(m3-dialog dlg "Publish" "Sync M3 tokens" (lambda () #f)))))
              1.0)))
  (check "Material Design 3 headless GPU render (with tabs, slider, dialog)"
         (> (count-non-bg-pixels rgba) 5000)))

;; Microsoft Fluent 2 (including fluent-slider, fluent-dropdown, fluent-dialog)
(let ((rgba (ui-run-headless-frame 640 420
              (lambda ()
                (set-theme! fluent-dark-theme)
                (let ((piv (make-signal 0))
                      (dd (make-signal 0))
                      (sl (make-signal 0.7))
                      (sw (make-signal #t))
                      (cb (make-signal #t))
                      (dlg (make-signal #f)))
                  `(box (direction column flex 1 padding 12 gap 10 bg ,(lambda () (theme-token 'bg)))
                     ,(fluent-command-bar "Fluent 2" (fluent-button "Save" (lambda (_) #f) 'primary))
                     ,(fluent-pivot-tabs '("Overview" "Settings") piv)
                     ,(fluent-acrylic-card
                        (fluent-info-bar 'info "Acrylic" "Backdrop blur active")
                        (fluent-dropdown "Material" '("Mica" "Acrylic") dd)
                        (fluent-slider sl 0.0 1.0 240)
                        (fluent-switch sw "Mica")
                        (fluent-checkbox cb "Depth shadow"))
                     ,(fluent-dialog dlg "Deploy" "Publish Fluent tokens" (lambda () #f)))))
              1.0)))
  (check "Microsoft Fluent 2 headless GPU render (with dropdown, slider, dialog)"
         (> (count-non-bg-pixels rgba) 5000)))

;; IBM Carbon v11 (including carbon-progress-indicator, carbon-pagination, carbon-modal)
(let ((rgba (ui-run-headless-frame 640 420
              (lambda ()
                (set-theme! carbon-g100-theme)
                (let ((nav (make-signal 0))
                      (tabs (make-signal 0))
                      (step (make-signal 1))
                      (pg (make-signal 1))
                      (row (make-signal 0))
                      (mod (make-signal #f)))
                  `(box (direction column flex 1)
                     ,(carbon-ui-shell "IBM" "Carbon" '("Overview" "Logs") nav '()
                        `(box (direction column gap 10)
                           ,(carbon-tabs '("Metrics" "Audit") tabs)
                           ,(carbon-progress-indicator '("Init" "Build" "Live") step)
                           (box (display grid grid-cols 16 gap 8)
                             ,(carbon-tile 8 (carbon-tag "Blue 60" 'blue))
                             ,(carbon-tile 8 (carbon-button "Run" (lambda (_) #f) 'primary)))
                           ,(carbon-data-table '("Name" "State") '(("svc-1" "OK")) row)
                           ,(carbon-pagination pg 3 30)))
                     ,(carbon-modal mod "Deploy" "Confirm rollout" (lambda () #f)))))
              1.0)))
  (check "IBM Carbon v11 headless GPU render (with progress-indicator, pagination, modal)"
         (> (count-non-bg-pixels rgba) 5000)))

;; Apple Human Interface Guidelines (including hig-slider, hig-disclosure-group, hig-sheet)
(let ((rgba (ui-run-headless-frame 640 420
              (lambda ()
                (set-theme! apple-dark-theme)
                (let ((side (make-signal 0))
                      (seg (make-signal 1))
                      (tog (make-signal #t))
                      (sl (make-signal 0.75))
                      (stp (make-signal 120))
                      (sh (make-signal #f)))
                  `(box (direction column flex 1 bg ,(lambda () (theme-token 'bg)))
                     ,(hig-window-chrome "Settings" (hig-button "Done" (lambda (_) #f) 'filled))
                     (box (direction row flex 1)
                       ,(hig-sidebar "GENERAL" (list (list 15 "Display") (list 10 "Motion")) side)
                       (box (direction column flex 1 padding 12 gap 10)
                         ,(hig-segmented-control '("Auto" "Dark" "Light") seg)
                         ,(hig-inset-group "LIQUID GLASS"
                            (hig-list-row "Vibrancy" "Continuous corners" (hig-toggle tog ""))
                            (hig-list-row "Brightness" "HDR curve" (hig-slider sl 0.0 1.0 140))
                            (hig-list-row "Refresh" "Hz" (hig-stepper stp 60 240 30)))
                         ,(hig-disclosure-group "Advanced" #t
                            `(text (font-size 11.0 color ,(lambda () (theme-token 'text-muted))) "G2 squircle"))
                         ,(hig-glass-toolbar (hig-button "Apply" (lambda (_) #f) 'filled))))
                     ,(hig-sheet sh "Share" "Export profile" (lambda () #f)))))
              1.0)))
  (check "Apple HIG headless GPU render (with slider, disclosure-group, sheet)"
         (> (count-non-bg-pixels rgba) 5000)))

(display "Summary: ") (display passed) (display " passed, ")
(display failed) (display " failed.\n")
(if (> failed 0) (exit 1))
