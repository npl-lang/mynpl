/*
 * ui_image_registry.c — persistent raw RGBA image registry for CMD_IMAGE.
 *
 * Accepts tightly packed 8-bit RGBA pixels. The renderer uploads pixels to
 * GPU textures per rendering context. Slots are recycled when destroyed and
 * tracked via a monotonic per-slot generation counter so the GPU cache
 * releases stale textures/BindGroups on reuse. All access is mutex-protected
 * because background async threads decode images concurrently with rendering.
 */

#include "ui_internal.h"

#include <stdlib.h>
#include <string.h>

#if defined(_WIN32)
#include <windows.h>
#else
#include <pthread.h>
#endif

#define NPL_UI_MAX_IMAGES 512

typedef struct {
    int used;
    uint32_t gen;
    uint32_t w, h;
    uint8_t *rgba;
    size_t len;
} NplUiImage;

static NplUiImage g_images[NPL_UI_MAX_IMAGES];
static int32_t g_next_image = 1;

#if defined(_WIN32)
static INIT_ONCE g_img_lock_once = INIT_ONCE_STATIC_INIT;
static CRITICAL_SECTION g_img_lock;
static BOOL CALLBACK img_lock_init(PINIT_ONCE once, PVOID param, PVOID *ctx)
{
    (void)once; (void)param; (void)ctx;
    InitializeCriticalSection(&g_img_lock);
    return TRUE;
}
static void img_lock(void)
{
    InitOnceExecuteOnce(&g_img_lock_once, img_lock_init, NULL, NULL);
    EnterCriticalSection(&g_img_lock);
}
static void img_unlock(void)
{
    LeaveCriticalSection(&g_img_lock);
}
#else
static pthread_mutex_t g_img_lock = PTHREAD_MUTEX_INITIALIZER;
static void img_lock(void)   { pthread_mutex_lock(&g_img_lock); }
static void img_unlock(void) { pthread_mutex_unlock(&g_img_lock); }
#endif

int32_t npl_ui_image_create(uint32_t w, uint32_t h, const uint8_t *rgba,
                            size_t len)
{
    int32_t id = -1;
    int32_t scan;
    NplUiImage *img;
    size_t need;
    uint8_t *copy;

    if (w == 0 || h == 0 || !rgba) return -1;
    if ((size_t)w * (size_t)h > SIZE_MAX / 4u) return -1;
    need = (size_t)w * (size_t)h * 4u;
    if (len != need) return -1;

    copy = (uint8_t *)malloc(need);
    if (!copy) return -1;
    memcpy(copy, rgba, need);

    img_lock();
    for (scan = 0; scan < NPL_UI_MAX_IMAGES - 1; scan++) {
        int32_t cand = g_next_image + scan;
        if (cand >= NPL_UI_MAX_IMAGES) {
            cand = 1 + ((cand - 1) % (NPL_UI_MAX_IMAGES - 1));
        }
        if (!g_images[cand].used) {
            id = cand;
            g_next_image = cand + 1;
            if (g_next_image >= NPL_UI_MAX_IMAGES) g_next_image = 1;
            break;
        }
    }
    if (id < 0) {
        img_unlock();
        free(copy);
        return -1;
    }

    img = &g_images[id];
    img->rgba = copy;
    img->w = w;
    img->h = h;
    img->len = need;
    img->gen = img->gen + 1u;
    if (img->gen == 0u) img->gen = 1u;
    img->used = 1;
    img_unlock();
    return id;
}

int32_t npl_ui_image_destroy(int32_t id)
{
    NplUiImage *img;
    uint8_t *old_rgba;

    if (id <= 0 || id >= NPL_UI_MAX_IMAGES) return -1;
    img_lock();
    img = &g_images[id];
    if (!img->used) {
        img_unlock();
        return -1;
    }
    old_rgba = img->rgba;
    img->rgba = NULL;
    img->w = 0;
    img->h = 0;
    img->len = 0;
    img->used = 0;
    img->gen = img->gen + 1u;
    if (img->gen == 0u) img->gen = 1u;
    img_unlock();
    free(old_rgba);
    return 0;
}

int npl_ui_image_get_gen(int32_t id, uint32_t *w, uint32_t *h,
                         const uint8_t **pixels, size_t *len, uint32_t *gen)
{
    NplUiImage *img;
    if (id <= 0 || id >= NPL_UI_MAX_IMAGES) return 0;
    img_lock();
    img = &g_images[id];
    if (!img->used) {
        img_unlock();
        return 0;
    }
    if (w) *w = img->w;
    if (h) *h = img->h;
    if (pixels) *pixels = img->rgba;
    if (len) *len = img->len;
    if (gen) *gen = img->gen;
    img_unlock();
    return 1;
}

int npl_ui_image_get(int32_t id, uint32_t *w, uint32_t *h,
                     const uint8_t **pixels, size_t *len)
{
    return npl_ui_image_get_gen(id, w, h, pixels, len, NULL);
}
