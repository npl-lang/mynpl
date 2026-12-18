/*
 * ui_gpu_wgpu.c — wgpu-native v29.0.1.1 implementation of NplUiGpuBackend.
 *
 * Renders flat DrawCmd bytevectors using two compact instanced WGSL pipelines:
 *   1. Analytical SDF Rounded-Rect Quad Uber-Shader (fill, vertical gradient,
 *      4-corner radii, border, soft drop shadow, per-instance clip rect).
 *   2. Glyph Atlas Textured Quad Shader (R8 alpha tint + RGBA8 color emoji).
 *
 * Supports both windowed surfaces (DX12 / Vulkan / Metal) and headless
 * offscreen RGBA8 render targets with pixel readback for CI testing.
 */

#include "ui_gpu_internal.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    WGPUAdapter adapter;
    int done;
} AdapterReqState;

static void on_adapter_ready(WGPURequestAdapterStatus status,
                             WGPUAdapter adapter, WGPUStringView message,
                             void *userdata1, void *userdata2)
{
    AdapterReqState *st = (AdapterReqState *)userdata1;
    (void)message;
    (void)userdata2;
    if (status == WGPURequestAdapterStatus_Success) {
        st->adapter = adapter;
    }
    st->done = 1;
}

typedef struct {
    WGPUDevice device;
    int done;
} DeviceReqState;

static void on_device_ready(WGPURequestDeviceStatus status,
                            WGPUDevice device, WGPUStringView message,
                            void *userdata1, void *userdata2)
{
    DeviceReqState *st = (DeviceReqState *)userdata1;
    (void)message;
    (void)userdata2;
    if (status == WGPURequestDeviceStatus_Success) {
        st->device = device;
    }
    st->done = 1;
}

typedef struct {
    WGPUMapAsyncStatus status;
    int done;
} MapReqState;

static void on_buffer_mapped(WGPUMapAsyncStatus status, WGPUStringView message,
                             void *userdata1, void *userdata2)
{
    MapReqState *st = (MapReqState *)userdata1;
    (void)message;
    (void)userdata2;
    st->status = status;
    st->done = 1;
}



static int ensure_img_atlas_tex(NplUiGpuContext *ctx)
{
    WGPUTextureDescriptor td;
    if (ctx->img_atlas_view) return 0;
    memset(&td, 0, sizeof(td));
    td.label = wgpu_str("npl_ui_image_atlas");
    td.usage = WGPUTextureUsage_TextureBinding | WGPUTextureUsage_CopyDst;
    td.dimension = WGPUTextureDimension_2D;
    td.size.width = NPL_UI_IMG_ATLAS_SIZE;
    td.size.height = NPL_UI_IMG_ATLAS_SIZE;
    td.size.depthOrArrayLayers = 1;
    td.format = WGPUTextureFormat_RGBA8Unorm;
    td.mipLevelCount = 1;
    td.sampleCount = 1;
    ctx->img_atlas_tex = wgpuDeviceCreateTexture(ctx->device, &td);
    if (!ctx->img_atlas_tex) return -1;
    ctx->img_atlas_view = wgpuTextureCreateView(ctx->img_atlas_tex, NULL);
    if (!ctx->img_atlas_view) {
        wgpuTextureRelease(ctx->img_atlas_tex);
        ctx->img_atlas_tex = NULL;
        return -1;
    }
    return 0;
}

int npl_ui_gpu_pack_atlas_image(NplUiGpuContext *ctx, uint32_t id,
                                float *u0, float *v0, float *u1, float *v1)
{
    uint32_t w = 0, h = 0, gen = 0;
    const uint8_t *pixels = NULL;
    size_t len = 0;
    NplUiImageGpu *slot;
    int cell;

    if (!ctx || id == 0 || id >= NPL_UI_MAX_IMAGE_RESOURCES) return 0;
    if (!npl_ui_image_get_gen((int32_t)id, &w, &h, &pixels, &len, &gen) ||
        !pixels || w == 0 || h == 0) {
        return 0;
    }
    if (w > NPL_UI_IMG_ATLAS_CELL - 2 || h > NPL_UI_IMG_ATLAS_CELL - 2) {
        return 0; /* Large image -> use standalone texture */
    }
    if (ensure_img_atlas_tex(ctx) != 0) return 0;

    slot = &ctx->images[id];
    if (slot->atlas_cell > 0 && slot->gen == gen &&
        ctx->img_atlas_owner[slot->atlas_cell - 1] == id) {
        cell = slot->atlas_cell - 1;
    } else {
        uint32_t k;
        cell = -1;
        if (slot->tex) {
            if (slot->bg) wgpuBindGroupRelease(slot->bg);
            if (slot->view) wgpuTextureViewRelease(slot->view);
            wgpuTextureRelease(slot->tex);
            slot->bg = NULL; slot->view = NULL; slot->tex = NULL;
        }
        for (k = 0; k < NPL_UI_IMG_ATLAS_CAP; k++) {
            uint32_t cand = (ctx->img_atlas_next + k) % NPL_UI_IMG_ATLAS_CAP;
            uint32_t owner = ctx->img_atlas_owner[cand];
            if (owner == 0) {
                cell = (int)cand;
                break;
            }
            if (owner < NPL_UI_MAX_IMAGE_RESOURCES) {
                uint32_t ogen = 0;
                if (!npl_ui_image_get_gen((int32_t)owner, NULL, NULL, NULL, NULL, &ogen) ||
                    ogen != ctx->images[owner].gen) {
                    ctx->images[owner].atlas_cell = 0;
                    ctx->img_atlas_owner[cand] = 0;
                    cell = (int)cand;
                    break;
                }
            }
        }
        if (cell < 0) {
            cell = (int)(ctx->img_atlas_next % NPL_UI_IMG_ATLAS_CAP);
            uint32_t prev = ctx->img_atlas_owner[cell];
            if (prev > 0 && prev < NPL_UI_MAX_IMAGE_RESOURCES) {
                ctx->images[prev].atlas_cell = 0;
            }
        }
        ctx->img_atlas_next = (uint32_t)((cell + 1) % NPL_UI_IMG_ATLAS_CAP);
        ctx->img_atlas_owner[cell] = id;
        slot->atlas_cell = (int16_t)(cell + 1);
        slot->gen = gen;
        slot->w = w;
        slot->h = h;

        {
            uint32_t cx = (uint32_t)(cell % NPL_UI_IMG_ATLAS_GRID) * NPL_UI_IMG_ATLAS_CELL + 1u;
            uint32_t cy = (uint32_t)(cell / NPL_UI_IMG_ATLAS_GRID) * NPL_UI_IMG_ATLAS_CELL + 1u;
            WGPUTexelCopyTextureInfo dst;
            WGPUTexelCopyBufferLayout layout;
            WGPUExtent3D ext;
            memset(&dst, 0, sizeof(dst));
            dst.texture = ctx->img_atlas_tex;
            dst.origin.x = cx;
            dst.origin.y = cy;
            dst.origin.z = 0;
            memset(&layout, 0, sizeof(layout));
            layout.bytesPerRow = w * 4u;
            layout.rowsPerImage = h;
            ext.width = w;
            ext.height = h;
            ext.depthOrArrayLayers = 1;
            wgpuQueueWriteTexture(ctx->queue, &dst, pixels, len, &layout, &ext);
        }
    }

    {
        float inv = 1.0f / (float)NPL_UI_IMG_ATLAS_SIZE;
        float cx = (float)((cell % NPL_UI_IMG_ATLAS_GRID) * NPL_UI_IMG_ATLAS_CELL + 1);
        float cy = (float)((cell / NPL_UI_IMG_ATLAS_GRID) * NPL_UI_IMG_ATLAS_CELL + 1);
        float su0 = *u0, sv0 = *v0, su1 = *u1, sv1 = *v1;
        *u0 = (cx + su0 * (float)w) * inv;
        *v0 = (cy + sv0 * (float)h) * inv;
        *u1 = (cx + su1 * (float)w) * inv;
        *v1 = (cy + sv1 * (float)h) * inv;
    }
    return 1;
}

