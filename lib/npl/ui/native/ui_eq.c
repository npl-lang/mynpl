/*
 * ui_eq.c — Real-time 5-band stereo biquad Equalizer for PCM S16LE audio.
 *
 * Bands:
 *   0:  60 Hz  (Low Shelf)
 *   1: 230 Hz  (Peaking, Q=1.1)
 *   2: 910 Hz  (Peaking, Q=1.1)
 *   3: 3600 Hz (Peaking, Q=1.1)
 *   4: 14000 Hz (High Shelf)
 *
 * Each band gain is in dB [-12.0, +12.0]. When all bands are near 0 dB,
 * processing is bypassed with zero CPU overhead.
 */

#include "ui_internal.h"

#include <math.h>
#include <string.h>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

static const float EQ_FREQS[5] = { 60.0f, 230.0f, 910.0f, 3600.0f, 14000.0f };

static void biquad_calc_band(NplUiEqBand *b, int idx, float gain_db, float fs)
{
    double A, w0, cw, sw, alpha, b0, b1, b2, a0, a1, a2;
    if (fs < 8000.0f) fs = 44100.0f;
    if (gain_db > 12.0f) gain_db = 12.0f;
    if (gain_db < -12.0f) gain_db = -12.0f;
    b->gain_db = gain_db;

    if (fabsf(gain_db) < 0.05f) {
        b->b0 = 1.0f; b->b1 = 0.0f; b->b2 = 0.0f;
        b->a1 = 0.0f; b->a2 = 0.0f;
        return;
    }

    A = pow(10.0, (double)gain_db / 40.0);
    w0 = 2.0 * M_PI * (double)EQ_FREQS[idx] / (double)fs;
    cw = cos(w0);
    sw = sin(w0);

    if (idx == 0) {
        /* Low Shelf (S = 1.0) */
        double beta = sqrt(2.0 * A) * sw;
        b0 = A * ((A + 1.0) - (A - 1.0) * cw + beta);
        b1 = 2.0 * A * ((A - 1.0) - (A + 1.0) * cw);
        b2 = A * ((A + 1.0) - (A - 1.0) * cw - beta);
        a0 = (A + 1.0) + (A - 1.0) * cw + beta;
        a1 = -2.0 * ((A - 1.0) + (A + 1.0) * cw);
        a2 = (A + 1.0) + (A - 1.0) * cw - beta;
    } else if (idx == 4) {
        /* High Shelf (S = 1.0) */
        double beta = sqrt(2.0 * A) * sw;
        b0 = A * ((A + 1.0) + (A - 1.0) * cw + beta);
        b1 = -2.0 * A * ((A - 1.0) + (A + 1.0) * cw);
        b2 = A * ((A + 1.0) + (A - 1.0) * cw - beta);
        a0 = (A + 1.0) - (A - 1.0) * cw + beta;
        a1 = 2.0 * ((A - 1.0) - (A + 1.0) * cw);
        a2 = (A + 1.0) - (A - 1.0) * cw - beta;
    } else {
        /* Peaking EQ (Q = 1.1) */
        alpha = sw / (2.0 * 1.1);
        b0 = 1.0 + alpha * A;
        b1 = -2.0 * cw;
        b2 = 1.0 - alpha * A;
        a0 = 1.0 + alpha / A;
        a1 = -2.0 * cw;
        a2 = 1.0 - alpha / A;
    }

    b->b0 = (float)(b0 / a0);
    b->b1 = (float)(b1 / a0);
    b->b2 = (float)(b2 / a0);
    b->a1 = (float)(a1 / a0);
    b->a2 = (float)(a2 / a0);
}

void npl_ui_aeq_init(NplUiEqState *eq, float sample_rate)
{
    int i;
    memset(eq, 0, sizeof(*eq));
    eq->sample_rate = sample_rate > 0.0f ? sample_rate : 44100.0f;
    for (i = 0; i < 5; i++) {
        biquad_calc_band(&eq->bands[i], i, 0.0f, eq->sample_rate);
    }
    eq->active = 0;
}

void npl_ui_aeq_set_gains(NplUiEqState *eq, const float gains_db[5])
{
    int i, any = 0;
    for (i = 0; i < 5; i++) {
        biquad_calc_band(&eq->bands[i], i, gains_db[i], eq->sample_rate);
        if (fabsf(eq->bands[i].gain_db) >= 0.05f) any = 1;
    }
    eq->active = any;
}

void npl_ui_aeq_process_s16(NplUiEqState *eq, int16_t *pcm, int frames)
{
    int i, b;
    if (!eq || !eq->active || !pcm || frames <= 0) return;

    for (i = 0; i < frames; i++) {
        float l = (float)pcm[i * 2 + 0] * (1.0f / 32768.0f);
        float r = (float)pcm[i * 2 + 1] * (1.0f / 32768.0f);

        for (b = 0; b < 5; b++) {
            NplUiEqBand *bd = &eq->bands[b];
            if (fabsf(bd->gain_db) < 0.05f) continue;

            float yl = bd->b0 * l + bd->z1[0];
            bd->z1[0] = bd->b1 * l - bd->a1 * yl + bd->z2[0];
            bd->z2[0] = bd->b2 * l - bd->a2 * yl;
            l = yl;

            float yr = bd->b0 * r + bd->z1[1];
            bd->z1[1] = bd->b1 * r - bd->a1 * yr + bd->z2[1];
            bd->z2[1] = bd->b2 * r - bd->a2 * yr;
            r = yr;
        }

        /* Soft-clip headroom protection */
        if (l > 0.999f) l = 0.999f; else if (l < -0.999f) l = -0.999f;
        if (r > 0.999f) r = 0.999f; else if (r < -0.999f) r = -0.999f;
        pcm[i * 2 + 0] = (int16_t)(l * 32767.0f);
        pcm[i * 2 + 1] = (int16_t)(r * 32767.0f);
    }
}
