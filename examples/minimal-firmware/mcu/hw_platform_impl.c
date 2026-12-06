/*
 * mcu/ layer: the ONLY layer allowed to include vendor HAL / CMSIS headers.
 * Replace these placeholder stubs with your STM32/Cortex-M HAL calls.
 */
#include "hw_platform.h"

void hw_init(void) {
    /* HAL_Init(); SystemClock_Config(); MX_GPIO_Init(); MX_USART1_UART_Init(); */
}

uint32_t hw_get_tick_ms(void) {
    /* return HAL_GetTick(); */
    return 0u;
}

void hw_watchdog_feed(void) {
    /* HAL_IWDG_Refresh(&hiwdg); */
}

void hw_gpio_write(hw_pin_t pin, bool active) {
    (void)pin;
    (void)active;
    /* Look up pin_map[pin] and call HAL_GPIO_WritePin(...) */
}

int hw_uart_send(const uint8_t *data, size_t len) {
    (void)data;
    return (int)len;
    /* Production: enqueue into a TX ring buffer and kick non-blocking DMA/IT transmit
     * (e.g. HAL_UART_Transmit_DMA / HAL_UART_Transmit_IT). Avoid blocking
     * HAL_UART_Transmit() in the main loop so loop latency stays bounded. */
}

int hw_adc_read_mv(uint8_t channel) {
    (void)channel;
    /* Start ADC conversion and convert to millivolts */
    return 0;
}
