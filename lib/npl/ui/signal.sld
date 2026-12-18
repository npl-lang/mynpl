; (npl ui signal) — Glitch-Free Push-Pull Fine-Grained Reactive Engine.
;
; Built directly on NPL's SRFI 226 (npl control *) primitives:
;   - Observer tracking & untrack via (npl control marks)
;   - Owner scope & cascade disposal via (npl control marks)
;   - Nested batch transactions via (npl control parameters)
;   - Per-thread dirty effect queue via (npl control thread-locals)
;   - Context snapshot propagation via current-parameterization
;   - Suspense & ErrorBoundary via (npl control prompts)
(define-library (npl ui signal)
  (export make-signal signal? signal-get signal-peek signal-set! signal-update!
          make-computed computed?
          create-effect batch untrack
          create-root create-owner dispose-owner! on-cleanup current-owner
          suspense-prompt-tag error-boundary-prompt-tag
          with-suspense with-error-boundary
          make-resource resource? resource-state resource-value resource-error
          resource-resolve! resource-reject! resource-refetch!)
  (import (except (scheme base) make-parameter)
          (npl control prompts)
          (npl control thread-locals)
          (npl list))
  (begin
    ;; Per-thread scheduler & reactive context state (stored in a single
    ;; thread-local record to avoid allocating BOX_CONTINUATION_SEGMENT /
    ;; BOX_WIND_FRAME / closures on every signal read, effect, or batch).
    (define-record-type <ui-sched>
      (%make-ui-sched pending flushing? observer owner batch-depth)
      ui-sched?
      (pending sched-pending sched-pending-set!)
      (flushing? sched-flushing? sched-flushing-set!)
      (observer sched-observer sched-observer-set!)
      (owner sched-owner sched-owner-set!)
      (batch-depth sched-batch-depth sched-batch-depth-set!))

    (define ui-sched-tl (make-thread-local #f))

    (define (current-sched)
      (let ((s (tlref ui-sched-tl)))
        (if s
            s
            (let ((ns (%make-ui-sched '() #f #f #f 0)))
              (tlset! ui-sched-tl ns)
              ns))))

    ;; Reactive graph nodes: source signal, computed memo, side effect, owner.
    (define-record-type <ui-owner>
      (%make-ui-owner parent children effects cleanups disposed?)
      ui-owner?
      (parent owner-parent)
      (children owner-children owner-children-set!)
      (effects owner-effects owner-effects-set!)
      (cleanups owner-cleanups owner-cleanups-set!)
      (disposed? owner-disposed? owner-disposed-set!))

    (define-record-type <ui-signal>
      (%make-ui-signal val ver eq-proc subs)
      %ui-signal?
      (val sig-val sig-val-set!)
      (ver sig-ver sig-ver-set!)
      (eq-proc sig-eq)
      (subs sig-subs sig-subs-set!))

    (define-record-type <ui-computed>
      (%make-ui-computed thunk val ver eq-proc state deps subs)
      %ui-computed?
      (thunk comp-thunk)
      (val comp-val comp-val-set!)
      (ver comp-ver comp-ver-set!)
      (eq-proc comp-eq)
      (state comp-state comp-state-set!)  ; 'clean | 'check | 'dirty
      (deps comp-deps comp-deps-set!)     ; list of (node . seen-version)
      (subs comp-subs comp-subs-set!))

    (define-record-type <ui-effect>
      (%make-ui-effect thunk state deps queued? disposed? owner)
      %ui-effect?
      (thunk eff-thunk eff-thunk-set!)
      (state eff-state eff-state-set!)    ; 'clean | 'check | 'dirty
      (deps eff-deps eff-deps-set!)
      (queued? eff-queued? eff-queued-set!)
      (disposed? eff-disposed? eff-disposed-set!)
      (owner eff-owner eff-owner-set!))

    ;; Public callable wrappers store their underlying record in a side table
    ;; or closure; here we return a procedure for ergonomic (sig) reads and
    ;; attach a weak-free tag check via a tiny lookup helper.
    (define-record-type <signal-handle>
      (%make-signal-handle kind node)
      signal-handle?
      (kind handle-kind)
      (node handle-node))

    (define (current-observer)
      (sched-observer (current-sched)))

    (define (current-owner)
      (sched-owner (current-sched)))

    (define (memq? item lst)
      (and (memq item lst) #t))

    (define (node-subs node)
      (if (%ui-signal? node) (sig-subs node) (comp-subs node)))

    (define (node-subs-set! node subs)
      (if (%ui-signal? node)
          (sig-subs-set! node subs)
          (comp-subs-set! node subs)))

    (define (node-version node)
      (if (%ui-signal? node) (sig-ver node) (comp-ver node)))

    (define (subscribe-current! source-node)
      (let ((obs (current-observer)))
        (if obs
            (let ((subs (node-subs source-node))
                  (ver (node-version source-node)))
              (if (not (memq? obs subs))
                  (node-subs-set! source-node (cons obs subs)))
              (cond
                ((%ui-computed? obs)
                 (comp-deps-set! obs (cons (cons source-node ver) (comp-deps obs))))
                ((%ui-effect? obs)
                 (eff-deps-set! obs (cons (cons source-node ver) (eff-deps obs)))))))))

    (define (unlink-deps! obs deps)
      (let loop ((d deps))
        (if (pair? d)
            (let ((src (caar d)))
              (node-subs-set! src (delete obs (node-subs src) eq?))
              (loop (cdr d))))))

    ;; Push phase: mark direct downstream dirty, transitive downstream check,
    ;; and schedule affected effects without recomputing values yet.
    (define (enqueue-effect! eff)
      (if (and (not (eff-disposed? eff)) (not (eff-queued? eff)))
          (let ((sched (current-sched)))
            (eff-queued-set! eff #t)
            (sched-pending-set! sched (cons eff (sched-pending sched))))))

    (define (propagate-mark! subs next-state)
      (let loop ((s subs))
        (if (pair? s)
            (let ((sub (car s)))
              (cond
                ((%ui-computed? sub)
                 (let ((st (comp-state sub)))
                   (if (or (eq? st 'clean)
                           (and (eq? st 'check) (eq? next-state 'dirty)))
                       (begin
                         (comp-state-set! sub next-state)
                         (propagate-mark! (comp-subs sub) 'check)))))
                ((%ui-effect? sub)
                 (if (not (eff-disposed? sub))
                     (begin
                       (if (or (eq? (eff-state sub) 'clean)
                               (and (eq? (eff-state sub) 'check) (eq? next-state 'dirty)))
                           (eff-state-set! sub next-state))
                       (enqueue-effect! sub)))))
              (loop (cdr s))))))

    ;; Pull phase: verify dependencies lazily (Glitch-Free).
    (define (deps-changed? deps)
      (cond
        ((null? deps) #f)
        (else
         (let* ((entry (car deps))
                (src (car entry))
                (seen (cdr entry)))
           (if (%ui-computed? src)
               (pull-computed! src))
           (if (not (= (node-version src) seen))
               #t
               (deps-changed? (cdr deps)))))))

    (define (pull-computed! comp)
      (let ((st (comp-state comp)))
        (cond
          ((eq? st 'clean) (comp-val comp))
          ((eq? st 'check)
           (if (deps-changed? (comp-deps comp))
               (begin
                 (comp-state-set! comp 'dirty)
                 (pull-computed! comp))
               (begin
                 (comp-state-set! comp 'clean)
                 (comp-val comp))))
          (else
           ;; 'dirty: recompute under observer context
           (unlink-deps! comp (comp-deps comp))
           (comp-deps-set! comp '())
           (let* ((sched (current-sched))
                  (prev-obs (sched-observer sched)))
             (sched-observer-set! sched comp)
             (let ((new-val
                    (with-exception-handler
                      (lambda (err)
                        (sched-observer-set! sched prev-obs)
                        (raise err))
                      (comp-thunk comp))))
               (sched-observer-set! sched prev-obs)
               (let ((changed? (or (= (comp-ver comp) 0)
                                   (not ((comp-eq comp) (comp-val comp) new-val)))))
                 (comp-val-set! comp new-val)
                 (if changed?
                     (comp-ver-set! comp (+ (comp-ver comp) 1)))
                 (comp-state-set! comp 'clean)
                 new-val)))))))

    (define (run-effect! eff)
      (if (not (eff-disposed? eff))
          (let ((st (eff-state eff)))
            (let ((should-run?
                   (cond
                     ((eq? st 'dirty) #t)
                     ((eq? st 'check) (deps-changed? (eff-deps eff)))
                     (else #f))))
              (if should-run?
                  (let* ((sched (current-sched))
                         (prev-obs (sched-observer sched)))
                    (unlink-deps! eff (eff-deps eff))
                    (eff-deps-set! eff '())
                    (eff-state-set! eff 'clean)
                    (sched-observer-set! sched eff)
                    (with-exception-handler
                      (lambda (err)
                        (sched-observer-set! sched prev-obs)
                        (raise err))
                      (eff-thunk eff))
                    (sched-observer-set! sched prev-obs))
                  (eff-state-set! eff 'clean))))))

    (define (flush-effects!)
      (let ((sched (current-sched)))
        (if (and (= (sched-batch-depth sched) 0) (not (sched-flushing? sched)))
            (begin
              (sched-flushing-set! sched #t)
              (with-exception-handler
                (lambda (err)
                  (sched-flushing-set! sched #f)
                  (raise err))
                (lambda ()
                  (let loop ()
                    (let ((queue (sched-pending sched)))
                      (if (not (null? queue))
                          (begin
                            (sched-pending-set! sched '())
                            (let run-loop ((q (reverse queue)))
                              (if (pair? q)
                                  (let ((eff (car q)))
                                    (eff-queued-set! eff #f)
                                    (run-effect! eff)
                                    (run-loop (cdr q)))))
                            (loop)))))))
              (sched-flushing-set! sched #f)))))

    ;; Public Signal / Computed / Effect API
    (define (make-signal initial . opt-eq)
      (let* ((eqp (if (null? opt-eq) equal? (car opt-eq)))
             (node (%make-ui-signal initial 1 eqp '())))
        (%make-signal-handle 'signal node)))

    (define (signal? x)
      (and (signal-handle? x) (eq? (handle-kind x) 'signal)))

    (define (computed? x)
      (and (signal-handle? x) (eq? (handle-kind x) 'computed)))

    (define (signal-get x)
      (cond
        ((signal? x)
         (let ((node (handle-node x)))
           (subscribe-current! node)
           (sig-val node)))
        ((computed? x)
         (let ((node (handle-node x)))
           (pull-computed! node)
           (subscribe-current! node)
           (comp-val node)))
        ((procedure? x) (x))
        (else (error "signal-get: expected signal or computed" x))))

    ;; Zero-allocation untracked read (avoids untrack + lambda closure)
    (define (signal-peek x)
      (cond
        ((signal? x) (sig-val (handle-node x)))
        ((computed? x)
         (let ((node (handle-node x)))
           (pull-computed! node)
           (comp-val node)))
        ((procedure? x) (x))
        (else (error "signal-peek: expected signal or computed" x))))

    (define (signal-set! sig new-val)
      (if (not (signal? sig))
          (error "signal-set!: expected signal" sig))
      (let ((node (handle-node sig)))
        (if (not ((sig-eq node) (sig-val node) new-val))
            (begin
              (sig-val-set! node new-val)
              (sig-ver-set! node (+ (sig-ver node) 1))
              (propagate-mark! (sig-subs node) 'dirty)
              (flush-effects!)))
        new-val))

    (define (signal-update! sig fn)
      (signal-set! sig (fn (signal-peek sig))))

    (define (make-computed thunk . opt-eq)
      (let* ((eqp (if (null? opt-eq) equal? (car opt-eq)))
             (node (%make-ui-computed thunk #f 0 eqp 'dirty '() '())))
        (%make-signal-handle 'computed node)))

    (define (dispose-effect! eff)
      (if (not (eff-disposed? eff))
          (begin
            (eff-disposed-set! eff #t)
            (unlink-deps! eff (eff-deps eff))
            (eff-deps-set! eff '())
            (eff-thunk-set! eff #f)
            (let ((own (eff-owner eff)))
              (eff-owner-set! eff #f)
              (if (and own (not (owner-disposed? own)))
                  (owner-effects-set! own (delete eff (owner-effects own) eq?)))))))

    (define (create-effect thunk)
      (let* ((own (current-owner))
             (eff (%make-ui-effect thunk 'dirty '() #f #f own)))
        (if own
            (owner-effects-set! own (cons eff (owner-effects own))))
        (run-effect! eff)
        (lambda () (dispose-effect! eff))))

    (define (untrack thunk)
      (let* ((sched (current-sched))
             (prev (sched-observer sched)))
        (sched-observer-set! sched #f)
        (let ((res (thunk)))
          (sched-observer-set! sched prev)
          res)))

    (define (batch thunk)
      (let* ((sched (current-sched))
             (prev (sched-batch-depth sched)))
        (sched-batch-depth-set! sched (+ prev 1))
        (let ((res
               (with-exception-handler
                 (lambda (err)
                   (sched-batch-depth-set! sched prev)
                   (raise err))
                 thunk)))
          (sched-batch-depth-set! sched prev)
          (flush-effects!)
          res)))

    ;; Owner lifecycle tree
    (define (create-owner)
      (let* ((parent (current-owner))
             (own (%make-ui-owner parent '() '() '() #f)))
        (if parent
            (owner-children-set! parent (cons own (owner-children parent))))
        own))

    (define (dispose-owner! own)
      (if (and own (not (owner-disposed? own)))
          (begin
            (owner-disposed-set! own #t)
            (for-each dispose-owner! (owner-children own))
            (owner-children-set! own '())
            (for-each dispose-effect! (owner-effects own))
            (owner-effects-set! own '())
            (for-each (lambda (c) (c)) (owner-cleanups own))
            (owner-cleanups-set! own '())
            (let ((p (owner-parent own)))
              (if p
                  (owner-children-set! p (delete own (owner-children p) eq?)))))))

    (define (on-cleanup thunk)
      (let ((own (current-owner)))
        (if own
            (owner-cleanups-set! own (cons thunk (owner-cleanups own))))))

    (define (create-root fn)
      (let* ((own (%make-ui-owner #f '() '() '() #f))
             (dispose (lambda () (dispose-owner! own)))
             (sched (current-sched))
             (prev (sched-owner sched)))
        (sched-owner-set! sched own)
        (let ((res
               (with-exception-handler
                 (lambda (err)
                   (sched-owner-set! sched prev)
                   (raise err))
                 (lambda () (fn dispose)))))
          (sched-owner-set! sched prev)
          res)))

    ;; Context snapshot across async / event boundaries uses the canonical
    ;; (npl control parameters) operations directly; callers import them.

    ;; Suspense & ErrorBoundary via SRFI 226 prompts
    (define suspense-prompt-tag (make-continuation-prompt-tag 'npl-ui-suspense))
    (define error-boundary-prompt-tag (make-continuation-prompt-tag 'npl-ui-error))

    (define (with-suspense fallback-thunk body-thunk)
      (let* ((sched (current-sched))
             (saved-obs (sched-observer sched))
             (saved-own (sched-owner sched))
             (saved-bd (sched-batch-depth sched))
             (saved-fl (sched-flushing? sched)))
        (call-with-continuation-prompt
          body-thunk
          suspense-prompt-tag
          (lambda _
            (sched-observer-set! sched saved-obs)
            (sched-owner-set! sched saved-own)
            (sched-batch-depth-set! sched saved-bd)
            (sched-flushing-set! sched saved-fl)
            (fallback-thunk)))))

    (define (with-error-boundary handler body-thunk)
      (let* ((sched (current-sched))
             (saved-obs (sched-observer sched))
             (saved-own (sched-owner sched))
             (saved-bd (sched-batch-depth sched))
             (saved-fl (sched-flushing? sched)))
        (call-with-continuation-prompt
          (lambda ()
            (with-exception-handler
              (lambda (err)
                (abort-current-continuation error-boundary-prompt-tag err))
              body-thunk))
          error-boundary-prompt-tag
          (lambda (err)
            (sched-observer-set! sched saved-obs)
            (sched-owner-set! sched saved-own)
            (sched-batch-depth-set! sched saved-bd)
            (sched-flushing-set! sched saved-fl)
            (handler err)))))

    ;; Async Resource backed by Signals + Suspense abort
    (define-record-type <ui-resource>
      (%make-ui-resource state-sig value-sig error-sig fetcher)
      resource?
      (state-sig res-state-sig)
      (value-sig res-value-sig)
      (error-sig res-error-sig)
      (fetcher res-fetcher))

    (define (make-resource fetcher)
      (%make-ui-resource (make-signal 'pending)
                         (make-signal #f)
                         (make-signal #f)
                         fetcher))

    (define (resource-state res) (signal-get (res-state-sig res)))
    (define (resource-error res) (signal-get (res-error-sig res)))

    (define (resource-value res)
      (let ((st (signal-get (res-state-sig res))))
        (cond
          ((eq? st 'ready) (signal-get (res-value-sig res)))
          ((eq? st 'error) (raise (signal-get (res-error-sig res))))
          (else (abort-current-continuation suspense-prompt-tag res)))))

    (define (resource-resolve! res val)
      (batch
        (lambda ()
          (signal-set! (res-value-sig res) val)
          (signal-set! (res-error-sig res) #f)
          (signal-set! (res-state-sig res) 'ready))))

    (define (resource-reject! res err)
      (batch
        (lambda ()
          (signal-set! (res-error-sig res) err)
          (signal-set! (res-state-sig res) 'error))))

    (define (resource-refetch! res)
      (signal-set! (res-state-sig res) 'pending)
      (if (res-fetcher res)
          ((res-fetcher res)
           (lambda (v) (resource-resolve! res v))
           (lambda (e) (resource-reject! res e)))))))