static int ensure_image_bind_group(NplUiGpuContext *ctx, uint32_t id,
                                   WGPUBindGroup *out_bg)
{
    NplUiImageGpu *slot;
    uint32_t w = 0, h = 0, gen = 0;
    const uint8_t *pixels = NULL;
    size_t len = 0;

    if (!ctx || !out_bg) return -1;
    /* id == 0 is the shared 2048x2048 thumbnail/cover atlas */
    if (id == 0) {
        if (!ctx->img_atlas_view || !ctx->glyph_buf || !ctx->atlas_sampler) return -1;
        if (!ctx->img_atlas_bg || ctx->img_atlas_bg_buf != ctx->glyph_buf ||
            ctx->img_atlas_bg_cap != ctx->glyph_buf_cap) {
            WGPUBindGroupEntry entries[4];
            WGPUBindGroupDescriptor bgd;
            if (ctx->img_atlas_bg) wgpuBindGroupRelease(ctx->img_atlas_bg);
            memset(entries, 0, sizeof(entries));
            entries[0].binding = 0;
            entries[0].buffer = ctx->uniform_buf;
            entries[0].size = sizeof(WgpuUniforms);
            entries[1].binding = 1;
            entries[1].buffer = ctx->glyph_buf;
            entries[1].size = ctx->glyph_buf_cap;
            entries[2].binding = 2;
            entries[2].textureView = ctx->img_atlas_view;
            entries[3].binding = 3;
            entries[3].sampler = ctx->atlas_sampler;
            memset(&bgd, 0, sizeof(bgd));
            bgd.layout = ctx->glyph_bgl;
            bgd.entryCount = 4;
            bgd.entries = entries;
            ctx->img_atlas_bg = wgpuDeviceCreateBindGroup(ctx->device, &bgd);
            if (!ctx->img_atlas_bg) return -1;
            ctx->img_atlas_bg_buf = ctx->glyph_buf;
            ctx->img_atlas_bg_cap = ctx->glyph_buf_cap;
        }
        *out_bg = ctx->img_atlas_bg;
        return 0;
    }
    if (id >= NPL_UI_MAX_IMAGE_RESOURCES) return -1;
    if (!npl_ui_image_get_gen((int32_t)id, &w, &h, &pixels, &len, &gen)) return -1;
    slot = &ctx->images[id];

    if (slot->view && slot->gen != gen) {
        if (slot->bg) { wgpuBindGroupRelease(slot->bg); slot->bg = NULL; }
        wgpuTextureViewRelease(slot->view);
        slot->view = NULL;
        if (slot->tex) { wgpuTextureRelease(slot->tex); slot->tex = NULL; }
        slot->bg_glyph_buf = NULL;
        slot->bg_glyph_cap = 0;
        slot->gen = 0;
    }

    if (!slot->view) {
        WGPUTextureDescriptor td;
        WGPUTexelCopyTextureInfo dst;
        WGPUTexelCopyBufferLayout layout;
        WGPUExtent3D ext;

        memset(&td, 0, sizeof(td));
        td.label = wgpu_str("npl_ui_image");
        td.usage = WGPUTextureUsage_TextureBinding | WGPUTextureUsage_CopyDst;
        td.dimension = WGPUTextureDimension_2D;
        td.size.width = w;
        td.size.height = h;
        td.size.depthOrArrayLayers = 1;
        td.format = WGPUTextureFormat_RGBA8Unorm;
        td.mipLevelCount = 1;
        td.sampleCount = 1;

        slot->tex = wgpuDeviceCreateTexture(ctx->device, &td);
        if (!slot->tex) return -1;
        slot->view = wgpuTextureCreateView(slot->tex, NULL);
        if (!slot->view) {
            wgpuTextureRelease(slot->tex);
            slot->tex = NULL;
            return -1;
        }
        slot->w = w;
        slot->h = h;
        slot->gen = gen;

        memset(&dst, 0, sizeof(dst));
        dst.texture = slot->tex;
        memset(&layout, 0, sizeof(layout));
        layout.bytesPerRow = w * 4u;
        layout.rowsPerImage = h;
        ext.width = w;
        ext.height = h;
        ext.depthOrArrayLayers = 1;
        wgpuQueueWriteTexture(ctx->queue, &dst, pixels, len, &layout, &ext);
    }

    if (!slot->bg || slot->bg_glyph_buf != ctx->glyph_buf ||
        slot->bg_glyph_cap != ctx->glyph_buf_cap) {
        WGPUBindGroupEntry entries[4];
        WGPUBindGroupDescriptor bgd;
        if (slot->bg) {
            wgpuBindGroupRelease(slot->bg);
            slot->bg = NULL;
        }
        memset(entries, 0, sizeof(entries));
        entries[0].binding = 0;
        entries[0].buffer = ctx->uniform_buf;
        entries[0].size = sizeof(WgpuUniforms);
        entries[1].binding = 1;
        entries[1].buffer = ctx->glyph_buf;
        entries[1].size = ctx->glyph_buf_cap;
        entries[2].binding = 2;
        entries[2].textureView = slot->view;
        entries[3].binding = 3;
        entries[3].sampler = ctx->atlas_sampler;
        memset(&bgd, 0, sizeof(bgd));
        bgd.layout = ctx->glyph_bgl;
        bgd.entryCount = 4;
        bgd.entries = entries;
        slot->bg = wgpuDeviceCreateBindGroup(ctx->device, &bgd);
        if (!slot->bg) return -1;
        slot->bg_glyph_buf = ctx->glyph_buf;
        slot->bg_glyph_cap = ctx->glyph_buf_cap;
    }

    *out_bg = slot->bg;
    return 0;
}

