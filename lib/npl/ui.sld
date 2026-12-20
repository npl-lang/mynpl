; (npl ui) — Top-level Umbrella API & 120Hz Desktop Frame Loop.
(define-library (npl ui)
  (export ui-run ui-run-headless-frame ui-run-headless-ticks
          ;; Re-exports from L1 / L2
          make-signal signal? signal-get signal-peek signal-set! signal-update!
          make-computed computed? create-effect batch untrack
          create-root on-cleanup dispose-owner!
          with-suspense with-error-boundary make-resource resource-value
          define-component mount-vnode ui-show ui-for
          make-scene-root scene-layout! scene-paint! scene-corner-style!
          node-animate-spring-vel! node-animate-tween! spring-from-response
          motion-m3-emphasized-decel motion-m3-emphasized-accel motion-m3-standard
          motion-fluent-decel motion-fluent-fast
          motion-carbon-productive motion-carbon-expressive
          motion-apple-snappy motion-apple-bouncy motion-apple-smooth
          ui-timeline to to-tween stagger parallel
          dark-theme light-theme theme-token with-theme toggle-theme! set-theme!
          make-theme-from-seed extend-theme theme-contrast
          tw tw-token
          canvas
          ui-shader-compile ui-shader-reload! ui-shader-destroy!
          ui-image-create ui-image-destroy ui-text-missing-glyphs
          painter? painter-quad! painter-circle! painter-line!
          painter-icon! painter-path! painter-text! painter-shader! painter-image!
          painter-clip! painter-pop-clip!
          painter-save! painter-restore!
          painter-translate! painter-scale! painter-opacity!
          window-size-signal
          make-text-buffer text-buffer-text text-buffer-set!
          text-x-for-col text-col-for-x
          pressable draggable scroll-view virtual-list virtual-list-lazy portal disclosure radio-group sheet-overlay
          ui-icon ui-button ui-text-input ui-text-area ui-checkbox ui-switch ui-slider
          ui-select ui-tabs ui-split-pane ui-tree-view ui-data-table
          ui-menu ui-dialog ui-toast glass-panel surface-panel
          ui-spawn-async ui-create-async-resource
          make-inspector-stats ui-inspector-overlay
          make-devtools-state ui-devtools-overlay
          devtools-toggle-open! devtools-toggle-menu!
          ui-devtools-log! ui-devtools-warn! ui-devtools-error!)
  (import (scheme base)
          (npl ui native)
          (npl ui draw)
          (npl ui signal)
          (npl ui scene)
          (npl ui anim)
          (npl ui sxml)
          (npl ui theme)
          (npl ui tw)
          (npl ui canvas)
          (npl ui text-edit)
          (npl ui primitives)
          (npl ui components)
          (npl ui async)
          (npl ui inspector-model)
          (npl ui inspector))
  (begin
    (define (decode-bg-rgb)
      (let ((c (untrack (lambda () (theme-token 'bg #x11111BFF)))))
        (values (/ (modulo (quotient c 16777216) 256) 255.0)
                (/ (modulo (quotient c 65536) 256) 255.0)
                (/ (modulo (quotient c 256) 256) 255.0))))

    (define (cursor-for-node node)
      (if node
          (node-prop-ref node 'cursor (cursor-for-node (node-parent node)))
          'default))

    (define (sync-cursor! sr handle last-cursor)
      (let ((cursor (cursor-for-node (scene-root-hovered sr))))
        (if (not (eq? cursor (car last-cursor)))
            (begin
              (set-car! last-cursor cursor)
              (ui-window-set-cursor handle cursor)))))

    (define (has-mod? mods bit)
      (= (modulo (quotient mods bit) 2) 1))

    (define pick-consumed-btn-box (list #f))

    (define (dispatch-events! sr ev-bv tx-bv count mx-box my-box handle
                              last-cursor dt alt-solo-box)
      (let ((closed? #f))
        (let loop ((i 0))
          (if (< i count)
              (let* ((o (* i 32))
                     (type (bv-ref-u32-le ev-bv o))
                     (mods (bv-ref-u32-le ev-bv (+ o 4)))
                     (a (bv-ref-i32-le ev-bv (+ o 8)))
                     (b (bv-ref-i32-le ev-bv (+ o 12)))
                     (f0 (bv-ref-f32-le ev-bv (+ o 16)))
                     (f1 (bv-ref-f32-le ev-bv (+ o 20)))
                     (toff (bv-ref-u32-le ev-bv (+ o 24)))
                     (tlen (bv-ref-u32-le ev-bv (+ o 28))))
                (cond
                  ((= type EVT-CLOSE) (set! closed? #t))
                  ((or (= type EVT-RESIZE) (= type EVT-FOCUS))
                   (set-car! alt-solo-box #f)
                   (scene-dirty-set! #t))
                  ((= type EVT-WAKE)
                   #f)
                  ((= type EVT-MOUSE-MOVE)
                   (set-car! mx-box f0)
                   (set-car! my-box f1)
                   (if (and dt (untrack (lambda () (signal-get (devtools-pick-sig dt)))))
                       (let ((hit (inspector-pick-at (scene-root-node sr) f0 f1)))
                         (devtools-set-hover-node! dt (if hit (node-id hit) 0)))
                       (scene-dispatch-mouse! sr type 0 f0 f1 mods)))
                  ((or (= type EVT-MOUSE-DOWN) (= type EVT-MOUSE-UP))
                   (set-car! mx-box f0)
                   (set-car! my-box f1)
                   (cond
                     ((and dt (= type EVT-MOUSE-UP) (car pick-consumed-btn-box)
                           (= a (car pick-consumed-btn-box)))
                      (set-car! pick-consumed-btn-box #f))
                     ((and dt (= type EVT-MOUSE-DOWN)
                           (untrack (lambda () (signal-get (devtools-pick-sig dt)))))
                      (let ((raw-hit (scene-hit-test sr f0 f1)))
                        (if (and raw-hit (devtools-node? raw-hit))
                            (scene-dispatch-mouse! sr type a f0 f1 mods)
                            (let ((hit (inspector-pick-at (scene-root-node sr) f0 f1)))
                              (set-car! pick-consumed-btn-box a)
                              (if hit (devtools-select-node! dt (node-id hit)))))))
                     (else
                      (scene-dispatch-mouse! sr type a f0 f1 mods))))
                  ((= type EVT-MOUSE-WHEEL)
                   (scene-dispatch-wheel! sr (car mx-box) (car my-box) f0 f1 mods))
                  ((= type EVT-KEY-DOWN)
                   (cond
                     ((and dt (= a KEY-ALT))
                      (set-car! alt-solo-box #t))
                     ((and dt (or (= a KEY-F12)
                                  (and (= a 73) (has-mod? mods MOD-SHIFT)
                                       (or (has-mod? mods MOD-CTRL) (has-mod? mods MOD-SUPER)))))
                      (set-car! alt-solo-box #f)
                      (devtools-toggle-open! dt))
                     ((and dt (= a 67) (has-mod? mods MOD-SHIFT)
                           (or (has-mod? mods MOD-CTRL) (has-mod? mods MOD-SUPER)))
                      (set-car! alt-solo-box #f)
                      (devtools-start-pick! dt))
                     ((and dt (= a KEY-ESCAPE)
                           (untrack (lambda () (signal-get (devtools-pick-sig dt)))))
                      (set-car! alt-solo-box #f)
                      (signal-set! (devtools-pick-sig dt) #f)
                      (signal-set! (devtools-hover-sig dt) 0))
                     ((and dt (= a KEY-ESCAPE)
                           (untrack (lambda () (signal-get (devtools-menu-sig dt)))))
                      (set-car! alt-solo-box #f)
                      (signal-set! (devtools-menu-sig dt) #f))
                     ((= a KEY-TAB)
                      (set-car! alt-solo-box #f)
                      (scene-focus-next! sr (has-mod? mods MOD-SHIFT)))
                     (else
                      (set-car! alt-solo-box #f)
                      (scene-dispatch-key! sr type a b mods))))
                  ((= type EVT-KEY-UP)
                   (if (and dt (= a KEY-ALT) (car alt-solo-box))
                       (begin
                         (set-car! alt-solo-box #f)
                         (devtools-toggle-menu! dt))
                       (scene-dispatch-key! sr type a b mods)))
                  ((= type EVT-CHAR)
                   (scene-dispatch-char! sr a mods))
                  ((or (= type EVT-IME-PREEDIT) (= type EVT-IME-COMMIT) (= type EVT-IME-END))
                   (let ((txt (if (> tlen 0)
                                  (utf8->string (bytevector-copy tx-bv toff (+ toff tlen)))
                                  "")))
                     (scene-dispatch-ime! sr type txt b))))
                (loop (+ i 1)))))
        (sync-cursor! sr handle last-cursor)
        closed?))

    (define (sync-window-appearance! handle last-box)
      (let ((name (untrack (lambda () (theme-token 'name 'dark)))))
        (if (not (eq? name (car last-box)))
            (begin
              (set-car! last-box name)
              (ui-window-set-appearance handle
                                        (if (eq? name 'dark) 1 2))))))

    ;; One frame tick shared by the interactive and headless loops.
    ;; Returns -1 when the window closed, 1 when a frame was submitted, and 0
    ;; when the frame was idle (no dirty state or window occluded/minimized).
    (define submit-fail-streak 0)
    (define window-was-hidden? #f)

    (define (ui-tick! h sr dl ev-bv tx-bv info-bv mx-box my-box last-appearance
                      last-cursor dt alt-solo-box)
      (let ((visible? (ui-window-visible? h)))
        (if (not visible?)
            (begin
              (set! window-was-hidden? #t)
              (let ((cnt (ui-window-poll h 250 ev-bv tx-bv)))
                (ui-drain-main-queue!)
                (if (and (> cnt 0)
                         (dispatch-events! sr ev-bv tx-bv cnt mx-box my-box
                                           h last-cursor dt alt-solo-box))
                    -1
                    0)))
            (begin
              (if window-was-hidden?
                  (begin
                    (set! window-was-hidden? #f)
                    (set! submit-fail-streak 0)
                    (scene-dirty-set! #t)))
              (let* ((active-anims (ui-scene-tick (/ 1.0 120.0)))
                     (_ (if (> active-anims 0) (scene-dirty-set! #t)))
                     (dirty (scene-dirty?))
                     (backoff (cond ((= submit-fail-streak 0) 0)
                                    ((= submit-fail-streak 1) 16)
                                    ((= submit-fail-streak 2) 64)
                                    (else 250)))
                     (timeout (cond ((> backoff 0) backoff)
                                    (dirty 0)
                                    ((> active-anims 0) 8)
                                    (else 500)))
                     (cnt (ui-window-poll h timeout ev-bv tx-bv)))
                (ui-drain-main-queue!)
                (sync-window-appearance! h last-appearance)
                (let ((closed? (if (> cnt 0)
                                   (dispatch-events! sr ev-bv tx-bv cnt mx-box my-box
                                                     h last-cursor dt alt-solo-box)
                                   #f)))
                  (if closed?
                      -1
                      (if (not (scene-dirty?))
                          0
                          (begin
                            (ui-text-begin-frame)
                            (ui-window-info h info-bv)
                            (let* ((pw (bv-ref-i32-le info-bv 0))
                                   (ph (bv-ref-i32-le info-bv 4))
                                   (sc (bv-ref-f32-le info-bv 8))
                                   (scale (if (> sc 0.0) sc 1.0))
                                   (lw (/ (inexact pw) scale))
                                   (lh (/ (inexact ph) scale)))
                              (let ((old (signal-get window-size-signal)))
                                (if (or (not (= (vector-ref old 0) lw))
                                        (not (= (vector-ref old 1) lh)))
                                    (signal-set! window-size-signal (vector lw lh))))
                              (if (and (> lw 0.0) (> lh 0.0))
                                  (begin
                                    (let ((prev-scale (ui-scale-factor)))
                                      (if (not (= prev-scale scale)) (ui-scale-factor-set! scale))
                                      (scene-layout! sr lw lh)
                                      (let-values (((r g b) (decode-bg-rgb)))
                                        (scene-paint! sr dl r g b))
                                      (if (not (= prev-scale scale)) (ui-scale-factor-set! prev-scale)))
                                    (if (= (ui-frame-submit h (draw-list-bytes dl)
                                                            (draw-list-length dl))
                                           0)
                                        (begin
                                          (set! submit-fail-streak 0)
                                          (if dt (devtools-record-frame! dt (scene-root-node sr)))
                                          (scene-dirty-set! #f)
                                          1)
                                        (begin
                                          (set! submit-fail-streak (min 4 (+ submit-fail-streak 1)))
                                          ;; Keep dirty only for initial retry; back off if occluded/unmapped
                                          (if (< submit-fail-streak 4)
                                              (scene-dirty-set! #t)
                                              (scene-dirty-set! #f))
                                          0)))
                                  (begin
                                    (scene-dirty-set! #f)
                                    0))))))))))))

    ;; Run a single headless offscreen frame and return the RGBA8 bytevector.
    ;; Optional scale renders `width x height` logical units into a
    ;; `width*scale x height*scale` physical readback (HiDPI screenshots).
    (define (ui-run-headless-frame width height app-thunk . opt-scale)
      (let* ((scale (if (null? opt-scale) 1.0 (inexact (car opt-scale))))
             (pw (exact (round (* width scale))))
             (ph (exact (round (* height scale))))
             (h (ui-headless-create pw ph)))
        (if (<= h 0) (error "ui-run-headless-frame: failed to create headless GPU context"))
        (dynamic-wind
          (lambda () #f)
          (lambda ()
            (if (not (= scale 1.0)) (ui-headless-set-scale h scale))
            (let ((rgba (make-bytevector (* pw ph 4) 0))
                  (dl (make-draw-list 65536)))
              (create-root
                (lambda (dispose)
                  (dynamic-wind
                    (lambda () #f)
                    (lambda ()
                      (let* ((root (mount-vnode (app-thunk)))
                             (sr (make-scene-root root))
                             (prev-scale (ui-scale-factor)))
                        (ui-drain-main-queue!)
                        (ui-text-begin-frame)
                        (dynamic-wind
                          (lambda () (ui-scale-factor-set! scale))
                          (lambda ()
                            (scene-layout! sr (inexact width) (inexact height))
                            (let-values (((r g b) (decode-bg-rgb)))
                              (scene-paint! sr dl r g b)))
                          (lambda () (ui-scale-factor-set! prev-scale)))
                        (unless (= 0 (ui-frame-submit h (draw-list-bytes dl) (draw-list-length dl)))
                          (error "ui-run-headless-frame: GPU frame submission failed"))
                        (unless (= (bytevector-length rgba) (ui-headless-readback h rgba))
                          (error "ui-run-headless-frame: GPU readback failed"))))
                    dispose)))
              rgba))
          (lambda () (ui-window-destroy h)))))

    ;; Run an interactive desktop window.  Idle frames block in wait_events;
    ;; only dirty/animated/resized frames submit.  Supports popping out the
    ;; built-in DevTools Inspector into a separate native OS window.
    (define (ui-run title width height app-thunk)
      (let ((h (ui-window-create title width height))
            (pop-h-box (list #f))
            (pop-sr-box (list #f))
            (pop-disp-box (list #f)))
        (if (<= h 0) (error "ui-run: failed to create window"))
        (let ((close-pop!
                (lambda ()
                  (let ((d (car pop-disp-box))
                        (ph (car pop-h-box)))
                    (set-car! pop-disp-box #f)
                    (set-car! pop-sr-box #f)
                    (set-car! pop-h-box #f)
                    (dynamic-wind
                      (lambda () #f)
                      (lambda () (if d (d)))
                      (lambda () (if ph (ui-window-destroy ph))))))))
          (dynamic-wind
            (lambda () #f)
            (lambda ()
              (ui-with-window-handle h
                (lambda ()
                  (create-root
                    (lambda (dispose)
                      (let* ((dt (make-devtools-state))
                             (root-box (list #f))
                             (root (mount-vnode
                                     `(box (flex 1 direction column)
                                        ,(app-thunk)
                                        ,(ui-devtools-overlay dt (lambda () (car root-box))))))
                             (_ (set-car! root-box root))
                             (sr (make-scene-root root))
                             (dl (make-draw-list 65536))
                             (ev-bv (make-bytevector (* 128 32) 0))
                             (tx-bv (make-bytevector 4096 0))
                             (info-bv (make-bytevector 16 0))
                             (mx-box (list 0.0))
                             (my-box (list 0.0))
                             (last-appearance (list #f))
                             (last-cursor (list 'default))
                             (alt-solo-box (list #f))
                             ;; Popped-out Inspector window buffers
                             (pop-dl (make-draw-list 65536))
                             (pop-ev-bv (make-bytevector (* 128 32) 0))
                             (pop-tx-bv (make-bytevector 4096 0))
                             (pop-info-bv (make-bytevector 16 0))
                             (pop-mx (list 0.0))
                             (pop-my (list 0.0))
                             (pop-cursor (list 'default))
                             (pop-dirty (list #f))
                             (pop-body-h-sig (make-signal 704.0))
                             (open-pop!
                               (lambda ()
                                 (let ((ph (ui-window-create "NPL DevTools - Inspector" 560 740)))
                                   (if (> ph 0)
                                       (begin
                                         (set-car! pop-h-box ph)
                                         (ui-window-set-appearance ph 1)
                                         (signal-set! pop-body-h-sig 704.0)
                                         (create-root
                                           (lambda (pdisp)
                                             (set-car! pop-disp-box pdisp)
                                             (let* ((proot (mount-vnode
                                                             (ui-devtools-panel dt (lambda () (car root-box))
                                                                                (lambda () (signal-get pop-body-h-sig)))))
                                                    (psr (make-scene-root proot)))
                                               (set-car! pop-sr-box psr)
                                               (set-car! pop-dirty #t)))))
                                       ;; Fallback to docked if window creation failed
                                       (signal-set! (devtools-undocked-sig dt) #f)))))
                             (tick-pop!
                               (lambda (main-submitted?)
                                 (let ((want? (and (untrack (lambda () (signal-get (devtools-open-sig dt))))
                                                   (untrack (lambda () (signal-get (devtools-undocked-sig dt)))))))
                                   (cond
                                     ((and want? (not (car pop-h-box)))
                                      (open-pop!))
                                     ((and (not want?) (car pop-h-box))
                                      (close-pop!))))
                                 (let ((ph (car pop-h-box))
                                       (psr (car pop-sr-box)))
                                   (if (and ph psr)
                                       (let* ((cnt (ui-window-poll ph 0 pop-ev-bv pop-tx-bv))
                                              (closed? (if (> cnt 0)
                                                           (dispatch-events! psr pop-ev-bv pop-tx-bv cnt
                                                                             pop-mx pop-my ph pop-cursor
                                                                             #f (list #f))
                                                           #f)))
                                         (ui-drain-main-queue!)
                                         (if closed?
                                             (begin
                                               (close-pop!)
                                               (batch
                                                 (lambda ()
                                                   (signal-set! (devtools-open-sig dt) #f)
                                                   (signal-set! (devtools-undocked-sig dt) #f)
                                                   (signal-set! (devtools-pick-sig dt) #f)
                                                   (signal-set! (devtools-hover-sig dt) 0))))
                                             (if (or (car pop-dirty) (> cnt 0) main-submitted? (scene-dirty?))
                                                 (begin
                                                   (ui-text-begin-frame)
                                                   (ui-window-info ph pop-info-bv)
                                                   (let* ((pw (bv-ref-i32-le pop-info-bv 0))
                                                          (ph2 (bv-ref-i32-le pop-info-bv 4))
                                                          (sc (bv-ref-f32-le pop-info-bv 8))
                                                          (scale (if (> sc 0.0) sc 1.0))
                                                          (lw (/ (inexact pw) scale))
                                                          (lh (/ (inexact ph2) scale))
                                                          (nbh (max 240.0 (- lh 36.0))))
                                                     (if (not (= nbh (signal-peek pop-body-h-sig)))
                                                         (signal-set! pop-body-h-sig nbh))
                                                     (if (and (> lw 0.0) (> lh 0.0))
                                                         (begin
                                                           (let ((prev-scale (ui-scale-factor)))
                                                             (if (not (= prev-scale scale)) (ui-scale-factor-set! scale))
                                                             (scene-layout! psr lw lh)
                                                             (scene-paint! psr pop-dl 0.102 0.106 0.122)
                                                             (if (not (= prev-scale scale)) (ui-scale-factor-set! prev-scale)))
                                                           (if (= (ui-frame-submit ph (draw-list-bytes pop-dl)
                                                                                   (draw-list-length pop-dl))
                                                                  0)
                                                               (set-car! pop-dirty #f)
                                                               (set-car! pop-dirty #t)))
                                                         (set-car! pop-dirty #t))))))))))))
                        (ui-window-bind-scene h (node-id root))
                        (let loop ()
                          (let ((st (ui-tick! h sr dl ev-bv tx-bv info-bv
                                              mx-box my-box last-appearance
                                              last-cursor dt alt-solo-box)))
                            (if (not (= st -1))
                                (begin
                                  (tick-pop! (= st 1))
                                  (loop)))))
                        (close-pop!)
                        (dispose)))))))
            (lambda ()
              (close-pop!)
              (ui-window-unbind-scene h)
              (ui-window-destroy h))))))

    ;; Headless tick loop for idle/dirty regression tests.  Returns the number
    ;; of frames actually submitted (the initial dirty frame is included).
    (define (ui-run-headless-ticks width height app-thunk tick-count)
      (let ((h (ui-headless-create width height)))
        (if (<= h 0) (error "ui-run-headless-ticks: failed to create headless GPU context"))
        (dynamic-wind
          (lambda () #f)
          (lambda ()
            (ui-with-window-handle h
              (lambda ()
                (create-root
                  (lambda (dispose)
                    (let* ((root (mount-vnode (app-thunk)))
                           (sr (make-scene-root root))
                           (dl (make-draw-list 65536))
                           (ev-bv (make-bytevector (* 128 32) 0))
                           (tx-bv (make-bytevector 4096 0))
                           (info-bv (make-bytevector 16 0))
                           (mx-box (list 0.0))
                           (my-box (list 0.0))
                           (last-appearance (list #f))
                           (last-cursor (list 'default))
                           (submits 0))
                      (let loop ((i 0))
                        (if (< i tick-count)
                            (let ((status (ui-tick! h sr dl ev-bv tx-bv info-bv
                                                   mx-box my-box last-appearance
                                                   last-cursor #f (list #f))))
                              (if (= status 1)
                                  (set! submits (+ submits 1)))
                              (loop (+ i 1)))))
                      (dispose)
                      submits))))))
          (lambda () (ui-window-destroy h)))))))
