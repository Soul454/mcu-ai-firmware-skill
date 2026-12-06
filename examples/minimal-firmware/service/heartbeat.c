#include "heartbeat.h"

#include <stddef.h>
#include "app_config.h"
#include "hw_platform.h"
#include "sensor_stub.h"

void heartbeat_init(heartbeat_ctx_t *ctx) {
    if (ctx == NULL) {
        return;
    }
    ctx->last_sent_ms = hw_get_tick_ms();
    ctx->seq = 0u;
    ctx->led_on = false;
    hw_gpio_write(HW_PIN_STATUS_LED, false);
}

int heartbeat_step(heartbeat_ctx_t *ctx) {
    if (ctx == NULL) {
        return -1;
    }

    uint32_t now = hw_get_tick_ms();
    hw_watchdog_feed();

    if ((uint32_t)(now - ctx->last_sent_ms) < APP_HEARTBEAT_PERIOD_MS) {
        return 0;
    }
    ctx->last_sent_ms = now;
    ctx->led_on = !ctx->led_on;
    hw_gpio_write(HW_PIN_STATUS_LED, ctx->led_on);

    uint16_t vbat_mv = 0u;
    (void)sensor_read_battery_mv(&vbat_mv);

    /* Little-endian 6-byte frame: [MAGIC0, MAGIC1, seq_lo, seq_hi, vbat_lo, vbat_hi] */
    uint8_t frame[6];
    frame[0] = APP_HEARTBEAT_MAGIC_0;
    frame[1] = APP_HEARTBEAT_MAGIC_1;
    frame[2] = (uint8_t)(ctx->seq & 0xFFu);
    frame[3] = (uint8_t)((ctx->seq >> 8) & 0xFFu);
    frame[4] = (uint8_t)(vbat_mv & 0xFFu);
    frame[5] = (uint8_t)((vbat_mv >> 8) & 0xFFu);
    ctx->seq++;

    return hw_uart_send(frame, sizeof(frame));
}
