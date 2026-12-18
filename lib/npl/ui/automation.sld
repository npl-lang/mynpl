; (npl ui automation) — Headless UI Automation & Behavioral Verification Driver.
;
; Provides a deterministic, Playwright-style programmatic harness for mounting
; NPL UI trees, querying nodes, synthesizing pointer/keyboard/IME events,
; stepping C-owned spring/tween animations, asserting geometry/state/portals,
; and recording headless GPU frames directly to an encoded video stream
; (MP4/H.264/MPEG4/WebM via libavcodec + libavformat).
(define-library (npl ui automation)
  (export ui-auto?
          ui-auto-mount
          ui-auto-root ui-auto-root-node
          ui-auto-layout! ui-auto-step! ui-auto-paint!
          ui-auto-active-anims
          ui-auto-find-all ui-auto-find
          ui-auto-find-text ui-auto-find-text-contains
          ui-auto-find-portals
          ui-auto-bounds ui-auto-center ui-auto-text-content
          ui-auto-move! ui-auto-hover! ui-auto-unhover!
          ui-auto-press! ui-auto-release!
          ui-auto-click-xy! ui-auto-click!
          ui-auto-tab! ui-auto-key! ui-auto-char! ui-auto-type!
          ui-auto-ime-preedit! ui-auto-ime-commit! ui-auto-ime-end!
          ;; FFmpeg video stream recording
          ui-auto-record-start! ui-auto-record-frame! ui-auto-record-stop!)
  (import (scheme base)
          (scheme cxr)
          (npl ui native)
          (npl ui signal)
          (npl ui async)
          (npl ui scene)
          (npl ui sxml)
          (npl ui draw))
  (begin
    (define-record-type <ui-auto>
      (%make-ui-auto sr width height dl
                     headless-win enc-handle rgba-buf rec-frames)
      ui-auto?
      (sr ui-auto-root)
      (width ui-auto-width)
      (height ui-auto-height)
      (dl ui-auto-dl)
      (headless-win ui-auto-hwin ui-auto-hwin-set!)
      (enc-handle ui-auto-enc ui-auto-enc-set!)
      (rgba-buf ui-auto-rgba ui-auto-rgba-set!)
      (rec-frames ui-auto-rec-frames ui-auto-rec-frames-set!))

    (define (ui-auto-root-node auto)
      (scene-root-node (ui-auto-root auto)))

    (define (ui-auto-mount vnode width height)
      (let* ((w (inexact width))
             (h (inexact height))
             (_ (signal-set! window-size-signal (vector w h)))
             (root (mount-vnode vnode))
             (sr (make-scene-root root))
             (auto (%make-ui-auto sr w h (make-draw-list 131072)
                                  #f #f #f 0)))
        (scene-layout! sr w h)
        auto))

    (define (ui-auto-layout! auto)
      (scene-layout! (ui-auto-root auto)
                     (ui-auto-width auto)
                     (ui-auto-height auto)))

    (define (ui-auto-active-anims)
      (if (ui-native-available?) (ui-scene-active-anims) 0))

    ;; Deterministically advance C springs/tweens by dt seconds (optionally repeated n times)
    ;; and sync transform channels back to Scheme scene nodes.
    (define (ui-auto-step! auto dt . opt-steps)
      (let ((steps (if (pair? opt-steps) (car opt-steps) 1))
            (dt-f (inexact dt)))
        (let loop ((i 0))
          (if (< i steps)
              (begin
                (if (ui-native-available?)
                    (ui-scene-tick dt-f))
                (loop (+ i 1)))))
        (ui-drain-main-queue!)
        (scene-sync-transforms! (ui-auto-root auto))
        (ui-auto-layout! auto)))

    (define (ui-auto-paint! auto)
      (ui-auto-layout! auto)
      (scene-paint! (ui-auto-root auto) (ui-auto-dl auto) 0.0 0.0 0.0)
      (ui-auto-dl auto))

    ;; ---- Headless GPU Video Recording (libavcodec + libavformat) --------
    (define (ui-auto-record-start! auto path fps . opt-bitrate)
      (if (or (not (ui-media-available?))
              (and (ui-auto-enc auto) (> (ui-auto-enc auto) 0)))
          #f
          (let* ((w (exact (floor (ui-auto-width auto))))
                 (h (exact (floor (ui-auto-height auto))))
                 (br (if (pair? opt-bitrate) (car opt-bitrate) 2500000))
                 (hw (ui-headless-create w h))
                 (enc (if (> hw 0) (ui-video-encoder-open path w h fps br) -1)))
            (if (and (> hw 0) (> enc 0))
                (begin
                  (ui-auto-hwin-set! auto hw)
                  (ui-auto-enc-set! auto enc)
                  (ui-auto-rgba-set! auto (make-bytevector (* w h 4) 0))
                  (ui-auto-rec-frames-set! auto 0)
                  #t)
                (begin
                  (if (> hw 0) (ui-window-destroy hw))
                  #f)))))

    (define (ui-auto-record-frame! auto . opts)
      (let ((hw (ui-auto-hwin auto))
            (enc (ui-auto-enc auto)))
        (if (and hw enc (> hw 0) (> enc 0))
            (let* ((repeat (if (pair? opts) (car opts) 1))
                   (bg-r (if (and (pair? opts) (pair? (cdr opts))) (cadr opts) 0.06))
                   (bg-g (if (and (pair? opts) (pair? (cdr opts)) (pair? (cddr opts)))
                             (list-ref opts 2) 0.06))
                   (bg-b (if (and (pair? opts) (pair? (cdr opts))
                                  (pair? (cddr opts)) (pair? (cdddr opts)))
                             (list-ref opts 3) 0.08))
                   (w (exact (floor (ui-auto-width auto))))
                   (dl (ui-auto-dl auto))
                   (rgba (ui-auto-rgba auto)))
              (ui-auto-layout! auto)
              (scene-paint! (ui-auto-root auto) dl bg-r bg-g bg-b)
              (if (and (= (ui-frame-submit hw (draw-list-bytes dl) (draw-list-length dl)) 0)
                       (> (ui-headless-readback hw rgba) 0))
                  (let loop ((i 0))
                    (if (< i repeat)
                        (if (= (ui-video-encoder-write-frame enc rgba (* w 4)) 0)
                            (begin
                              (ui-auto-rec-frames-set! auto (+ (ui-auto-rec-frames auto) 1))
                              (loop (+ i 1)))
                            #f)
                        #t))
                  #f))
            #f)))

    (define (ui-auto-record-stop! auto)
      (let* ((hw (ui-auto-hwin auto))
             (enc (ui-auto-enc auto))
             (count (ui-auto-rec-frames auto))
             (close-rc (if (and enc (> enc 0))
                           (ui-video-encoder-close enc)
                           0)))
        (if (and hw (> hw 0))
            (ui-window-destroy hw))
        (ui-auto-enc-set! auto #f)
        (ui-auto-hwin-set! auto #f)
        (ui-auto-rgba-set! auto #f)
        (if (< close-rc 0) #f count)))

    ;; ---- Tree Queries ---------------------------------------------------
    (define (ui-auto-find-all auto pred)
      (let ((acc '()))
        (define (walk n)
          (if (pred n) (set! acc (cons n acc)))
          (for-each walk (node-children n)))
        (walk (ui-auto-root-node auto))
        (reverse acc)))

    (define (ui-auto-find auto pred)
      (let ((matches (ui-auto-find-all auto pred)))
        (if (pair? matches) (car matches) #f)))

    (define (string-contains? hay needle)
      (let ((hlen (string-length hay))
            (nlen (string-length needle)))
        (cond
          ((= nlen 0) #t)
          ((> nlen hlen) #f)
          (else
           (let loop ((i 0))
             (cond
               ((> (+ i nlen) hlen) #f)
               ((string=? (substring hay i (+ i nlen)) needle) #t)
               (else (loop (+ i 1)))))))))

    (define (ui-auto-find-text auto str)
      (ui-auto-find auto
        (lambda (n)
          (and (eq? (node-kind n) 'text)
               (equal? (node-prop-ref n 'text "") str)))))

    (define (ui-auto-find-text-contains auto sub)
      (ui-auto-find auto
        (lambda (n)
          (and (eq? (node-kind n) 'text)
               (string? (node-prop-ref n 'text #f))
               (string-contains? (node-prop-ref n 'text "") sub)))))

    (define (ui-auto-find-portals auto)
      (ui-auto-find-all auto (lambda (n) (eq? (node-kind n) 'portal))))

    (define (ui-auto-bounds node)
      (let-values (((ax ay) (node-absolute-xy node)))
        (list ax ay (node-rect-w node) (node-rect-h node))))

    (define (ui-auto-center node)
      (let-values (((ax ay) (node-absolute-xy node)))
        (values (+ ax (* 0.5 (node-rect-w node)))
                (+ ay (* 0.5 (node-rect-h node))))))

    (define (ui-auto-text-content node)
      (let ((parts '()))
        (define (walk n)
          (if (eq? (node-kind n) 'text)
              (let ((t (node-prop-ref n 'text "")))
                (if (string? t) (set! parts (cons t parts)))))
          (for-each walk (node-children n)))
        (walk node)
        (apply string-append (reverse parts))))

    ;; ---- Synthetic User Events ------------------------------------------
    (define (ui-auto-move! auto x y)
      (scene-dispatch-mouse! (ui-auto-root auto) EVT-MOUSE-MOVE 0
                             (inexact x) (inexact y) 0)
      (ui-auto-layout! auto))

    (define (ui-auto-hover! auto node)
      (let-values (((cx cy) (ui-auto-center node)))
        (ui-auto-move! auto cx cy)))

    (define (ui-auto-unhover! auto)
      (ui-auto-move! auto -10.0 -10.0))

    (define (ui-auto-press! auto node)
      (let-values (((cx cy) (ui-auto-center node)))
        (let ((sr (ui-auto-root auto)))
          (scene-dispatch-mouse! sr EVT-MOUSE-MOVE 0 cx cy 0)
          (scene-dispatch-mouse! sr EVT-MOUSE-DOWN 1 cx cy 0)
          (ui-auto-layout! auto))))

    (define (ui-auto-release! auto node)
      (let-values (((cx cy) (ui-auto-center node)))
        (scene-dispatch-mouse! (ui-auto-root auto) EVT-MOUSE-UP 1 cx cy 0)
        (ui-auto-layout! auto)))

    (define (ui-auto-click-xy! auto x y)
      (let ((sr (ui-auto-root auto))
            (fx (inexact x))
            (fy (inexact y)))
        (scene-dispatch-mouse! sr EVT-MOUSE-MOVE 0 fx fy 0)
        (scene-dispatch-mouse! sr EVT-MOUSE-DOWN 1 fx fy 0)
        (scene-dispatch-mouse! sr EVT-MOUSE-UP 1 fx fy 0)
        (ui-auto-layout! auto)))

    (define (ui-auto-click! auto node)
      (let-values (((cx cy) (ui-auto-center node)))
        (ui-auto-click-xy! auto cx cy)))

    (define (ui-auto-tab! auto . opt-reverse)
      (scene-focus-next! (ui-auto-root auto)
                         (if (pair? opt-reverse) (car opt-reverse) #f))
      (ui-auto-layout! auto))

    (define (ui-auto-key! auto keycode . opt-mods)
      (let ((mods (if (pair? opt-mods) (car opt-mods) 0))
            (sr (ui-auto-root auto)))
        (scene-dispatch-key! sr EVT-KEY-DOWN keycode 0 mods)
        (scene-dispatch-key! sr EVT-KEY-UP keycode 0 mods)
        (ui-auto-layout! auto)))

    (define (ui-auto-char! auto ch . opt-mods)
      (let ((mods (if (pair? opt-mods) (car opt-mods) 0))
            (cp (if (char? ch) (char->integer ch) ch)))
        (scene-dispatch-char! (ui-auto-root auto) cp mods)
        (ui-auto-layout! auto)))

    (define (ui-auto-type! auto str)
      (let ((n (string-length str)))
        (let loop ((i 0))
          (if (< i n)
              (let ((ch (string-ref str i)))
                (if (char=? ch #\newline)
                    (ui-auto-key! auto KEY-ENTER)
                    (ui-auto-char! auto ch))
                (loop (+ i 1)))))))

    (define (ui-auto-ime-preedit! auto text cursor)
      (scene-dispatch-ime! (ui-auto-root auto) EVT-IME-PREEDIT text cursor)
      (ui-auto-layout! auto))

    (define (ui-auto-ime-commit! auto text)
      (scene-dispatch-ime! (ui-auto-root auto) EVT-IME-COMMIT text 0)
      (ui-auto-layout! auto))

    (define (ui-auto-ime-end! auto)
      (scene-dispatch-ime! (ui-auto-root auto) EVT-IME-END "" 0)
      (ui-auto-layout! auto))
))
