; (npl ui primitives) — Tier 1 Headless Interaction & Virtualization Primitives.
;
; Provides unstyled, composable behaviors:
;   - pressable (hover / active / focus-visible signals)
;   - scroll-view (wheel scroll + clamped offset + clip)
;   - virtual-list (O(visible) viewport windowing for 100k+ row datasets at 120Hz)
;   - focus-trap, roving-tabindex, portal
(define-library (npl ui primitives)
  (export pressable draggable scroll-view virtual-list virtual-list-lazy
          focus-trap roving-tabindex portal disclosure radio-group sheet-overlay
          anchored-overlay)
  (import (scheme base)
          (npl ui native)
          (npl ui signal)
          (npl ui scene)
          (npl ui sxml)
          (npl ui draw))
  (begin
    ;; Headless pressable: calls (render-fn hovered-sig active-sig focused-sig)
    ;; and wires pointer/keyboard activation.
    (define (compose-handler prev next)
      (if prev
          (lambda (ev)
            (let ((r1 (prev ev))
                  (r2 (next ev)))
              (if (or (eq? r1 'stop) (eq? r2 'stop)) 'stop #f)))
          next))

    (define (pressable on-press render-fn)
      (let* ((hovered (make-signal #f))
             (active (make-signal #f))
             (focused (make-signal #f))
             (node (mount-vnode (render-fn hovered active focused))))
        (node-prop-set! node 'focusable #t)
        (node-prop-set! node 'cursor 'pointer)
        (node-prop-set! node 'on-hover-change
          (compose-handler (node-prop-ref node 'on-hover-change #f)
                           (lambda (h) (signal-set! hovered h))))
        (node-prop-set! node 'on-mouse-down
          (compose-handler (node-prop-ref node 'on-mouse-down #f)
                           (lambda (_) (signal-set! active #t) 'stop)))
        (node-prop-set! node 'on-mouse-up
          (compose-handler (node-prop-ref node 'on-mouse-up #f)
                           (lambda (_) (signal-set! active #f) 'stop)))
        (node-prop-set! node 'on-click
          (compose-handler (node-prop-ref node 'on-click #f)
                           (lambda (ev)
                             (if on-press (on-press ev))
                             'stop)))
        ;; Keyboard-only :focus-visible ring (pointer clicks do not flash outlines).
        (node-prop-set! node 'on-focus
          (compose-handler (node-prop-ref node 'on-focus #f)
                           (lambda (_) (signal-set! focused (node-focus-visible? node)))))
        (node-prop-set! node 'on-blur
          (compose-handler (node-prop-ref node 'on-blur #f)
                           (lambda (_) (signal-set! focused #f))))
        (node-prop-set! node 'on-key-down
          (compose-handler (node-prop-ref node 'on-key-down #f)
                           (lambda (ev)
                             (let ((kc (car ev)))
                               (if (or (= kc KEY-ENTER) (= kc KEY-SPACE))
                                   (begin (if on-press (on-press ev)) 'stop)
                                   #f)))))
        node))

    ;; Clamped vertical scroll container
    (define (scroll-view props children . opt-max-scroll)
      (let* ((scroll-y-sig (make-signal 0.0))
             (max-scroll (if (null? opt-max-scroll) 100000.0 (car opt-max-scroll)))
             (node (mount-vnode `(scroll-view ,props ,@children))))
        (create-effect
          (lambda ()
            (node-scroll-set! node 0.0 (signal-get scroll-y-sig))))
        (node-prop-set! node 'on-wheel
          (lambda (ev)
            (let* ((dy (cadr ev))
                   (cur (untrack (lambda () (signal-get scroll-y-sig))))
                   (nxt (max 0.0 (min max-scroll (- cur dy)))))
              (signal-set! scroll-y-sig nxt)
              'stop)))
        ;; Visible scrollbar: track + proportional thumb, drawn on the scroll
        ;; node so it stays fixed while the children move.
        (node-prop-set! node 'on-paint
          (lambda (dl x y w h)
            (if (and (> max-scroll 0.0) (> h 0.0))
                (let* ((sy (untrack (lambda () (signal-get scroll-y-sig))))
                       (content-h (+ h max-scroll))
                       (thumb-h (max 28.0 (* h (/ h content-h))))
                       (travel (- h thumb-h))
                       (ratio (if (> max-scroll 0.0)
                                  (min 1.0 (/ sy max-scroll)) 0.0))
                       (tx (- (+ x w) 6.0)))
                  (draw-quad! dl tx y 4.0 h #xFFFFFF1A 2.0)
                  (draw-quad! dl tx (+ y (* travel ratio)) 4.0 thumb-h
                              #xFFFFFF66 2.0)))))
        (create-effect
          (lambda ()
            (node-prop-set! node 'scroll-rev (signal-get scroll-y-sig))))
        node))

    ;; Shared viewport: lazy slice + sub-row offset + clamp/reset.
    (define (make-virtual-viewport slice row-height viewport-height render-row
                                   key-fn scroll-y-sig total-fn reset-sig)
      (let ((container
             (mount-vnode
               `(scroll-view (flex 1 height ,viewport-height clip #t
                              direction column)
                  ,(ui-for slice
                     (lambda (pair) (key-fn (cdr pair)))
                     (lambda (pair-sig)
                       (let ((row (mount-vnode
                                    `(box (height ,row-height direction row)))))
                         ;; Row content is bound to the item signal: filtering
                         ;; or key reuse refreshes the row without scrolling.
                         (create-effect
                           (lambda ()
                             (let ((p (signal-get pair-sig)))
                               (node-replace-children!
                                 row
                                 (list (mount-vnode
                                         (render-row (car p) (cdr p))))))))
                         row)))))))
        ;; Clamp when a filter shrinks the data set.
        (create-effect
          (lambda ()
            (let ((max-sy (max 0.0
                               (- (* (total-fn) row-height)
                                  viewport-height)))
                  (sy (signal-get scroll-y-sig)))
              (if (> sy max-sy) (signal-set! scroll-y-sig max-sy)))))
        (if reset-sig
            (create-effect
              (lambda ()
                (signal-get reset-sig)
                (signal-set! scroll-y-sig 0.0))))
        ;; Sub-row remainder keeps wheel scrolling smooth instead of snapping.
        (create-effect
          (lambda ()
            (node-scroll-set! container 0.0
                              (modulo (signal-get scroll-y-sig) row-height))))
        (node-prop-set! container 'on-wheel
          (lambda (ev)
            (let* ((dy (cadr ev))
                   (max-sy (max 0.0
                                (- (* (total-fn) row-height) viewport-height)))
                   (cur (untrack (lambda () (signal-get scroll-y-sig))))
                   (nxt (max 0.0 (min max-sy (- cur dy)))))
              (signal-set! scroll-y-sig nxt)
              'stop)))
        container))

    (define (item-source-total src)
      (let ((raw (read-reactive src)))
        (if (vector? raw) (vector-length raw) (length raw))))

    ;; VirtualList over a vector/list/signal/thunk.  key-fn maps an item to a
    ;; stable key; the default item value also remounts rows whose content
    ;; changed.  reset-sig (optional) forces scroll to the top on change.
    (define (virtual-list items-src row-height viewport-height render-row
                          . opt)
      (let* ((key-fn (if (pair? opt) (car opt) (lambda (item) item)))
             (reset-sig (if (and (pair? opt) (pair? (cdr opt)))
                            (cadr opt) #f))
             (scroll-y-sig (make-signal 0.0))
             (total-fn (lambda () (item-source-total items-src)))
             (visible-slice
              (make-computed
                (lambda ()
                  (let* ((raw (read-reactive items-src))
                         (vec? (vector? raw))
                         (total (if vec? (vector-length raw) (length raw)))
                         (sy (signal-get scroll-y-sig))
                         (first-idx (max 0 (exact (floor (/ sy row-height)))))
                         (vis-count (+ 2 (exact (ceiling (/ viewport-height row-height)))))
                         (end-idx (min total (+ first-idx vis-count))))
                    (let loop ((i first-idx) (acc '()))
                      (if (>= i end-idx)
                          (reverse acc)
                          (let ((item (if vec? (vector-ref raw i) (list-ref raw i))))
                            (loop (+ i 1) (cons (cons i item) acc))))))))))
        (make-virtual-viewport visible-slice row-height viewport-height
                               render-row key-fn scroll-y-sig total-fn reset-sig)))

    ;; Lazy 100k+ variant: item-at-fn is called only for visible indices.
    (define (virtual-list-lazy count-src item-at-fn row-height viewport-height
                               render-row . opt)
      (let* ((key-fn (if (pair? opt) (car opt) (lambda (item) item)))
             (reset-sig (if (and (pair? opt) (pair? (cdr opt)))
                            (cadr opt) #f))
             (scroll-y-sig (make-signal 0.0))
             (total-fn
              (lambda ()
                (if (or (signal? count-src) (computed? count-src))
                    (signal-get count-src)
                    count-src)))
             (visible-slice
              (make-computed
                (lambda ()
                  (let* ((total (total-fn))
                         (sy (signal-get scroll-y-sig))
                         (first-idx (max 0 (exact (floor (/ sy row-height)))))
                         (vis-count (+ 2 (exact (ceiling (/ viewport-height row-height)))))
                         (end-idx (min total (+ first-idx vis-count))))
                    (let loop ((i first-idx) (acc '()))
                      (if (>= i end-idx)
                          (reverse acc)
                          (loop (+ i 1)
                                (cons (cons i (item-at-fn i)) acc)))))))))
        (make-virtual-viewport visible-slice row-height viewport-height
                               render-row key-fn scroll-y-sig total-fn reset-sig)))

    ;; Focus trap wrapper (intercepts Tab to stay within subtree)
    (define (focus-trap child)
      (let ((node (mount-vnode `(box (direction column) ,child))))
        (node-prop-set! node 'focus-trap #t)
        node))

    ;; Roving tabindex helper for toolbars/menus/tabs
    (define (roving-tabindex count active-sig on-select)
      (lambda (ev)
        (let ((kc (car ev))
              (cur (untrack (lambda () (signal-get active-sig)))))
          (cond
            ((or (= kc KEY-RIGHT) (= kc KEY-DOWN))
             (let ((nxt (modulo (+ cur 1) count)))
               (signal-set! active-sig nxt)
               (if on-select (on-select nxt))
               'stop))
            ((or (= kc KEY-LEFT) (= kc KEY-UP))
             (let ((nxt (modulo (+ (- cur 1) count) count)))
               (signal-set! active-sig nxt)
               (if on-select (on-select nxt))
               'stop))
            (else #f)))))

    ;; Headless draggable: tracks pointer-captured drag deltas (dx, dy)
    ;; render-fn: (lambda (dragging-sig) -> vnode)
    (define (draggable on-start on-move on-end render-fn)
      (let* ((dragging (make-signal #f))
             (start-x 0.0)
             (start-y 0.0)
             (node (mount-vnode (render-fn dragging))))
        (node-prop-set! node 'capture-pointer #t)
        (node-prop-set! node 'on-mouse-down
          (lambda (ev)
            (set! start-x (cadr ev))
            (set! start-y (list-ref ev 2))
            (signal-set! dragging #t)
            (if on-start (on-start start-x start-y))
            'stop))
        (node-prop-set! node 'on-mouse-move
          (lambda (ev)
            (if (untrack (lambda () (signal-get dragging)))
                (let ((mx (car ev)) (my (cadr ev)))
                  (if on-move (on-move (- mx start-x) (- my start-y) mx my))
                  'stop)
                #f)))
        (node-prop-set! node 'on-mouse-up
          (lambda (ev)
            (if (untrack (lambda () (signal-get dragging)))
                (let ((mx (cadr ev)) (my (list-ref ev 2)))
                  (signal-set! dragging #f)
                  (if on-end (on-end (- mx start-x) (- my start-y) mx my))
                  'stop)
                #f)))
        node))

    ;; Portal overlay: top-layer container painted outside all scroll clips
    (define (portal x y w h child)
      `(portal (position absolute x ,x y ,y width ,w height ,h)
         ,child))
    ;; Headless disclosure (collapsible/accordion):
    ;; calls (render-fn open-sig toggle-fn)
    (define (disclosure initial-open? render-fn)
      (let* ((open-sig (make-signal initial-open?))
             (toggle! (lambda _ (signal-update! open-sig not))))
        (render-fn open-sig toggle!)))

    ;; Headless radio-group with keyboard arrow navigation:
    ;; calls (render-fn selected-sig select-fn key-handler)
    (define (radio-group options selected-sig on-change render-fn)
      (let* ((count (length options))
             (select! (lambda (idx)
                        (signal-set! selected-sig idx)
                        (if on-change (on-change idx))))
             (key-fn (roving-tabindex count selected-sig on-change)))
        (render-fn selected-sig select! key-fn)))

    ;; Headless modal/sheet overlay rendered in top-layer portal with backdrop scrim
    ;; and Escape-key dismissal.
    (define (sheet-overlay open-sig on-close content-fn . opt-scrim)
      (let ((scrim (if (pair? opt-scrim) (car opt-scrim) #x00000077)))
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
                               align center justify center bg ,scrim)
                        (box (initial ((opacity 0.0) (scale 0.96) (translate-y 8.0))
                              animate ((opacity 1.0) (scale 1.0) (translate-y 0.0))
                              transition ((transform 'spring 420.0 32.0)))
                          ,(content-fn))))))
              (node-prop-set! node 'focusable #t)
              (node-prop-set! node 'on-key-down
                (lambda (ev)
                  (if (= (car ev) KEY-ESCAPE)
                      (begin
                        (signal-set! open-sig #f)
                        (if on-close (on-close))
                        'stop)
                      #f)))
              node)))))

    ;; Floating anchored overlay rendered in a top-layer portal so dropdowns,
    ;; comboboxes, popovers, and tooltips never shift sibling layout.
    ;; opts: [placement ('bottom-start | 'top-start)] [gap (4.0)] [dismiss-on-backdrop? (#t)]
    (define (anchored-overlay open-sig trigger-fn popup-fn . opts)
      (let* ((placement (if (pair? opts) (car opts) 'bottom-start))
             (gap (if (and (pair? opts) (pair? (cdr opts))) (inexact (cadr opts)) 4.0))
             (dismiss-on-backdrop? (if (and (pair? opts) (pair? (cdr opts)) (pair? (cddr opts)))
                                       (list-ref opts 2) #t))
             (toggle! (lambda _ (signal-update! open-sig not)))
             (close! (lambda _ (signal-set! open-sig #f)))
             (trigger-node (mount-vnode (trigger-fn open-sig toggle!)))
             (wrapper #f)
             (popup-host
              (mount-vnode
                (ui-show open-sig
                  (lambda ()
                    (let-values (((tx ty) (node-absolute-xy trigger-node)))
                      (let* ((th (node-rect-h trigger-node))
                             (wx (if wrapper (node-rect-x wrapper) tx))
                             (wy (if wrapper (node-rect-y wrapper) ty))
                             (ws (untrack (lambda () (signal-get window-size-signal))))
                             (win-w (let ((w (vector-ref ws 0))) (if (> w 0.0) w 1200.0)))
                             (win-h (let ((h (vector-ref ws 1))) (if (> h 0.0) h 760.0)))
                             (px (max 8.0 (min (- win-w 180.0) tx)))
                             (py (if (eq? placement 'top-start)
                                     (max 8.0 (- ty gap 28.0))
                                     (let ((below (+ ty th gap)))
                                       (if (> (+ below 120.0) win-h)
                                           (max 8.0 (- ty gap 120.0))
                                           below))))
                             (dy0 (if (eq? placement 'top-start) 4.0 -4.0))
                             (panel
                              (mount-vnode
                                `(box (position absolute
                                       x ,(if dismiss-on-backdrop? px 0.0)
                                       y ,(if dismiss-on-backdrop? py 0.0)
                                       initial ((opacity 0.0) (translate-y ,dy0) (scale 0.98))
                                       animate ((opacity 1.0) (translate-y 0.0) (scale 1.0))
                                       transition ((transform 'spring 480.0 34.0)))
                                   ,(popup-fn close!)))))
                        (if dismiss-on-backdrop?
                            (let* ((backdrop
                                    (mount-vnode
                                      `(box (width ,win-w height ,win-h)
                                         ,panel)))
                                   (pnode
                                    (mount-vnode
                                      `(portal (position absolute
                                                x ,(- 0.0 wx) y ,(- 0.0 wy)
                                                width ,win-w height ,win-h)
                                         ,backdrop))))
                              (node-prop-set! panel 'on-mouse-down
                                (compose-handler (node-prop-ref panel 'on-mouse-down #f)
                                                 (lambda (_) 'stop)))
                              (node-prop-set! backdrop 'on-mouse-down
                                (lambda (_) (close!) 'stop))
                              (node-prop-set! backdrop 'focusable #t)
                              (node-prop-set! backdrop 'on-key-down
                                (lambda (ev)
                                  (if (= (car ev) KEY-ESCAPE)
                                      (begin (close!) 'stop)
                                      #f)))
                              pnode)
                            (mount-vnode
                              `(portal (position absolute
                                        x ,(- px wx) y ,(- py wy))
                                 ,panel))))))))))
        (node-prop-set! popup-host 'position 'absolute)
        (set! wrapper (mount-vnode `(box (direction column) ,trigger-node ,popup-host)))
        (node-prop-set! wrapper 'on-key-down
          (compose-handler (node-prop-ref wrapper 'on-key-down #f)
                           (lambda (ev)
                             (if (and (untrack (lambda () (signal-get open-sig)))
                                      (= (car ev) KEY-ESCAPE))
                                 (begin (close!) 'stop)
                                 #f))))
        wrapper))
))
