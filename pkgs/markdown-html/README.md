# mynpl Markdown HTML

`(mynpl markdown html)` is a separate pure NPL package that consumes a
Markdown AST. It has no mynpl UI, renderer, or GPU dependency. Add a path
dependency on `pkgs/markdown-html`; also declare `pkgs/markdown` if you
import the parser directly.

```scheme
(import (scheme base) (mynpl markdown) (mynpl markdown html))
(define doc (markdown-parse 'revision (string->utf8 "# Project notes") '(gfm obsidian)))
(define fragment (markdown->html doc))
(markdown-write-html doc (current-output-port))
```

- `(markdown->html doc [mode])` returns an HTML fragment, not a document
  with CSS, navigation, a head, or a doctype.
- `(markdown-write-html doc port [mode])` writes to an existing text port
  without closing it. The AST is already parsed; this does not batch or
  incrementally parse the input.
- The default `safe` mode escapes raw HTML, rejects control characters,
  backslashes, protocol-relative URLs, and explicit schemes other than
  HTTP, HTTPS, and mailto. This does not make HTTP links or images private
  or offline: browsers can load permitted image URLs. Supply a separate
  application policy for asset rewriting or offline export.
- `spec` preserves raw HTML and arbitrary destinations; `gfm-spec` adds
  the [GFM tag filter](https://github.github.com/gfm/#disallowed-raw-html-extension-).
  Both are for trusted specimens/conformance, not for untrusted notes or
  as substitutes for sanitization. The CLI only uses `safe` mode.
- Wiki links and embeds export to inert spans with `data-target`, without
  resolving, reading, or fetching any target. Callouts export to semantic
  `aside` or `details`; task checkboxes are disabled.

## CLI and verification

```sh
npl --manifest pkgs/markdown-html/package.meta --locked test
npl --manifest pkgs/markdown-html/package.meta --locked build markdown-html --no-precompile -o /tmp/markdown-html
/tmp/markdown-html --knowledge < note.md > note.html
```

Default CLI profile is GFM. Use `--commonmark` for the base profile or
`--knowledge` for GFM plus the workspace extensions. CI runs
`markdown-conformance` on [CommonMark 0.31.2](https://spec.commonmark.org/0.31.2/spec.json)
and [cmark-gfm 0.29.0.gfm.13 extensions](https://raw.githubusercontent.com/github/cmark-gfm/0.29.0.gfm.13/test/extensions.txt).
It compares exact HTML, except the upstream `<IGNORE>` fixture, which
checks that parsing/rendering does not fail. `markdown-bench` times UTF-8
bytes to AST and a separate AST-to-HTML pass for 100 and 500 KiB samples.
Pass `--long-line` to measure a single line of wide characters at the
same byte sizes instead of the mixed Markdown sample.
