#ifndef HEARTBEAT_H
#define HEARTBEAT_H

#include <stdbool.h>
#include <stdint.h>

typedef struct {
    uint32_t last_sent_ms;
    uint16_t seq;
    bool     led_on;
} heartbeat_ctx_t;

void heartbeat_init(heartbeat_ctx_t *ctx);
int  heartbeat_step(heartbeat_ctx_t *ctx);

#endif /* HEARTBEAT_H */
