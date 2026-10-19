/*
 * Copyright (c) 2026 Wobkey Crush 80 Port
 * SPDX-License-Identifier: Apache-2.0
 *
 * Crush 80 3-Zone LED management:
 * Zone 1: Per-key switches (LEDs 0..91)
 * Zone 2: Side lightbars   (LEDs 92..103)
 * Zone 3: Logo badge       (LEDs 104..108)
 */

#include "zones.h"
#include "effects.h"
#include "led_map.h"
#include "color.h"

#if __has_include(<board_profile.h>)
#include <board_profile.h>
#elif __has_include("board_profile.h")
#include "board_profile.h"
#endif

#if defined(__ZEPHYR__)
#include <zephyr/logging/log.h>
LOG_MODULE_DECLARE(rainy_rgb, CONFIG_RAINY_RGB_LOG_LEVEL);
#else
#define LOG_INF(...) do {} while (0)
#define LOG_WRN(...) do {} while (0)
#endif

/* Fallbacks for zone boundaries if not provided by board_profile.h */
#ifndef ZONE_KEYS_COUNT
#define ZONE_KEYS_COUNT  92
#endif
#ifndef SIDE_LED_FIRST
#define SIDE_LED_FIRST   92
#define SIDE_LED_LAST    103
#endif
#ifndef LOGO_LED_FIRST
#define LOGO_LED_FIRST   104
#define LOGO_LED_LAST    108
#endif

static const struct rrgb color_palette[] = {
    {255, 255, 255}, /* 0: White */
    {0,   255, 255}, /* 1: Cyan */
    {0,   120, 255}, /* 2: Blue */
    {200, 0,   255}, /* 3: Purple */
    {255, 30,  30},  /* 4: Red */
    {255, 120, 0},   /* 5: Orange */
    {255, 220, 0},   /* 6: Yellow */
    {0,   255, 50},  /* 7: Green */
};
#define COLOR_PALETTE_SIZE (sizeof(color_palette) / sizeof(color_palette[0]))

/* Zone 2 & 3 State */
static bool side_on = true;
static uint8_t side_mode = 0;       /* 0: sync, 1: static, 2: breath, 3: rainbow */
static uint8_t side_color_idx = 0;

static bool logo_on = true;
static uint8_t logo_mode = 0;       /* 0: sync, 1: static, 2: breath */
static uint8_t logo_color_idx = 0;

/* External engine hooks (weak defaults when engine.c is not linked in tests) */
#ifndef __weak
#define __weak __attribute__((weak))
#endif

__weak bool rrgb_host_mode_escape(void) { return false; }
__weak void rrgb_state_changed(void) {}

static void render_logo(struct rrgb *px, uint32_t tick) {
    if (logo_mode == 0) {
        /* Mode 0: Sync with main effect (already rendered in px[104..108]) */
        return;
    }
    struct rrgb col = color_palette[logo_color_idx % COLOR_PALETTE_SIZE];
    if (logo_mode == 2) {
        /* Mode 2: Breathing pulse */
        uint8_t breath = sin8((uint8_t)(tick * 3));
        col.r = scale8(col.r, breath);
        col.g = scale8(col.g, breath);
        col.b = scale8(col.b, breath);
    }
    for (uint16_t i = LOGO_LED_FIRST; i <= LOGO_LED_LAST && i < RRGB_N; i++) {
        px[i] = col;
    }
}

static void render_side(struct rrgb *px, uint32_t tick) {
    if (side_mode == 0) {
        /* Mode 0: Sync with main effect (already rendered in px[92..103]) */
        return;
    }
    if (side_mode == 3) {
        /* Mode 3: Rainbow wave flowing down both side lightbars */
        for (int k = 0; k < 6; k++) {
            uint8_t h = (uint8_t)(tick * 3 + k * 25);
            struct rrgb w = hsv2rgb(h, 255, 255);
            if (SIDE_LED_FIRST + k < RRGB_N) {
                px[SIDE_LED_FIRST + k] = w;
            }
            if (SIDE_LED_FIRST + 6 + k < RRGB_N) {
                px[SIDE_LED_FIRST + 6 + k] = w;
            }
        }
        return;
    }
    struct rrgb col = color_palette[side_color_idx % COLOR_PALETTE_SIZE];
    if (side_mode == 2) {
        /* Mode 2: Breathing pulse */
        uint8_t breath = sin8((uint8_t)(tick * 3));
        col.r = scale8(col.r, breath);
        col.g = scale8(col.g, breath);
        col.b = scale8(col.b, breath);
    }
    for (uint16_t i = SIDE_LED_FIRST; i <= SIDE_LED_LAST && i < RRGB_N; i++) {
        px[i] = col;
    }
}

