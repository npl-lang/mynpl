; (npl ui ds carbon-ext) — Exhaustive IBM Carbon Design System v11 Extensions
; Strictly enforces Carbon 0px sharp architectural geometry, zero drop shadows,
; IBM Plex type scale, 2px inset focus borders, and enterprise components:
; Type, Checkbox, Radio Group, Code Snippet, Content Switcher, Dropdown,
; MultiSelect, Date Picker, File Uploader, Inline Loading, Loading, Link, List,
; Number Input, Overflow Menu, Popover, Tooltip, Progress Bar, Search, Skeleton,
; Slider, Structured List, Text Area, Tree View, and Advanced Data Table.
(define-library (npl ui ds carbon-ext)
  (export carbon-type carbon-checkbox carbon-radio-group carbon-code-snippet
          carbon-content-switcher carbon-dropdown carbon-multi-select
          carbon-date-picker carbon-file-uploader carbon-inline-loading
          carbon-loading carbon-link carbon-list carbon-number-input
          carbon-overflow-menu carbon-popover carbon-tooltip
          carbon-progress-bar carbon-search carbon-skeleton carbon-slider
          carbon-structured-list carbon-text-area carbon-tree-view
          carbon-data-table-advanced)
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
    ;; ---- Carbon v11 IBM Plex Productive/Expressive Type Scale --------
    (define (carbon-type token content . opt-color)
      (let* ((spec
              (case token
                ((code-01)         '(12.0 400 mono))
                ((code-02)         '(14.0 400 mono))
                ((label-01)        '(12.0 400 sans))
                ((helper-text-01)  '(12.0 400 sans))
                ((body-compact-01) '(14.0 400 sans))
                ((body-01)         '(14.0 400 sans))
                ((body-02)         '(16.0 400 sans))
                ((heading-01)      '(14.0 600 sans))
                ((heading-02)      '(16.0 600 sans))
                ((heading-03)      '(20.0 400 sans))
                ((heading-04)      '(28.0 400 sans))
                ((heading-05)      '(32.0 300 sans))
                ((heading-06)      '(42.0 300 sans))
                (else              '(14.0 400 sans))))
             (col (if (pair? opt-color)
                      (car opt-color)
                      (lambda () (theme-token 'text)))))
        `(text (font-size ,(car spec) weight ,(cadr spec) font-family ,(caddr spec) color ,col)
               ,content)))

    ;; ---- Carbon Checkbox (0px sharp, 16px) ---------------------------
    (define (carbon-checkbox label state-sig)
      (pressable
        (lambda (_) (signal-set! state-sig (not (signal-get state-sig))))
        (lambda (h a f)
          `(box (direction row align center gap 8)
             (box (width 16 height 16 radius 0.0 align center justify center
                   bg ,(lambda () (if (signal-get state-sig) (theme-token 'text) 0))
                   border-width 1.0
                   border-color ,(lambda ()
                                   (if (signal-get f) (theme-token 'border-focus) (theme-token 'text))))
               ,(ui-show state-sig
                  (lambda ()
                    (ui-icon 5 11 (lambda () (theme-token 'bg))))))
             (text (font-size 13.0 wrap none color ,(lambda () (theme-token 'text)))
                   ,label)))))

    ;; ---- Carbon Radio Group (0px focus, circular dot) ----------------
    (define (carbon-radio-group items active-sig)
      (ds-radio-list items active-sig
             (lambda (val label selected? h f)
               `(box (direction row align center gap 8 padding (3 4) radius 0.0
                      bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                  (box (width 18 height 18 radius 9.0 align center justify center
                        border-width 1.5
                        border-color ,(lambda () (theme-token 'text)))
                    ,(ui-show (make-computed selected?)
                       (lambda ()
                         `(box (width 8 height 8 radius 4.0 bg ,(lambda () (theme-token 'text)))))))
                  (text (font-size 13.0 wrap none color ,(lambda () (theme-token 'text)))
                        ,label)))))

    ;; ---- Carbon Code Snippet (0px mono surface + Copy feedback) ------
    (define (carbon-code-snippet code-text . opt-on-copy)
      (let ((copied-sig (make-signal #f)))
        `(box (direction row align center justify space-between gap 8 padding (8 12)
               radius 0.0 bg ,(lambda () (theme-token 'surface-alt))
               border-width 1.0 border-color ,(lambda () (theme-token 'border)))
           (text (font-size 12.0 font-family mono color ,(lambda () (theme-token 'text)))
                 ,code-text)
           ,(pressable
              (lambda (ev)
                (signal-set! copied-sig #t)
                (if (pair? opt-on-copy) ((car opt-on-copy) code-text)))
              (lambda (h a f)
                `(box (height 28 padding (0 10) align center justify center radius 0.0
                       bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                   (text (font-size 11.0 font-family mono weight 600 wrap none
                          color ,(lambda ()
                                   (if (signal-get copied-sig)
                                       (theme-token 'success)
                                       (theme-token 'text))))
                         ,(lambda () (if (signal-get copied-sig) "Copied" "Copy")))))))))

    ;; ---- Carbon Content Switcher (0px segmented bar) -----------------
    (define (carbon-content-switcher items active-sig)
      `(box (direction row height 36 radius 0.0
             border-width 1.0 border-color ,(lambda () (theme-token 'border-strong)))
         ,@(map (lambda (item)
                  (let ((id (car item)) (lbl (cadr item)))
                    (pressable
                      (lambda (_) (signal-set! active-sig id))
                      (lambda (h a f)
                        (let ((act? (lambda () (equal? (signal-get active-sig) id))))
                          `(box (flex 1 align center justify center padding (0 12) radius 0.0
                                 bg ,(lambda ()
                                       (cond
                                         ((act?) (theme-token 'text))
                                         ((signal-get h) (theme-token 'surface-hover))
                                         (else (theme-token 'surface)))))
                             (text (font-size 13.0 weight ,(lambda () (if (act?) 600 400)) wrap none
                                    color ,(lambda ()
                                             (if (act?) (theme-token 'bg) (theme-token 'text))))
                                   ,lbl)))))))
                items)))

    ;; ---- Carbon Dropdown (0px sharp floating single-select) ----------
    (define (carbon-dropdown label options selected-sig)
      (let ((open-sig (make-signal #f)))
        `(box (direction column gap 4)
           (text (font-size 11.0 weight 500 wrap none color ,(lambda () (theme-token 'text-muted)))
                 ,label)
           ,(anchored-overlay open-sig
              (lambda (_o toggle!)
                (pressable (lambda (_) (toggle!))
                  (lambda (h a f)
                    `(box (direction row align center justify space-between height 36 padding (0 12)
                           radius 0.0
                           bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) (theme-token 'surface-alt)))
                           border-width 1.0 border-color ,(lambda () (theme-token 'border-strong)))
                       (text (font-size 13.0 wrap none color ,(lambda () (theme-token 'text)))
                             ,(lambda () (signal-get selected-sig)))
                       ,(ui-icon (lambda () (if (signal-get open-sig) 2 3))
                                 13 (lambda () (theme-token 'text)))))))
              (lambda (close!)
                `(box (direction column min-width 200 radius 0.0
                       bg ,(lambda () (theme-token 'surface-alt))
                       border-width 1.0 border-color ,(lambda () (theme-token 'border-strong)))
                   ,@(map (lambda (opt)
                            (pressable
                              (lambda (_)
                                (signal-set! selected-sig opt)
                                (close!))
                              (lambda (h a f)
                                `(box (height 34 padding (0 12) justify center radius 0.0
                                       bg ,(lambda ()
                                             (cond
                                               ((equal? (signal-get selected-sig) opt) (theme-token 'surface-active))
                                               ((signal-get h) (theme-token 'surface-hover))
                                               (else 0))))
                                   (text (font-size 13.0 wrap none color ,(lambda () (theme-token 'text)))
                                         ,opt)))))
                          options)))))))

    ;; ---- Carbon MultiSelect (0px multi-check dropdown + count pill) --
    (define (carbon-multi-select label options selected-list-sig)
      (define (toggle-opt! opt)
        (let ((cur (signal-get selected-list-sig)))
          (if (member opt cur)
              (signal-set! selected-list-sig
                           (let loop ((r cur) (acc '()))
                             (cond ((null? r) (reverse acc))
                                   ((equal? (car r) opt) (loop (cdr r) acc))
                                   (else (loop (cdr r) (cons (car r) acc))))))
              (signal-set! selected-list-sig (cons opt cur)))))
      (let ((open-sig (make-signal #f)))
        `(box (direction column gap 4)
           (text (font-size 11.0 weight 500 wrap none color ,(lambda () (theme-token 'text-muted)))
                 ,label)
           ,(anchored-overlay open-sig
              (lambda (_o toggle!)
                (pressable (lambda (_) (toggle!))
                  (lambda (h a f)
                    `(box (direction row align center justify space-between height 36 padding (0 12)
                           radius 0.0 bg ,(lambda () (theme-token 'surface-alt))
                           border-width 1.0 border-color ,(lambda () (theme-token 'border-strong)))
                       (box (direction row align center gap 8)
                         (box (height 20 padding (0 6) radius 10.0 align center justify center
                               bg ,(lambda () (theme-token 'text)))
                           (text (font-size 11.0 weight 700 wrap none color ,(lambda () (theme-token 'bg)))
                                 ,(lambda () (number->string (length (signal-get selected-list-sig))))))
                         (text (font-size 13.0 wrap none color ,(lambda () (theme-token 'text)))
                               "selected"))
                       ,(ui-icon (lambda () (if (signal-get open-sig) 2 3))
                                 13 (lambda () (theme-token 'text)))))))
              (lambda (_close!)
                `(box (direction column min-width 200 radius 0.0
                       bg ,(lambda () (theme-token 'surface-alt))
                       border-width 1.0 border-color ,(lambda () (theme-token 'border-strong)))
                   ,@(map (lambda (opt)
                            (pressable (lambda (_) (toggle-opt! opt))
                              (lambda (h a f)
                                (let ((sel? (lambda () (and (member opt (signal-get selected-list-sig)) #t))))
                                  `(box (direction row align center gap 8 height 32 padding (0 12) radius 0.0
                                         bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                                     (box (width 14 height 14 radius 0.0 align center justify center
                                           bg ,(lambda () (if (sel?) (theme-token 'text) 0))
                                           border-width 1.0 border-color ,(lambda () (theme-token 'text)))
                                       ,(ui-show (make-computed sel?)
                                          (lambda () (ui-icon 5 10 (lambda () (theme-token 'bg))))))
                                     (text (font-size 13.0 wrap none color ,(lambda () (theme-token 'text)))
                                           ,opt))))))
                          options)))))))

    ;; ---- Carbon Date Picker (0px sharp calendar grid) ----------------
    (define (carbon-date-picker month-label selected-day-sig . opt-days)
      (let ((days (if (pair? opt-days) (car opt-days) 31)))
        `(box (direction column gap 8 padding 12 radius 0.0
               bg ,(lambda () (theme-token 'surface-alt))
               border-width 1.0 border-color ,(lambda () (theme-token 'border)))
           ,(ds-calendar-grid month-label selected-day-sig days 0.0 'circular))))

    ;; ---- Carbon File Uploader (0px dashed/bordered drop zone + list) -
    (define (carbon-file-uploader files-sig on-add)
      `(box (direction column gap 8)
         ,(pressable on-add
            (lambda (h a f)
              `(box (direction row align center justify center gap 8 height 48 padding (0 14)
                     radius 0.0
                     bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) (theme-token 'surface-alt)))
                     border-width 1.0 border-color ,(lambda () (theme-token 'accent)))
                 ,(ui-icon 14 16 (lambda () (theme-token 'accent)))
                 (text (font-size 13.0 weight 500 wrap none color ,(lambda () (theme-token 'accent)))
                       "Add files to upload"))))
         (box (direction column gap 4)
           ,(ui-for files-sig
              (lambda (fname) fname)
              (lambda (fn-sig)
                (let ((fname (untrack (lambda () (signal-get fn-sig)))))
                  `(box (direction row align center justify space-between height 32 padding (0 12)
                         radius 0.0 bg ,(lambda () (theme-token 'surface-alt))
                         border-width 1.0 border-color ,(lambda () (theme-token 'border)))
                     (text (font-size 12.0 font-family mono wrap none
                            color ,(lambda () (theme-token 'text)))
                           ,fname)
                     ,(ui-icon 23 14 (lambda () (theme-token 'success))))))))))

    ;; ---- Carbon Inline Loading & Circular Loading --------------------
    (define (carbon-inline-loading state-sig label)
      `(box (direction row align center gap 8)
         ,(ui-show (make-computed (lambda () (eq? (signal-get state-sig) 'active)))
            (lambda ()
              (ds-progress-ring 18 2.5 0.35
                                (lambda () (theme-token 'border))
                                (lambda () (theme-token 'accent)))))
         ,(ui-show (make-computed (lambda () (eq? (signal-get state-sig) 'finished)))
            (lambda () (ui-icon 23 16 (lambda () (theme-token 'success)))))
         ,(ui-show (make-computed (lambda () (eq? (signal-get state-sig) 'error)))
            (lambda () (ui-icon 22 16 (lambda () (theme-token 'danger)))))
         (text (font-size 12.0 wrap none color ,(lambda () (theme-token 'text-muted)))
               ,label)))

    (define (carbon-loading . opt-size)
      (let ((sz (if (pair? opt-size) (car opt-size) 36)))
        (ds-progress-ring sz 3.5 0.30
                          (lambda () (theme-token 'border))
                          (lambda () (theme-token 'accent)))))

    ;; ---- Carbon Link -------------------------------------------------
    (define (carbon-link label on-click)
      (pressable on-click
        (lambda (h a f)
          `(text (font-size 13.0 weight 500 wrap none
                  color ,(lambda ()
                           (if (signal-get h) (theme-token 'accent-hover) (theme-token 'info))))
                 ,label))))

    ;; ---- Carbon List (Ordered / Unordered) ---------------------------
    (define (carbon-list items . opt-ordered)
      (let ((ordered? (and (pair? opt-ordered) (car opt-ordered))))
        `(box (direction column gap 4)
           ,@(let loop ((r items) (i 1) (acc '()))
               (if (null? r)
                   (reverse acc)
                   (loop (cdr r) (+ i 1)
                         (cons
                           `(box (direction row align center gap 8)
                              (text (font-size 12.0 font-family mono wrap none
                                     color ,(lambda () (theme-token 'text-muted)))
                                    ,(if ordered? (string-append (number->string i) ".") "--"))
                              (text (font-size 13.0 color ,(lambda () (theme-token 'text))) ,(car r)))
                           acc)))))))

    ;; ---- Carbon Number Input (0px input + inline -/+ buttons) --------
    (define (carbon-number-input label value-sig min-v max-v step)
      `(box (direction column gap 4)
         (text (font-size 11.0 weight 500 wrap none color ,(lambda () (theme-token 'text-muted)))
               ,label)
         (box (direction row align center height 36 radius 0.0
               bg ,(lambda () (theme-token 'surface-alt))
               border-width 1.0 border-color ,(lambda () (theme-token 'border-strong)))
           (box (flex 1 padding (0 12))
             (text (font-size 13.0 font-family mono wrap none color ,(lambda () (theme-token 'text)))
                   ,(lambda () (number->string (signal-get value-sig)))))
           ,(pressable
              (lambda (_) (signal-set! value-sig (max min-v (- (signal-get value-sig) step))))
              (lambda (h a f)
                `(box (width 36 height 34 align center justify center radius 0.0
                       bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0))
                       border-width 1.0 border-color ,(lambda () (theme-token 'border)))
                   ,(ui-icon 6 13 (lambda () (theme-token 'text))))))
           ,(pressable
              (lambda (_) (signal-set! value-sig (min max-v (+ (signal-get value-sig) step))))
              (lambda (h a f)
                `(box (width 36 height 34 align center justify center radius 0.0
                       bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                   ,(ui-icon 7 13 (lambda () (theme-token 'text)))))))))

    ;; ---- Carbon Overflow Menu (0px sharp vertical actions) -----------
    (define (carbon-overflow-menu items)
      (ds-popover-wrap
        (lambda (toggle! open-sig)
          (pressable (lambda (_) (toggle!))
            (lambda (h a f)
              `(box (width 32 height 32 align center justify center radius 0.0
                     bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) (theme-token 'surface-alt)))
                     border-width 1.0 border-color ,(lambda () (theme-token 'border)))
                 ,(ui-icon 10 14 (lambda () (theme-token 'text)))))))
        (lambda (close!)
          `(box (direction column min-width 150 radius 0.0
                 bg ,(lambda () (theme-token 'surface-alt))
                 border-width 1.0 border-color ,(lambda () (theme-token 'border-strong)))
             ,@(map (lambda (item)
                      (pressable
                        (lambda (ev) ((cadr item) ev) (close!))
                        (lambda (h a f)
                          `(box (height 32 padding (0 12) justify center radius 0.0
                                 bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                             (text (font-size 12.0 wrap none color ,(lambda () (theme-token 'text)))
                                   ,(car item))))))
                    items)))))

    ;; ---- Carbon Popover & Tooltip (0px sharp, zero shadow) -----------
    (define (carbon-popover trigger-fn content-fn)
      (ds-popover-wrap trigger-fn
        (lambda (close!)
          `(box (direction column gap 6 padding 12 radius 0.0
                 bg ,(lambda () (theme-token 'surface-alt))
                 border-width 1.0 border-color ,(lambda () (theme-token 'border-strong)))
             ,(content-fn close!)))))

    (define (carbon-tooltip trigger-vnode tip-text)
      (ds-tooltip-wrap trigger-vnode tip-text
                       (lambda () (theme-token 'text))
                       (lambda () (theme-token 'bg))
                       0.0 'circular))

    ;; ---- Carbon Progress Bar (0px 4px track) -------------------------
    (define (carbon-progress-bar label fraction-or-sig)
      `(box (direction column gap 4)
         (box (direction row align center justify space-between)
           (text (font-size 12.0 weight 500 wrap none color ,(lambda () (theme-token 'text))) ,label)
           (text (font-size 11.0 font-family mono wrap none color ,(lambda () (theme-token 'text-muted)))
                 ,(lambda ()
                    (let ((v (if (or (signal? fraction-or-sig) (computed? fraction-or-sig))
                                 (signal-get fraction-or-sig) fraction-or-sig)))
                      (string-append (number->string (exact (round (* v 100)))) "%")))))
         (box (direction row height 4 radius 0.0 bg ,(lambda () (theme-token 'border)))
           (box (height 4 radius 0.0
                 flex ,(lambda ()
                         (let ((v (if (or (signal? fraction-or-sig) (computed? fraction-or-sig))
                                      (signal-get fraction-or-sig) fraction-or-sig)))
                           (max 0.01 (min 1.0 (inexact v)))))
                 bg ,(lambda () (theme-token 'accent))))
           (box (height 4
                 flex ,(lambda ()
                         (let ((v (if (or (signal? fraction-or-sig) (computed? fraction-or-sig))
                                      (signal-get fraction-or-sig) fraction-or-sig)))
                           (max 0.0 (- 1.0 (max 0.01 (min 1.0 (inexact v))))))))))))

    ;; ---- Carbon Search (0px sharp search input + clear) --------------
    (define (carbon-search value-sig placeholder)
      `(box (direction row align center gap 8 height 36 padding (0 10) radius 0.0
             bg ,(lambda () (theme-token 'surface-alt))
             border-width 1.0 border-color ,(lambda () (theme-token 'border-strong)))
         ,(ui-icon 9 14 (lambda () (theme-token 'text-muted)))
         (box (flex 1) ,(ui-text-input (ds-ensure-text-buffer value-sig) placeholder))
         ,(pressable (lambda (_) (signal-set! value-sig ""))
            (lambda (h a f)
              `(box (width 24 height 24 align center justify center radius 0.0
                     bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                 ,(ui-icon 8 12 (lambda () (theme-token 'text-muted))))))))

    ;; ---- Carbon Skeleton (0px flat placeholder) ----------------------
    (define (carbon-skeleton w h)
      `(box (width ,w height ,h radius 0.0 bg ,(lambda () (theme-token 'surface-hover)))))

    ;; ---- Carbon Slider (0px track + numeric readout) -----------------
    (define (carbon-slider label value-sig min-v max-v)
      `(box (direction column gap 4)
         (box (direction row align center justify space-between)
           (text (font-size 12.0 weight 500 wrap none color ,(lambda () (theme-token 'text))) ,label)
           (text (font-size 12.0 font-family mono wrap none color ,(lambda () (theme-token 'text)))
                 ,(lambda () (number->string (exact (round (signal-get value-sig)))))))
         ,(ui-slider value-sig min-v max-v)))

    ;; ---- Carbon Structured List (Bordered 0px key-value table) -------
    (define (carbon-structured-list headers rows)
      `(box (direction column radius 0.0
             bg ,(lambda () (theme-token 'surface))
             border-width 1.0 border-color ,(lambda () (theme-token 'border)))
         (box (direction row align center height 32 padding (0 12) gap 8
               bg ,(lambda () (theme-token 'surface-alt))
               border-width 1.0 border-color ,(lambda () (theme-token 'border-strong)))
           ,@(map (lambda (h)
                    `(box (flex 1)
                       (text (font-size 11.0 weight 600 wrap none color ,(lambda () (theme-token 'text)))
                             ,h)))
                  headers))
         ,@(map (lambda (row)
                  `(box (direction row align center height 32 padding (0 12) gap 8
                         border-width 1.0 border-color ,(lambda () (theme-token 'border)))
                     ,@(map (lambda (cell)
                              `(box (flex 1)
                                 (text (font-size 12.0 wrap none color ,(lambda () (theme-token 'text-muted)))
                                       ,cell)))
                            row)))
                rows)))

    ;; ---- Carbon Text Area (0px sharp) --------------------------------
    (define (carbon-text-area label value-sig placeholder . opt-h)
      (let ((h (if (pair? opt-h) (car opt-h) 72)))
        `(box (direction column gap 4)
           (text (font-size 11.0 weight 500 wrap none color ,(lambda () (theme-token 'text-muted)))
                 ,label)
           (box (height ,h clip #t radius 0.0
                 bg ,(lambda () (theme-token 'surface-alt))
                 border-width 1.0 border-color ,(lambda () (theme-token 'border-strong)))
             ,(ui-text-area (ds-ensure-text-buffer value-sig) placeholder h)))))

    ;; ---- Carbon Tree View (0px sharp enterprise hierarchy) -----------
    (define (carbon-tree-view nodes active-sig)
      (define (render-node n depth)
        (let ((id (car n)) (lbl (cadr n))
              (children (if (pair? (cddr n)) (caddr n) '())))
          (if (null? children)
              (pressable (lambda (_) (signal-set! active-sig id))
                (lambda (h a f)
                  (let ((act? (lambda () (equal? (signal-get active-sig) id))))
                    `(box (direction row align center gap 6 height 28
                           padding (0 8 0 ,(+ 12 (* depth 16))) radius 0.0
                           bg ,(lambda ()
                                 (cond ((act?) (theme-token 'surface-active))
                                       ((signal-get h) (theme-token 'surface-hover))
                                       (else 0))))
                       ,(ui-icon 13 12 (lambda () (theme-token 'text-muted)))
                       (text (font-size 12.0 weight ,(lambda () (if (act?) 600 400)) wrap none
                              color ,(lambda () (theme-token 'text)))
                             ,lbl)))))
              (disclosure #t
                (lambda (open-sig toggle!)
                  `(box (direction column)
                     ,(pressable (lambda (_) (toggle!) (signal-set! active-sig id))
                        (lambda (h a f)
                          `(box (direction row align center gap 6 height 28
                                 padding (0 8 0 ,(+ 8 (* depth 16))) radius 0.0
                                 bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                             ,(ui-icon (lambda () (if (signal-get open-sig) 3 1))
                                       11 (lambda () (theme-token 'text)))
                             (text (font-size 12.0 weight 600 wrap none
                                    color ,(lambda () (theme-token 'text)))
                                   ,lbl))))
                     ,(ui-show open-sig
                        (lambda ()
                          `(box (direction column)
                             ,@(map (lambda (c) (render-node c (+ depth 1))) children))))))))))
      `(box (direction column)
         ,@(map (lambda (n) (render-node n 0)) nodes)))

    ;; ---- Carbon Advanced Data Table (Multi-select + Batch Action Bar) -
    (define (carbon-data-table-advanced headers rows selected-rows-sig on-batch-action)
      (define (toggle-row! idx)
        (let ((cur (signal-get selected-rows-sig)))
          (if (memv idx cur)
              (signal-set! selected-rows-sig
                           (let loop ((r cur) (acc '()))
                             (cond ((null? r) (reverse acc))
                                   ((= (car r) idx) (loop (cdr r) acc))
                                   (else (loop (cdr r) (cons (car r) acc))))))
              (signal-set! selected-rows-sig (cons idx cur)))))
      `(box (direction column radius 0.0
             bg ,(lambda () (theme-token 'surface))
             border-width 1.0 border-color ,(lambda () (theme-token 'border)))
         ;; Batch action bar appears when >= 1 row selected
         ,(ui-show (make-computed (lambda () (pair? (signal-get selected-rows-sig))))
            (lambda ()
              `(box (direction row align center justify space-between height 36 padding (0 12)
                     radius 0.0 bg ,(lambda () (theme-token 'accent)))
                 (text (font-size 12.0 weight 600 wrap none color #xFFFFFFFF)
                       ,(lambda ()
                          (let ((n (length (signal-get selected-rows-sig)))) (string-append (number->string n) (if (= n 1) " item selected" " items selected")))))
                 (box (direction row align center gap 8)
                   ,(pressable (lambda (_) (if on-batch-action (on-batch-action (signal-get selected-rows-sig))))
                      (lambda (h a f)
                        `(box (height 26 padding (0 10) align center justify center radius 0.0
                               bg ,(lambda () (if (signal-get h) (theme-token 'accent-hover) 0)))
                           (text (font-size 12.0 weight 600 wrap none color #xFFFFFFFF) "Export"))))
                   ,(pressable (lambda (_) (signal-set! selected-rows-sig '()))
                      (lambda (h a f)
                        `(box (height 26 padding (0 10) align center justify center radius 0.0
                               bg ,(lambda () (if (signal-get h) (theme-token 'accent-hover) 0)))
                           (text (font-size 12.0 wrap none color #xFFFFFFFF) "Cancel"))))))))
         (box (direction row align center height 34 padding (0 12) gap 8
               bg ,(lambda () (theme-token 'surface-alt))
               border-width 1.0 border-color ,(lambda () (theme-token 'border-strong)))
           (box (width 18))
           ,@(map (lambda (h)
                    `(box (flex 1)
                       (text (font-size 12.0 weight 600 wrap none color ,(lambda () (theme-token 'text)))
                             ,h)))
                  headers))
         ,@(let loop ((r rows) (i 0) (acc '()))
             (if (null? r)
                 (reverse acc)
                 (let ((cells (car r)))
                   (loop (cdr r) (+ i 1)
                         (cons
                           (pressable (lambda (_) (toggle-row! i))
                             (lambda (h a f)
                               (let ((sel? (lambda () (and (memv i (signal-get selected-rows-sig)) #t))))
                                 `(box (direction row align center height 32 padding (0 12) gap 8
                                        bg ,(lambda ()
                                              (cond ((sel?) (theme-token 'surface-active))
                                                    ((signal-get h) (theme-token 'surface-hover))
                                                    (else 0)))
                                        border-width 1.0 border-color ,(lambda () (theme-token 'border)))
                                    (box (width 14 height 14 radius 0.0 align center justify center
                                          bg ,(lambda () (if (sel?) (theme-token 'text) 0))
                                          border-width 1.0 border-color ,(lambda () (theme-token 'text)))
                                      ,(ui-show (make-computed sel?)
                                         (lambda () (ui-icon 5 10 (lambda () (theme-token 'bg))))))
                                    ,@(map (lambda (cell)
                                             `(box (flex 1)
                                                (text (font-size 12.0 wrap none
                                                       color ,(lambda () (theme-token 'text)))
                                                      ,cell)))
                                           cells)))))
                           acc)))))))
))
