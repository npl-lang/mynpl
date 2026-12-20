(import (scheme base) (npl test) (mynpl markdown))

(define (parse s) (markdown-blocks (markdown-parse 'test (string->utf8 s))))
(define (kinds nodes) (map markdown-kind nodes))
(define (texts nodes) (map markdown-text nodes))
(define (children node) (markdown-children node))
(define (attr node name) (cdr (assq name (markdown-attributes node))))
(define ticks (make-string 3 (integer->char 96)))

(test-begin "mynpl markdown")

(test-group "source contract"
  (let* ((bytes (string->utf8 "# 中文\r\n\rtext é\n"))
         (before (bytevector-copy bytes))
         (doc (markdown-parse 'revision-42 bytes))
         (blocks (markdown-blocks doc)))
    (test-assert "document" (markdown-document? doc))
    (test-equal "opaque revision" 'revision-42 (markdown-revision doc))
    (test-equal "input unchanged" before bytes)
    (test-equal "ordered blocks" '(heading paragraph) (kinds blocks))
    (test-equal "multibyte half-open ranges across CRLF and CR"
                '((0 . 8) (11 . 18)) (map markdown-byte-range blocks))
    (test-equal "round trip byte slice" "# 中文"
                (let ((r (markdown-byte-range (car blocks))))
                  (utf8->string (bytevector-copy bytes (car r) (cdr r)))))
    (test-equal "inline nodes have no edit span" #f
                (markdown-byte-range (car (children (car blocks))))))
  (test-equal "empty" '() (parse ""))
  (test-assert "wrong input type" (guard (e (else #t)) (markdown-parse 'r "x") #f))
  (test-assert "invalid UTF-8 rejected" (guard (e (else #t))
                                         (markdown-parse 'r (bytevector 255)) #f))
  (test-assert "input limit" (guard (e (else #t))
                               (markdown-parse 'r (make-bytevector 4194305)) #f)))

(test-group "blocks and recovery"
  (let ((page (parse (string-append "# Title\nParagraph\n\n"
                                   "> 中文\n> still here\n\n"
                                   "- [ ] open\n- [X] complete\n\n"
                                   "1. one\n2. two\n\n" ticks
                                   "scheme\n(display 1)\n" ticks "\n"))))
    (test-equal '(heading paragraph quote list list code-block) (kinds page))
    (test-equal 1 (attr (car page) 'level))
    (test-equal '("中文\nstill here") (texts (children (list-ref page 2))))
    (test-equal '(open done) (map (lambda (item) (attr item 'task))
                                  (children (list-ref page 3))))
    (test-equal 'ordered (attr (list-ref page 4) 'style))
    (test-equal "scheme" (attr (list-ref page 5) 'info))
    (test-equal "(display 1)" (markdown-text (list-ref page 5))))
  (test-equal "unclosed fence remains code" "a\n# not a heading"
              (markdown-text (car (parse (string-append ticks "\na\n# not a heading")))))
  (test-equal "four backticks are not closed by three"
              (string-append ticks "\nx") (markdown-text
                (car (parse (string-append ticks (string (integer->char 96)) "\n" ticks "\nx")))))
  (test-equal "heading marker needs whitespace" '(paragraph) (kinds (parse "##not heading")))
  (test-equal "mixed paragraphs join" '("first\nsecond")
              (texts (children (car (parse "first\nsecond"))))))

(test-group "inline and inert content"
  (let* ((bq (string (integer->char 96)))
         (tokens (children (car (parse (string-append
                   "**bold** *em* ~~old~~ " bq "code" bq " [local](note.md) ![alt](pic.png)"))))))
    (test-equal '(strong text emphasis text strike text code text link text image) (kinds tokens))
    (test-equal "note.md" (attr (list-ref tokens 8) 'destination))
    (test-equal "alt" (markdown-text (list-ref tokens 10))))
  (test-equal "no HTML execution or interpretation" '("<script>alert(1)</script>")
              (texts (children (car (parse "<script>alert(1)</script>")))))
  (test-equal "unmatched opening delimiter stays literal" '("unfinished [note](link")
              (texts (children (car (parse "unfinished [note](link")))))
  (test-equal "escaped emphasis character stays literal" '("*literal")
              (texts (children (car (parse "\\*literal"))))))

(test-group "pipe tables"
  (let* ((table (car (parse "| A | B |\n| :---: | ---: |\n| 中\\|文 | é |")))
         (rows (children table))
         (row (children (cadr rows))))
    (test-equal 'table (markdown-kind table))
    (test-equal '(center right) (attr table 'alignment))
    (test-equal '(table-header table-row) (kinds rows))
    (test-equal '("中|文" "é") (map (lambda (cell) (markdown-text (car (children cell)))) row)))
  (test-equal "malformed guide stays paragraph" '(paragraph)
              (kinds (parse "| A | B |\n| -- | --- |")))
  (test-equal "mismatched-width row becomes a paragraph" '(table paragraph)
              (kinds (parse "| A | B |\n| --- | --- |\n| only |"))))

(test-end "mynpl markdown")
(finish-tests "mynpl markdown")
