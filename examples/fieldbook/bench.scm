(import (scheme base) (scheme process-context) (scheme time) (scheme write)
        (npl ui) (fieldbook showcase) (mynpl markdown))

(define unit
  (string->utf8
    "# Knowledge systems\n\nA bilingual paragraph: 笔记和链接. Read **these notes** and [source](notes.md).\n\n> [!tip]+ Next step\n> Review [[Design principles|one useful link]].\n\n- [x] Find the document\n- [ ] Connect related ideas\n\n| Note | Status |\n| --- | --- |\n| Research | Draft |\n\n"))

(define (sample n)
  (let ((bytes (make-bytevector n 32)) (step (bytevector-length unit)))
    (do ((i 0 (+ i step))) ((> (+ i step) n) bytes)
      (bytevector-copy! bytes i unit))))

(define (timed label thunk)
  (let* ((a (current-jiffy)) (result (thunk)) (b (current-jiffy)))
    (display label) (display " ") (display (* 1000.0 (/ (- b a) (jiffies-per-second))))
    (newline) (flush-output-port) result))

(define (check-content-frame rgba w h)
  ;; Check below the navigation bar, after the timing is printed. A mostly
  ;; empty frame caused by a clipped viewport must not count as a fast render.
  (unless (= (bytevector-length rgba) (* w h 4))
    (error "unexpected headless frame size"))
  (let* ((a (* w 4 50))
         (r (bytevector-u8-ref rgba a))
         (g (bytevector-u8-ref rgba (+ a 1)))
         (b (bytevector-u8-ref rgba (+ a 2))))
    (let scan ((i (+ a 4)))
      (cond ((= i (bytevector-length rgba)) (error "no content pixels below navigation"))
            ((and (= r (bytevector-u8-ref rgba i)) (= g (bytevector-u8-ref rgba (+ i 1)))
                  (= b (bytevector-u8-ref rgba (+ i 2))))
             (scan (+ i 4)))
            (else #t)))))

(let ((args (cdr (command-line))))
  (unless (and (= (length args) 2)
               (member (car args) '("preview" "editor" "single-line" "empty"))
               (member (cadr args) '("102400" "512000")))
    (error "usage: fieldbook-bench preview|editor|single-line|empty 102400|512000"))
  (let* ((mode (car args)) (n (string->number (cadr args)))
         (bytes (if (string=? mode "single-line") (make-bytevector n 97) (sample n)))
         (w 1440) (h 880)
         (text (and (member mode '("editor" "single-line"))
                    (timed "utf8-decode-ms" (lambda () (utf8->string bytes)))))
         (doc (and (string=? mode "preview")
                   (timed "parse-ms" (lambda () (markdown-parse 'bench bytes '(gfm obsidian)))))))
    (signal-set! window-size-signal (vector w h))
    (set-theme! (studio-palette "Graphite" #f))
    (let ((rgba (timed "first-frame-ms"
                  (lambda () (ui-run-headless-frame w h
                    (lambda ()
                      (cond (text (ui-text-area (make-text-buffer text) "" 820 #t #t))
                            (doc (studio-document-preview (make-signal (markdown-blocks doc)) (lambda (_) #f)))
                            (else (mount-vnode '(box (flex 1)))))))))))
      (when doc (check-content-frame rgba w h)))))
