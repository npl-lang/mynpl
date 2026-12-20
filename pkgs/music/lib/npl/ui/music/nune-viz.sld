; (npl ui music nune-viz) — Multi-Style Clickable Audio Visualizer & 5-Band Equalizer UI.
(define-library (npl ui music nune-viz)
  (export viz-mode-label next-viz-mode
          nune-visualizer-widget
          EQ-PRESETS
          build-nune-eq-drawer)
  (import (scheme base)
          (scheme inexact)
          (npl ui)
          (npl ui signal)
          (npl ui canvas)
          (npl ui path)
          (npl ui primitives)
          (npl ui ds nune)
          (npl ui music nune-icons))
  (begin
    ;; ---- 4-Style Click-to-Switch Visualizer ---------------------------
    (define (next-viz-mode m)
      (cond ((eq? m 'bars)   'mirror)
            ((eq? m 'mirror) 'curve)
            ((eq? m 'curve)  'pulse)
            (else            'bars)))

    (define (viz-mode-label m)
      (cond ((eq? m 'bars)   "METRO BARS")
            ((eq? m 'mirror) "MIRROR WAVE")
            ((eq? m 'curve)  "NEON CURVE")
            ((eq? m 'pulse)  "VINYL PULSE")
            (else            "METRO BARS")))

    (define (nune-visualizer-widget width height spec-sig mode-sig on-cycle)
      (let ((wf (inexact width))
            (hf (inexact height))
            ;; Reusable path builders to avoid per-frame bytevector allocations
            (pb-fill (make-path))
            (pb-line (make-path))
            (p1 (make-path))
            (p2 (make-path))
            (p3 (make-path)))
        (pressable
          (lambda (_) (on-cycle))
          (lambda (h _a _f)
            `(box (width ,width height ,height direction column
                   bg ,(lambda () (if (signal-get h) #xFFFFFF08 0)))
               ,(canvas wf hf
                  (lambda (p w h)
                    (let* ((vec (signal-get spec-sig))
                           (mode (signal-get mode-sig))
                           (n (vector-length vec)))
                      (cond
                        ;; Mode 1: Classic Nune Orange -> Magenta Bars with Peak Caps
                        ((eq? mode 'bars)
                         (let* ((gap 3.0)
                                (bw (/ (- w (* gap (- n 1))) (inexact n))))
                           (let loop ((i 0))
                             (if (< i n)
                                 (let* ((v (max 0.06 (min 1.0 (vector-ref vec i))))
                                        (bh (* v (- h 6.0)))
                                        (x (* i (+ bw gap)))
                                        (y (- h bh))
                                        (col (if (< i 8) NUNE-ORANGE NUNE-MAGENTA)))
                                   (painter-quad! p x y bw bh col 1.0)
                                   (painter-quad! p x (max 0.0 (- y 3.0)) bw 2.0 #xFFFFFFCC 0.0)
                                   (loop (+ i 1)))))))

                        ;; Mode 2: Symmetric Mirrored Waveform Bars
                        ((eq? mode 'mirror)
                         (let* ((mid (* h 0.5))
                                (gap 3.0)
                                (bw (/ (- w (* gap (- n 1))) (inexact n))))
                           (painter-quad! p 0.0 (- mid 0.5) w 1.0 #xFFFFFF22 0.0)
                           (let loop ((i 0))
                             (if (< i n)
                                 (let* ((v (max 0.08 (min 1.0 (vector-ref vec i))))
                                        (half-h (* v (- mid 3.0)))
                                        (x (* i (+ bw gap)))
                                        (col (if (even? i) NUNE-MAGENTA NUNE-ORANGE)))
                                   (painter-quad! p x (- mid half-h) bw (* half-h 2.0) col 2.0)
                                   (loop (+ i 1)))))))

                        ;; Mode 3: Smooth Neon Frequency Curve + Fill
                        ((eq? mode 'curve)
                         (let ((step (/ w (inexact (max 1 (- n 1))))))
                           (path-reset! pb-fill)
                           (path-reset! pb-line)
                           (path-move-to! pb-fill 0.0 h)
                           (let loop ((i 0))
                             (if (< i n)
                                 (let* ((v (max 0.04 (min 1.0 (vector-ref vec i))))
                                        (x (* i step))
                                        (y (- h 4.0 (* v (- h 10.0)))))
                                   (if (= i 0)
                                       (begin
                                         (path-line-to! pb-fill x y)
                                         (path-move-to! pb-line x y))
                                       (begin
                                         (path-line-to! pb-fill x y)
                                         (path-line-to! pb-line x y)))
                                   (loop (+ i 1)))))
                           (path-line-to! pb-fill w h)
                           (path-close! pb-fill)
                           (painter-path! p pb-fill #xED008C38 0.0 #t)
                           (painter-path! p pb-line NUNE-MAGENTA 2.2 #f)
                           (let dot-loop ((i 0))
                             (if (< i n)
                                 (let* ((v (max 0.04 (min 1.0 (vector-ref vec i))))
                                        (x (* i step))
                                        (y (- h 4.0 (* v (- h 10.0)))))
                                   (painter-circle! p x y 2.2 NUNE-ORANGE)
                                   (dot-loop (+ i 1)))))))

                        ;; Mode 4: Concentric Metro Pulse Rings (Bass / Mid / Treble)
                        (else
                         (let* ((cx (* w 0.5))
                                (cy (* h 0.5))
                                (max-r (* (min w h) 0.46))
                                (bass (/ (+ (vector-ref vec 0) (vector-ref vec 1) (vector-ref vec 2)) 3.0))
                                (mid  (/ (+ (vector-ref vec 5) (vector-ref vec 6) (vector-ref vec 7)) 3.0))
                                (high (/ (+ (vector-ref vec 11) (vector-ref vec 12) (vector-ref vec 13)) 3.0)))
                           (let ((r1 (max 6.0 (* max-r (+ 0.35 (* 0.65 bass)))))
                                 (r2 (max 5.0 (* max-r (+ 0.25 (* 0.55 mid)))))
                                 (r3 (max 4.0 (* max-r (+ 0.15 (* 0.45 high))))))
                             (path-reset! p1)
                             (path-reset! p2)
                             (path-reset! p3)
                             (path-arc! p1 cx cy r1 0.0 6.28318)
                             (path-arc! p2 cx cy r2 0.0 6.28318)
                             (path-arc! p3 cx cy r3 0.0 6.28318)
                             (painter-path! p p1 #xF36F21AA 2.5 #f)
                             (painter-path! p p2 #xED008CCC 2.2 #f)
                             (painter-path! p p3 #x00C8FFCC 1.8 #f)
                             (painter-circle! p cx cy (max 3.0 (* 8.0 bass)) NUNE-MAGENTA)))))))))))))

    ;; ---- 5-Band Parametric Equalizer Drawer ---------------------------
    (define EQ-BAND-LABELS '#("60Hz" "230Hz" "910Hz" "3.6k" "14k"))

    (define EQ-PRESETS
      (list
        (cons "Flat"       #(0.0  0.0  0.0  0.0  0.0))
        (cons "Bass Boost" #(6.5  3.5  0.0  1.0  2.0))
        (cons "Vocal"      #(-2.0 1.5  4.5  3.0  1.0))
        (cons "Rock"       #(5.0  2.0 -1.5  3.5  5.5))
        (cons "Jazz"       #(3.0  1.5  2.5  1.5  3.5))
        (cons "Electronic" #(6.0  2.5 -1.0  3.0  6.0))
        (cons "Classical"  #(2.0  0.5  0.0  2.5  4.5))))

    (define (fmt-db v)
      (let ((iv (exact (round v))))
        (string-append (if (> iv 0) "+" "") (number->string iv) "dB")))

    (define (eq-band-slider dark-sig eq-sig band-idx on-change)
      (let ((dragging? (make-signal #f)))
        `(box (width 58 direction column align center gap 8)
           (text (font-size 11.0 font-family mono weight 700 wrap none color ,NUNE-ORANGE)
                 ,(lambda () (fmt-db (vector-ref (signal-get eq-sig) band-idx))))
           ,(canvas 36.0 160.0
              (lambda (p w h)
                (let* ((g (vector-ref (signal-get eq-sig) band-idx))
                       (norm (/ (+ g 12.0) 24.0))
                       (cy (- h 10.0 (* norm (- h 20.0))))
                       (mid (* h 0.5))
                       (tx (- (* w 0.5) 2.0)))
                  ;; Track + center 0dB line
                  (painter-quad! p tx 10.0 4.0 (- h 20.0) (nune-color dark-sig 'border) 2.0)
                  (painter-quad! p 4.0 (- mid 0.5) (- w 8.0) 1.0 #xFFFFFF33 0.0)
                  ;; Active fill from 0dB to thumb
                  (let ((y0 (min mid cy))
                        (fh (abs (- cy mid))))
                    (painter-quad! p tx y0 4.0 (max 2.0 fh)
                                   (if (>= g 0.0) NUNE-MAGENTA NUNE-ORANGE) 2.0))
                  ;; Thumb
                  (painter-circle! p (* w 0.5) cy 7.5 #xFFFFFFFF)
                  (painter-circle! p (* w 0.5) cy 5.0 NUNE-MAGENTA)))
              'cursor 'pointer
              'on-pointer-down
              (lambda (_x y _btn)
                (signal-set! dragging? #t)
                (let* ((norm (max 0.0 (min 1.0 (/ (- 150.0 y) 140.0))))
                       (db (- (* norm 24.0) 12.0)))
                  (on-change band-idx db)))
              'on-pointer-move
              (lambda (_x y)
                (if (untrack (lambda () (signal-get dragging?)))
                    (let* ((norm (max 0.0 (min 1.0 (/ (- 150.0 y) 140.0))))
                           (db (- (* norm 24.0) 12.0)))
                      (on-change band-idx db))))
              'on-pointer-up
              (lambda (_x _y _btn) (signal-set! dragging? #f)))
           (text (font-size 11.0 font-family mono weight 600 wrap none
                  color ,(lambda () (nune-color dark-sig 'muted)))
                 ,(vector-ref EQ-BAND-LABELS band-idx)))))

    (define (build-nune-eq-drawer dark-sig open-sig eq-sig on-set-band on-set-vec)
      `(box (position absolute pos-x 0 pos-y 0 width 0 height 0)
         ,(ui-show open-sig
            (lambda ()
              (let* ((ws (untrack (lambda () (signal-get window-size-signal))))
                     (ww (let ((v (vector-ref ws 0))) (if (> v 0.0) v 1180.0)))
                     (wh (let ((v (vector-ref ws 1))) (if (> v 0.0) v 720.0)))
                     (pw 390.0)
                     (ph 370.0))
                (portal (max 16.0 (- ww pw 24.0)) (max 40.0 (- wh ph 88.0)) pw ph
                  `(box (flex 1 direction column gap 14 padding 20
                         bg ,(lambda () (nune-color dark-sig 'surface))
                         border-width 1.0 border-color ,(lambda () (nune-color dark-sig 'border))
                         shadow-color #x000000BB shadow-blur 28.0)
                     ;; Header
                     (box (direction row align center justify space-between)
                       (box (direction row align center gap 8)
                         (box (width 5 height 16 bg ,NUNE-ORANGE bg2 ,NUNE-MAGENTA grad-dir 0))
                         (text (font-size 14.0 weight 700 wrap none
                                color ,(lambda () (nune-color dark-sig 'text)))
                               "EQUALIZER · 5-BAND DSP"))
                       ,(pressable (lambda (_) (signal-set! open-sig #f))
                          (lambda (h _a _f)
                            `(box (width 26 height 26 align center justify center
                                   bg ,(lambda () (if (signal-get h) (nune-color dark-sig 'hover) 0)))
                               ,(lucide-icon 'x 15 (lambda () (nune-color dark-sig 'muted)))))))
                     ;; Presets Row
                     (box (direction row flex-wrap wrap gap 6)
                       ,@(map (lambda (pr)
                                (pressable (lambda (_) (on-set-vec (cdr pr)))
                                  (lambda (h _a _f)
                                    `(box (height 24 padding (0 9) align center justify center
                                           bg ,(lambda () (if (signal-get h) NUNE-MAGENTA (nune-color dark-sig 'bg)))
                                           border-width 1.0 border-color ,(lambda () (nune-color dark-sig 'border)))
                                       (text (font-size 10.5 weight 600 wrap none
                                              color ,(lambda () (if (signal-get h) #xFFFFFFFF (nune-color dark-sig 'text))))
                                             ,(car pr))))))
                              EQ-PRESETS))
                     ;; 5 Vertical Band Sliders
                     (box (direction row justify space-between align center padding (6 8 0 8))
                       ,(eq-band-slider dark-sig eq-sig 0 on-set-band)
                       ,(eq-band-slider dark-sig eq-sig 1 on-set-band)
                       ,(eq-band-slider dark-sig eq-sig 2 on-set-band)
                       ,(eq-band-slider dark-sig eq-sig 3 on-set-band)
                       ,(eq-band-slider dark-sig eq-sig 4 on-set-band)))))))))
))
