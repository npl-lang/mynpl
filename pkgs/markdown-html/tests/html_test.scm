(import (scheme base) (npl test) (only (npl string) string-contains)
        (mynpl markdown) (mynpl markdown html))

(define (html s . profiles)
  (markdown->html (markdown-parse 'test (string->utf8 s)
                    (if (null? profiles) '() (car profiles)))))

(test-begin "Markdown HTML")
(test-equal "<h1>A &amp; B</h1>\n<p><strong>bold</strong></p>\n"
            (html "# A & B\n\n**bold**\n"))
(test-equal "<p><a href=\"/%E4%B8%AD?a=1&amp;b=2\" title=\"quoted\">A</a></p>\n"
            (html "[A](/中?a=1&b=2 'quoted')"))
(test-equal "<p><a href=\"\">A</a></p>\n" (html "[A](javascript:alert(1))"))
(test-equal "<p><a href=\"\">A</a></p>\n" (html "[A](//example.test)"))
(test-equal "<p><img src=\"\" alt=\"A\" /></p>\n" (html "![A](data:text/html;base64,abc)"))
(test-equal "<p><a href=\"\">A</a></p>\n" (html "[A](<&#9;javascript:alert(1)>)"))
(test-equal "<p><span class=\"embed\" data-target=\"A&amp;B\">photo</span></p>\n"
            (html "![[A&B|photo]]" '(obsidian)))
(test-equal "<details class=\"callout\" data-callout=\"tip\">\n<summary>Test &amp; Help</summary>\n<p>Body</p>\n</details>\n"
            (html "> [!tip]- Test & Help\n> Body" '(obsidian)))
(test-equal "&lt;script&gt;alert(1)&lt;/script&gt;\n" (html "<script>alert(1)</script>"))
(test-equal "<p><a href=\"\">x</a></p>\n" (html "[x](jav&#x61;script:alert(1))"))
(test-equal "<p><a href=\"\">x</a></p>\n" (html "[x](<https:\\example.test>)"))
(test-equal "<p><a href=\"relative?x=%22y%22\">x</a></p>\n" (html "[x](<relative?x=\"y\">)"))
(test-equal "<p><del>one</del> and <del><strong>two</strong></del></p>\n"
            (html "~one~ and ~~**two**~~" '(gfm)))
(test-equal "<p><img src=\"photo.png\" alt=\"first second\" /></p>\n"
            (html "![**first**\\\nsecond](photo.png)"))
(test-equal "<p><img src=\"photo.png\" alt=\"first second\" /></p>\n"
            (html "![first  \nsecond](photo.png)"))
(test-equal (string-append "<ul>\n<li><input type=\"checkbox\" disabled=\"\" /></li>\n"
                           "<li><input type=\"checkbox\" checked=\"\" disabled=\"\" /></li>\n</ul>\n")
            (html "- [ ]\n- [x]\n" '(gfm)))
(test-equal "<p>A &lt;xmp>safe&lt;/xmp> <em>yes</em></p>\n"
            (markdown->html (markdown-parse 'test (string->utf8 "A <xmp>safe</xmp> <em>yes</em>") '(gfm))
                            'gfm-spec))
(let ((rendered (html "Note[^alpha] again[^alpha].\n\n[^alpha]: A note." '(gfm))))
  (test-assert "stable numeric IDs in safe output" (string-contains rendered "href=\"#fn-1\" id=\"fnref-1\""))
  (test-assert "second reference addressable" (string-contains rendered "id=\"fnref-1-2\""))
  (test-assert "second reference accessible backlink" (string-contains rendered "aria-label=\"Back to reference 1-2\"")))
(let ((p (open-output-string))
      (doc (markdown-parse 'test (string->utf8 "# Export"))))
  (write-string "prefix:" p)
  (markdown-write-html doc p)
  (write-string "suffix" p)
  (test-equal "existing output port stays open" "prefix:<h1>Export</h1>\nsuffix" (get-output-string p)))
(test-end "Markdown HTML")
(finish-tests "Markdown HTML")
