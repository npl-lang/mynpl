# RFC: Fieldbook document workspace

Status: proposed. The native Fieldbook showcase demonstrates the design system
and a workflow for finding, writing, and connecting sample notes. It is not a
production editor or Vault integration. The independent reader fixture and its
tests remain, but the main executable now launches the workbench.

## Ownership

| Layer | Owns |
|---|---|
| Markdown subpackage (`pkgs/markdown`) | AST and block byte ranges for the supported Markdown dialect, without UI or GPU dependencies |
| HTML subpackage (`pkgs/markdown-html`) | Standalone safe-by-default HTML fragments; no UI runtime or Vault resolution |
| mynpl | Document view, text editor, accessibility semantics, and viewport interactions |
| Crafactory | Vault storage, YAML, wiki-link and embed resolution, commands, graph indexes, and Canvas persistence |

The Fieldbook reference theme is scoped to an example, not a new default
theme. Crafactory Engine can use the packages independently:

- Import `(mynpl markdown)` for a revision-tagged AST and top-level source
  ranges. Use `(mynpl markdown html)` for export from that same AST.
- Import `(fieldbook showcase)` from the example package for
  `studio-palette`, `studio-themes`, `studio-roles` and
  `studio-contrast-pairs`. Treat this module as a reference integration,
  not a production-stability promise for the entire workspace.
- `(studio-knowledge-blocks text [revision])` parses the Fieldbook profile.
  `(studio-wiki-targets blocks)` walks the AST and returns ordered raw
  outgoing wiki targets, including fragments; it does not resolve them.
  `(studio-document-preview blocks-signal open-target)` returns a native
  vnode, delegating wiki navigation to the caller.
- `(npl ui)` provides `ui-slider`, `make-text-buffer` and
  `ui-text-area`. The slider track, fill and thumb share one centerline
  at all values, with pointer and keyboard support unchanged.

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

## Native showcase

| Page | Light | Dark |
|---|---|---|
| Workspace | [Native capture](images/fieldbook-workspace-light.png) | [Native capture](images/fieldbook-workspace-dark.png) |
| Components | [Native capture](images/fieldbook-components-light.png) | [Native capture](images/fieldbook-components-dark.png) |
| Themes & tokens | [Native capture](images/fieldbook-themes-light.png) | [Native capture](images/fieldbook-themes-dark.png) |

### Layout and tokens

The workspace puts navigation on the left (242 logical px), source and
preview in the expanding center, and note properties plus resolved outgoing
links on the right (249 px). The 1,440 × 880 capture shows 24 sample notes, at
24 px per row. Rows and controls stay denser than document prose. Source, split,
and preview modes let the user give either writing or reading more space.

| Token | Values |
|---|---|
| Shell / tabs / status | 44 / 32 / 24 px |
| Index row / compact controls | 24 / 22–28 px |
| Spacing / outer gutter | 2, 4, 6, 8, 12, 16, 24 / 12 px |
| Type scale | 11 metadata, 12 controls, 13 body, 16 section, 23 document title |
| Control / panel radii | 5 / 7–8 px |
| Divider / focus | 1 / 1.5 px |

Graphite is the neutral default, Parchment uses warm rails and amber accents,
and Indigo uses a cool tinted rail and violet accent. Each has a light and dark
palette. Like [shadcn’s semantic theming](https://ui.shadcn.com/docs/theming),
the system pairs semantic foreground and background colors, not specific
component hues. It does not import shadcn components, CSS, or a browser runtime.
The Themes & tokens page shows swatches for all six palettes and every active
semantic token. The contrast suite checks 12 role pairs for each palette.

### Behavior and limits

- **Workspace:** Case-insensitive title and body search, collection and pinned
  filters, in-memory drafts, source/preview toggles, keyboard-focusable controls,
  live Obsidian callouts and wiki-note navigation. The inspector lists resolved
  outgoing links and draws a fixed-position local view of up to four of them.
- **Components:** Actions, navigation, status chips, search/results/empty state,
  editor, checkbox/switch/slider/select, Markdown blocks, alerts, Canvas
  and graph specimen, properties, and focus/selection states. This is the
  Fieldbook inventory rather than every widget in mynpl.
- **Not covered:** On-disk persistence, a Vault index, section jumping via wiki
  fragments, generalized asset rendering, language-aware code editing, drag/edit
  Canvas, and an interactive graph. Preview and inspector share the same
  in-memory parse for the active note. The preview renders a subset of the
  AST and mounts at most 36 top-level blocks per page; it is not continuous
  viewport virtualization, and one large block can still be expensive.

### Running and verifying

From the mynpl root with native dependencies installed (see the README):

```sh
npl --manifest examples/fieldbook/package.meta --locked test
npl --manifest examples/fieldbook/package.meta --locked build fieldbook --no-precompile -o /tmp/fieldbook
npl --manifest examples/fieldbook/package.meta --locked build fieldbook-bench --no-precompile -o /tmp/fieldbook-bench
/tmp/fieldbook
for tab in workspace components themes; do
  for mode in light dark; do
    /tmp/fieldbook --headless "$mode" "$tab" "/tmp/fieldbook-$tab-$mode.ppm"
  done
done
/tmp/fieldbook-bench preview 512000
```

Provide mynpl's native library and the shared NPL runtime as for other examples.
An optional final argument selects `Graphite`, `Parchment`, or `Indigo`.
The source build flag works around duplicate `scheme/base` detection in the
current master SDK’s tool precompiler. The Fieldbook workflow runs the example
on NPL master separately from the root suite on the repository's pinned SDK.

### Large-document baseline

Medians from a Linux Intel Xeon 2.90 GHz sandbox with Mesa llvmpipe Vulkan,
using 1440 × 880 offscreen frames. Input was 102,400 or 512,000 UTF-8 bytes
of repeated bilingual Markdown with headings, emphasis, links, lists, tables
and callouts (1,805 or 9,045 top-level blocks). The single-line editor case
used ASCII without newlines. Parser/export ran five times; native cases ran
three times in separate processes, sequentially.

| Stage | 100 KiB | 500 KiB |
|---|---:|---:|
| Markdown bytes → AST | 0.94 s | 4.88 s |
| AST → HTML fragment | 43 ms | 245 ms |
| AST → first native preview frame (first 36 blocks) | 0.50 s | 0.51 s |
| Markdown bytes → first native preview frame (same run) | 1.47 s | 5.33 s |
| Multiline text → editor first frame, including UTF-8 decode | 0.47 s | 0.50 s |
| Single-line text → editor first frame, including UTF-8 decode | 0.53 s | 0.66 s |

Empty native frame: 0.47 s. Frames include UI setup, layout, drawing and GPU
readback; they exclude disk I/O. Baseline on the same host and input, before
pagination and bounded gutter painting: full preview mount took 21.10 s
after parsing at 100 KiB and no 500 KiB attempt completed within the
45-second window; multiline editor first frame took 2.50 s and 11.84 s,
respectively, before decode. Baseline timings are indicative, not a threshold.
The older, less complete parser took 0.52 s and 2.65 s; parsing is now the
first-visible-preview bottleneck. These are isolated first-frame numbers,
not typing latency, whole-document rendering throughput, memory usage, or
Crafactory Engine startup benchmarks.
