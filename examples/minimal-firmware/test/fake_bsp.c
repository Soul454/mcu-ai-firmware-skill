#include "hw_platform.h"

#include <string.h>

uint32_t g_fake_tick_ms = 0u;
uint32_t g_fake_wdt_feeds = 0u;
bool     g_fake_pins[HW_PIN_COUNT];
int      g_fake_adc_mv = 1850;
uint8_t  g_fake_tx_buf[128];
size_t   g_fake_tx_len = 0u;

void fake_bsp_reset(void) {
    g_fake_tick_ms = 0u;
    g_fake_wdt_feeds = 0u;
    g_fake_adc_mv = 1850;
    g_fake_tx_len = 0u;
    memset(g_fake_pins, 0, sizeof(g_fake_pins));
    memset(g_fake_tx_buf, 0, sizeof(g_fake_tx_buf));
}

void fake_tick_advance(uint32_t delta_ms) {
    g_fake_tick_ms += delta_ms;
}

void hw_init(void) {}

uint32_t hw_get_tick_ms(void) {
    return g_fake_tick_ms;
}

void hw_watchdog_feed(void) {
    g_fake_wdt_feeds++;
}

void hw_gpio_write(hw_pin_t pin, bool active) {
    if (pin < HW_PIN_COUNT) {
        g_fake_pins[pin] = active;
    }
}

int hw_uart_send(const uint8_t *data, size_t len) {
    if ((data == NULL) || (len > (sizeof(g_fake_tx_buf) - g_fake_tx_len))) {
        return -1;
    }
    memcpy(g_fake_tx_buf + g_fake_tx_len, data, len);
    g_fake_tx_len += len;
    return (int)len;
}

int hw_adc_read_mv(uint8_t channel) {
    (void)channel;
    return g_fake_adc_mv;
}
