; (npl ui inspector) — Built-in Chrome-DevTools-Style Inspector & Developer Menu.
;
; Included by default in (npl ui) / ui-run (hidden until woken by Alt or F12 / Ctrl+Shift+I),
; and also usable standalone as a component.
(define-library (npl ui inspector)
  (export make-inspector-stats inspector-stats?
          inspector-record-frame!
          ui-inspector-overlay
          ;; Full Chrome-DevTools-style Inspector API
          make-devtools-state devtools-state?
          devtools-open-sig devtools-menu-sig devtools-undocked-sig devtools-pick-sig
          devtools-selected-sig devtools-hover-sig devtools-rev-sig
          devtools-toggle-open! devtools-toggle-menu! devtools-toggle-undocked!
          devtools-start-pick! devtools-refresh!
          devtools-select-node! devtools-set-hover-node!
          devtools-record-frame!
          ui-devtools-overlay ui-devtools-panel
          ui-devtools-log! ui-devtools-warn! ui-devtools-error!
          ui-devtools-logs-sig ui-devtools-clear-logs!)
  (import (scheme base)
          (scheme inexact)
          (npl ui signal)
          (npl ui scene)
          (npl ui sxml)
          (npl ui theme)
          (npl ui canvas)
          (npl ui primitives)
          (npl ui components)
          (npl ui inspector-model))
  (begin
    ;; ---- Legacy Lightweight Stats API (kept for backwards compat) -----
    (define-record-type <inspector-stats>
      (%make-inspector-stats frames-sig nodes-sig layout-ms-sig
                             paint-ms-sig submit-ms-sig focused-id-sig)
      inspector-stats?
      (frames-sig is-frames)
      (nodes-sig is-nodes)
      (layout-ms-sig is-layout-ms)
      (paint-ms-sig is-paint-ms)
      (submit-ms-sig is-submit-ms)
      (focused-id-sig is-focused-id))

    (define (make-inspector-stats)
      (%make-inspector-stats (make-signal 0) (make-signal 0)
                             (make-signal 0.0) (make-signal 0.0)
                             (make-signal 0.0) (make-signal 0)))

    (define (inspector-record-frame! stats sr layout-ms paint-ms submit-ms)
      (batch
        (lambda ()
          (signal-update! (is-frames stats) (lambda (n) (+ n 1)))
          (signal-set! (is-nodes stats) (scene-node-count (scene-root-node sr)))
          (signal-set! (is-layout-ms stats) layout-ms)
          (signal-set! (is-paint-ms stats) paint-ms)
          (signal-set! (is-submit-ms stats) submit-ms)
          (let ((foc (scene-root-focused sr)))
            (signal-set! (is-focused-id stats) (if foc (node-id foc) 0))))))

    (define (ui-inspector-overlay open-sig stats)
      (ui-show open-sig
        (lambda ()
          (portal 16 16 260 190
            `(box (direction column gap 6 padding 12 radius 10.0 flex 1
                   devtools-ignore #t
                   bg ,(lambda () (theme-token 'surface))
                   border-width 1.0 border-color ,(lambda () (theme-token 'accent))
                   shadow-color #x00000088 shadow-blur 16.0)
               (box (direction row justify space-between align center)
                 (text (weight 700 font-size 14.0
                        color ,(lambda () (theme-token 'accent)))
                       "npl-ui Inspector")
                 ,(ui-button "Theme" (lambda (_) (toggle-theme!)) 'secondary))
               (text (font-size 12.0 color ,(lambda () (theme-token 'text)))
                     ,(lambda () (string-append "Frames: " (number->string (signal-get (is-frames stats))))))
               (text (font-size 12.0 color ,(lambda () (theme-token 'text)))
                     ,(lambda () (string-append "Scene Nodes: " (number->string (signal-get (is-nodes stats))))))
               (text (font-size 12.0 color ,(lambda () (theme-token 'text-muted)))
                     ,(lambda () (string-append "Focused ID: #" (number->string (signal-get (is-focused-id stats))))))
               (text (font-size 12.0 color ,(lambda () (theme-token 'success)))
                     "GPU Backend: wgpu-native"))))))

    ;; ---- Full Chrome-DevTools-Style Palette ---------------------------
    (define DT-BG       #x1A1B1FF5)
    (define DT-SURFACE  #x23252BFF)
    (define DT-HOVER    #x2D3039FF)
    (define DT-SELECT   #x1E3A5FFF)
    (define DT-BORDER   #x333640FF)
    (define DT-TEXT     #xE6E9F0FF)
    (define DT-MUTED    #x8B92A0FF)
    (define DT-TAG      #x5DB0D7FF)  ; Chrome DevTools HTML tag blue
    (define DT-ID       #xF29766FF)  ; #id warm coral
    (define DT-STR      #x98C379FF)  ; "string" soft green
    (define DT-ATTR     #xC586C0FF)  ; CSS property violet/pink
    (define DT-VAL      #x9CDCFEFF)  ; CSS value light cyan
    (define DT-BADGE    #xD2A8FFFF)  ; @click / canvas badge
    (define DT-WARN     #xF2CC60FF)
    (define DT-ERR      #xFF7B72FF)
    (define DT-ACCENT   #x4C8BF5FF)

    (define-record-type <devtools-state>
      (%make-devtools-state open-sig menu-sig dropdown-sig undocked-sig
                            tab-sig subtab-sig
                            pick-sig selected-sig hover-sig
                            collapsed-sig rev-sig
                            frames-sig nodes-sig)
      devtools-state?
      (open-sig devtools-open-sig)
      (menu-sig devtools-menu-sig)
      (dropdown-sig dt-dropdown-sig)
      (undocked-sig devtools-undocked-sig)
      (tab-sig dt-tab-sig)
      (subtab-sig dt-subtab-sig)
      (pick-sig devtools-pick-sig)
      (selected-sig devtools-selected-sig)
      (hover-sig devtools-hover-sig)
      (collapsed-sig dt-collapsed-sig)
      (rev-sig devtools-rev-sig)
      (frames-sig dt-frames-sig)
      (nodes-sig dt-nodes-sig))

    (define (make-devtools-state)
      (%make-devtools-state
        (make-signal #f)       ; inspector open?
        (make-signal #f)       ; Alt developer menu bar visible?
        (make-signal #f)       ; #f | 'developer dropdown open?
        (make-signal #f)       ; popped out into separate OS window?
        (make-signal 'elements); 'elements | 'issues | 'console
        (make-signal 'styles)  ; 'styles | 'events
        (make-signal #f)       ; Pick Element mode active?
        (make-signal 0)        ; selected node ID
        (make-signal 0)        ; hovered node ID during Pick mode
        (make-signal '())      ; collapsed node IDs
        (make-signal 0)        ; tree refresh revision
        (make-signal 0)        ; frames submitted
        (make-signal 0)))      ; total scene nodes

    (define (devtools-refresh! dt)
      (signal-update! (devtools-rev-sig dt) (lambda (n) (+ n 1))))

    (define (devtools-toggle-open! dt)
      (let ((next (not (untrack (lambda () (signal-get (devtools-open-sig dt)))))))
        (batch
          (lambda ()
            (signal-set! (devtools-open-sig dt) next)
            (signal-set! (devtools-menu-sig dt) #f)
            (signal-set! (dt-dropdown-sig dt) #f)
            (if (not next)
                (begin
                  (signal-set! (devtools-pick-sig dt) #f)
                  (signal-set! (devtools-hover-sig dt) 0)))
            (if next (devtools-refresh! dt))))))

    (define (devtools-toggle-menu! dt)
      (let ((next (not (untrack (lambda () (signal-get (devtools-menu-sig dt)))))))
        (batch
          (lambda ()
            (signal-set! (devtools-menu-sig dt) next)
            (if (not next) (signal-set! (dt-dropdown-sig dt) #f))))))

    (define (devtools-toggle-undocked! dt)
      (let ((next (not (untrack (lambda () (signal-get (devtools-undocked-sig dt)))))))
        (batch
          (lambda ()
            (signal-set! (devtools-open-sig dt) #t)
            (signal-set! (devtools-undocked-sig dt) next)
            (signal-set! (devtools-menu-sig dt) #f)
            (signal-set! (dt-dropdown-sig dt) #f)
            (devtools-refresh! dt)))))

    (define (devtools-start-pick! dt)
      (batch
        (lambda ()
          (signal-set! (devtools-open-sig dt) #t)
          (signal-set! (devtools-menu-sig dt) #f)
          (signal-set! (dt-dropdown-sig dt) #f)
          (signal-set! (devtools-pick-sig dt) #t)
          (signal-set! (devtools-hover-sig dt) 0)
          (devtools-refresh! dt))))

    (define (devtools-select-node! dt node-id)
      (batch
        (lambda ()
          (signal-set! (devtools-selected-sig dt) node-id)
          (signal-set! (devtools-pick-sig dt) #f)
          (signal-set! (devtools-hover-sig dt) 0)
          (signal-set! (dt-tab-sig dt) 'elements)
          (devtools-refresh! dt))))

    (define (devtools-set-hover-node! dt node-id)
      (if (not (= node-id (untrack (lambda () (signal-get (devtools-hover-sig dt))))))
          (signal-set! (devtools-hover-sig dt) node-id)))

    (define (devtools-record-frame! dt root)
      (if (untrack (lambda () (signal-get (devtools-open-sig dt))))
          (begin
            (signal-update! (dt-frames-sig dt) (lambda (n) (+ n 1)))
            (if root (signal-set! (dt-nodes-sig dt) (scene-node-count root))))))

    (define (toggle-collapse! dt id)
      (signal-update! (dt-collapsed-sig dt)
        (lambda (xs)
          (if (memv id xs)
              (let loop ((ys xs) (acc '()))
                (cond ((null? ys) (reverse acc))
                      ((= (car ys) id) (loop (cdr ys) acc))
                      (else (loop (cdr ys) (cons (car ys) acc)))))
              (cons id xs)))))

    ;; ---- UI Pieces ----------------------------------------------------
    (define (dt-tab-btn label active-fn on-click)
      (pressable
        (lambda (_) (on-click))
        (lambda (h _a _f)
          `(box (height 34 direction column justify space-between padding (0 7)
                 flex-shrink 0 devtools-ignore #t
                 bg ,(lambda () (if (signal-get h) DT-HOVER 0)))
             (box (height 2 devtools-ignore #t))
             (text (font-size 12.0 weight 600 wrap none
                    color ,(lambda () (if (active-fn) DT-TEXT DT-MUTED)))
                   ,label)
             (box (height 2 devtools-ignore #t
                   bg ,(lambda () (if (active-fn) DT-ACCENT 0))))))))

    (define (dt-btn label active? on-click)
      (pressable
        (lambda (_) (on-click))
        (lambda (h _a _f)
          `(box (height 24 padding (0 7) radius 4.0 direction row align center justify center
                 flex-shrink 0 devtools-ignore #t
                 bg ,(lambda ()
                       (cond
                         ((if (procedure? active?) (active?) active?) DT-ACCENT)
                         ((signal-get h) DT-HOVER)
                         (else 0)))
                 border-width 1.0
                 border-color ,(lambda ()
                                 (if (if (procedure? active?) (active?) active?)
                                     DT-ACCENT DT-BORDER)))
             (text (font-size 11.5 weight 600 wrap none color ,DT-TEXT)
                   ,label)))))

    (define (dt-menu-divider)
      `(box (height 1 flex-shrink 0 margin (4 8) devtools-ignore #t bg ,DT-BORDER)))

    (define (dt-menu-item label shortcut on-click)
      (pressable
        (lambda (_) (on-click))
        (lambda (h _a _f)
          `(box (height 28 flex-shrink 0 direction row align center justify space-between
                 padding (0 12) margin (0 4) radius 4.0 devtools-ignore #t
                 bg ,(lambda () (if (signal-get h) #x2B5288FF 0)))
             (text (font-size 12.0 wrap none color ,DT-TEXT) ,label)
             ,(if (and (string? shortcut) (> (string-length shortcut) 0))
                  `(text (font-size 11.0 font-family mono wrap none
                          color ,(lambda () (if (signal-get h) DT-TEXT DT-MUTED)))
                         ,shortcut)
                  `(box (width 1 height 1 devtools-ignore #t)))))))

    (define (dt-section-header title)
      `(box (height 26 flex-shrink 0 direction row align center padding (6 12 2 12)
             devtools-ignore #t)
         (text (font-size 10.5 weight 700 font-family mono wrap none color ,DT-MUTED) ,title)))

    (define (dt-prop-row row)
      (let ((k (list-ref row 0))
            (v (list-ref row 1))
            (swatch (list-ref row 2)))
        `(box (height 22 flex-shrink 0 direction row align center gap 6 padding (0 12 0 18)
               clip #t devtools-ignore #t)
           (text (font-size 12.5 font-family mono wrap none color ,DT-ATTR)
                 ,(string-append k ":"))
           ,@(if swatch
                 `((box (width 11 height 11 radius 2.0 flex-shrink 0
                         bg ,swatch border-width 1.0 border-color #xFFFFFF66)))
                 '())
           (text (font-size 12.5 font-family mono wrap none color ,DT-VAL)
                 ,v))))

    ;; Real scrollable container with wheel support & non-shrinking inner column
    (define (dt-scroll-box height-px gap-px . children)
      (let* ((scroll-y-sig (make-signal 0.0))
             (inner (mount-vnode `(box (direction column flex-shrink 0 gap ,gap-px
                                        padding (4 6 12 4) devtools-ignore #t)
                                     ,@children)))
             (node (mount-vnode `(scroll-view (height ,height-px flex-shrink 0
                                               direction column clip #t
                                               devtools-ignore #t bg ,DT-BG)
                                   ,inner))))
        (create-effect
          (lambda ()
            (let* ((ms (max 0.0 (- (node-rect-h inner) (node-rect-h node))))
                   (sy (max 0.0 (min ms (signal-get scroll-y-sig)))))
              (node-scroll-set! node 0.0 sy))))
        (node-prop-set! node 'on-wheel
          (lambda (ev)
            (let* ((dy (cadr ev))
                   (ms (max 0.0 (- (node-rect-h inner) (node-rect-h node))))
                   (cur (untrack (lambda () (signal-get scroll-y-sig))))
                   (nxt (max 0.0 (min ms (- cur dy)))))
              (signal-set! scroll-y-sig nxt)
              'stop)))
        node))

    ;; 1. Alt-triggered Native-Style Top Menu Bar + Hover/Click Dropdown
    (define (build-dev-menubar dt)
      (ui-show (devtools-menu-sig dt)
        (lambda ()
          (let* ((ws (untrack (lambda () (signal-get window-size-signal))))
                 (ww (let ((v (vector-ref ws 0))) (if (> v 0.0) v 1180.0)))
                 (wh (let ((v (vector-ref ws 1))) (if (> v 0.0) v 720.0)))
                 (dd-sig (dt-dropdown-sig dt))
                 (close-menu!
                   (lambda ()
                     (batch
                       (lambda ()
                         (signal-set! dd-sig #f)
                         (signal-set! (devtools-menu-sig dt) #f))))))
            `(box (position absolute pos-x 0 pos-y 0 width 0 height 0 devtools-ignore #t)
               ;; Top Menu Bar
               ,(portal 0 0 ww 28
                  `(box (flex 1 direction row align center justify space-between
                         padding (0 8) devtools-ignore #t
                         bg #x202227FF border-width 1.0 border-color ,DT-BORDER)
                     (box (direction row align center gap 2 devtools-ignore #t)
                       ,(let ((hovered? (make-signal #f)))
                          `(box (height 22 padding (0 10) radius 3.0 direction row align center
                                 devtools-ignore #t
                                 bg ,(lambda ()
                                       (if (or (eq? (signal-get dd-sig) 'developer)
                                               (signal-get hovered?))
                                           DT-HOVER 0))
                                 on-hover-change ,(lambda (hov?)
                                                    (signal-set! hovered? hov?)
                                                    (if hov? (signal-set! dd-sig 'developer)))
                                 on-click ,(lambda (_)
                                             (signal-set! dd-sig
                                               (if (eq? (signal-get dd-sig) 'developer)
                                                   #f 'developer))))
                             (text (font-size 12.0 wrap none color ,DT-TEXT) "Developer"))))
                     (text (font-size 11.0 wrap none color ,DT-MUTED)
                           "Alt: Hide  ·  F12: Inspector")))
               ;; Click-outside backdrop when dropdown is open
               ,(ui-show (make-computed (lambda () (eq? (signal-get dd-sig) 'developer)))
                  (lambda ()
                    (portal 0 28 ww (max 100.0 (- wh 28.0))
                      `(box (flex 1 devtools-ignore #t bg 0
                             on-click ,(lambda (_) (close-menu!)))))))
               ;; Floating Dropdown Menu under "Developer"
               ,(ui-show (make-computed (lambda () (eq? (signal-get dd-sig) 'developer)))
                  (lambda ()
                    (portal 6 28 248 258
                      `(box (flex 1 direction column padding (5 0) radius 6.0
                             devtools-ignore #t
                             bg #x23252BFF border-width 1.0 border-color #x3E424FFF
                             shadow-color #x000000CC shadow-blur 18.0)
                         ,(dt-menu-item
                            (lambda ()
                              (if (signal-get (devtools-open-sig dt))
                                  "✓  Inspector"
                                  "   Inspector"))
                            "F12"
                            (lambda () (devtools-toggle-open! dt)))
                         ,(dt-menu-item
                            "   Pick Element"
                            "Ctrl+Shift+C"
                            (lambda () (devtools-start-pick! dt)))
                         ,(dt-menu-item
                            "   Issues"
                            ""
                            (lambda ()
                              (batch
                                (lambda ()
                                  (signal-set! (dt-tab-sig dt) 'issues)
                                  (signal-set! (devtools-open-sig dt) #t)
                                  (signal-set! dd-sig #f)
                                  (signal-set! (devtools-menu-sig dt) #f)
                                  (devtools-refresh! dt)))))
                         ,(dt-menu-item
                            "   Console"
                            ""
                            (lambda ()
                              (batch
                                (lambda ()
                                  (signal-set! (dt-tab-sig dt) 'console)
                                  (signal-set! (devtools-open-sig dt) #t)
                                  (signal-set! dd-sig #f)
                                  (signal-set! (devtools-menu-sig dt) #f)))))
                         ,(dt-menu-divider)
                         ,(dt-menu-item
                            (lambda ()
                              (if (signal-get (devtools-undocked-sig dt))
                                  "   Dock to Main Window"
                                  "   Pop Out to Window"))
                            ""
                            (lambda () (devtools-toggle-undocked! dt)))
                         ,(dt-menu-item
                            "   Toggle Theme"
                            ""
                            (lambda () (toggle-theme!) (close-menu!)))
                         ,(dt-menu-divider)
                         ,(dt-menu-item
                            "   Hide Menu Bar"
                            "Alt"
                            (lambda () (close-menu!))))))))))))

    ;; 2. Chrome-Style Element Highlight Overlay (content box + bounds tag)
    (define (build-highlight-overlay dt root-getter)
      (let ((active-id-sig
              (make-computed
                (lambda ()
                  (if (signal-get (devtools-open-sig dt))
                      (let ((hid (signal-get (devtools-hover-sig dt))))
                        (if (> hid 0) hid (signal-get (devtools-selected-sig dt))))
                      0)))))
        (ui-show (make-computed (lambda () (> (signal-get active-id-sig) 0)))
          (lambda ()
            (let* ((ws (untrack (lambda () (signal-get window-size-signal))))
                   (ww (let ((v (vector-ref ws 0))) (if (> v 0.0) v 1180.0)))
                   (wh (let ((v (vector-ref ws 1))) (if (> v 0.0) v 720.0))))
              (portal 0 0 1 1
                `(box (width 1 height 1 clip #f devtools-ignore #t)
                   ,(let ((hc (canvas ww wh
                      (lambda (p _w _h)
                        (let* ((id (signal-get active-id-sig))
                               (_rev (signal-get (devtools-rev-sig dt)))
                               (root (root-getter))
                               (node (and root (> id 0) (inspector-find-node-by-id root id))))
                          (if node
                              (let-values (((ax ay) (node-absolute-xy node)))
                                (let* ((nw (max 2.0 (node-rect-w node)))
                                       (nh (max 2.0 (node-rect-h node)))
                                       (lbl (string-append "<" (symbol->string (node-kind node))
                                                           " #" (number->string id) "> "
                                                           (inspector-fmt-num (node-rect-w node)) "×"
                                                           (inspector-fmt-num (node-rect-h node))))
                                       (ly (if (> ay 24.0) (- ay 22.0) (+ ay nh 4.0))))
                                  (painter-quad! p ax ay nw nh #x4A90E238 0.0)
                                  (painter-quad! p ax ay nw 2.0 #x4A90E2EE 0.0)
                                  (painter-quad! p ax (+ ay nh -2.0) nw 2.0 #x4A90E2EE 0.0)
                                  (painter-quad! p ax ay 2.0 nh #x4A90E2EE 0.0)
                                  (painter-quad! p (+ ax nw -2.0) ay 2.0 nh #x4A90E2EE 0.0)
                                  (painter-quad! p ax ly 210.0 20.0 #x1E1F22EE 3.0)
                                  (painter-text! p lbl (+ ax 6.0) (+ ly 4.0) 10.5 #x6CB6FFFF 200.0)))))))))
                      (node-prop-set! hc 'clip #f)
                      hc))))))))

    ;; 3. Elements Tab (XML Tree + Styles / Animation / State & Events)
    (define (build-elements-tab dt root-getter body-h)
      (let* ((bh-fn (if (procedure? body-h) body-h (lambda () body-h)))
             (tree-h (lambda () (max 180.0 (floor (* (bh-fn) 0.50)))))
             (detail-h (lambda ()
                         (let* ((bh (bh-fn))
                                (th (max 180.0 (floor (* bh 0.50)))))
                           (max 150.0 (- bh th 30.0)))))
             (rows-sig
               (make-computed
                 (lambda ()
                   (let ((_rev (signal-get (devtools-rev-sig dt)))
                         (col (signal-get (dt-collapsed-sig dt)))
                         (root (root-getter)))
                     (if root (inspector-flatten-tree root col 260) '())))))
             (sel-sig (devtools-selected-sig dt))
             (subtab-sig (dt-subtab-sig dt)))
        `(box (flex 1 direction column devtools-ignore #t)
           ;; SXML / XML Structure Tree (syntax-highlighted monospace, 24px rows)
           ,(dt-scroll-box tree-h 0
              (ui-for rows-sig
                (lambda (r) (node-id (car r)))
                (lambda (row-sig)
                  (let* ((r (untrack (lambda () (signal-get row-sig))))
                         (node (list-ref r 0))
                         (nid (node-id node))
                         (depth (list-ref r 1))
                         (has-kids? (list-ref r 2))
                         (indent (min 180 (* depth 16))))
                    `(box (height 24 flex-shrink 0 direction row align center
                           padding (0 8 0 ,(+ 6 indent))
                           gap 4 clip #t devtools-ignore #t
                           bg ,(lambda ()
                                 (if (= (signal-get sel-sig) nid) DT-SELECT 0)))
                       ,(if (> depth 0)
                            `(box (width 1 height 18 flex-shrink 0 bg #x333640CC devtools-ignore #t))
                            `(box (width 1 height 1 flex-shrink 0 devtools-ignore #t)))
                       ,(pressable
                          (lambda (_)
                            (if (list-ref (untrack (lambda () (signal-get row-sig))) 2)
                                (toggle-collapse! dt nid)))
                          (lambda (h _a _f)
                            `(box (width 16 height 18 flex-shrink 0 direction row align center justify center
                                   radius 3.0 devtools-ignore #t
                                   bg ,(lambda ()
                                         (if (and (list-ref (signal-get row-sig) 2) (signal-get h))
                                             DT-HOVER 0)))
                               (text (font-size 11.0 font-family mono weight 700 wrap none color ,DT-MUTED)
                                     ,(lambda ()
                                        (let ((cur (signal-get row-sig)))
                                          (if (list-ref cur 2)
                                              (if (list-ref cur 3) "v" ">")
                                              "")))))))
                       ,(pressable (lambda (_) (signal-set! sel-sig nid))
                          (lambda (h _a _f)
                            `(box (flex 1 height 22 direction row align center gap 5 clip #t
                                   radius 3.0 padding (0 4) devtools-ignore #t
                                   bg ,(lambda () (if (and (signal-get h)
                                                           (not (= (signal-get sel-sig) nid)))
                                                      DT-HOVER 0)))
                               (text (font-size 12.5 font-family mono wrap none color ,DT-TAG)
                                     ,(lambda () (string-append "<" (list-ref (signal-get row-sig) 4))))
                               (text (font-size 12.0 font-family mono wrap none color ,DT-ID)
                                     ,(lambda () (list-ref (signal-get row-sig) 5)))
                               (text (font-size 11.5 font-family mono wrap none color ,DT-MUTED)
                                     ,(lambda () (list-ref (signal-get row-sig) 6)))
                               ,(ui-show (make-computed (lambda () (> (string-length (list-ref (signal-get row-sig) 7)) 0)))
                                  (lambda ()
                                    `(text (font-size 12.0 font-family mono wrap none color ,DT-STR)
                                           ,(lambda () (list-ref (signal-get row-sig) 7)))))
                               ,(ui-show (make-computed (lambda () (> (string-length (list-ref (signal-get row-sig) 8)) 0)))
                                  (lambda ()
                                    `(text (font-size 11.0 font-family mono wrap none color ,DT-BADGE)
                                           ,(lambda () (list-ref (signal-get row-sig) 8)))))
                               (text (font-size 12.5 font-family mono wrap none color ,DT-TAG) ">")))))))))

           ;; Sub-tab Bar: Styles & Animation | State & Events
           (box (height 34 flex-shrink 0 direction row align center gap 4 padding (0 8)
                 devtools-ignore #t bg ,DT-SURFACE
                 border-width 1.0 border-color ,DT-BORDER)
             ,(dt-tab-btn "Styles & Animation" (lambda () (eq? (signal-get subtab-sig) 'styles))
                          (lambda () (signal-set! subtab-sig 'styles)))
             ,(dt-tab-btn "State & Events" (lambda () (eq? (signal-get subtab-sig) 'events))
                          (lambda () (signal-set! subtab-sig 'events))))

           ;; Selected Node Inspector Details (scrollable; rebuilds on sel-sig OR rev-sig)
           ,(dt-scroll-box detail-h 3
              (ui-for
                (make-computed
                  (lambda ()
                    (list (cons (signal-get sel-sig)
                                (signal-get (devtools-rev-sig dt))))))
                (lambda (k) k)
                (lambda (k-sig)
                  (let* ((k (untrack (lambda () (signal-get k-sig))))
                         (id (car k))
                         (root (root-getter))
                         (node (and root (> id 0) (inspector-find-node-by-id root id))))
                    (cond
                      ((<= id 0)
                       `(box (padding (16 12) flex-shrink 0 devtools-ignore #t)
                          (text (font-size 11.5 color ,DT-MUTED)
                                "点击上方节点或点击工具栏 Pick 拾取页面元素")))
                      ((not node)
                       `(text (font-size 11.0 padding (8 10) color ,DT-MUTED) "Node no longer mounted."))
                      (else
                        (let* ((parts (inspector-classify-props node))
                               (layout-rows (list-ref parts 0))
                               (style-rows  (list-ref parts 1))
                               (anim-rows   (list-ref parts 2))
                               (event-rows  (list-ref parts 3)))
                          `(box (direction column flex-shrink 0 gap 3 devtools-ignore #t)
                             ,(ui-show (make-computed (lambda () (eq? (signal-get subtab-sig) 'styles)))
                                (lambda ()
                                  `(box (direction column flex-shrink 0 gap 2 devtools-ignore #t)
                                     ,(dt-section-header "LAYOUT & BOX MODEL")
                                     ,@(map dt-prop-row layout-rows)
                                     ,(dt-section-header "STYLES & APPEARANCE")
                                     ,@(if (pair? style-rows)
                                           (map dt-prop-row style-rows)
                                           `((text (font-size 11.0 padding (2 10) color ,DT-MUTED) "(none)")))
                                     ,(dt-section-header "ANIMATION & TRANSFORM")
                                     ,@(map dt-prop-row anim-rows))))
                             ,(ui-show (make-computed (lambda () (eq? (signal-get subtab-sig) 'events)))
                                (lambda ()
                                  `(box (direction column flex-shrink 0 gap 2 devtools-ignore #t)
                                     ,(dt-section-header "STATE & EVENT HANDLERS")
                                     ,@(map dt-prop-row event-rows)))))))))))))))

    ;; 4. Issues Tab (Live Automatic Diagnostics)
    (define (build-issues-tab dt root-getter body-h)
      (let ((issues-sig
              (make-computed
                (lambda ()
                  (let* ((_rev (signal-get (devtools-rev-sig dt)))
                         (ws (signal-get window-size-signal))
                         (root (root-getter)))
                    (if root (inspector-scan-issues root (vector-ref ws 0) (vector-ref ws 1)) '()))))))
        (dt-scroll-box body-h 6
          (ui-show (make-computed (lambda () (null? (signal-get issues-sig))))
            (lambda ()
              `(text (font-size 12.0 color #x56D364FF) "OK: 未检测到布局、Portal 或交互问题")))
          (ui-for issues-sig
            (lambda (it) (string-append (number->string (list-ref it 1)) ":" (list-ref it 2)))
            (lambda (it-sig)
              (let* ((it (untrack (lambda () (signal-get it-sig))))
                     (sev (list-ref it 0))
                     (nid (list-ref it 1))
                     (title (list-ref it 2))
                     (detail (list-ref it 3)))
                (pressable (lambda (_) (devtools-select-node! dt nid))
                  (lambda (h _a _f)
                    `(box (direction column flex-shrink 0 gap 3 padding 8 radius 4.0 devtools-ignore #t
                           bg ,(lambda () (if (signal-get h) DT-HOVER DT-SURFACE))
                           border-width 1.0 border-color ,(if (eq? sev 'warn) DT-WARN DT-ACCENT))
                       (text (font-size 11.5 weight 700 wrap none
                              color ,(if (eq? sev 'warn) DT-WARN DT-TAG))
                             ,(string-append (if (eq? sev 'warn) "[WARN] " "[INFO] ") title))
                       (text (font-size 10.5 font-family mono wrap none color ,DT-MUTED)
                             ,detail))))))))))

    ;; 5. Console Tab (Runtime Logs + Frame Stats)
    (define (build-console-tab dt body-h)
      (let ((bh-fn (if (procedure? body-h) body-h (lambda () body-h))))
        `(box (height ,bh-fn direction column gap 4 devtools-ignore #t bg ,DT-BG)
           (box (height 28 flex-shrink 0 direction row align center justify space-between padding (0 8)
                 devtools-ignore #t bg ,DT-SURFACE border-width 1.0 border-color ,DT-BORDER)
             (text (font-size 11.0 font-family mono wrap none color ,DT-MUTED)
                   ,(lambda ()
                      (string-append "Frames: " (number->string (signal-get (dt-frames-sig dt)))
                                     "  ·  Nodes: " (number->string (signal-get (dt-nodes-sig dt))))))
             ,(dt-btn "Clear" #f (lambda () (ui-devtools-clear-logs!))))
           ,(dt-scroll-box (lambda () (max 100.0 (- (bh-fn) 32.0))) 3
              (ui-for (ui-devtools-logs-sig)
                (lambda (e) (car e))
                (lambda (e-sig)
                  (let* ((e (untrack (lambda () (signal-get e-sig))))
                         (lvl (list-ref e 1))
                         (tag (list-ref e 2))
                         (msg (list-ref e 3))
                         (col (cond ((eq? lvl 'error) DT-ERR)
                                    ((eq? lvl 'warn)  DT-WARN)
                                    (else DT-TEXT))))
                    `(box (height 20 flex-shrink 0 direction row align center gap 6 padding (0 6) devtools-ignore #t)
                       (text (font-size 10.5 font-family mono weight 700 wrap none color ,col)
                             ,(string-append "[" tag "]"))
                       (text (font-size 10.5 font-family mono wrap none color ,DT-TEXT) ,msg)))))))))

    ;; 6. Shared Chrome-DevTools Panel (used both Docked and Popped-Out)
    (define (ui-devtools-panel dt root-getter body-h)
      (let ((tab-sig (dt-tab-sig dt)))
        `(box (flex 1 direction column devtools-ignore #t
               bg ,DT-BG border-width 1.0 border-color ,DT-BORDER
               shadow-color #x000000AA shadow-blur 20.0)
           ;; Top DevTools Toolbar (Pick + Underline Tabs + Refresh + Pop/Dock + Close)
           (box (height 34 flex-shrink 0 direction row align center justify space-between
                 padding (0 6) gap 4 devtools-ignore #t
                 bg ,DT-SURFACE border-width 1.0 border-color ,DT-BORDER)
             (box (direction row align center gap 2 devtools-ignore #t)
               ,(dt-btn "Pick" (lambda () (signal-get (devtools-pick-sig dt)))
                        (lambda ()
                          (signal-update! (devtools-pick-sig dt) not)
                          (signal-set! (devtools-hover-sig dt) 0)))
               ,(dt-tab-btn "Elements" (lambda () (eq? (signal-get tab-sig) 'elements))
                            (lambda () (signal-set! tab-sig 'elements) (devtools-refresh! dt)))
               ,(dt-tab-btn "Issues" (lambda () (eq? (signal-get tab-sig) 'issues))
                            (lambda () (signal-set! tab-sig 'issues) (devtools-refresh! dt)))
               ,(dt-tab-btn "Console" (lambda () (eq? (signal-get tab-sig) 'console))
                            (lambda () (signal-set! tab-sig 'console))))
             (box (direction row align center gap 3 devtools-ignore #t)
               ,(dt-btn "Ref" #f (lambda () (devtools-refresh! dt)))
               ,(dt-btn (lambda () (if (signal-get (devtools-undocked-sig dt)) "Dock" "Pop"))
                        (lambda () (signal-get (devtools-undocked-sig dt)))
                        (lambda () (devtools-toggle-undocked! dt)))
               ,(dt-btn "×" #f (lambda () (devtools-toggle-open! dt)))))

           ;; Active Tab Body
           ,(ui-show (make-computed (lambda () (eq? (signal-get tab-sig) 'elements)))
              (lambda () (build-elements-tab dt root-getter body-h)))
           ,(ui-show (make-computed (lambda () (eq? (signal-get tab-sig) 'issues)))
              (lambda () (build-issues-tab dt root-getter body-h)))
           ,(ui-show (make-computed (lambda () (eq? (signal-get tab-sig) 'console)))
              (lambda () (build-console-tab dt body-h))))))

    ;; 7. Docked Right Chrome-DevTools Drawer (hidden when popped out into its own window)
    (define (build-devtools-drawer dt root-getter)
      (ui-show (make-computed
                 (lambda ()
                   (and (signal-get (devtools-open-sig dt))
                        (not (signal-get (devtools-undocked-sig dt))))))
        (lambda ()
          (let* ((ws (untrack (lambda () (signal-get window-size-signal))))
                 (ww (let ((v (vector-ref ws 0))) (if (> v 0.0) v 1180.0)))
                 (wh (let ((v (vector-ref ws 1))) (if (> v 0.0) v 720.0)))
                 (dw (min 500.0 (max 400.0 (* ww 0.42))))
                 (body-h (max 240.0 (- wh 36.0))))
            (portal (- ww dw) 0 dw wh
              (ui-devtools-panel dt root-getter body-h))))))

    ;; Top-level unified DevTools overlay component
    (define (ui-devtools-overlay dt root-getter)
      `(box (position absolute pos-x 0 pos-y 0 width 0 height 0 devtools-ignore #t)
         ,(build-highlight-overlay dt root-getter)
         ,(build-dev-menubar dt)
         ,(build-devtools-drawer dt root-getter)))
))
