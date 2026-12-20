(import (scheme base) (scheme cxr) (npl test)
        (npl ui) (npl ui automation)
        (only (npl ui scene) node-prop-ref node-parent node-scroll-y node-translate-y scene-dispatch-wheel!)
        (only (npl ui native) KEY-RIGHT KEY-ENTER MOD-CTRL MOD-SUPER)
        (only (mynpl markdown) markdown-parse markdown-blocks)
        (fieldbook showcase))

(define (find-id ui id)
  (ui-auto-find ui (lambda (node) (equal? id (node-prop-ref node 'studio-id #f)))))

(define (mount tab . size)
  (set-theme! (studio-palette "Graphite" #f))
  (apply ui-auto-mount ((studio-view tab "Graphite" #f))
         (if (null? size) '(1440 880) size)))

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

(test-group "compact workspace"
  (let* ((ui (mount "workspace" 1024 700))
         (editor (find-id ui 'editor))
         (width (caddr (ui-auto-bounds editor))))
    (test-assert "editor uses space freed by the hidden inspector" (> width 350))
    (test-assert "search does not overlap collection filters"
      (let ((search (ui-auto-bounds (find-id ui 'search)))
            (filter (ui-auto-bounds (find-id ui "All"))))
        (<= (+ (cadr search) (cadddr search)) (cadr filter))))
    (test-assert "narrow inspector starts closed" (not (find-id ui 'pin)))
    (click ui 'details)
    (test-assert "inspector remains reachable" (find-id ui 'pin))
    (test-assert "editor adapts without remounting" (eq? editor (find-id ui 'editor)))
    (test-assert "editor gives space back to the inspector" (< (caddr (ui-auto-bounds editor)) width))
    (click ui 'details)
    (test-equal "closing inspector restores the split width" width (caddr (ui-auto-bounds editor)))))

(test-group "short catalog viewport"
  (let* ((ui (mount "components" 1024 700)) (catalog (find-id ui 'catalog)))
    (scene-dispatch-wheel! (ui-auto-root ui) 650.0 610.0 0.0 -200.0 0)
    (ui-auto-layout! ui)
    (test-assert "lower specimens can be scrolled into view" (> (node-scroll-y catalog) 0.0))))

(test-group "discrete press feedback"
  (let* ((ui (mount "components")) (button (find-id ui 'primary))
         (face (find-id ui '(face primary))) (bounds (ui-auto-bounds button)))
    (define (step n) (ui-auto-step! ui (/ 1.0 120.0) n))
    (define (resting?) (< (abs (node-translate-y face)) 0.01))
    (test-assert "no entrance displacement" (resting?))
    (ui-auto-press! ui button)
    (step 4)
    (test-assert "mid-press displacement interpolates" (< 0.01 (node-translate-y face) 0.99))
    (step 20)
    (test-assert "press settles at one pixel" (< (abs (- (node-translate-y face) 1.0)) 0.01))
    (test-equal "the hit target does not move" bounds (ui-auto-bounds button))
    (ui-auto-release! ui button)
    (step 20)
    (test-assert "release settles back" (resting?))
    (ui-auto-press! ui button)
    (step 20)
    (ui-auto-unhover! ui)
    (step 20)
    (test-assert "pointer leaving clears feedback" (resting?))
    (click ui 'outline)
    (click ui 'toggle-motion)
    (test-assert "preference can turn motion off" (ui-auto-find-text ui "Motion off"))
    (ui-auto-press! ui button)
    (step 20)
    (test-assert "no displacement with motion off" (resting?))
    (test-assert "press alone did not activate" (ui-auto-find-text ui "Last action: Pin"))
    (ui-auto-key! ui KEY-ENTER)
    (test-assert "keyboard activation does not wait for motion"
      (ui-auto-find-text ui "Last action: Create"))
    (ui-auto-release! ui button)))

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

(test-group "nested preview actions"
  (let* ((draft (string-append "# **[[A#Heading|Heading action]]**\n\n"
                               "**[[B#^block|Paragraph action]]**\n\n"
                               "- **[[C|List action]]**\n\n"
                               "> **[[D|Quote action]]**\n\n"
                               "| Header |\n| --- |\n| **[[E#Cell\\|Cell action]]** |"))
         (opened '())
         (blocks (make-signal (studio-knowledge-blocks draft)))
         (ui (ui-auto-mount
               (list 'box '(width 680 height 680 direction column)
                     (studio-document-preview blocks (lambda (target) (set! opened (cons target opened)))))
               680 680)))
    (test-equal "each wiki link has exactly one action" 5
                (length (ui-auto-find-all ui
                          (lambda (n) (eq? 'wiki (node-prop-ref n 'studio-id #f))))))
    (for-each (lambda (caption)
                (let* ((text (ui-auto-find-text ui (string-append "↗ " caption)))
                       (button (let ascend ((node text))
                                 (and node
                                      (if (eq? 'wiki (node-prop-ref node 'studio-id #f))
                                          node (ascend (node-parent node)))))))
                  (test-assert (string-append "nested wiki action: " caption) button)
                  (when button (ui-auto-click! ui button))))
              '("Heading action" "Paragraph action" "List action" "Quote action" "Cell action"))
    (test-equal "callbacks receive the unmodified targets in click order"
                '("A#Heading" "B#^block" "C" "D" "E#Cell") (reverse opened))))

(test-group "preview limit and undo recovery"
  (define (repeat-text n str)
    (let ((out (open-output-string)))
      (do ((i 0 (+ i 1))) ((= i n) (get-output-string out)) (write-string str out))))
  (define (check-draft insert message)
    (let* ((ui (mount "workspace")) (editor (find-id ui 'editor)))
      (click ui 'editor)
      (ui-auto-ime-commit! ui insert)
      (test-assert "preview shows the applicable limit" (ui-auto-find-text ui message))
      (test-assert "inspector shows its paused state" (ui-auto-find-text ui "LINKS & MAP PAUSED"))
      (test-assert "no stale outgoing link" (not (find-id ui "related-01")))
      (test-assert "no stale link map" (not (ui-auto-find-text ui "LOCAL LINK MAP")))
      (test-assert "editor is not remounted" (eq? editor (find-id ui 'editor)))
      (test-assert "draft remains edited" (ui-auto-find-text ui "EDITED · IN MEMORY"))
      (ui-auto-key! ui 90 (+ MOD-CTRL MOD-SUPER))
      (test-assert "undo restores prior draft" (ui-auto-find-text ui "SAMPLE"))
      (test-assert "preview diagnostic clears" (not (ui-auto-find-text ui message)))
      (test-assert "inspector resumes with valid links" (find-id ui "related-01"))))
  ;; Insert at a new block boundary; the original draft is restored with Ctrl+Z.
  (test-equal "a draft at exactly 4 MiB remains parseable" '()
              (studio-knowledge-blocks (make-string (* 4 1024 1024) #\space)))
  (check-draft (make-string (+ (* 4 1024 1024) 1) #\space)
               "Draft exceeds 4 MiB. Shorten it to resume preview.")
  (let* ((row (string-append (repeat-text 256 "|x") "|\n"))
         (delimiter (string-append (repeat-text 256 "|---") "|\n")))
    (check-draft (string-append "\n\n" row delimiter (repeat-text 256 row) "\n\n")
                 "Reduce this draft to 65,536 table cells or fewer.")))

(test-end "Fieldbook showcase")
(finish-tests "Fieldbook showcase")
