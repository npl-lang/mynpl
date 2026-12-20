(define-library (mynpl markdown)
  (export markdown-parse markdown-document? markdown-revision markdown-nodes
          markdown-node-kind markdown-node-depth markdown-node-literal
          markdown-node-destination markdown-node-title markdown-node-info
          markdown-node-heading-level markdown-node-task-state
          markdown-node-source-position)
  (import (scheme base) (npl native))
  (begin
    (load-native-library "mynpl_markdown")
    (define parse-native (native-procedure "mynpl_markdown_parse" 1))

    (define-record-type <markdown-document>
      (make-document revision nodes)
      markdown-document?
      (revision markdown-revision)
      (nodes markdown-nodes))

    ;; Caller owns revision and raw bytes; parse produces metadata, not edits.
    (define (markdown-parse revision utf8)
      (unless (bytevector? utf8)
        (error "markdown-parse: expected UTF-8 bytevector" utf8))
      (make-document revision (reverse (parse-native utf8))))

    (define (markdown-node-kind node) (vector-ref node 0))
    (define (markdown-node-depth node) (vector-ref node 1))
    (define (markdown-node-literal node) (vector-ref node 2))
    (define (markdown-node-destination node) (vector-ref node 3))
    (define (markdown-node-title node) (vector-ref node 4))
    (define (markdown-node-info node) (vector-ref node 5))
    (define (markdown-node-heading-level node) (vector-ref node 6))
    (define (markdown-node-task-state node) (vector-ref node 7))
    (define (markdown-node-source-position node) (vector-ref node 8))))