bool rrgb_zones_any_on(void) {
    return side_on || logo_on;
}

void rrgb_zones_render(struct rrgb *px, uint32_t tick, bool main_keys_on) {
    /* If keys/backlight RGB is toggled off, blank the keys (0..91) */
    if (!main_keys_on) {
        for (uint16_t i = 0; i < ZONE_KEYS_COUNT; i++) {
            px[i] = (struct rrgb){0, 0, 0};
        }
    }

    /* Zone 2: Side lightbars */
    if (!side_on) {
        for (uint16_t i = SIDE_LED_FIRST; i <= SIDE_LED_LAST && i < RRGB_N; i++) {
            px[i] = (struct rrgb){0, 0, 0};
        }
    } else {
        render_side(px, tick);
    }

    /* Zone 3: Logo badge */
    if (!logo_on) {
        for (uint16_t i = LOGO_LED_FIRST; i <= LOGO_LED_LAST && i < RRGB_N; i++) {
            px[i] = (struct rrgb){0, 0, 0};
        }
    } else {
        render_logo(px, tick);
    }
}

/* Zone 2: Side lightbars public API */
void rrgb_toggle_side(void) {
    if (rrgb_host_mode_escape()) { return; }
    side_on = !side_on;
    LOG_INF("side lightbars %s", side_on ? "on" : "off");
    rrgb_state_changed();
}

bool rrgb_side_is_on(void) {
    return side_on;
}

void rrgb_side_mode_step(void) {
    if (rrgb_host_mode_escape()) { return; }
    side_mode = (side_mode + 1) % 4;
    side_on = true;
    LOG_INF("side mode %d", side_mode);
    rrgb_state_changed();
}

void rrgb_side_color_step(void) {
    if (rrgb_host_mode_escape()) { return; }
    side_color_idx = (side_color_idx + 1) % COLOR_PALETTE_SIZE;
    if (side_mode == 0) {
        side_mode = 1;
    }
    side_on = true;
    LOG_INF("side color %d", side_color_idx);
    rrgb_state_changed();
}

/* Zone 3: Logo badge public API */
void rrgb_toggle_logo(void) {
    if (rrgb_host_mode_escape()) { return; }
    logo_on = !logo_on;
    LOG_INF("logo %s", logo_on ? "on" : "off");
    rrgb_state_changed();
}

bool rrgb_logo_is_on(void) {
    return logo_on;
}

void rrgb_logo_mode_step(void) {
    if (rrgb_host_mode_escape()) { return; }
    logo_mode = (logo_mode + 1) % 3;
    logo_on = true;
    LOG_INF("logo mode %d", logo_mode);
    rrgb_state_changed();
}

void rrgb_logo_color_step(void) {
    if (rrgb_host_mode_escape()) { return; }
    logo_color_idx = (logo_color_idx + 1) % COLOR_PALETTE_SIZE;
    if (logo_mode == 0) {
        logo_mode = 1;
    }
    logo_on = true;
    LOG_INF("logo color %d", logo_color_idx);
    rrgb_state_changed();
}

/* Persistence serialization helpers */
void rrgb_zones_get_persist(struct rrgb_persist *out) {
    out->side_on = side_on;
    out->side_mode = side_mode;
    out->side_color_idx = side_color_idx;
    out->logo_on = logo_on;
    out->logo_mode = logo_mode;
    out->logo_color_idx = logo_color_idx;
}

void rrgb_zones_set_persist(const struct rrgb_persist *in) {
    side_on = in->side_on;
    side_mode = (in->side_mode < 4) ? in->side_mode : 0;
    side_color_idx = (in->side_color_idx < COLOR_PALETTE_SIZE) ? in->side_color_idx : 0;
    logo_on = in->logo_on;
    logo_mode = (in->logo_mode < 3) ? in->logo_mode : 0;
    logo_color_idx = (in->logo_color_idx < COLOR_PALETTE_SIZE) ? in->logo_color_idx : 0;
}
