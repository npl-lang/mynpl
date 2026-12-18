#if !defined(_WIN32) && !defined(_POSIX_C_SOURCE)
#define _POSIX_C_SOURCE 200809L
#endif
/*
 * ui_media.c — FFmpeg (libavcodec / libavformat / libswscale / libswresample)
 * media engine for NPL UI:
 *   1. Video stream encoder (RGBA frames -> MP4/H.264/MPEG4/WebM) for UI
 *      automation recording.
 *   2. Streaming network/local audio player (HTTP/HTTPS/file -> PCM ->
 *      ALSA / CoreAudio / WinMM / headless null sink) with live 16-band
 *      energy spectrum for music visualizers.
 *   3. In-memory image decoder (JPEG/PNG/WebP bytes -> tightly packed RGBA)
 *      for album artwork and network images.
 */
#include "ui_internal.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef NPL_UI_HAS_FFMPEG
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/avutil.h>
#include <libavutil/imgutils.h>
#include <libavutil/opt.h>
#include <libswresample/swresample.h>
#include <libswscale/swscale.h>

#if defined(_WIN32)
#include <windows.h>
#include <mmsystem.h>
#else
#include <pthread.h>
#include <time.h>
#include <unistd.h>
#endif

#if defined(__APPLE__)
#include <AudioToolbox/AudioToolbox.h>
#elif defined(NPL_UI_HAS_ALSA)
#include <alsa/asoundlib.h>
#endif

#define UI_MEDIA_MAX_ENCODERS 16
#define UI_MEDIA_MAX_PLAYERS  16
#define UI_MEDIA_SPECTRUM_BANDS 16

/* =========================================================================
 * 1. Video Stream Encoder (RGBA -> YUV420P -> libavcodec -> libavformat)
 * ========================================================================= */
typedef struct {
    int in_use;
    int width;
    int height;
    int fps;
    int64_t next_pts;
    AVFormatContext *fmt_ctx;
    AVStream *stream;
    AVCodecContext *codec_ctx;
    AVFrame *yuv_frame;
    AVPacket *pkt;
    struct SwsContext *sws_ctx;
} NplUiVideoEncoder;

static NplUiVideoEncoder g_encoders[UI_MEDIA_MAX_ENCODERS];

static int encoder_flush_packets(NplUiVideoEncoder *enc)
{
    int ret;
    while (1) {
        ret = avcodec_receive_packet(enc->codec_ctx, enc->pkt);
        if (ret == AVERROR(EAGAIN) || ret == AVERROR_EOF) {
            return 0;
        }
        if (ret < 0) return -1;
        av_packet_rescale_ts(enc->pkt, enc->codec_ctx->time_base,
                             enc->stream->time_base);
        enc->pkt->stream_index = enc->stream->index;
        ret = av_interleaved_write_frame(enc->fmt_ctx, enc->pkt);
        av_packet_unref(enc->pkt);
        if (ret < 0) return -1;
    }
}

static void encoder_cleanup(NplUiVideoEncoder *enc)
{
    if (enc->sws_ctx) sws_freeContext(enc->sws_ctx);
    if (enc->pkt) av_packet_free(&enc->pkt);
    if (enc->yuv_frame) av_frame_free(&enc->yuv_frame);
    if (enc->codec_ctx) avcodec_free_context(&enc->codec_ctx);
    if (enc->fmt_ctx) {
        if (!(enc->fmt_ctx->oformat->flags & AVFMT_NOFILE) && enc->fmt_ctx->pb) {
            avio_closep(&enc->fmt_ctx->pb);
        }
        avformat_free_context(enc->fmt_ctx);
    }
    memset(enc, 0, sizeof(*enc));
}

int32_t npl_ui_media_available(void)
{
    av_log_set_level(AV_LOG_ERROR);
    return 1;
}

int32_t npl_ui_video_encoder_open(const char *path, int32_t width,
                                  int32_t height, int32_t fps,
                                  int32_t bitrate)
{
    int slot = -1;
    int i;
    NplUiVideoEncoder *enc;
    const AVCodec *codec = NULL;
    enum AVCodecID try_ids[] = {
        AV_CODEC_ID_H264, AV_CODEC_ID_MPEG4, AV_CODEC_ID_VP8, AV_CODEC_ID_MJPEG
    };

    if (!path || width <= 0 || height <= 0 || fps <= 0) return -1;
    /* YUV420P requires even dimensions; clamp down if odd. */
    width &= ~1;
    height &= ~1;
    if (width < 2 || height < 2) return -1;
    if (bitrate <= 0) bitrate = 2500000;

    for (i = 0; i < UI_MEDIA_MAX_ENCODERS; i++) {
        if (!g_encoders[i].in_use) { slot = i; break; }
    }
    if (slot < 0) return -1;

    enc = &g_encoders[slot];
    memset(enc, 0, sizeof(*enc));
    enc->in_use = 1;
    enc->width = width;
    enc->height = height;
    enc->fps = fps;

    if (avformat_alloc_output_context2(&enc->fmt_ctx, NULL, NULL, path) < 0 ||
        !enc->fmt_ctx) {
        encoder_cleanup(enc);
        return -1;
    }

    if (enc->fmt_ctx->oformat && enc->fmt_ctx->oformat->video_codec != AV_CODEC_ID_NONE) {
        codec = avcodec_find_encoder(enc->fmt_ctx->oformat->video_codec);
    }
    for (i = 0; !codec && i < (int)(sizeof(try_ids) / sizeof(try_ids[0])); i++) {
        codec = avcodec_find_encoder(try_ids[i]);
    }
    if (!codec) {
        encoder_cleanup(enc);
        return -1;
    }

    enc->stream = avformat_new_stream(enc->fmt_ctx, NULL);
    if (!enc->stream) { encoder_cleanup(enc); return -1; }
    enc->stream->id = (int)(enc->fmt_ctx->nb_streams - 1);

    enc->codec_ctx = avcodec_alloc_context3(codec);
    if (!enc->codec_ctx) { encoder_cleanup(enc); return -1; }

    enc->codec_ctx->codec_id = codec->id;
    enc->codec_ctx->bit_rate = bitrate;
    enc->codec_ctx->width = width;
    enc->codec_ctx->height = height;
    enc->codec_ctx->time_base = (AVRational){1, fps};
    enc->codec_ctx->framerate = (AVRational){fps, 1};
    enc->stream->time_base = enc->codec_ctx->time_base;
    enc->codec_ctx->gop_size = fps > 0 ? fps : 30;
    enc->codec_ctx->max_b_frames = 0;
    enc->codec_ctx->pix_fmt = (codec->id == AV_CODEC_ID_MJPEG)
        ? AV_PIX_FMT_YUVJ420P : AV_PIX_FMT_YUV420P;

    if (enc->fmt_ctx->oformat->flags & AVFMT_GLOBALHEADER) {
        enc->codec_ctx->flags |= AV_CODEC_FLAG_GLOBAL_HEADER;
    }
    if (codec->id == AV_CODEC_ID_H264) {
        av_opt_set(enc->codec_ctx->priv_data, "preset", "fast", 0);
        av_opt_set(enc->codec_ctx->priv_data, "tune", "zerolatency", 0);
    }

    if (avcodec_open2(enc->codec_ctx, codec, NULL) < 0) {
        encoder_cleanup(enc);
        return -1;
    }
    if (avcodec_parameters_from_context(enc->stream->codecpar, enc->codec_ctx) < 0) {
        encoder_cleanup(enc);
        return -1;
    }

    enc->yuv_frame = av_frame_alloc();
    enc->pkt = av_packet_alloc();
    if (!enc->yuv_frame || !enc->pkt) { encoder_cleanup(enc); return -1; }

    enc->yuv_frame->format = enc->codec_ctx->pix_fmt;
    enc->yuv_frame->width = width;
    enc->yuv_frame->height = height;
    if (av_frame_get_buffer(enc->yuv_frame, 32) < 0) {
        encoder_cleanup(enc);
        return -1;
    }

    enc->sws_ctx = sws_getContext(
        width, height, AV_PIX_FMT_RGBA,
        width, height, enc->codec_ctx->pix_fmt,
        SWS_BILINEAR, NULL, NULL, NULL);
    if (!enc->sws_ctx) { encoder_cleanup(enc); return -1; }

    if (!(enc->fmt_ctx->oformat->flags & AVFMT_NOFILE)) {
        if (avio_open(&enc->fmt_ctx->pb, path, AVIO_FLAG_WRITE) < 0) {
            encoder_cleanup(enc);
            return -1;
        }
    }
    if (avformat_write_header(enc->fmt_ctx, NULL) < 0) {
        encoder_cleanup(enc);
        return -1;
    }
    return slot + 1;
}

