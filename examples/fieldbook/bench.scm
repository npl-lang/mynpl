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
    (timed "first-frame-ms"
      (lambda () (ui-run-headless-frame w h
        (lambda ()
          (cond (text (ui-text-area (make-text-buffer text) "" 820 #t #t))
                (doc (studio-document-preview (make-signal (markdown-blocks doc)) (lambda (_) #f)))
                (else (mount-vnode '(box (flex 1)))))))))))
