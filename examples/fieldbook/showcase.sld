(define-library (fieldbook showcase)
  (export studio-view studio-tabs studio-themes studio-palette
          studio-contrast-pairs studio-note-row-height studio-roles studio-document-preview
          studio-knowledge-blocks studio-wiki-targets)
  (import (scheme base) (scheme char) (scheme cxr) (scheme write)
          (only (npl string) string-contains string-contains-ci string-join)
          (only (npl list) filter)
          (npl ui) (mynpl markdown)
          (only (npl ui anim) motion-target!)
          (only (npl ui scene) node-prop-ref node-prop-set! node-rect-h node-scroll-y node-scroll-set!))
  (include "showcase.scm"))
