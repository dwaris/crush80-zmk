/*
 * Copyright (c) 2026 Wobkey Crush 80 Port
 * SPDX-License-Identifier: Apache-2.0
 *
 * Crush 80 hardware & layout profile.
 * Isolates board-specific dimensions, matrix assignments, and LED zone indices
 * from shared firmware code to keep upstream syncs zero-conflict.
 */

#ifndef CRUSH80_BOARD_PROFILE_H
#define CRUSH80_BOARD_PROFILE_H

#include <stdint.h>
#include <stdbool.h>

/* --- Keymap & Layout (88-key ANSI TKL) --- */
#define CRUSH80_KEY_COUNT       88
#define OS_KEY_COUNT_MAX        CRUSH80_KEY_COUNT

/* --- Functional Overlay Key Positions --- */
/* CapsLock switch position (Row 3, Col 2 = 51) */
#define CAPS_POS                51
/* Number row fuel gauge start: '1' key (positions 18..27 = '1'..'0') */
#define BAT_SEG_FIRST           18
/* BLE status positions */
#define BLE_POS_SLOT0           18  /* '1' key */
#define BLE_POS_OUTPUT          34  /* 'Q' key */
#define BLE_POS_NUMROW          18  /* Number row start */
#define BLE_POS_ENTER           63  /* Enter key on ANSI */

/* --- 3-Zone LED Mapping (109 WS2812 LEDs) --- */
#ifndef RRGB_N
#define RRGB_N                  109
#endif

#define ZONE_KEYS_COUNT         92
#define ZONE_KEYS_FIRST         0
#define ZONE_KEYS_LAST          91

#define ZONE_SIDE_COUNT         12
#define SIDE_LED_FIRST          92
#define SIDE_LED_LAST           103

#define ZONE_LOGO_COUNT         5
#define LOGO_LED_FIRST          104
#define LOGO_LED_LAST           108

#endif /* CRUSH80_BOARD_PROFILE_H */