int32_t npl_ui_video_encoder_write_frame(int32_t handle, const uint8_t *rgba,
                                         size_t rgba_len, int32_t stride)
{
    NplUiVideoEncoder *enc;
    const uint8_t *src_slices[1];
    int src_strides[1];

    if (handle <= 0 || handle > UI_MEDIA_MAX_ENCODERS || !rgba) return -1;
    enc = &g_encoders[handle - 1];
    if (!enc->in_use) return -1;
    if (stride <= 0) stride = enc->width * 4;
    {
        size_t row_bytes = (size_t)enc->width * 4u;
        size_t need = (enc->height > 0)
            ? (size_t)(enc->height - 1) * (size_t)stride + row_bytes
            : 0u;
        if (need > rgba_len) return -1;
    }

    if (av_frame_make_writable(enc->yuv_frame) < 0) return -1;
    src_slices[0] = rgba;
    src_strides[0] = stride;
    sws_scale(enc->sws_ctx, src_slices, src_strides, 0, enc->height,
              enc->yuv_frame->data, enc->yuv_frame->linesize);

    enc->yuv_frame->pts = enc->next_pts++;
    if (avcodec_send_frame(enc->codec_ctx, enc->yuv_frame) < 0) return -1;
    return encoder_flush_packets(enc);
}

int32_t npl_ui_video_encoder_close(int32_t handle)
{
    NplUiVideoEncoder *enc;
    int ret = 0;

    if (handle <= 0 || handle > UI_MEDIA_MAX_ENCODERS) return -1;
    enc = &g_encoders[handle - 1];
    if (!enc->in_use) return -1;

    if (avcodec_send_frame(enc->codec_ctx, NULL) >= 0) {
        if (encoder_flush_packets(enc) < 0) ret = -1;
    }
    if (av_write_trailer(enc->fmt_ctx) < 0) ret = -1;
    encoder_cleanup(enc);
    return ret;
}

/* =========================================================================
 * 2. Streaming Network / File Audio Player (libavformat + libavcodec + Swr)
 * ========================================================================= */
typedef struct {
    int in_use;
    char url[1024];
    int playing;
    int stop_req;
    int ended;
    int seek_pending;
    double seek_target;
    double position_sec;
    double duration_sec;
    float volume;
    float spectrum[UI_MEDIA_SPECTRUM_BANDS];
    NplUiEqState eq;
    float eq_gains[5];
    int eq_dirty;
#if defined(_WIN32)
    HANDLE thread;
    CRITICAL_SECTION lock;
#else
    pthread_t thread;
    pthread_mutex_t lock;
#endif
    int thread_started;
} NplUiAudioPlayer;

static NplUiAudioPlayer g_players[UI_MEDIA_MAX_PLAYERS];

static void player_lock(NplUiAudioPlayer *p)
{
#if defined(_WIN32)
    EnterCriticalSection(&p->lock);
#else
    pthread_mutex_lock(&p->lock);
#endif
}

static void player_unlock(NplUiAudioPlayer *p)
{
#if defined(_WIN32)
    LeaveCriticalSection(&p->lock);
#else
    pthread_mutex_unlock(&p->lock);
#endif
}

static int player_is_stopped(NplUiAudioPlayer *p)
{
    int v;
    player_lock(p);
    v = p->stop_req;
    player_unlock(p);
    return v;
}

static void player_get_flags(NplUiAudioPlayer *p, int *stop_req, int *playing, int *seek_pending)
{
    player_lock(p);
    if (stop_req) *stop_req = p->stop_req;
    if (playing) *playing = p->playing;
    if (seek_pending) *seek_pending = p->seek_pending;
    player_unlock(p);
}

static int player_take_seek(NplUiAudioPlayer *p, double *target)
{
    int pending;
    player_lock(p);
    pending = p->seek_pending;
    if (pending) {
        *target = p->seek_target;
        p->seek_pending = 0;
        p->ended = 0;
    }
    player_unlock(p);
    return pending;
}

static void player_mark_ended(NplUiAudioPlayer *p)
{
    player_lock(p);
    p->ended = 1;
    p->playing = 0;
    player_unlock(p);
}

static float player_get_volume(NplUiAudioPlayer *p)
{
    float v;
    player_lock(p);
    v = p->volume;
    player_unlock(p);
    return v;
}

static void player_sleep_ms(int ms)
{
#if defined(_WIN32)
    Sleep((DWORD)ms);
#else
    struct timespec ts;
    ts.tv_sec = ms / 1000;
    ts.tv_nsec = (long)(ms % 1000) * 1000000L;
    nanosleep(&ts, NULL);
#endif
}

