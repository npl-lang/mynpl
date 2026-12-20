# mynpl Markdown

`(mynpl markdown)` is an opt-in NPL library. Parsing runs entirely in NPL
with no C, parser library, UI, or GPU dependency. The root package does
not import it.

```sh
npl --manifest pkgs/markdown/package.meta --locked test
npl --manifest pkgs/markdown/package.meta --locked build
```

In another schema-3 package, add a relative dependency such as
`(dependencies (path "../mynpl/pkgs/markdown"))`, resolve its lockfile,
and import `(mynpl markdown)`.

## Data model

`(markdown-parse revision utf8-bytevector)` rejects malformed UTF-8 and
inputs over 4 MiB. It neither mutates nor retains the input. The document
exposes the caller's opaque `markdown-revision` and ordered `markdown-blocks`.
Nodes expose their kind, optional literal text, ordered children and symbol-keyed
attribute alist. `markdown-byte-range` returns a zero-based half-open pair
`(start . end)` for a complete top-level block, or `#f` on inline and child
nodes. Block ranges exclude trailing line terminators, include internal ones,
and refer to original bytes, including CRLF. They are for navigation and
diagnostics, not permission to rewrite a document or an inline entity.

## Supported dialect

ATX headings, paragraphs, flat bullet and numbered lists, tasks, quoted text,
backtick fences, and pipe tables with outer delimiters and optional alignment.
Inline tokens include single-backtick code, asterisk emphasis and strong text,
strike, simple links/images and escapes. Inline matching is limited to 256
characters of lookahead per delimiter; inline formatting is not recursive.
Raw HTML stays literal and link/image destinations are data only. The parser
does not touch the filesystem, open links, fetch images, or evaluate code.

This is not a CommonMark/GFM conformance claim. Nested containers, setext
headings, reference links, balanced URL parentheses, autolinks, and
inline ranges are not implemented. Unsupported constructs fall back to text
when not consumed by a supported enclosing block. No rendering, incremental
parsing, or Crafactory-specific syntax is included here.
