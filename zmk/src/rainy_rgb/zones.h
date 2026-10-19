/*
 * Copyright (c) 2026 Wobkey Crush 80 Port
 * SPDX-License-Identifier: Apache-2.0
 *
 * Crush 80 3-Zone LED management:
 * Zone 1: Per-key switches (LEDs 0..91)
 * Zone 2: Side lightbars   (LEDs 92..103)
 * Zone 3: Logo badge       (LEDs 104..108)
 */

#ifndef RAINY_RGB_ZONES_H
#define RAINY_RGB_ZONES_H

#include <stdint.h>
#include <stdbool.h>
#include "color.h"
#include "engine.h"

#ifdef __cplusplus
extern "C" {
#endif

/* Zone compositing & activity check */
bool rrgb_zones_any_on(void);
void rrgb_zones_render(struct rrgb *px, uint32_t tick, bool main_keys_on);

/* Persistence helpers */
void rrgb_zones_get_persist(struct rrgb_persist *out);
void rrgb_zones_set_persist(const struct rrgb_persist *in);

#ifdef __cplusplus
}
#endif

#endif /* RAINY_RGB_ZONES_H */
