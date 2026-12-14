; (npl ui ds apple-hig) — Apple Human Interface Guidelines (https://developer.apple.com/design/human-interface-guidelines/)
;
; Implements Apple semantic system colors, continuous squircle corner geometry
; (corner-style 'continuous), Liquid Glass / Vibrancy surfaces, physics-driven
; springs via (response, damping-ratio), NavigationSplitView, Inset Grouped
; Lists with per-corner radii, Sliding Segmented Control, Toggle, Stepper,
; and Floating Glass Toolbars.
(define-library (npl ui ds apple-hig)
  (export apple-dark-theme apple-light-theme
          hig-window-chrome hig-sidebar hig-glass-toolbar
          hig-button hig-segmented-control hig-toggle
          hig-inset-group hig-list-row hig-stepper
          hig-search-field hig-card hig-badge hig-slider hig-disclosure-group hig-sheet
          hig-type hig-alert hig-action-sheet hig-popover hig-context-menu
          hig-tab-bar hig-page-control hig-progress-linear hig-progress-ring
          hig-gauge hig-color-well hig-date-picker hig-picker
          hig-checkbox hig-radio-group hig-text-field hig-text-view
          hig-token-field hig-outline-view hig-path-control hig-box)
  (import (scheme base)
          (scheme inexact)
          (npl ui native)
          (npl ui signal)
          (npl ui scene)
          (npl ui anim)
          (npl ui sxml)
          (npl ui theme)
          (npl ui draw)
          (npl ui canvas)
          (npl ui text-edit)
          (npl ui primitives)
          (npl ui components)
          (npl ui ds apple-hig-ext))
  (begin
    ;; ---- Apple HIG Semantic System Colors (Dark & Light) -------------
    (define apple-dark-theme
      '((name . dark)
        (ds . apple-hig)
        (bg . #x1C1C1EFF)               ; systemBackground (macOS/iOS dark)
        (surface . #x2C2C2EFF)          ; secondarySystemBackground
        (surface-alt . #x3A3A3CFF)      ; tertiarySystemBackground
        (surface-hover . #x444446FF)
        (surface-active . #x48484AFF)
        (sidebar-bg . #x242426EE)
        (border . #x54545866)           ; separator
        (separator . #x54545899)
        (border-focus . #x0A84FFFF)
        (focus-ring . #x0A84FF66)
        (accent . #x0A84FFFF)           ; systemBlue (dark)
        (accent-hover . #x409CFFFF)
        (accent-active . #x0071E3FF)
        (accent-tint . #x0A84FF33)
        (accent-text . #xFFFFFFFF)
        (text . #xFFFFFFFF)             ; label
        (text-muted . #xEBEBF599)       ; secondaryLabel
        (text-tertiary . #xEBEBF54D)    ; tertiaryLabel
        (danger . #xFF453AFF)           ; systemRed
        (success . #x30D158FF)          ; systemGreen
        (warning . #xFF9F0AFF)          ; systemOrange
        (indigo . #x5E5CE6FF)           ; systemIndigo
        (pink . #xFF375FFF)             ; systemPink
        (selection . #x0A84FF44)
        (glass-tint . #xFFFFFF1A)
        (glass-rim . #xFFFFFF99)
        (radius-sm . 8.0)
        (radius-md . 12.0)
        (radius-lg . 18.0)
        (radius-xl . 22.0)
        (font-sm . 12.0)
        (font-md . 14.0)
        (font-lg . 18.0)))

    (define apple-light-theme
      '((name . light)
        (ds . apple-hig)
        (bg . #xF2F2F7FF)               ; systemGroupedBackground (light)
        (surface . #xFFFFFFFF)          ; secondarySystemGroupedBackground
        (surface-alt . #xE5E5EAFF)      ; tertiarySystemFill
        (surface-hover . #xEBEBF0FF)
        (surface-active . #xD1D1D6FF)
        (sidebar-bg . #xE8E8EDEE)
        (border . #x3C3C4330)
        (separator . #x3C3C4329)
        (border-focus . #x007AFFFF)
        (focus-ring . #x007AFF55)
        (accent . #x007AFFFF)           ; systemBlue (light)
        (accent-hover . #x268EFFFF)
        (accent-active . #x0062CCFF)
        (accent-tint . #x007AFF22)
        (accent-text . #xFFFFFFFF)
        (text . #x000000FF)
        (text-muted . #x3C3C4399)
        (text-tertiary . #x3C3C434D)
        (danger . #xFF3B30FF)
        (success . #x34C759FF)
        (warning . #xFF9500FF)
        (indigo . #x5856D6FF)
        (pink . #xFF2D55FF)
        (selection . #x007AFF33)
        (glass-tint . #xFFFFFF99)
        (glass-rim . #xFFFFFFEE)
        (radius-sm . 8.0)
        (radius-md . 12.0)
        (radius-lg . 18.0)
        (radius-xl . 22.0)
        (font-sm . 12.0)
        (font-md . 14.0)
        (font-lg . 18.0)))

    ;; ---- macOS Window Chrome (Traffic Lights + Translucent Titlebar) -
    (define (hig-window-chrome title . actions)
      `(box (direction row align center justify space-between height 44 padding (0 16)
             bg ,(lambda () (theme-token 'sidebar-bg))
             border-width 1.0 border-color ,(lambda () (theme-token 'separator)))
         (box (direction row align center gap 8)
           ;; Traffic light controls
           (box (width 12 height 12 radius 6.0 bg #xFF5F57FF))
           (box (width 12 height 12 radius 6.0 bg #xFEBC2EFF))
           (box (width 12 height 12 radius 6.0 bg #x28C840FF))
           (box (width 10))
           (text (font-size 14.0 weight 600 wrap none
                  color ,(lambda () (theme-token 'text)))
                 ,title))
         (box (direction row align center gap 8)
           ,@actions)))

    ;; ---- Apple HIG Vibrant Sidebar (NavigationSplitView left pane) ---
    (define (hig-sidebar section-title items active-idx-sig)
      `(box (direction column width 210 min-width 210 flex-shrink 0 padding (14 10) gap 4
             bg ,(lambda () (theme-token 'sidebar-bg))
             border-width 1.0 border-color ,(lambda () (theme-token 'separator)))
         (box (padding (4 10))
           (text (font-size 11.0 weight 700 wrap none
                  color ,(lambda () (theme-token 'text-muted)))
                 ,section-title))
         ,@(let loop ((i 0) (rest items) (acc '()))
             (if (null? rest)
                 (reverse acc)
                 (let* ((it (car rest))
                        (icon-id (car it))
                        (lbl (cadr it)))
                   (loop (+ i 1) (cdr rest)
                         (cons
                           (pressable
                             (lambda (_) (signal-set! active-idx-sig i))
                             (lambda (hovered active focused)
                               `(box (direction row align center gap 10 height 34 padding (0 10)
                                      radius 8.0 corner-style continuous
                                      transition ((transform ,motion-apple-snappy))
                                      bg ,(lambda ()
                                            (cond
                                              ((= (signal-get active-idx-sig) i)
                                               (theme-token 'accent))
                                              ((signal-get hovered)
                                               (theme-token 'surface-hover))
                                              (else 0))))
                                  ,(ui-icon icon-id 15
                                     (lambda ()
                                       (if (= (signal-get active-idx-sig) i)
                                           #xFFFFFFFF
                                           (theme-token 'accent))))
                                  (text (font-size 13.0 weight 500 wrap none
                                         color ,(lambda ()
                                                  (if (= (signal-get active-idx-sig) i)
                                                      #xFFFFFFFF
                                                      (theme-token 'text))))
                                        ,lbl))))
                           acc)))))))

    ;; ---- Liquid Glass Floating Toolbar (Apple HIG Vibrancy / Glass) --
    (define (hig-glass-toolbar . children)
      `(box (direction row align center justify space-evenly gap 8
             padding (8 16) radius 22.0 corner-style continuous
             glass #t glass-strength 0.65 glass-edge 20.0 glass-dispersion 0.35
             glass-tint ,(lambda () (theme-token 'glass-tint))
             glass-rim ,(lambda () (theme-token 'glass-rim))
             border-width 1.0 border-color ,(lambda () (theme-token 'glass-rim))
             shadow-color #x00000055 shadow-blur 20.0 shadow-oy 8.0)
         ,@children))

    ;; ---- Apple HIG Button (prominent / tinted / bordered / plain / pill)
    (define (hig-button label on-click . opts)
      (let* ((style (if (pair? opts) (car opts) 'prominent))
             (icon-id (if (and (pair? opts) (pair? (cdr opts))) (cadr opts) #f))
             (rad (if (eq? style 'pill) 18.0 9.0)))
        (pressable on-click
          (lambda (hovered active focused)
            (let ((fg-fn
                   (lambda ()
                     (cond
                       ((or (eq? style 'prominent) (eq? style 'filled) (eq? style 'pill)) #xFFFFFFFF)
                       ((or (eq? style 'tinted) (eq? style 'plain)) (theme-token 'accent))
                       (else (theme-token 'text))))))
              `(box (direction row align center justify center gap 6
                     height 34 padding (0 14)
                     radius ,rad corner-style continuous
                     transition ((transform ,motion-apple-snappy))
                     while-tap ((scale 0.95))
                     bg ,(lambda ()
                           (let ((h (signal-get hovered))
                                 (a (signal-get active)))
                             (cond
                               ((or (eq? style 'prominent) (eq? style 'filled) (eq? style 'pill))
                                (cond (a (theme-token 'accent-active))
                                      (h (theme-token 'accent-hover))
                                      (else (theme-token 'accent))))
                               ((eq? style 'tinted)
                                (if a (theme-token 'selection) (theme-token 'accent-tint)))
                               ((eq? style 'bordered)
                                (if h (theme-token 'surface-hover) (theme-token 'surface)))
                               (else
                                (if h (theme-token 'surface-hover) 0)))))
                     border-width ,(lambda ()
                                     (cond
                                       ((signal-get focused) 2.0)
                                       ((eq? style 'bordered) 1.0)
                                       (else 0.0)))
                     border-color ,(lambda ()
                                     (if (signal-get focused)
                                         (theme-token 'border-focus)
                                         (theme-token 'border)))
                     shadow-color ,(if (or (eq? style 'prominent) (eq? style 'pill))
                                       #x00000033 0)
                     shadow-blur ,(if (or (eq? style 'prominent) (eq? style 'pill)) 6.0 0.0)
                     shadow-oy 2.0)
                 ,@(if icon-id (list (ui-icon icon-id 14 fg-fn)) '())
                 (text (font-size 13.0 weight 600 wrap none color ,fg-fn)
                       ,label)))))))

    ;; ---- Apple HIG Segmented Control (with sliding spring indicator) -
    (define (hig-segmented-control labels active-idx-sig)
      `(box (direction row align center padding 3 gap 2
             radius 10.0 corner-style continuous
             bg ,(lambda () (theme-token 'surface))
             border-width 1.0 border-color ,(lambda () (theme-token 'border)))
         ,@(let loop ((i 0) (rest labels) (acc '()))
             (if (null? rest)
                 (reverse acc)
                 (let ((lbl (car rest)))
                   (loop (+ i 1) (cdr rest)
                         (cons
                           (pressable
                             (lambda (_) (signal-set! active-idx-sig i))
                             (lambda (hovered active focused)
                               `(box (flex 1 height 28 padding (0 12)
                                      align center justify center
                                      radius 7.5 corner-style continuous
                                      transition ((transform ,motion-apple-snappy))
                                      bg ,(lambda ()
                                            (if (= (signal-get active-idx-sig) i)
                                                (theme-token 'surface-active) 0))
                                      shadow-color ,(lambda ()
                                                      (if (= (signal-get active-idx-sig) i)
                                                          #x00000033 0))
                                      shadow-blur ,(lambda ()
                                                     (if (= (signal-get active-idx-sig) i)
                                                         4.0 0.0))
                                      shadow-oy 1.0)
                                  (text (font-size 12.0 weight 600 wrap none
                                         color ,(lambda () (theme-token 'text)))
                                        ,lbl))))
                           acc)))))))

    ;; ---- Apple HIG Toggle Switch (iOS/macOS green capsule + spring) --
    (define (hig-toggle checked-sig label)
      (pressable
        (lambda (_) (signal-update! checked-sig not))
        (lambda (hovered active focused)
          `(box (direction row align center justify space-between gap 12)
             (text (font-size 14.0 weight 400 wrap none
                    color ,(lambda () (theme-token 'text)))
                   ,label)
             (box (width 48 height 28 padding 3 radius 14.0 corner-style circular
                   direction row align center
                   justify ,(lambda () (if (signal-get checked-sig) 'end 'start))
                   bg ,(lambda ()
                         (if (signal-get checked-sig)
                             (theme-token 'success)
                             (theme-token 'surface-alt))))
               (box (width 22 height 22 radius 11.0 corner-style circular
                     layout-id ,(string-append "hig-tg-" label)
                     transition ((transform ,motion-apple-bouncy))
                     bg #xFFFFFFFF
                     shadow-color #x00000044 shadow-blur 4.0 shadow-oy 2.0)))))))

    ;; ---- Apple HIG Inset Grouped Settings List (per-corner radii) ----
    (define (hig-inset-group header . rows)
      (let ((n (length rows)))
        `(box (direction column gap 6)
           (box (padding (0 12))
             (text (font-size 12.0 weight 600 wrap none
                    color ,(lambda () (theme-token 'text-muted)))
                   ,header))
           (box (direction column gap 0
                 radius 12.0 corner-style continuous clip #t
                 bg ,(lambda () (theme-token 'surface))
                 border-width 1.0 border-color ,(lambda () (theme-token 'border)))
             ,@(let loop ((i 0) (rest rows) (acc '()))
                 (if (null? rest)
                     (reverse acc)
                     (let* ((r (car rest))
                            (rad (cond
                                   ((= n 1) (list 12.0 12.0 12.0 12.0))
                                   ((= i 0) (list 12.0 12.0 0.0 0.0))
                                   ((= i (- n 1)) (list 0.0 0.0 12.0 12.0))
                                   (else (list 0.0 0.0 0.0 0.0)))))
                       (loop (+ i 1) (cdr rest)
                             (cons
                               `(box (direction column radius ,rad corner-style continuous)
                                  ,r
                                  ,@(if (< i (- n 1))
                                        (list `(box (padding (0 0 0 16))
                                                 (box (height 1 bg ,(lambda () (theme-token 'separator))))))
                                        '()))
                               acc)))))))))

    (define (hig-list-row title subtitle trailing)
      `(box (direction row align center justify space-between padding (10 16) gap 12)
         (box (direction column gap 2 flex 1)
           (text (font-size 14.0 weight 500 wrap none
                  color ,(lambda () (theme-token 'text)))
                 ,title)
           ,@(if subtitle
                 (list `(text (font-size 12.0 weight 400 wrap none
                               color ,(lambda () (theme-token 'text-muted)))
                              ,subtitle))
                 '()))
         ,trailing))

    ;; ---- Apple HIG Stepper (- / + continuous squircle capsule) --------
    (define (hig-stepper value-sig lo hi step)
      `(box (direction row align center gap 10)
         (text (font-size 13.0 weight 600 font-family mono wrap none
                color ,(lambda () (theme-token 'text)))
               ,(lambda () (number->string (signal-get value-sig))))
         (box (direction row align center height 28
               radius 8.0 corner-style continuous
               bg ,(lambda () (theme-token 'surface-alt))
               border-width 1.0 border-color ,(lambda () (theme-token 'border)))
           ,(pressable
              (lambda (_)
                (signal-update! value-sig (lambda (v) (max lo (- v step)))))
              (lambda (hovered active focused)
                `(box (width 34 height 28 align center justify center
                       radius (8.0 0.0 0.0 8.0) corner-style continuous
                       bg ,(lambda () (if (signal-get hovered) (theme-token 'surface-hover) 0)))
                   ,(ui-icon 6 13 (lambda () (theme-token 'text))))))
           (box (width 1 height 16 bg ,(lambda () (theme-token 'separator))))
           ,(pressable
              (lambda (_)
                (signal-update! value-sig (lambda (v) (min hi (+ v step)))))
              (lambda (hovered active focused)
                `(box (width 34 height 28 align center justify center
                       radius (0.0 8.0 8.0 0.0) corner-style continuous
                       bg ,(lambda () (if (signal-get hovered) (theme-token 'surface-hover) 0)))
                   ,(ui-icon 7 13 (lambda () (theme-token 'text)))))))))

    ;; ---- Apple HIG Search Field (rounded capsule + search icon) ------
    (define (hig-search-field text-buf placeholder)
      `(box (direction row align center gap 8 padding (0 10)
             radius 10.0 corner-style continuous
             bg ,(lambda () (theme-token 'surface-alt)))
         ,(ui-icon 9 14 (lambda () (theme-token 'text-muted)))
         (box (flex 1)
           ,(ui-text-input text-buf placeholder))))

    ;; ---- Apple HIG Card (continuous squircle + soft ambient shadow) --
    (define (hig-card . children)
      `(box (direction column gap 10 padding 16
             radius 16.0 corner-style continuous
             bg ,(lambda () (theme-token 'surface))
             border-width 1.0 border-color ,(lambda () (theme-token 'border))
             shadow-color #x00000033 shadow-blur 14.0 shadow-oy 4.0)
         ,@children))

    ;; ---- Apple HIG Pill Badge ----------------------------------------
    (define (hig-badge label . opt-color)
      (let ((col (if (pair? opt-color) (car opt-color) 'accent)))
        `(box (padding (3 10) radius 999.0 corner-style circular
               bg ,(lambda () (if (integer? col) col (theme-token col))))
           (text (font-size 11.0 weight 600 wrap none color #xFFFFFFFF)
                 ,label))))

    ;; ---- Apple HIG Interactive Slider (shadowed circular knob) -------
    (define (hig-slider value-sig lo hi . opt-width)
      (let ((w (if (pair? opt-width) (car opt-width) 220.0))
            (dragging #f))
        (define (update-from-x x)
          (let* ((f (max 0.0 (min 1.0 (/ x (max 1.0 w)))))
                 (v (+ lo (* f (- hi lo)))))
            (signal-set! value-sig v)))
        (canvas w 26.0
          (lambda (p cw ch)
            (let* ((v (signal-get value-sig))
                   (f (max 0.0 (min 1.0 (/ (- v lo) (max 0.001 (- hi lo))))))
                   (cy (* ch 0.5))
                   (hx (+ 10.0 (* f (- cw 20.0)))))
              (painter-quad! p 10.0 (- cy 2.0) (- cw 20.0) 4.0
                             (theme-token 'surface-alt) 2.0)
              (painter-quad! p 10.0 (- cy 2.0) (max 0.0 (- hx 10.0)) 4.0
                             (theme-token 'accent) 2.0)
              (painter-circle! p hx (+ cy 1.0) 10.0 #x00000033)
              (painter-circle! p hx cy 9.5 #xFFFFFFFF)))
          'cursor 'pointer
          'on-pointer-down (lambda (x y btn) (set! dragging #t) (update-from-x x))
          'on-pointer-move (lambda (x y) (if dragging (update-from-x x)))
          'on-pointer-up (lambda (x y btn) (set! dragging #f)))))

    ;; ---- Apple HIG Disclosure Group (collapsible inset section) ------
    (define (hig-disclosure-group title initial-open? . rows)
      (disclosure initial-open?
        (lambda (open-sig toggle!)
          `(box (direction column radius 12.0 corner-style continuous clip #t
                 bg ,(lambda () (theme-token 'surface))
                 border-width 1.0 border-color ,(lambda () (theme-token 'border)))
             ,(pressable toggle!
                (lambda (h a f)
                  `(box (direction row align center justify space-between padding (10 16)
                         bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                     (text (font-size 13.0 weight 600 wrap none
                            color ,(lambda () (theme-token 'text)))
                           ,title)
                     ,(ui-icon (lambda () (if (signal-get open-sig) 3 1))
                               14 (lambda () (theme-token 'text-muted))))))
             ,(ui-show open-sig
                (lambda ()
                  `(box (direction column)
                     (box (height 1 bg ,(lambda () (theme-token 'separator))))
                     (box (direction column padding (10 16 14 16) gap 6)
                       ,@rows))))))))

    ;; ---- Apple HIG Modal Sheet (20px continuous squircle + spring) ---
    (define (hig-sheet open-sig title body-text on-done)
      (sheet-overlay open-sig #f
        (lambda ()
          `(box (direction column width 400 padding 20 gap 14
                 radius 20.0 corner-style continuous
                 transition ((transform ,motion-apple-smooth))
                 bg ,(lambda () (theme-token 'surface))
                 border-width 1.0 border-color ,(lambda () (theme-token 'border))
                 shadow-color #x00000077 shadow-blur 30.0 shadow-oy 12.0)
             (box (direction row align center justify space-between)
               (text (font-size 17.0 weight 700 color ,(lambda () (theme-token 'text)))
                     ,title)
               ,(hig-button "Done"
                            (lambda (ev)
                              (if on-done (on-done ev))
                              (signal-set! open-sig #f))
                            'filled))
             (text (font-size 13.0 color ,(lambda () (theme-token 'text-muted)))
                   ,body-text)))))
))
