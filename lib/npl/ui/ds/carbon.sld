; (npl ui ds carbon) — IBM Carbon Design System v11 (https://www.carbondesignsystem.com/)
;
; Implements Carbon Gray 100 / Gray 10 / White layer tokens, strict 0px sharp
; architectural geometry, zero drop shadows, 16-column 2x Grid support,
; Productive/Expressive cubic-bezier motion, 2px inset focus rings, and
; enterprise components (UI Shell, Tile, Tag, Toggle, Accordion, Notification,
; Structured Data Table, Tabs, Breadcrumb).
(define-library (npl ui ds carbon)
  (export carbon-g100-theme carbon-g90-theme carbon-g10-theme carbon-white-theme
          carbon-ui-shell carbon-button carbon-tile carbon-tag
          carbon-toggle carbon-text-input carbon-tabs carbon-accordion
          carbon-inline-notification carbon-data-table carbon-breadcrumb carbon-progress-indicator carbon-pagination carbon-modal
          carbon-type carbon-checkbox carbon-radio-group carbon-code-snippet
          carbon-content-switcher carbon-dropdown carbon-multi-select
          carbon-date-picker carbon-file-uploader carbon-inline-loading
          carbon-loading carbon-link carbon-list carbon-number-input
          carbon-overflow-menu carbon-popover carbon-tooltip
          carbon-progress-bar carbon-search carbon-skeleton carbon-slider
          carbon-structured-list carbon-text-area carbon-tree-view
          carbon-data-table-advanced)
  (import (scheme base)
          (scheme inexact)
          (npl ui native)
          (npl ui signal)
          (npl ui scene)
          (npl ui anim)
          (npl ui sxml)
          (npl ui theme)
          (npl ui draw)
          (npl ui text-edit)
          (npl ui primitives)
          (npl ui components)
          (npl ui ds carbon-ext))
  (begin
    ;; ---- IBM Carbon v11 Official Themes (g100, g10, white) -----------
    (define carbon-g100-theme
      '((name . dark)
        (ds . carbon)
        (bg . #x161616FF)
        (surface . #x262626FF)          ; $layer-01
        (surface-alt . #x393939FF)      ; $layer-02
        (layer-03 . #x525252FF)         ; $layer-03
        (surface-hover . #x333333FF)    ; $layer-hover-01
        (surface-active . #x525252FF)   ; $layer-active-01
        (shell-bg . #x161616FF)
        (border . #x393939FF)           ; $border-subtle-01
        (border-strong . #x6F6F6FFF)    ; $border-strong-01
        (border-focus . #xFFFFFFFF)     ; $focus on dark
        (focus-ring . #xFFFFFFFF)
        (accent . #x0F62FEFF)           ; $interactive / Blue 60
        (accent-hover . #x0353E9FF)     ; Blue 60 hover
        (accent-active . #x002D9CFF)    ; Blue 80
        (accent-text . #xFFFFFFFF)
        (secondary-btn . #x6F6F6FFF)
        (secondary-btn-hover . #x606060FF)
        (text . #xF4F4F4FF)             ; $text-primary
        (text-muted . #xC6C6C6FF)       ; $text-secondary
        (text-helper . #x8D8D8DFF)      ; $text-helper
        (danger . #xDA1E28FF)           ; Red 60
        (danger-bg . #x261718FF)
        (success . #x24A148FF)          ; Green 50
        (success-bg . #x16261BFF)
        (warning . #xF1C21BFF)          ; Yellow 30
        (warning-bg . #x2B2514FF)
        (info . #x4589FFFF)             ; Blue 50
        (info-bg . #x172236FF)
        (tag-blue-bg . #x0043CEFF)
        (tag-blue-fg . #xD0E2FFFF)
        (tag-teal-bg . #x005D5DFF)
        (tag-teal-fg . #x9EF0F0FF)
        (tag-purple-bg . #x6929C4FF)
        (tag-purple-fg . #xE8DAFFFF)
        (selection . #x0F62FE55)
        (radius-sm . 0.0)
        (radius-md . 0.0)
        (radius-lg . 0.0)
        (font-sm . 12.0)
        (font-md . 14.0)
        (font-lg . 18.0)))


    (define carbon-g90-theme
      (extend-theme carbon-g100-theme
        'bg #x262626FF
        'surface #x393939FF
        'surface-alt #x525252FF
        'layer-03 #x6F6F6FFF
        'surface-hover #x4C4C4CFF
        'surface-active #x6F6F6FFF
        'border #x525252FF
        'border-strong #x8D8D8DFF))

    (define carbon-g10-theme
      '((name . light)
        (ds . carbon)
        (bg . #xF4F4F4FF)
        (surface . #xFFFFFFFF)          ; $layer-01
        (surface-alt . #xF4F4F4FF)      ; $layer-02
        (layer-03 . #xE0E0E0FF)         ; $layer-03
        (surface-hover . #xE8E8E8FF)
        (surface-active . #xC6C6C6FF)
        (shell-bg . #x161616FF)         ; Carbon UI Shell header is always dark g100
        (border . #xE0E0E0FF)
        (border-strong . #x8D8D8DFF)
        (border-focus . #x0F62FEFF)
        (focus-ring . #x0F62FEFF)
        (accent . #x0F62FEFF)
        (accent-hover . #x0353E9FF)
        (accent-active . #x002D9CFF)
        (accent-text . #xFFFFFFFF)
        (secondary-btn . #x393939FF)
        (secondary-btn-hover . #x4C4C4CFF)
        (text . #x161616FF)
        (text-muted . #x525252FF)
        (text-helper . #x6F6F6FFF)
        (danger . #xDA1E28FF)
        (danger-bg . #xFFF1F1FF)
        (success . #x198038FF)
        (success-bg . #xDEFBE6FF)
        (warning . #xF1C21BFF)
        (warning-bg . #xFCF4D6FF)
        (info . #x0043CEFF)
        (info-bg . #xEDF5FFFF)
        (tag-blue-bg . #xD0E2FFFF)
        (tag-blue-fg . #x0043CEFF)
        (tag-teal-bg . #x9EF0F0FF)
        (tag-teal-fg . #x005D5DFF)
        (tag-purple-bg . #xE8DAFFFF)
        (tag-purple-fg . #x6929C4FF)
        (selection . #x0F62FE33)
        (radius-sm . 0.0)
        (radius-md . 0.0)
        (radius-lg . 0.0)
        (font-sm . 12.0)
        (font-md . 14.0)
        (font-lg . 18.0)))

    (define carbon-white-theme
      (extend-theme carbon-g10-theme
        'bg #xFFFFFFFF
        'surface #xF4F4F4FF
        'surface-alt #xFFFFFFFF))

    ;; ---- Carbon UI Shell (48px dark header + SideNav w/ 3px blue rail)
    (define (carbon-ui-shell brand-prefix title nav-items active-idx-sig header-actions body)
      `(box (direction column flex 1 bg ,(lambda () (theme-token 'bg)))
         ;; Global 48px UI Shell Header (always Carbon Gray 100)
         (box (direction row align center justify space-between height 48 padding (0 16)
               bg #x161616FF border-width 1.0 border-color #x393939FF)
           (box (direction row align center gap 8)
             (text (font-size 14.0 weight 400 wrap none color #xC6C6C6FF) ,brand-prefix)
             (text (font-size 14.0 weight 600 wrap none color #xF4F4F4FF) ,title))
           (box (direction row align center gap 6)
             ,@header-actions))
         ;; Body: SideNav + Content
         (box (direction row flex 1)
           (box (direction column width 196 min-width 196 flex-shrink 0 padding (12 0)
                 bg ,(lambda () (theme-token 'surface))
                 border-width 1.0 border-color ,(lambda () (theme-token 'border)))
             ,@(let loop ((i 0) (rest nav-items) (acc '()))
                 (if (null? rest)
                     (reverse acc)
                     (let ((lbl (car rest)))
                       (loop (+ i 1) (cdr rest)
                             (cons
                               (pressable
                                 (lambda (_) (signal-set! active-idx-sig i))
                                 (lambda (hovered active focused)
                                   `(box (direction row align center height 36
                                          bg ,(lambda ()
                                                (cond
                                                  ((= (signal-get active-idx-sig) i)
                                                   (theme-token 'surface-hover))
                                                  ((signal-get hovered)
                                                   (theme-token 'surface-hover))
                                                  (else 0))))
                                      (box (width 3 height 36
                                            bg ,(lambda ()
                                                  (if (= (signal-get active-idx-sig) i)
                                                      (theme-token 'accent) 0))))
                                      (box (padding (0 14) flex 1 align start justify center)
                                        (text (font-size 13.0
                                               weight ,(lambda ()
                                                         (if (= (signal-get active-idx-sig) i) 600 400))
                                               wrap none
                                               color ,(lambda ()
                                                        (if (= (signal-get active-idx-sig) i)
                                                            (theme-token 'text)
                                                            (theme-token 'text-muted))))
                                              ,lbl)))))
                               acc))))))
           (box (direction column flex 1 padding 16 gap 14)
             ,body))))

    ;; ---- Carbon Button (0px sharp radius, left-aligned text + right icon)
    (define (carbon-button label on-click . opts)
      (let* ((kind (if (pair? opts) (car opts) 'primary))
             (opt2 (if (and (pair? opts) (pair? (cdr opts))) (cadr opts) #f))
             (compact? (eq? opt2 'sm))
             (icon-id (if (integer? opt2) opt2 #f)))
        (pressable on-click
          (lambda (hovered active focused)
            (let ((fg-fn
                   (lambda ()
                     (cond
                       ((or (eq? kind 'primary) (eq? kind 'secondary) (eq? kind 'danger))
                        #xFFFFFFFF)
                       ((eq? kind 'tertiary) (theme-token 'accent))
                       (else (theme-token 'accent))))))
              `(box (direction row align center justify space-between gap 16
                     height 40 padding (0 14)
                     radius 0.0 corner-style circular
                     transition ((transform ,motion-carbon-productive))
                     bg ,(lambda ()
                           (let ((h (signal-get hovered))
                                 (a (signal-get active)))
                             (cond
                               ((eq? kind 'primary)
                                (cond (a (theme-token 'accent-active))
                                      (h (theme-token 'accent-hover))
                                      (else (theme-token 'accent))))
                               ((eq? kind 'secondary)
                                (if h (theme-token 'secondary-btn-hover)
                                    (theme-token 'secondary-btn)))
                               ((eq? kind 'danger)
                                (if a #x750E13FF (if h #xBA1B23FF (theme-token 'danger))))
                               ((eq? kind 'tertiary)
                                (if h (theme-token 'accent) 0))
                               (else
                                (if h (theme-token 'surface-hover) 0)))))
                     border-width ,(lambda ()
                                     (cond
                                       ((signal-get focused) 2.0)
                                       ((eq? kind 'tertiary) 1.0)
                                       (else 0.0)))
                     border-color ,(lambda ()
                                     (if (signal-get focused)
                                         (theme-token 'border-focus)
                                         (theme-token 'accent)))
                     shadow-blur 0.0)
                 (text (font-size 13.0 weight 500 wrap none
                        color ,(lambda ()
                                 (if (and (eq? kind 'tertiary) (signal-get hovered))
                                     #xFFFFFFFF
                                     (fg-fn))))
                       ,label)
                 ,@(if icon-id
                       (list (ui-icon icon-id 14
                               (lambda ()
                                 (if (and (eq? kind 'tertiary) (signal-get hovered))
                                     #xFFFFFFFF
                                     (fg-fn)))))
                       '())))))))

    ;; ---- Carbon Tile (0px sharp, flat layer elevation, optional col-span)
    (define (carbon-tile col-span . children)
      `(box (direction column gap 10 padding 16
             col-span ,col-span
             radius 0.0 shadow-blur 0.0
             bg ,(lambda () (theme-token 'surface))
             border-width 1.0 border-color ,(lambda () (theme-token 'border)))
         ,@children))

    ;; ---- Carbon Tag (high-contrast pill badge) -----------------------
    (define (carbon-tag label . opt-tone)
      (let ((tone (if (pair? opt-tone) (car opt-tone) 'blue)))
        `(box (padding (3 10) radius 12.0 align center justify center
               bg ,(lambda ()
                     (cond ((eq? tone 'teal) (theme-token 'tag-teal-bg))
                           ((eq? tone 'purple) (theme-token 'tag-purple-bg))
                           (else (theme-token 'tag-blue-bg)))))
           (text (font-size 11.0 weight 500 wrap none
                  color ,(lambda ()
                           (cond ((eq? tone 'teal) (theme-token 'tag-teal-fg))
                                 ((eq? tone 'purple) (theme-token 'tag-purple-fg))
                                 (else (theme-token 'tag-blue-fg)))))
                 ,label))))

    ;; ---- Carbon Toggle (green active state, crisp pill) --------------
    (define (carbon-toggle checked-sig label)
      (pressable
        (lambda (_) (signal-update! checked-sig not))
        (lambda (hovered active focused)
          `(box (direction row align center gap 10)
             (box (width 48 height 24 padding 3 radius 12.0
                   direction row align center
                   justify ,(lambda () (if (signal-get checked-sig) 'end 'start))
                   bg ,(lambda ()
                         (if (signal-get checked-sig)
                             (theme-token 'success)
                             (theme-token 'border-strong))))
               (box (width 18 height 18 radius 9.0
                     layout-id ,(string-append "cb-tg-" label)
                     transition ((transform ,motion-carbon-productive))
                     bg #xFFFFFFFF)))
             (text (font-size 13.0 weight 400 wrap none
                    color ,(lambda () (theme-token 'text)))
                   ,label)))))

    ;; ---- Carbon Text Input (0px, bottom border, helper text) ---------
    (define (carbon-text-input label helper text-buf placeholder)
      `(box (direction column gap 4)
         (text (font-size 12.0 weight 500 wrap none
                color ,(lambda () (theme-token 'text-muted)))
               ,label)
         (box (direction column radius 0.0
               bg ,(lambda () (theme-token 'surface-alt)))
           ,(ui-text-input text-buf placeholder)
           (box (height 1 bg ,(lambda () (theme-token 'border-strong)))))
         (text (font-size 11.0 weight 400 wrap none
                color ,(lambda () (theme-token 'text-helper)))
               ,helper)))

    ;; ---- Carbon Tabs (0px sharp, 2px top/bottom active blue bar) -----
    (define (carbon-tabs labels active-idx-sig)
      `(box (direction row align stretch gap 0)
         ,@(let loop ((i 0) (rest labels) (acc '()))
             (if (null? rest)
                 (reverse acc)
                 (let ((lbl (car rest)))
                   (loop (+ i 1) (cdr rest)
                         (cons
                           (pressable
                             (lambda (_) (signal-set! active-idx-sig i))
                             (lambda (hovered active focused)
                               `(box (direction column radius 0.0
                                      bg ,(lambda ()
                                            (cond
                                              ((= (signal-get active-idx-sig) i)
                                               (theme-token 'surface))
                                              ((signal-get hovered)
                                               (theme-token 'surface-hover))
                                              (else (theme-token 'surface-alt)))))
                                  (box (height 2
                                        bg ,(lambda ()
                                              (if (= (signal-get active-idx-sig) i)
                                                  (theme-token 'accent) 0))))
                                  (box (padding (10 18))
                                    (text (font-size 13.0
                                           weight ,(lambda ()
                                                     (if (= (signal-get active-idx-sig) i) 600 400))
                                           wrap none
                                           color ,(lambda ()
                                                    (if (= (signal-get active-idx-sig) i)
                                                        (theme-token 'text)
                                                        (theme-token 'text-muted))))
                                          ,lbl)))))
                           acc)))))))

    ;; ---- Carbon Accordion (built on disclosure primitive) ------------
    (define (carbon-accordion items)
      `(box (direction column gap 0
             border-width 1.0 border-color ,(lambda () (theme-token 'border)))
         ,@(map
             (lambda (item)
               (let ((title (car item))
                     (body-text (cadr item))
                     (init-open (if (pair? (cddr item)) (car (cddr item)) #f)))
                 (disclosure init-open
                   (lambda (open-sig toggle!)
                     `(box (direction column
                            border-width 1.0 border-color ,(lambda () (theme-token 'border)))
                        ,(pressable toggle!
                           (lambda (hovered active focused)
                             `(box (direction row align center justify space-between
                                    height 40 padding (0 14)
                                    bg ,(lambda ()
                                          (if (signal-get hovered)
                                              (theme-token 'surface-hover)
                                              (theme-token 'surface))))
                                (text (font-size 13.0 weight 500 wrap none
                                       color ,(lambda () (theme-token 'text)))
                                      ,title)
                                ,(ui-icon (lambda () (if (signal-get open-sig) 2 3))
                                          14 (lambda () (theme-token 'text-muted))))))
                        ,(ui-show open-sig
                           (lambda ()
                             `(box (padding (10 14)
                                    bg ,(lambda () (theme-token 'surface-alt)))
                                (text (font-size 12.0 weight 400
                                       color ,(lambda () (theme-token 'text-muted)))
                                      ,body-text)))))))))
             items)))

    ;; ---- Carbon Inline Notification (3px left severity rail) ---------
    (define (carbon-inline-notification kind title subtitle)
      (let ((icon-id (cond ((eq? kind 'success) 23)
                           ((eq? kind 'warning) 21)
                           ((eq? kind 'error) 22)
                           (else 20))))
        `(box (direction row align stretch radius 0.0
               bg ,(lambda ()
                     (cond ((eq? kind 'success) (theme-token 'success-bg))
                           ((eq? kind 'warning) (theme-token 'warning-bg))
                           ((eq? kind 'error) (theme-token 'danger-bg))
                           (else (theme-token 'info-bg))))
               border-width 1.0 border-color ,(lambda () (theme-token 'border)))
           (box (width 3
                 bg ,(lambda ()
                       (cond ((eq? kind 'success) (theme-token 'success))
                             ((eq? kind 'warning) (theme-token 'warning))
                             ((eq? kind 'error) (theme-token 'danger))
                             (else (theme-token 'info))))))
           (box (direction row align center gap 10 padding (10 12) flex 1)
             ,(ui-icon icon-id 16
                (lambda ()
                  (cond ((eq? kind 'success) (theme-token 'success))
                        ((eq? kind 'warning) (theme-token 'warning))
                        ((eq? kind 'error) (theme-token 'danger))
                        (else (theme-token 'info)))))
             (text (font-size 12.0 weight 600 wrap none
                    color ,(lambda () (theme-token 'text)))
                   ,title)
             (text (font-size 12.0 weight 400 flex 1
                    color ,(lambda () (theme-token 'text-muted)))
                   ,subtitle)))))

    ;; ---- Carbon Structured Data Table (high-density enterprise rows) -
    (define (carbon-data-table columns rows selected-row-sig)
      `(box (direction column radius 0.0
             border-width 1.0 border-color ,(lambda () (theme-token 'border)))
         ;; Header
         (box (direction row align center height 34 padding (0 12) gap 8
               bg ,(lambda () (theme-token 'surface-alt))
               border-width 1.0 border-color ,(lambda () (theme-token 'border)))
           ,@(map (lambda (col)
                    `(box (flex 1)
                       (text (font-size 12.0 weight 700 wrap none
                              color ,(lambda () (theme-token 'text)))
                             ,col)))
                  columns))
         ;; Rows
         ,@(let loop ((i 0) (rest rows) (acc '()))
             (if (null? rest)
                 (reverse acc)
                 (let ((row (car rest)))
                   (loop (+ i 1) (cdr rest)
                         (cons
                           (pressable
                             (lambda (_) (signal-set! selected-row-sig i))
                             (lambda (hovered active focused)
                               `(box (direction row align center height 34 padding (0 12) gap 8
                                      bg ,(lambda ()
                                            (cond
                                              ((= (signal-get selected-row-sig) i)
                                               (theme-token 'selection))
                                              ((signal-get hovered)
                                               (theme-token 'surface-hover))
                                              (else (theme-token 'surface))))
                                      border-width 1.0 border-color ,(lambda () (theme-token 'border)))
                                  ,@(map (lambda (cell)
                                           `(box (flex 1)
                                              (text (font-size 12.0 weight 400 font-family mono wrap none
                                                     color ,(lambda () (theme-token 'text-muted)))
                                                    ,cell)))
                                         row))))
                           acc)))))))

    ;; ---- Carbon Breadcrumb -------------------------------------------
    (define (carbon-breadcrumb items)
      `(box (direction row align center gap 6)
         ,@(let loop ((rest items) (acc '()))
             (if (null? rest)
                 (reverse acc)
                 (let ((last? (null? (cdr rest))))
                   (loop (cdr rest)
                         (if last?
                             (cons `(text (font-size 12.0 weight 600 wrap none
                                           color ,(lambda () (theme-token 'text)))
                                          ,(car rest))
                                   acc)
                             (cons `(text (font-size 12.0 weight 400 wrap none
                                           color ,(lambda () (theme-token 'text-helper)))
                                          "/")
                                   (cons `(text (font-size 12.0 weight 400 wrap none
                                                 color ,(lambda () (theme-token 'info)))
                                                ,(car rest))
                                         acc)))))))))

    ;; ---- Carbon Progress Indicator (horizontal step workflow) --------
    (define (carbon-progress-indicator steps current-idx-sig)
      `(box (direction row align stretch gap 0)
         ,@(let loop ((i 0) (rest steps) (acc '()))
             (if (null? rest)
                 (reverse acc)
                 (let ((lbl (car rest)))
                   (loop (+ i 1) (cdr rest)
                         (cons
                           (pressable
                             (lambda (_) (signal-set! current-idx-sig i))
                             (lambda (hovered active focused)
                               `(box (direction column flex 1 gap 6 padding (0 12 0 0))
                                  (box (height 2
                                        bg ,(lambda ()
                                              (if (<= i (signal-get current-idx-sig))
                                                  (theme-token 'accent)
                                                  (theme-token 'border-strong)))))
                                  (box (direction row align center gap 6)
                                    ,(ui-icon (lambda ()
                                                (cond
                                                  ((< i (signal-get current-idx-sig)) 23)
                                                  ((= i (signal-get current-idx-sig)) 20)
                                                  (else 6)))
                                              13
                                              (lambda ()
                                                (if (<= i (signal-get current-idx-sig))
                                                    (theme-token 'accent)
                                                    (theme-token 'text-helper))))
                                    (text (font-size 12.0
                                           weight ,(lambda ()
                                                     (if (= i (signal-get current-idx-sig)) 600 400))
                                           wrap none
                                           color ,(lambda ()
                                                    (if (<= i (signal-get current-idx-sig))
                                                        (theme-token 'text)
                                                        (theme-token 'text-helper))))
                                          ,lbl)))))
                           acc)))))))

    ;; ---- Carbon Pagination (0px enterprise page bar) -----------------
    (define (carbon-pagination page-sig total-pages total-items)
      `(box (direction row align center justify space-between height 36 padding (0 12)
             radius 0.0
             bg ,(lambda () (theme-token 'surface))
             border-width 1.0 border-color ,(lambda () (theme-token 'border)))
         (text (font-size 12.0 font-family mono wrap none
                color ,(lambda () (theme-token 'text-muted)))
               ,(lambda ()
                  (string-append "Page " (number->string (signal-get page-sig))
                                 " of " (number->string total-pages)
                                 " · " (number->string total-items) " items")))
         (box (direction row align center gap 0)
           ,(pressable
              (lambda (_)
                (signal-update! page-sig (lambda (p) (max 1 (- p 1)))))
              (lambda (h a f)
                `(box (width 36 height 36 align center justify center radius 0.0
                       bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0))
                       border-width 1.0 border-color ,(lambda () (theme-token 'border)))
                   ,(ui-icon 0 14 (lambda () (theme-token 'text))))))
           ,(pressable
              (lambda (_)
                (signal-update! page-sig (lambda (p) (min total-pages (+ p 1)))))
              (lambda (h a f)
                `(box (width 36 height 36 align center justify center radius 0.0
                       bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0))
                       border-width 1.0 border-color ,(lambda () (theme-token 'border)))
                   ,(ui-icon 1 14 (lambda () (theme-token 'text)))))))))

    ;; ---- Carbon Architectural Modal (0px, split full-bleed footer) ---
    (define (carbon-modal open-sig heading body-text on-confirm)
      (sheet-overlay open-sig #f
        (lambda ()
          `(box (direction column width 420 radius 0.0
                 transition ((transform ,motion-carbon-expressive))
                 bg ,(lambda () (theme-token 'surface))
                 border-width 1.0 border-color ,(lambda () (theme-token 'border-strong)))
             (box (direction row align center justify space-between padding (16 16 10 16))
               (text (font-size 18.0 weight 400 color ,(lambda () (theme-token 'text)))
                     ,heading)
               ,(pressable (lambda (_) (signal-set! open-sig #f))
                  (lambda (h a f)
                    `(box (width 32 height 32 align center justify center radius 0.0
                           bg ,(lambda () (if (signal-get h) (theme-token 'surface-hover) 0)))
                       ,(ui-icon 8 15 (lambda () (theme-token 'text)))))))
             (box (padding (0 16 20 16))
               (text (font-size 13.0 color ,(lambda () (theme-token 'text-muted)))
                     ,body-text))
             (box (direction row align stretch height 48)
               (box (flex 1)
                 ,(carbon-button "Cancel" (lambda (_) (signal-set! open-sig #f)) 'secondary))
               (box (flex 1)
                 ,(carbon-button "Confirm"
                                 (lambda (ev)
                                   (if on-confirm (on-confirm ev))
                                   (signal-set! open-sig #f))
                                 'primary)))))))
))
