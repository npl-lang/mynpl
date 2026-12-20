(import (scheme base) (scheme cxr) (npl test)
        (npl ui) (npl ui automation)
        (only (npl ui scene) node-prop-ref)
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

(test-end "Fieldbook showcase")
(finish-tests "Fieldbook showcase")
