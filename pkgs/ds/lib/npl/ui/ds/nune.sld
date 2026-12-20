; (npl ui ds nune) — Nune / Metro Design System & 120Hz Motion Library.
;
; Standalone design-system tokens, Metro deceleration/spring motion presets,
; and reusable GPU-accelerated UI components (pivot tabs, live tiles,
; clipped scroll boxes, PCM spectrum visualizers, scrub & volume controls).
(define-library (npl ui ds nune)
  (export NUNE-ORANGE NUNE-MAGENTA NUNE-PINK
          nune-palette nune-color nune-accent-for-idx nune-string-hash
          nune-metro-decel nune-spring-snappy nune-spring-smooth
          nune-enter nune-pivot-dir
          nune-scroll-box nune-scroll-box-auto
          nune-pivot-item nune-subtab-item nune-link-text
          nune-primary-button nune-secondary-button
          nune-cover-tile nune-thumb-tile nune-album-tile nune-artist-tile
          nune-fee-badge
          nune-mini-eq nune-spectrum-bars
          nune-scrub-bar nune-volume-slider)
  (import (scheme base)
          (scheme inexact)
          (npl ui native)
          (npl ui signal)
          (npl ui scene)
          (npl ui anim)
          (npl ui sxml)
          (npl ui draw)
          (npl ui canvas)
          (npl ui primitives))
  (begin
    ;; ---- Metro / Orangenta Design Tokens ------------------------------
    (define NUNE-ORANGE  #xF36F21FF)
    (define NUNE-MAGENTA #xED008CFF)
    (define NUNE-PINK    #xE6007EFF)

    (define (nune-palette dark?)
      (if dark?
          (list (cons 'bg         #x0E0E11FF)
                (cons 'surface    #x17171CFF)
                (cons 'surface-hi #x222229FF)
                (cons 'hover      #x2A2A34FF)
                (cons 'border     #x2B2B35FF)
                (cons 'text       #xF4F4F6FF)
                (cons 'muted      #x8B8B99FF)
                (cons 'subtle     #x4B4B58FF)
                (cons 'bar-bg     #x121216FF))
          (list (cons 'bg         #xFFFFFFFF)
                (cons 'surface    #xF4F4F6FF)
                (cons 'surface-hi #xEAEAEFFF)
                (cons 'hover      #xE2E2E8FF)
                (cons 'border     #xDCDCE2FF)
                (cons 'text       #x141418FF)
                (cons 'muted      #x767684FF)
                (cons 'subtle     #xB6B6C2FF)
                (cons 'bar-bg     #xF8F8FAFF))))

    (define (nune-color dark-sig key)
      (let ((p (assq key (nune-palette (signal-get dark-sig)))))
        (if p (cdr p) #xFFFFFFFF)))

    (define (nune-accent-for-idx idx)
      (let ((pal (vector #xED008CFF #xF36F21FF #x8C2D9CFF #x00A4EFFF
                         #xD83B01FF #xB4009EFF #x107C10FF #x008272FF)))
        (vector-ref pal (modulo (abs idx) (vector-length pal)))))

    (define (nune-string-hash s)
      (let ((n (string-length s)))
        (let loop ((i 0) (acc 0))
          (if (>= i n)
              acc
              (loop (+ i 1) (+ (* acc 31) (char->integer (string-ref s i))))))))

    ;; ---- 120Hz Metro Deceleration & Tactile Spring Presets ------------
    (define nune-metro-decel  '(transform tween 0.26 0.10 0.90 0.20 1.00))
    (define nune-spring-snappy '(transform spring 460.0 30.0))
    (define nune-spring-smooth '(transform spring 300.0 25.0))

    ;; Returns motion props for Metro view/element entrance (no-op when disabled, e.g. headless PNG).
    (define (nune-enter enabled? dx dy sc tr)
      (if enabled?
          `(initial ((translate-x ,dx) (translate-y ,dy) (scale ,sc) (opacity 0.0))
            animate ((translate-x 0.0) (translate-y 0.0) (scale 1.0) (opacity 1.0))
            transition (,tr))
          '()))

    ;; Directional slide sign (+1.0 forward, -1.0 backward) for panorama pivot transitions.
    (define (nune-pivot-dir from-rank to-rank)
      (if (>= to-rank from-rank) 1.0 -1.0))

    ;; ---- Clipped Mouse-Wheel Scroll Container -------------------------
    ;; Explicit height prevents overflowing over sibling headers; inner flex-shrink 0
    ;; prevents row squashing when content exceeds one viewport.
    (define (nune-scroll-box dark-sig height-fn gap-px . children)
      (let* ((scroll-y-sig (make-signal 0.0))
             (inner (mount-vnode `(box (direction column flex-shrink 0 gap ,gap-px padding (0 10 14 0))
                                     ,@children)))
             (node (mount-vnode `(scroll-view (height ,height-fn flex-shrink 0 direction column clip #t)
                                   ,inner))))
        (define (compute-max-scroll)
          (max 0.0 (- (node-rect-h inner) (node-rect-h node))))
        (create-effect
          (lambda ()
            (let* ((ms (compute-max-scroll))
                   (sy (max 0.0 (min ms (signal-get scroll-y-sig)))))
              (node-scroll-set! node 0.0 sy))))
        (node-prop-set! node 'on-wheel
          (lambda (ev)
            (let* ((dy (cadr ev))
                   (ms (compute-max-scroll))
                   (cur (untrack (lambda () (signal-get scroll-y-sig))))
                   (nxt (max 0.0 (min ms (- cur dy)))))
              (signal-set! scroll-y-sig nxt)
              'stop)))
        (node-prop-set! node 'on-paint
          (lambda (dl x y w h)
            (let ((ms (compute-max-scroll)))
              (if (and (> ms 1.0) (> h 0.0))
                  (let* ((sy (max 0.0 (min ms (untrack (lambda () (signal-get scroll-y-sig))))))
                         (content-h (+ h ms))
                         (thumb-h (max 28.0 (* h (/ h content-h))))
                         (travel (max 0.0 (- h thumb-h)))
                         (ratio (min 1.0 (/ sy ms)))
                         (tx (- (+ x w) 5.0))
                         (dark? (untrack (lambda () (signal-get dark-sig)))))
                    (draw-quad! dl tx y 4.0 h (if dark? #xFFFFFF18 #x00000014) 2.0)
                    (draw-quad! dl tx (+ y (* travel ratio)) 4.0 thumb-h
                                (if dark? #xFFFFFF66 #x00000048) 2.0))))))
        (create-effect
          (lambda ()
            (node-prop-set! node 'scroll-rev (signal-get scroll-y-sig))))
        node))

    ;; Auto-loading infinite scroll variant: invokes (on-near-bottom) when scrolling
    ;; within 140px of the bottom edge.
    (define (nune-scroll-box-auto dark-sig height-fn gap on-near-bottom . children)
      (let* ((scroll-y-sig (make-signal 0.0))
             (inner (mount-vnode `(box (direction column flex-shrink 0 gap ,gap padding (0 12 0 0))
                                     ,@children)))
             (node (mount-vnode `(scroll-view (height ,height-fn flex-shrink 0 direction column clip #t)
                                   ,inner))))
        (define (compute-max-scroll)
          (max 0.0 (- (node-rect-h inner) (node-rect-h node))))
        (create-effect
          (lambda ()
            (let* ((ms (compute-max-scroll))
                   (sy (max 0.0 (min ms (signal-get scroll-y-sig)))))
              (node-scroll-set! node 0.0 sy))))
        (node-prop-set! node 'on-wheel
          (lambda (ev)
            (let* ((dy (cadr ev))
                   (ms (compute-max-scroll))
                   (cur (untrack (lambda () (signal-get scroll-y-sig))))
                   (nxt (max 0.0 (min ms (- cur dy)))))
              (signal-set! scroll-y-sig nxt)
              (if (and on-near-bottom (< dy 0.0) (<= (- ms nxt) 140.0))
                  (on-near-bottom))
              'stop)))
        (node-prop-set! node 'on-paint
          (lambda (dl x y w h)
            (let ((ms (compute-max-scroll)))
              (if (and (> ms 1.0) (> h 0.0))
                  (let* ((sy (max 0.0 (min ms (untrack (lambda () (signal-get scroll-y-sig))))))
                         (content-h (+ h ms))
                         (thumb-h (max 28.0 (* h (/ h content-h))))
                         (travel (max 0.0 (- h thumb-h)))
                         (ratio (min 1.0 (/ sy ms)))
                         (tx (- (+ x w) 5.0))
                         (dark? (untrack (lambda () (signal-get dark-sig)))))
                    (draw-quad! dl tx y 4.0 h (if dark? #xFFFFFF18 #x00000014) 2.0)
                    (draw-quad! dl tx (+ y (* travel ratio)) 4.0 thumb-h
                                (if dark? #xFFFFFF66 #x00000048) 2.0))))))
        (create-effect
          (lambda ()
            (node-prop-set! node 'scroll-rev (signal-get scroll-y-sig))))
        node))

    ;; ---- Navigation & Action Controls ---------------------------------
    (define (nune-pivot-item dark-sig view-sig sym label on-select)
      (pressable
        (lambda (_) (on-select sym))
        (lambda (h _a _f)
          `(box (direction column gap 4 padding (0 4)
                 while-hover ((translate-y -1.5))
                 while-tap ((scale 0.96))
                 transition (,nune-spring-snappy))
             (text (font-size 30.0 weight 300 wrap none
                    color ,(lambda ()
                             (cond
                               ((eq? (signal-get view-sig) sym) (nune-color dark-sig 'text))
                               ((signal-get h) (nune-color dark-sig 'muted))
                               (else (nune-color dark-sig 'subtle)))))
                   ,label)
             (box (height 3
                   bg ,(lambda () (if (eq? (signal-get view-sig) sym) NUNE-ORANGE 0))
                   bg2 ,(lambda () (if (eq? (signal-get view-sig) sym) NUNE-MAGENTA 0))
                   grad-dir 1))))))

    (define (nune-subtab-item dark-sig tab-sig sym label on-select)
      (pressable
        (lambda (_) (on-select sym))
        (lambda (h _a _f)
          `(box (direction column gap 3 padding (4 8)
                 while-hover ((translate-y -1.0))
                 while-tap ((scale 0.96))
                 transition (,nune-spring-snappy))
             (text (font-size 12.0
                    weight ,(lambda () (if (eq? (signal-get tab-sig) sym) 700 500))
                    wrap none
                    color ,(lambda ()
                             (cond
                               ((eq? (signal-get tab-sig) sym) NUNE-MAGENTA)
                               ((signal-get h) (nune-color dark-sig 'text))
                               (else (nune-color dark-sig 'muted)))))
                   ,label)
             (box (height 2
                   bg ,(lambda () (if (eq? (signal-get tab-sig) sym) NUNE-MAGENTA 0))))))))

    (define (nune-link-text dark-sig label font-sz color-fn on-click)
      (pressable
        (lambda (_) (on-click))
        (lambda (h _a _f)
          `(box (padding (2 4)
                 bg ,(lambda () (if (signal-get h) (nune-color dark-sig 'surface-hi) 0)))
             (text (font-size ,font-sz weight 500 wrap none
                    color ,(lambda () (if (signal-get h) NUNE-MAGENTA (color-fn))))
                   ,label)))))

    (define (nune-primary-button label height on-click)
      (pressable
        (lambda (_) (on-click))
        (lambda (_h _a _f)
          `(box (height ,height padding (0 20) align center justify center
                 bg ,NUNE-ORANGE bg2 ,NUNE-MAGENTA grad-dir 1
                 while-hover ((scale 1.03))
                 while-tap ((scale 0.95))
                 transition (,nune-spring-snappy))
             (text (font-size 12.0 weight 700 wrap none color #xFFFFFFFF) ,label)))))

    (define (nune-secondary-button dark-sig label height on-click)
      (pressable
        (lambda (_) (on-click))
        (lambda (h _a _f)
          `(box (height ,height padding (0 16) align center justify center
                 bg ,(lambda () (if (signal-get h)
                                    (nune-color dark-sig 'hover)
                                    (nune-color dark-sig 'surface)))
                 border-width 1.0 border-color ,(lambda () (nune-color dark-sig 'border))
                 while-hover ((scale 1.03))
                 while-tap ((scale 0.96))
                 transition (,nune-spring-snappy))
             (text (font-size 12.0 weight 700 wrap none
                    color ,(lambda () (nune-color dark-sig 'text)))
                   ,label)))))

    ;; ---- Metro Live Tiles & Artwork Cards -----------------------------
    (define (nune-cover-tile size cover-sig title-fn artist-fn color-idx)
      (canvas size size
        (lambda (p w h)
          (let ((cid (signal-get cover-sig)))
            (if (> cid 0)
                (painter-image! p cid 0.0 0.0 w h)
                (begin
                  (painter-quad! p 0.0 0.0 w h (nune-accent-for-idx color-idx) 0.0)
                  (painter-quad! p 0.0 (* h 0.56) w (* h 0.44) #x00000048 0.0)
                  (painter-quad! p 0.0 0.0 6.0 h NUNE-ORANGE 0.0)
                  (painter-text! p (title-fn) 16.0 (- h 48.0)
                                 16.0 #xFFFFFFFF (- w 28.0))
                  (painter-text! p (artist-fn) 16.0 (- h 24.0)
                                 12.0 #xFFFFFFCC (- w 28.0))))))))

    (define (nune-thumb-tile size cov-sig label)
      (let ((fallback-col (nune-accent-for-idx (nune-string-hash label)))
            (mono (if (> (string-length label) 0) (substring label 0 1) "♪")))
        `(box (width ,size height ,size flex-shrink 0 clip #t)
           ,(canvas size size
              (lambda (p w h)
                (let ((cid (signal-get cov-sig)))
                  (if (> cid 0)
                      (painter-image! p cid 0.0 0.0 w h)
                      (begin
                        (painter-quad! p 0.0 0.0 w h fallback-col 0.0)
                        (painter-text! p mono (* w 0.30) (* h 0.28)
                                       (* h 0.42) #xFFFFFFFF (* w 0.65))))))))))

    (define (nune-album-tile tile-size cov-sig title subtitle badge on-click)
      (let ((accent (nune-accent-for-idx (nune-string-hash title))))
        (pressable
          (lambda (_) (on-click))
          (lambda (_h _a _f)
            `(box (width ,tile-size height ,tile-size flex-shrink 0 clip #t
                   while-hover ((scale 1.04) (translate-y -3.0))
                   while-tap ((scale 0.95)))
               ,(canvas tile-size tile-size
                  (lambda (p w h)
                    (let ((cid (signal-get cov-sig)))
                      (if (> cid 0)
                          (painter-image! p cid 0.0 0.0 w h)
                          (painter-quad! p 0.0 0.0 w h accent 0.0))
                      (painter-quad! p 6.0 6.0 66.0 18.0 #x00000080 2.0)
                      (painter-text! p badge 10.0 9.0 9.5 #xFFFFFFEE 58.0)
                      (painter-quad! p 0.0 (- h 46.0) w 46.0 #x000000B0 0.0)
                      (painter-text! p title 10.0 (- h 40.0) 12.5 #xFFFFFFFF (- w 20.0))
                      (painter-text! p subtitle 10.0 (- h 20.0) 10.5 #xFFFFFFCC (- w 20.0))))))))))

    (define (nune-artist-tile dark-sig cov-sig name subtitle on-click)
      (pressable
        (lambda (_) (on-click))
        (lambda (h _a _f)
          `(box (width 208 height 84 flex-shrink 0 padding 12 direction row align center gap 12 clip #t
                 bg ,(lambda () (if (signal-get h)
                                    (nune-color dark-sig 'hover)
                                    (nune-color dark-sig 'surface)))
                 border-width 1.0 border-color ,(lambda () (nune-color dark-sig 'border))
                 while-hover ((scale 1.03) (translate-y -2.0))
                 while-tap ((scale 0.96)))
             ,(nune-thumb-tile 48 cov-sig name)
             (box (width 124 flex-shrink 0 direction column gap 4 clip #t)
               (text (font-size 13.0 weight 700 wrap none
                      color ,(lambda () (nune-color dark-sig 'text)))
                     ,name)
               (text (font-size 11.0 wrap none
                      color ,(lambda () (nune-color dark-sig 'muted)))
                     ,subtitle))))))

    ;; Compact VIP / Paid / SQ song fee badge (returns empty list when free)
    (define (nune-fee-badge fee)
      (cond
        ((= fee 1)
         `((box (height 15 padding (0 5) flex-shrink 0 radius 2.0 align center justify center
                 bg #xD4A01733 border-width 1.0 border-color #xD4A017CC)
             (text (font-size 9.0 weight 800 wrap none color #xF5C842FF) "VIP"))))
        ((= fee 4)
         `((box (height 15 padding (0 5) flex-shrink 0 radius 2.0 align center justify center
                 bg #xF36F2133 border-width 1.0 border-color #xF36F21CC)
             (text (font-size 9.0 weight 800 wrap none color #xF36F21FF) "付费"))))
        ((= fee 8)
         `((box (height 15 padding (0 4) flex-shrink 0 radius 2.0 align center justify center
                 bg #x00B4D822 border-width 1.0 border-color #x00B4D888)
             (text (font-size 8.5 weight 700 wrap none color #x48CAE4FF) "SQ"))))
        (else '())))

    ;; ---- Audio Visualizers & Transport Sliders ------------------------
    (define (nune-mini-eq playing-sig spectrum-sig)
      (canvas 20 18
        (lambda (p _w _h)
          (let* ((pl (signal-get playing-sig))
                 (sp (signal-get spectrum-sig))
                 (b0 (if pl (max 4.0 (* 16.0 (vector-ref sp 1))) 7.0))
                 (b1 (if pl (max 5.0 (* 17.0 (vector-ref sp 5))) 13.0))
                 (b2 (if pl (max 4.0 (* 16.0 (vector-ref sp 10))) 9.0)))
            (painter-quad! p 2.0 (- 18.0 b0) 3.0 b0 #xFFFFFFFF 0.0)
            (painter-quad! p 8.0 (- 18.0 b1) 3.0 b1 #xFFFFFFFF 0.0)
            (painter-quad! p 14.0 (- 18.0 b2) 3.0 b2 #xFFFFFFFF 0.0)))))

    (define (nune-spectrum-bars width height spectrum-sig)
      (canvas width height
        (lambda (p w h)
          (let ((spec (signal-get spectrum-sig))
                (bar-w (/ (- w 30.0) 16.0)))
            (let loop ((i 0))
              (if (< i 16)
                  (let* ((v (max 0.08 (min 1.0 (vector-ref spec i))))
                         (bh (* v h))
                         (bx (* i (+ bar-w 2.0)))
                         (by (- h bh))
                         (col (if (< i 8) NUNE-ORANGE NUNE-MAGENTA)))
                    (painter-quad! p bx by bar-w bh col 0.0)
                    (loop (+ i 1)))))))))

    ;; Paint-only full-width interactive scrub bar (zero layout churn at 20Hz).
    (define (nune-scrub-bar dark-sig pos-sig dur-sig win-size-sig on-seek)
      (let ((scrub-dragging #f))
        (define (seek-from-x x)
          (let* ((ws (untrack (lambda () (signal-get win-size-sig))))
                 (win-w (let ((w (vector-ref ws 0))) (if (> w 0.0) w 1120.0)))
                 (ratio (max 0.0 (min 1.0 (/ x win-w))))
                 (dur (untrack (lambda () (signal-get dur-sig)))))
            (on-seek (* ratio dur))))
        (canvas -1.0 6.0
          (lambda (p cw _ch)
            (let* ((w (if (> cw 0.0) cw 1180.0))
                   (dur (max 1.0 (signal-get dur-sig)))
                   (pos (signal-get pos-sig))
                   (fill-w (* w (max 0.0 (min 1.0 (/ pos dur))))))
              (painter-quad! p 0.0 0.0 w 4.0 (nune-color dark-sig 'surface-hi) 0.0)
              (if (> fill-w 0.5)
                  (painter-quad! p 0.0 0.0 fill-w 4.0 NUNE-MAGENTA 0.0))))
          'cursor 'pointer
          'on-pointer-down (lambda (x _y _btn)
                             (set! scrub-dragging #t)
                             (seek-from-x x))
          'on-pointer-move (lambda (x _y)
                             (if scrub-dragging (seek-from-x x)))
          'on-pointer-up (lambda (_x _y _btn)
                           (set! scrub-dragging #f)))))

    ;; Draggable + scroll-wheel Orangenta volume slider.
    (define (nune-volume-slider dark-sig vol-sig on-change)
      (let ((vol-w 92.0)
            (vol-dragging #f)
            (vol-drag-sig (make-signal #f)))
        (define (update-from-x x)
          (let* ((pad 7.0)
                 (track-w (max 1.0 (- vol-w (* 2.0 pad))))
                 (f (max 0.0 (min 1.0 (/ (- x pad) track-w)))))
            (on-change f)))
        (canvas vol-w 24.0
          (lambda (p cw ch)
            (let* ((v (max 0.0 (min 1.0 (signal-get vol-sig))))
                   (drag? (signal-get vol-drag-sig))
                   (pad 7.0)
                   (track-w (max 1.0 (- cw (* 2.0 pad))))
                   (cy (* ch 0.5))
                   (hx (+ pad (* v track-w)))
                   (fill-w (max 0.0 (- hx pad))))
              (painter-quad! p pad (- cy 2.0) track-w 4.0
                             (nune-color dark-sig 'surface-hi) 2.0)
              (if (> fill-w 0.5)
                  (painter-quad! p pad (- cy 2.0) fill-w 4.0
                                 (if drag? NUNE-MAGENTA NUNE-ORANGE) 2.0))
              (painter-circle! p hx cy (if drag? 7.0 5.5) NUNE-MAGENTA)
              (painter-circle! p hx cy (if drag? 3.0 2.0) #xFFFFFFFF)))
          'cursor 'pointer
          'on-pointer-down (lambda (x _y _btn)
                             (set! vol-dragging #t)
                             (signal-set! vol-drag-sig #t)
                             (update-from-x x))
          'on-pointer-move (lambda (x _y)
                             (if vol-dragging (update-from-x x)))
          'on-pointer-up (lambda (_x _y _btn)
                           (set! vol-dragging #f)
                           (signal-set! vol-drag-sig #f))
          'on-wheel (lambda (_x _y _dx dy)
                      (let ((cur (untrack (lambda () (signal-get vol-sig)))))
                        (on-change (max 0.0 (min 1.0 (+ cur (if (> dy 0.0) 0.05 -0.05))))))))))))
