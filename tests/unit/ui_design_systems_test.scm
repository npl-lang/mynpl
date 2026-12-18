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
        (npl ui ds apple-hig)
        (npl ui ds shared))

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


;; -----------------------------------------------------------------------
;; 6. Deep Cross-Review: WCAG AA Contrast Audit Across All 10 Official Themes
;; -----------------------------------------------------------------------
(define (audit-theme-wcag label th)
  (let* ((bg (cdr (assq 'bg th)))
         (surf (cdr (assq 'surface th)))
         (txt (cdr (assq 'text th)))
         (acc (cdr (assq 'accent th)))
         (acc-txt (cdr (assq 'accent-text th)))
         (c-bg (theme-contrast txt bg))
         (c-surf (theme-contrast txt surf))
         (c-acc (theme-contrast acc-txt acc)))
    (check (string-append "WCAG AA " label ": text/bg >= 4.5 (" (number->string (/ (round (* c-bg 10)) 10)) ":1)")
           (>= c-bg 4.5))
    (check (string-append "WCAG AA " label ": text/surface >= 4.5 (" (number->string (/ (round (* c-surf 10)) 10)) ":1)")
           (>= c-surf 4.5))
    (check (string-append "WCAG AA " label ": accent-text/accent >= 3.0 (" (number->string (/ (round (* c-acc 10)) 10)) ":1)")
           (>= c-acc 3.0))))

(audit-theme-wcag "M3 Dark" m3-dark-theme)
(audit-theme-wcag "M3 Light" m3-light-theme)
(audit-theme-wcag "Fluent 2 Dark" fluent-dark-theme)
(audit-theme-wcag "Fluent 2 Light" fluent-light-theme)
(audit-theme-wcag "Carbon g100" carbon-g100-theme)
(audit-theme-wcag "Carbon g90" carbon-g90-theme)
(audit-theme-wcag "Carbon g10" carbon-g10-theme)
(audit-theme-wcag "Carbon White" carbon-white-theme)
(audit-theme-wcag "Apple HIG Dark" apple-dark-theme)
(audit-theme-wcag "Apple HIG Light" apple-light-theme)

;; -----------------------------------------------------------------------
;; 7. Deep Cross-Review: Official Spec-Fidelity Invariants
;; -----------------------------------------------------------------------
;; Carbon 0px sharp geometry across all 4 official themes
(check "Spec invariant: Carbon g100/g90/g10/white all enforce 0.0px corner radii"
       (and (= (cdr (assq 'radius-sm carbon-g100-theme)) 0.0)
            (= (cdr (assq 'radius-md carbon-g90-theme)) 0.0)
            (= (cdr (assq 'radius-lg carbon-g10-theme)) 0.0)
            (= (cdr (assq 'radius-md carbon-white-theme)) 0.0)))

;; M3 15-step Type Scale monotonicity (display-large > headline-medium > title-medium > body-medium > label-small)
(let ((get-fs (lambda (vn)
                (let ((props (cadr vn)))
                  (let loop ((p props))
                    (cond ((null? p) 0.0)
                          ((eq? (car p) 'font-size) (cadr p))
                          (else (loop (cddr p)))))))))
  (check "Spec invariant: M3 15-step Type Scale monotonically decreases Display -> Label"
         (> (get-fs (m3-type 'display-large "A"))
            (get-fs (m3-type 'headline-medium "B"))
            (get-fs (m3-type 'title-medium "C"))
            (get-fs (m3-type 'body-medium "D"))
            (get-fs (m3-type 'label-small "E"))))
  (check "Spec invariant: Fluent 2 10-step Type Ramp monotonically decreases Display -> Caption2"
         (> (get-fs (fluent-text 'display "A"))
            (get-fs (fluent-text 'title1 "B"))
            (get-fs (fluent-text 'subtitle1 "C"))
            (get-fs (fluent-text 'body1 "D"))
            (get-fs (fluent-text 'caption2 "E"))))
  (check "Spec invariant: Carbon IBM Plex Type Scale monotonically decreases heading-06 -> code-01"
         (> (get-fs (carbon-type 'heading-06 "A"))
            (get-fs (carbon-type 'heading-04 "B"))
            (get-fs (carbon-type 'heading-03 "C"))
            (get-fs (carbon-type 'body-01 "D"))
            (get-fs (carbon-type 'code-01 "E"))))
  (check "Spec invariant: Apple HIG 11-step Dynamic Type monotonically decreases large-title -> caption2"
         (> (get-fs (hig-type 'large-title "A"))
            (get-fs (hig-type 'title1 "B"))
            (get-fs (hig-type 'headline "C"))
            (get-fs (hig-type 'footnote "D"))
            (get-fs (hig-type 'caption2 "E")))))

;; Shared case-insensitive substring matcher
(check "Shared helper: ds-string-contains-ci? matches case-insensitively"
       (and (ds-string-contains-ci? "Fluent Acrylic Material" "acrylic")
            (ds-string-contains-ci? "Carbon g90" "G90")
            (not (ds-string-contains-ci? "Apple HIG" "Windows"))))

;; -----------------------------------------------------------------------
;; 8. Exhaustive Extended Component Mount & Headless GPU Render (All 4 DS)
;; -----------------------------------------------------------------------
;; 8a. Material Design 3 Extended Gallery (all 21 new M3 components)
(let ((rgba (ui-run-headless-frame 900 620
              (lambda ()
                (set-theme! m3-dark-theme)
                (let ((ico-tog (make-signal #t))
                      (cb-tri (make-signal 'indeterminate))
                      (rad (make-signal 'tonal))
                      (sel-item (make-signal #t))
                      (nav-b (make-signal 'home))
                      (nav-d (make-signal 'inbox))
                      (bs-open (make-signal #f))
                      (ss-open (make-signal #f))
                      (srch (make-signal ""))
                      (day (make-signal 14))
                      (hr (make-signal 9))
                      (mn (make-signal 30))
                      (car-idx (make-signal 0)))
                  `(box (direction row flex 1 bg ,(lambda () (theme-token 'bg)))
                     ,(m3-nav-drawer "Material 3"
                        (list (list 'inbox "Inbox" 11) (list 'sent "Sent" 13))
                        nav-d)
                     (box (direction column flex 1 padding 12 gap 8)
                       ,(m3-type 'title-large "M3 Extended Gallery")
                       ,(m3-search-bar srch "Search M3 components...")
                       (box (direction row align center gap 8)
                         ,(m3-icon-button 15 (lambda (_) #f) 'filled ico-tog)
                         ,(m3-icon-button 16 (lambda (_) #f) 'tonal)
                         ,(m3-icon-button 19 (lambda (_) #f) 'outlined)
                         ,(m3-split-button "Publish" (lambda (_) #f)
                            (list (list "Draft" (lambda (_) #f) 13)
                                  (list "Archive" (lambda (_) #f) 11)))
                         ,(m3-badge #f)
                         ,(m3-badge 42)
                         ,(m3-progress-circular 0.72 34)
                         ,(m3-tooltip (m3-button "Hover" (lambda (_) #f) 'tonal) "M3 Plain Tooltip"))
                       ,(m3-divider 8)
                       (box (direction row gap 12)
                         (box (direction column gap 6 flex 1)
                           ,(m3-checkbox "Tri-state Option" cb-tri)
                           ,(m3-radio-group '((tonal "Tonal") (elevated "Elevated")) rad)
                           ,(m3-list
                              (m3-list-item "Expressive Row" "Morphs corners when selected" 11 (m3-badge 3) (lambda (_) #f) sel-item))
                           ,(m3-menu (list (list "Copy" (lambda (_) #f) 13) (list "Save" (lambda (_) #f) 19))))
                         (box (direction column gap 8 flex 1)
                           ,(m3-date-picker "Dec 2026" day 31)
                           ,(m3-time-picker hr mn)))
                       ,(m3-carousel '(("Hero" "Dynamic 3x") ("Peek" "1x") ("End" "1x")) car-idx)
                       ,(m3-bottom-app-bar (list (m3-icon-button 17 (lambda (_) #f)) (m3-icon-button 18 (lambda (_) #f)))
                                           (m3-fab 7 (lambda (_) #f)))
                       ,(m3-nav-bar (list (list 'home "Home" 11) (list 'files "Files" 13) (list 'tune "Tune" 10)) nav-b))
                     ,(m3-bottom-sheet bs-open "Bottom Sheet" (m3-type 'body-medium "Drag handle"))
                     ,(m3-side-sheet ss-open "Side Sheet" (m3-type 'body-medium "Inspector")))))
              1.0)))
  (check "M3 Extended Gallery (all 21 new components) headless GPU render"
         (> (count-non-bg-pixels rgba) 15000)))

;; 8b. Microsoft Fluent 2 Extended Gallery (all 25 new Fluent 2 components)
(let ((rgba (ui-run-headless-frame 900 620
              (lambda ()
                (set-theme! fluent-dark-theme)
                (let ((combo (make-signal "Acrylic"))
                      (sort-c (make-signal 0))
                      (sort-a (make-signal #t))
                      (sel-rows (make-signal '(0)))
                      (drw-open (make-signal #f))
                      (rad (make-signal 'mica))
                      (rate (make-signal 4))
                      (srch (make-signal ""))
                      (spin (make-signal 24))
                      (ta (make-signal ""))
                      (tree-sel (make-signal 'app)))
                  `(box (direction column flex 1 padding 12 gap 8 bg ,(lambda () (theme-token 'bg)))
                     ,(fluent-text 'title3 "Fluent 2 Extended Gallery")
                     ,(fluent-breadcrumb (list (list "Home" (lambda (_) #f)) (list "Design" (lambda (_) #f)) "Fluent 2"))
                     (box (direction row gap 12 flex 1)
                       (box (direction column gap 8 flex 1)
                         ,(fluent-searchbox srch "Filter controls...")
                         ,(fluent-field "Surface Material"
                            (fluent-combobox '("Mica" "Acrylic" "Smoke") combo "Choose...")
                            "Validated token" 'success)
                         ,(fluent-spin-button spin 0 100 4)
                         ,(fluent-rating rate 5)
                         ,(fluent-radio-group '((mica "Mica Alt") (acrylic "Acrylic")) rad)
                         ,(fluent-tag-group (fluent-tag "Fluent 2" (lambda (_) #f)) (fluent-tag "120Hz"))
                         ,(fluent-divider "Status")
                         (box (direction row align center gap 10)
                           ,(fluent-avatar "KW" 32 'available)
                           ,(fluent-avatar-group '("AB" "CD" "EF") 26)
                           ,(fluent-spinner "Syncing" 20)
                           ,(fluent-link "Docs" (lambda (_) #f))
                           ,(fluent-skeleton 60 12 4.0)))
                       (box (direction column gap 8 flex 1)
                         ,(fluent-data-grid '("Component" "Tier") '(("DataGrid" "Stable") ("Tree" "Stable") ("Toast" "Stable"))
                                            sort-c sort-a sel-rows)
                         ,(fluent-accordion (list (list "Elevation" (fluent-text 'caption1 "Directional depth shadows"))))
                         ,(fluent-tree '((root "src" ((app "App.scm") (ui "UI.sld")))) tree-sel)
                         ,(fluent-textarea ta "Notes..." 54)
                         ,(fluent-toast "Saved" "All Fluent 2 tokens verified." 'success (lambda (_) #f))
                         (box (direction row gap 8)
                           ,(fluent-tooltip (fluent-button "Tip" (lambda (_) #f) 'secondary) "Fluent Tooltip")
                           ,(fluent-popover
                              (lambda (tog open) (fluent-button "Popover" (lambda (_) (tog)) 'subtle))
                              (lambda (close) (fluent-text 'caption1 "Popover body")))
                           ,(fluent-menu (list (list "Inspect" (lambda (_) #f) 10))))))
                     ,(fluent-drawer drw-open "Inspector" 'right (fluent-text 'body1 "Drawer panel")))))
              1.0)))
  (check "Fluent 2 Extended Gallery (all 25 new components) headless GPU render"
         (> (count-non-bg-pixels rgba) 15000)))

;; 8c. IBM Carbon v11 Extended Gallery (all 25 new Carbon components + g90 theme)
(let ((rgba (ui-run-headless-frame 900 620
              (lambda ()
                (set-theme! carbon-g90-theme)
                (let ((cb (make-signal #t))
                      (rad (make-signal 'g90))
                      (cs (make-signal 'yaml))
                      (dd (make-signal "us-east-1"))
                      (ms (make-signal '("GPU" "120Hz")))
                      (day (make-signal 14))
                      (files (make-signal '("manifest.yaml" "tokens.json")))
                      (il-st (make-signal 'finished))
                      (num (make-signal 16))
                      (srch (make-signal ""))
                      (sl (make-signal 64.0))
                      (ta (make-signal ""))
                      (tree-sel (make-signal 'svc))
                      (tbl-sel (make-signal '(0))))
                  `(box (direction column flex 1 padding 12 gap 8 bg ,(lambda () (theme-token 'bg)))
                     ,(carbon-type 'heading-03 "IBM Carbon v11 Extended Gallery (Gray 90)")
                     (box (direction row gap 12 flex 1)
                       (box (direction column gap 8 flex 1)
                         ,(carbon-search srch "Search cluster resources...")
                         ,(carbon-content-switcher '((yaml "YAML") (json "JSON") (hcl "HCL")) cs)
                         ,(carbon-code-snippet "npl --locked test --suite carbon")
                         ,(carbon-dropdown "Region" '("us-east-1" "eu-west-1" "ap-east-1") dd)
                         ,(carbon-multi-select "Capabilities" '("GPU" "120Hz" "ZeroShadow") ms)
                         ,(carbon-number-input "Replicas" num 1 64 1)
                         ,(carbon-slider "Batch Size" sl 0.0 100.0)
                         ,(carbon-progress-bar "Rollout" 0.82)
                         (box (direction row align center gap 10)
                           ,(carbon-checkbox "Immutable" cb)
                           ,(carbon-inline-loading il-st "Verified")
                           ,(carbon-loading 22)
                           ,(carbon-link "Audit Log" (lambda (_) #f))
                           ,(carbon-overflow-menu (list (list "Restart" (lambda (_) #f))))
                           ,(carbon-skeleton 48 12)))
                       (box (direction column gap 8 flex 1)
                         ,(carbon-data-table-advanced '("Node" "Zone") '(("k8s-01" "us-east") ("k8s-02" "eu-cent")) tbl-sel #f)
                         ,(carbon-structured-list '("Token" "Value") '(("radius" "0px") ("shadow" "none")))
                         ,(carbon-date-picker "Dec 2026" day 31)
                         (box (direction row gap 8)
                           (box (flex 1) ,(carbon-file-uploader files (lambda (_) #f)))
                           (box (flex 1) ,(carbon-tree-view '((cluster "prod" ((svc "gateway")))) tree-sel)))
                         (box (direction row gap 8)
                           ,(carbon-radio-group '((g90 "Gray 90") (g100 "Gray 100")) rad)
                           ,(carbon-list '("0px corners" "2x 16-col grid") #t)
                           ,(carbon-tooltip (carbon-button "Tip" (lambda (_) #f) 'ghost) "Carbon Tip")
                           ,(carbon-popover (lambda (t o) (carbon-button "Pop" (lambda (_) (t)) 'tertiary))
                                            (lambda (c) (carbon-type 'label-01 "Sharp Popover"))))
                         ,(carbon-text-area "Annotation" ta "Audit notes..." 46))))))
              1.0)))
  (check "IBM Carbon v11 Extended Gallery (all 25 new components on g90) headless GPU render"
         (> (count-non-bg-pixels rgba) 15000)))

;; 8d. Apple HIG Extended Gallery (all 21 new Apple HIG components)
(let ((rgba (ui-run-headless-frame 900 620
              (lambda ()
                (set-theme! apple-dark-theme)
                (let ((al-open (make-signal #f))
                      (as-open (make-signal #f))
                      (tab (make-signal 'browse))
                      (pg (make-signal 1))
                      (col (make-signal #x0A84FFFF))
                      (day (make-signal 14))
                      (pck (make-signal "ProMotion 120Hz"))
                      (cb (make-signal #t))
                      (rad (make-signal 'glass))
                      (tf (make-signal ""))
                      (tv (make-signal ""))
                      (toks (make-signal '("SwiftUI" "LiquidGlass" "Metal")))
                      (out-sel (make-signal 'scene)))
                  `(box (direction column flex 1 padding 12 gap 8 bg ,(lambda () (theme-token 'bg)))
                     ,(hig-type 'title2 "Apple HIG Extended Gallery")
                     ,(hig-path-control '("Macintosh HD" "Developer" "npl-ui" "apple-hig.sld"))
                     (box (direction row gap 12 flex 1)
                       (box (direction column gap 8 flex 1)
                         ,(hig-box "Controls & Pickers"
                            (hig-text-field tf "Spotlight filter...")
                            (hig-token-field toks)
                            (hig-picker '("ProMotion 120Hz" "Standard 60Hz") pck)
                            (hig-color-well col)
                            (hig-checkbox "Enable Continuous Squircle" cb)
                            (hig-radio-group '((glass "Liquid Glass") (solid "Opaque")) rad))
                         ,(hig-box "Progress & Gauges"
                            (hig-progress-linear 0.78)
                            `(box (direction row align center gap 14)
                               ,(hig-progress-ring 0.68 36)
                               ,(hig-gauge "GPU 82%" 0.82 54)
                               ,(hig-page-control 4 pg)))
                         ,(hig-text-view tv "Notes..." 54))
                       (box (direction column gap 8 flex 1)
                         ,(hig-date-picker "Dec 2026" day 31)
                         ,(hig-box "Outline View"
                            (hig-outline-view '((root "Workspace" ((scene "Scene.sld") (gpu "WGPU.c")))) out-sel))
                         (box (direction row gap 8)
                           ,(hig-context-menu (list (list "Quick Look" (lambda (_) #f) 9)
                                                    (list "Duplicate" (lambda (_) #f) 14)))
                           ,(hig-popover
                              (lambda (t o) (hig-button "Popover" (lambda (_) (t)) 'tinted))
                              (lambda (c) (hig-type 'footnote "Vibrancy Popover"))))))
                     ,(hig-tab-bar (list (list 'browse "Browse" 11) (list 'search "Search" 9) (list 'tune "Tune" 10)) tab)
                     ,(hig-alert al-open "Confirm" "Apply Display Profile?" (list (list "Apply" (lambda (_) #f) 'primary)))
                     ,(hig-action-sheet as-open "Export Options" (list (list "Export PNG" (lambda (_) #f)))))))
              1.0)))
  (check "Apple HIG Extended Gallery (all 21 new components) headless GPU render"
         (> (count-non-bg-pixels rgba) 15000)))

(display "Summary: ") (display passed) (display " passed, ")
(display failed) (display " failed.\n")
(if (> failed 0) (exit 1))
