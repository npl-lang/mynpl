; (npl ui anim) — declarative SXML motion helpers.
;
; Motion declarations are expanded at mount time into existing C-owned spring
; channels (tx=0, ty=1, scale=2, opacity=3).  No Scheme callback runs per
; frame; the C tick advances all springs at 120Hz.
(define-library (npl ui anim)
  (export motion-prop? apply-motion! motion-target!
          spring-from-response
          motion-m3-emphasized-decel motion-m3-emphasized-accel motion-m3-standard
          motion-fluent-decel motion-fluent-fast
          motion-carbon-productive motion-carbon-expressive
          motion-apple-snappy motion-apple-bouncy motion-apple-smooth
          ui-timeline to to-tween stagger parallel)
  (import (scheme base)
          (scheme inexact)
          (npl ui native)
          (npl ui scene)
          (npl ui async)
          (npl thread virtual))
  (begin
    (define (motion-prop? key)
      (and (memq key '(transition initial animate exit while-hover while-tap
                                  layout-id))
           #t))

    (define (motion-get vals key default)
      (let ((p (if (pair? vals) (assq key vals) #f)))
        (if p
            (let ((v (cdr p)))
              (if (pair? v) (car v) v))
            default)))

    (define (spring-params props)
      (let ((tr (if (pair? props) (assq 'transition props) #f)))
        (let loop ((xs (if tr (cdr tr) '())) (k 380.0) (d 28.0))
          (if (null? xs)
              (cons k d)
              (let ((a (car xs)))
                (if (and (pair? a) (eq? (car a) 'transform))
                    (let ((rest (cdr a)))
                      (cond
                        ((and (pair? rest) (eq? (car rest) 'tween) (>= (length rest) 6))
                         (list 'tween (inexact (list-ref rest 1))
                               (inexact (list-ref rest 2)) (inexact (list-ref rest 3))
                               (inexact (list-ref rest 4)) (inexact (list-ref rest 5))))
                        ((and (pair? rest) (eq? (car rest) 'spring-response) (>= (length rest) 3))
                         (spring-from-response (list-ref rest 1) (list-ref rest 2)))
                        ((and (pair? rest) (pair? (car rest))
                              (or (eq? (caar rest) 'tween)
                                  (and (number? (caar rest)) (number? (cdar rest)))))
                         (car rest))
                        (else
                         (let ((nums (if (and (pair? rest) (not (number? (car rest))))
                                         (cdr rest)
                                         rest)))
                           (loop (cdr xs)
                                 (if (and (pair? nums) (number? (car nums)))
                                     (inexact (car nums)) k)
                                 (if (and (pair? nums) (pair? (cdr nums)) (number? (cadr nums)))
                                     (inexact (cadr nums)) d))))))
                    (loop (cdr xs) k d)))))))

    ;; Apple HIG physics spring conversion: (response, damping-ratio) -> (k . d)
    (define (spring-from-response response damping-ratio)
      (let* ((r (max 0.05 (inexact response)))
             (zeta (max 0.05 (inexact damping-ratio)))
             (omega (/ 6.283185307179586 r)))
        (cons (* omega omega) (* 2.0 zeta omega))))

    ;; Official motion curve presets for all 4 design systems:
    ;; Tween spec format: (list 'tween duration x1 y1 x2 y2)
    ;; Spring spec format: (cons stiffness damping)
    (define motion-m3-emphasized-decel (list 'tween 0.40 0.05 0.70 0.10 1.00))
    (define motion-m3-emphasized-accel (list 'tween 0.20 0.30 0.00 0.80 0.15))
    (define motion-m3-standard         (list 'tween 0.30 0.20 0.00 0.00 1.00))
    (define motion-fluent-decel        (list 'tween 0.187 0.10 0.90 0.20 1.00))
    (define motion-fluent-fast         (list 'tween 0.10 0.00 0.00 0.00 1.00))
    (define motion-carbon-productive   (list 'tween 0.11 0.20 0.00 0.38 0.90))
    (define motion-carbon-expressive   (list 'tween 0.24 0.40 0.14 0.30 1.00))
    (define motion-apple-snappy        (spring-from-response 0.30 0.86))
    (define motion-apple-bouncy        (spring-from-response 0.38 0.70))
    (define motion-apple-smooth        (spring-from-response 0.35 1.00))

    (define (drive-channel! node ch val spec)
      (if (and (pair? spec) (eq? (car spec) 'tween))
          (node-animate-tween! node ch (inexact val)
                               (list-ref spec 1) (list-ref spec 2)
                               (list-ref spec 3) (list-ref spec 4)
                               (list-ref spec 5))
          (node-animate-spring! node ch (inexact val) (car spec) (cdr spec))))

    (define (motion-target! node props . opt-spec)
      (let ((spec (if (null? opt-spec) (cons 380.0 28.0) (car opt-spec))))
        (let ((v (motion-get props 'translate-x #f)))
          (if v (drive-channel! node 0 v spec)))
        (let ((v (motion-get props 'translate-y #f)))
          (if v (drive-channel! node 1 v spec)))
        (let ((v (motion-get props 'scale #f)))
          (if v (drive-channel! node 2 v spec)))
        (let ((v (motion-get props 'opacity #f)))
          (if v (drive-channel! node 3 v spec)))))

    (define (default-values)
      '((translate-x 0.0) (translate-y 0.0) (scale 1.0) (opacity 1.0)))

    (define (compose-callback node key base-props target-props kd)
      (let ((prev (node-prop-ref node key #f)))
        (node-prop-set!
          node key
          (lambda args
            (if prev (apply prev args))
            (motion-target! node target-props kd)
            #t))))

    (define (apply-motion! node props)
      (let* ((kd (spring-params props))
             (init (assq 'initial props))
             (anim (assq 'animate props))
             (base (if anim (cdr anim) (default-values)))
             (hover (assq 'while-hover props))
             (tap (assq 'while-tap props)))
        ;; Initial state is written to the C node before any spring starts.
        (if init
            (let ((vals (cdr init)))
              (node-transform-set!
                node
                (inexact (motion-get vals 'translate-x
                                     (node-translate-x node)))
                (inexact (motion-get vals 'translate-y
                                     (node-translate-y node)))
                (inexact (motion-get vals 'scale (node-scale-x node)))
                (inexact (motion-get vals 'scale (node-scale-y node)))
                (inexact (motion-get vals 'opacity (node-opacity node))))))
        (if anim (motion-target! node (cdr anim) kd))
        (if hover
            (begin
              (let* ((hv (cdr hover))
                     (prev (node-prop-ref node 'on-hover-change #f)))
                (node-prop-set!
                  node 'on-hover-change
                  (lambda (h)
                    (if prev (prev h))
                    (motion-target! node (if h hv base) kd))))
              ;; Hover target for the false branch is restored by the same
              ;; callback; compose-callback is used for tap state below.
              ))
        (if tap
            (let ((tv (cdr tap)))
              (let ((prev-down (node-prop-ref node 'on-mouse-down #f)))
                (node-prop-set!
                  node 'on-mouse-down
                  (lambda args
                    (if prev-down (apply prev-down args))
                    (motion-target! node tv kd)
                    'stop)))
              (let ((prev-up (node-prop-ref node 'on-mouse-up #f)))
                (node-prop-set!
                  node 'on-mouse-up
                  (lambda args
                    (if prev-up (apply prev-up args))
                    (motion-target! node base kd)
                    'stop)))))))

    ;; ---- Timeline sugar -------------------------------------------------
    (define (to target props . opt)
      (let* ((kd (cond
                   ((and (pair? opt) (eq? (car opt) 'spring))
                    (cons (if (> (length opt) 1) (inexact (cadr opt)) 380.0)
                          (if (> (length opt) 2)
                              (inexact (car (cdr (cdr opt)))) 28.0)))
                   ((pair? opt) (car opt))
                   (else (cons 380.0 28.0))))
             (nodes (if (pair? target) target (list target))))
        (for-each (lambda (n) (motion-target! n props kd)) nodes)))

    (define (parallel . actions)
      (for-each (lambda (a) (if (procedure? a) (a))) actions))

    (define (stagger delay nodes action)
      (let loop ((ns nodes) (i 0))
        (if (pair? ns)
            (begin
              (ui-spawn-async
                (lambda ()
                  (virtual-thread-sleep! (* i delay))
                  (ui-enqueue-main! (lambda () (action (car ns)))))
                #f)
              (loop (cdr ns) (+ i 1))))))

    (define (to-tween target props tween-spec)
      (let ((nodes (if (pair? target) target (list target))))
        (for-each (lambda (n) (motion-target! n props tween-spec)) nodes)))

    (define (ui-timeline . actions)
      (for-each (lambda (a) (if (procedure? a) (a))) actions))))
