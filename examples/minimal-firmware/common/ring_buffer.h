#ifndef RING_BUFFER_H
#define RING_BUFFER_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct {
    uint8_t *buf;
    size_t   mask;
    size_t   head;
    size_t   tail;
} ring_buffer_t;

bool   ring_buffer_init(ring_buffer_t *rb, uint8_t *storage, size_t capacity_pow2);
bool   ring_buffer_push(ring_buffer_t *rb, uint8_t byte);
bool   ring_buffer_pop(ring_buffer_t *rb, uint8_t *out);
size_t ring_buffer_count(const ring_buffer_t *rb);

#endif /* RING_BUFFER_H */
