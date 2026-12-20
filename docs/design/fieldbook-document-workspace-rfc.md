# RFC: Fieldbook document workspace

Status: proposed. The accompanying native example opens two real Markdown
fixtures using the pure-NPL subpackage. It is a read-only reference, not a
general-purpose document widget, editor or Vault integration.

## Ownership

| Layer | Owns |
|---|---|
| Markdown subpackage (`pkgs/markdown`) | AST and block byte ranges for the supported Markdown dialect, without UI or GPU dependencies |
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

1. **Parser subpackage:** verify the supported dialect, tree and byte-range
   contract for mixed line endings, non-ASCII text, and escapes. The root UI
   package does not depend on the parser.
2. **Reference workspace:** verify actual Markdown rendering, theme and note
   switching, local link navigation, and the scrollable reader and outline.
3. **Reader and editor, independently:** graduate the reader into a selectable,
   accessible, virtualized document widget. Build an editor with a piece table,
   grapheme-aware navigation, history, and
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

## Native reader

![Fieldbook rendering the Markdown sample in its light theme](images/fieldbook-light.png)

![Fieldbook rendering the Markdown sample in its dark theme](images/fieldbook-dark.png)

From the mynpl root with native dependencies installed (see the README):

```sh
npl --manifest examples/fieldbook/package.meta --locked test
npl --manifest examples/fieldbook/package.meta --locked build fieldbook -o /tmp/fieldbook
/tmp/fieldbook
/tmp/fieldbook --headless light /tmp/fieldbook-light.ppm
/tmp/fieldbook --headless dark /tmp/fieldbook-dark.ppm
```

Run the binary from the repository root or the example directory, with mynpl's
native library and shared NPL runtime available as for other examples. Tab moves
between controls, Enter or Space activates them, and the outline jumps to a
heading. The tests read the fixtures and also supply independent Markdown bytes
to verify that the render tree does not contain hardcoded note content.

Headings, prose, lists, task states, quotes, tables, and code blocks render from
the AST. For this reference, links are separate controls and only the two known
notes can open. Unknown destinations and image labels are shown without fetching
anything. Inline styling beyond block-level presentation, document selection,
editing, and generalized link/image resolution are outside this example.
