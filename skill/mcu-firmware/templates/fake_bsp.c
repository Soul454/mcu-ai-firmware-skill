/*
 * Minimal host-side fake BSP for deterministic PC unit testing.
 *
 * Usage:
 *   Compile together with test_example.c (and your portable service sources):
 *     gcc -std=c11 -Wall -Wextra -Werror -o test_example fake_bsp.c test_example.c
 *     ./test_example
 */
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

/* --- Injectable fake hardware state --- */
uint32_t g_fake_tick_ms = 0u;
uint32_t g_fake_wdt_feeds = 0u;
uint8_t  g_fake_tx_buf[256];
size_t   g_fake_tx_len = 0u;
bool     g_fake_led_state = false;

void fake_bsp_reset(void) {
    g_fake_tick_ms = 0u;
    g_fake_wdt_feeds = 0u;
    g_fake_tx_len = 0u;
    g_fake_led_state = false;
    memset(g_fake_tx_buf, 0, sizeof(g_fake_tx_buf));
}

void fake_tick_advance(uint32_t delta_ms) {
    g_fake_tick_ms += delta_ms;
}

/* --- BSP interface implementations expected by portable service/ code --- */
uint32_t hw_get_tick_ms(void) {
    return g_fake_tick_ms;
}

void hw_watchdog_feed(void) {
    g_fake_wdt_feeds++;
}

void hw_led_set(bool on) {
    g_fake_led_state = on;
}

int hw_uart_send(const uint8_t *data, size_t len) {
    if ((data == NULL) || (len > (sizeof(g_fake_tx_buf) - g_fake_tx_len))) {
        return -1;
    }
    memcpy(g_fake_tx_buf + g_fake_tx_len, data, len);
    g_fake_tx_len += len;
    return (int)len;
}
