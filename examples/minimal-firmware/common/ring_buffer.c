#include "ring_buffer.h"

bool ring_buffer_init(ring_buffer_t *rb, uint8_t *storage, size_t capacity_pow2) {
    if ((rb == NULL) || (storage == NULL) || (capacity_pow2 < 2u)) {
        return false;
    }
    if ((capacity_pow2 & (capacity_pow2 - 1u)) != 0u) {
        return false;
    }
    rb->buf  = storage;
    rb->mask = capacity_pow2 - 1u;
    rb->head = 0u;
    rb->tail = 0u;
    return true;
}

bool ring_buffer_push(ring_buffer_t *rb, uint8_t byte) {
    if (rb == NULL) {
        return false;
    }
    size_t next = (rb->head + 1u) & rb->mask;
    if (next == rb->tail) {
        return false;
    }
    rb->buf[rb->head] = byte;
    rb->head = next;
    return true;
}

bool ring_buffer_pop(ring_buffer_t *rb, uint8_t *out) {
    if ((rb == NULL) || (out == NULL) || (rb->tail == rb->head)) {
        return false;
    }
    *out = rb->buf[rb->tail];
    rb->tail = (rb->tail + 1u) & rb->mask;
    return true;
}

size_t ring_buffer_count(const ring_buffer_t *rb) {
    if (rb == NULL) {
        return 0u;
    }
    return (rb->head - rb->tail) & rb->mask;
}
