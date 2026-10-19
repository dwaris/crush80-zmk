/*
 * Copyright (c) 2026 Wobkey Crush 80 Port
 * SPDX-License-Identifier: Apache-2.0
 */

#include "../zones.h"
#include "../led_map.h"
#include <board_profile.h>
#include "test.h"
#include <string.h>

static bool s_host_escape_ret = false;
static int s_state_changed_count = 0;

bool rrgb_host_mode_escape(void) {
    return s_host_escape_ret;
}

void rrgb_state_changed(void) {
    s_state_changed_count++;
}

static void test_zones_state_and_stepping(void) {
    s_state_changed_count = 0;
    CHECK(rrgb_zones_any_on() == true);
    CHECK(rrgb_side_is_on() == true);
    CHECK(rrgb_logo_is_on() == true);

    /* Toggle side */
    rrgb_toggle_side();
    CHECK(rrgb_side_is_on() == false);
    CHECK(s_state_changed_count == 1);
    CHECK(rrgb_zones_any_on() == true); /* logo is still on */

    /* Toggle logo */
    rrgb_toggle_logo();
    CHECK(rrgb_logo_is_on() == false);
    CHECK(s_state_changed_count == 2);
    CHECK(rrgb_zones_any_on() == false); /* both off */

    /* Mode step side turns it back on */
    rrgb_side_mode_step();
    CHECK(rrgb_side_is_on() == true);
    CHECK(s_state_changed_count == 3);

    /* Color step side */
    rrgb_side_color_step();
    CHECK(s_state_changed_count == 4);

    /* Logo mode and color steps */
    rrgb_logo_mode_step();
    CHECK(rrgb_logo_is_on() == true);
    CHECK(s_state_changed_count == 5);
    rrgb_logo_color_step();
    CHECK(s_state_changed_count == 6);
}

static void test_zones_rendering(void) {
    struct rrgb px[109];
    for (int i = 0; i < 109; i++) {
        px[i] = (struct rrgb){200, 200, 200};
    }

    /* Test with main keys off */
    rrgb_zones_render(px, 0, false);
    for (int i = 0; i < ZONE_KEYS_COUNT; i++) {
        CHECK(px[i].r == 0 && px[i].g == 0 && px[i].b == 0);
    }

    /* Turn side off and verify side LEDs blanked */
    rrgb_toggle_side();
    CHECK(rrgb_side_is_on() == false);
    rrgb_zones_render(px, 0, true);
    for (int i = SIDE_LED_FIRST; i <= SIDE_LED_LAST; i++) {
        CHECK(px[i].r == 0 && px[i].g == 0 && px[i].b == 0);
    }

    /* Turn logo off and verify logo LEDs blanked */
    rrgb_toggle_logo();
    CHECK(rrgb_logo_is_on() == false);
    rrgb_zones_render(px, 0, true);
    for (int i = LOGO_LED_FIRST; i <= LOGO_LED_LAST; i++) {
        CHECK(px[i].r == 0 && px[i].g == 0 && px[i].b == 0);
    }
}

static void test_zones_persistence(void) {
    struct rrgb_persist p;
    memset(&p, 0, sizeof(p));
    rrgb_zones_get_persist(&p);

    /* Modify and restore */
    p.side_on = true;
    p.side_mode = 3; /* Rainbow */
    p.side_color_idx = 2;
    p.logo_on = true;
    p.logo_mode = 2; /* Breath */
    p.logo_color_idx = 4;
    rrgb_zones_set_persist(&p);

    CHECK(rrgb_side_is_on() == true);
    CHECK(rrgb_logo_is_on() == true);

    struct rrgb_persist p2;
    memset(&p2, 0, sizeof(p2));
    rrgb_zones_get_persist(&p2);
    CHECK(p2.side_on == true);
    CHECK(p2.side_mode == 3);
    CHECK(p2.side_color_idx == 2);
    CHECK(p2.logo_on == true);
    CHECK(p2.logo_mode == 2);
    CHECK(p2.logo_color_idx == 4);
}

int main(void) {
    test_zones_state_and_stepping();
    test_zones_rendering();
    test_zones_persistence();
    printf("zones: all tests passed\n");
    return 0;
}
