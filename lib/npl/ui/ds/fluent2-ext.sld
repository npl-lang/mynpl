; (npl ui ds fluent2-ext) — Exhaustive Microsoft Fluent 2 Component Extensions
; Covers official Fluent 2 Type Ramp (Caption2..Display), Accordion, Avatar &
; Avatar Group, Breadcrumb, Combobox, DataGrid (sortable + multi-select),
; Divider, Drawer, Field, Link, Menu, Popover, Radio Group, Rating, SearchBox,
; Skeleton, SpinButton, Spinner, Tag & TagGroup, Textarea, Toast, Tooltip, Tree.
(define-library (npl ui ds fluent2-ext)
  (export fluent-text fluent-accordion fluent-avatar fluent-avatar-group
          fluent-breadcrumb fluent-combobox fluent-data-grid fluent-divider
          fluent-drawer fluent-field fluent-link fluent-menu fluent-popover
          fluent-radio-group fluent-rating fluent-searchbox fluent-skeleton
          fluent-spin-button fluent-spinner fluent-tag fluent-tag-group
          fluent-textarea fluent-toast fluent-tooltip fluent-tree)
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
          (npl ui path)
          (npl ui text-edit)
          (npl ui primitives)
          (npl ui components)
          (npl ui ds shared))
  (begin
    ;; ---- Fluent 2 Official 10-Step Type Ramp -------------------------
    (define (fluent-text role content . opt-color)
      (let* ((spec
              (case role
                ((caption2)    '(10.0 400))
                ((caption1)    '(12.0 400))
                ((body1)       '(14.0 400))
                ((body1-strong)'(14.0 600))
                ((body2)       '(16.0 400))
                ((subtitle2)   '(16.0 600))
                ((subtitle1)   '(20.0 600))
                ((title3)      '(24.0 600))
                ((title2)      '(28.0 600))
                ((title1)      '(32.0 600))
                ((large-title) '(40.0 600))
                ((display)     '(68.0 600))
                (else          '(14.0 400))))
             (col (if (pair? opt-color)
                      (car opt-color)
                      (lambda () (theme-token 'text)))))
        `(text (font-size ,(car spec) weight ,(cadr spec) color ,col) ,content)))

    ;; ---- Fluent 2 Accordion ------------------------------------------
    (define (fluent-accordion items)
      `(box (direction column gap 4)
         ,@(map (lambda (item)
                  (let ((title (car item))
                        (body (cadr item))
                        (init-open (if (pair? (cddr item)) (caddr item) #f)))
                    (disclosure init-open
                      (lambda (open-sig toggle!)
                        `(box (direction column radius 4.0
                               bg ,(lambda () (theme-token 'surface))
                               border-width 1.0 border-color ,(lambda () (theme-token 'border-subtle)))
                           ,(pressable (lambda (_) (toggle!))
                              (lambda (h a f)
                                `(box (direction row align center gap 8 height 36 padding (0 12)
                                       bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                                   ,(ui-icon (lambda () (if (signal-get open-sig) 3 1))
                                             12 (lambda () (theme-token 'text-muted)))
                                   (text (font-size 13.0 weight 600 wrap none
                                          color ,(lambda () (theme-token 'text)))
                                         ,title))))
                           ,(ui-show open-sig
                              (lambda ()
                                `(box (padding (0 12 12 32))
                                   ,body))))))))
                items)))

    ;; ---- Fluent 2 Avatar & AvatarGroup -------------------------------
    (define (fluent-avatar initials . opts)
      (let* ((sz (if (pair? opts) (car opts) 32))
             (presence (if (and (pair? opts) (pair? (cdr opts))) (cadr opts) #f))
             (custom-bg (if (and (pair? opts) (pair? (cdr opts)) (pair? (cddr opts))) (caddr opts) #f)))
        `(box (width ,sz height ,sz)
           (box (width ,sz height ,sz radius ,(/ sz 2.0) align center justify center
                 bg ,(if custom-bg custom-bg (lambda () (theme-token 'accent)))
                 border-width 1.0 border-color ,(lambda () (theme-token 'surface)))
             (text (font-size ,(max 10.0 (* sz 0.38)) weight 600 wrap none
                    color #xFFFFFFFF)
                   ,initials))
           ,@(if presence
                 (list `(box (position absolute x ,(- sz 9) y ,(- sz 9)
                              width 10 height 10 radius 5.0
                              bg ,(lambda ()
                                    (case presence
                                      ((available) (theme-token 'success))
                                      ((busy) (theme-token 'danger))
                                      ((away) (theme-token 'warning))
                                      (else (theme-token 'text-muted))))
                              border-width 1.5 border-color ,(lambda () (theme-token 'bg)))))
                 '()))))

    (define (fluent-avatar-group initials-list . opt-size)
      (let ((sz (if (pair? opt-size) (car opt-size) 28))
            (palette '(#x0F6CBDFF #x5C2D91FF #x038387FF #xCA5010FF)))
        `(box (direction row align center gap 4)
           ,@(let loop ((xs initials-list) (i 0) (acc '()))
               (if (null? xs)
                   (reverse acc)
                   (loop (cdr xs) (+ i 1)
                         (cons (fluent-avatar (car xs) sz #f (list-ref palette (modulo i (length palette))))
                               acc)))))))

    ;; ---- Fluent 2 Breadcrumb -----------------------------------------
    (define (fluent-breadcrumb items)
      `(box (direction row align center gap 4)
         ,@(let loop ((rest items) (acc '()))
             (if (null? rest)
                 (reverse acc)
                 (let* ((it (car rest))
                        (last? (null? (cdr rest)))
                        (lbl (if (pair? it) (car it) it))
                        (cb (if (and (pair? it) (pair? (cdr it))) (cadr it) #f))
                        (node
                         (if (and cb (not last?))
                             (pressable cb
                               (lambda (h a f)
                                 `(box (padding (3 6) radius 4.0
                                        bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                                    (text (font-size 12.0 weight 400 wrap none
                                           color ,(lambda () (theme-token 'text-muted)))
                                          ,lbl))))
                             `(text (font-size 12.0 weight ,(if last? 600 400) wrap none
                                     color ,(lambda ()
                                              (if last? (theme-token 'text) (theme-token 'text-muted))))
                                    ,lbl))))
                   (loop (cdr rest)
                         (if last?
                             (cons node acc)
                             (cons (ui-icon 1 12 (lambda () (theme-token 'text-muted)))
                                   (cons node acc)))))))))

    ;; ---- Fluent 2 Combobox (Filterable input + dropdown list) --------
    (define (fluent-combobox options selected-sig placeholder)
      (let ((query-sig (make-signal "")))
        (disclosure #f
          (lambda (open-sig toggle!)
            `(box (direction column gap 4)
               (box (direction column radius 4.0 clip #t
                     bg ,(lambda () (theme-token 'surface-alt))
                     border-width 1.0 border-color ,(lambda () (theme-token 'border)))
                 (box (direction row align center height 32 padding (0 6 0 4))
                   (box (flex 1)
                     ,(ui-text-input (ds-ensure-text-buffer query-sig) placeholder #t))
                   ,(pressable (lambda (_) (toggle!))
                      (lambda (h a f)
                        `(box (width 24 height 24 align center justify center radius 4.0
                               bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                           ,(ui-icon (lambda () (if (signal-get open-sig) 2 3))
                                     12 (lambda () (theme-token 'text-muted)))))))
                 (box (height 2 bg ,(lambda () (theme-token 'border)))))
               ,(ui-show open-sig
                  (lambda ()
                    `(box (direction column padding 4 radius 4.0
                           bg ,(lambda () (theme-token 'surface-elevated))
                           border-width 1.0 border-color ,(lambda () (theme-token 'border))
                           shadow-color #x00000055 shadow-blur 12.0 shadow-oy 4.0)
                       ,@(let ((q (signal-get query-sig)))
                           (let ((filtered
                                  (let loop ((r options) (acc '()))
                                    (if (null? r)
                                        (reverse acc)
                                        (if (ds-string-contains-ci? (car r) q)
                                            (loop (cdr r) (cons (car r) acc))
                                            (loop (cdr r) acc))))))
                             (if (null? filtered)
                                 (list `(box (padding (6 8))
                                          (text (font-size 12.0 color ,(lambda () (theme-token 'text-muted)))
                                                "No matching options")))
                                 (map (lambda (opt)
                                        (pressable
                                          (lambda (_)
                                            (signal-set! selected-sig opt)
                                            (signal-set! query-sig opt)
                                            (signal-set! open-sig #f))
                                          (lambda (h a f)
                                            `(box (direction row align center justify space-between
                                                   height 30 padding (0 8) radius 4.0
                                                   bg ,(lambda ()
                                                         (if (signal-get h) (theme-token 'surface-hover) 0)))
                                               (text (font-size 13.0 wrap none
                                                      color ,(lambda () (theme-token 'text)))
                                                     ,opt)
                                               ,(ui-show (make-computed
                                                           (lambda () (equal? (signal-get selected-sig) opt)))
                                                  (lambda ()
                                                    (ui-icon 5 12 (lambda () (theme-token 'brand-fg)))))))))
                                      filtered))))))))))))

    ;; ---- Fluent 2 DataGrid (Sortable columns + Row selection) --------
    (define (fluent-data-grid headers rows sort-col-sig sort-asc-sig selected-rows-sig)
      (define (toggle-row! idx)
        (let ((cur (signal-get selected-rows-sig)))
          (if (memv idx cur)
              (signal-set! selected-rows-sig
                           (let loop ((r cur) (acc '()))
                             (cond ((null? r) (reverse acc))
                                   ((= (car r) idx) (loop (cdr r) acc))
                                   (else (loop (cdr r) (cons (car r) acc))))))
              (signal-set! selected-rows-sig (cons idx cur)))))
      (define (sort-rows col asc?)
        (let ((indexed
               (let loop ((r rows) (i 0) (acc '()))
                 (if (null? r) (reverse acc) (loop (cdr r) (+ i 1) (cons (cons i (car r)) acc))))))
          ;; Simple insertion sort on column string
          (let loop ((rem indexed) (sorted '()))
            (if (null? rem)
                sorted
                (let* ((item (car rem))
                       (key (list-ref (cdr item) col)))
                  (let ins ((s sorted))
                    (if (null? s)
                        (loop (cdr rem) (list item))
                        (let ((skey (list-ref (cdar s) col)))
                          (if (if asc? (string<=? key skey) (string>=? key skey))
                              (loop (cdr rem) (cons item s))
                              (loop (cdr rem)
                                    (let rebuild ((p sorted) (acc '()))
                                      (if (null? p)
                                          (reverse (cons item acc))
                                          (let ((pk (list-ref (cdar p) col)))
                                            (if (if asc? (string<=? key pk) (string>=? key pk))
                                                (append (reverse acc) (cons item p))
                                                (rebuild (cdr p) (cons (car p) acc))))))))))))))))
      `(box (direction column radius 4.0
             bg ,(lambda () (theme-token 'surface))
             border-width 1.0 border-color ,(lambda () (theme-token 'border-subtle)))
         ;; Header row
         (box (direction row align center height 34 padding (0 12) gap 10
               bg ,(lambda () (theme-token 'surface-alt))
               border-width 1.0 border-color ,(lambda () (theme-token 'border-subtle)))
           (box (width 16 height 16 flex-shrink 0))
           ,@(let loop ((hs headers) (ci 0) (acc '()))
               (if (null? hs)
                   (reverse acc)
                   (let ((hdr (car hs)))
                     (loop (cdr hs) (+ ci 1)
                           (cons
                             `(box (flex 1 direction row align center justify start)
                                ,(pressable
                                   (lambda (_)
                                     (if (= (signal-get sort-col-sig) ci)
                                         (signal-set! sort-asc-sig (not (signal-get sort-asc-sig)))
                                         (begin
                                           (signal-set! sort-col-sig ci)
                                           (signal-set! sort-asc-sig #t))))
                                   (lambda (h a f)
                                     `(box (direction row align center gap 4 padding (2 4) radius 4.0
                                            bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                                        (text (font-size 12.0 weight 600 wrap none
                                               color ,(lambda () (theme-token 'text)))
                                              ,hdr)
                                        ,(ui-show (make-computed (lambda () (= (signal-get sort-col-sig) ci)))
                                           (lambda ()
                                             (ui-icon (lambda () (if (signal-get sort-asc-sig) 2 3))
                                                      11 (lambda () (theme-token 'brand-fg)))))))))
                             acc))))))
         ;; Data rows (reactive to sort-col-sig & sort-asc-sig via keyed list)
         ,@(map (lambda (entry)
                  (let ((orig-idx (car entry))
                        (cells (cdr entry)))
                    (pressable
                      (lambda (_) (toggle-row! orig-idx))
                      (lambda (h a f)
                        (let ((sel? (lambda () (and (memv orig-idx (signal-get selected-rows-sig)) #t))))
                          `(box (direction row align center height 32 padding (0 12) gap 10
                                 bg ,(lambda ()
                                       (cond
                                         ((sel?) (theme-token 'brand-tint))
                                         ((signal-get h) (theme-token 'surface-hover))
                                         (else 0)))
                                 border-width 1.0 border-color ,(lambda () (theme-token 'border-subtle)))
                             (box (width 16 height 16 flex-shrink 0 radius 2.0 align center justify center
                                   bg ,(lambda () (if (sel?) (theme-token 'accent) 0))
                                   border-width 1.0
                                   border-color ,(lambda ()
                                                   (if (sel?) (theme-token 'accent) (theme-token 'border))))
                               ,(ui-show (make-computed sel?)
                                  (lambda () (ui-icon 5 11 (lambda () #xFFFFFFFF)))))
                             ,@(map (lambda (cell)
                                      `(box (flex 1 direction row align center justify start)
                                         (text (font-size 12.0 wrap none
                                                color ,(lambda () (theme-token 'text)))
                                               ,cell)))
                                    cells)))))))
                (sort-rows (signal-get sort-col-sig) (signal-get sort-asc-sig)))))

    ;; ---- Fluent 2 Divider (with optional centered label) -------------
    (define (fluent-divider . opt-label)
      (if (pair? opt-label)
          `(box (direction row align center gap 10 padding (2 0))
             (box (flex 1 height 1 bg ,(lambda () (theme-token 'border))))
             (text (font-size 11.0 weight 500 wrap none color ,(lambda () (theme-token 'text-muted))) ,(car opt-label))
             (box (flex 1 height 1 bg ,(lambda () (theme-token 'border)))))
          `(box (height 1 bg ,(lambda () (theme-token 'border))))))

    ;; ---- Fluent 2 Drawer (Overlay right/left panel) ------------------
    (define (fluent-drawer open-sig title edge . body)
      (ds-drawer-overlay open-sig edge
        (lambda ()
          `(box (direction column gap 12 width 320 padding 20
                 bg ,(lambda () (theme-token 'surface-elevated))
                 border-width 1.0 border-color ,(lambda () (theme-token 'border))
                 shadow-color #x00000077 shadow-blur 24.0)
             (box (direction row align center justify space-between)
               (text (font-size 18.0 weight 600 wrap none
                      color ,(lambda () (theme-token 'text)))
                     ,title)
               ,(pressable (lambda (_) (signal-set! open-sig #f))
                  (lambda (h a f)
                    `(box (width 28 height 28 radius 4.0 align center justify center
                           bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                       ,(ui-icon 8 14 (lambda () (theme-token 'text-muted)))))))
             ,@body))))

    ;; ---- Fluent 2 Field (Label + Control + Validation/Hint) ----------
    (define (fluent-field label control-vnode . opts)
      (let* ((hint (if (pair? opts) (car opts) #f))
             (state (if (and (pair? opts) (pair? (cdr opts))) (cadr opts) 'none)))
        `(box (direction column gap 4)
           (text (font-size 12.0 weight 600 wrap none
                  color ,(lambda () (theme-token 'text)))
                 ,label)
           ,control-vnode
           ,@(if hint
                 (list `(box (direction row align center gap 4)
                          ,@(if (eq? state 'error)
                                (list (ui-icon 22 12 (lambda () (theme-token 'danger))))
                                '())
                          (text (font-size 11.0
                                 color ,(lambda ()
                                          (case state
                                            ((error) (theme-token 'danger))
                                            ((success) (theme-token 'success))
                                            ((warning) (theme-token 'warning))
                                            (else (theme-token 'text-muted)))))
                                ,hint)))
                 '()))))

    ;; ---- Fluent 2 Link -----------------------------------------------
    (define (fluent-link label on-click)
      (pressable on-click
        (lambda (h a f)
          `(box (direction column gap 1 align start)
             (text (font-size 13.0 weight 500 wrap none
                    color ,(lambda ()
                             (if (signal-get h)
                                 (theme-token 'accent-hover)
                                 (theme-token 'brand-fg))))
                   ,label)
             (box (height 1 width 64
                   bg ,(lambda () (if (signal-get h) (theme-token 'brand-fg) 0))))))))

    ;; ---- Fluent 2 Menu -----------------------------------------------
    (define (fluent-menu items . opt-close)
      (let ((close! (if (pair? opt-close) (car opt-close) #f)))
        `(box (direction column padding 4 min-width 170 radius 4.0
               bg ,(lambda () (theme-token 'surface-elevated))
               border-width 1.0 border-color ,(lambda () (theme-token 'border))
               shadow-color #x00000055 shadow-blur 12.0 shadow-oy 4.0)
           ,@(map (lambda (item)
                    (let ((lbl (car item))
                          (cb (cadr item))
                          (ico (if (pair? (cddr item)) (caddr item) #f)))
                      (pressable
                        (lambda (ev) (if cb (cb ev)) (if close! (close!)))
                        (lambda (h a f)
                          `(box (direction row align center gap 8 height 30 padding (0 8) radius 4.0
                                 bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                             ,@(if ico (list (ui-icon ico 14 (lambda () (theme-token 'text-muted)))) '())
                             (text (font-size 13.0 wrap none color ,(lambda () (theme-token 'text)))
                                   ,lbl))))))
                  items))))

    ;; ---- Fluent 2 Popover --------------------------------------------
    (define (fluent-popover trigger-fn content-fn)
      (ds-popover-wrap trigger-fn
        (lambda (close!)
          `(box (direction column gap 8 padding 14 radius 8.0
                 bg ,(lambda () (theme-token 'surface-elevated))
                 border-width 1.0 border-color ,(lambda () (theme-token 'border))
                 shadow-color #x00000055 shadow-blur 14.0 shadow-oy 4.0)
             ,(content-fn close!)))))

    ;; ---- Fluent 2 Radio Group ----------------------------------------
    (define (fluent-radio-group items active-sig)
      (ds-radio-list items active-sig
             (lambda (val label selected? h f)
               `(box (direction row align center gap 8 padding (3 4) radius 4.0
                      bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                  (box (width 16 height 16 radius 8.0 align center justify center
                        border-width 1.5
                        border-color ,(lambda ()
                                        (if (selected?)
                                            (theme-token 'brand-fg)
                                            (theme-token 'border))))
                    ,(ui-show (make-computed selected?)
                       (lambda ()
                         `(box (width 8 height 8 radius 4.0
                                bg ,(lambda () (theme-token 'brand-fg)))))))
                  (text (font-size 13.0 wrap none color ,(lambda () (theme-token 'text)))
                        ,label)))))

    ;; ---- Fluent 2 Rating (1..5 interactive vector 5-point stars) -----
    (define (fluent-star-path cx cy r-out r-in)
      (let ((p (make-path))
            (pi 3.141592653589793))
        (let loop ((k 0))
          (if (< k 10)
              (let* ((ang (+ (- (* pi 0.5)) (* k (/ pi 5.0))))
                     (r (if (= (modulo k 2) 0) r-out r-in))
                     (px (+ cx (* r (cos ang))))
                     (py (+ cy (* r (sin ang)))))
                (if (= k 0)
                    (path-move-to! p px py)
                    (path-line-to! p px py))
                (loop (+ k 1)))))
        (path-close! p)
        p))

    (define (fluent-rating value-sig . opt-max)
      (let ((max-n (if (pair? opt-max) (car opt-max) 5))
            (star-p (fluent-star-path 10.0 10.5 8.5 3.6)))
        `(box (direction row align center gap 4)
           ,@(let loop ((i 1) (acc '()))
               (if (> i max-n)
                   (reverse acc)
                   (loop (+ i 1)
                         (cons
                           (pressable
                             (lambda (_) (signal-set! value-sig i))
                             (lambda (h a f)
                               `(box (width 22 height 22 radius 4.0 align center justify center
                                      bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                                  ,(canvas 20 20
                                     (lambda (p w h)
                                       (if (<= i (signal-get value-sig))
                                           (painter-path! p star-p #xF2C811FF 0.0 #t)
                                           (painter-path! p star-p (theme-token 'border) 1.3 #f)))))))
                           acc))))
           (box (padding (0 0 0 4))
             (text (font-size 12.0 font-family mono wrap none
                    color ,(lambda () (theme-token 'text-muted)))
                   ,(lambda ()
                      (string-append (number->string (signal-get value-sig))
                                     "/" (number->string max-n))))))))

    ;; ---- Fluent 2 SearchBox (with search icon & clear button) --------
    (define (fluent-searchbox value-sig placeholder)
      `(box (direction column radius 4.0 clip #t
             bg ,(lambda () (theme-token 'surface-alt))
             border-width 1.0 border-color ,(lambda () (theme-token 'border)))
         (box (direction row align center gap 6 height 32 padding (0 8))
           ,(ui-icon 9 14 (lambda () (theme-token 'text-muted)))
           (box (flex 1)
             ,(ui-text-input (ds-ensure-text-buffer value-sig) placeholder #t))
           ,(pressable (lambda (_) (signal-set! value-sig ""))
              (lambda (h a f)
                `(box (width 20 height 20 radius 4.0 align center justify center
                       bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                   ,(ui-icon 8 11 (lambda () (theme-token 'text-muted)))))))
         (box (height 2 bg ,(lambda () (theme-token 'brand-fg))))))

    ;; ---- Fluent 2 Skeleton (Loading placeholder bar/circle) ----------
    (define (fluent-skeleton w h . opt-radius)
      (let ((rad (if (pair? opt-radius) (car opt-radius) 4.0)))
        `(box (width ,w height ,h radius ,rad
               bg ,(lambda () (theme-token 'surface-hover))))))

    ;; ---- Fluent 2 SpinButton (Numeric +/- stepper) -------------------
    (define (fluent-spin-button value-sig min-v max-v step)
      `(box (direction row align center height 32 radius 4.0
             bg ,(lambda () (theme-token 'surface))
             border-width 1.0 border-color ,(lambda () (theme-token 'border)))
         (box (flex 1 padding (0 10))
           (text (font-size 13.0 font-family mono wrap none
                  color ,(lambda () (theme-token 'text)))
                 ,(lambda () (number->string (signal-get value-sig)))))
         (box (direction column width 24 height 30
               border-width 1.0 border-color ,(lambda () (theme-token 'border-subtle)))
           ,(pressable
              (lambda (_) (signal-set! value-sig (min max-v (+ (signal-get value-sig) step))))
              (lambda (h a f)
                `(box (flex 1 align center justify center
                       bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                   ,(ui-icon 2 10 (lambda () (theme-token 'text-muted))))))
           ,(pressable
              (lambda (_) (signal-set! value-sig (max min-v (- (signal-get value-sig) step))))
              (lambda (h a f)
                `(box (flex 1 align center justify center
                       bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                   ,(ui-icon 3 10 (lambda () (theme-token 'text-muted)))))))))

    ;; ---- Fluent 2 Spinner (Circular ring + optional label) -----------
    (define (fluent-spinner . opts)
      (let* ((label (if (pair? opts) (car opts) #f))
             (sz (if (and (pair? opts) (pair? (cdr opts))) (cadr opts) 24)))
        `(box (direction row align center gap 8)
           ,(ds-progress-ring sz 2.5 0.35
                              (lambda () (theme-token 'brand-tint))
                              (lambda () (theme-token 'brand-fg)))
           ,@(if label
                 (list `(text (font-size 12.0 wrap none color ,(lambda () (theme-token 'text-muted)))
                              ,label))
                 '()))))

    ;; ---- Fluent 2 Tag & TagGroup (Dismissible pills) -----------------
    (define (fluent-tag label . opt-on-dismiss)
      (let ((on-dismiss (if (pair? opt-on-dismiss) (car opt-on-dismiss) #f)))
        `(box (direction row align center gap 6 height 24 padding (0 8) radius 4.0
               bg ,(lambda () (theme-token 'surface-alt))
               border-width 1.0 border-color ,(lambda () (theme-token 'border)))
           (text (font-size 12.0 weight 500 wrap none
                  color ,(lambda () (theme-token 'text)))
                 ,label)
           ,@(if on-dismiss
                 (list (pressable on-dismiss
                         (lambda (h a f)
                           `(box (width 16 height 16 radius 2.0 align center justify center
                                  bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                              ,(ui-icon 8 10 (lambda () (theme-token 'text-muted)))))))
                 '()))))

    (define (fluent-tag-group . tags)
      `(box (direction row flex-wrap #t align center gap 6)
         ,@tags))

    ;; ---- Fluent 2 Textarea -------------------------------------------
    (define (fluent-textarea value-sig placeholder . opt-height)
      (let ((h (if (pair? opt-height) (car opt-height) 84)))
        `(box (direction column height ,h clip #t radius 4.0
               bg ,(lambda () (theme-token 'surface-alt))
               border-width 1.0 border-color ,(lambda () (theme-token 'border)))
           (box (flex 1)
             ,(ui-text-area (ds-ensure-text-buffer value-sig) placeholder (- h 2) #f #t))
           (box (height 2 bg ,(lambda () (theme-token 'border)))))))

    ;; ---- Fluent 2 Toast ----------------------------------------------
    (define (fluent-toast title body tone . opt-dismiss)
      (let ((ico (case tone ((success) 23) ((warning) 21) ((danger) 22) (else 20)))
            (col (case tone
                   ((success) (lambda () (theme-token 'success)))
                   ((warning) (lambda () (theme-token 'warning)))
                   ((danger) (lambda () (theme-token 'danger)))
                   (else (lambda () (theme-token 'brand-fg))))))
        `(box (direction row align center justify space-between gap 10 padding (10 14)
               radius 8.0
               bg ,(lambda () (theme-token 'surface-elevated))
               border-width 1.0 border-color ,(lambda () (theme-token 'border))
               shadow-color #x00000055 shadow-blur 14.0 shadow-oy 4.0)
           (box (direction row align center gap 10 flex 1)
             ,(ui-icon ico 16 col)
             (box (direction column gap 2 flex 1)
               (text (font-size 13.0 weight 600 wrap none color ,(lambda () (theme-token 'text))) ,title)
               (text (font-size 12.0 color ,(lambda () (theme-token 'text-muted))) ,body)))
           ,@(if (pair? opt-dismiss)
                 (list (pressable (car opt-dismiss)
                         (lambda (h a f)
                           `(box (width 24 height 24 radius 4.0 align center justify center
                                  bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                              ,(ui-icon 8 12 (lambda () (theme-token 'text-muted)))))))
                 '()))))

    ;; ---- Fluent 2 Tooltip --------------------------------------------
    (define (fluent-tooltip trigger-vnode tip-text)
      (ds-tooltip-wrap trigger-vnode tip-text
                       (lambda () (theme-token 'surface-elevated))
                       (lambda () (theme-token 'text))
                       4.0 'circular))

    ;; ---- Fluent 2 Tree (Hierarchical expandable tree) ----------------
    (define (fluent-tree nodes selected-sig)
      (define (render-node n depth)
        (let ((id (car n))
              (lbl (cadr n))
              (children (if (pair? (cddr n)) (caddr n) '())))
          (if (null? children)
              (pressable (lambda (_) (signal-set! selected-sig id))
                (lambda (h a f)
                  (let ((act? (lambda () (equal? (signal-get selected-sig) id))))
                    `(box (direction row align center gap 6 height 28
                           padding (0 8 0 ,(+ 12 (* depth 16))) radius 4.0
                           bg ,(lambda ()
                                 (cond
                                   ((act?) (theme-token 'brand-tint))
                                   ((signal-get h) (theme-token 'surface-hover))
                                   (else 0))))
                       ,(ui-icon 13 13 (lambda () (theme-token 'text-muted)))
                       (text (font-size 12.0 weight ,(lambda () (if (act?) 600 400)) wrap none
                              color ,(lambda () (theme-token 'text)))
                             ,lbl)))))
              (disclosure #t
                (lambda (open-sig toggle!)
                  `(box (direction column gap 2)
                     ,(pressable
                        (lambda (_) (toggle!) (signal-set! selected-sig id))
                        (lambda (h a f)
                          `(box (direction row align center gap 6 height 28
                                 padding (0 8 0 ,(+ 8 (* depth 16))) radius 4.0
                                 bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                             ,(ui-icon (lambda () (if (signal-get open-sig) 3 1))
                                       11 (lambda () (theme-token 'text-muted)))
                             ,(ui-icon (lambda () (if (signal-get open-sig) 12 11))
                                       13 (lambda () (theme-token 'brand-fg)))
                             (text (font-size 12.0 weight 600 wrap none
                                    color ,(lambda () (theme-token 'text)))
                                   ,lbl))))
                     ,(ui-show open-sig
                        (lambda ()
                          `(box (direction column gap 2)
                             ,@(map (lambda (c) (render-node c (+ depth 1))) children))))))))))
      `(box (direction column gap 2 padding 6 radius 6.0
             bg ,(lambda () (theme-token 'surface-alt))
             border-width 1.0 border-color ,(lambda () (theme-token 'border-subtle)))
         ,@(map (lambda (n) (render-node n 0)) nodes)))
))
