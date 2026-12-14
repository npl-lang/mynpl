; (npl ui ds fluent2) — Microsoft Fluent 2 Design System (https://fluent2.microsoft.design/)
;
; Implements Fluent 2 neutral/brand token ramps, Mica & Acrylic translucent
; materials, subtle 4px/8px geometry, directional elevation shadows, Fast-Out
; Decelerate cubic-bezier motion, bottom-accent input focus indicators, and
; core Fluent 2 components.
(define-library (npl ui ds fluent2)
  (export fluent-dark-theme fluent-light-theme
          fluent-button fluent-card fluent-acrylic-card
          fluent-input fluent-switch fluent-checkbox
          fluent-badge fluent-pivot-tabs fluent-command-bar
          fluent-info-bar fluent-progress-bar fluent-persona fluent-slider fluent-dropdown fluent-dialog
          fluent-text fluent-accordion fluent-avatar fluent-avatar-group
          fluent-breadcrumb fluent-combobox fluent-data-grid fluent-divider
          fluent-drawer fluent-field fluent-link fluent-menu fluent-popover
          fluent-radio-group fluent-rating fluent-searchbox fluent-skeleton
          fluent-spin-button fluent-spinner fluent-tag fluent-tag-group
          fluent-textarea fluent-toast fluent-tooltip fluent-tree)
  (import (scheme base)
          (scheme inexact)
          (npl ui native)
          (npl ui signal)
          (npl ui scene)
          (npl ui anim)
          (npl ui sxml)
          (npl ui theme)
          (npl ui canvas)
          (npl ui draw)
          (npl ui text-edit)
          (npl ui primitives)
          (npl ui components)
          (npl ui ds fluent2-ext))
  (begin
    ;; ---- Fluent 2 Official Token Ramps (Microsoft Brand Blue) --------
    (define fluent-dark-theme
      '((name . dark)
        (ds . fluent2)
        (bg . #x1F1F1FFF)
        (surface . #x292929FF)
        (surface-alt . #x242424FF)
        (surface-elevated . #x333333FF)
        (surface-hover . #x383838FF)
        (surface-active . #x2E2E2EFF)
        (border . #x525252FF)
        (border-subtle . #x3D3D3DFF)
        (border-focus . #x479EF5FF)
        (focus-ring . #x479EF555)
        (accent . #x115EA3FF)
        (accent-hover . #x0F6CBDFF)
        (accent-active . #x0C3B5EFF)
        (accent-text . #xFFFFFFFF)
        (brand-fg . #x479EF5FF)
        (brand-tint . #x0E4775FF)
        (text . #xFFFFFFFF)
        (text-muted . #xADADADFF)
        (danger . #xDC626DFF)
        (danger-bg . #x3B0A0DFF)
        (success . #x54B054FF)
        (success-bg . #x052505FF)
        (warning . #xFCE100FF)
        (warning-bg . #x433519FF)
        (info-bg . #x1C2836FF)
        (selection . #x115EA366)
        (acrylic-tint . #x2B2B2B99)
        (acrylic-rim . #xFFFFFF33)
        (radius-sm . 2.0)
        (radius-md . 4.0)
        (radius-lg . 8.0)
        (font-sm . 12.0)
        (font-md . 14.0)
        (font-lg . 18.0)))

    (define fluent-light-theme
      '((name . light)
        (ds . fluent2)
        (bg . #xF5F5F5FF)
        (surface . #xFFFFFFFF)
        (surface-alt . #xFAFAFAFF)
        (surface-elevated . #xFFFFFFFF)
        (surface-hover . #xF0F0F0FF)
        (surface-active . #xE0E0E0FF)
        (border . #xD1D1D1FF)
        (border-subtle . #xE0E0E0FF)
        (border-focus . #x0F6CBDFF)
        (focus-ring . #x0F6CBD44)
        (accent . #x0F6CBDFF)
        (accent-hover . #x115EA3FF)
        (accent-active . #x0C3B5EFF)
        (accent-text . #xFFFFFFFF)
        (brand-fg . #x0F6CBDFF)
        (brand-tint . #xEBF3FCFF)
        (text . #x242424FF)
        (text-muted . #x616161FF)
        (danger . #xC50F1FFF)
        (danger-bg . #xFDF3F4FF)
        (success . #x107C10FF)
        (success-bg . #xF1FAF1FF)
        (warning . #x9D5D00FF)
        (warning-bg . #xFFF9F5FF)
        (info-bg . #xEBF3FCFF)
        (selection . #x0F6CBD44)
        (acrylic-tint . #xFFFFFFB0)
        (acrylic-rim . #xFFFFFFCC)
        (radius-sm . 2.0)
        (radius-md . 4.0)
        (radius-lg . 8.0)
        (font-sm . 12.0)
        (font-md . 14.0)
        (font-lg . 18.0)))

    ;; ---- Fluent 2 Button (primary / secondary / subtle / outline) ----
    (define (fluent-button label on-click . opts)
      (let* ((variant (if (pair? opts) (car opts) 'secondary))
             (icon-id (if (and (pair? opts) (pair? (cdr opts))) (cadr opts) #f)))
        (pressable on-click
          (lambda (hovered active focused)
            (let ((fg-fn
                   (lambda ()
                     (if (eq? variant 'primary)
                         (theme-token 'accent-text)
                         (theme-token 'text)))))
              `(box (direction row align center justify center gap 6
                     height 32 padding (0 12)
                     radius 4.0 corner-style circular
                     transition ((transform ,motion-fluent-decel))
                     while-tap ((scale 0.98))
                     bg ,(lambda ()
                           (let ((h (signal-get hovered))
                                 (a (signal-get active)))
                             (cond
                               ((eq? variant 'primary)
                                (cond (a (theme-token 'accent-active))
                                      (h (theme-token 'accent-hover))
                                      (else (theme-token 'accent))))
                               ((or (eq? variant 'subtle) (eq? variant 'transparent))
                                (cond (a (theme-token 'surface-active))
                                      (h (theme-token 'surface-hover))
                                      (else 0)))
                               (else
                                (cond (a (theme-token 'surface-active))
                                      (h (theme-token 'surface-hover))
                                      (else (theme-token 'surface)))))))
                     border-width ,(lambda ()
                                     (cond
                                       ((signal-get focused) 2.0)
                                       ((or (eq? variant 'subtle) (eq? variant 'transparent)) 0.0)
                                       (else 1.0)))
                     border-color ,(lambda ()
                                     (cond
                                       ((signal-get focused) (theme-token 'border-focus))
                                       ((eq? variant 'primary) (theme-token 'accent))
                                       (else (theme-token 'border))))
                     shadow-color ,(if (eq? variant 'primary) #x00000033 #x0000001A)
                     shadow-blur ,(if (or (eq? variant 'subtle) (eq? variant 'transparent)) 0.0 3.0)
                     shadow-oy 1.0)
                 ,@(if icon-id (list (ui-icon icon-id 14 fg-fn)) '())
                 (text (font-size 13.0 weight 600 wrap none color ,fg-fn)
                       ,label)))))))

    ;; ---- Fluent 2 Card (standard elevation & Acrylic glass surface) --
    (define (fluent-card . children)
      `(box (direction column gap 10 padding 16
             radius 8.0 corner-style circular
             bg ,(lambda () (theme-token 'surface))
             border-width 1.0 border-color ,(lambda () (theme-token 'border-subtle))
             shadow-color #x00000030 shadow-blur 8.0 shadow-oy 2.0)
         ,@children))

    (define (fluent-acrylic-card . children)
      `(box (direction column gap 10 padding 16
             radius ,(lambda () (theme-token 'radius-lg 8.0))
             glass #t glass-strength 0.45 glass-edge 14.0 glass-dispersion 0.12
             glass-tint ,(lambda () (theme-token 'acrylic-tint))
             glass-rim ,(lambda () (theme-token 'acrylic-rim))
             border-width 1.0 border-color ,(lambda () (theme-token 'acrylic-rim))
             shadow-color #x00000044 shadow-blur 16.0 shadow-oy 4.0)
         ,@children))

    ;; ---- Fluent 2 Input with 2px bottom brand focus bar --------------
    (define (fluent-input label text-buf placeholder)
      `(box (direction column gap 4)
         (text (font-size 12.0 weight 600 wrap none
                color ,(lambda () (theme-token 'text)))
               ,label)
         (box (direction column radius 4.0 clip #t
               bg ,(lambda () (theme-token 'surface-alt))
               border-width 1.0 border-color ,(lambda () (theme-token 'border)))
           (box (padding (2 6))
             ,(ui-text-input text-buf placeholder #t))
           (box (height 2 bg ,(lambda () (theme-token 'brand-fg)))))))

    ;; ---- Fluent 2 Switch (40x20 pill with crisp circular thumb) ------
    (define (fluent-switch checked-sig label)
      (pressable
        (lambda (_) (signal-update! checked-sig not))
        (lambda (hovered active focused)
          `(box (direction row align center gap 10)
             (box (width 40 height 20 padding 3 radius 10.0
                   direction row align center
                   justify ,(lambda () (if (signal-get checked-sig) 'end 'start))
                   bg ,(lambda ()
                         (if (signal-get checked-sig)
                             (theme-token 'accent)
                             (theme-token 'surface-alt)))
                   border-width 1.0
                   border-color ,(lambda ()
                                   (if (signal-get checked-sig)
                                       (theme-token 'accent)
                                       (theme-token 'border))))
               (box (width 14 height 14 radius 7.0
                     layout-id ,(string-append "fl-sw-" label)
                     transition ((transform ,motion-fluent-decel))
                     bg ,(lambda ()
                           (if (signal-get checked-sig)
                               #xFFFFFFFF
                               (theme-token 'text-muted))))))
             (text (font-size 13.0 weight 400 wrap none
                    color ,(lambda () (theme-token 'text)))
                   ,label)))))

    ;; ---- Fluent 2 Checkbox -------------------------------------------
    (define (fluent-checkbox checked-sig label)
      (pressable
        (lambda (_) (signal-update! checked-sig not))
        (lambda (hovered active focused)
          `(box (direction row align center gap 8)
             (box (width 18 height 18 radius 2.0 align center justify center
                   bg ,(lambda ()
                         (if (signal-get checked-sig)
                             (theme-token 'accent)
                             (if (signal-get hovered) (theme-token 'surface-hover) 0)))
                   border-width 1.0
                   border-color ,(lambda ()
                                   (if (signal-get checked-sig)
                                       (theme-token 'accent)
                                       (theme-token 'border))))
               ,(ui-show checked-sig
                  (lambda () (ui-icon 5 12 (lambda () #xFFFFFFFF)))))
             (text (font-size 13.0 weight 400 wrap none
                    color ,(lambda () (theme-token 'text)))
                   ,label)))))

    ;; ---- Fluent 2 Badge (filled / tint / outline / brand / success / warning / danger)
    (define (fluent-badge text . opt-variant)
      (let ((variant (if (pair? opt-variant) (car opt-variant) 'tint)))
        `(box (padding (3 10) radius 999.0 align center justify center
               bg ,(lambda ()
                     (cond
                       ((or (eq? variant 'filled) (eq? variant 'brand)) (theme-token 'accent))
                       ((eq? variant 'tint) (theme-token 'brand-tint))
                       ((eq? variant 'success) (theme-token 'success-bg))
                       ((eq? variant 'warning) (theme-token 'warning-bg))
                       ((eq? variant 'danger) (theme-token 'danger-bg))
                       (else 0)))
               border-width ,(if (memq variant '(outline success warning danger)) 1.0 0.0)
               border-color ,(lambda ()
                               (cond
                                 ((eq? variant 'success) (theme-token 'success))
                                 ((eq? variant 'warning) (theme-token 'warning))
                                 ((eq? variant 'danger) (theme-token 'danger))
                                 (else (theme-token 'brand-fg)))))
           (text (font-size 11.0 weight 600 wrap none
                  color ,(lambda ()
                           (cond
                             ((or (eq? variant 'filled) (eq? variant 'brand)) (theme-token 'accent-text))
                             ((eq? variant 'success) (theme-token 'success))
                             ((eq? variant 'warning) (theme-token 'warning))
                             ((eq? variant 'danger) (theme-token 'danger))
                             (else (theme-token 'brand-fg)))))
                 ,text))))

    ;; ---- Fluent 2 Pivot Tabs (with animated brand underline) ---------
    (define (fluent-pivot-tabs labels active-idx-sig)
      `(box (direction row align end gap 4)
         ,@(let loop ((i 0) (rest labels) (acc '()))
             (if (null? rest)
                 (reverse acc)
                 (let ((lbl (car rest)))
                   (loop (+ i 1) (cdr rest)
                         (cons
                           (pressable
                             (lambda (_) (signal-set! active-idx-sig i))
                             (lambda (hovered active focused)
                               `(box (direction column align center padding (8 14) gap 6
                                      radius (4.0 4.0 0.0 0.0)
                                      bg ,(lambda ()
                                            (if (signal-get hovered)
                                                (theme-token 'surface-hover) 0)))
                                  (text (font-size 13.0
                                         weight ,(lambda ()
                                                   (if (= (signal-get active-idx-sig) i) 600 400))
                                         wrap none
                                         color ,(lambda ()
                                                  (if (= (signal-get active-idx-sig) i)
                                                      (theme-token 'text)
                                                      (theme-token 'text-muted))))
                                        ,lbl)
                                  (box (height 3 width 32 radius 2.0
                                        bg ,(lambda ()
                                              (if (= (signal-get active-idx-sig) i)
                                                  (theme-token 'brand-fg) 0)))))))
                           acc)))))))

    ;; ---- Fluent 2 Command Bar ----------------------------------------
    (define (fluent-command-bar title . actions)
      `(box (direction row align center justify space-between
             height 44 padding (0 16)
             bg ,(lambda () (theme-token 'surface))
             border-width 1.0 border-color ,(lambda () (theme-token 'border-subtle)))
         (box (direction row align center gap 8)
           ,(ui-icon 10 16 (lambda () (theme-token 'brand-fg)))
           (text (font-size 14.0 weight 600 wrap none
                  color ,(lambda () (theme-token 'text)))
                 ,title))
         (box (direction row align center gap 6)
           ,@actions)))

    ;; ---- Fluent 2 InfoBar (info / success / warning / error) ---------
    (define (fluent-info-bar severity title message)
      (let ((icon-id (cond ((eq? severity 'success) 23)
                           ((eq? severity 'warning) 21)
                           ((eq? severity 'error) 22)
                           (else 20))))
        `(box (direction row align center gap 10 padding (10 14)
               radius 4.0
               bg ,(lambda ()
                     (cond ((eq? severity 'success) (theme-token 'success-bg))
                           ((eq? severity 'warning) (theme-token 'warning-bg))
                           ((eq? severity 'error) (theme-token 'danger-bg))
                           (else (theme-token 'info-bg))))
               border-width 1.0
               border-color ,(lambda ()
                               (cond ((eq? severity 'success) (theme-token 'success))
                                     ((eq? severity 'warning) (theme-token 'warning))
                                     ((eq? severity 'error) (theme-token 'danger))
                                     (else (theme-token 'brand-fg)))))
           ,(ui-icon icon-id 16
              (lambda ()
                (cond ((eq? severity 'success) (theme-token 'success))
                      ((eq? severity 'warning) (theme-token 'warning))
                      ((eq? severity 'error) (theme-token 'danger))
                      (else (theme-token 'brand-fg)))))
           (box (direction column gap 2 flex 1)
             (text (font-size 13.0 weight 600 wrap none
                    color ,(lambda () (theme-token 'text)))
                   ,title)
             (text (font-size 12.0 weight 400
                    color ,(lambda () (theme-token 'text-muted)))
                   ,message)))))

    ;; ---- Fluent 2 Progress Bar (2px track, rounded brand fill) -------
    (define (fluent-progress-bar fraction-sig)
      (canvas 260 4
        (lambda (p w h)
          (let ((f (max 0.0 (min 1.0 (inexact (signal-get fraction-sig))))))
            (painter-quad! p 0 0 w h (theme-token 'border-subtle) 2.0)
            (if (> f 0.01)
                (painter-quad! p 0 0 (* w f) h (theme-token 'brand-fg) 2.0))))))

    ;; ---- Fluent 2 Persona Card (avatar initials + status dot) --------
    (define (fluent-persona initials name role)
      `(box (direction row align center gap 10 padding (6 8) radius 4.0)
         (box (width 34 height 34 radius 17.0 align center justify center
               bg ,(lambda () (theme-token 'accent)))
           (text (font-size 12.0 weight 700 wrap none color #xFFFFFFFF)
                 ,initials))
         (box (direction column gap 1)
           (text (font-size 13.0 weight 600 wrap none
                  color ,(lambda () (theme-token 'text)))
                 ,name)
           (text (font-size 11.0 weight 400 wrap none
                  color ,(lambda () (theme-token 'text-muted)))
                 ,role))))

    ;; ---- Fluent 2 Interactive Slider (pointer-drag + brand ring) -----
    (define (fluent-slider value-sig lo hi . opt-width)
      (let ((w (if (pair? opt-width) (car opt-width) 240.0))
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
                   (hx (+ 9.0 (* f (- cw 18.0)))))
              (painter-quad! p 9.0 (- cy 2.0) (- cw 18.0) 4.0
                             (theme-token 'border) 2.0)
              (painter-quad! p 9.0 (- cy 2.0) (max 0.0 (- hx 9.0)) 4.0
                             (theme-token 'brand-fg) 2.0)
              (painter-circle! p hx cy 8.5 (theme-token 'surface-elevated))
              (painter-circle! p hx cy 5.5 (theme-token 'brand-fg))))
          'cursor 'pointer
          'on-pointer-down (lambda (x y btn) (set! dragging #t) (update-from-x x))
          'on-pointer-move (lambda (x y) (if dragging (update-from-x x)))
          'on-pointer-up (lambda (x y btn) (set! dragging #f)))))

    ;; ---- Fluent 2 Dropdown (disclosure-driven option picker) ---------
    (define (fluent-dropdown label options selected-idx-sig)
      (disclosure #f
        (lambda (open-sig toggle!)
          `(box (direction column gap 4)
             (text (font-size 12.0 weight 600 wrap none
                    color ,(lambda () (theme-token 'text)))
                   ,label)
             ,(pressable toggle!
                (lambda (hovered active focused)
                  `(box (direction row align center justify space-between height 32 padding (0 12)
                         radius 4.0
                         bg ,(lambda ()
                               (if (signal-get hovered)
                                   (theme-token 'surface-hover)
                                   (theme-token 'surface-alt)))
                         border-width 1.0
                         border-color ,(lambda ()
                                         (if (signal-get open-sig)
                                             (theme-token 'border-focus)
                                             (theme-token 'border))))
                     (text (font-size 13.0 wrap none color ,(lambda () (theme-token 'text)))
                           ,(lambda () (list-ref options (signal-get selected-idx-sig))))
                     ,(ui-icon (lambda () (if (signal-get open-sig) 2 3))
                               13 (lambda () (theme-token 'text-muted))))))
             ,(ui-show open-sig
                (lambda ()
                  `(box (direction column padding 4 gap 2 radius 6.0
                         bg ,(lambda () (theme-token 'surface-elevated))
                         border-width 1.0 border-color ,(lambda () (theme-token 'border))
                         shadow-color #x00000055 shadow-blur 14.0 shadow-oy 4.0)
                     ,@(let loop ((i 0) (rest options) (acc '()))
                         (if (null? rest)
                             (reverse acc)
                             (let ((opt (car rest)))
                               (loop (+ i 1) (cdr rest)
                                     (cons
                                       (pressable
                                         (lambda (_)
                                           (signal-set! selected-idx-sig i)
                                           (signal-set! open-sig #f))
                                         (lambda (hovered active focused)
                                           `(box (direction row align center justify space-between
                                                  height 28 padding (0 10) radius 4.0
                                                  bg ,(lambda ()
                                                        (cond
                                                          ((= (signal-get selected-idx-sig) i)
                                                           (theme-token 'brand-tint))
                                                          ((signal-get hovered)
                                                           (theme-token 'surface-hover))
                                                          (else 0))))
                                              (text (font-size 12.0 wrap none
                                                     color ,(lambda () (theme-token 'text)))
                                                    ,opt)
                                              ,(ui-show
                                                 (make-computed (lambda () (= (signal-get selected-idx-sig) i)))
                                                 (lambda () (ui-icon 5 12 (lambda () (theme-token 'brand-fg))))))))
                                       acc))))))))))))

    ;; ---- Fluent 2 Modal Dialog (sheet-overlay + directional shadow) --
    (define (fluent-dialog open-sig title body-text on-primary)
      (sheet-overlay open-sig #f
        (lambda ()
          `(box (direction column width 400 padding 22 gap 14 radius 8.0
                 transition ((transform ,motion-fluent-decel))
                 bg ,(lambda () (theme-token 'surface-elevated))
                 border-width 1.0 border-color ,(lambda () (theme-token 'border))
                 shadow-color #x00000088 shadow-blur 26.0 shadow-oy 10.0)
             (box (direction row align center justify space-between)
               (text (font-size 18.0 weight 600 color ,(lambda () (theme-token 'text)))
                     ,title)
               ,(pressable (lambda (_) (signal-set! open-sig #f))
                  (lambda (h a f)
                    `(box (width 28 height 28 radius 4.0 align center justify center
                           bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                       ,(ui-icon 8 14 (lambda () (theme-token 'text-muted)))))))
             (text (font-size 13.0 color ,(lambda () (theme-token 'text-muted)))
                   ,body-text)
             (box (direction row justify end gap 8 padding (6 0 0 0))
               ,(fluent-button "Close" (lambda (_) (signal-set! open-sig #f)) 'secondary)
               ,(fluent-button "Apply"
                               (lambda (ev)
                                 (if on-primary (on-primary ev))
                                 (signal-set! open-sig #f))
                               'primary))))))
))
