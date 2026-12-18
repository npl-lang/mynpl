; (npl ui ds material3-ext) — Exhaustive Material Design 3 Component & Token Extensions
; Covers official M3 15-step Type Scale, Icon Button, Split Button, Badge,
; Checkbox (tri-state), Radio Group, Divider, List & M3 Expressive List Item,
; Menu, Navigation Bar, Navigation Drawer, Bottom App Bar, Bottom Sheet,
; Side Sheet, Circular Progress, Search Bar, Tooltip, Date Picker, Time Picker,
; and Carousel.
(define-library (npl ui ds material3-ext)
  (export m3-type m3-icon-button m3-split-button m3-badge
          m3-checkbox m3-radio-group m3-divider
          m3-list m3-list-item m3-menu m3-nav-bar m3-nav-drawer
          m3-bottom-app-bar m3-bottom-sheet m3-side-sheet
          m3-progress-circular m3-search-bar m3-tooltip
          m3-date-picker m3-time-picker m3-carousel)
  (import (scheme base)
          (scheme cxr)
          (scheme inexact)
          (npl ui native)
          (npl ui signal)
          (npl ui scene)
          (npl ui anim)
          (npl ui sxml)
          (npl ui theme)
          (npl ui canvas)
          (npl ui text-edit)
          (npl ui primitives)
          (npl ui components)
          (npl ui ds shared))
  (begin
    ;; ---- M3 Official 15-Step Type Scale (Display..Label) -------------
    (define (m3-type role content . opt-color)
      (let* ((spec
              (case role
                ((display-large)   '(57.0 400))
                ((display-medium)  '(45.0 400))
                ((display-small)   '(36.0 400))
                ((headline-large)  '(32.0 400))
                ((headline-medium) '(28.0 400))
                ((headline-small)  '(24.0 400))
                ((title-large)     '(22.0 500))
                ((title-medium)    '(16.0 500))
                ((title-small)     '(14.0 500))
                ((body-large)      '(16.0 400))
                ((body-medium)     '(14.0 400))
                ((body-small)      '(12.0 400))
                ((label-large)     '(14.0 500))
                ((label-medium)    '(12.0 500))
                ((label-small)     '(11.0 500))
                (else              '(14.0 400))))
             (col (if (pair? opt-color)
                      (car opt-color)
                      (lambda () (theme-token 'text)))))
        `(text (font-size ,(car spec) weight ,(cadr spec) color ,col)
               ,content)))

    ;; ---- M3 Icon Button (standard / filled / tonal / outlined + toggle) -
    (define (m3-icon-button icon-id on-click . opts)
      (let* ((variant (if (pair? opts) (car opts) 'standard))
             (selected-sig (if (and (pair? opts) (pair? (cdr opts))) (cadr opts) #f)))
        (pressable
          (lambda (ev)
            (if selected-sig (signal-set! selected-sig (not (signal-get selected-sig))))
            (if on-click (on-click ev)))
          (lambda (h a f)
            (let ((sel? (lambda () (and selected-sig (signal-get selected-sig)))))
              `(box (width 40 height 40 align center justify center
                     radius 20.0 corner-style circular
                     transition ((transform ,motion-m3-standard))
                     while-tap ((scale 0.94))
                     bg ,(lambda ()
                           (cond
                             ((eq? variant 'filled)
                              (if (or (not selected-sig) (sel?))
                                  (if (signal-get h) (theme-token 'accent-hover) (theme-token 'accent))
                                  (theme-token 'surface-highest)))
                             ((eq? variant 'tonal)
                              (if (or (not selected-sig) (sel?))
                                  (theme-token 'secondary-container)
                                  (theme-token 'surface-highest)))
                             ((eq? variant 'outlined)
                              (if (sel?) (theme-token 'text) (if (signal-get h) (theme-token 'surface-hover) 0)))
                             (else
                              (if (signal-get h) (theme-token 'surface-hover) 0))))
                     border-width ,(if (eq? variant 'outlined) 1.0 0.0)
                     border-color ,(lambda () (theme-token 'outline)))
                 ,(ui-icon icon-id 18
                    (lambda ()
                      (cond
                        ((and (eq? variant 'filled) (or (not selected-sig) (sel?)))
                         (theme-token 'accent-text))
                        ((and (eq? variant 'tonal) (or (not selected-sig) (sel?)))
                         (theme-token 'on-secondary-container))
                        ((and (eq? variant 'outlined) (sel?))
                         (theme-token 'surface))
                        ((sel?) (theme-token 'accent))
                        (else (theme-token 'text-muted)))))))))))

    ;; ---- M3 Expressive Split Button (Leading Action + Trailing Menu) -
    (define (m3-split-button label on-primary items)
      (ds-popover-wrap
        (lambda (toggle! open-sig)
          `(box (direction row align center gap 2)
             ,(pressable on-primary
                (lambda (h a f)
                  `(box (height 40 padding (0 18) align center justify center
                         radius (20.0 4.0 4.0 20.0) corner-style circular
                         transition ((transform ,motion-m3-standard))
                         while-tap ((scale 0.97))
                         bg ,(lambda ()
                               (if (signal-get h)
                                   (theme-token 'accent-hover)
                                   (theme-token 'accent))))
                     (text (font-size 14.0 weight 600 wrap none
                            color ,(lambda () (theme-token 'accent-text)))
                           ,label))))
             ,(pressable (lambda (_) (toggle!))
                (lambda (h a f)
                  `(box (width 38 height 40 align center justify center
                         radius (4.0 20.0 20.0 4.0) corner-style circular
                         bg ,(lambda ()
                               (if (signal-get h)
                                   (theme-token 'accent-hover)
                                   (theme-token 'accent))))
                     ,(ui-icon (lambda () (if (signal-get open-sig) 2 3))
                               16
                               (lambda () (theme-token 'accent-text))))))))
        (lambda (close!)
          (m3-menu items close!))))

    ;; ---- M3 Badge (small dot when count is #f, or numeric pill) ------
    (define (m3-badge count-or-false)
      (if (not count-or-false)
          `(box (width 8 height 8 radius 4.0 bg ,(lambda () (theme-token 'danger))))
          (let ((label (if (number? count-or-false)
                           (if (> count-or-false 999) "999+" (number->string count-or-false))
                           count-or-false)))
            `(box (height 18 min-width 18 padding (0 5) align center justify center
                   radius 9.0 bg ,(lambda () (theme-token 'danger)))
               (text (font-size 11.0 weight 700 wrap none
                      color ,(lambda () (theme-token 'on-danger #xFFFFFFFF)))
                     ,label)))))

    ;; ---- M3 Checkbox (supports #f / #t / 'indeterminate) -------------
    (define (m3-checkbox label state-sig)
      (pressable
        (lambda (_)
          (let ((cur (signal-get state-sig)))
            (signal-set! state-sig (if (eq? cur #t) #f #t))))
        (lambda (h a f)
          `(box (direction row align center gap 10)
             (box (width 18 height 18 align center justify center
                   radius 2.0 corner-style circular
                   bg ,(lambda ()
                         (if (signal-get state-sig) (theme-token 'accent) 0))
                   border-width ,(lambda () (if (signal-get state-sig) 0.0 2.0))
                   border-color ,(lambda () (theme-token 'outline)))
               ,(ui-show state-sig
                  (lambda ()
                    (ui-icon (lambda ()
                               (if (eq? (signal-get state-sig) 'indeterminate) 6 5))
                             13
                             (lambda () (theme-token 'accent-text))))))
             (text (font-size 14.0 weight 400 wrap none
                    color ,(lambda () (theme-token 'text)))
                   ,label)))))

    ;; ---- M3 Radio Group ----------------------------------------------
    (define (m3-radio-group items active-sig)
      (ds-radio-list items active-sig
             (lambda (val label selected? h f)
               `(box (direction row align center gap 10 padding (4 6) radius 8.0
                      bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                  (box (width 20 height 20 align center justify center radius 10.0
                        border-width 2.0
                        border-color ,(lambda ()
                                        (if (selected?)
                                            (theme-token 'accent)
                                            (theme-token 'outline))))
                    ,(ui-show (make-computed selected?)
                       (lambda ()
                         `(box (width 10 height 10 radius 5.0
                                bg ,(lambda () (theme-token 'accent)))))))
                  (text (font-size 14.0 weight 400 wrap none
                         color ,(lambda () (theme-token 'text)))
                        ,label)))))

    ;; ---- M3 Divider (full-width or inset 1px hairline) ---------------
    (define (m3-divider . opt-inset)
      (let ((inset (if (pair? opt-inset) (car opt-inset) 0)))
        `(box (padding (0 ,inset 0 ,inset))
           (box (height 1 bg ,(lambda () (theme-token 'outline-variant)))))))

    ;; ---- M3 List & M3 Expressive List Item (morphs radius on select) -
    (define (m3-list . items)
      `(box (direction column gap 2 padding (6 0)
             radius 12.0 bg ,(lambda () (theme-token 'surface-low)))
         ,@items))

    (define (m3-list-item headline supporting leading-icon trailing-vnode on-click . opt-sel)
      (let ((sel-sig (if (pair? opt-sel) (car opt-sel) #f)))
        (pressable on-click
          (lambda (h a f)
            `(box (direction row align center justify space-between gap 12
                   padding (10 16)
                   radius ,(lambda ()
                             (if (and sel-sig (signal-get sel-sig)) 16.0 4.0))
                   bg ,(lambda ()
                         (cond
                           ((and sel-sig (signal-get sel-sig))
                            (theme-token 'secondary-container))
                           ((signal-get h) (theme-token 'surface-hover))
                           (else 0))))
               (box (direction row align center gap 12 flex 1)
                 ,@(if leading-icon
                       (list `(box (width 36 height 36 radius 18.0 align center justify center
                                    bg ,(lambda () (theme-token 'primary-container)))
                                ,(ui-icon leading-icon 18
                                          (lambda () (theme-token 'on-primary-container)))))
                       '())
                 (box (direction column gap 2 flex 1)
                   (text (font-size 14.0 weight 500 wrap none
                          color ,(lambda () (theme-token 'text)))
                         ,headline)
                   ,@(if supporting
                         (list `(text (font-size 12.0 color ,(lambda () (theme-token 'text-muted)))
                                      ,supporting))
                         '())))
               ,@(if trailing-vnode (list trailing-vnode) '()))))))

    ;; ---- M3 Menu (surface-container-low, 4px radius, 48px items) -----
    (define (m3-menu items . opt-close)
      (let ((close! (if (pair? opt-close) (car opt-close) #f)))
        `(box (direction column padding (6 0) min-width 180
               radius 4.0 corner-style circular
               bg ,(lambda () (theme-token 'surface-alt))
               border-width 1.0 border-color ,(lambda () (theme-token 'outline-variant))
               shadow-color #x00000055 shadow-blur 12.0 shadow-oy 4.0)
           ,@(map (lambda (item)
                    (let ((lbl (car item))
                          (cb (cadr item))
                          (ico (if (pair? (cddr item)) (caddr item) #f)))
                      (pressable
                        (lambda (ev)
                          (if cb (cb ev))
                          (if close! (close!)))
                        (lambda (h a f)
                          `(box (direction row align center gap 10 height 40 padding (0 14)
                                 bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                             ,@(if ico
                                   (list (ui-icon ico 16 (lambda () (theme-token 'text-muted))))
                                   '())
                             (text (font-size 14.0 weight 400 wrap none
                                    color ,(lambda () (theme-token 'text)))
                                   ,lbl))))))
                  items))))

    ;; ---- M3 Navigation Bar (Bottom Nav, 3-5 destinations, pill active) -
    (define (m3-nav-bar items active-sig)
      `(box (direction row align center justify space-evenly height 68 padding (6 8)
             bg ,(lambda () (theme-token 'surface-alt))
             border-width 1.0 border-color ,(lambda () (theme-token 'outline-variant)))
         ,@(map (lambda (item)
                  (let ((id (car item))
                        (lbl (cadr item))
                        (ico (caddr item)))
                    (pressable
                      (lambda (_) (signal-set! active-sig id))
                      (lambda (h a f)
                        (let ((act? (lambda () (equal? (signal-get active-sig) id))))
                          `(box (direction column align center gap 4 flex 1)
                             (box (width 56 height 28 radius 14.0 align center justify center
                                   bg ,(lambda ()
                                         (cond
                                           ((act?) (theme-token 'secondary-container))
                                           ((signal-get h) (theme-token 'surface-hover))
                                           (else 0))))
                               ,(ui-icon ico 18
                                  (lambda ()
                                    (if (act?)
                                        (theme-token 'on-secondary-container)
                                        (theme-token 'text-muted)))))
                             (text (font-size 11.0
                                    weight ,(lambda () (if (act?) 600 500))
                                    wrap none
                                    color ,(lambda ()
                                             (if (act?)
                                                 (theme-token 'text)
                                                 (theme-token 'text-muted))))
                                   ,lbl)))))))
                items)))

    ;; ---- M3 Navigation Drawer (Standard or Modal Left Sheet) ---------
    (define (m3-nav-drawer title items active-sig . opt-open-sig)
      (let ((body
             (lambda ()
               `(box (direction column gap 4 width 280 padding (16 12)
                      radius (0.0 16.0 16.0 0.0) corner-style circular
                      bg ,(lambda () (theme-token 'surface-low))
                      border-width 1.0 border-color ,(lambda () (theme-token 'outline-variant)))
                  (box (padding (8 12 12 12))
                    (text (font-size 15.0 weight 600 wrap none
                           color ,(lambda () (theme-token 'text-muted)))
                          ,title))
                  ,@(map (lambda (item)
                           (let ((id (car item))
                                 (lbl (cadr item))
                                 (ico (caddr item)))
                             (pressable
                               (lambda (_) (signal-set! active-sig id))
                               (lambda (h a f)
                                 (let ((act? (lambda () (equal? (signal-get active-sig) id))))
                                   `(box (direction row align center gap 12 height 44 padding (0 16)
                                          radius 22.0
                                          bg ,(lambda ()
                                                (cond
                                                  ((act?) (theme-token 'secondary-container))
                                                  ((signal-get h) (theme-token 'surface-hover))
                                                  (else 0))))
                                      ,(ui-icon ico 18
                                         (lambda ()
                                           (if (act?)
                                               (theme-token 'on-secondary-container)
                                               (theme-token 'text-muted))))
                                      (text (font-size 14.0
                                             weight ,(lambda () (if (act?) 600 500))
                                             wrap none
                                             color ,(lambda ()
                                                      (if (act?)
                                                          (theme-token 'on-secondary-container)
                                                          (theme-token 'text))))
                                            ,lbl)))))))
                         items)))))
        (if (pair? opt-open-sig)
            (ds-drawer-overlay (car opt-open-sig) 'left body)
            (body))))

    ;; ---- M3 Bottom App Bar (Leading actions + Trailing FAB) ----------
    (define (m3-bottom-app-bar leading-actions fab-vnode)
      `(box (direction row align center justify space-between height 64 padding (0 16)
             radius 12.0 bg ,(lambda () (theme-token 'surface-alt))
             border-width 1.0 border-color ,(lambda () (theme-token 'outline-variant)))
         (box (direction row align center gap 6)
           ,@leading-actions)
         ,@(if fab-vnode (list fab-vnode) '())))

    ;; ---- M3 Bottom Sheet (28px top corners + centered drag handle) ---
    (define (m3-bottom-sheet open-sig title . body)
      (ds-drawer-overlay open-sig 'bottom
        (lambda ()
          `(box (direction column gap 12 width 520 padding (12 24 24 24)
                 radius (28.0 28.0 0.0 0.0) corner-style circular
                 bg ,(lambda () (theme-token 'surface-low))
                 shadow-color #x00000077 shadow-blur 24.0 shadow-oy -4.0)
             (box (align center)
               (box (width 32 height 4 radius 2.0
                     bg ,(lambda () (theme-token 'outline)))))
             (box (direction row align center justify space-between)
               (text (font-size 18.0 weight 600 wrap none
                      color ,(lambda () (theme-token 'text)))
                     ,title)
               ,(m3-icon-button 8 (lambda (_) (signal-set! open-sig #f)) 'standard))
             ,@body))))

    ;; ---- M3 Side Sheet (Right-docked 16px leading corners) -----------
    (define (m3-side-sheet open-sig title . body)
      (ds-drawer-overlay open-sig 'right
        (lambda ()
          `(box (direction column gap 14 width 340 padding 24
                 radius (16.0 0.0 0.0 16.0) corner-style circular
                 bg ,(lambda () (theme-token 'surface-low))
                 shadow-color #x00000077 shadow-blur 24.0 shadow-ox -4.0)
             (box (direction row align center justify space-between)
               (text (font-size 18.0 weight 600 wrap none
                      color ,(lambda () (theme-token 'text)))
                     ,title)
               ,(m3-icon-button 8 (lambda (_) (signal-set! open-sig #f)) 'standard))
             ,@body))))

    ;; ---- M3 Circular Progress Indicator ------------------------------
    (define (m3-progress-circular fraction-or-sig . opt-size)
      (let ((sz (if (pair? opt-size) (car opt-size) 40)))
        (ds-progress-ring sz 4.0 fraction-or-sig
                          (lambda () (theme-token 'surface-highest))
                          (lambda () (theme-token 'accent)))))

    ;; ---- M3 Search Bar (56px pill, surface-container-high) -----------
    (define (m3-search-bar value-sig placeholder)
      `(box (direction row align center gap 10 height 48 padding (0 16)
             radius 24.0 corner-style circular
             bg ,(lambda () (theme-token 'surface-high)))
         ,(ui-icon 9 18 (lambda () (theme-token 'text-muted)))
         (box (flex 1)
           ,(ui-text-input (ds-ensure-text-buffer value-sig) placeholder))))

    ;; ---- M3 Tooltip (Plain inverse-surface 4px radius) ---------------
    (define (m3-tooltip trigger-vnode tip-text)
      (ds-tooltip-wrap trigger-vnode tip-text
                       (lambda () (theme-token 'inverse-surface #x313033FF))
                       (lambda () (theme-token 'on-inverse-surface #xF4EFF4FF))
                       4.0 'circular))

    ;; ---- M3 Date Picker (28px card + circular day selection) ---------
    (define (m3-date-picker month-label selected-day-sig . opt-days)
      (let ((days (if (pair? opt-days) (car opt-days) 31)))
        `(box (direction column gap 10 padding 16 radius 28.0 corner-style circular
               bg ,(lambda () (theme-token 'surface-high))
               border-width 1.0 border-color ,(lambda () (theme-token 'outline-variant)))
           (text (font-size 11.0 weight 600 wrap none
                  color ,(lambda () (theme-token 'text-muted)))
                 "SELECT DATE")
           ,(ds-calendar-grid month-label selected-day-sig days 13.0 'circular))))

    ;; ---- M3 Time Picker (Hour/Minute Dial Controls) ------------------
    (define (m3-time-picker hour-sig min-sig)
      (let ((step-box
             (lambda (sig max-v lbl)
               `(box (direction column align center gap 4)
                  ,(m3-icon-button 2 (lambda (_) (signal-set! sig (modulo (+ (signal-get sig) 1) max-v))) 'standard)
                  (box (width 64 height 52 radius 12.0 align center justify center
                        bg ,(lambda () (theme-token 'primary-container)))
                    (text (font-size 24.0 weight 600 font-family mono wrap none
                           color ,(lambda () (theme-token 'on-primary-container)))
                          ,(lambda ()
                             (let ((v (signal-get sig)))
                               (if (< v 10)
                                   (string-append "0" (number->string v))
                                   (number->string v))))))
                  ,(m3-icon-button 3 (lambda (_) (signal-set! sig (modulo (- (signal-get sig) 1) max-v))) 'standard)
                  (text (font-size 11.0 color ,(lambda () (theme-token 'text-muted))) ,lbl)))))
        `(box (direction column gap 8 padding 16 radius 28.0 corner-style circular
               bg ,(lambda () (theme-token 'surface-high))
               border-width 1.0 border-color ,(lambda () (theme-token 'outline-variant)))
           (text (font-size 11.0 weight 600 wrap none
                  color ,(lambda () (theme-token 'text-muted)))
                 "ENTER TIME")
           (box (direction row align center justify center gap 10)
             ,(step-box hour-sig 24 "Hour")
             (text (font-size 24.0 weight 700 color ,(lambda () (theme-token 'text))) ":")
             ,(step-box min-sig 60 "Minute")))))

    ;; ---- M3 Carousel (Multi-browse dynamic hero/secondary widths) ----
    (define (m3-carousel cards active-idx-sig)
      `(box (direction row align stretch gap 8 height 116)
         ,@(let loop ((rest cards) (i 0) (acc '()))
             (if (null? rest)
                 (reverse acc)
                 (let* ((item (car rest))
                        (title (car item))
                        (sub (cadr item))
                        (tint (if (pair? (cddr item)) (caddr item) #f)))
                   (loop (cdr rest) (+ i 1)
                         (cons
                           (pressable
                             (lambda (_) (signal-set! active-idx-sig i))
                             (lambda (h a f)
                               (let ((act? (lambda () (= (signal-get active-idx-sig) i))))
                                 `(box (direction column justify end gap 4 padding 14
                                        flex ,(lambda () (if (act?) 3 1))
                                        radius 20.0 corner-style circular
                                        bg ,(lambda ()
                                              (cond
                                                (tint tint)
                                                ((act?) (theme-token 'primary-container))
                                                (else (theme-token 'surface-highest))))
                                        border-width ,(lambda () (if (act?) 2.0 1.0))
                                        border-color ,(lambda ()
                                                        (if (act?)
                                                            (theme-token 'accent)
                                                            (theme-token 'outline-variant))))
                                    (text (font-size 14.0 weight 600 wrap none
                                           color ,(lambda ()
                                                    (if (act?)
                                                        (theme-token 'on-primary-container)
                                                        (theme-token 'text))))
                                          ,title)
                                    (text (font-size 11.0 wrap none
                                           color ,(lambda () (theme-token 'text-muted)))
                                          ,sub)))))
                           acc)))))))
))