int npl_ui_gpu_ensure_atlas(NplUiGpuContext *ctx, uint32_t w, uint32_t h)
{
    WGPUTextureDescriptor td;
    if (ctx->atlas_tex && ctx->atlas_w == w && ctx->atlas_h == h) return 0;

    if (ctx->img_atlas_bg) wgpuBindGroupRelease(ctx->img_atlas_bg);
    if (ctx->img_atlas_view) wgpuTextureViewRelease(ctx->img_atlas_view);
    if (ctx->img_atlas_tex) wgpuTextureRelease(ctx->img_atlas_tex);
    if (ctx->atlas_view) wgpuTextureViewRelease(ctx->atlas_view);
    if (ctx->atlas_tex) wgpuTextureRelease(ctx->atlas_tex);
    if (ctx->glyph_bg) {
        wgpuBindGroupRelease(ctx->glyph_bg);
        ctx->glyph_bg = NULL;
        ctx->glyph_bg_buf = NULL;
        ctx->glyph_bg_cap = 0;
        ctx->glyph_bg_atlas_view = NULL;
    }
    ctx->atlas_view = NULL;
    ctx->atlas_tex = NULL;

    memset(&td, 0, sizeof(td));
    td.label = wgpu_str("npl_ui_glyph_atlas");
    td.usage = WGPUTextureUsage_TextureBinding | WGPUTextureUsage_CopyDst;
    td.dimension = WGPUTextureDimension_2D;
    td.size.width = w;
    td.size.height = h;
    td.size.depthOrArrayLayers = 1;
    td.format = WGPUTextureFormat_RGBA8Unorm;
    td.mipLevelCount = 1;
    td.sampleCount = 1;

    ctx->atlas_tex = wgpuDeviceCreateTexture(ctx->device, &td);
    if (!ctx->atlas_tex) return -1;
    ctx->atlas_view = wgpuTextureCreateView(ctx->atlas_tex, NULL);
    if (!ctx->atlas_view) return -1;
    ctx->atlas_w = w;
    ctx->atlas_h = h;
    return 0;
}


static int create_offscreen_target(NplUiGpuContext *ctx, uint32_t w, uint32_t h)
{
    WGPUTextureDescriptor td;
    if (ctx->offscreen_view) wgpuTextureViewRelease(ctx->offscreen_view);
    if (ctx->offscreen_tex) wgpuTextureRelease(ctx->offscreen_tex);
    ctx->offscreen_view = NULL;
    ctx->offscreen_tex = NULL;

    memset(&td, 0, sizeof(td));
    td.label = wgpu_str("npl_ui_offscreen");
    td.usage = WGPUTextureUsage_RenderAttachment | WGPUTextureUsage_CopySrc;
    td.dimension = WGPUTextureDimension_2D;
    td.size.width = w > 0 ? w : 1;
    td.size.height = h > 0 ? h : 1;
    td.size.depthOrArrayLayers = 1;
    td.format = ctx->format;
    td.mipLevelCount = 1;
    td.sampleCount = 1;

    ctx->offscreen_tex = wgpuDeviceCreateTexture(ctx->device, &td);
    if (!ctx->offscreen_tex) return -1;
    ctx->offscreen_view = wgpuTextureCreateView(ctx->offscreen_tex, NULL);
    return ctx->offscreen_view ? 0 : -1;
}

static void configure_surface(NplUiGpuContext *ctx, uint32_t w, uint32_t h)
{
    WGPUSurfaceConfiguration cfg;
    if (!ctx->surface || w == 0 || h == 0) return;
    memset(&cfg, 0, sizeof(cfg));
    cfg.device = ctx->device;
    cfg.format = ctx->format;
    cfg.usage = WGPUTextureUsage_RenderAttachment;
    cfg.width = w;
    cfg.height = h;
    cfg.presentMode = WGPUPresentMode_Fifo;
    cfg.alphaMode = WGPUCompositeAlphaMode_Auto;
    wgpuSurfaceConfigure(ctx->surface, &cfg);
}

