#include "sensor_stub.h"

#include <stddef.h>
#include "hw_platform.h"

#define BATTERY_ADC_CHANNEL 0u
#define BATTERY_DIVIDER_NUM 2u

void sensor_power_set(bool on) {
    hw_gpio_write(HW_PIN_SENSOR_EN, on);
}

bool sensor_read_battery_mv(uint16_t *out_mv) {
    if (out_mv == NULL) {
        return false;
    }
    int raw_mv = hw_adc_read_mv(BATTERY_ADC_CHANNEL);
    if (raw_mv <= 0) {
        return false;
    }
    uint32_t scaled = (uint32_t)raw_mv * BATTERY_DIVIDER_NUM;
    if (scaled > 65535u) {
        return false;
    }
    *out_mv = (uint16_t)scaled;
    return true;
}
