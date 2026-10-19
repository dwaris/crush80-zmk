#ifndef RAINY_RGB_LED_MAP_H
#define RAINY_RGB_LED_MAP_H
#include <stdint.h>
#include "effects.h"

#define SIDE_LED_FIRST   92   /* Side lightbars: 92..103 (6 left, 6 right) */
#define SIDE_LED_LAST    103
#define LOGO_LED_FIRST   104  /* Logo LEDs: 104..108 (5 LEDs) */
#define LOGO_LED_LAST    108

/* LED index -> normalized physical XY (uint8, uniform scale, origin top-left).
 * Points at the calibrated led_positions table (no longer NULL since Phase 2). */
extern const struct led_xy *rrgb_led_xy;

/* Physical XY of the key at the given keymap position — the origin for
 * keypress-driven spatial effects (ripple). Returns NULL if out of range. */
const struct led_xy *rrgb_xy_for_position(uint32_t position);

/* keymap position -> LED index, or -1 if out of range. */
int rrgb_led_for_position(uint32_t position);

#endif