static void wgpu_destroy_ctx(NplUiGpuContext *ctx)
{
    if (!ctx) return;
    free(ctx->quads);
    free(ctx->glyphs);
    free(ctx->batches);
    free(ctx->paths);
    free(ctx->glasses);
    free(ctx->material_cmds);
    free(ctx->material_ids);
    if (ctx->quad_bg) wgpuBindGroupRelease(ctx->quad_bg);
    if (ctx->glyph_bg) wgpuBindGroupRelease(ctx->glyph_bg);
    if (ctx->path_bg) wgpuBindGroupRelease(ctx->path_bg);
    if (ctx->quad_buf) wgpuBufferRelease(ctx->quad_buf);
    if (ctx->glyph_buf) wgpuBufferRelease(ctx->glyph_buf);
    if (ctx->path_buf) wgpuBufferRelease(ctx->path_buf);
    if (ctx->glass_buf) wgpuBufferRelease(ctx->glass_buf);
    if (ctx->material_buf) wgpuBufferRelease(ctx->material_buf);
    if (ctx->blur_param_buf) wgpuBufferRelease(ctx->blur_param_buf);
    if (ctx->uniform_buf) wgpuBufferRelease(ctx->uniform_buf);
    if (ctx->blur_sampler) wgpuSamplerRelease(ctx->blur_sampler);
    if (ctx->material_sampler) wgpuSamplerRelease(ctx->material_sampler);
    if (ctx->material_dummy_view) wgpuTextureViewRelease(ctx->material_dummy_view);
    if (ctx->material_dummy_tex) wgpuTextureRelease(ctx->material_dummy_tex);
    if (ctx->scene_view) wgpuTextureViewRelease(ctx->scene_view);
    if (ctx->scene_tex) wgpuTextureRelease(ctx->scene_tex);
    for (int bi = 0; bi < 3; bi++) {
        if (ctx->blur_view[bi]) wgpuTextureViewRelease(ctx->blur_view[bi]);
        if (ctx->blur_tex[bi]) wgpuTextureRelease(ctx->blur_tex[bi]);
    }
    if (ctx->atlas_sampler) wgpuSamplerRelease(ctx->atlas_sampler);
    {
        int ii;
        for (ii = 0; ii < NPL_UI_MAX_IMAGE_RESOURCES; ii++) {
            if (ctx->images[ii].bg) wgpuBindGroupRelease(ctx->images[ii].bg);
            if (ctx->images[ii].view) wgpuTextureViewRelease(ctx->images[ii].view);
            if (ctx->images[ii].tex) wgpuTextureRelease(ctx->images[ii].tex);
        }
    }
    if (ctx->img_atlas_bg) wgpuBindGroupRelease(ctx->img_atlas_bg);
    if (ctx->img_atlas_view) wgpuTextureViewRelease(ctx->img_atlas_view);
    if (ctx->img_atlas_tex) wgpuTextureRelease(ctx->img_atlas_tex);
    if (ctx->atlas_view) wgpuTextureViewRelease(ctx->atlas_view);
    if (ctx->atlas_tex) wgpuTextureRelease(ctx->atlas_tex);
    if (ctx->offscreen_view) wgpuTextureViewRelease(ctx->offscreen_view);
    if (ctx->offscreen_tex) wgpuTextureRelease(ctx->offscreen_tex);
    if (ctx->quad_pipeline) wgpuRenderPipelineRelease(ctx->quad_pipeline);
    if (ctx->glyph_pipeline) wgpuRenderPipelineRelease(ctx->glyph_pipeline);
    if (ctx->path_pipeline) wgpuRenderPipelineRelease(ctx->path_pipeline);
    if (ctx->image_pipeline) wgpuRenderPipelineRelease(ctx->image_pipeline);
    if (ctx->blit_pipeline) wgpuRenderPipelineRelease(ctx->blit_pipeline);
    if (ctx->kawase_pipeline) wgpuRenderPipelineRelease(ctx->kawase_pipeline);
    if (ctx->glass_pipeline) wgpuRenderPipelineRelease(ctx->glass_pipeline);
    if (ctx->default_material_pipeline) wgpuRenderPipelineRelease(ctx->default_material_pipeline);
    for (int mi = 0; mi < 64; mi++) {
        if (ctx->material_pipes[mi].pipeline)
            wgpuRenderPipelineRelease(ctx->material_pipes[mi].pipeline);
    }
    if (ctx->material_pl) wgpuPipelineLayoutRelease(ctx->material_pl);
    if (ctx->quad_bgl) wgpuBindGroupLayoutRelease(ctx->quad_bgl);
    if (ctx->glyph_bgl) wgpuBindGroupLayoutRelease(ctx->glyph_bgl);
    if (ctx->path_bgl) wgpuBindGroupLayoutRelease(ctx->path_bgl);
    if (ctx->blit_bgl) wgpuBindGroupLayoutRelease(ctx->blit_bgl);
    if (ctx->kawase_bgl) wgpuBindGroupLayoutRelease(ctx->kawase_bgl);
    if (ctx->glass_bgl) wgpuBindGroupLayoutRelease(ctx->glass_bgl);
    if (ctx->material_bgl) wgpuBindGroupLayoutRelease(ctx->material_bgl);
    if (ctx->queue) wgpuQueueRelease(ctx->queue);
    if (ctx->device) wgpuDeviceRelease(ctx->device);
    if (ctx->adapter) wgpuAdapterRelease(ctx->adapter);
    if (ctx->surface) wgpuSurfaceRelease(ctx->surface);
    if (ctx->instance) wgpuInstanceRelease(ctx->instance);
    free(ctx);
}

