#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "app_config.h"
#include "heartbeat.h"
#include "hw_platform.h"
#include "ring_buffer.h"
#include "sensor_stub.h"

extern uint32_t g_fake_tick_ms;
extern uint32_t g_fake_wdt_feeds;
extern bool     g_fake_pins[HW_PIN_COUNT];
extern int      g_fake_adc_mv;
extern uint8_t  g_fake_tx_buf[128];
extern size_t   g_fake_tx_len;

void fake_bsp_reset(void);
void fake_tick_advance(uint32_t delta_ms);

static int g_pass = 0;
static int g_fail = 0;

#define EXPECT_EQ(actual, expected) do { \
    if ((actual) != (expected)) { \
        fprintf(stderr, "FAIL %s:%d: got %lld, expected %lld\n", \
                __FILE__, __LINE__, (long long)(actual), (long long)(expected)); \
        g_fail++; \
    } else { \
        g_pass++; \
    } \
} while (0)

#define EXPECT_BYTES(actual, expected, n) do { \
    if (memcmp((actual), (expected), (n)) != 0) { \
        fprintf(stderr, "FAIL %s:%d: byte mismatch (%zu bytes)\n", \
                __FILE__, __LINE__, (size_t)(n)); \
        g_fail++; \
    } else { \
        g_pass++; \
    } \
} while (0)

static void test_ring_buffer_fifo_and_bounds(void) {
    uint8_t storage[4];
    ring_buffer_t rb;
    uint8_t out = 0u;

    EXPECT_EQ(ring_buffer_init(&rb, storage, 3u), false); /* Not power of 2 */
    EXPECT_EQ(ring_buffer_init(&rb, storage, 4u), true);
    EXPECT_EQ(ring_buffer_count(&rb), 0u);
    EXPECT_EQ(ring_buffer_pop(&rb, &out), false);

    EXPECT_EQ(ring_buffer_push(&rb, 0x11u), true);
    EXPECT_EQ(ring_buffer_push(&rb, 0x22u), true);
    EXPECT_EQ(ring_buffer_push(&rb, 0x33u), true);
    EXPECT_EQ(ring_buffer_push(&rb, 0x44u), false); /* Full (capacity - 1) */
    EXPECT_EQ(ring_buffer_count(&rb), 3u);

    EXPECT_EQ(ring_buffer_pop(&rb, &out), true);
    EXPECT_EQ(out, 0x11u);
    EXPECT_EQ(ring_buffer_pop(&rb, &out), true);
    EXPECT_EQ(out, 0x22u);
    EXPECT_EQ(ring_buffer_count(&rb), 1u);
}

static void test_sensor_driver_scales_and_rejects_bad_adc(void) {
    fake_bsp_reset();
    uint16_t mv = 0u;

    sensor_power_set(true);
    EXPECT_EQ(g_fake_pins[HW_PIN_SENSOR_EN], true);

    g_fake_adc_mv = 1850;
    EXPECT_EQ(sensor_read_battery_mv(&mv), true);
    EXPECT_EQ(mv, 3700u);

    g_fake_adc_mv = 0; /* ADC read error */
    EXPECT_EQ(sensor_read_battery_mv(&mv), false);
    EXPECT_EQ(sensor_read_battery_mv(NULL), false);
}

static void test_heartbeat_service_period_and_frame(void) {
    fake_bsp_reset();
    g_fake_adc_mv = 1850; /* -> 3700 mV = 0x0E74 */

    heartbeat_ctx_t ctx;
    heartbeat_init(&ctx);
    EXPECT_EQ(g_fake_pins[HW_PIN_STATUS_LED], false);

    fake_tick_advance(APP_HEARTBEAT_PERIOD_MS - 1u);
    EXPECT_EQ(heartbeat_step(&ctx), 0);
    EXPECT_EQ(g_fake_wdt_feeds, 1u);
    EXPECT_EQ(g_fake_tx_len, 0u);

    fake_tick_advance(1u);
    EXPECT_EQ(heartbeat_step(&ctx), 6);
    EXPECT_EQ(g_fake_wdt_feeds, 2u);
    EXPECT_EQ(g_fake_pins[HW_PIN_STATUS_LED], true);
    EXPECT_EQ(g_fake_tx_len, 6u);
    EXPECT_BYTES(g_fake_tx_buf, "\xAA\x55\x00\x00\x74\x0E", 6);
}

int main(void) {
    test_ring_buffer_fifo_and_bounds();
    test_sensor_driver_scales_and_rejects_bad_adc();
    test_heartbeat_service_period_and_frame();

    printf("PASS %d / %d\n", g_pass, g_pass + g_fail);
    return (g_fail == 0) ? 0 : 1;
}
