(define-library (mynpl markdown)
  (export markdown-parse markdown-document? markdown-revision markdown-blocks
          markdown-node? markdown-kind markdown-text markdown-children
          markdown-attributes markdown-byte-range)
  (import (scheme base) (scheme char) (scheme write)
          (only (npl hashtable) make-hash-table hash-table-contains?
                hash-table-ref/default hash-table-set!)
          (only (npl string) string-contains string-contains-ci string-trim-both string-join)
          (only (npl unicode) char-general-category))
  (include "markdown-entities.scm" "markdown.scm"))
