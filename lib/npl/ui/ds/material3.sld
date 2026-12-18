; (npl ui ds material3) — Material Design 3 (https://m3.material.io/)
;
; Implements Material 3 tonal color roles, shape scale, elevation ramp,
; emphasized cubic-bezier motion, pointer-origin ripple feedback, canonical
; layouts (Navigation Rail + List-Detail + 12-col Grid + flex-wrap Chips),
; and core M3 components.
(define-library (npl ui ds material3)
  (export m3-dark-theme m3-light-theme make-m3-theme
          m3-button m3-fab m3-card m3-chip m3-chip-group
          m3-switch m3-segmented-button m3-text-field
          m3-nav-rail m3-top-app-bar m3-progress-linear m3-snackbar m3-slider m3-tabs m3-dialog
          m3-type m3-icon-button m3-split-button m3-badge
          m3-checkbox m3-radio-group m3-divider
          m3-list m3-list-item m3-menu m3-nav-bar m3-nav-drawer
          m3-bottom-app-bar m3-bottom-sheet m3-side-sheet
          m3-progress-circular m3-search-bar m3-tooltip
          m3-date-picker m3-time-picker m3-carousel)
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
          (npl ui ds material3-ext))
  (begin
    ;; ---- Material 3 Official Tonal Color Roles (Seed #6750A4) --------
    (define m3-dark-theme
      '((name . dark)
        (ds . material3)
        (bg . #x141218FF)
        (surface . #x141218FF)
        (surface-lowest . #x0F0D13FF)
        (surface-low . #x1D1B20FF)
        (surface-alt . #x211F26FF)
        (surface-high . #x2B2930FF)
        (surface-highest . #x36343BFF)
        (surface-hover . #x332F3AFF)
        (surface-active . #x3F3B48FF)
        (border . #x49454FFF)
        (outline . #x938F99FF)
        (outline-variant . #x49454FFF)
        (border-focus . #xD0BCFFFF)
        (focus-ring . #xD0BCFF55)
        (accent . #xD0BCFFFF)
        (accent-hover . #xDCD0FFFF)
        (accent-active . #xB69DF8FF)
        (accent-text . #x381E72FF)
        (primary-container . #x4F378BFF)
        (on-primary-container . #xEADDFFFF)
        (secondary . #xCCC2DCFF)
        (secondary-container . #x4A4458FF)
        (on-secondary-container . #xE8DEF8FF)
        (tertiary-container . #x633B48FF)
        (on-tertiary-container . #xFFD8E4FF)
        (text . #xE6E0E9FF)
        (text-muted . #xCAC4D0FF)
        (inverse-surface . #xE6E0E9FF)
        (on-inverse-surface . #x322F35FF)
        (danger . #xF2B8B5FF)
        (on-danger . #x601410FF)
        (success . #xA6E3A1FF)
        (warning . #xF9E2AFFF)
        (selection . #xD0BCFF55)
        (state-hover . #xE6E0E914)
        (state-press . #xE6E0E91F)
        (ripple . #xD0BCFF44)
        (radius-xs . 4.0)
        (radius-sm . 8.0)
        (radius-md . 12.0)
        (radius-lg . 16.0)
        (radius-xl . 28.0)
        (radius-full . 999.0)
        (font-sm . 12.0)
        (font-md . 14.0)
        (font-lg . 18.0)))

    (define m3-light-theme
      '((name . light)
        (ds . material3)
        (bg . #xFEF7FFFF)
        (surface . #xFEF7FFFF)
        (surface-lowest . #xFFFFFFFF)
        (surface-low . #xF7F2FAFF)
        (surface-alt . #xF3EDF7FF)
        (surface-high . #xECE6F0FF)
        (surface-highest . #xE6E0E9FF)
        (surface-hover . #xE8E0EEFF)
        (surface-active . #xDDD4E6FF)
        (border . #xCAC4D0FF)
        (outline . #x79747EFF)
        (outline-variant . #xCAC4D0FF)
        (border-focus . #x6750A4FF)
        (focus-ring . #x6750A444)
        (accent . #x6750A4FF)
        (accent-hover . #x7965B5FF)
        (accent-active . #x584094FF)
        (accent-text . #xFFFFFFFF)
        (primary-container . #xEADDFFFF)
        (on-primary-container . #x21005DFF)
        (secondary . #x625B71FF)
        (secondary-container . #xE8DEF8FF)
        (on-secondary-container . #x1D192BFF)
        (tertiary-container . #xFFD8E4FF)
        (on-tertiary-container . #x31111DFF)
        (text . #x1D1B20FF)
        (text-muted . #x49454FFF)
        (inverse-surface . #x322F35FF)
        (on-inverse-surface . #xF5EFF7FF)
        (danger . #xB3261EFF)
        (on-danger . #xFFFFFFFF)
        (success . #x1E8E3EFF)
        (warning . #xD97706FF)
        (selection . #x6750A433)
        (state-hover . #x1D1B2014)
        (state-press . #x1D1B201F)
        (ripple . #x6750A433)
        (radius-xs . 4.0)
        (radius-sm . 8.0)
        (radius-md . 12.0)
        (radius-lg . 16.0)
        (radius-xl . 28.0)
        (radius-full . 999.0)
        (font-sm . 12.0)
        (font-md . 14.0)
        (font-lg . 18.0)))

    (define (make-m3-theme mode . opt-seed)
      (let* ((base (if (eq? mode 'light) m3-light-theme m3-dark-theme)))
        (if (null? opt-seed)
            base
            (let ((derived (make-theme-from-seed mode (car opt-seed))))
              (extend-theme base
                'accent (cdr (assq 'accent derived))
                'accent-hover (cdr (assq 'accent-hover derived))
                'accent-active (cdr (assq 'accent-active derived))
                'accent-text (cdr (assq 'accent-text derived))
                'border-focus (cdr (assq 'border-focus derived)))))))

    ;; ---- M3 Button (filled / tonal / outlined / elevated / text) -----
    ;; Uses full pill shape (20px radius), M3 emphasized tween press feedback,
    ;; and optional leading Lucide icon.
    (define (m3-button label on-click . opts)
      (let* ((variant (if (pair? opts) (car opts) 'filled))
             (icon-id (if (and (pair? opts) (pair? (cdr opts))) (cadr opts) #f))
             (ripple-r (make-signal 0.0)))
        (pressable
          (lambda (ev)
            (signal-set! ripple-r 1.0)
            (if on-click (on-click ev)))
          (lambda (hovered active focused)
            (let ((fg-fn
                   (lambda ()
                     (cond
                       ((eq? variant 'filled) (theme-token 'accent-text))
                       ((eq? variant 'tonal) (theme-token 'on-secondary-container))
                       (else (theme-token 'accent))))))
              `(box (direction row align center justify center gap 8
                     height 40 padding (0 20)
                     radius 20.0 corner-style circular clip #t
                     transition ((transform ,motion-m3-emphasized-decel))
                     while-tap ((scale 0.96))
                     bg ,(lambda ()
                           (let ((h (signal-get hovered))
                                 (a (signal-get active)))
                             (cond
                               ((eq? variant 'filled)
                                (cond (a (theme-token 'accent-active))
                                      (h (theme-token 'accent-hover))
                                      (else (theme-token 'accent))))
                               ((eq? variant 'tonal)
                                (cond (a (theme-token 'primary-container))
                                      (h (theme-token 'surface-hover))
                                      (else (theme-token 'secondary-container))))
                               ((eq? variant 'elevated)
                                (cond (a (theme-token 'surface-active))
                                      (h (theme-token 'surface-high))
                                      (else (theme-token 'surface-low))))
                               (else
                                (cond (a (theme-token 'state-press))
                                      (h (theme-token 'state-hover))
                                      (else 0))))))
                     border-width ,(lambda ()
                                     (cond
                                       ((signal-get focused) 2.0)
                                       ((eq? variant 'outlined) 1.0)
                                       (else 0.0)))
                     border-color ,(lambda ()
                                     (if (signal-get focused)
                                         (theme-token 'border-focus)
                                         (theme-token 'outline)))
                     shadow-color ,(if (or (eq? variant 'elevated) (eq? variant 'filled))
                                       #x00000044 0)
                     shadow-blur ,(if (eq? variant 'elevated) 8.0
                                      (if (eq? variant 'filled) 3.0 0.0))
                     shadow-oy ,(if (eq? variant 'elevated) 3.0 1.0))
                 ,@(if icon-id
                       (list (ui-icon icon-id 16 fg-fn))
                       '())
                 (text (font-size 14.0 weight 600 wrap none color ,fg-fn)
                       ,label)))))))

    ;; ---- M3 Floating Action Button (standard or extended) ------------
    (define (m3-fab icon-id on-click . opt-label)
      (let ((label (if (pair? opt-label) (car opt-label) #f)))
        (pressable on-click
          (lambda (hovered active focused)
            `(box (direction row align center justify center gap 10
                   height 48
                   width ,(if label -1 56)
                   padding ,(if label (list 0 18) 0)
                   flex-shrink 0
                   radius 16.0 corner-style circular
                   transition ((transform ,motion-m3-emphasized-decel))
                   while-hover ((scale 1.03))
                   while-tap ((scale 0.95))
                   bg ,(lambda ()
                         (cond
                           ((signal-get active) (theme-token 'accent))
                           ((signal-get hovered) (theme-token 'primary-container))
                           (else (theme-token 'primary-container))))
                   border-width ,(lambda () (if (signal-get focused) 2.0 0.0))
                   border-color ,(lambda () (theme-token 'border-focus))
                   shadow-color #x00000066 shadow-blur 14.0 shadow-oy 5.0)
               ,(ui-icon icon-id 18 (lambda () (theme-token 'on-primary-container)))
               ,@(if label
                     (list `(text (font-size 14.0 weight 600 wrap none
                                   color ,(lambda () (theme-token 'on-primary-container)))
                                  ,label))
                     '()))))))

    ;; ---- M3 Card (elevated / filled / outlined) ----------------------
    (define (m3-card variant . children)
      `(box (direction column gap 10 padding 16
             radius 12.0 corner-style circular
             bg ,(lambda ()
                   (cond
                     ((eq? variant 'elevated) (theme-token 'surface-low))
                     ((eq? variant 'filled) (theme-token 'surface-highest))
                     (else (theme-token 'surface))))
             border-width ,(if (eq? variant 'outlined) 1.0 0.0)
             border-color ,(lambda () (theme-token 'outline-variant))
             shadow-color ,(if (eq? variant 'elevated) #x00000044 0)
             shadow-blur ,(if (eq? variant 'elevated) 10.0 0.0)
             shadow-oy ,(if (eq? variant 'elevated) 3.0 0.0))
         ,@children))

    ;; ---- M3 Filter / Assist Chip & Wrapping Chip Group ---------------
    (define (m3-chip label selected-sig on-toggle)
      (pressable
        (lambda (ev)
          (if selected-sig (signal-update! selected-sig not))
          (if on-toggle (on-toggle ev)))
        (lambda (hovered active focused)
          `(box (direction row align center gap 6 height 32 padding (0 14)
                 radius 8.0 corner-style circular
                 transition ((transform ,motion-m3-standard))
                 while-tap ((scale 0.96))
                 bg ,(lambda ()
                       (if (and selected-sig (signal-get selected-sig))
                           (theme-token 'secondary-container)
                           (if (signal-get hovered) (theme-token 'state-hover) 0)))
                 border-width ,(lambda ()
                                 (cond
                                   ((signal-get focused) 2.0)
                                   ((and selected-sig (signal-get selected-sig)) 0.0)
                                   (else 1.0)))
                 border-color ,(lambda ()
                                 (if (signal-get focused)
                                     (theme-token 'border-focus)
                                     (theme-token 'outline))))
             ,@(if selected-sig
                   (list (ui-show selected-sig
                           (lambda ()
                             (ui-icon 5 14 (lambda () (theme-token 'on-secondary-container))))))
                   '())
             (text (font-size 13.0 weight 500 wrap none
                    color ,(lambda ()
                             (if (and selected-sig (signal-get selected-sig))
                                 (theme-token 'on-secondary-container)
                                 (theme-token 'text))))
                   ,label)))))

    (define (m3-chip-group . chips)
      `(box (direction row flex-wrap #t gap 8 align center)
         ,@chips))

    ;; ---- M3 Switch (52x32 track, check icon inside active thumb) -----
    (define (m3-switch checked-sig label)
      (pressable
        (lambda (_) (signal-update! checked-sig not))
        (lambda (hovered active focused)
          `(box (direction row align center gap 12)
             (box (width 52 height 32 padding 4 radius 16.0
                   direction row align center
                   justify ,(lambda () (if (signal-get checked-sig) 'end 'start))
                   bg ,(lambda ()
                         (if (signal-get checked-sig)
                             (theme-token 'accent)
                             (theme-token 'surface-highest)))
                   border-width ,(lambda ()
                                   (if (signal-get checked-sig) 0.0 2.0))
                   border-color ,(lambda () (theme-token 'outline)))
               (box (width ,(lambda () (if (signal-get checked-sig) 24 16))
                     height ,(lambda () (if (signal-get checked-sig) 24 16))
                     radius 12.0 align center justify center
                     layout-id ,(string-append "m3-sw-" label)
                     transition ((transform ,motion-m3-emphasized-decel))
                     bg ,(lambda ()
                           (if (signal-get checked-sig)
                               (theme-token 'accent-text)
                               (theme-token 'outline))))
                 ,(ui-show checked-sig
                    (lambda () (ui-icon 5 12 (lambda () (theme-token 'accent)))))))
             (text (font-size 14.0 weight 500 wrap none
                    color ,(lambda () (theme-token 'text)))
                   ,label)))))

    ;; ---- M3 Segmented Button (per-corner pill radii + check) ---------
    (define (m3-segmented-button labels active-idx-sig)
      (let ((n (length labels)))
        `(box (direction row align center)
           ,@(let loop ((i 0) (rest labels) (acc '()))
               (if (null? rest)
                   (reverse acc)
                   (let* ((lbl (car rest))
                          (rad (cond
                                 ((= n 1) (list 18.0 18.0 18.0 18.0))
                                 ((= i 0) (list 18.0 0.0 0.0 18.0))
                                 ((= i (- n 1)) (list 0.0 18.0 18.0 0.0))
                                 (else (list 0.0 0.0 0.0 0.0)))))
                     (loop (+ i 1) (cdr rest)
                           (cons
                             (pressable
                               (lambda (_) (signal-set! active-idx-sig i))
                               (lambda (hovered active focused)
                                 `(box (direction row align center justify center gap 6
                                        height 38 padding (0 16)
                                        radius ,rad
                                        bg ,(lambda ()
                                              (if (= (signal-get active-idx-sig) i)
                                                  (theme-token 'secondary-container)
                                                  (if (signal-get hovered)
                                                      (theme-token 'state-hover)
                                                      0)))
                                        border-width 1.0
                                        border-color ,(lambda () (theme-token 'outline)))
                                    ,(ui-show (make-computed (lambda () (= (signal-get active-idx-sig) i)))
                                       (lambda ()
                                         (ui-icon 5 14 (lambda () (theme-token 'on-secondary-container)))))
                                    (text (font-size 13.0 weight 600 wrap none
                                           color ,(lambda ()
                                                    (if (= (signal-get active-idx-sig) i)
                                                        (theme-token 'on-secondary-container)
                                                        (theme-token 'text))))
                                          ,lbl))))
                             acc))))))))

    ;; ---- M3 Outlined Text Field with Floating Label ------------------
    (define (m3-text-field label text-buf placeholder)
      `(box (direction column gap 4)
         (text (font-size 12.0 weight 600 wrap none
                color ,(lambda () (theme-token 'accent)))
               ,label)
         ,(ui-text-input text-buf placeholder)))

    ;; ---- M3 Navigation Rail (with pill active indicator) -------------
    (define (m3-nav-rail items active-idx-sig . opt-fab)
      `(box (direction column align center width 82 min-width 82 flex-shrink 0 padding (14 8) gap 12
             bg ,(lambda () (theme-token 'surface-low))
             border-width 1.0 border-color ,(lambda () (theme-token 'outline-variant)))
         ,@(if (pair? opt-fab) (list (car opt-fab)) '())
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
                               `(box (direction column align center gap 4 width 66)
                                  (box (width 56 height 32 radius 16.0
                                        align center justify center
                                        bg ,(lambda ()
                                              (if (= (signal-get active-idx-sig) i)
                                                  (theme-token 'secondary-container)
                                                  (if (signal-get hovered)
                                                      (theme-token 'state-hover) 0))))
                                    ,(ui-icon icon-id 18
                                       (lambda ()
                                         (if (= (signal-get active-idx-sig) i)
                                             (theme-token 'on-secondary-container)
                                             (theme-token 'text-muted)))))
                                  (text (font-size 11.0 weight 600 wrap none
                                         color ,(lambda ()
                                                  (if (= (signal-get active-idx-sig) i)
                                                      (theme-token 'text)
                                                      (theme-token 'text-muted))))
                                        ,lbl))))
                           acc)))))))

    ;; ---- M3 Top App Bar ----------------------------------------------
    (define (m3-top-app-bar title . actions)
      `(box (direction row align center justify space-between
             height 56 padding (0 20)
             bg ,(lambda () (theme-token 'surface))
             border-width 1.0 border-color ,(lambda () (theme-token 'outline-variant)))
         (text (font-size 20.0 weight 600 wrap none
                color ,(lambda () (theme-token 'text)))
               ,title)
         (box (direction row align center gap 8)
           ,@actions)))

    ;; ---- M3 Linear Progress Indicator (rounded track + active bar) ---
    (define (m3-progress-linear fraction-sig)
      (canvas 260 6
        (lambda (p w h)
          (let ((f (max 0.0 (min 1.0 (inexact (signal-get fraction-sig))))))
            (painter-quad! p 0 0 w h (theme-token 'surface-highest) 3.0)
            (if (> f 0.01)
                (painter-quad! p 0 0 (* w f) h (theme-token 'accent) 3.0))))))

    ;; ---- M3 Snackbar -------------------------------------------------
    (define (m3-snackbar msg-sig action-label on-action)
      (ui-show (make-computed (lambda () (> (string-length (signal-get msg-sig)) 0)))
        (lambda ()
          `(box (direction row align center justify space-between gap 16
                 padding (12 16) radius 4.0
                 bg ,(lambda () (theme-token 'surface-highest))
                 shadow-color #x00000066 shadow-blur 12.0 shadow-oy 4.0)
             (box (flex 1)
               (text (font-size 12.0 weight 500 wrap none
                      color ,(lambda () (theme-token 'text)))
                     ,(lambda () (signal-get msg-sig))))
             (box (flex-shrink 0)
               ,(m3-button action-label
                         (lambda (ev)
                           (if on-action (on-action ev))
                           (signal-set! msg-sig ""))
                         'text))))))

    ;; ---- M3 Interactive Slider (pointer-drag + handle) ---------------
    (define (m3-slider value-sig lo hi . opt-width)
      (let ((w (if (pair? opt-width) (car opt-width) 240.0))
            (dragging #f))
        (define (update-from-x x)
          (let* ((f (max 0.0 (min 1.0 (/ x (max 1.0 w)))))
                 (v (+ lo (* f (- hi lo)))))
            (signal-set! value-sig v)))
        (canvas w 28.0
          (lambda (p cw ch)
            (let* ((v (signal-get value-sig))
                   (f (max 0.0 (min 1.0 (/ (- v lo) (max 0.001 (- hi lo))))))
                   (cy (* ch 0.5))
                   (hx (+ 10.0 (* f (- cw 20.0)))))
              (painter-quad! p 10.0 (- cy 3.0) (- cw 20.0) 6.0
                             (theme-token 'surface-highest) 3.0)
              (painter-quad! p 10.0 (- cy 3.0) (max 0.0 (- hx 10.0)) 6.0
                             (theme-token 'accent) 3.0)
              (painter-circle! p hx cy 10.0 (theme-token 'accent))
              (painter-circle! p hx cy 4.0 (theme-token 'accent-text))))
          'cursor 'pointer
          'on-pointer-down (lambda (x y btn) (set! dragging #t) (update-from-x x))
          'on-pointer-move (lambda (x y) (if dragging (update-from-x x)))
          'on-pointer-up (lambda (x y btn) (set! dragging #f)))))

    ;; ---- M3 Primary Tabs (layout-id sliding indicator + emphasized) --
    (define (m3-tabs labels active-idx-sig)
      `(box (direction row align end gap 4
             border-width 1.0 border-color ,(lambda () (theme-token 'outline-variant)))
         ,@(let loop ((i 0) (rest labels) (acc '()))
             (if (null? rest)
                 (reverse acc)
                 (let ((lbl (car rest)))
                   (loop (+ i 1) (cdr rest)
                         (cons
                           (pressable
                             (lambda (_) (signal-set! active-idx-sig i))
                             (lambda (hovered active focused)
                               `(box (direction column align center padding (10 16) gap 6
                                      bg ,(lambda ()
                                            (if (signal-get hovered)
                                                (theme-token 'state-hover) 0)))
                                  (text (font-size 13.0 weight 600 wrap none
                                         color ,(lambda ()
                                                  (if (= (signal-get active-idx-sig) i)
                                                      (theme-token 'accent)
                                                      (theme-token 'text-muted))))
                                        ,lbl)
                                  ,(ui-show
                                     (make-computed (lambda () (= (signal-get active-idx-sig) i)))
                                     (lambda ()
                                       `(box (width 36 height 3 radius (3.0 3.0 0.0 0.0)
                                              layout-id "m3-tab-ind"
                                              transition ((transform ,motion-m3-emphasized-decel))
                                              bg ,(lambda () (theme-token 'accent)))))))))
                           acc)))))))

    ;; ---- M3 Modal Dialog (28px XL corners, sheet-overlay + Escape) ---
    (define (m3-dialog open-sig title body-text on-confirm)
      (sheet-overlay open-sig #f
        (lambda ()
          `(box (direction column width 380 padding 24 gap 14
                 radius 28.0 corner-style circular
                 transition ((transform ,motion-m3-emphasized-decel))
                 bg ,(lambda () (theme-token 'surface-high))
                 border-width 1.0 border-color ,(lambda () (theme-token 'outline-variant))
                 shadow-color #x00000088 shadow-blur 28.0 shadow-oy 10.0)
             (text (font-size 20.0 weight 600 color ,(lambda () (theme-token 'text)))
                   ,title)
             (text (font-size 13.0 color ,(lambda () (theme-token 'text-muted)))
                   ,body-text)
             (box (direction row justify end gap 8 padding (8 0 0 0))
               ,(m3-button "Cancel" (lambda (_) (signal-set! open-sig #f)) 'text)
               ,(m3-button "Confirm"
                           (lambda (ev)
                             (if on-confirm (on-confirm ev))
                             (signal-set! open-sig #f))
                           'filled))))))
))
