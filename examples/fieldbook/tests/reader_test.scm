(import (scheme base) (scheme cxr) (npl test)
        (npl ui) (npl ui automation)
        (only (npl ui scene) node-prop-ref scene-root-focused node-scroll-y node-rect-y)
        (only (npl ui native) KEY-ENTER KEY-SPACE)
        (fieldbook theme) (fieldbook reader))

(define (mount book)
  (set-theme! fieldbook-light)
  (ui-auto-mount ((fieldbook-view book #f)) 1112 570))

(define (find-id auto id)
  (ui-auto-find auto (lambda (node) (equal? id (node-prop-ref node 'fieldbook-id #f)))))

(define (focused-id auto)
  (let ((focus (scene-root-focused (ui-auto-root auto))))
    (and focus (node-prop-ref focus 'fieldbook-id #f))))

(test-begin "Fieldbook reader")

(test-group "color roles"
  (for-each (lambda (theme)
    (for-each
      (lambda (spec)
        (test-assert (symbol->string (car spec))
          (>= (theme-contrast (cdr (assq (car spec) theme)) (cdr (assq (cadr spec) theme)))
              (caddr spec))))
      fieldbook-contrast-pairs))
    (list fieldbook-light fieldbook-dark)))

(test-group "rendered Markdown, not template text"
  (let* ((book (load-fieldbook (fieldbook-default-fixtures)))
         (ui (mount book)))
    (test-assert "real fixture CJK paragraph" (ui-auto-find-text-contains ui "野外札记"))
    (test-assert "real fixture table cell" (ui-auto-find-text ui "观察"))
    (test-assert "real fixture checked task" (find-id ui 'done))
    (test-assert "real fixture unchecked task" (find-id ui 'open))
    (test-assert "code is inert text" (ui-auto-find-text ui "(display \"你好\")"))
    (test-assert "unresolved destination made explicit"
                 (ui-auto-find-text ui "Unavailable link: an unresolved link"))
    (test-assert "attachment is not opened"
                 (ui-auto-find-text ui "[Image: Illustration placeholder]"))
    (ui-auto-click! ui (find-id ui "link:reading-list.md"))
    (test-assert "only known notebook destinations navigate"
                 (ui-auto-find-text-contains ui "阅读清单"))
    (test-assert "previous content unmounted" (not (ui-auto-find-text-contains ui "野外札记"))))
  (let ((ui (mount (fieldbook-notebook
                     (list (cons "fieldbook.md" (string->utf8 "# An injected heading\n\nCustom paragraph"))
                           (cons "reading-list.md" (string->utf8 "# Another injected heading")))))))
    (test-assert "viewer displays caller-supplied Markdown" (ui-auto-find-text ui "Custom paragraph"))
    (test-assert "no fixture content is baked into the renderer" (not (ui-auto-find-text ui "观察")))))

(test-group "nested notebook navigation"
  (for-each
    (lambda (sample)
      (let* ((ui (mount (fieldbook-notebook
                         (list (cons "fieldbook.md" (string->utf8 sample))
                               (cons "reading-list.md" (string->utf8 "# Destination opened"))))))
             (button (find-id ui "link:reading-list.md")))
        (test-assert "nested link has an action" button)
        (when button (ui-auto-click! ui button))
        (test-assert "nested action opens the notebook destination"
                     (ui-auto-find-text ui "Destination opened"))))
    '("# **[heading](reading-list.md)**"
      "**[paragraph](reading-list.md)**"
      "- outer\n  - **[list](reading-list.md)**"
      "> **[quote](reading-list.md)**"
      "| heading |\n| --- |\n| **[cell](reading-list.md)** |"))
  (let ((ui (mount (fieldbook-notebook
                     (list (cons "fieldbook.md" (string->utf8
                              "> **[external](https://example.org)** and [unknown](Reading-list.md)"))
                           (cons "reading-list.md" (string->utf8 "# Not opened")))))))
    (test-assert "external link has no action" (not (find-id ui "link:https://example.org")))
    (test-assert "notebook destination match is case-sensitive" (not (find-id ui "link:Reading-list.md")))
    (test-assert "unavailable nested link is labeled"
                 (ui-auto-find-text ui "Unavailable link: external"))))

(test-group "viewport-relative outline"
  (let* ((padding (let ((out (open-output-string)))
                    (do ((i 0 (+ i 1))) ((= i 22) (get-output-string out))
                      (write-string "Body paragraph.\n\n" out))))
         (draft (string-append "# Start\n\nShort introduction.\n\n## Middle\n\n"
                               padding "## End"))
         (ui (mount (fieldbook-notebook
                      (list (cons "fieldbook.md" (string->utf8 draft))
                            (cons "reading-list.md" (string->utf8 "# Other"))))))
         (viewport (find-id ui 'reader))
         (mid (ui-auto-find-text ui "Middle"))
         (content (find-id ui 'content))
         (offset (- (node-rect-y mid) (node-rect-y viewport)))
         (limit (- (cadddr (ui-auto-bounds content)) (cadddr (ui-auto-bounds viewport)))))
    (test-assert "middle heading exercises the unclamped offset" (< 0 offset limit))
    (ui-auto-click! ui (find-id ui "heading:2"))
    (test-equal "middle heading aligns exactly with viewport top"
                (node-rect-y viewport) (cadr (ui-auto-bounds mid)))
    (ui-auto-click! ui (find-id ui "heading:25"))
    (test-equal "last heading clamps to content end" limit (node-scroll-y viewport))
    (ui-auto-click! ui (find-id ui "heading:2"))
    (test-equal "already scrolled: middle offset is still exact" offset (node-scroll-y viewport))
    (ui-auto-click! ui (find-id ui "heading:0"))
    (test-equal "first heading resets scroll" 0.0 (node-scroll-y viewport))))

(test-group "interaction"
  (let ((ui (mount (load-fieldbook (fieldbook-default-fixtures)))))
    (ui-auto-tab! ui)
    (test-equal 'theme (focused-id ui))
    (ui-auto-key! ui KEY-ENTER)
    (test-assert "theme toggles in place" (ui-auto-find-text ui "Light theme"))
    (test-equal "focus remains on theme toggle" 'theme (focused-id ui))
    (ui-auto-tab! ui)
    (test-equal "fieldbook.md" (focused-id ui))
    (ui-auto-tab! ui)
    (test-equal "reading-list.md" (focused-id ui))
    (ui-auto-key! ui KEY-SPACE)
    (test-assert "keyboard switches rendered document" (ui-auto-find-text-contains ui "阅读清单"))
    (ui-auto-click! ui (find-id ui "fieldbook.md"))
    (let ((reader (find-id ui 'reader))
          (outline (find-id ui "heading:7")))
      (test-equal "reader uses the expected viewport height" 485.0
                  (cadddr (ui-auto-bounds reader)))
      (test-assert "content is taller than the viewport before scrolling"
                   (> (cadddr (ui-auto-bounds (find-id ui 'content))) 485.0))
      (test-equal "new document starts at the top" 0.0 (node-scroll-y reader))
      (test-assert "outline entry has a hit area" (> (caddr (ui-auto-bounds outline)) 1))
      (ui-auto-click! ui outline)
      (test-assert "outline scrolls the reader" (> (node-scroll-y reader) 0.0))
      (ui-auto-click! ui (find-id ui "heading:0"))
      (test-equal "first heading returns to the top" 0.0 (node-scroll-y reader)))))

(test-end "Fieldbook reader")
(finish-tests "Fieldbook reader")
