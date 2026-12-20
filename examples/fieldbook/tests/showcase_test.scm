(import (scheme base) (scheme cxr) (npl test)
        (npl ui) (npl ui automation)
        (only (npl ui scene) node-prop-ref)
        (only (npl ui native) KEY-RIGHT)
        (only (mynpl markdown) markdown-parse markdown-blocks)
        (fieldbook showcase))

(define (find-id ui id)
  (ui-auto-find ui (lambda (node) (equal? id (node-prop-ref node 'studio-id #f)))))

(define (mount tab)
  (set-theme! (studio-palette "Graphite" #f))
  (ui-auto-mount ((studio-view tab "Graphite" #f)) 1440 880))

(define (click ui id)
  (let ((node (find-id ui id)))
    (unless node (error "showcase control not found" id))
    (ui-auto-click! ui node)))

(test-begin "Fieldbook showcase")

(test-group "color roles"
  (for-each
    (lambda (preset)
      (for-each
        (lambda (dark?)
          (let ((theme (studio-palette preset dark?)))
            (for-each
              (lambda (p)
                (test-assert (string-append preset (if dark? " dark" " light"))
                  (>= (theme-contrast (cdr (assq (car p) theme))
                                      (cdr (assq (cadr p) theme))) (caddr p))))
              studio-contrast-pairs)))
        '(#f #t)))
    studio-themes))

(test-group "workspace"
  (let ((ui (mount "workspace")))
    (test-equal "real note row bounds" (inexact studio-note-row-height)
                (cadddr (ui-auto-bounds (find-id ui "note-00"))))
    (test-assert "last note appears in the index" (find-id ui "note-23"))
    (test-assert "knowledge profile active" (find-id ui 'callout-toggle))
    (test-assert "resolved outgoing link" (find-id ui "related-01"))
    (click ui 'wiki)
    (test-assert "wiki navigation" (find-id ui "related-00"))
    (click ui "note-00")
    (click ui 'pin)
    (click ui "note-01")
    (click ui "Pinned")
    (test-assert "pin survives selection changes" (find-id ui "note-00"))
    (test-assert "pin filter hides unpinned note" (not (find-id ui "note-01")))
    (click ui "All")
    (click ui 'search)
    (ui-auto-type! ui "reliability")
    (test-assert "live query returns matching note" (find-id ui "note-03"))
    (test-assert "live query hides unrelated note" (not (find-id ui "note-00")))
    (click ui "note-03")
    (click ui 'editor)
    (ui-auto-type! ui "FreshDraft")
    (test-assert "live preview re-renders edited text" (ui-auto-find-text-contains ui "FreshDraft"))))

(test-group "catalog and theme controls"
  (let ((ui (mount "components")))
    (click ui 'primary)
    (test-assert "button reports action" (ui-auto-find-text ui "Last action: Create"))
    (click ui "themes")
    (test-assert "theme tab mounts" (ui-auto-find-text ui "Theme library"))
    (click ui "theme-Indigo")
    (test-assert "new preset applied" (ui-auto-find-text ui "#5148B8"))
    (click ui 'toggle-mode)
    (test-assert "dark palette applied in place" (ui-auto-find-text ui "#C4BDFF"))
    (test-assert "theme tab stays active" (ui-auto-find-text ui "Theme library"))))

(test-group "mynpl slider geometry and interaction"
  (let* ((value (make-signal 50.0))
         (ui (ui-auto-mount
               (mount-vnode
                 (list 'box '(padding (29 41)) (ui-slider value 0.0 100.0 160.0)))
               300 180))
         (part (lambda (k) (ui-auto-find ui (lambda (n) (eq? k (node-prop-ref n 'slider-part #f))))))
         (track (part 'track)) (thumb (part 'thumb)) (fill (part 'fill)))
    (define (center-x n) (let-values (((x y) (ui-auto-center n))) x))
    (define (center-y n) (let-values (((x y) (ui-auto-center n))) y))
    (test-equal "track and thumb share their centerline"
                (center-y track) (center-y thumb))
    (test-equal "thumb midpoint aligned with fill endpoint"
                (+ (car (ui-auto-bounds fill)) (caddr (ui-auto-bounds fill)))
                (center-x thumb))
    (let ((bounds (ui-auto-bounds track)))
      (ui-auto-click-xy! ui (car bounds) (center-y track))
      (test-equal "left endpoint, nested in an offset parent" 0.0 (signal-peek value))
      (ui-auto-key! ui KEY-RIGHT)
      (test-equal "keyboard step preserved" 5.0 (signal-peek value))
      (ui-auto-click-xy! ui (+ (car bounds) (caddr bounds)) (center-y track))
      (test-equal "right endpoint" 100.0 (signal-peek value)))))

(test-group "windowed document preview"
  (test-equal "exported traversal preserves fragments and includes nested links, not embeds"
              '("A#Heading" "B#^block")
              (studio-wiki-targets
                (studio-knowledge-blocks "> [!tip]\n> [[A#Heading|first]]\n>\n> - [[B#^block]] ![[asset.png]]"
                                         'engine-revision)))
  (let* ((sample (let loop ((i 1) (out '()))
                   (if (= i 76) (apply string-append (reverse out))
                       (loop (+ i 1) (cons (string-append "# Preview " (number->string i) "\n\n") out)))))
         (blocks (make-signal (markdown-blocks (markdown-parse 'test (string->utf8 sample)))))
         (ui (ui-auto-mount
               (list 'box '(width 680 height 580 direction column)
                     (studio-document-preview blocks (lambda (_) #f))) 680 580)))
    (test-assert "first page exists" (ui-auto-find-text ui "Preview 1"))
    (test-assert "first heading is laid out below the pager and inside the viewport"
      (let ((bounds (ui-auto-bounds (ui-auto-find-text ui "Preview 1"))))
        (and (>= (cadr bounds) 27) (< (cadr bounds) 580) (> (cadddr bounds) 0))))
    (test-assert "next page is not mounted" (not (ui-auto-find-text ui "Preview 37")))
    (click ui 'preview-next)
    (test-assert "page number updates" (ui-auto-find-text ui "2 / 3"))
    (test-assert "next page now mounted" (ui-auto-find-text ui "Preview 37"))
    (test-assert "first page unmounted" (not (ui-auto-find-text ui "Preview 1")))
    (click ui 'preview-next)
    (test-assert "final partial page mounted" (ui-auto-find-text ui "Preview 75"))
    (click ui 'preview-prev)
    (test-assert "previous page restored" (ui-auto-find-text ui "Preview 37"))))

(test-end "Fieldbook showcase")
(finish-tests "Fieldbook showcase")
