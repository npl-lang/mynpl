(define-library (fieldbook showcase)
  (export studio-view studio-tabs studio-themes studio-palette
          studio-contrast-pairs studio-note-row-height studio-roles)
  (import (scheme base) (scheme char) (scheme cxr) (scheme write)
          (only (npl string) string-contains string-contains-ci string-join)
          (only (npl list) filter)
          (npl ui) (mynpl markdown)
          (only (npl ui scene) node-prop-set! node-rect-h node-scroll-y node-scroll-set!))
  (include "showcase.scm"))