static void update_spectrum_from_pcm(NplUiAudioPlayer *p, const int16_t *pcm,
                                     int frames)
{
    int b;
    int chunk;
    if (frames < UI_MEDIA_SPECTRUM_BANDS) return;
    chunk = frames / UI_MEDIA_SPECTRUM_BANDS;
    if (chunk < 1) chunk = 1;
    player_lock(p);
    for (b = 0; b < UI_MEDIA_SPECTRUM_BANDS; b++) {
        double sum = 0.0;
        int start = b * chunk;
        int end = start + chunk;
        int k;
        if (end > frames) end = frames;
        for (k = start; k < end; k++) {
            float l = (float)pcm[k * 2] / 32768.0f;
            float r = (float)pcm[k * 2 + 1] / 32768.0f;
            float m = 0.5f * (l + r);
            sum += (double)(m * m);
        }
        float rms = (float)sqrt(sum / (double)(end - start));
        float boosted = fminf(1.0f, rms * 3.2f);
        p->spectrum[b] = p->spectrum[b] * 0.65f + boosted * 0.35f;
    }
    player_unlock(p);
}

#if defined(__APPLE__)
#define UI_AQ_NUM_BUFFERS 4
#define UI_AQ_BUF_BYTES   16384

typedef struct {
    AudioQueueRef queue;
    AudioQueueBufferRef bufs[UI_AQ_NUM_BUFFERS];
    int free_stack[UI_AQ_NUM_BUFFERS];
    int free_count;
    pthread_mutex_t mtx;
    pthread_cond_t cv;
    int started;
} MacAudioQueueSink;

static void mac_aq_callback(void *user_data, AudioQueueRef aq, AudioQueueBufferRef buf)
{
    MacAudioQueueSink *sink = (MacAudioQueueSink *)user_data;
    int i;
    (void)aq;
    pthread_mutex_lock(&sink->mtx);
    for (i = 0; i < UI_AQ_NUM_BUFFERS; i++) {
        if (sink->bufs[i] == buf && sink->free_count < UI_AQ_NUM_BUFFERS) {
            sink->free_stack[sink->free_count++] = i;
            break;
        }
    }
    pthread_cond_signal(&sink->cv);
    pthread_mutex_unlock(&sink->mtx);
}

static int mac_aq_open(MacAudioQueueSink *sink, int sample_rate)
{
    AudioStreamBasicDescription desc;
    int i;
    memset(sink, 0, sizeof(*sink));
    pthread_mutex_init(&sink->mtx, NULL);
    pthread_cond_init(&sink->cv, NULL);

    memset(&desc, 0, sizeof(desc));
    desc.mSampleRate = (Float64)sample_rate;
    desc.mFormatID = kAudioFormatLinearPCM;
    desc.mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked;
    desc.mBitsPerChannel = 16;
    desc.mChannelsPerFrame = 2;
    desc.mBytesPerFrame = 4;
    desc.mFramesPerPacket = 1;
    desc.mBytesPerPacket = 4;

    if (AudioQueueNewOutput(&desc, mac_aq_callback, sink, NULL, NULL, 0, &sink->queue) != noErr) {
        pthread_cond_destroy(&sink->cv);
        pthread_mutex_destroy(&sink->mtx);
        return -1;
    }
    for (i = 0; i < UI_AQ_NUM_BUFFERS; i++) {
        if (AudioQueueAllocateBuffer(sink->queue, UI_AQ_BUF_BYTES, &sink->bufs[i]) != noErr) {
            AudioQueueDispose(sink->queue, 1);
            sink->queue = NULL;
            pthread_cond_destroy(&sink->cv);
            pthread_mutex_destroy(&sink->mtx);
            return -1;
        }
        sink->free_stack[i] = i;
    }
    sink->free_count = UI_AQ_NUM_BUFFERS;
    if (AudioQueueStart(sink->queue, NULL) != noErr) {
        AudioQueueDispose(sink->queue, 1);
        sink->queue = NULL;
        pthread_cond_destroy(&sink->cv);
        pthread_mutex_destroy(&sink->mtx);
        return -1;
    }
    sink->started = 1;
    return 0;
}

static void mac_aq_write(MacAudioQueueSink *sink, const int16_t *pcm,
                         int frames, NplUiAudioPlayer *player)
{
    const uint8_t *src = (const uint8_t *)pcm;
    size_t remaining = (size_t)frames * 4u;
    if (!sink->queue) return;
    while (remaining > 0 && !player_is_stopped(player)) {
        int idx = -1;
        pthread_mutex_lock(&sink->mtx);
        while (sink->free_count == 0 && !player_is_stopped(player)) {
            struct timespec ts;
            clock_gettime(CLOCK_REALTIME, &ts);
            ts.tv_nsec += 20000000L;
            if (ts.tv_nsec >= 1000000000L) {
                ts.tv_sec += 1;
                ts.tv_nsec -= 1000000000L;
            }
            pthread_cond_timedwait(&sink->cv, &sink->mtx, &ts);
        }
        if (player_is_stopped(player)) {
            pthread_mutex_unlock(&sink->mtx);
            break;
        }
        idx = sink->free_stack[--sink->free_count];
        pthread_mutex_unlock(&sink->mtx);

        size_t chunk = remaining > UI_AQ_BUF_BYTES ? UI_AQ_BUF_BYTES : remaining;
        memcpy(sink->bufs[idx]->mAudioData, src, chunk);
        sink->bufs[idx]->mAudioDataByteSize = (UInt32)chunk;
        AudioQueueEnqueueBuffer(sink->queue, sink->bufs[idx], 0, NULL);
        src += chunk;
        remaining -= chunk;
    }
}

static void mac_aq_close(MacAudioQueueSink *sink)
{
    if (sink->queue) {
        AudioQueueStop(sink->queue, 1);
        AudioQueueDispose(sink->queue, 1);
        sink->queue = NULL;
    }
    if (sink->started) {
        pthread_cond_destroy(&sink->cv);
        pthread_mutex_destroy(&sink->mtx);
        sink->started = 0;
    }
}
#elif defined(_WIN32)
#define UI_WINMM_NUM_BUFFERS 4
#define UI_WINMM_BUF_BYTES   16384

typedef struct {
    HWAVEOUT hwo;
    HANDLE event;
    WAVEHDR hdrs[UI_WINMM_NUM_BUFFERS];
    uint8_t *bufs[UI_WINMM_NUM_BUFFERS];
    int started;
} WinMmAudioSink;

