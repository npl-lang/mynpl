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
inputs over 4 MiB. It neither mutates nor retains the input. The document
exposes the caller's opaque `markdown-revision` and ordered `markdown-blocks`.
Nodes expose their kind, optional literal text, ordered children and symbol-keyed
attribute alist. `markdown-byte-range` returns a zero-based half-open pair
`(start . end)` for a complete top-level block, or `#f` on inline and child
nodes. Block ranges exclude trailing line terminators, include internal ones,
and refer to original bytes, including CRLF. They are for navigation and
diagnostics, not permission to rewrite a document or an inline entity.

## Profiles

```scheme
(markdown-parse 'draft (string->utf8 source) '())               ; base Markdown subset
(markdown-parse 'draft (string->utf8 source))                   ; defaults to '(gfm)
(markdown-parse 'draft (string->utf8 source) '(gfm obsidian))   ; Fieldbook
```

- Base: ATX and Setext headings, thematic breaks, paragraphs, blockquotes,
  lists with simple indented continuation/nesting, backtick and tilde fences,
  matching code span runs, basic emphasis/strong, direct and reference
  links/images with title, simple URI autolinks, and a subset of entities.
- `gfm`: Pipe tables with outer delimiters, task items and strikethrough.
- `obsidian`: Callouts (`> [!type]` with optional title and optional `+` or
  `-`), nested callouts with quoted bodies, `[[target|label]]`,
  `![[target|label]]` and `==highlight==`. A callout has `type`, `title`
  and `fold` attributes; the latter is `fixed`, `open` or `closed`.
  Targets preserve heading/block fragments as data for the caller.

The base syntax is informed by [CommonMark 0.31.2](https://spec.commonmark.org/0.31.2/);
the extensions follow subsets of [GFM](https://github.github.com/gfm/) and
[Obsidian callouts](https://help.obsidian.md/callouts). This is not a
conformance claim. Gaps include full delimiter-stack emphasis, lazy and
loose container rules, indented code blocks, the complete HTML entity
table, bare GFM autolinks, footnotes, and Obsidian block ID resolution.
Inline formatting is not recursive, nested node ranges are unavailable,
and matching uses bounded lookahead and bounded container recursion.

HTML is literal text. Destinations and embeds are data only: this library
does not touch the filesystem, follow links, fetch images, or evaluate code.
It does not render or incrementally reparse documents.
