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

`(markdown-parse revision utf8-bytevector [extensions])` rejects malformed UTF-8 and
inputs over 4 MiB. In the GFM profile it also rejects documents that would
produce more than 65,536 table cells in total, including header cells and
empty cells inserted to pad short rows. It neither mutates nor retains the input. The document
exposes the caller's opaque `markdown-revision` and ordered `markdown-blocks`.
Nodes expose their kind, optional literal text, ordered children and symbol-keyed
attribute alist. `markdown-byte-range` returns a zero-based half-open pair
`(start . end)` for a complete top-level block, or `#f` on inline and child
nodes. Block ranges exclude trailing line terminators, include internal ones,
and refer to original bytes, including CRLF. Synthetic footnote sections
also have no range. Ranges are for navigation and
diagnostics, not permission to rewrite a document or an inline entity.

Headings, paragraphs, strong/emphasis/strike, and formatted links and
images have inline children. A plain link or image may have a literal label
instead. Quotes and list items contain blocks; a list carries its start
number and loose/tight state. Preserve the structural children rather than
assuming every node has text. GFM footnotes append a synthetic `footnotes`
section with definitions ordered by first reference.

## Profiles

```scheme
(markdown-parse 'draft (string->utf8 source) '())               ; CommonMark profile
(markdown-parse 'draft (string->utf8 source))                   ; defaults to '(gfm)
(markdown-parse 'draft (string->utf8 source) '(gfm obsidian))   ; Fieldbook
```

- Base: headings, thematic breaks, paragraphs and line breaks, nested
  blockquotes and lists, fenced and indented code, code spans, recursive
  emphasis, direct and reference links/images, angle-bracket autolinks,
  numeric references and the [WHATWG named entity table](https://html.spec.whatwg.org/entities.json).
- `gfm`: Pipe tables, task items, single- and double-tilde strikethrough,
  extended URL/email autolinks, and cmark-gfm-style footnotes. Definitions
  are currently top-level; references inside footnote bodies are not expanded.
- `obsidian`: Callouts (`> [!type]` with optional title and optional `+` or
  `-`), nested callouts with quoted bodies, `[[target|label]]`,
  `![[target|label]]` and `==highlight==`. A callout has `type`, `title`
  and `fold` attributes; the latter is `fixed`, `open` or `closed`.
  Targets preserve heading/block fragments as data for the caller.

The [HTML package](../markdown-html/) tests the published
[CommonMark 0.31.2 examples](https://spec.commonmark.org/0.31.2/spec.json)
and the upstream [cmark-gfm extension tests](https://raw.githubusercontent.com/github/cmark-gfm/0.29.0.gfm.13/test/extensions.txt).
Passing these examples does not establish support for all inputs. Lookahead
and recursion are bounded (e.g. 64 nested block containers), and source
ranges are unavailable for nested syntax. The knowledge profile is not
an Obsidian emulator: no block-ID resolution, transclusion, or Vault access.

Raw HTML is marked as inert `html-block` or `html-inline` AST data.
Destinations and embeds are data only: this library
does not touch the filesystem, follow links, fetch images, or evaluate code.
It does not render or incrementally reparse documents.
