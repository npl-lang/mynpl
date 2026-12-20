(import (scheme base) (scheme time) (scheme write)
        (mynpl markdown) (mynpl markdown html))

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

(for-each
  (lambda (n)
    (let ((bytes (sample n)))
      (do ((i 1 (+ i 1))) ((> i 5))
        (display n) (display " bytes run ") (display i) (newline)
        (let ((doc (timed "parse-ms" (lambda () (markdown-parse i bytes '(gfm obsidian))))))
          (display "blocks ") (write (length (markdown-blocks doc))) (newline)
          (display "html-chars ")
          (write (string-length (timed "html-ms" (lambda () (markdown->html doc)))))
          (newline)))))
  '(102400 512000))
