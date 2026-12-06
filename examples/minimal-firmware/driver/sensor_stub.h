#ifndef SENSOR_STUB_H
#define SENSOR_STUB_H

#include <stdbool.h>
#include <stdint.h>

/* driver/ layer: talks to hardware only through bsp/hw_platform.h. */
void sensor_power_set(bool on);
bool sensor_read_battery_mv(uint16_t *out_mv);

#endif /* SENSOR_STUB_H */