static NplUiGpuContext *wgpu_create_common(const NplUiNativeSurface *surface,
                                           uint32_t width, uint32_t height,
                                           int headless)
{
    NplUiGpuContext *ctx;
    WGPUInstanceDescriptor inst_desc;
    WGPUInstanceExtras inst_extras;
    WGPURequestAdapterOptions adapter_opts;
    WGPURequestAdapterCallbackInfo adapter_cb;
    AdapterReqState adapter_st;
    WGPUDeviceDescriptor dev_desc;
    WGPURequestDeviceCallbackInfo dev_cb;
    DeviceReqState dev_st;

    ctx = (NplUiGpuContext *)calloc(1, sizeof(*ctx));
    if (!ctx) return NULL;
    ctx->width = width > 0 ? width : 1;
    ctx->height = height > 0 ? height : 1;
    ctx->is_headless = headless;

    memset(&inst_desc, 0, sizeof(inst_desc));
    memset(&inst_extras, 0, sizeof(inst_extras));
    inst_extras.chain.sType = (WGPUSType)WGPUSType_InstanceExtras;
#if defined(_WIN32)
    inst_extras.backends = WGPUInstanceBackend_DX12;
#elif defined(__APPLE__)
    inst_extras.backends = WGPUInstanceBackend_Metal;
#else
    inst_extras.backends = WGPUInstanceBackend_Vulkan;
#endif
    {
        const char *env_be = getenv("NPL_UI_WGPU_BACKEND");
        if (env_be && env_be[0]) {
            if (strcmp(env_be, "dx12") == 0) inst_extras.backends = WGPUInstanceBackend_DX12;
            else if (strcmp(env_be, "vulkan") == 0) inst_extras.backends = WGPUInstanceBackend_Vulkan;
            else if (strcmp(env_be, "metal") == 0) inst_extras.backends = WGPUInstanceBackend_Metal;
            else if (strcmp(env_be, "gl") == 0) inst_extras.backends = WGPUInstanceBackend_GL;
            else if (strcmp(env_be, "all") == 0) inst_extras.backends = WGPUInstanceBackend_All;
        }
    }
    inst_desc.nextInChain = &inst_extras.chain;
    ctx->instance = wgpuCreateInstance(&inst_desc);
    if (!ctx->instance) goto fail;

    if (!headless && surface && surface->kind != NPL_UI_SURFACE_NONE) {
        WGPUSurfaceDescriptor sdesc;
        memset(&sdesc, 0, sizeof(sdesc));
        if (surface->kind == NPL_UI_SURFACE_WIN32) {
            WGPUSurfaceSourceWindowsHWND src;
            memset(&src, 0, sizeof(src));
            src.chain.sType = WGPUSType_SurfaceSourceWindowsHWND;
            src.hwnd = surface->ptr1;
            src.hinstance = surface->ptr2;
            sdesc.nextInChain = &src.chain;
            ctx->surface = wgpuInstanceCreateSurface(ctx->instance, &sdesc);
        } else if (surface->kind == NPL_UI_SURFACE_XLIB) {
            WGPUSurfaceSourceXlibWindow src;
            memset(&src, 0, sizeof(src));
            src.chain.sType = WGPUSType_SurfaceSourceXlibWindow;
            src.display = surface->ptr1;
            src.window = surface->id;
            sdesc.nextInChain = &src.chain;
            ctx->surface = wgpuInstanceCreateSurface(ctx->instance, &sdesc);
        } else if (surface->kind == NPL_UI_SURFACE_WAYLAND) {
            WGPUSurfaceSourceWaylandSurface src;
            memset(&src, 0, sizeof(src));
            src.chain.sType = WGPUSType_SurfaceSourceWaylandSurface;
            src.display = surface->ptr1;
            src.surface = surface->ptr2;
            sdesc.nextInChain = &src.chain;
            ctx->surface = wgpuInstanceCreateSurface(ctx->instance, &sdesc);
        } else if (surface->kind == NPL_UI_SURFACE_METAL) {
            WGPUSurfaceSourceMetalLayer src;
            memset(&src, 0, sizeof(src));
            src.chain.sType = WGPUSType_SurfaceSourceMetalLayer;
            src.layer = surface->ptr1;
            sdesc.nextInChain = &src.chain;
            ctx->surface = wgpuInstanceCreateSurface(ctx->instance, &sdesc);
        }
        if (!ctx->surface) goto fail;
    }

    memset(&adapter_opts, 0, sizeof(adapter_opts));
    adapter_opts.compatibleSurface = ctx->surface;
    adapter_opts.powerPreference = WGPUPowerPreference_HighPerformance;
    memset(&adapter_st, 0, sizeof(adapter_st));
    memset(&adapter_cb, 0, sizeof(adapter_cb));
    adapter_cb.mode = WGPUCallbackMode_AllowSpontaneous;
    adapter_cb.callback = on_adapter_ready;
    adapter_cb.userdata1 = &adapter_st;
    wgpuInstanceRequestAdapter(ctx->instance, &adapter_opts, adapter_cb);
    if (!adapter_st.adapter) {
        /* Retry allowing fallback/software adapter (e.g. Lavapipe / WARP). */
        adapter_opts.forceFallbackAdapter = 1;
        memset(&adapter_st, 0, sizeof(adapter_st));
        wgpuInstanceRequestAdapter(ctx->instance, &adapter_opts, adapter_cb);
    }
    if (!adapter_st.adapter) goto fail;
    ctx->adapter = adapter_st.adapter;

    memset(&dev_desc, 0, sizeof(dev_desc));
    dev_desc.label = wgpu_str("npl_ui_device");
    memset(&dev_st, 0, sizeof(dev_st));
    memset(&dev_cb, 0, sizeof(dev_cb));
    dev_cb.mode = WGPUCallbackMode_AllowSpontaneous;
    dev_cb.callback = on_device_ready;
    dev_cb.userdata1 = &dev_st;
    wgpuAdapterRequestDevice(ctx->adapter, &dev_desc, dev_cb);
    if (!dev_st.device) goto fail;
    ctx->device = dev_st.device;
    ctx->queue = wgpuDeviceGetQueue(ctx->device);

    ctx->format = WGPUTextureFormat_RGBA8Unorm;
    if (ctx->surface) {
        WGPUSurfaceCapabilities caps;
        memset(&caps, 0, sizeof(caps));
        if (wgpuSurfaceGetCapabilities(ctx->surface, ctx->adapter, &caps) == WGPUStatus_Success &&
            caps.formatCount > 0) {
            size_t i;
            ctx->format = caps.formats[0];
            for (i = 0; i < caps.formatCount; i++) {
                if (caps.formats[i] == WGPUTextureFormat_BGRA8Unorm ||
                    caps.formats[i] == WGPUTextureFormat_RGBA8Unorm) {
                    ctx->format = caps.formats[i];
                    break;
                }
            }
            wgpuSurfaceCapabilitiesFreeMembers(caps);
        }
        configure_surface(ctx, ctx->width, ctx->height);
    } else {
        if (create_offscreen_target(ctx, ctx->width, ctx->height) != 0) goto fail;
    }

    if (npl_ui_gpu_create_pipelines(ctx) != 0) goto fail;
    return ctx;

fail:
    wgpu_destroy_ctx(ctx);
    return NULL;
}

static NplUiGpuContext *wgpu_create_surface_ctx(const NplUiNativeSurface *s,
                                                uint32_t w, uint32_t h)
{
    return wgpu_create_common(s, w, h, 0);
}

static NplUiGpuContext *wgpu_create_headless_ctx(uint32_t w, uint32_t h)
{
    return wgpu_create_common(NULL, w, h, 1);
}

static int wgpu_resize(NplUiGpuContext *ctx, uint32_t w, uint32_t h)
{
    if (!ctx || w == 0 || h == 0) return -1;
    ctx->width = w;
    ctx->height = h;
    if (ctx->surface) {
        configure_surface(ctx, w, h);
        return 0;
    }
    return create_offscreen_target(ctx, w, h);
}

