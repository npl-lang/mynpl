# mynpl Markdown

An opt-in schema-3 subpackage for parsing UTF-8 Markdown into a structural
preorder node stream. The root UI package does not depend on it. It does not
open files, run HTML, fetch links or images, serialize Markdown, or depend on
the renderer.

## Linux development

Install the NPL SDK plus CMake, pkg-config, and the cmark-gfm development
libraries. On Ubuntu install `libcmark-gfm-dev` and
`libcmark-gfm-extensions-dev`. Build against the shared NPL runtime.

```sh
npl --manifest pkgs/markdown/package.meta --locked test
npl --manifest pkgs/markdown/package.meta --locked --no-precompile run \
  "$PWD/pkgs/markdown/tests/markdown_test.scm"
```

In another local package, use a relative `(path ".../mynpl/pkgs/markdown")`
dependency in `package.meta`, resolve its lockfile, and import
`(mynpl markdown)`. No attempt is made to implicitly fetch this optional
system dependency. Other platforms are not part of this package's initial CI.

## API and source positions

`(markdown-parse revision utf8-bytevector)` returns a document whose
`markdown-revision` echoes the supplied identifier. The caller retains the
unmodified bytes and should not mutate the bytevector during parsing.
`markdown-nodes` returns the document node and descendants in preorder.
Node kinds and depths describe ancestry; node accessors give text, link/image
destination or title, fence information, heading level, or task state
(`checked`, `unchecked`, or `#f`). Unset fields return `#f` where the
backend did not supply a value. The cmark AST is freed before the call
returns. This preview caps input at 4 MiB and exported nodes at 100,000.

`markdown-node-source-position` returns `#(start-line start-column end-line end-column)`
or `#f`. These are **cmark-gfm coordinates, not byte edit ranges**. Tabs,
inline delimiters, and extension nodes require a separate validation layer.
Never use an unchecked location to edit or serialize the original source.
Malformed UTF-8 is replaced in the parser's view without changing the input;
whether such data may be edited belongs to the document host.

Initial scope includes CommonMark blocks and the cmark-gfm table, task list,
strikethrough, autolink, and tag-filter extensions. Tag filtering is not an
HTML safety policy: any raw HTML remains inert data for the caller.
No Crafactory-specific syntax, table alignment API, precise source-map
adapter, or incremental parsing is promised in this first package.
See the [GFM spec](https://github.github.com/gfm/) and the
[cmark-gfm project and license](https://github.com/github/cmark-gfm).
