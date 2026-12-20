(define-library (fieldbook reader)
  (export fieldbook-notebook load-fieldbook fieldbook-view fieldbook-default-fixtures)
  (import (scheme base) (scheme file) (scheme write)
          (mynpl markdown) (fieldbook theme) (npl ui)
          (only (npl ui scene) node-prop-set! node-rect-h node-rect-y
                node-scroll-set! node-scroll-y))
  (include "reader.scm"))