static int wgpu_upload_atlas_rows(NplUiGpuContext *ctx, const uint8_t *rgba_pixels,
                                  uint32_t w, uint32_t h,
                                  uint32_t y0, uint32_t row_count)
{
    WGPUTexelCopyTextureInfo dst;
    WGPUTexelCopyBufferLayout layout;
    WGPUExtent3D ext;
    if (!ctx || !rgba_pixels || w == 0 || h == 0) return -1;
    if (npl_ui_gpu_ensure_atlas(ctx, w, h) != 0) return -1;
    if (y0 >= h || row_count == 0) return 0;
    if (y0 + row_count > h) row_count = h - y0;

    memset(&dst, 0, sizeof(dst));
    dst.texture = ctx->atlas_tex;
    dst.origin.y = y0;
    memset(&layout, 0, sizeof(layout));
    layout.bytesPerRow = w * 4;
    layout.rowsPerImage = row_count;
    ext.width = w;
    ext.height = row_count;
    ext.depthOrArrayLayers = 1;
    wgpuQueueWriteTexture(ctx->queue, &dst,
                          rgba_pixels + (size_t)y0 * w * 4,
                          (size_t)w * row_count * 4,
                          &layout, &ext);
    return 0;
}

static int wgpu_upload_atlas(NplUiGpuContext *ctx, const uint8_t *rgba_pixels,
                             uint32_t w, uint32_t h)
{
    return wgpu_upload_atlas_rows(ctx, rgba_pixels, w, h, 0, h);
}


