;; NPL Studio — 120Hz Comprehensive Showcase (Prompt D + Addendum E3).
;;
;; Modules:
;;   1. Real-time 120Hz Performance HUD (frame-time sparkline, ms, anims, Idle: 0)
;;   2. Draggable LiquidGlass floating control island (live strength/edge/rim)
;;   3. Interruptible Spring card stack (velocity-injected release) + layout-id tabs
;;   4. Blender-style infinite numeric scrub controls (stiffness, damping, OKLCH hue)
;;   5. 100k virtual-list-lazy Stream + Live WGSL hot-reload sandbox with error bar
;;
;; Run:
;;   ./build/bin/nplc examples/ui/studio_showcase.scm -o /tmp/studio && /tmp/studio
;;   ./build/bin/npli examples/ui/studio_showcase.scm --headless-ppm studio.ppm
;;   ./build/bin/npli examples/ui/studio_showcase.scm --headless-png studio.png

(import (scheme base)
        (scheme file)
        (scheme time)
        (scheme inexact)
        (scheme process-context)
        (scheme write)
        (npl ui)
        (npl ui native)
        (npl ui scene)
        (npl ui canvas)
        (npl ui path)
        (npl ui async)
        (npl thread virtual))

(define seeds (vector #x8B5CF6FF #x10B981FF #xF43F5EFF #xEAB308FF))
(define runtime-mode
  (cond-expand
    (npl-native-linked "nplc")
    (else "npli")))

(define shader-a
  "fn npl_material(in: MaterialIn) -> vec4<f32> {\n  let uv = in.uv;\n  let t = in.p0.x;\n  let a = 0.5 + 0.5 * sin(t + uv.x * 8.0);\n  let b = 0.5 + 0.5 * sin(t * 1.3 + uv.y * 7.0 + uv.x * 4.0);\n  return vec4<f32>(0.12 + 0.35 * a, 0.10 + 0.22 * b, 0.42 + 0.45 * a, 1.0);\n}\n")
(define shader-b
  "fn npl_material(in: MaterialIn) -> vec4<f32> {\n  let uv = in.uv;\n  let t = in.p0.x;\n  let a = 0.5 + 0.5 * sin(t * 0.9 + uv.y * 9.0);\n  let b = 0.5 + 0.5 * sin(t * 1.4 + uv.x * 6.0);\n  return vec4<f32>(0.55 + 0.35 * a, 0.18 + 0.30 * b, 0.16 + 0.28 * a, 1.0);\n}\n")

(define headless?
  (and (pair? (command-line))
       (pair? (cdr (command-line)))
       (let ((mode (cadr (command-line))))
         (or (string=? mode "--headless-ppm")
             (string=? mode "--headless-ppm-2x")
             (string=? mode "--headless-png")
             (string=? mode "--headless-png-2x")))))

(define material-result (if headless? "" (ui-shader-compile shader-a)))
(define material-id (if (integer? material-result) material-result 0))

;; Convert hue degrees [0, 360) at vivid saturation/value to 0xRRGGBBFF.
(define (hue->rgba-hex deg)
  (let* ((h (let ((m (- deg (* 360.0 (floor (/ deg 360.0))))))
              (if (< m 0.0) (+ m 360.0) m)))
         (c 0.72)
         (x (* c (- 1.0 (abs (- (let ((q (/ h 60.0))) (- q (* 2.0 (floor (/ q 2.0))))) 1.0)))))
         (m 0.18))
    (let-values (((r1 g1 b1)
                  (cond
                    ((< h 60.0)  (values c x 0.0))
                    ((< h 120.0) (values x c 0.0))
                    ((< h 180.0) (values 0.0 c x))
                    ((< h 240.0) (values 0.0 x c))
                    ((< h 300.0) (values x 0.0 c))
                    (else        (values c 0.0 x)))))
      (let ((r (exact (round (* 255.0 (+ r1 m)))))
            (g (exact (round (* 255.0 (+ g1 m)))))
            (b (exact (round (* 255.0 (+ b1 m))))))
        (+ (* r 16777216) (* g 65536) (* b 256) 255)))))

(define (format-tenth x)
  (let* ((t (exact (round (* 10.0 x))))
         (w (quotient t 10))
         (f (abs (modulo t 10))))
    (string-append (number->string w) "." (number->string f))))

(define (label text)
  `(text (font-size 11.0 weight 700 color ,(lambda () (theme-token 'text-muted)))
         ,text))

(define (quick-actions toast-msg)
  (map (lambda (name)
         (ui-button name
                    (lambda (_) (signal-set! toast-msg (string-append name " complete")))
                    'ghost 'sm))
       '("Build" "Run" "Format")))

(define (wave-path w h t)
  (let ((p (make-path))
        (mid (/ h 2.0)))
    (path-move-to! p 0.0 mid)
    (let loop ((x 0.0))
      (if (<= x w)
          (begin
            (path-line-to! p x (+ mid (* 32.0
                                          (sin (+ (* x 0.035) t))
                                          (sin (+ (* x 0.011) (* t 0.4))))))
            (loop (+ x 4.0)))))
    p))

;; Blender-style infinite numeric scrubber (canvas + horizontal drag).
(define (numeric-scrubber title sig lo hi step unit)
  (let ((dragging #f)
        (start-x 0.0)
        (start-val 0.0))
    (canvas 220 30
      (lambda (p w h)
        (let* ((v (signal-get sig))
               (frac (max 0.0 (min 1.0 (/ (- v lo) (max 0.001 (- hi lo)))))))
          (painter-quad! p 0 0 w h (theme-token 'surface-alt) 7.0)
          (painter-quad! p 0 0 (* w frac) h (theme-token 'accent-subtle) 7.0)
          (painter-text! p title 10.0 7.0 11.0 (theme-token 'text-muted) 110.0)
          (painter-text! p (string-append (format-tenth v) unit)
                         (- w 68.0) 7.0 11.0 (theme-token 'text) 62.0)))
      'radius 7.0 'clip #t 'cursor 'ew-resize
      'on-pointer-down
      (lambda (x y btn)
        (set! dragging #t)
        (set! start-x x)
        (set! start-val (untrack (lambda () (signal-get sig)))))
      'on-pointer-move
      (lambda (x y)
        (if dragging
            (let* ((dx (- x start-x))
                   (next (max lo (min hi (+ start-val (* dx step))))))
              (signal-set! sig next))))
      'on-pointer-up
      (lambda (x y btn)
        (set! dragging #f)))))

;; Minimal stored-deflate PNG writer (zero external dependencies).
(define crc32-tables #f)
(define (ensure-crc32-tables!)
  (if (not crc32-tables)
      (let ((xor8 (make-bytevector 65536 0))
            (t0 (make-bytevector 256 0))
            (t1 (make-bytevector 256 0))
            (t2 (make-bytevector 256 0))
            (t3 (make-bytevector 256 0)))
        (let a-loop ((a 0))
          (if (< a 256)
              (let b-loop ((b 0))
                (if (< b 256)
                    (let x-loop ((aa a) (bb b) (m 1) (acc 0))
                      (if (>= m 256)
                          (begin
                            (bytevector-u8-set! xor8 (+ (* a 256) b) acc)
                            (b-loop (+ b 1)))
                          (x-loop (quotient aa 2) (quotient bb 2) (* m 2)
                                  (+ acc (if (= (modulo aa 2) (modulo bb 2)) 0 m)))))
                    (a-loop (+ a 1))))))
        (let i-loop ((i 0))
          (if (< i 256)
              (let bit ((k 0) (v i))
                (if (= k 8)
                    (begin
                      (bytevector-u8-set! t0 i (modulo v 256))
                      (bytevector-u8-set! t1 i (modulo (quotient v 256) 256))
                      (bytevector-u8-set! t2 i (modulo (quotient v 65536) 256))
                      (bytevector-u8-set! t3 i (modulo (quotient v 16777216) 256))
                      (i-loop (+ i 1)))
                    (let ((odd (= (modulo v 2) 1))
                          (h (quotient v 2)))
                      (bit (+ k 1)
                           (if odd
                               (let ((b0 (bytevector-u8-ref xor8 (+ (* (modulo h 256) 256) #x20)))
                                     (b1 (bytevector-u8-ref xor8 (+ (* (modulo (quotient h 256) 256) 256) #x83)))
                                     (b2 (bytevector-u8-ref xor8 (+ (* (modulo (quotient h 65536) 256) 256) #xB8)))
                                     (b3 (bytevector-u8-ref xor8 (+ (* (modulo (quotient h 16777216) 256) 256) #xED))))
                                 (+ b0 (* b1 256) (* b2 65536) (* b3 16777216)))
                               h)))))))
        (set! crc32-tables (vector xor8 t0 t1 t2 t3))))
  crc32-tables)

(define (crc32-bytes bv start len)
  (let* ((tbl (ensure-crc32-tables!))
         (xor8 (vector-ref tbl 0))
         (t0 (vector-ref tbl 1))
         (t1 (vector-ref tbl 2))
         (t2 (vector-ref tbl 3))
         (t3 (vector-ref tbl 4))
         (end (+ start len)))
    (let loop ((i start) (c0 255) (c1 255) (c2 255) (c3 255))
      (if (>= i end)
          (+ (- 255 c0)
             (* (- 255 c1) 256)
             (* (- 255 c2) 65536)
             (* (- 255 c3) 16777216))
          (let* ((idx (bytevector-u8-ref xor8 (+ (* c0 256) (bytevector-u8-ref bv i))))
                 (nc0 (bytevector-u8-ref xor8 (+ (* c1 256) (bytevector-u8-ref t0 idx))))
                 (nc1 (bytevector-u8-ref xor8 (+ (* c2 256) (bytevector-u8-ref t1 idx))))
                 (nc2 (bytevector-u8-ref xor8 (+ (* c3 256) (bytevector-u8-ref t2 idx))))
                 (nc3 (bytevector-u8-ref t3 idx)))
            (loop (+ i 1) nc0 nc1 nc2 nc3))))))

(define (write-be32 port n)
  (write-u8 (modulo (quotient n 16777216) 256) port)
  (write-u8 (modulo (quotient n 65536) 256) port)
  (write-u8 (modulo (quotient n 256) 256) port)
  (write-u8 (modulo n 256) port))

(define (write-png-chunk port type-str data)
  (let* ((len (bytevector-length data))
         (tb (string->utf8 type-str))
         (buf (make-bytevector (+ 4 len) 0)))
    (bytevector-copy! buf 0 tb 0 4)
    (bytevector-copy! buf 4 data 0 len)
    (write-be32 port len)
    (write-bytevector buf port)
    (write-be32 port (crc32-bytes buf 0 (+ 4 len)))))

(define (write-headless-png path pw ph rgba)
  (let* ((row-bytes (+ 1 (* pw 4)))
         (raw (make-bytevector (* ph row-bytes) 0)))
    (let loop ((y 0))
      (if (< y ph)
          (begin
            (bytevector-u8-set! raw (* y row-bytes) 0)
            (bytevector-copy! raw (+ (* y row-bytes) 1)
                              rgba (* y pw 4) (* (+ y 1) pw 4))
            (loop (+ y 1)))))
    ;; Adler-32 over raw scanlines
    (let ((adler
           (let loop ((i 0) (s1 1) (s2 0))
             (if (>= i (bytevector-length raw))
                 (+ (* s2 65536) s1)
                 (let* ((ns1 (modulo (+ s1 (bytevector-u8-ref raw i)) 65521))
                        (ns2 (modulo (+ s2 ns1) 65521)))
                   (loop (+ i 1) ns1 ns2))))))
      ;; Stored-block zlib stream (max 65535 bytes per block)
      (let* ((total (bytevector-length raw))
             (blocks (max 1 (quotient (+ total 65534) 65535)))
             (zlen (+ 2 (* blocks 5) total 4))
             (zbuf (make-bytevector zlen 0)))
        (bytevector-u8-set! zbuf 0 #x78)
        (bytevector-u8-set! zbuf 1 #x01)
        (let loop ((off 0) (zoff 2))
          (if (< off total)
              (let* ((chunk (min 65535 (- total off)))
                     (last? (>= (+ off chunk) total))
                     (nlen (- 65535 chunk)))
                (bytevector-u8-set! zbuf zoff (if last? 1 0))
                (bytevector-u8-set! zbuf (+ zoff 1) (modulo chunk 256))
                (bytevector-u8-set! zbuf (+ zoff 2) (quotient chunk 256))
                (bytevector-u8-set! zbuf (+ zoff 3) (modulo nlen 256))
                (bytevector-u8-set! zbuf (+ zoff 4) (quotient nlen 256))
                (bytevector-copy! zbuf (+ zoff 5) raw off (+ off chunk))
                (loop (+ off chunk) (+ zoff 5 chunk)))))
        (let ((tail (- zlen 4)))
          (bytevector-u8-set! zbuf tail (modulo (quotient adler 16777216) 256))
          (bytevector-u8-set! zbuf (+ tail 1) (modulo (quotient adler 65536) 256))
          (bytevector-u8-set! zbuf (+ tail 2) (modulo (quotient adler 256) 256))
          (bytevector-u8-set! zbuf (+ tail 3) (modulo adler 256)))
        (let ((port (open-binary-output-file path))
              (ihdr (make-bytevector 13 0)))
          (write-bytevector #u8(137 80 78 71 13 10 26 10) port)
          (bytevector-u8-set! ihdr 0 (modulo (quotient pw 16777216) 256))
          (bytevector-u8-set! ihdr 1 (modulo (quotient pw 65536) 256))
          (bytevector-u8-set! ihdr 2 (modulo (quotient pw 256) 256))
          (bytevector-u8-set! ihdr 3 (modulo pw 256))
          (bytevector-u8-set! ihdr 4 (modulo (quotient ph 16777216) 256))
          (bytevector-u8-set! ihdr 5 (modulo (quotient ph 65536) 256))
          (bytevector-u8-set! ihdr 6 (modulo (quotient ph 256) 256))
          (bytevector-u8-set! ihdr 7 (modulo ph 256))
          (bytevector-u8-set! ihdr 8 8)  ;; bit depth
          (bytevector-u8-set! ihdr 9 6)  ;; RGBA
          (write-png-chunk port "IHDR" ihdr)
          (write-png-chunk port "IDAT" zbuf)
          (write-png-chunk port "IEND" #u8())
          (close-port port))))))

(define (make-studio)
  (let* ((accent-idx (make-signal 0))
         (hue-sig (make-signal 258.0))
         (custom-hue? (make-signal #f))
         (mode-sig (make-signal 'dark))
         (tab-idx (make-signal 0))
         (inspector-tab (make-signal 0))
         (stiffness-sig (make-signal 380.0))
         (damping-sig (make-signal 28.0))
         (glass-strength (make-signal 1.0))
         (glass-edge (make-signal 20.0))
         (glass-disp (make-signal 0.5))
         (island-x (make-signal 360.0))
         (island-y (make-signal 680.0))
         (island-dragging #f)
         (island-dx 0.0)
         (island-dy 0.0)
         (card-order (make-signal 0))
         (card-dragging #f)
         (card-start-x 0.0)
         (card-last-x 0.0)
         (card-vel-x 0.0)
         (opacity (make-signal 0.86))
         (snap (make-signal #t))
         (grid (make-signal #t))
         (preset (make-signal "Production"))
         (dialog-open (make-signal #f))
         (toast-msg (make-signal ""))
         (shader-err (make-signal ""))
         (wave-t (make-signal 0.0))
         (hud-sig (make-signal (list 0.0 0 '(0.8 1.1 0.9 1.3 1.0 0.9 1.2 1.0))))
         (shader-variant (make-signal 0))
         (shader-src (make-text-buffer shader-a #t))
         (name (make-text-buffer "untitled.npl"))
         (code (make-text-buffer
                 "(define (compose f g)\n  (lambda (x) (f (g x))))\n\n(define inc (lambda (x) (+ x 1)))\n(define double (lambda (x) (* x 2)))\n\n((compose inc double) 20) ; => 41"
                 #t))
         (rows (make-signal
                 (list (list "app.npl" "12.4 KB" "ready")
                       (list "scene.sld" "8.1 KB" "ready")
                       (list "theme.sld" "4.7 KB" "warn")
                       (list "build.log" "31 KB" "error"))))
         (columns '(("File" 130) ("Size" 70) ("State" 70))))

    ;; Live WGSL material canvas.
    (define material-canvas
      (if headless?
          `(box (width 320 height 108 radius 8 bg #x241844FF))
          (canvas 320 108
            (lambda (p w h)
              (let ((t (signal-get wave-t))
                    (warm? (= (signal-get shader-variant) 1)))
                (if (> material-id 0)
                    (painter-shader! p material-id 0 0 w h
                                     (list t 0.0 0.0 0.0)
                                     (list 0.0 0.0 0.0 0.0)
                                     (list 0.0 0.0 0.0 0.0)
                                     (list 0.0 0.0 0.0 0.0))
                    (painter-quad! p 0 0 w h (if warm? #x5A2438FF #x241844FF) 8.0))
                (painter-text! p (if warm? "B" "A") 10.0 8.0 12.0 #xFFFFFFFF 20.0)))
            'radius 8.0 'clip #t)))

    ;; Vector waveform canvas, repainted by the wave clock.
    (define wave-canvas
      (if headless?
          `(box (width 320 height 92 radius 8 bg #x101826FF))
          (canvas 320 92
            (lambda (p w h)
              (painter-quad! p 0 0 w h #x101826FF 8.0)
              (let loop ((y 18.0))
                (if (< y h)
                    (begin
                      (painter-line! p 0 y w y 1.0 #xFFFFFF10)
                      (loop (+ y 18.0)))))
              (painter-path! p (wave-path w h (signal-get wave-t))
                             #x8EF0C2FF 2.0 #f)
              (painter-text! p "signal" 10.0 6.0 10.0 #x9FB0C8FF 80.0)
              (painter-text! p "120Hz"
                             10.0 (- h 18.0) 10.0 #x8EF0C2FF 80.0))
            'radius 8.0 'clip #t)))

    ;; 120Hz Performance HUD: real-time sparkline + ms + anims + Idle: 0 + mode.
    (define hud-canvas
      (canvas 210 34
        (lambda (p w h)
          (painter-quad! p 0 0 w h #x101826FF 7.0)
          (let* ((v (signal-get hud-sig))
                 (ms (car v))
                 (anims (cadr v))
                 (hist (list-ref v 2))
                 (spark (make-path)))
            (if (pair? hist)
                (let loop ((xs hist) (i 0))
                  (if (pair? xs)
                      (let ((sx (+ 136.0 (* i 8.0)))
                            (sy (- h 4.0 (min 24.0 (* (car xs) 1.5)))))
                        (if (= i 0)
                            (path-move-to! spark sx sy)
                            (path-line-to! spark sx sy))
                        (loop (cdr xs) (+ i 1))))))
            (painter-path! p spark #x8EF0C2FF 1.5 #f)
            (painter-text! p
                           (string-append (format-tenth ms) "ms · " runtime-mode)
                           8.0 4.0 10.0 #x8EF0C2FF 124.0)
            (painter-text! p
                           (string-append "anims " (number->string anims) " · Idle:0")
                           8.0 18.0 10.0 #x9FB0C8FF 124.0)))
        'radius 7.0 'clip #t))

    ;; Interruptible Spring card stack node (drag + velocity-injected release).
    (define spring-card
      (mount-vnode
        `(box (width 280 height 130 radius 14 direction column justify center gap 6 padding 16
               bg ,(lambda () (theme-token 'accent))
               shadow-color #x00000055 shadow-blur 20.0
               cursor pointer
               on-mouse-down
               ,(lambda (x y btn)
                  (set! card-dragging #t)
                  (set! card-start-x x)
                  (set! card-last-x x)
                  (set! card-vel-x 0.0)
                  'stop)
               on-mouse-move
               ,(lambda (x y)
                  (if card-dragging
                      (let ((dx (- x card-start-x)))
                        (set! card-vel-x (* (- x card-last-x) 60.0))
                        (set! card-last-x x)
                        (node-transform-set! spring-card dx 0.0 1.02 1.02 1.0))))
               on-mouse-up
               ,(lambda (x y btn)
                  (if card-dragging
                      (let ((k (untrack (lambda () (signal-get stiffness-sig))))
                            (d (untrack (lambda () (signal-get damping-sig))))
                            (dx (- x card-start-x)))
                        (set! card-dragging #f)
                        (if (> (abs dx) 90.0)
                            (signal-update! card-order (lambda (n) (modulo (+ n 1) 3))))
                        (node-animate-spring-vel! spring-card 0 0.0 card-vel-x k d)
                        (node-animate-spring! spring-card 2 1.0 k d)))
                  'stop))
           (text (font-size 16.0 weight 800 color ,(lambda () (theme-token 'accent-text)))
                 ,(lambda ()
                    (vector-ref #("Card 1 · RK4 Spring" "Card 2 · Velocity Throw" "Card 3 · Interruptible")
                                (signal-get card-order))))
           (text (font-size 12.0 color ,(lambda () (theme-token 'accent-text)))
                 "Drag horizontally & release to throw with velocity"))))

    ;; Draggable LiquidGlass floating control island.
    (define glass-island
      (mount-vnode
        `(box (position absolute
               x ,(lambda () (signal-get island-x))
               y ,(lambda () (signal-get island-y))
               width 360 height 62 direction row align center gap 8 padding (8 12)
               radius 24.0
               glass ,(not headless?)
               glass-strength ,(lambda () (signal-get glass-strength))
               glass-edge ,(lambda () (signal-get glass-edge))
               glass-dispersion ,(lambda () (signal-get glass-disp))
               glass-tint #xFFFFFF20 glass-rim #xCCFFFFFF
               bg ,(if headless? #xCC1A1F2EFF 0)
               border-width 1.0 border-color #xFFFFFF33
               shadow-color #x00000066 shadow-blur 18.0
               cursor pointer
               on-mouse-down
               ,(lambda (x y btn)
                  (set! island-dragging #t)
                  (set! island-dx (- x (untrack (lambda () (signal-get island-x)))))
                  (set! island-dy (- y (untrack (lambda () (signal-get island-y)))))
                  (node-oscillate-stop! glass-island 1)
                  'stop)
               on-mouse-move
               ,(lambda (x y)
                  (if island-dragging
                      (begin
                        (signal-set! island-x (max 8.0 (- x island-dx)))
                        (signal-set! island-y (max 64.0 (- y island-dy))))))
               on-mouse-up
               ,(lambda (x y btn)
                  (set! island-dragging #f)
                  'stop))
           (box (width 28 height 28 radius 14 align center justify center
                  bg ,(lambda () (theme-token 'accent)))
             (text (font-size 11.0 weight 800 color #xFFFFFFFF) "G"))
           (box (direction column gap 2)
             (text (font-size 11.0 weight 700 color #xFFFFFFFF) "Glass Island (Drag)")
             (text (font-size 10.0 color #xD9E6FFFF)
                   ,(lambda ()
                      (string-append "str " (format-tenth (signal-get glass-strength))
                                     " · edge " (format-tenth (signal-get glass-edge))))))
           (box (flex 1))
           ,(ui-button "Reset"
                       (lambda (_)
                         (signal-set! island-x 360.0)
                         (signal-set! island-y 680.0))
                       'ghost 'sm))))

    (define center-content
      (if headless?
          `(box (flex 1 direction column gap 8 padding 12)
             (text (font-size 14.0 weight 700 color ,(lambda () (theme-token 'text)))
                   "NPL Studio — 120Hz GPU Showcase")
             (text (font-size 11.0 color ,(lambda () (theme-token 'text-muted)))
                   "Editor · Physics Spring Stack · Blender Scrubbers · 100k Stream · Live WGSL"))
          (ui-tabs
            (list
              (cons "Editor"
                    (lambda ()
                      `(box (flex 1 height 430)
                         ,(ui-split-pane
                            `(box (flex 1 direction column gap 6
                                   padding 10 radius 8 clip #t
                                   bg ,(lambda () (theme-token 'surface-alt)))
                               (box (direction row align center justify between)
                                 (text (font-size 12.0 weight 700
                                        color ,(lambda () (theme-token 'text)))
                                       "compose.npl")
                                 ,(ui-button "Run"
                                             (lambda (_)
                                               (signal-set! toast-msg "Build passed"))
                                             'primary 'sm))
                               ,(ui-text-area code "Code"))
                            `(box (flex 1 direction column gap 8 padding 12 radius 8
                                   bg ,(lambda () (theme-token 'surface))
                                   border-width 1.0
                                   border-color ,(lambda () (theme-token 'border)))
                               (box (direction row align center justify between)
                                 (text (font-size 12.0 weight 700
                                        color ,(lambda () (theme-token 'text)))
                                       "Preview")
                                 ,(ui-button "Reload shader"
                                             (lambda (_)
                                               (let* ((next (if (= (signal-get shader-variant) 0) 1 0))
                                                      (src (if (= next 0) shader-a shader-b)))
                                                 (if (> material-id 0)
                                                     (let ((r (ui-shader-reload! material-id src)))
                                                       (if (string? r)
                                                           (begin
                                                             (signal-set! shader-err r)
                                                             (signal-set! toast-msg "Shader reload failed"))
                                                           (begin
                                                             (signal-set! shader-err "")
                                                             (signal-set! shader-variant next)
                                                             (signal-set! toast-msg "Shader reloaded"))))
                                                     (signal-set! toast-msg "Material unavailable"))))
                                             'secondary 'sm))
                               ,material-canvas
                               (text (font-size 10.0 color ,(lambda () (theme-token 'text-muted)))
                                     "WGSL material · hot reload")
                               ,wave-canvas
                               (text (font-size 10.0 color ,(lambda () (theme-token 'text-muted)))
                                     "Canvas waveform · vector path"))
                            0.52))))
              (cons "Physics"
                    (lambda ()
                      `(box (flex 1 direction column gap 14 padding 14 radius 8
                             bg ,(lambda () (theme-token 'surface))
                             border-width 1.0
                             border-color ,(lambda () (theme-token 'border)))
                         (text (font-size 14.0 weight 700 color ,(lambda () (theme-token 'text)))
                               "Interruptible RK4 Spring Stack & Blender Scrubbers")
                         (box (direction row gap 18 align center)
                           ,spring-card
                           (box (direction column gap 8)
                             ,(numeric-scrubber "Stiffness" stiffness-sig 80.0 900.0 2.0 "")
                             ,(numeric-scrubber "Damping" damping-sig 6.0 80.0 0.25 "")
                             ,(numeric-scrubber "OKLCH Hue" hue-sig 0.0 359.0 1.0 "°")
                             ,(ui-button "Use Hue Seed"
                                         (lambda (_) (signal-set! custom-hue? #t))
                                         'secondary 'sm)))
                         (box (direction row gap 12 align center)
                           ,(label "GLASS ISLAND")
                           ,(numeric-scrubber "Strength" glass-strength 0.0 2.0 0.01 "")
                           ,(numeric-scrubber "Edge" glass-edge 4.0 48.0 0.2 "px")))))
              (cons "Data"
                    (lambda ()
                      `(box (flex 1 direction column gap 10)
                         ,(ui-data-table columns rows 220.0)
                         (box (direction column gap 4 padding 10 radius 8
                                bg ,(lambda () (theme-token 'surface)))
                           (text (font-size 12.0 color ,(lambda () (theme-token 'success)))
                                 "+ (define (compose f g) (lambda (x) (f (g x))))")
                           (text (font-size 12.0 color ,(lambda () (theme-token 'danger)))
                                 "- (define (old-compose f g) ...)")))))
              (cons "Stream"
                    (lambda ()
                      `(box (flex 1 direction column)
                         ,(virtual-list-lazy
                            100000
                            (lambda (idx)
                              (list idx (string-append "event #" (number->string idx)
                                                       " · 120Hz virtualized stream")))
                            24.0 380.0
                            (lambda (idx item)
                              `(box (height 24 direction row align center padding (0 12)
                                     bg ,(lambda ()
                                           (if (= (modulo idx 2) 0)
                                               (theme-token 'surface)
                                               (theme-token 'surface-alt))))
                                 (text (font-size 12.0 wrap none
                                        color ,(lambda () (theme-token 'text-muted)))
                                       ,(cadr item))))
                            (lambda (item) (car item)))))))
            tab-idx)))

    ;; Live OKLCH theme derivation from mode + accent seed / Hue scrubber.
    (create-effect
      (lambda ()
        (let ((accent (if (signal-get custom-hue?)
                          (hue->rgba-hex (signal-get hue-sig))
                          (vector-ref seeds (signal-get accent-idx)))))
          (set-theme!
            (make-theme-from-seed
              'mode (signal-get mode-sig)
              'accent accent
              'surface-material 'solid)))))

    ;; Scheme-side wave & HUD clock; C oscillator keeps glass island floating during resize.
    (if (not headless?)
        (let ((running #t)
              (last-j (current-jiffy)))
          (on-cleanup (lambda () (set! running #f)))
          (ui-spawn-async
            (lambda ()
              (let loop ()
                (if running
                    (begin
                      (virtual-thread-sleep! 0.033)
                      (ui-enqueue-main!
                        (lambda ()
                          (let* ((now (current-jiffy))
                                 (ms (* 1000.0 (/ (- now last-j)
                                                  (inexact (jiffies-per-second)))))
                                 (prev (untrack (lambda () (signal-get hud-sig))))
                                 (old-hist (list-ref prev 2))
                                 (next-hist (if (>= (length old-hist) 8)
                                                (append (cdr old-hist) (list ms))
                                                (append old-hist (list ms)))))
                            (signal-set! hud-sig
                                         (list ms (ui-scene-active-anims) next-hist))
                            (set! last-j now))
                          (signal-update! wave-t (lambda (v) (+ v 0.033)))))
                      (loop)))))
            #f)))

    (if (not headless?)
        (node-oscillate! glass-island 1 0.0 6.0 0.6 0.0))

    `(box (flex 1 direction column bg ,(lambda () (theme-token 'bg)))

       ;; Header
       (box ,(append (tw 'flex-row 'items-center 'gap-3 'px-4
                         'bg-surface-alt 'border-default)
                     (list 'height 56.0 'border-width 1.0))
         (box (width 30 height 30 radius 8 align center justify center
                bg ,(lambda () (theme-token 'accent)))
           (text (font-size 16.0 weight 800 color #xFFFFFFFF) "N"))
         (box (direction column gap 1)
           (text (font-size 15.0 weight 700 color ,(lambda () (theme-token 'text)))
                 "NPL Studio")
           (text (font-size 11.0 color ,(lambda () (theme-token 'text-muted)))
                 "workspace · compose.npl"))
         (box (flex 1))
         ,hud-canvas
         (box (width 320)
           ,(ui-tabs
             (list (cons "Editor" (lambda () `(box (height 0))))
                   (cons "Physics" (lambda () `(box (height 0))))
                   (cons "Data" (lambda () `(box (height 0))))
                   (cons "Stream" (lambda () `(box (height 0)))))
             tab-idx
             'segmented))
         ,(ui-button
            (lambda () (if (eq? (signal-get mode-sig) 'dark) "Light" "Dark"))
            (lambda (_)
              (signal-set! mode-sig
                           (if (eq? (signal-get mode-sig) 'dark) 'light 'dark)))
            'secondary 'sm)
         ,(ui-button "Share" (lambda (_) (signal-set! dialog-open #t)) 'primary 'sm))

       ;; Body
       (box (flex 1 direction row align stretch)

         ;; Sidebar
         (box ,(append (tw 'flex-col 'gap-2 'p-3 'bg-surface 'border-default)
                       (list 'width 228.0 'border-width 1.0))
           (box (direction row align center justify between)
             ,(label "WORKSPACE")
             ,(ui-button "New"
                         (lambda (_) (signal-set! toast-msg "Created file"))
                         'ghost 'sm))
           ,(ui-tree-view
             '(("compose" (("src" (("app.npl" ())
                                   ("scene.sld" ())
                                   ("theme.sld" ())))
                           ("examples" (("studio_showcase.scm" ())))))
               ("build" (("app" ()))))
             (lambda (item-name)
               (signal-set! toast-msg (string-append "Selected " item-name))))
           (box (height 1 bg ,(lambda () (theme-token 'border))))
           ,(label "QUICK ACTIONS")
           ,@(quick-actions toast-msg)
           (box (flex 1))
           (box ,(append (tw 'flex-col 'gap-1 'p-3 'rounded-lg
                             'bg-surface-alt 'border-default)
                         (list 'border-width 1.0))
             (text (font-size 12.0 weight 700 color ,(lambda () (theme-token 'text)))
                   "Session")
             (text (font-size 11.0 color ,(lambda () (theme-token 'text-muted)))
                   "120 Hz · GPU backend")))

         ;; Center
         (box (flex 1 direction column gap 8 padding 12)
           ,center-content
           (box (height 1 bg ,(lambda () (theme-token 'border))))
           (text (font-size 11.0 color ,(lambda () (theme-token 'text-muted)))
                 "Ln 7 · UTF-8 · NPL"))

         ;; Inspector
         (box ,(append (tw 'flex-col 'gap-3 'p-3 'bg-surface 'border-default)
                       (list 'width 286.0 'border-width 1.0))
           (box (direction row align center justify between)
             ,(label "INSPECTOR")
             ,(ui-icon 3 14 (lambda () (theme-token 'text-muted))))
           ,(ui-tabs
             (list (cons "Props"
                         (lambda ()
                           `(box (direction column gap 10)
                              (box (direction column gap 4)
                                (text (font-size 12.0 color ,(lambda () (theme-token 'text-muted)))
                                      "name")
                                ,(ui-text-input name "File name"))
                              (box (direction column gap 4)
                                (text (font-size 12.0 color ,(lambda () (theme-token 'text-muted)))
                                      "preset")
                                ,(ui-select '("Production" "Preview" "Debug") preset))
                              (text (font-size 12.0 color ,(lambda () (theme-token 'text-muted)))
                                    "opacity")
                              ,(ui-slider opacity 0.2 1.0 220.0)
                              ,(ui-checkbox "Snap to grid" snap)
                              (box (direction row align center gap 10)
                                (text (font-size 12.0 color ,(lambda () (theme-token 'text-muted)))
                                      "grid overlay")
                                ,(ui-switch grid)))))
                   (cons "Shader"
                         (lambda ()
                           `(box (direction column gap 6)
                              (text (font-size 11.0 color ,(lambda () (theme-token 'text-muted)))
                                    "fn npl_material(in: MaterialIn)")
                              ,(ui-text-area shader-src "WGSL")
                              ,(ui-button "Apply shader"
                                          (lambda (_)
                                            (let ((r (ui-shader-reload!
                                                      material-id
                                                      (text-buffer-text shader-src))))
                                              (if (string? r)
                                                  (begin
                                                    (signal-set! shader-err r)
                                                    (signal-set! toast-msg "Shader compile error"))
                                                  (begin
                                                    (signal-set! shader-err "")
                                                    (signal-set! toast-msg "Shader applied")))))
                                          'primary 'sm)
                              ,(ui-show
                                 (lambda () (> (string-length (signal-get shader-err)) 0))
                                 (lambda ()
                                   `(box (padding 6 radius 6 bg #xDC262633
                                          border-width 1.0 border-color #xF87171FF)
                                      (text (font-size 10.0 color #xFCA5A5FF)
                                            ,(lambda () (signal-get shader-err)))))))))
                   (cons "Layer"
                         (lambda ()
                           `(box (direction column gap 8)
                              ,(ui-text-area code "Layer notes")
                              (text (font-size 11.0 color ,(lambda () (theme-token 'text-muted)))
                                    "Selected: compose.npl")))))
             inspector-tab
             'segmented)
           (box (height 1 bg ,(lambda () (theme-token 'border))))
           ,(label "ACCENT")
           (box (direction row gap 8)
             ,@(map (lambda (i)
                      `(box (width 26 height 26 radius 7
                             bg ,(vector-ref seeds i)
                             border-width 2
                             border-color ,(lambda ()
                                             (if (and (not (signal-get custom-hue?))
                                                      (= i (signal-get accent-idx)))
                                                 #xFFFFFFFF 0))
                             cursor pointer
                             on-click ,(lambda (_)
                                         (signal-set! custom-hue? #f)
                                         (signal-set! accent-idx i)
                                         'stop))))
                    (list 0 1 2 3)))
           (box (flex 1))
           ,(ui-button "Export…"
                       (lambda (_) (signal-set! toast-msg "Exported bundle"))
                       'primary)))

       ;; Status bar
       (box (height 28 direction row align center gap 12 padding (0 14)
              bg ,(lambda () (theme-token 'surface-alt))
              border-width 1.0
              border-color ,(lambda () (theme-token 'border)))
         (box (width 6 height 6 radius 3 bg ,(lambda () (theme-token 'success))))
         (text (font-size 11.0 color ,(lambda () (theme-token 'text-muted)))
               "Ready · 0 errors · 1 warning")
         (box (flex 1))
         (text (font-size 11.0 color ,(lambda () (theme-token 'text-muted)))
               "NPL · wgpu native"))

       ,glass-island

       ,(ui-dialog dialog-open "Share workspace"
          (lambda ()
            `(box (direction column gap 10)
               (text (font-size 14.0 color ,(lambda () (theme-token 'text)))
                     "Create a read-only link to this workspace?")
               (box (direction row gap 8 justify end)
                 ,(ui-button "Cancel"
                             (lambda (_) (signal-set! dialog-open #f))
                             'ghost)
                 ,(ui-button "Create link"
                             (lambda (_)
                               (signal-set! dialog-open #f)
                               (signal-set! toast-msg "Link copied to clipboard"))
                             'primary))))
          (lambda () (signal-set! dialog-open #f)))
       ,(ui-toast toast-msg 'success))))

(let ((args (command-line)))
  (if (and (pair? (cdr args))
           (let ((mode (cadr args)))
             (or (string=? mode "--headless-ppm")
                 (string=? mode "--headless-ppm-2x")
                 (string=? mode "--headless-png")
                 (string=? mode "--headless-png-2x"))))
      (let* ((mode (cadr args))
             (png? (or (string=? mode "--headless-png")
                       (string=? mode "--headless-png-2x")))
             (scale (if (or (string=? mode "--headless-ppm-2x")
                            (string=? mode "--headless-png-2x"))
                        2 1))
             (out-path (if (pair? (cddr args))
                           (list-ref args 2)
                           (if png? "studio_showcase.png" "studio_showcase.ppm")))
             (pw (* 960 scale))
             (ph (* 640 scale))
             (rgba (ui-run-headless-frame 960 640 make-studio (inexact scale))))
        (if png?
            (write-headless-png out-path pw ph rgba)
            (let ((port (open-binary-output-file out-path)))
              (write-bytevector
                (string->utf8 (string-append "P6\n" (number->string pw) " "
                                             (number->string ph) "\n255\n")) port)
              (let ((rgb (make-bytevector (* pw ph 3) 0)))
                (let loop ((i 0) (j 0))
                  (if (< i (* pw ph 4))
                      (begin
                        (bytevector-u8-set! rgb j (bytevector-u8-ref rgba i))
                        (bytevector-u8-set! rgb (+ j 1) (bytevector-u8-ref rgba (+ i 1)))
                        (bytevector-u8-set! rgb (+ j 2) (bytevector-u8-ref rgba (+ i 2)))
                        (loop (+ i 4) (+ j 3)))))
                (write-bytevector rgb port))
              (close-port port)))
        (display "Wrote headless render to ") (display out-path) (newline))
      (ui-run "NPL Studio — Showcase" 1280 820 make-studio)))