static int winmm_open(WinMmAudioSink *sink, int sample_rate)
{
    WAVEFORMATEX wfx;
    int i;
    memset(sink, 0, sizeof(*sink));
    sink->event = CreateEventW(NULL, FALSE, FALSE, NULL);
    if (!sink->event) return -1;

    memset(&wfx, 0, sizeof(wfx));
    wfx.wFormatTag = WAVE_FORMAT_PCM;
    wfx.nChannels = 2;
    wfx.nSamplesPerSec = (DWORD)sample_rate;
    wfx.wBitsPerSample = 16;
    wfx.nBlockAlign = (WORD)(wfx.nChannels * (wfx.wBitsPerSample / 8));
    wfx.nAvgBytesPerSec = wfx.nSamplesPerSec * wfx.nBlockAlign;

    if (waveOutOpen(&sink->hwo, WAVE_MAPPER, &wfx,
                    (DWORD_PTR)sink->event, 0, CALLBACK_EVENT) != MMSYSERR_NOERROR) {
        CloseHandle(sink->event);
        sink->event = NULL;
        return -1;
    }
    for (i = 0; i < UI_WINMM_NUM_BUFFERS; i++) {
        sink->bufs[i] = (uint8_t *)malloc(UI_WINMM_BUF_BYTES);
        if (!sink->bufs[i]) {
            int j;
            waveOutClose(sink->hwo);
            for (j = 0; j < i; j++) free(sink->bufs[j]);
            CloseHandle(sink->event);
            memset(sink, 0, sizeof(*sink));
            return -1;
        }
        memset(&sink->hdrs[i], 0, sizeof(WAVEHDR));
        sink->hdrs[i].lpData = (LPSTR)sink->bufs[i];
        sink->hdrs[i].dwBufferLength = UI_WINMM_BUF_BYTES;
        sink->hdrs[i].dwFlags = WHDR_DONE;
    }
    sink->started = 1;
    return 0;
}

static void winmm_write(WinMmAudioSink *sink, const int16_t *pcm,
                        int frames, NplUiAudioPlayer *p)
{
    const uint8_t *src = (const uint8_t *)pcm;
    size_t remaining = (size_t)frames * 4u;
    if (!sink->started || !sink->hwo) return;

    while (remaining > 0 && !player_is_stopped(p)) {
        int slot = -1;
        int i;
        while (slot < 0 && !player_is_stopped(p)) {
            for (i = 0; i < UI_WINMM_NUM_BUFFERS; i++) {
                if (sink->hdrs[i].dwFlags & WHDR_DONE) {
                    slot = i;
                    break;
                }
            }
            if (slot < 0) {
                WaitForSingleObject(sink->event, 50);
            }
        }
        if (slot < 0) break;
        if (sink->hdrs[slot].dwFlags & WHDR_PREPARED) {
            waveOutUnprepareHeader(sink->hwo, &sink->hdrs[slot], sizeof(WAVEHDR));
        }
        {
            size_t chunk = remaining > UI_WINMM_BUF_BYTES ? UI_WINMM_BUF_BYTES : remaining;
            memcpy(sink->bufs[slot], src, chunk);
            memset(&sink->hdrs[slot], 0, sizeof(WAVEHDR));
            sink->hdrs[slot].lpData = (LPSTR)sink->bufs[slot];
            sink->hdrs[slot].dwBufferLength = (DWORD)chunk;
            if (waveOutPrepareHeader(sink->hwo, &sink->hdrs[slot], sizeof(WAVEHDR)) == MMSYSERR_NOERROR) {
                if (waveOutWrite(sink->hwo, &sink->hdrs[slot], sizeof(WAVEHDR)) != MMSYSERR_NOERROR) {
                    waveOutUnprepareHeader(sink->hwo, &sink->hdrs[slot], sizeof(WAVEHDR));
                    sink->hdrs[slot].dwFlags = WHDR_DONE;
                }
            } else {
                sink->hdrs[slot].dwFlags = WHDR_DONE;
            }
            src += chunk;
            remaining -= chunk;
        }
    }
}

static void winmm_close(WinMmAudioSink *sink)
{
    int i, retries;
    if (!sink->started) return;
    if (sink->hwo) {
        waveOutReset(sink->hwo);
        for (i = 0; i < UI_WINMM_NUM_BUFFERS; i++) {
            if (sink->hdrs[i].dwFlags & WHDR_PREPARED) {
                for (retries = 0; retries < 20; retries++) {
                    if (waveOutUnprepareHeader(sink->hwo, &sink->hdrs[i],
                                               sizeof(WAVEHDR)) != WAVERR_STILLPLAYING) {
                        break;
                    }
                    Sleep(5);
                }
            }
            free(sink->bufs[i]);
            sink->bufs[i] = NULL;
        }
        waveOutClose(sink->hwo);
        sink->hwo = NULL;
    }
    if (sink->event) {
        CloseHandle(sink->event);
        sink->event = NULL;
    }
    sink->started = 0;
}
#endif

static void audio_apply_eq_and_volume(NplUiAudioPlayer *p, int16_t *pcm_buf,
                                      int converted, int out_rate)
{
    float vol = player_get_volume(p);
    int s;
    player_lock(p);
    if (p->eq.sample_rate != (float)out_rate) {
        npl_ui_aeq_init(&p->eq, (float)out_rate);
        npl_ui_aeq_set_gains(&p->eq, p->eq_gains);
        p->eq_dirty = 0;
    } else if (p->eq_dirty) {
        npl_ui_aeq_set_gains(&p->eq, p->eq_gains);
        p->eq_dirty = 0;
    }
    npl_ui_aeq_process_s16(&p->eq, pcm_buf, converted);
    player_unlock(p);
    if (vol < 0.999f) {
        for (s = 0; s < converted * 2; s++) {
            float v = (float)pcm_buf[s] * vol;
            if (v > 32767.0f) v = 32767.0f;
            if (v < -32768.0f) v = -32768.0f;
            pcm_buf[s] = (int16_t)v;
        }
    }
}

static int audio_interrupt_cb(void *opaque)
{
    NplUiAudioPlayer *p = (NplUiAudioPlayer *)opaque;
    return p && player_is_stopped(p) ? 1 : 0;
}

