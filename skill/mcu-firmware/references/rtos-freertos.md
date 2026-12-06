# FreeRTOS 与分层架构协作指南（RTOS / FreeRTOS）

当固件同时包含多个慢速阻塞外设（如 4G/Wi-Fi 模组、TLS、文件系统、GUI）且单主循环状态机维护成本过高时，引入 FreeRTOS 是合理选择。但 RTOS 不能破坏“**核心逻辑主机可测**”这一底线。

---

## 1. 裸机 vs FreeRTOS 选型原则

- **优先裸机（Super-loop + 状态机）**：RAM ≤ 32 KB、任务数少、强确定性低功耗（频繁进 Standby 唤醒复位）。
- **引入 FreeRTOS**：存在独立协议栈（LwIP/BLE/MQTT）、多路并发 I/O、需要抢占式实时调度与清晰的任务隔离。

---

## 2. 如何在 FreeRTOS 项目中保持分层与主机可测

**核心原则：`service/` 中的业务状态机与协议解析不直接 `#include "FreeRTOS.h"`。**

```text
app/        任务入口函数（task_net.c, task_sensor.c）：负责收发 Queue / 调 service
service/    纯业务逻辑与状态机（零 FreeRTOS 依赖，可在 PC 主机直接跑单测）
bsp/        hw_platform.h + 可选 osal.h（锁/延时/时间戳抽象接口，纯 .h）
mcu/        HAL 实现 + FreeRTOS 移植层 + osal_freertos.c
```

- **任务层只做胶水**：从 Queue 取出消息 -> 调 `service_handle_event()` -> 将输出事件发往目标 Queue 或 BSP。
- **主机测试无痛**：主机测试直接链接 `service/*.c` + `fake_bsp.c`，无需在 PC 上移植 FreeRTOS 即可测试 90% 以上逻辑。

---

## 3. FreeRTOS 高频致命坑与规避规则

### 3.1 中断优先级与 `configMAX_SYSCALL_INTERRUPT_PRIORITY`（头号死机源）

- Cortex-M 中**数值越小优先级越高**。
- 凡是调用 `xQueueSendFromISR`、`xSemaphoreGiveFromISR`、`vTaskNotifyGiveFromISR` 等 FreeRTOS API 的 ISR，其 NVIC 抢占优先级数值必须 **大于或等于** `configLIBRARY_MAX_SYSCALL_INTERRUPT_PRIORITY`（例如 `>= 5`）。
- 优先级高于该阈值（如 `0–4`）的超高实时中断**绝不能**调用任何 FreeRTOS API，否则会破坏调度器临界区并在开启 `configASSERT` 时立刻触发断言。
- 必须提前调用 `HAL_NVIC_SetPriorityGrouping(NVIC_PRIORITYGROUP_4)`。

### 3.2 ISR 必须使用 `*FromISR` 变体并检查上下文切换

```c
void UART_RxComplete_Callback(uint8_t byte) {
    BaseType_t xHigherPriorityTaskWoken = pdFALSE;
    xQueueSendFromISR(g_rx_queue, &byte, &xHigherPriorityTaskWoken);
    portYIELD_FROM_ISR(xHigherPriorityTaskWoken);
}
```

### 3.3 优先静态分配，拒绝运行期碎片化

在 `FreeRTOSConfig.h` 中开启：

```c
#define configSUPPORT_STATIC_ALLOCATION    1
#define configSUPPORT_DYNAMIC_ALLOCATION   0   /* 若无第三方库强依赖动态堆，直接关闭 */
#define configCHECK_FOR_STACK_OVERFLOW     2   /* 栈底魔数检查，尽早抓栈溢出 */
#define configUSE_MALLOC_FAILED_HOOK       1
#define configASSERT(x)                    if ((x) == 0) { taskDISABLE_INTERRUPTS(); for(;;); }
```

使用 `xTaskCreateStatic()`、`xQueueCreateStatic()`、`xSemaphoreCreateMutexStatic()` 在编译期就把内存账算清楚。

### 3.4 共享资源用 Mutex，不要用 Binary Semaphore

- **Mutex** 具备**优先级继承（Priority Inheritance）**，可防止低优先级任务持锁导致高优先级任务被中优先级任务饿死（优先级反转）。
- **Binary Semaphore** 不具备优先级继承，且不可在 ISR 中获取 Mutex（ISR 通知任务请用 **Task Notification** 或 Queue）。

### 3.5 持续监控任务栈水位

```c
/* 调试命令或周期诊断中打印各任务剩余最小栈字数（单位：StackType_t，Cortex-M 上为 4 字节） */
UBaseType_t watermark_words = uxTaskGetStackHighWaterMark(task_handle);
/* 经验红线：剩余栈空间低于 20% 或 < 64 words 时必须扩容 */
```

---

## 4. 同步与通信原语选型表

| 场景 | 推荐原语 | 理由 |
|---|---|---|
| ISR 唤醒单个任务（计数/事件位） | **Task Notification** | 零额外 RAM、比二值信号量快约 45% |
| 任务间传递定长结构体/命令 | **Queue（静态创建）** | 值拷贝或传递静态池索引，解耦清晰 |
| 多任务共享外设总线（SPI/I2C） | **Mutex** | 支持优先级继承，避免优先级反转 |
| 高频字节流（UART RX -> 解析任务） | **StreamBuffer** 或 SPSC 环形队列 | 避免逐字节入队的高开销 |

---

## 5. 自检清单

- [ ] `configASSERT` 与 `configCHECK_FOR_STACK_OVERFLOW = 2` 在开发与 HIL 阶段始终开启。
- [ ] 所有调用 `*FromISR` 的中断优先级数值均 `>= configLIBRARY_MAX_SYSCALL_INTERRUPT_PRIORITY`。
- [ ] 已采集满负载运行后的各任务 `uxTaskGetStackHighWaterMark`，并留有至少 25% 安全裕量。
- [ ] `service/` 层未直接依赖 `FreeRTOS.h`，主机单测可独立运行。
