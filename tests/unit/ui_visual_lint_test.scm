; Prompt D static visual lint: no hand-drawn ASCII icon glyphs and no
; hard-coded 1280x800 portal geometry in the component library.
(import (scheme base)
        (npl test)
        (scheme file)
        (scheme write))

(test-begin "ui-visual-lint-test")


(define (read-source-file path)
  (call-with-input-file path
    (lambda (port)
      (let loop ((chars '()))
        (let ((ch (read-char port)))
          (if (eof-object? ch)
              (list->string (reverse chars))
              (loop (cons ch chars))))))))

(define text (read-source-file "lib/npl/ui/components/lib/npl/ui/components.sld"))

(define (contains? needle)
  (let ((n (string-length needle))
        (h (string-length text)))
    (let loop ((i 0))
      (cond
        ((> (+ i n) h) #f)
        ((string=? (substring text i (+ i n)) needle) #t)
        (else (loop (+ i 1)))))))

(test-assert "component library uses ui-icon" (contains? "ui-icon"))
(test-assert "no checkmark ASCII glyph" (not (contains? "✓")))
(test-assert "no cross ASCII glyph" (not (contains? "✕")))
(test-assert "no triangle markers" (not (contains? "▾")))
(test-assert "no triangle markers (play)" (not (contains? "▶")))
(test-assert "no triangle markers (down)" (not (contains? "▼")))
(test-assert "no 1280 hard-coded width" (not (contains? "1280")))
(test-assert "no 800 hard-coded height" (not (contains? "800")))

(test-end "ui-visual-lint-test")
(finish-tests "ui-visual-lint-test")
