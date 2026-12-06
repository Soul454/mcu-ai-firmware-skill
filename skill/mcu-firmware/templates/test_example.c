/*
 * Minimal standalone host unit test paired with fake_bsp.c.
 *
 * Compile & run on Linux / macOS / Windows MSYS2 UCRT64:
 *   gcc -std=c11 -Wall -Wextra -Werror -o test_example fake_bsp.c test_example.c
 *   ./test_example
 */
#include <math.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

/* Fake BSP declarations (implemented in fake_bsp.c) */
extern uint32_t g_fake_tick_ms;
extern uint32_t g_fake_wdt_feeds;
extern uint8_t  g_fake_tx_buf[256];
extern size_t   g_fake_tx_len;
extern bool     g_fake_led_state;

void     fake_bsp_reset(void);
void     fake_tick_advance(uint32_t delta_ms);
uint32_t hw_get_tick_ms(void);
void     hw_watchdog_feed(void);
void     hw_led_set(bool on);
int      hw_uart_send(const uint8_t *data, size_t len);

/* --- Tiny zero-dependency test harness --- */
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

/* --- Example portable service logic under test --- */
static void put_u32_le(uint8_t *dst, uint32_t v) {
    dst[0] = (uint8_t)(v & 0xFFu);
    dst[1] = (uint8_t)((v >> 8) & 0xFFu);
    dst[2] = (uint8_t)((v >> 16) & 0xFFu);
    dst[3] = (uint8_t)((v >> 24) & 0xFFu);
}

static int pack_telemetry_frame(uint32_t ts_s, uint32_t seq, uint32_t ch,
                                float value, uint8_t *out, size_t out_cap) {
    if ((out == NULL) || (out_cap < 16u) || !isfinite(value)) {
        return -1;
    }
    uint32_t fbits = 0u;
    memcpy(&fbits, &value, sizeof(fbits));
    put_u32_le(out + 0, ts_s);
    put_u32_le(out + 4, seq);
    put_u32_le(out + 8, ch);
    put_u32_le(out + 12, fbits);
    return 16;
}

static int heartbeat_service_step(uint32_t *last_ms, uint32_t period_ms) {
    uint32_t now = hw_get_tick_ms();
    hw_watchdog_feed();
    if ((uint32_t)(now - *last_ms) < period_ms) {
        return 0;
    }
    *last_ms = now;
    hw_led_set(true);
    const uint8_t hb[4] = { 0xAAu, 0x55u, 0x01u, 0x00u };
    return hw_uart_send(hb, sizeof(hb));
}

/* --- Tests --- */
static void test_pack_telemetry_golden_bytes(void) {
    uint8_t buf[16];
    memset(buf, 0xCC, sizeof(buf));

    int n = pack_telemetry_frame(0x12345678u, 42u, 1u, 124.5f, buf, sizeof(buf));
    EXPECT_EQ(n, 16);
    EXPECT_BYTES(buf + 0,  "\x78\x56\x34\x12", 4);
    EXPECT_BYTES(buf + 4,  "\x2A\x00\x00\x00", 4);
    EXPECT_BYTES(buf + 8,  "\x01\x00\x00\x00", 4);
    EXPECT_BYTES(buf + 12, "\x00\x00\xF9\x42", 4); /* 124.5f IEEE-754 LE */
}

static void test_pack_telemetry_rejects_bad_inputs(void) {
    uint8_t small[15];
    EXPECT_EQ(pack_telemetry_frame(0u, 0u, 0u, 1.0f, small, sizeof(small)), -1);
    EXPECT_EQ(pack_telemetry_frame(0u, 0u, 0u, 1.0f, NULL, 16u), -1);
    uint8_t buf[16];
    EXPECT_EQ(pack_telemetry_frame(0u, 0u, 0u, (float)NAN, buf, sizeof(buf)), -1);
}

static void test_heartbeat_respects_period_and_feeds_wdt(void) {
    fake_bsp_reset();
    uint32_t last_ms = 0u;

    fake_tick_advance(999u);
    EXPECT_EQ(heartbeat_service_step(&last_ms, 1000u), 0);
    EXPECT_EQ(g_fake_wdt_feeds, 1u);
    EXPECT_EQ(g_fake_tx_len, 0u);
    EXPECT_EQ(g_fake_led_state, false);

    fake_tick_advance(1u);
    EXPECT_EQ(heartbeat_service_step(&last_ms, 1000u), 4);
    EXPECT_EQ(g_fake_wdt_feeds, 2u);
    EXPECT_EQ(g_fake_tx_len, 4u);
    EXPECT_EQ(g_fake_led_state, true);
    EXPECT_BYTES(g_fake_tx_buf, "\xAA\x55\x01\x00", 4);
}

int main(void) {
    test_pack_telemetry_golden_bytes();
    test_pack_telemetry_rejects_bad_inputs();
    test_heartbeat_respects_period_and_feeds_wdt();

    printf("PASS %d / %d\n", g_pass, g_pass + g_fail);
    return (g_fail == 0) ? 0 : 1;
}
