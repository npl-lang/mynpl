# RFC: Fieldbook document workspace

Status: proposed. This patch adds a reference theme and review fixture only.
It does not add a Markdown parser, document renderer, editor, or Vault writes.

## Ownership

| Layer | Owns |
|---|---|
| Markdown subpackage (`pkgs/markdown`) | CommonMark/GFM AST and source metadata, without UI or GPU dependencies |
| mynpl | Document view, text editor, accessibility semantics, and viewport interactions |
| Crafactory | Vault storage, YAML, wiki links, embeds, commands, graph data, and Canvas persistence |

The Fieldbook reference theme is scoped to an example, not a new default theme
or public widget API. A consuming app can provide its own theme and resolvers.

## Document contract

The source is immutable UTF-8 bytes at a host-defined revision. Inter-module
positions use zero-based, half-open byte ranges `[start, end)`. The editor maps
byte positions to graphemes, lines, and screen coordinates without normalizing
the source. A parse returns its input revision. Approximate, missing, or
backend-specific coordinates may drive navigation but must not authorize an edit.

A write-capable interaction proposes a revision-checked replacement of an exact
source span; the document host checks bounds and UTF-8 boundaries. Reject stale
revisions and preserve all bytes outside the replacement, including line endings
and escapes. One editor transaction owns both editing and undo; IME preedit stays
outside the persisted document and becomes an edit only at commit. Run parsing
off the UI loop and discard stale results before mounting.

The renderer accepts structured blocks, not executable HTML. Link activation
and media loading are host actions; nothing fetches remote media by default.
Storage and resolving references do not belong in the toolkit.

## Sequence and review gates

1. **Reference workspace:** verify the example, both themes, and focus/contrast.
   The controls currently switch between static reference pages only.
2. **Parser subpackage:** prove the AST contract using the GFM fixtures and
   explicit cases for CRLF, tabs, non-ASCII text, and escapes. Dependency
   installation must not affect builds of the root UI package.
3. **Reader and editor, independently:** reader adds selectable blocks and
   scrolling; editor adds a piece table, grapheme-aware navigation, history, and
   IME. Check real macOS arm64 input in addition to headless event injection.
4. **Shared transactions:** preview a note, toggle a task, edit a table cell
   using Chinese IME, undo, save, reopen, and compare the untouched source bytes.
   Report input-to-paint p95 and memory on a fixed note/workspace fixture.
5. **Viewport, Canvas, Graph:** share pan/zoom, hit-testing, clipping, and
   keyboard navigation. Leave Canvas file semantics and Graph indexing with
   Crafactory. Neither blocks the document acceptance gate.

Design reference: [GFM specification](https://github.github.com/gfm/) and
[WCAG 2.2](https://www.w3.org/TR/WCAG22/). Contrast checks are not a claim of
platform accessibility conformance.

## Preview

![Fieldbook reference workspace in the light theme](images/fieldbook-light.png)

![Fieldbook reference workspace in the dark theme](images/fieldbook-dark.png)

From the mynpl root with native dependencies installed (see the README):

```sh
npl --no-precompile run examples/ui/fieldbook_preview.scm
npl --no-precompile run examples/ui/fieldbook_preview.scm --check
npl --no-precompile run examples/ui/fieldbook_preview.scm --headless light /tmp/fieldbook-light.ppm
npl --no-precompile run examples/ui/fieldbook_preview.scm --headless dark /tmp/fieldbook-dark.ppm
```

Tab to move between controls and Enter or Space to activate. The check covers
contrast in both palettes, keyboard theme switching, and keyboard note selection.
The fixture in `examples/ui/fixtures/fieldbook.md` is input for later parser and
editing checks. The demo deliberately does not pretend to parse it.
