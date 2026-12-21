; (npl ui inspector-model) — SXML Tree Introspection, Style/Animation/Event
; Classification, Pick-at-XY, Live Diagnostics, and Console Log Buffer.
(define-library (npl ui inspector-model)
  (export ui-devtools-log! ui-devtools-warn! ui-devtools-error!
          ui-devtools-logs-sig ui-devtools-clear-logs!
          devtools-node?
          inspector-find-node-by-id inspector-pick-at
          inspector-flatten-tree inspector-node-tag-label
          inspector-classify-props inspector-scan-issues
          inspector-color-prop? inspector-fmt-num inspector-fmt-hex)
  (import (scheme base)
          (scheme inexact)
          (npl ui signal)
          (npl ui scene))
  (begin
    ;; ---- Runtime Console Log Buffer (capped at 120 entries) -----------
    (define *devtools-logs-sig* (make-signal '()))
    (define *devtools-log-seq* 0)

    (define (ui-devtools-logs-sig) *devtools-logs-sig*)
    (define (ui-devtools-clear-logs!) (signal-set! *devtools-logs-sig* '()))

    (define (push-log! level tag msg)
      (set! *devtools-log-seq* (+ *devtools-log-seq* 1))
      (let* ((entry (list *devtools-log-seq* level tag msg))
             (cur (untrack (lambda () (signal-get *devtools-logs-sig*))))
             (next (cons entry cur)))
        (signal-set! *devtools-logs-sig*
          (if (> (length next) 120)
              (let loop ((xs next) (k 120) (acc '()))
                (if (or (null? xs) (= k 0)) (reverse acc)
                    (loop (cdr xs) (- k 1) (cons (car xs) acc))))
              next))))

    (define (ui-devtools-log! tag msg)   (push-log! 'info  tag msg))
    (define (ui-devtools-warn! tag msg)  (push-log! 'warn  tag msg))
    (define (ui-devtools-error! tag msg) (push-log! 'error tag msg))

    ;; ---- Formatting Helpers -------------------------------------------
    (define HEX-DIGITS "0123456789ABCDEF")

    (define (inspector-fmt-hex n)
      (if (not (number? n))
          "#00000000"
          (let ((out (make-string 9 #\#)))
            (let loop ((i 8) (v (exact (floor n))))
              (if (>= i 1)
                  (begin
                    (string-set! out i (string-ref HEX-DIGITS (modulo v 16)))
                    (loop (- i 1) (quotient v 16)))))
            out)))

    (define (inspector-fmt-num x)
      (if (not (number? x))
          "0"
          (let* ((r (exact (round (* (inexact x) 10.0))))
                 (neg? (< r 0))
                 (ar (abs r))
                 (whole (quotient ar 10))
                 (frac (modulo ar 10)))
            (string-append (if neg? "-" "")
                           (number->string whole)
                           (if (= frac 0) ""
                               (string-append "." (number->string frac)))))))

    (define (inspector-color-prop? key)
      (and (memq key '(bg bg2 color border-color shadow-color glass-tint glass-rim)) #t))

    (define (truncate-str s max-len)
      (if (<= (string-length s) max-len)
          s
          (string-append (substring s 0 (- max-len 1)) "…")))

    (define HANDLER-KEYS
      '(on-click on-mouse-down on-mouse-up on-mouse-move on-hover-change
        on-wheel on-key-down on-key-up on-char on-ime on-focus on-blur on-paint))

    (define (fmt-value key raw)
      (if (and (procedure? raw) (memq key HANDLER-KEYS))
          "<handler>"
          (let* ((reactive? (procedure? raw))
                 (val (if reactive?
                          (guard (exn (else '<error>))
                            (untrack raw))
                          raw))
                 (base
                   (cond
                     ((eq? val '<error>) "<error>")
                     ((and (inspector-color-prop? key) (number? val))
                      (if (= val 0) "transparent" (inspector-fmt-hex val)))
                     ((number? val) (inspector-fmt-num val))
                     ((boolean? val) (if val "#t" "#f"))
                     ((symbol? val) (symbol->string val))
                     ((string? val) (string-append "\"" (truncate-str val 28) "\""))
                     ((procedure? val) "<fn>")
                     ((pair? val)
                      (let loop ((xs val) (acc '()) (k 0))
                        (cond
                          ((or (not (pair? xs)) (>= k 6))
                           (string-append "("
                             (let jloop ((ys (reverse acc)) (s ""))
                               (if (null? ys) s
                                   (jloop (cdr ys)
                                          (if (= (string-length s) 0) (car ys)
                                              (string-append s " " (car ys))))))
                             (cond
                               ((null? xs) ")")
                               ((pair? xs) " …)")
                               (else (string-append " . " (fmt-value 'item xs) ")")))))
                          (else
                           (loop (cdr xs) (cons (fmt-value 'item (car xs)) acc) (+ k 1))))))
                     (else "()"))))
            (if reactive? (string-append base " [reactive]") base))))

    ;; ---- Scene Tree Helpers -------------------------------------------
    (define (devtools-node? node)
      (let loop ((n node))
        (cond
          ((not n) #f)
          ((node-prop-ref n 'devtools-ignore #f) #t)
          (else (loop (node-parent n))))))

    (define (inspector-find-node-by-id root target-id)
      (if (or (not root) (devtools-node? root))
          #f
          (if (= (node-id root) target-id)
              root
              (let loop ((cs (node-children root)))
                (if (null? cs)
                    #f
                    (let ((hit (inspector-find-node-by-id (car cs) target-id)))
                      (if hit hit (loop (cdr cs)))))))))

    ;; Hit-test excluding devtools-ignore subtrees (for Pick Element mode)
    (define (pick-in-subtree node mx my ox oy portals?)
      (if (or (not node) (devtools-node? node) (node-prop-ref node 'hidden #f))
          #f
          (if (and (not portals?) (eq? (node-kind node) 'portal))
              #f
              (let* ((x (+ (node-rect-x node) ox (node-translate-x node)))
                     (y (+ (node-rect-y node) oy (node-translate-y node)))
                     (w (node-rect-w node))
                     (h (node-rect-h node))
                     (inside? (and (>= mx x) (<= mx (+ x w))
                                   (>= my y) (<= my (+ y h))))
                     (clip? (or (node-prop-ref node 'clip #f)
                                (eq? (node-kind node) 'scroll-view))))
                (if (and clip? (not inside?))
                    #f
                    (let ((cx (+ (- ox (node-scroll-x node)) (node-translate-x node)))
                          (cy (+ (- oy (node-scroll-y node)) (node-translate-y node))))
                      (let loop ((cs (reverse (node-children node))))
                        (if (null? cs)
                            (if inside? node #f)
                            (let ((hit (pick-in-subtree (car cs) mx my cx cy portals?)))
                              (if hit hit (loop (cdr cs))))))))))))

    (define (collect-app-portals node acc)
      (cond
        ((or (not node) (devtools-node? node)) acc)
        ((eq? (node-kind node) 'portal) (cons node acc))
        (else
         (let loop ((cs (node-children node)) (a acc))
           (if (null? cs) a (loop (cdr cs) (collect-app-portals (car cs) a)))))))

    (define (inspector-pick-at root mx my)
      (let loop ((ps (collect-app-portals root '())))
        (if (null? ps)
            (pick-in-subtree root mx my 0.0 0.0 #f)
            (let ((hit (pick-in-subtree (car ps) mx my 0.0 0.0 #t)))
              (if hit hit (loop (cdr ps)))))))

    ;; ---- XML-like SXML Tree Flattening --------------------------------
    (define (inspector-node-tag-label node)
      (let* ((kind (symbol->string (node-kind node)))
             (id-s (number->string (node-id node)))
             (w-s  (inspector-fmt-num (node-rect-w node)))
             (h-s  (inspector-fmt-num (node-rect-h node)))
             (txt-raw (node-prop-ref node 'text #f))
             (txt-val (if (procedure? txt-raw)
                          (guard (exn (else "")) (untrack txt-raw))
                          txt-raw))
             (txt-s (if (and (string? txt-val) (> (string-length txt-val) 0))
                        (string-append " \"" (truncate-str txt-val 20) "\"")
                        "")))
        (string-append "<" kind " #" id-s " " w-s "×" h-s txt-s ">")))

    (define (node-text-preview node)
      (let* ((txt-raw (node-prop-ref node 'text #f))
             (txt-val (if (procedure? txt-raw)
                          (guard (exn (else "")) (untrack txt-raw))
                          txt-raw)))
        (if (and (string? txt-val) (> (string-length txt-val) 0))
            (string-append "\"" (truncate-str txt-val 22) "\"")
            "")))

    (define (node-badge-preview node)
      (cond
        ((node-prop-ref node 'hidden #f) "hidden")
        ((or (node-prop-ref node 'on-click #f)
             (node-prop-ref node 'on-mouse-down #f)) "@click")
        ((node-prop-ref node 'on-paint #f) "canvas")
        (else "")))

    (define (app-children node)
      (let loop ((cs (node-children node)) (acc '()))
        (if (null? cs)
            (reverse acc)
            (loop (cdr cs)
                  (if (devtools-node? (car cs)) acc (cons (car cs) acc))))))

    ;; Returns list of (list node depth has-children? expanded? kind-str id-str size-str text-str badge-str)
    (define (inspector-flatten-tree root collapsed-ids max-rows)
      (let ((rows '()) (count 0))
        (define (walk node depth)
          (if (and node (not (devtools-node? node)) (< count max-rows))
              (let* ((kids (app-children node))
                     (has-kids? (pair? kids))
                     (expanded? (not (memv (node-id node) collapsed-ids)))
                     (kind-s (symbol->string (node-kind node)))
                     (id-s   (string-append "#" (number->string (node-id node))))
                     (size-s (string-append (inspector-fmt-num (node-rect-w node))
                                            "×"
                                            (inspector-fmt-num (node-rect-h node))))
                     (txt-s  (node-text-preview node))
                     (bdg-s  (node-badge-preview node)))
                (set! rows (cons (list node depth has-kids? expanded?
                                       kind-s id-s size-s txt-s bdg-s)
                                 rows))
                (set! count (+ count 1))
                (if (and has-kids? expanded?)
                    (for-each (lambda (c) (walk c (+ depth 1))) kids)))))
        (walk root 0)
        (reverse rows)))

    ;; ---- Property Classification (Layout / Styles / Animation / Events)
    (define LAYOUT-KEYS
      '(direction display flex flex-shrink flex-wrap gap padding margin
        width height min-width max-width min-height max-height
        align align-self justify grid-cols col-span
        position pos-x pos-y clip hidden))

    (define ANIM-KEYS
      '(transition while-hover while-tap enter layout-id oscillate))

    (define EVENT-KEYS
      '(on-click on-mouse-down on-mouse-up on-mouse-move on-hover-change
        on-wheel on-key-down on-key-up on-char on-ime on-focus on-blur
        on-paint focusable))

    ;; Returns (list layout-rows style-rows anim-rows event-rows)
    ;; Each row is (list key-str val-str color-int-or-#f)
    (define (inspector-classify-props node)
      (let-values (((ax ay) (node-absolute-xy node)))
        (let ((layout-rows
                (list
                  (list "rect"
                        (string-append "x=" (inspector-fmt-num (node-rect-x node))
                                       " y=" (inspector-fmt-num (node-rect-y node))
                                       " w=" (inspector-fmt-num (node-rect-w node))
                                       " h=" (inspector-fmt-num (node-rect-h node)))
                        #f)
                  (list "screen-xy"
                        (string-append "(" (inspector-fmt-num ax) ", " (inspector-fmt-num ay) ")")
                        #f)
                  (list "scroll"
                        (string-append "(" (inspector-fmt-num (node-scroll-x node))
                                       ", " (inspector-fmt-num (node-scroll-y node)) ")")
                        #f)))
              (style-rows '())
              (anim-rows
                (list
                  (list "translate"
                        (string-append "tx=" (inspector-fmt-num (node-translate-x node))
                                       " ty=" (inspector-fmt-num (node-translate-y node)))
                        #f)
                  (list "scale"
                        (string-append "sx=" (inspector-fmt-num (node-scale-x node))
                                       " sy=" (inspector-fmt-num (node-scale-y node)))
                        #f)
                  (list "rotate / opacity"
                        (string-append (inspector-fmt-num (node-rotate node)) " rad · "
                                       (inspector-fmt-num (node-opacity node)))
                        #f)))
              (event-rows
                (list
                  (list "state"
                        (string-append
                          (if (node-hovered? node) "HOVER " "")
                          (if (node-active? node) "ACTIVE " "")
                          (if (node-focused? node) "FOCUSED " "")
                          (if (node-focus-visible? node) "FOCUS-RING" ""))
                        #f))))
          (for-each
            (lambda (entry)
              (let* ((k (car entry))
                     (v (cdr entry))
                     (ks (symbol->string k))
                     (vs (fmt-value k v))
                     (swatch (if (inspector-color-prop? k)
                                 (let ((cv (if (procedure? v)
                                               (guard (exn (else 0)) (untrack v))
                                               v)))
                                   (if (and (number? cv) (> cv 0)) cv #f))
                                 #f))
                     (row (list ks vs swatch)))
                (cond
                  ((eq? k 'devtools-ignore) #f)
                  ((memq k LAYOUT-KEYS) (set! layout-rows (append layout-rows (list row))))
                  ((memq k ANIM-KEYS)   (set! anim-rows (append anim-rows (list row))))
                  ((memq k EVENT-KEYS)  (set! event-rows (append event-rows (list row))))
                  (else                 (set! style-rows (append style-rows (list row)))))))
            (node-props node))
          (list layout-rows style-rows anim-rows event-rows))))

    ;; ---- Live Automatic Diagnostics Scanner ---------------------------
    ;; Returns list of (list severity node-id title detail)
    (define (inspector-scan-issues root win-w win-h)
      (let ((issues '()))
        (define (add! sev id title detail)
          (if (< (length issues) 60)
              (set! issues (cons (list sev id title detail) issues))))
        (define (walk node)
          (if (and node (not (devtools-node? node)) (not (node-prop-ref node 'hidden #f)))
              (let* ((id (node-id node))
                     (kind (node-kind node))
                     (w (node-rect-w node))
                     (h (node-rect-h node)))
                (let-values (((ax ay) (node-absolute-xy node)))
                  (if (eq? kind 'portal)
                      (cond
                        ((or (<= w 0.0) (<= h 0.0))
                         (add! 'warn id
                               (string-append "<portal #" (number->string id) "> has 0×0 size")
                               "Use (portal x y w h child) with explicit width/height."))
                        ((or (>= ax win-w) (>= ay win-h) (<= (+ ax w) 0.0) (<= (+ ay h) 0.0))
                         (add! 'warn id
                               (string-append "<portal #" (number->string id) "> is off-screen")
                               (string-append "abs=(" (inspector-fmt-num ax) "," (inspector-fmt-num ay)
                                              ") viewport=" (inspector-fmt-num win-w) "×" (inspector-fmt-num win-h))))))
                  (if (and (or (node-prop-ref node 'on-click #f)
                               (node-prop-ref node 'on-mouse-down #f))
                           (or (<= w 0.0) (<= h 0.0)))
                      (add! 'warn id
                            (string-append "Clickable <" (symbol->string kind) " #" (number->string id) "> has 0×0 bounds")
                            "Element cannot receive pointer clicks."))
                  (if (and (node-prop-ref node 'clip #f)
                           (not (eq? kind 'scroll-view))
                           (> w 0.0) (> h 0.0))
                      (for-each
                        (lambda (c)
                          (if (and (not (devtools-node? c))
                                   (not (node-prop-ref c 'hidden #f))
                                   (not (eq? (node-kind c) 'portal)))
                              (let ((cw (node-rect-w c)) (ch (node-rect-h c)))
                                (if (or (> (+ (node-rect-x c) cw) (+ (node-rect-x node) w 6.0))
                                        (> (+ (node-rect-y c) ch) (+ (node-rect-y node) h 6.0)))
                                    (add! 'info (node-id c)
                                          (string-append "<" (symbol->string (node-kind c)) " #"
                                                         (number->string (node-id c)) "> clipped by parent #"
                                                         (number->string id))
                                          (string-append "child " (inspector-fmt-num cw) "×" (inspector-fmt-num ch)
                                                         " inside " (inspector-fmt-num w) "×" (inspector-fmt-num h)))))))
                        (node-children node))))
                (for-each walk (node-children node)))))
        (walk root)
        (reverse issues)))
))
