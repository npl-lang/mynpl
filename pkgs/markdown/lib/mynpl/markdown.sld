(define-library (mynpl markdown)
  (export markdown-parse markdown-document? markdown-revision markdown-blocks
          markdown-node? markdown-kind markdown-text markdown-children
          markdown-attributes markdown-byte-range)
  (import (scheme base) (scheme write))
  (include "markdown.scm"))
