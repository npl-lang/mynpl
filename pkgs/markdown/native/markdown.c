#include "npl.h"
#include <cmark-gfm.h>
#include <cmark-gfm-core-extensions.h>
#include <string.h>

#ifdef _WIN32
#include <windows.h>
static INIT_ONCE registration = INIT_ONCE_STATIC_INIT;
static BOOL CALLBACK register_extensions(PINIT_ONCE once, PVOID arg, PVOID *out)
{
    (void)once; (void)arg; (void)out;
    cmark_gfm_core_extensions_ensure_registered();
    return TRUE;
}
static int ensure_extensions(void)
{
    return InitOnceExecuteOnce(&registration, register_extensions, NULL, NULL);
}
#else
#include <pthread.h>
static pthread_once_t registration = PTHREAD_ONCE_INIT;
static int ensure_extensions(void)
{
    return pthread_once(&registration, cmark_gfm_core_extensions_ensure_registered) == 0;
}
#endif

#define MAX_INPUT (4u * 1024u * 1024u)
#define MAX_NODES 100000u

static NplVal utf8_string(const char *text)
{
    if (!text) return npl_false();
    return npl_string_from_utf8((const uint8_t *)text, strlen(text), BOX_STRING);
}

static NplVal position(cmark_node *node)
{
    int sl = cmark_node_get_start_line(node), sc = cmark_node_get_start_column(node);
    int el = cmark_node_get_end_line(node), ec = cmark_node_get_end_column(node);
    if (sl <= 0 || sc <= 0 || el <= 0 || ec <= 0) return npl_false();
    NplVal range[] = {npl_fixnum(sl), npl_fixnum(sc), npl_fixnum(el), npl_fixnum(ec)};
    return npl_make_vector(4, range);
}

static NplVal export_node(cmark_node *node, int depth)
{
    cmark_node_type type = cmark_node_get_type(node);
    const char *kind = cmark_node_get_type_string(node);
    NplVal data[9];
    for (size_t i = 0; i < sizeof(data) / sizeof(*data); ++i) data[i] = npl_false();
    data[0] = npl_symbol(kind, (uint32_t)strlen(kind));
    data[1] = npl_fixnum(depth);
    if (type == CMARK_NODE_TEXT || type == CMARK_NODE_CODE ||
        type == CMARK_NODE_CODE_BLOCK || type == CMARK_NODE_HTML_INLINE ||
        type == CMARK_NODE_HTML_BLOCK)
        data[2] = utf8_string(cmark_node_get_literal(node));
    if (type == CMARK_NODE_IMAGE || type == CMARK_NODE_LINK) {
        data[3] = utf8_string(cmark_node_get_url(node));
        data[4] = utf8_string(cmark_node_get_title(node));
    }
    if (type == CMARK_NODE_CODE_BLOCK)
        data[5] = utf8_string(cmark_node_get_fence_info(node));
    if (type == CMARK_NODE_HEADING)
        data[6] = npl_fixnum(cmark_node_get_heading_level(node));
    if (strcmp(kind, "tasklist") == 0)
        data[7] = cmark_gfm_extensions_get_tasklist_item_checked(node)
            ? npl_symbol("checked", 7) : npl_symbol("unchecked", 9);
    data[8] = position(node);
    return npl_make_vector(9, data);
}

NplVal mynpl_markdown_parse(NplVal source)
{
    static const char *const names[] = {
        "table", "tasklist", "strikethrough", "autolink", "tagfilter"
    };
    if (!npl_is_boxed(source) || npl_header(source)->tag != BOX_BYTEVECTOR)
        npl_primitive_error("markdown-parse", "expected UTF-8 bytevector", npl_false());
    const NplBytevector *bytes = (const NplBytevector *)npl_header(source);
    if (bytes->length > MAX_INPUT)
        npl_primitive_error("markdown-parse", "input exceeds 4 MiB", npl_false());
    if (!ensure_extensions())
        npl_primitive_error("markdown-parse", "cmark registration failed", npl_false());

    cmark_parser *parser = cmark_parser_new(CMARK_OPT_VALIDATE_UTF8 | CMARK_OPT_SOURCEPOS);
    if (!parser) npl_primitive_error("markdown-parse", "cmark allocation failed", npl_false());
    for (size_t i = 0; i < sizeof(names) / sizeof(*names); ++i) {
        cmark_syntax_extension *ext = cmark_find_syntax_extension(names[i]);
        if (!ext || !cmark_parser_attach_syntax_extension(parser, ext)) {
            cmark_parser_free(parser);
            npl_primitive_error("markdown-parse", "missing cmark GFM extension", npl_false());
        }
    }
    cmark_parser_feed(parser, (const char *)bytes->data, bytes->length);
    cmark_node *tree = cmark_parser_finish(parser);
    cmark_parser_free(parser);
    if (!tree) npl_primitive_error("markdown-parse", "cmark parse failed", npl_false());

    /* Walk first-child/next/parent without recursion. Each row owns only NPL
     * values; no C tree pointer survives this call. */
    cmark_node *node = tree;
    NplVal rows = npl_nil();
    size_t count = 0;
    int depth = 0;
    while (node) {
        if (++count > MAX_NODES) {
            cmark_node_free(tree);
            npl_primitive_error("markdown-parse", "AST exceeds 100000 nodes", npl_false());
        }
        rows = npl_cons(export_node(node, depth), rows);
        cmark_node *child = cmark_node_first_child(node);
        if (child) {
            node = child;
            ++depth;
        } else {
            while (node && !cmark_node_next(node)) {
                node = cmark_node_parent(node);
                --depth;
            }
            if (node) node = cmark_node_next(node);
        }
    }
    cmark_node_free(tree);
    return rows;
}
