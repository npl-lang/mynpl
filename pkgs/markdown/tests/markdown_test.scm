(import (scheme base) (scheme write) (mynpl markdown))

(define checks 0)
(define (check label actual expected)
  (set! checks (+ checks 1))
  (unless (equal? actual expected)
    (error label actual expected)))
(define (parse text) (markdown-nodes (markdown-parse 'rev-1 (string->utf8 text))))
(define (nodes-of kind rows)
  (let loop ((left rows) (out '()))
    (cond ((null? left) (reverse out))
          ((eq? kind (markdown-node-kind (car left)))
           (loop (cdr left) (cons (car left) out)))
          (else (loop (cdr left) out)))))
(define (first kind rows) (car (nodes-of kind rows)))
(define (position-of kind text)
  (markdown-node-source-position (first kind (parse text))))

(let* ((bytes (string->utf8 "# 中文\r\n\r\nText **é** and [ref](note.md \"Hint\").\r\n"))
       (copy (bytevector-copy bytes))
       (doc (markdown-parse 'rev-42 bytes))
       (nodes (markdown-nodes doc)))
  (check "document record" (markdown-document? doc) #t)
  (check "revision echo" (markdown-revision doc) 'rev-42)
  (check "input untouched" bytes copy)
  (check "preorder root" (markdown-node-kind (car nodes)) 'document)
  (check "root depth" (markdown-node-depth (car nodes)) 0)
  (check "heading depth" (markdown-node-depth (first 'heading nodes)) 1)
  (check "heading level" (markdown-node-heading-level (first 'heading nodes)) 1)
  (check "decoded wide literal" (markdown-node-literal (first 'text nodes)) "中文")
  (check "decoded narrow literal" (markdown-node-literal
                                     (car (nodes-of 'text (cdr (memq (first 'strong nodes) nodes))))) "é")
  (check "CRLF line and UTF-8 columns"
         (markdown-node-source-position (first 'heading nodes)) '#(1 1 1 8))
  (check "paragraph after CRLF" (vector-ref (markdown-node-source-position
                                              (first 'paragraph nodes)) 0) 3)
  (check "link destination" (markdown-node-destination (first 'link nodes)) "note.md")
  (check "link title" (markdown-node-title (first 'link nodes)) "Hint"))

(let ((nodes (parse (string-append
                      "- [ ] open\n- [x] closed\n\n"
                      "| text | other |\n| --- | --- |\n| a \\| b | 中文 |\n\n"
                      "```scheme\n(display 1)\n```\n\n"
                      "~~removed~~ https://example.com\n"))))
  (check "GFM task states" (map markdown-node-task-state (nodes-of 'tasklist nodes))
         '(unchecked checked))
  (check "GFM table" (length (nodes-of 'table nodes)) 1)
  (check "GFM table cells" (length (nodes-of 'table_cell nodes)) 4)
  (check "escaped table delimiter" (and (member "a | b" (map markdown-node-literal nodes)) #t) #t)
  (check "fence language" (markdown-node-info (first 'code_block nodes)) "scheme")
  (check "code literal" (markdown-node-literal (first 'code_block nodes)) "(display 1)\n")
  (check "GFM strikethrough" (length (nodes-of 'strikethrough nodes)) 1)
  (check "GFM autolink" (markdown-node-destination (first 'link nodes)) "https://example.com"))

(check "tab indentation reported without mapping to editable bytes"
       (position-of 'code_block "\tcode\n") '#(1 2 1 5))
(check "empty document" (map markdown-node-kind (parse "")) '(document))
(check "raw HTML is represented as literal data"
       (markdown-node-literal (first 'html_inline (parse "Read <b>text</b>."))) "<b>")
(let* ((bad (bytevector 255))
       (rows (markdown-nodes (markdown-parse 'invalid-utf8 bad))))
  (check "malformed UTF-8 is replaced in the AST"
         (markdown-node-literal (first 'text rows)) (string (integer->char #xfffd)))
  (check "malformed UTF-8 bytes stay untouched" (bytevector-u8-ref bad 0) 255))
(check "wrong input type rejected"
       (guard (exn (else #t)) (markdown-parse 'rev "not bytes") #f) #t)
(check "input cap enforced"
       (guard (exn (else #t))
         (markdown-parse 'rev (make-bytevector (+ (* 4 1024 1024) 1) 32)) #f) #t)
(display "Markdown checks: ") (write checks) (newline)
