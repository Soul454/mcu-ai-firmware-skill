#ifndef APP_CONFIG_H
#define APP_CONFIG_H

/* Pure compile-time constants (config/ layer: zero includes). */
#define APP_HEARTBEAT_PERIOD_MS  1000u
#define APP_RX_RING_CAPACITY     64u   /* Must be a power of two */
#define APP_HEARTBEAT_MAGIC_0    0xAAu
#define APP_HEARTBEAT_MAGIC_1    0x55u

#endif /* APP_CONFIG_H */