static int wgpu_submit_frame(NplUiGpuContext *ctx, const uint8_t *cmd_bytes,
                             size_t cmd_len, float logical_w, float logical_h,
                             float scale)
{
    float clear_rgba[4];
    WgpuUniforms uniforms;
    WGPUSurfaceTexture surf_tex;
    WGPUTextureView target_view = NULL;
    WGPUCommandEncoder enc;
    WGPURenderPassColorAttachment color_att;
    WGPURenderPassDescriptor rp_desc;
    WGPURenderPassEncoder pass;
    WGPUBindGroup quad_bg = NULL;
    WGPUBindGroup glyph_bg = NULL;
    WGPUBindGroup path_bg = NULL;
    WGPUCommandBuffer cmd_buf;
    WGPUTextureView scene_view = NULL;
    int use_glass;
    size_t i;

    if (!ctx) return -1;
    if (npl_ui_gpu_parse_draw_cmds(ctx, cmd_bytes, cmd_len, clear_rgba) != 0) return -1;

    /* Acquire surface texture BEFORE writing GPU staging buffers so occluded /
     * failed frames never allocate Metal/DX12 staging buffers, and always poll
     * on failure so deferred GPU allocations are reclaimed. */
    memset(&surf_tex, 0, sizeof(surf_tex));
    if (ctx->surface) {
        wgpuSurfaceGetCurrentTexture(ctx->surface, &surf_tex);
        if (surf_tex.status != WGPUSurfaceGetCurrentTextureStatus_SuccessOptimal &&
            surf_tex.status != WGPUSurfaceGetCurrentTextureStatus_SuccessSuboptimal) {
            if (surf_tex.texture) wgpuTextureRelease(surf_tex.texture);
            configure_surface(ctx, ctx->width, ctx->height);
            wgpuDevicePoll(ctx->device, 1, NULL);
            return -1;
        }
        target_view = wgpuTextureCreateView(surf_tex.texture, NULL);
    } else {
        target_view = ctx->offscreen_view;
    }

    uniforms.viewport_w = logical_w > 0.0f ? logical_w : (float)ctx->width;
    uniforms.viewport_h = logical_h > 0.0f ? logical_h : (float)ctx->height;
    uniforms.scale = scale > 0.0f ? scale : 1.0f;
    uniforms.pad = 0.0f;
    wgpuQueueWriteBuffer(ctx->queue, ctx->uniform_buf, 0, &uniforms, sizeof(uniforms));

    if (ctx->quads_len > 0) {
        size_t bytes = ctx->quads_len * sizeof(NplUiQuadInstance);
        if (npl_ui_gpu_ensure_buffer(ctx->device, &ctx->quad_buf, &ctx->quad_buf_cap,
                              bytes, WGPUBufferUsage_Storage,
                              "npl_ui_quads") != 0) {
            if (ctx->surface) {
                wgpuTextureViewRelease(target_view);
                wgpuTextureRelease(surf_tex.texture);
                wgpuDevicePoll(ctx->device, 1, NULL);
            }
            return -1;
        }
        wgpuQueueWriteBuffer(ctx->queue, ctx->quad_buf, 0, ctx->quads, bytes);

        if (!ctx->quad_bg || ctx->quad_bg_buf != ctx->quad_buf ||
            ctx->quad_bg_cap != ctx->quad_buf_cap) {
            WGPUBindGroupEntry entries[2];
            WGPUBindGroupDescriptor bgd;
            if (ctx->quad_bg) wgpuBindGroupRelease(ctx->quad_bg);
            memset(entries, 0, sizeof(entries));
            entries[0].binding = 0;
            entries[0].buffer = ctx->uniform_buf;
            entries[0].size = sizeof(WgpuUniforms);
            entries[1].binding = 1;
            entries[1].buffer = ctx->quad_buf;
            entries[1].size = ctx->quad_buf_cap;
            memset(&bgd, 0, sizeof(bgd));
            bgd.layout = ctx->quad_bgl;
            bgd.entryCount = 2;
            bgd.entries = entries;
            ctx->quad_bg = wgpuDeviceCreateBindGroup(ctx->device, &bgd);
            ctx->quad_bg_buf = ctx->quad_buf;
            ctx->quad_bg_cap = ctx->quad_buf_cap;
        }
        quad_bg = ctx->quad_bg;
    }

    if (ctx->glyphs_len > 0) {
        size_t bytes = ctx->glyphs_len * sizeof(WgpuGlyphInstance);
        if (npl_ui_gpu_ensure_buffer(ctx->device, &ctx->glyph_buf, &ctx->glyph_buf_cap,
                              bytes, WGPUBufferUsage_Storage,
                              "npl_ui_glyphs") != 0) {
            if (ctx->surface) {
                wgpuTextureViewRelease(target_view);
                wgpuTextureRelease(surf_tex.texture);
                wgpuDevicePoll(ctx->device, 1, NULL);
            }
            return -1;
        }
        wgpuQueueWriteBuffer(ctx->queue, ctx->glyph_buf, 0, ctx->glyphs, bytes);

        if (!ctx->glyph_bg || ctx->glyph_bg_buf != ctx->glyph_buf ||
            ctx->glyph_bg_cap != ctx->glyph_buf_cap ||
            ctx->glyph_bg_atlas_view != ctx->atlas_view) {
            WGPUBindGroupEntry entries[4];
            WGPUBindGroupDescriptor bgd;
            if (ctx->glyph_bg) wgpuBindGroupRelease(ctx->glyph_bg);
            memset(entries, 0, sizeof(entries));
            entries[0].binding = 0;
            entries[0].buffer = ctx->uniform_buf;
            entries[0].size = sizeof(WgpuUniforms);
            entries[1].binding = 1;
            entries[1].buffer = ctx->glyph_buf;
            entries[1].size = ctx->glyph_buf_cap;
            entries[2].binding = 2;
            entries[2].textureView = ctx->atlas_view;
            entries[3].binding = 3;
            entries[3].sampler = ctx->atlas_sampler;
            memset(&bgd, 0, sizeof(bgd));
            bgd.layout = ctx->glyph_bgl;
            bgd.entryCount = 4;
            bgd.entries = entries;
            ctx->glyph_bg = wgpuDeviceCreateBindGroup(ctx->device, &bgd);
            ctx->glyph_bg_buf = ctx->glyph_buf;
            ctx->glyph_bg_cap = ctx->glyph_buf_cap;
            ctx->glyph_bg_atlas_view = ctx->atlas_view;
        }
        glyph_bg = ctx->glyph_bg;
    }

    if (ctx->paths_len > 0) {
        size_t bytes = ctx->paths_len * sizeof(WgpuPathVertex);
        if (npl_ui_gpu_ensure_buffer(ctx->device, &ctx->path_buf, &ctx->path_buf_cap,
                              bytes, WGPUBufferUsage_Vertex,
                              "npl_ui_paths") != 0) {
            if (ctx->surface) {
                wgpuTextureViewRelease(target_view);
                wgpuTextureRelease(surf_tex.texture);
                wgpuDevicePoll(ctx->device, 1, NULL);
            }
            return -1;
        }
        wgpuQueueWriteBuffer(ctx->queue, ctx->path_buf, 0, ctx->paths, bytes);
        if (!ctx->path_bg) {
            WGPUBindGroupEntry entries[1];
            WGPUBindGroupDescriptor bgd;
            memset(entries, 0, sizeof(entries));
            entries[0].binding = 0;
            entries[0].buffer = ctx->uniform_buf;
            entries[0].size = sizeof(WgpuUniforms);
            memset(&bgd, 0, sizeof(bgd));
            bgd.layout = ctx->path_bgl;
            bgd.entryCount = 1;
            bgd.entries = entries;
            ctx->path_bg = wgpuDeviceCreateBindGroup(ctx->device, &bgd);
        }
        path_bg = ctx->path_bg;
    }

    use_glass = ctx->glasses_len > 0 || ctx->material_cmds_len > 0;
    if (use_glass) {
        if (npl_ui_gpu_glass_ensure(ctx, ctx->width, ctx->height) != 0) {
            if (ctx->surface) {
                wgpuTextureViewRelease(target_view);
                wgpuTextureRelease(surf_tex.texture);
            }
            return -1;
        }
        scene_view = ctx->scene_view;
    }

    enc = wgpuDeviceCreateCommandEncoder(ctx->device, NULL);
    memset(&color_att, 0, sizeof(color_att));
    color_att.view = use_glass ? scene_view : target_view;
    color_att.depthSlice = WGPU_DEPTH_SLICE_UNDEFINED;
    color_att.loadOp = WGPULoadOp_Clear;
    color_att.storeOp = WGPUStoreOp_Store;
    color_att.clearValue.r = clear_rgba[0];
    color_att.clearValue.g = clear_rgba[1];
    color_att.clearValue.b = clear_rgba[2];
    color_att.clearValue.a = clear_rgba[3];

    memset(&rp_desc, 0, sizeof(rp_desc));
    rp_desc.colorAttachmentCount = 1;
    rp_desc.colorAttachments = &color_att;

    {
        size_t split = (use_glass && ctx->glass_batch_split != (size_t)-1)
                           ? ctx->glass_batch_split
                           : ctx->batches_len;
        int phase;
        for (phase = 0; phase < 2; phase++) {
            size_t b_start = (phase == 0) ? 0 : split;
            size_t b_end = (phase == 0) ? split : ctx->batches_len;
            if (phase == 1) {
                if (!use_glass || split >= ctx->batches_len) break;
                color_att.view = target_view;
                color_att.loadOp = WGPULoadOp_Load;
            }
            pass = wgpuCommandEncoderBeginRenderPass(enc, &rp_desc);
            for (i = b_start; i < b_end; i++) {
                WgpuBatch b = ctx->batches[i];
                if (b.kind == 0 && quad_bg) {
                    wgpuRenderPassEncoderSetPipeline(pass, ctx->quad_pipeline);
                    wgpuRenderPassEncoderSetBindGroup(pass, 0, quad_bg, 0, NULL);
                    wgpuRenderPassEncoderDraw(pass, 6, b.count, 0, b.first);
                } else if (b.kind == 1 && glyph_bg) {
                    wgpuRenderPassEncoderSetPipeline(pass, ctx->glyph_pipeline);
                    wgpuRenderPassEncoderSetBindGroup(pass, 0, glyph_bg, 0, NULL);
                    wgpuRenderPassEncoderDraw(pass, 6, b.count, 0, b.first);
                } else if (b.kind == 2 && path_bg) {
                    wgpuRenderPassEncoderSetPipeline(pass, ctx->path_pipeline);
                    wgpuRenderPassEncoderSetBindGroup(pass, 0, path_bg, 0, NULL);
                    wgpuRenderPassEncoderSetVertexBuffer(pass, 0, ctx->path_buf, 0,
                                                         WGPU_WHOLE_SIZE);
                    wgpuRenderPassEncoderDraw(pass, b.count, 1, b.first, 0);
                } else if (b.kind == 3 && ctx->image_pipeline) {
                    WGPUBindGroup image_bg = NULL;
                    if (ensure_image_bind_group(ctx, b.id, &image_bg) == 0 && image_bg) {
                        wgpuRenderPassEncoderSetPipeline(pass, ctx->image_pipeline);
                        wgpuRenderPassEncoderSetBindGroup(pass, 0, image_bg, 0, NULL);
                        wgpuRenderPassEncoderDraw(pass, 6, b.count, 0, b.first);
                    }
                }
            }
            wgpuRenderPassEncoderEnd(pass);
            wgpuRenderPassEncoderRelease(pass);

            if (phase == 0 && use_glass) {
                if (npl_ui_gpu_glass_composite(ctx, enc, target_view, clear_rgba) != 0) {
                    wgpuCommandEncoderRelease(enc);
                    if (ctx->surface) {
                        wgpuTextureViewRelease(target_view);
                        wgpuTextureRelease(surf_tex.texture);
                    }
                    return -1;
                }
            }
        }
    }

    cmd_buf = wgpuCommandEncoderFinish(enc, NULL);
    wgpuCommandEncoderRelease(enc);
    wgpuQueueSubmit(ctx->queue, 1, &cmd_buf);
    wgpuCommandBufferRelease(cmd_buf);

    if (ctx->surface) {
        wgpuSurfacePresent(ctx->surface);
        wgpuTextureViewRelease(target_view);
        wgpuTextureRelease(surf_tex.texture);
        /* Reclaim GPU textures for images destroyed on the CPU side. */
        {
            static uint32_t reap_tick = 0;
            if ((++reap_tick & 31u) == 0u) {
                int32_t img_i;
                for (img_i = 1; img_i < NPL_UI_MAX_IMAGE_RESOURCES; img_i++) {
                    NplUiImageGpu *is = &ctx->images[img_i];
                    uint32_t cur_gen = 0;
                    if (is->view && (!npl_ui_image_get_gen(img_i, NULL, NULL, NULL, NULL, &cur_gen) ||
                                     cur_gen != is->gen)) {
                        if (is->bg) wgpuBindGroupRelease(is->bg);
                        if (is->view) wgpuTextureViewRelease(is->view);
                        if (is->tex) wgpuTextureRelease(is->tex);
                        memset(is, 0, sizeof(*is));
                    }
                }
            }
        }
        /* Drive wgpu-core deferred reclamation so DX12/Metal staging belts,
         * command allocators, and released bind groups do not accumulate.
         * Blocking poll every 8th frame guarantees completed GPU work is freed. */
        {
            static uint32_t poll_tick = 0;
            wgpuDevicePoll(ctx->device, ((++poll_tick & 7u) == 0u) ? 1 : 0, NULL);
        }
    } else {
        wgpuDevicePoll(ctx->device, 1, NULL);
    }

    return 0;
}

