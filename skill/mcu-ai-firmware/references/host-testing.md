# Host Testing

The goal: **every line of logic that can run on a PC must be tested there.**
Hardware code should be small enough that HIL testing is practical.

## What goes on the host

- Parsers and formatters (JSON, binary frames, AT replies).
- State machines (network link, measurement scheduling, power).
- Data packing/scaling (fixed-point, floats, endianness, rounding).
- Storage records (flash config layout, CRC, slot logs, wear compaction).
- Pure algorithms (ring buffers, filters, CRC, time conversion).

## What does not

- Register access, HAL calls, interrupt handlers, DMA setup, electrical timing.
  Keep these in `mcu/` and verify them on hardware.

## Structure

```text
test/
├── test_ring_buffer.c
├── test_protocol.c
├── test_measure.c
└── stubs/           # fake BSP / fake modem / injectable clock
```

- Each test binary returns non-zero on failure and prints `PASS n / n`.
- Use a tiny assert macro with a line number; no framework required.
- Make all inputs explicit; no sleeping, no randomness, no wall-clock.

## Fakes and injection

Replace the BSP with test doubles that can be driven deterministically:

```c
/* fake hardware */
extern uint32_t g_now_ms;          /* advanced by the test */
extern int      g_adc_mv;
extern bool     g_encoder_ready;
extern char     g_frames[16][256]; /* captured uplink payloads */
```

- Provide tick injection (`fake_tick_advance(100)`) instead of `hw_delay_ms`.
- Provide a scripted modem: feed canned reply lines, assert the exact command
  sequence and timeouts.
- Capture outbound frames into a buffer; assert bytes, not "it didn't crash".

## Test design rules

- One behavior per test; name it after the behavior, not the function.
- Cover: happy path, bounds (0, 1, max, max+1), malformed input, timeouts,
  retries, offline/failed paths, persistence across reboot.
- Make time-based logic testable: pass `now` in, or inject the tick source.
- Assert side effects (bytes sent, records enqueued, pins set) as well as state.
- Every bug fixed gets a regression test that fails before the fix.

## Determinism checklist

- No dependence on host clock, locale or timezone (convert dates yourself).
- No uninitialized memory; memset structures in tests.
- No ordering assumptions between modules unless the code guarantees them.
- Test binaries build with `-Werror`; a warning is a test failure.

## Example: protocol packing test

```c
/* Frame layout (16 bytes, little-endian):
 * [0..3]  uint32_t timestamp_s
 * [4..7]  uint32_t seq
 * [8..11] uint32_t channel_id
 * [12..15] float32 value (IEEE-754 LE)
 */
static void test_pack_telemetry_frame(void) {
    uint8_t buf[16];
    memset(buf, 0xAA, sizeof(buf));

    int n = pack_telemetry_frame(0x12345678u, 42u, 1u, 124.5f, buf, sizeof(buf));
    EXPECT_EQ(n, 16);
    EXPECT_BYTES(buf + 0,  "\x78\x56\x34\x12", 4);  /* timestamp_s LE */
    EXPECT_BYTES(buf + 4,  "\x2A\x00\x00\x00", 4);  /* seq = 42 LE    */
    EXPECT_BYTES(buf + 8,  "\x01\x00\x00\x00", 4);  /* channel_id = 1 */
    EXPECT_BYTES(buf + 12, "\x00\x00\xF9\x42", 4);  /* 124.5f IEEE754 */
}
```

Add a case for each field boundary (including `buf_len < 16` returning an error)
and one for malformed/non-finite inputs.
