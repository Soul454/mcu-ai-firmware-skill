#include "heartbeat.h"
#include "hw_platform.h"
#include "sensor_stub.h"

/*
 * app/ layer: entry point and non-blocking main-loop orchestration.
 * Link this file with mcu/hw_platform_impl.c for the real MCU target.
 */
int main(void) {
    hw_init();
    sensor_power_set(true);

    heartbeat_ctx_t hb;
    heartbeat_init(&hb);

    while (1) {
        (void)heartbeat_step(&hb);
    }
    return 0;
}