static int wgpu_readback_rgba(NplUiGpuContext *ctx, uint8_t *out_rgba,
                              size_t out_len)
{
    uint32_t unpadded_bpr;
    uint32_t padded_bpr;
    size_t buf_size;
    WGPUBufferDescriptor bd;
    WGPUBuffer staging;
    WGPUCommandEncoder enc;
    WGPUTexelCopyTextureInfo src;
    WGPUTexelCopyBufferInfo dst;
    WGPUExtent3D ext;
    WGPUCommandBuffer cmd;
    WGPUBufferMapCallbackInfo mcb;
    MapReqState mst;
    const uint8_t *mapped;
    uint32_t y;

    if (!ctx || !ctx->offscreen_tex || !out_rgba) return -1;
    unpadded_bpr = ctx->width * 4;
    if (out_len < (size_t)unpadded_bpr * ctx->height) return -1;
    padded_bpr = (unpadded_bpr + 255u) & ~255u;
    buf_size = (size_t)padded_bpr * ctx->height;

    memset(&bd, 0, sizeof(bd));
    bd.label = wgpu_str("npl_ui_readback");
    bd.size = buf_size;
    bd.usage = WGPUBufferUsage_CopyDst | WGPUBufferUsage_MapRead;
    staging = wgpuDeviceCreateBuffer(ctx->device, &bd);
    if (!staging) return -1;

    enc = wgpuDeviceCreateCommandEncoder(ctx->device, NULL);
    memset(&src, 0, sizeof(src));
    src.texture = ctx->offscreen_tex;
    memset(&dst, 0, sizeof(dst));
    dst.buffer = staging;
    dst.layout.bytesPerRow = padded_bpr;
    dst.layout.rowsPerImage = ctx->height;
    ext.width = ctx->width;
    ext.height = ctx->height;
    ext.depthOrArrayLayers = 1;
    wgpuCommandEncoderCopyTextureToBuffer(enc, &src, &dst, &ext);
    cmd = wgpuCommandEncoderFinish(enc, NULL);
    wgpuCommandEncoderRelease(enc);
    wgpuQueueSubmit(ctx->queue, 1, &cmd);
    wgpuCommandBufferRelease(cmd);

    memset(&mst, 0, sizeof(mst));
    memset(&mcb, 0, sizeof(mcb));
    mcb.mode = WGPUCallbackMode_AllowSpontaneous;
    mcb.callback = on_buffer_mapped;
    mcb.userdata1 = &mst;
    wgpuBufferMapAsync(staging, WGPUMapMode_Read, 0, buf_size, mcb);
    wgpuDevicePoll(ctx->device, 1, NULL);

    if (!mst.done || mst.status != WGPUMapAsyncStatus_Success) {
        wgpuBufferRelease(staging);
        return -1;
    }

    mapped = (const uint8_t *)wgpuBufferGetConstMappedRange(staging, 0, buf_size);
    if (!mapped) {
        wgpuBufferUnmap(staging);
        wgpuBufferRelease(staging);
        return -1;
    }

    for (y = 0; y < ctx->height; y++) {
        memcpy(out_rgba + (size_t)y * unpadded_bpr,
               mapped + (size_t)y * padded_bpr, unpadded_bpr);
    }

    wgpuBufferUnmap(staging);
    wgpuBufferRelease(staging);
    return (int)((size_t)unpadded_bpr * ctx->height);
}

static const NplUiGpuBackend g_wgpu_backend = {
    "wgpu-native",
    wgpu_create_surface_ctx,
    wgpu_create_headless_ctx,
    wgpu_destroy_ctx,
    wgpu_resize,
    wgpu_upload_atlas,
    wgpu_upload_atlas_rows,
    wgpu_submit_frame,
    wgpu_readback_rgba
};

const NplUiGpuBackend *npl_ui_gpu_wgpu_backend(void)
{
    return &g_wgpu_backend;
}
