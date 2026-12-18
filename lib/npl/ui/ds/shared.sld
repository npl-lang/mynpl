; (npl ui ds shared) — Shared GPU Canvas, Overlay & Interaction Builders
; for Material Design 3, Fluent 2, IBM Carbon v11, and Apple HIG.
(define-library (npl ui ds shared)
  (export ds-progress-ring ds-gauge-arc ds-calendar-grid
          ds-drawer-overlay ds-tooltip-wrap ds-popover-wrap
          ds-string-contains-ci? ds-ensure-text-buffer ds-radio-list)
  (import (scheme base)
          (scheme char)
          (scheme inexact)
          (npl ui native)
          (npl ui signal)
          (npl ui scene)
          (npl ui anim)
          (npl ui sxml)
          (npl ui theme)
          (npl ui canvas)
          (npl ui text-edit)
          (npl ui primitives))
  (begin
    (define PI 3.141592653589793)
    (define TWO-PI 6.283185307179586)

    (define (ds-string-contains-ci? hay needle)
      (let ((hlen (string-length hay))
            (nlen (string-length needle)))
        (cond
          ((= nlen 0) #t)
          ((> nlen hlen) #f)
          (else
           (let outer ((i 0))
             (if (> (+ i nlen) hlen)
                 #f
                 (let inner ((j 0))
                   (cond
                     ((= j nlen) #t)
                     ((char-ci=? (string-ref hay (+ i j))
                                 (string-ref needle j))
                      (inner (+ j 1)))
                     (else (outer (+ i 1)))))))))))

    ;; Circular progress ring / indeterminate spinner drawn via GPU path lines.
    (define (ds-progress-ring size stroke fraction-or-sig track-color-fn active-color-fn)
      (canvas size size
        (lambda (p w h)
          (let* ((cx (* w 0.5))
                 (cy (* h 0.5))
                 (r (- (* (min w h) 0.5) stroke))
                 (raw (if (or (signal? fraction-or-sig) (computed? fraction-or-sig))
                          (signal-get fraction-or-sig)
                          fraction-or-sig))
                 (f (max 0.0 (min 1.0 (inexact raw))))
                 (track-col (track-color-fn))
                 (act-col (active-color-fn))
                 (segs 32)
                 (start-ang (- (* PI 0.5))))
            ;; Full background ring
            (if (not (= track-col 0))
                (let loop ((i 0))
                  (if (< i segs)
                      (let* ((a0 (+ start-ang (* TWO-PI (/ i segs))))
                             (a1 (+ start-ang (* TWO-PI (/ (+ i 1) segs)))))
                        (painter-line! p
                                       (+ cx (* r (cos a0))) (+ cy (* r (sin a0)))
                                       (+ cx (* r (cos a1))) (+ cy (* r (sin a1)))
                                       stroke track-col)
                        (loop (+ i 1))))))
            ;; Active arc
            (let ((act-segs (max 1 (exact (round (* segs f))))))
              (if (> f 0.01)
                  (let loop ((i 0))
                    (if (< i act-segs)
                        (let* ((a0 (+ start-ang (* TWO-PI f (/ i act-segs))))
                               (a1 (+ start-ang (* TWO-PI f (/ (+ i 1) act-segs)))))
                          (painter-line! p
                                         (+ cx (* r (cos a0))) (+ cy (* r (sin a0)))
                                         (+ cx (* r (cos a1))) (+ cy (* r (sin a1)))
                                         stroke act-col)
                          (loop (+ i 1)))))))))))

    ;; Open 270-degree horseshoe gauge arc for Apple HIG Gauge & telemetry dials.
    (define (ds-gauge-arc size stroke fraction-or-sig track-color-fn active-color-fn)
      (canvas size size
        (lambda (p w h)
          (let* ((cx (* w 0.5))
                 (cy (* h 0.5))
                 (r (- (* (min w h) 0.5) stroke))
                 (raw (if (or (signal? fraction-or-sig) (computed? fraction-or-sig))
                          (signal-get fraction-or-sig)
                          fraction-or-sig))
                 (f (max 0.0 (min 1.0 (inexact raw))))
                 (start-ang (* PI 0.75))
                 (sweep (* PI 1.5))
                 (segs 28)
                 (track-col (track-color-fn))
                 (act-col (active-color-fn)))
            (let loop ((i 0))
              (if (< i segs)
                  (let* ((a0 (+ start-ang (* sweep (/ i segs))))
                         (a1 (+ start-ang (* sweep (/ (+ i 1) segs)))))
                    (painter-line! p
                                   (+ cx (* r (cos a0))) (+ cy (* r (sin a0)))
                                   (+ cx (* r (cos a1))) (+ cy (* r (sin a1)))
                                   stroke track-col)
                    (loop (+ i 1)))))
            (let ((act-segs (max 1 (exact (round (* segs f))))))
              (if (> f 0.01)
                  (let loop ((i 0))
                    (if (< i act-segs)
                        (let* ((a0 (+ start-ang (* sweep f (/ i act-segs))))
                               (a1 (+ start-ang (* sweep f (/ (+ i 1) act-segs)))))
                          (painter-line! p
                                         (+ cx (* r (cos a0))) (+ cy (* r (sin a0)))
                                         (+ cx (* r (cos a1))) (+ cy (* r (sin a1)))
                                         stroke act-col)
                          (loop (+ i 1)))))))))))

    ;; Interactive month calendar grid shared by M3, Carbon, and Apple HIG Date Pickers.
    (define (ds-calendar-grid month-label selected-day-sig days-in-month
                              day-radius corner-style-sym)
      (let ((weekdays '("M" "T" "W" "T" "F" "S" "S")))
        `(box (direction column gap 6)
           (box (direction row align center justify space-between)
             (text (font-size 13.0 weight 600 wrap none
                    color ,(lambda () (theme-token 'text)))
                   ,month-label)
             (text (font-size 11.0 font-family mono wrap none
                    color ,(lambda () (theme-token 'text-muted)))
                   ,(lambda ()
                      (string-append "Day " (number->string (signal-get selected-day-sig))))))
           (box (display grid grid-cols 7 gap 2)
             ,@(map (lambda (wd)
                      `(box (height 22 align center justify center)
                         (text (font-size 11.0 weight 600 wrap none
                                color ,(lambda () (theme-token 'text-muted)))
                               ,wd)))
                    weekdays)
             ,@(let loop ((d 1) (acc '()))
                 (if (> d days-in-month)
                     (reverse acc)
                     (loop (+ d 1)
                           (cons
                             (pressable
                               (lambda (_) (signal-set! selected-day-sig d))
                               (lambda (h a f)
                                 `(box (height 26 align center justify center
                                        radius ,day-radius corner-style ,corner-style-sym
                                        bg ,(lambda ()
                                              (cond
                                                ((= (signal-get selected-day-sig) d)
                                                 (theme-token 'accent))
                                                ((signal-get h)
                                                 (theme-token 'surface-hover))
                                                (else 0))))
                                    (text (font-size 11.0
                                           weight ,(lambda ()
                                                     (if (= (signal-get selected-day-sig) d) 700 400))
                                           wrap none
                                           color ,(lambda ()
                                                    (if (= (signal-get selected-day-sig) d)
                                                        (theme-token 'accent-text #xFFFFFFFF)
                                                        (theme-token 'text))))
                                          ,(number->string d)))))
                             acc))))))))

    ;; Edge-docked portal overlay ('left, 'right, 'bottom) with backdrop scrim
    ;; and Escape dismissal.
    (define (ds-drawer-overlay open-sig edge content-fn . opt-scrim)
      (let ((scrim (if (pair? opt-scrim) (car opt-scrim) #x00000077))
            (dir (if (eq? edge 'bottom) 'column 'row))
            (just (cond ((eq? edge 'left) 'start)
                        ((eq? edge 'right) 'end)
                        (else 'end)))
            (aln (if (eq? edge 'bottom) 'center 'stretch)))
        (ui-show open-sig
          (lambda ()
            (let ((node
                   (mount-vnode
                     `(portal (position absolute x 0 y 0
                               width ,(lambda ()
                                        (let ((w (vector-ref (signal-get window-size-signal) 0)))
                                          (if (> w 0.0) w 1200.0)))
                               height ,(lambda ()
                                         (let ((h (vector-ref (signal-get window-size-signal) 1)))
                                           (if (> h 0.0) h 760.0)))
                               direction ,dir justify ,just align ,aln bg ,scrim)
                        (box (initial ((opacity 0.0)
                                       (translate-x ,(cond ((eq? edge 'left) -24.0)
                                                           ((eq? edge 'right) 24.0)
                                                           (else 0.0)))
                                       (translate-y ,(if (eq? edge 'bottom) 24.0 0.0)))
                              animate ((opacity 1.0) (translate-x 0.0) (translate-y 0.0))
                              transition ((transform 'spring 420.0 34.0)))
                          ,(content-fn))))))
              (node-prop-set! node 'focusable #t)
              (node-prop-set! node 'on-key-down
                (lambda (ev)
                  (if (= (car ev) KEY-ESCAPE)
                      (begin
                        (signal-set! open-sig #f)
                        'stop)
                      #f)))
              node)))))

    ;; Hover-activated tooltip wrapper rendered in a top-layer floating portal.
    ;; Preserves all existing event handlers on trigger-vnode.
    (define (ds-tooltip-wrap trigger-vnode tip-text bg-fn fg-fn radius corner-style-sym)
      (let ((hover-sig (make-signal #f)))
        (anchored-overlay hover-sig
          (lambda (_open _toggle!)
            (let* ((node (mount-vnode trigger-vnode))
                   (prev-hov (node-prop-ref node 'on-hover-change #f)))
              (node-prop-set! node 'on-hover-change
                (lambda (h)
                  (signal-set! hover-sig h)
                  (if prev-hov (prev-hov h))))
              node))
          (lambda (_close!)
            `(box (padding (4 8) radius ,radius corner-style ,corner-style-sym
                   bg ,bg-fn shadow-color #x00000055 shadow-blur 8.0 shadow-oy 2.0)
               (text (font-size 11.0 weight 500 wrap none color ,fg-fn)
                     ,tip-text)))
          'top-start 6.0 #f)))

    ;; Click-activated floating popover wrapper rendered in a top-layer portal.
    (define (ds-popover-wrap trigger-fn panel-fn)
      (let ((open-sig (make-signal #f)))
        (anchored-overlay open-sig
          (lambda (o toggle!)
            (trigger-fn toggle! o))
          (lambda (close!)
            (panel-fn close!))
          'bottom-start 6.0 #t)))
    ;; Accepts either a text-buffer or a string signal and returns a text-buffer
    ;; with bidirectional synchronization (buffer <-> signal).
    (define (ds-ensure-text-buffer x)
      (if (text-buffer? x)
          x
          (let ((buf (make-text-buffer (if (signal? x) (untrack (lambda () (signal-get x))) ""))))
            (if (signal? x)
                (begin
                  (create-effect
                    (lambda ()
                      (let ((t (text-buffer-text buf)))
                        (if (not (equal? t (untrack (lambda () (signal-get x)))))
                            (signal-set! x t)))))
                  (create-effect
                    (lambda ()
                      (let ((v (signal-get x)))
                        (if (and (string? v) (not (equal? v (untrack (lambda () (text-buffer-text buf))))))
                            (text-buffer-set! buf v)))))))
            buf)))

    ;; Headless radio list backed by (npl ui primitives) radio-group.
    ;; items: list of (value label) pairs.
    (define (ds-radio-list items active-sig render-item-fn)
      (let ((idx-sig (make-signal 0)))
        (radio-group items idx-sig #f
          (lambda (sig select! key-fn)
            `(box (direction column gap 6)
               ,@(let loop ((r items) (i 0) (acc '()))
                   (if (null? r)
                       (reverse acc)
                       (let* ((it (car r))
                              (val (if (pair? it) (car it) it))
                              (lbl (if (pair? it) (cadr it) it)))
                         (loop (cdr r) (+ i 1)
                               (cons
                                 (pressable
                                   (lambda (_)
                                     (select! i)
                                     (signal-set! active-sig val))
                                   (lambda (h a f)
                                     (render-item-fn
                                       val lbl
                                       (lambda () (equal? (signal-get active-sig) val))
                                       h f)))
                                 acc))))))))))
))
