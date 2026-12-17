; (npl ui ds apple-hig-ext) — Exhaustive Apple Human Interface Guidelines Extensions
; Strictly preserves Apple continuous squircle geometry (corner-style 'continuous),
; semantic system colors, Liquid Glass surfaces, and physics-driven spring motion.
; Covers 11-step Dynamic Type scale, Alert, Action Sheet, Popover, Context Menu,
; Tab Bar, Page Control, Progress Linear & Ring, Gauge (270-deg horseshoe),
; Color Well, Date Picker, Picker, Checkbox, Radio Group, Text Field, Text View,
; Token Field, Outline View, Path Control, and Box.
(define-library (npl ui ds apple-hig-ext)
  (export hig-type hig-alert hig-action-sheet hig-popover hig-context-menu
          hig-tab-bar hig-page-control hig-progress-linear hig-progress-ring
          hig-gauge hig-color-well hig-date-picker hig-picker
          hig-checkbox hig-radio-group hig-text-field hig-text-view
          hig-token-field hig-outline-view hig-path-control hig-box)
  (import (scheme base)
          (scheme cxr)
          (scheme inexact)
          (npl ui native)
          (npl ui signal)
          (npl ui scene)
          (npl ui anim)
          (npl ui sxml)
          (npl ui theme)
          (npl ui text-edit)
          (npl ui primitives)
          (npl ui components)
          (npl ui ds shared))
  (begin
    ;; ---- Apple HIG 11-Step Dynamic Type Scale ------------------------
    (define (hig-type style content . opt-color)
      (let* ((spec
              (case style
                ((large-title) '(34.0 700))
                ((title1)      '(28.0 700))
                ((title2)      '(22.0 700))
                ((title3)      '(20.0 600))
                ((headline)    '(17.0 600))
                ((body)        '(17.0 400))
                ((callout)     '(16.0 400))
                ((subheadline) '(15.0 400))
                ((footnote)    '(13.0 400))
                ((caption1)    '(12.0 400))
                ((caption2)    '(11.0 400))
                (else          '(15.0 400))))
             (col (if (pair? opt-color)
                      (car opt-color)
                      (lambda () (theme-token 'text)))))
        `(text (font-size ,(car spec) weight ,(cadr spec) color ,col) ,content)))

    ;; ---- Apple HIG Alert (Centered translucent macOS/iOS modal) ------
    (define (hig-alert open-sig title message actions)
      (sheet-overlay open-sig (lambda () (signal-set! open-sig #f))
        (lambda ()
          `(box (direction column align center gap 12 width 320 padding 20
                 radius 16.0 corner-style continuous
                 glass #t glass-strength 1.0 glass-edge 20.0
                 glass-tint ,(lambda () (theme-token 'glass-tint))
                 glass-rim ,(lambda () (theme-token 'glass-rim))
                 bg ,(lambda () (theme-token 'surface))
                 border-width 1.0 border-color ,(lambda () (theme-token 'separator))
                 shadow-color #x00000077 shadow-blur 24.0 shadow-oy 8.0)
             (text (font-size 15.0 weight 700 wrap none color ,(lambda () (theme-token 'text)))
                   ,title)
             (text (font-size 13.0 color ,(lambda () (theme-token 'text-muted)))
                   ,message)
             (box (direction row gap 8)
               ,@(map (lambda (act)
                        (let ((lbl (car act))
                              (cb (cadr act))
                              (role (if (pair? (cddr act)) (caddr act) 'default)))
                          (pressable
                            (lambda (ev) (if cb (cb ev)) (signal-set! open-sig #f))
                            (lambda (h a f)
                              `(box (height 32 padding (0 16) align center justify center
                                     radius 8.0 corner-style continuous
                                     transition ((transform ,motion-apple-snappy))
                                     while-tap ((scale 0.96))
                                     bg ,(lambda ()
                                           (case role
                                             ((primary) (theme-token 'accent))
                                             ((destructive) (theme-token 'danger))
                                             (else (theme-token 'surface-alt)))))
                                 (text (font-size 13.0 weight 600 wrap none
                                        color ,(lambda ()
                                                 (if (or (eq? role 'primary) (eq? role 'destructive))
                                                     #xFFFFFFFF
                                                     (theme-token 'text))))
                                       ,lbl))))))
                      actions))))))

    ;; ---- Apple HIG Action Sheet (Bottom rounded stack + Cancel) ------
    (define (hig-action-sheet open-sig title actions)
      (ds-drawer-overlay open-sig 'bottom
        (lambda ()
          `(box (direction column gap 8 width 360 padding (0 0 16 0))
             (box (direction column radius 16.0 corner-style continuous
                   bg ,(lambda () (theme-token 'surface))
                   border-width 1.0 border-color ,(lambda () (theme-token 'separator)))
               (box (padding (10 16) align center)
                 (text (font-size 12.0 weight 600 wrap none color ,(lambda () (theme-token 'text-muted)))
                       ,title))
               ,@(map (lambda (act)
                        (let ((lbl (car act)) (cb (cadr act))
                              (role (if (pair? (cddr act)) (caddr act) 'default)))
                          (pressable
                            (lambda (ev) (if cb (cb ev)) (signal-set! open-sig #f))
                            (lambda (h a f)
                              `(box (height 44 align center justify center
                                     bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0))
                                     border-width 1.0 border-color ,(lambda () (theme-token 'separator)))
                                 (text (font-size 15.0 weight 500 wrap none
                                        color ,(lambda ()
                                                 (if (eq? role 'destructive)
                                                     (theme-token 'danger)
                                                     (theme-token 'accent))))
                                       ,lbl))))))
                      actions))
             ,(pressable (lambda (_) (signal-set! open-sig #f))
                (lambda (h a f)
                  `(box (height 44 align center justify center
                         radius 16.0 corner-style continuous
                         bg ,(lambda () (theme-token 'surface)))
                     (text (font-size 15.0 weight 700 wrap none
                            color ,(lambda () (theme-token 'accent)))
                           "Cancel"))))))))

    ;; ---- Apple HIG Popover & Context Menu ----------------------------
    (define (hig-popover trigger-fn content-fn)
      (ds-popover-wrap trigger-fn
        (lambda (close!)
          `(box (direction column gap 8 padding 14
                 radius 14.0 corner-style continuous
                 glass #t glass-strength 0.9 glass-edge 18.0
                 glass-tint ,(lambda () (theme-token 'glass-tint))
                 glass-rim ,(lambda () (theme-token 'glass-rim))
                 bg ,(lambda () (theme-token 'surface))
                 border-width 1.0 border-color ,(lambda () (theme-token 'separator))
                 shadow-color #x00000055 shadow-blur 18.0 shadow-oy 6.0)
             ,(content-fn close!)))))

    (define (hig-context-menu items . opt-close)
      (let ((close! (if (pair? opt-close) (car opt-close) #f)))
        `(box (direction column padding 6 min-width 176
               radius 12.0 corner-style continuous
               bg ,(lambda () (theme-token 'surface))
               border-width 1.0 border-color ,(lambda () (theme-token 'separator))
               shadow-color #x00000055 shadow-blur 16.0 shadow-oy 6.0)
           ,@(map (lambda (item)
                    (let ((lbl (car item)) (cb (cadr item))
                          (ico (if (pair? (cddr item)) (caddr item) #f)))
                      (pressable
                        (lambda (ev) (if cb (cb ev)) (if close! (close!)))
                        (lambda (h a f)
                          `(box (direction row align center justify space-between height 30 padding (0 10)
                                 radius 7.0 corner-style continuous
                                 bg ,(lambda () (if (signal-get h) (theme-token 'accent) 0)))
                             (text (font-size 13.0 weight 500 wrap none
                                    color ,(lambda () (if (signal-get h) #xFFFFFFFF (theme-token 'text))))
                                   ,lbl)
                             ,@(if ico
                                   (list (ui-icon ico 13
                                                  (lambda () (if (signal-get h) #xFFFFFFFF (theme-token 'text-muted)))))
                                   '()))))))
                  items))))

    ;; ---- Apple HIG Tab Bar (Floating Liquid Glass Capsule) -----------
    (define (hig-tab-bar items active-sig)
      `(box (direction row align center justify space-evenly gap 6 height 56 padding (4 8)
             radius 28.0 corner-style continuous
             glass #t glass-strength 1.0 glass-edge 22.0
             glass-tint ,(lambda () (theme-token 'glass-tint))
             glass-rim ,(lambda () (theme-token 'glass-rim))
             border-width 1.0 border-color ,(lambda () (theme-token 'separator)))
         ,@(map (lambda (item)
                  (let ((id (car item)) (lbl (cadr item)) (ico (caddr item)))
                    (pressable
                      (lambda (_) (signal-set! active-sig id))
                      (lambda (h a f)
                        (let ((act? (lambda () (equal? (signal-get active-sig) id))))
                          `(box (direction column align center justify center gap 2
                                 padding (4 14) radius 22.0 corner-style continuous
                                 bg ,(lambda () (if (act?) (theme-token 'accent-tint) 0)))
                             ,(ui-icon ico 16
                                (lambda () (if (act?) (theme-token 'accent) (theme-token 'text-muted))))
                             (text (font-size 10.0 weight ,(lambda () (if (act?) 600 500)) wrap none
                                    color ,(lambda () (if (act?) (theme-token 'accent) (theme-token 'text-muted))))
                                   ,lbl)))))))
                items)))

    ;; ---- Apple HIG Page Control (Interactive pagination dots) --------
    (define (hig-page-control count active-idx-sig)
      `(box (direction row align center justify center gap 8 padding (6 12)
             radius 12.0 corner-style continuous
             bg ,(lambda () (theme-token 'surface-alt)))
         ,@(let loop ((i 0) (acc '()))
             (if (>= i count)
                 (reverse acc)
                 (loop (+ i 1)
                       (cons
                         (pressable (lambda (_) (signal-set! active-idx-sig i))
                           (lambda (h a f)
                             `(box (width 8 height 8 radius 4.0
                                    bg ,(lambda ()
                                          (if (= (signal-get active-idx-sig) i)
                                              (theme-token 'text)
                                              (theme-token 'text-tertiary #x8E8E9366)))))))
                         acc))))))

    ;; ---- Apple HIG Progress Indicators (Linear + Ring) & Gauge -------
    (define (hig-progress-linear fraction-or-sig)
      `(box (direction row height 5 radius 2.5 bg ,(lambda () (theme-token 'surface-alt)))
         (box (height 5 radius 2.5
               flex ,(lambda ()
                       (let ((v (if (or (signal? fraction-or-sig) (computed? fraction-or-sig))
                                    (signal-get fraction-or-sig) fraction-or-sig)))
                         (max 0.01 (min 1.0 (inexact v)))))
               bg ,(lambda () (theme-token 'accent))))
         (box (height 5
               flex ,(lambda ()
                       (let ((v (if (or (signal? fraction-or-sig) (computed? fraction-or-sig))
                                    (signal-get fraction-or-sig) fraction-or-sig)))
                         (max 0.0 (- 1.0 (max 0.01 (min 1.0 (inexact v)))))))))))

    (define (hig-progress-ring fraction-or-sig . opt-size)
      (let ((sz (if (pair? opt-size) (car opt-size) 36)))
        (ds-progress-ring sz 3.5 fraction-or-sig
                          (lambda () (theme-token 'surface-alt))
                          (lambda () (theme-token 'accent)))))

    (define (hig-gauge label fraction-or-sig . opt-size)
      (let ((sz (if (pair? opt-size) (car opt-size) 58)))
        `(box (direction column align center gap 4)
           ,(ds-gauge-arc sz 4.5 fraction-or-sig
                          (lambda () (theme-token 'surface-alt))
                          (lambda () (theme-token 'success)))
           (text (font-size 11.0 weight 600 wrap none color ,(lambda () (theme-token 'text)))
                 ,label))))

    ;; ---- Apple HIG Color Well (Interactive macOS swatch picker) ------
    (define (hig-color-well color-sig . opt-palette)
      (let ((palette (if (pair? opt-palette)
                         (car opt-palette)
                         '(#x0A84FFFF #x30D158FF #xFF9F0AFF #xFF453AFF #x5E5CE6FF #xFF375FFF))))
        `(box (direction row align center gap 6)
           ,@(map (lambda (c)
                    (pressable (lambda (_) (signal-set! color-sig c))
                      (lambda (h a f)
                        `(box (width 22 height 22 radius 11.0
                               bg ,c
                               border-width ,(lambda () (if (= (signal-get color-sig) c) 2.5 1.0))
                               border-color ,(lambda ()
                                               (if (= (signal-get color-sig) c)
                                                   (theme-token 'text)
                                                   (theme-token 'separator))))))))
                  palette))))

    ;; ---- Apple HIG Date Picker (Continuous squircle calendar) --------
    (define (hig-date-picker month-label selected-day-sig . opt-days)
      (let ((days (if (pair? opt-days) (car opt-days) 31)))
        `(box (direction column gap 8 padding 14
               radius 16.0 corner-style continuous
               bg ,(lambda () (theme-token 'surface))
               border-width 1.0 border-color ,(lambda () (theme-token 'separator)))
           ,(ds-calendar-grid month-label selected-day-sig days 13.0 'continuous))))

    ;; ---- Apple HIG Picker (Pop-up button menu) -----------------------
    (define (hig-picker options selected-sig)
      (ds-popover-wrap
        (lambda (toggle! open-sig)
          (pressable (lambda (_) (toggle!))
            (lambda (h a f)
              `(box (direction row align center justify space-between gap 8 height 30 padding (0 10)
                     radius 7.0 corner-style continuous
                     bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) (theme-token 'surface-alt)))
                     border-width 1.0 border-color ,(lambda () (theme-token 'separator)))
                 (text (font-size 13.0 weight 500 wrap none color ,(lambda () (theme-token 'text)))
                       ,(lambda () (signal-get selected-sig)))
                 ,(ui-icon 4 12 (lambda () (theme-token 'text-muted)))))))
        (lambda (close!)
          (hig-context-menu
            (map (lambda (opt)
                   (list opt (lambda (_) (signal-set! selected-sig opt))))
                 options)
            close!))))

    ;; ---- Apple HIG Checkbox & Radio Group ----------------------------
    (define (hig-checkbox label state-sig)
      (pressable (lambda (_) (signal-set! state-sig (not (signal-get state-sig))))
        (lambda (h a f)
          `(box (direction row align center gap 8)
             (box (width 16 height 16 radius 4.0 corner-style continuous
                   align center justify center
                   bg ,(lambda () (if (signal-get state-sig) (theme-token 'accent) (theme-token 'surface-alt)))
                   border-width 1.0
                   border-color ,(lambda ()
                                   (if (signal-get state-sig) (theme-token 'accent) (theme-token 'separator))))
               ,(ui-show state-sig
                  (lambda () (ui-icon 5 11 (lambda () #xFFFFFFFF)))))
             (text (font-size 13.0 wrap none color ,(lambda () (theme-token 'text)))
                   ,label)))))

    (define (hig-radio-group items active-sig)
      (ds-radio-list items active-sig
             (lambda (val label selected? h f)
               `(box (direction row align center gap 8 padding (2 4) radius 6.0
                      bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                  (box (width 16 height 16 radius 8.0 align center justify center
                        bg ,(lambda () (if (selected?) (theme-token 'accent) (theme-token 'surface-alt)))
                        border-width 1.0
                        border-color ,(lambda () (if (selected?) (theme-token 'accent) (theme-token 'separator))))
                    ,(ui-show (make-computed selected?)
                       (lambda () `(box (width 6 height 6 radius 3.0 bg #xFFFFFFFF)))))
                  (text (font-size 13.0 wrap none color ,(lambda () (theme-token 'text)))
                        ,label)))))

    ;; ---- Apple HIG Text Field & Text View ----------------------------
    (define (hig-text-field value-sig placeholder)
      `(box (height 30 padding (0 10) justify center
             radius 7.0 corner-style continuous
             bg ,(lambda () (theme-token 'surface-alt))
             border-width 1.0 border-color ,(lambda () (theme-token 'separator)))
         ,(ui-text-input (ds-ensure-text-buffer value-sig) placeholder)))

    (define (hig-text-view value-sig placeholder . opt-h)
      (let ((h (if (pair? opt-h) (car opt-h) 70)))
        `(box (height ,h clip #t
               radius 10.0 corner-style continuous
               bg ,(lambda () (theme-token 'surface-alt))
               border-width 1.0 border-color ,(lambda () (theme-token 'separator)))
           ,(ui-text-area (ds-ensure-text-buffer value-sig) placeholder h))))

    ;; ---- Apple HIG Token Field (macOS pill tokens) -------------------
    (define (hig-token-field tokens-sig)
      `(box (direction row flex-wrap #t align center gap 6 padding 6
             radius 8.0 corner-style continuous
             bg ,(lambda () (theme-token 'surface-alt))
             border-width 1.0 border-color ,(lambda () (theme-token 'separator)))
         ,(ui-for tokens-sig
            (lambda (tok) tok)
            (lambda (tok-sig)
              (let ((tok (untrack (lambda () (signal-get tok-sig)))))
                `(box (direction row align center gap 4 height 22 padding (0 8)
                       radius 6.0 corner-style continuous
                       bg ,(lambda () (theme-token 'accent-tint)))
                   (text (font-size 12.0 weight 500 wrap none
                          color ,(lambda () (theme-token 'accent)))
                         ,tok)
                   ,(pressable
                      (lambda (_)
                        (signal-set! tokens-sig
                                     (let loop ((r (signal-get tokens-sig)) (acc '()))
                                       (cond ((null? r) (reverse acc))
                                             ((equal? (car r) tok) (loop (cdr r) acc))
                                             (else (loop (cdr r) (cons (car r) acc)))))))
                      (lambda (h a f)
                        (ui-icon 8 10 (lambda () (theme-token 'accent)))))))))))

    ;; ---- Apple HIG Outline View (macOS Finder-style tree) ------------
    (define (hig-outline-view nodes active-sig)
      (define (render-node n depth)
        (let ((id (car n)) (lbl (cadr n))
              (children (if (pair? (cddr n)) (caddr n) '())))
          (if (null? children)
              (pressable (lambda (_) (signal-set! active-sig id))
                (lambda (h a f)
                  (let ((act? (lambda () (equal? (signal-get active-sig) id))))
                    `(box (direction row align center gap 6 height 26
                           padding (0 8 0 ,(+ 12 (* depth 14)))
                           radius 6.0 corner-style continuous
                           bg ,(lambda () (if (act?) (theme-token 'accent) (if (signal-get h) (theme-token 'surface-hover) 0))))
                       ,(ui-icon 13 12 (lambda () (if (act?) #xFFFFFFFF (theme-token 'text-muted))))
                       (text (font-size 12.0 weight ,(lambda () (if (act?) 600 400)) wrap none
                              color ,(lambda () (if (act?) #xFFFFFFFF (theme-token 'text))))
                             ,lbl)))))
              (disclosure #t
                (lambda (open-sig toggle!)
                  `(box (direction column gap 2)
                     ,(pressable (lambda (_) (toggle!) (signal-set! active-sig id))
                        (lambda (h a f)
                          `(box (direction row align center gap 6 height 26
                                 padding (0 8 0 ,(+ 6 (* depth 14)))
                                 radius 6.0 corner-style continuous
                                 bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                             ,(ui-icon (lambda () (if (signal-get open-sig) 3 1))
                                       10 (lambda () (theme-token 'text-muted)))
                             ,(ui-icon (lambda () (if (signal-get open-sig) 12 11))
                                       13 (lambda () (theme-token 'accent)))
                             (text (font-size 12.0 weight 600 wrap none
                                    color ,(lambda () (theme-token 'text)))
                                   ,lbl))))
                     ,(ui-show open-sig
                        (lambda ()
                          `(box (direction column gap 2)
                             ,@(map (lambda (c) (render-node c (+ depth 1))) children))))))))))
      `(box (direction column gap 2)
         ,@(map (lambda (n) (render-node n 0)) nodes)))

    ;; ---- Apple HIG Path Control (macOS Finder path bar) --------------
    (define (hig-path-control segments)
      `(box (direction row align center gap 4 padding (4 10)
             radius 8.0 corner-style continuous
             bg ,(lambda () (theme-token 'surface-alt)))
         ,@(let loop ((r segments) (acc '()))
             (if (null? r)
                 (reverse acc)
                 (let ((last? (null? (cdr r)))
                       (seg (car r)))
                   (loop (cdr r)
                         (let ((node
                                `(box (direction row align center gap 4)
                                   ,(ui-icon (if last? 13 11) 12
                                             (lambda () (if last? (theme-token 'text) (theme-token 'accent))))
                                   (text (font-size 12.0 weight ,(if last? 600 400) wrap none
                                          color ,(lambda () (if last? (theme-token 'text) (theme-token 'text-muted))))
                                         ,seg))))
                           (if last?
                               (cons node acc)
                               (cons (ui-icon 1 10 (lambda () (theme-token 'text-muted)))
                                     (cons node acc))))))))))

    ;; ---- Apple HIG Box (macOS NSBox titled container) ----------------
    (define (hig-box title . children)
      `(box (direction column gap 8 padding 14
             radius 12.0 corner-style continuous
             bg ,(lambda () (theme-token 'surface))
             border-width 1.0 border-color ,(lambda () (theme-token 'separator)))
         (text (font-size 12.0 weight 600 wrap none color ,(lambda () (theme-token 'text-muted)))
               ,title)
         ,@children))
))
