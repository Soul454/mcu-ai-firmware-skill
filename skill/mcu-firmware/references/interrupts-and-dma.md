# 中断、并发与 DMA（Interrupts, Concurrency & DMA）

MCU 固件里最难复现的 Bug 几乎都来自 **ISR 与主循环竞态**、**错误依赖 `volatile`**、**NVIC 优先级死锁** 或 **DMA 缓冲区一致性**。本文给出可落地的工程规范与可直接复用的 C 代码模式。

---

## 1. ISR 设计铁律

1. **快进快出（Top-Half / Bottom-Half）**：ISR 只做硬件清标志、取数入队、置事件标志，把协议解析、状态机推进、Flash 写入留给主循环或 RTOS 任务。
2. **严禁阻塞**：ISR 内禁止调用 `HAL_Delay()`、轮询等待总线/标志位超时、或获取可能阻塞的锁。
3. **严禁不可重入库函数**：不要在 ISR 中调用 `printf`、`malloc`/`free`、带静态状态的字符串解析函数。
4. **谨慎使用浮点**：在 Cortex-M4F/M7 上，ISR 使用浮点会触发硬件额外压栈（S0–S15 + FPSCR），增大中断延迟与栈消耗；除非确有必要，把浮点计算留到主循环。
5. **先清标志或按手册顺序清标志**：部分外设（如 STM32 UART `IDLE`/`ORE`）要求“先读 SR 再读 DR”（F1/F4）或写 `ICR`（L4/G4），清不干净会导致无限重入 ISR 假死。

---

## 2. 并发与临界区保护

### 2.1 `volatile` 不是原子锁

`volatile` 只防止编译器缓存/优化掉内存读写，**不保证多字节读取或“读-改-写（RMW）”的原子性**：

- `count++` 会编译为 `LDR -> ADD -> STR`，若主循环执行到 `ADD` 时被 ISR 打断并修改 `count`，主循环写回后会丢失一次更新。
- 64 位时间戳（`uint64_t`）在 32 位 Cortex-M 上需要两次 32 位读，不加保护可能读出“高 32 位新值 + 低 32 位旧值”的撕裂值（tearing）。

### 2.2 可嵌套的 `PRIMASK` 临界区（裸机 / Cortex-M）

使用保存并恢复 `PRIMASK` 的方式，避免内层函数退出时错误地把外层已关闭的中断重新打开：

```c
/* 位于 mcu/ 层；service/ 层可通过 bsp/ 接口或无锁队列避免直接操作 CMSIS */
#include <stdint.h>

static inline uint32_t irq_lock(void) {
    uint32_t primask;
    __asm volatile ("mrs %0, primask\n"
                    "cpsid i\n"
                    : "=r" (primask)
                    :
                    : "memory");
    return primask;
}

static inline void irq_unlock(uint32_t primask) {
    __asm volatile ("msr primask, %0\n"
                    :
                    : "r" (primask)
                    : "memory");
}

/* 示例：原子读取 64 位计数器 */
static volatile uint64_t s_ticks_us;

uint64_t hw_get_ticks_us(void) {
    uint32_t key = irq_lock();
    uint64_t val = s_ticks_us;
    irq_unlock(key);
    return val;
}
```

> 临界区持续时间应严格控制在数微秒内，避免丢失高频外设中断或拖慢串口接收。

### 2.3 单生产者单消费者（SPSC）无锁环形队列

当 **仅有一个 ISR 写（生产者）**、**仅有一个主循环读（消费者）** 时，可用 2 的幂容量环形队列实现无锁通信，且 `common/` 层可 100% 在主机单测：

```c
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#if defined(__ARM_ARCH)
#define RB_DMB() __asm volatile ("dmb 0xF" ::: "memory")
#else
#define RB_DMB() __asm volatile ("" ::: "memory")
#endif

typedef struct {
    uint8_t *buf;
    size_t   mask;      /* capacity - 1, capacity 必须为 2 的幂 */
    volatile size_t head; /* 仅生产者修改 */
    volatile size_t tail; /* 仅消费者修改 */
} spsc_rb_t;

static inline bool spsc_rb_push(spsc_rb_t *rb, uint8_t b) {
    size_t head = rb->head;
    size_t next = (head + 1u) & rb->mask;
    if (next == rb->tail) {
        return false; /* 满 */
    }
    rb->buf[head] = b;
    RB_DMB();         /* 确保数据写入完成后再发布新 head */
    rb->head = next;
    return true;
}

static inline bool spsc_rb_pop(spsc_rb_t *rb, uint8_t *out) {
    size_t tail = rb->tail;
    if (tail == rb->head) {
        return false; /* 空 */
    }
    *out = rb->buf[tail];
    RB_DMB();         /* 确保数据读完后再推进 tail */
    rb->tail = (tail + 1u) & rb->mask;
    return true;
}
```

