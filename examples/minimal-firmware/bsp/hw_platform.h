#ifndef HW_PLATFORM_H
#define HW_PLATFORM_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

/* bsp/ layer: pure header interface, zero HAL/CMSIS or upper-layer dependencies. */

typedef enum {
    HW_PIN_STATUS_LED = 0,
    HW_PIN_SENSOR_EN,
    HW_PIN_COUNT
} hw_pin_t;

void     hw_init(void);
uint32_t hw_get_tick_ms(void);
void     hw_watchdog_feed(void);
void     hw_gpio_write(hw_pin_t pin, bool active);
int      hw_uart_send(const uint8_t *data, size_t len);
int      hw_adc_read_mv(uint8_t channel);

#endif /* HW_PLATFORM_H */