#if defined(_WIN32)
static DWORD WINAPI audio_player_thread(LPVOID arg)
#else
static void *audio_player_thread(void *arg)
#endif
{
    NplUiAudioPlayer *p = (NplUiAudioPlayer *)arg;
    AVFormatContext *fmt = NULL;
    AVCodecContext *dec = NULL;
    const AVCodec *codec = NULL;
    SwrContext *swr = NULL;
    AVPacket *pkt = NULL;
    AVFrame *frame = NULL;
    AVDictionary *opts = NULL;
    int stream_idx = -1;
    int out_rate = 44100;
    int16_t *pcm_buf = NULL;
    int pcm_cap = 0;
#if defined(__APPLE__)
    MacAudioQueueSink mac_aq;
    int mac_aq_ok = 0;
    memset(&mac_aq, 0, sizeof(mac_aq));
#elif defined(_WIN32)
    WinMmAudioSink winmm_sink;
    int winmm_ok = 0;
    memset(&winmm_sink, 0, sizeof(winmm_sink));
#elif defined(NPL_UI_HAS_ALSA) && !defined(_WIN32)
    snd_pcm_t *alsa_pcm = NULL;
#endif

    if (strncmp(p->url, "http://", 7) == 0 || strncmp(p->url, "https://", 8) == 0) {
        av_dict_set(&opts, "user_agent",
                    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36", 0);
        av_dict_set(&opts, "headers",
                    "Referer: https://music.163.com/\r\nX-Real-IP: 118.88.80.80\r\n", 0);
        av_dict_set(&opts, "rw_timeout", "15000000", 0);
        av_dict_set(&opts, "reconnect", "1", 0);
        av_dict_set(&opts, "reconnect_at_eof", "1", 0);
        av_dict_set(&opts, "reconnect_streamed", "1", 0);
        av_dict_set(&opts, "reconnect_on_network_error", "1", 0);
        av_dict_set(&opts, "reconnect_on_http_error", "4xx,5xx", 0);
        av_dict_set(&opts, "reconnect_delay_max", "5", 0);
        av_dict_set(&opts, "multiple_requests", "1", 0);
        av_dict_set(&opts, "protocol_whitelist", "http,https,tcp,tls,crypto", 0);
    }

    fmt = avformat_alloc_context();
    if (!fmt) {
        av_dict_free(&opts);
        player_mark_ended(p);
        goto cleanup;
    }
    fmt->interrupt_callback.callback = audio_interrupt_cb;
    fmt->interrupt_callback.opaque = p;

    if (avformat_open_input(&fmt, p->url, NULL, &opts) < 0) {
        av_dict_free(&opts);
        fmt = NULL;
        player_mark_ended(p);
        goto cleanup;
    }
    av_dict_free(&opts);

    /* Reject HTML error pages misdetected as mp3 (probe_score <= 1). */
    if (fmt->probe_score <= 1 || avformat_find_stream_info(fmt, NULL) < 0) {
        player_mark_ended(p);
        goto cleanup;
    }

    stream_idx = av_find_best_stream(fmt, AVMEDIA_TYPE_AUDIO, -1, -1, &codec, 0);
    if (stream_idx < 0 || !codec) {
        player_mark_ended(p);
        goto cleanup;
    }

    if (fmt->duration > 0) {
        player_lock(p);
        p->duration_sec = (double)fmt->duration / (double)AV_TIME_BASE;
        player_unlock(p);
    } else if (fmt->streams[stream_idx]->duration > 0) {
        player_lock(p);
        p->duration_sec = (double)fmt->streams[stream_idx]->duration *
                          av_q2d(fmt->streams[stream_idx]->time_base);
        player_unlock(p);
    }

    dec = avcodec_alloc_context3(codec);
    if (!dec ||
        avcodec_parameters_to_context(dec, fmt->streams[stream_idx]->codecpar) < 0 ||
        avcodec_open2(dec, codec, NULL) < 0) {
        player_mark_ended(p);
        goto cleanup;
    }
    if (dec->sample_rate <= 0) dec->sample_rate = out_rate;

#if LIBAVUTIL_VERSION_INT >= AV_VERSION_INT(57, 28, 100)
    {
        AVChannelLayout out_layout = AV_CHANNEL_LAYOUT_STEREO;
        AVChannelLayout in_layout = dec->ch_layout;
        if (in_layout.nb_channels <= 0) {
            av_channel_layout_default(&in_layout, 2);
        }
        if (swr_alloc_set_opts2(&swr, &out_layout, AV_SAMPLE_FMT_S16, out_rate,
                                &in_layout, dec->sample_fmt, dec->sample_rate,
                                0, NULL) < 0 ||
            swr_init(swr) < 0) {
            player_mark_ended(p);
            goto cleanup;
        }
    }
#else
    {
        int64_t in_ch = dec->channel_layout
            ? (int64_t)dec->channel_layout
            : av_get_default_channel_layout(dec->channels > 0 ? dec->channels : 2);
        swr = swr_alloc_set_opts(NULL, AV_CH_LAYOUT_STEREO, AV_SAMPLE_FMT_S16,
                                 out_rate, in_ch, dec->sample_fmt,
                                 dec->sample_rate, 0, NULL);
        if (!swr || swr_init(swr) < 0) {
            player_mark_ended(p);
            goto cleanup;
        }
    }
#endif

#if defined(__APPLE__)
    mac_aq_ok = (mac_aq_open(&mac_aq, out_rate) == 0);
#elif defined(_WIN32)
    winmm_ok = (winmm_open(&winmm_sink, out_rate) == 0);
#elif defined(NPL_UI_HAS_ALSA) && !defined(_WIN32)
    if (snd_pcm_open(&alsa_pcm, "default", SND_PCM_STREAM_PLAYBACK, 0) == 0) {
        if (snd_pcm_set_params(alsa_pcm, SND_PCM_FORMAT_S16_LE,
                               SND_PCM_ACCESS_RW_INTERLEAVED,
                               2, (unsigned int)out_rate, 1, 80000) < 0) {
            snd_pcm_close(alsa_pcm);
            alsa_pcm = NULL;
        }
    } else {
        alsa_pcm = NULL;
    }
#endif

    pkt = av_packet_alloc();
    frame = av_frame_alloc();
    if (!pkt || !frame) { player_mark_ended(p); goto cleanup; }

    while (!player_is_stopped(p)) {
        double seek_target = 0.0;
        int stop_flag = 0, play_flag = 0, seek_flag = 0;
        if (player_take_seek(p, &seek_target)) {
            int64_t ts = (int64_t)(seek_target * (double)AV_TIME_BASE);
            av_seek_frame(fmt, -1, ts, AVSEEK_FLAG_ANY);
            avcodec_flush_buffers(dec);
            player_lock(p);
            p->position_sec = seek_target;
            player_unlock(p);
        }
        player_get_flags(p, &stop_flag, &play_flag, &seek_flag);
        if (!play_flag) {
#if defined(__APPLE__)
            if (mac_aq_ok && mac_aq.queue) AudioQueuePause(mac_aq.queue);
#elif defined(_WIN32)
            if (winmm_ok && winmm_sink.hwo) waveOutPause(winmm_sink.hwo);
#endif
            while (!stop_flag && !play_flag && !seek_flag) {
                player_sleep_ms(15);
                player_get_flags(p, &stop_flag, &play_flag, &seek_flag);
            }
#if defined(__APPLE__)
            if (mac_aq_ok && mac_aq.queue && play_flag && !stop_flag) {
                AudioQueueStart(mac_aq.queue, NULL);
            }
#elif defined(_WIN32)
            if (winmm_ok && winmm_sink.hwo && play_flag && !stop_flag) {
                waveOutRestart(winmm_sink.hwo);
            }
#endif
            continue;
        }
        int r = av_read_frame(fmt, pkt);
        if (r < 0) {
            if (r == AVERROR_EOF) {
                /* Flush remaining buffered frames from decoder before marking ended. */
                avcodec_send_packet(dec, NULL);
                while (!player_is_stopped(p) && avcodec_receive_frame(dec, frame) == 0) {
                    int out_samples = (int)av_rescale_rnd(
                        swr_get_delay(swr, dec->sample_rate) + frame->nb_samples,
                        out_rate, dec->sample_rate, AV_ROUND_UP);
                    if (out_samples > pcm_cap) {
                        int16_t *nb = (int16_t *)realloc(
                            pcm_buf, (size_t)out_samples * 2u * sizeof(int16_t));
                        if (!nb) break;
                        pcm_buf = nb;
                        pcm_cap = out_samples;
                    }
                    {
                        uint8_t *out_ptr[1] = { (uint8_t *)pcm_buf };
                        int converted = swr_convert(swr, out_ptr, out_samples,
                                                    (const uint8_t **)frame->extended_data,
                                                    frame->nb_samples);
                        if (converted > 0) {
                            audio_apply_eq_and_volume(p, pcm_buf, converted, out_rate);
                            update_spectrum_from_pcm(p, pcm_buf, converted);
#if defined(__APPLE__)
                            if (mac_aq_ok) mac_aq_write(&mac_aq, pcm_buf, converted, p);
#elif defined(_WIN32)
                            if (winmm_ok) winmm_write(&winmm_sink, pcm_buf, converted, p);
#elif defined(NPL_UI_HAS_ALSA) && !defined(_WIN32)
                            if (alsa_pcm) snd_pcm_writei(alsa_pcm, pcm_buf, (snd_pcm_uframes_t)converted);
#endif
                        }
                    }
                }
                player_mark_ended(p);
                player_sleep_ms(20);
                continue;
            }
            if (r == AVERROR(EAGAIN)) {
                player_sleep_ms(5);
                continue;
            }
            /* Non-EOF stream error: mark ended so UI does not stay stuck playing. */
            player_mark_ended(p);
            break;
        }
        if (pkt->stream_index != stream_idx) {
            av_packet_unref(pkt);
            continue;
        }
        if (avcodec_send_packet(dec, pkt) == 0) {
            while (!player_is_stopped(p) && avcodec_receive_frame(dec, frame) == 0) {
                int out_samples = (int)av_rescale_rnd(
                    swr_get_delay(swr, dec->sample_rate) + frame->nb_samples,
                    out_rate, dec->sample_rate, AV_ROUND_UP);
                if (out_samples > pcm_cap) {
                    int16_t *nb = (int16_t *)realloc(
                        pcm_buf, (size_t)out_samples * 2u * sizeof(int16_t));
                    if (!nb) break;
                    pcm_buf = nb;
                    pcm_cap = out_samples;
                }
                uint8_t *out_ptr[1] = { (uint8_t *)pcm_buf };
                int converted = swr_convert(swr, out_ptr, out_samples,
                                            (const uint8_t **)frame->extended_data,
                                            frame->nb_samples);
                if (converted > 0) {
                    audio_apply_eq_and_volume(p, pcm_buf, converted, out_rate);
                    update_spectrum_from_pcm(p, pcm_buf, converted);
                    player_lock(p);
                    if (frame->pts != AV_NOPTS_VALUE) {
                        p->position_sec = (double)frame->pts *
                                          av_q2d(fmt->streams[stream_idx]->time_base);
                    } else {
                        p->position_sec += (double)converted / (double)out_rate;
                    }
                    player_unlock(p);
#if defined(__APPLE__)
                    if (mac_aq_ok) {
                        mac_aq_write(&mac_aq, pcm_buf, converted, p);
                    } else {
                        int ms = (int)((double)converted * 1000.0 / (double)out_rate);
                        if (ms > 0) player_sleep_ms(ms);
                    }
#elif defined(_WIN32)
                    if (winmm_ok) {
                        winmm_write(&winmm_sink, pcm_buf, converted, p);
                    } else {
                        int ms = (int)((double)converted * 1000.0 / (double)out_rate);
                        if (ms > 0) player_sleep_ms(ms);
                    }
#elif defined(NPL_UI_HAS_ALSA) && !defined(_WIN32)
                    if (alsa_pcm) {
                        snd_pcm_sframes_t written = snd_pcm_writei(
                            alsa_pcm, pcm_buf, (snd_pcm_uframes_t)converted);
                        if (written < 0) {
                            snd_pcm_recover(alsa_pcm, (int)written, 1);
                        }
                    } else {
                        int ms = (int)((double)converted * 1000.0 / (double)out_rate);
                        if (ms > 0) player_sleep_ms(ms);
                    }
#else
                    {
                        int ms = (int)((double)converted * 1000.0 / (double)out_rate);
                        if (ms > 0) player_sleep_ms(ms);
                    }
#endif
                }
            }
        }
        av_packet_unref(pkt);
    }

cleanup:
#if defined(__APPLE__)
    if (mac_aq_ok) mac_aq_close(&mac_aq);
#elif defined(_WIN32)
    if (winmm_ok) winmm_close(&winmm_sink);
#elif defined(NPL_UI_HAS_ALSA) && !defined(_WIN32)
    if (alsa_pcm) snd_pcm_close(alsa_pcm);
#endif
    free(pcm_buf);
    if (frame) av_frame_free(&frame);
    if (pkt) av_packet_free(&pkt);
    if (swr) swr_free(&swr);
    if (dec) avcodec_free_context(&dec);
    if (fmt) avformat_close_input(&fmt);
#if defined(_WIN32)
    return 0;
#else
    return NULL;
#endif
}

int32_t npl_ui_audio_open(const char *url)
{
    int slot = -1;
    int i;
    NplUiAudioPlayer *p;

    if (!url || url[0] == '\0') return -1;
    for (i = 0; i < UI_MEDIA_MAX_PLAYERS; i++) {
        if (!g_players[i].in_use) { slot = i; break; }
    }
    if (slot < 0) return -1;

    p = &g_players[slot];
    memset(p, 0, sizeof(*p));
    p->in_use = 1;
    strncpy(p->url, url, sizeof(p->url) - 1);
    p->volume = 0.85f;
    p->playing = 1;

#if defined(_WIN32)
    InitializeCriticalSection(&p->lock);
    p->thread = CreateThread(NULL, 0, audio_player_thread, p, 0, NULL);
    p->thread_started = (p->thread != NULL);
#else
    pthread_mutex_init(&p->lock, NULL);
    p->thread_started = (pthread_create(&p->thread, NULL, audio_player_thread, p) == 0);
#endif
    if (!p->thread_started) {
#if defined(_WIN32)
        DeleteCriticalSection(&p->lock);
#else
        pthread_mutex_destroy(&p->lock);
#endif
        p->in_use = 0;
        return -1;
    }
    return slot + 1;
}

int32_t npl_ui_audio_play(int32_t handle)
{
    NplUiAudioPlayer *p;
    if (handle <= 0 || handle > UI_MEDIA_MAX_PLAYERS) return -1;
    p = &g_players[handle - 1];
    if (!p->in_use) return -1;
    player_lock(p);
    p->playing = 1;
    player_unlock(p);
    return 0;
}

int32_t npl_ui_audio_pause(int32_t handle)
{
    NplUiAudioPlayer *p;
    if (handle <= 0 || handle > UI_MEDIA_MAX_PLAYERS) return -1;
    p = &g_players[handle - 1];
    if (!p->in_use) return -1;
    player_lock(p);
    p->playing = 0;
    player_unlock(p);
    return 0;
}

int32_t npl_ui_audio_seek(int32_t handle, double seconds)
{
    NplUiAudioPlayer *p;
    if (handle <= 0 || handle > UI_MEDIA_MAX_PLAYERS) return -1;
    p = &g_players[handle - 1];
    if (!p->in_use) return -1;
    if (seconds < 0.0) seconds = 0.0;
    player_lock(p);
    p->seek_target = seconds;
    p->seek_pending = 1;
    player_unlock(p);
    return 0;
}

int32_t npl_ui_audio_set_volume(int32_t handle, float vol)
{
    NplUiAudioPlayer *p;
    if (handle <= 0 || handle > UI_MEDIA_MAX_PLAYERS) return -1;
    p = &g_players[handle - 1];
    if (!p->in_use) return -1;
    if (vol < 0.0f) vol = 0.0f;
    if (vol > 1.0f) vol = 1.0f;
    player_lock(p);
    p->volume = vol;
    player_unlock(p);
    return 0;
}

int32_t npl_ui_audio_set_eq(int32_t handle, float b0, float b1, float b2, float b3, float b4)
{
    NplUiAudioPlayer *p;
    if (handle <= 0 || handle > UI_MEDIA_MAX_PLAYERS) return -1;
    p = &g_players[handle - 1];
    if (!p->in_use) return -1;
    player_lock(p);
    p->eq_gains[0] = b0;
    p->eq_gains[1] = b1;
    p->eq_gains[2] = b2;
    p->eq_gains[3] = b3;
    p->eq_gains[4] = b4;
    p->eq_dirty = 1;
    player_unlock(p);
    return 0;
}

int32_t npl_ui_audio_close(int32_t handle)
{
    NplUiAudioPlayer *p;
    if (handle <= 0 || handle > UI_MEDIA_MAX_PLAYERS) return -1;
    p = &g_players[handle - 1];
    if (!p->in_use) return -1;
    player_lock(p);
    p->stop_req = 1;
    p->playing = 0;
    player_unlock(p);
    if (p->thread_started) {
#if defined(_WIN32)
        WaitForSingleObject(p->thread, INFINITE);
        CloseHandle(p->thread);
        DeleteCriticalSection(&p->lock);
#else
        pthread_join(p->thread, NULL);
        pthread_mutex_destroy(&p->lock);
#endif
    }
    memset(p, 0, sizeof(*p));
    return 0;
}

/* Pack audio status into caller bytevector (92 bytes):
 *   offset  0: playing (i32)
 *   offset  4: ended (i32)
 *   offset  8: position_sec (f32)
 *   offset 12: duration_sec (f32)
 *   offset 16: volume (f32)
 *   offset 20..84: 16 spectrum floats (f32[16]) */
int32_t npl_ui_audio_status(int32_t handle, uint8_t *out, size_t out_len)
{
    NplUiAudioPlayer *p;
    int32_t playing, ended;
    float pos, dur, vol;

    if (handle <= 0 || handle > UI_MEDIA_MAX_PLAYERS || !out || out_len < 84) {
        return -1;
    }
    p = &g_players[handle - 1];
    if (!p->in_use) return -1;

    player_lock(p);
    playing = p->playing ? 1 : 0;
    ended = p->ended ? 1 : 0;
    pos = (float)p->position_sec;
    dur = (float)p->duration_sec;
    vol = p->volume;
    memcpy(out + 20, p->spectrum, sizeof(p->spectrum));
    player_unlock(p);

    memcpy(out + 0, &playing, 4);
    memcpy(out + 4, &ended, 4);
    memcpy(out + 8, &pos, 4);
    memcpy(out + 12, &dur, 4);
    memcpy(out + 16, &vol, 4);
    return 0;
}

/* =========================================================================
 * 3. In-Memory Image Decoder (JPEG / PNG / WebP -> RGBA via libavformat)
 * ========================================================================= */
typedef struct {
    const uint8_t *data;
    size_t size;
    size_t pos;
} MemIoBuf;

static int mem_io_read(void *opaque, uint8_t *buf, int buf_size)
{
    MemIoBuf *m = (MemIoBuf *)opaque;
    size_t rem = m->size - m->pos;
    if (rem == 0) return AVERROR_EOF;
    if ((size_t)buf_size > rem) buf_size = (int)rem;
    memcpy(buf, m->data + m->pos, (size_t)buf_size);
    m->pos += (size_t)buf_size;
    return buf_size;
}

static int64_t mem_io_seek(void *opaque, int64_t offset, int whence)
{
    MemIoBuf *m = (MemIoBuf *)opaque;
    int64_t next = 0;
    if (whence == AVSEEK_SIZE) return (int64_t)m->size;
    if (whence == SEEK_SET) next = offset;
    else if (whence == SEEK_CUR) next = (int64_t)m->pos + offset;
    else if (whence == SEEK_END) next = (int64_t)m->size + offset;
    else return -1;
    if (next < 0 || (size_t)next > m->size) return -1;
    m->pos = (size_t)next;
    return next;
}

/* Decode compressed image bytes into a registered persistent GPU image ID.
 * Scales to target_w x target_h if > 0; returns image_id (>0) or -1. */
int32_t npl_ui_media_decode_image(const uint8_t *data, size_t len,
                                  int32_t target_w, int32_t target_h)
{
    MemIoBuf io = { data, len, 0 };
    uint8_t *avio_buf = NULL;
    AVIOContext *avio = NULL;
    AVFormatContext *fmt = NULL;
    AVCodecContext *dec = NULL;
    const AVCodec *codec = NULL;
    AVPacket *pkt = NULL;
    AVFrame *frame = NULL;
    struct SwsContext *sws = NULL;
    uint8_t *rgba = NULL;
    int stream_idx = -1;
    int32_t img_id = -1;

    if (!data || len == 0) return -1;
    avio_buf = (uint8_t *)av_malloc(4096);
    if (!avio_buf) return -1;
    avio = avio_alloc_context(avio_buf, 4096, 0, &io, mem_io_read, NULL, mem_io_seek);
    if (!avio) { av_free(avio_buf); return -1; }

    fmt = avformat_alloc_context();
    if (!fmt) { avio_context_free(&avio); return -1; }
    fmt->pb = avio;
    fmt->flags |= AVFMT_FLAG_CUSTOM_IO;

    if (avformat_open_input(&fmt, NULL, NULL, NULL) < 0) {
        goto done;
    }
    if (avformat_find_stream_info(fmt, NULL) < 0) goto done;
    stream_idx = av_find_best_stream(fmt, AVMEDIA_TYPE_VIDEO, -1, -1, &codec, 0);
    if (stream_idx < 0 || !codec) goto done;

    dec = avcodec_alloc_context3(codec);
    if (!dec ||
        avcodec_parameters_to_context(dec, fmt->streams[stream_idx]->codecpar) < 0 ||
        avcodec_open2(dec, codec, NULL) < 0) {
        goto done;
    }

    pkt = av_packet_alloc();
    frame = av_frame_alloc();
    if (!pkt || !frame) goto done;

    while (av_read_frame(fmt, pkt) >= 0) {
        if (pkt->stream_index == stream_idx) {
            if (avcodec_send_packet(dec, pkt) == 0 &&
                avcodec_receive_frame(dec, frame) == 0) {
                int dw = target_w > 0 ? target_w : frame->width;
                int dh = target_h > 0 ? target_h : frame->height;
                size_t rgba_len = (size_t)dw * (size_t)dh * 4u;
                enum AVPixelFormat src_fmt = (enum AVPixelFormat)frame->format;
                int src_full_range = (frame->color_range == AVCOL_RANGE_JPEG);
                switch (src_fmt) {
                    case AV_PIX_FMT_YUVJ420P: src_fmt = AV_PIX_FMT_YUV420P; src_full_range = 1; break;
                    case AV_PIX_FMT_YUVJ422P: src_fmt = AV_PIX_FMT_YUV422P; src_full_range = 1; break;
                    case AV_PIX_FMT_YUVJ444P: src_fmt = AV_PIX_FMT_YUV444P; src_full_range = 1; break;
                    case AV_PIX_FMT_YUVJ440P: src_fmt = AV_PIX_FMT_YUV440P; src_full_range = 1; break;
                    default: break;
                }
                rgba = (uint8_t *)malloc(rgba_len);
                sws = sws_getContext(frame->width, frame->height,
                                     src_fmt,
                                     dw, dh, AV_PIX_FMT_RGBA,
                                     SWS_BILINEAR, NULL, NULL, NULL);
                if (sws && src_full_range) {
                    int *inv_table = NULL, *table = NULL;
                    int src_range = 0, dst_range = 0, brightness = 0, contrast = 0, saturation = 0;
                    if (sws_getColorspaceDetails(sws, &inv_table, &src_range,
                                                 &table, &dst_range,
                                                 &brightness, &contrast, &saturation) >= 0) {
                        sws_setColorspaceDetails(sws, inv_table, 1, table, dst_range,
                                                 brightness, contrast, saturation);
                    }
                }
                if (rgba && sws) {
                    uint8_t *dst[1] = { rgba };
                    int dst_stride[1] = { dw * 4 };
                    sws_scale(sws, (const uint8_t *const *)frame->data,
                              frame->linesize, 0, frame->height, dst, dst_stride);
                    img_id = npl_ui_image_create((uint32_t)dw, (uint32_t)dh,
                                                 rgba, rgba_len);
                }
                av_packet_unref(pkt);
                break;
            }
        }
        av_packet_unref(pkt);
    }

done:
    free(rgba);
    if (sws) sws_freeContext(sws);
    if (frame) av_frame_free(&frame);
    if (pkt) av_packet_free(&pkt);
    if (dec) avcodec_free_context(&dec);
    if (fmt) {
        if (fmt->pb) {
            av_freep(&fmt->pb->buffer);
            avio_context_free(&fmt->pb);
        }
        avformat_close_input(&fmt);
    } else if (avio) {
        av_freep(&avio->buffer);
        avio_context_free(&avio);
    }
    return img_id;
}

#else /* !NPL_UI_HAS_FFMPEG */

int32_t npl_ui_media_available(void) { return 0; }
int32_t npl_ui_video_encoder_open(const char *p, int32_t w, int32_t h, int32_t fps, int32_t br)
{ (void)p; (void)w; (void)h; (void)fps; (void)br; return -1; }
int32_t npl_ui_video_encoder_write_frame(int32_t h, const uint8_t *r, size_t l, int32_t s)
{ (void)h; (void)r; (void)l; (void)s; return -1; }
int32_t npl_ui_video_encoder_close(int32_t h) { (void)h; return -1; }
int32_t npl_ui_audio_open(const char *u) { (void)u; return -1; }
int32_t npl_ui_audio_play(int32_t h) { (void)h; return -1; }
int32_t npl_ui_audio_pause(int32_t h) { (void)h; return -1; }
int32_t npl_ui_audio_seek(int32_t h, double s) { (void)h; (void)s; return -1; }
int32_t npl_ui_audio_set_volume(int32_t h, float v) { (void)h; (void)v; return -1; }
int32_t npl_ui_audio_set_eq(int32_t h, float b0, float b1, float b2, float b3, float b4)
{ (void)h; (void)b0; (void)b1; (void)b2; (void)b3; (void)b4; return -1; }
int32_t npl_ui_audio_close(int32_t h) { (void)h; return -1; }
int32_t npl_ui_audio_status(int32_t h, uint8_t *o, size_t l) { (void)h; (void)o; (void)l; return -1; }
int32_t npl_ui_media_decode_image(const uint8_t *d, size_t l, int32_t w, int32_t h)
{ (void)d; (void)l; (void)w; (void)h; return -1; }

#endif /* NPL_UI_HAS_FFMPEG */