---

## 3. DMA 工程实践

### 3.1 UART + Circular DMA + IDLE 中断（不定长帧接收）

推荐用于高速串口（传感器/模组/Modbus），CPU 仅在半满（HT）、全满（TC）和总线空闲（IDLE）时介入：

```text
[UART RX] --DMA Circular--> rx_dma_buf[N]
                                 |
         HT / TC / IDLE ISR -----+--> 计算增量字节数 (new_pos - old_pos)
                                      写入 SPSC 队列或通知主循环消费
```

关键要点：
- **同时处理 HT、TC 与 IDLE**：只开 IDLE 不开 HT/TC，遇到连续无间隙大包时 DMA 会回绕覆盖未读数据。
- **处理 `ORE`（Overrun）/ `FE` / `NE` 错误中断**：错误发生时 STM32 HAL 可能停止 DMA；必须在错误回调中清错并重启接收，同时累加错误计数供诊断。
- **低功耗前安全停机**：进入 Stop/Standby 前先 `Abort` DMA、关闭外设与 NVIC 中断、清除挂起标志，防止半截传输把芯片立刻拉醒或写坏内存。

### 3.2 DMA 缓冲区对齐与 Cache 一致性（Cortex-M7 / STM32H7）

- **内存对齐**：DMA 缓冲区使用 `__attribute__((aligned(32)))`（M7 Cache Line 为 32 字节），避免与相邻普通变量共享同一 Cache Line 导致 `Invalidate` 误伤邻居数据。
- **TX 前 Clean，RX 后 Invalidate**：
  - DMA 发送前：`SCB_CleanDCache_by_Addr((uint32_t *)tx_buf, len);`
  - DMA 接收后、CPU 读取前：`SCB_InvalidateDCache_by_Addr((uint32_t *)rx_buf, len);`
- **更稳妥的方案（STM32H7）**：通过链接脚本把 DMA 缓冲区放到专用段（如 `.dma_nocache`），并用 MPU 将该区域配为 Non-Cacheable / Device，或直接放到 D2/D3 SRAM（注意 DTCM 默认不可被普通 DMA1/DMA2 访问！）。

---

## 4. NVIC 优先级规划

1. **统一使用全抢占优先级分组**：`HAL_NVIC_SetPriorityGrouping(NVIC_PRIORITYGROUP_4)`（4 位抢占优先级 0–15，0 位子优先级），语义最清晰。
2. **明确优先级层级（数值越小优先级越高）**：
   - `0–1`：极高实时硬件保护（过流/急停 PWM 刹车），不调用 RTOS API。
   - `2–4`：高速 DMA / 采样定时器。
   - `5–10`：普通外设（UART/SPI/I2C/CAN）与 RTOS 管理下的中断。
   - `15`（最低）：`PendSV` 与普通低优先级任务调度。
3. **警惕 `HAL_Delay()` 优先级死锁**：如果在高于或等于 `SysTick` 优先级的 ISR 中调用了 `HAL_Delay()`，`SysTick` 永远无法抢占当前 ISR，导致死锁。根本解法是 **ISR 中绝不调用 `HAL_Delay()`**。

---

## 5. 自检清单

- [ ] 所有 ISR 均无阻塞等待、`HAL_Delay`、`printf` 或 `malloc`。
- [ ] ISR 与主循环共享的多字节状态均有临界区或 SPSC 无锁队列保护。
- [ ] UART/SPI DMA 已处理错误中断（ORE/FE/DMA Error）并统计错误计数。
- [ ] Cortex-M7/H7 项目的 DMA 缓冲区已做 32 字节对齐 + Cache 维护或 MPU Non-Cacheable 配置。
- [ ] 进入低功耗前已中止在途 DMA 并清理 NVIC 挂起位。
