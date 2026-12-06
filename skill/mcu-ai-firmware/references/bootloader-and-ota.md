# Bootloader 与 OTA 升级基础（Bootloader & OTA）

固件一旦部署到现场，OTA 失败变砖的代价远高于开发成本。Bootloader 的设计原则只有两条：**极致精简（越少改动越可靠）** 与 **任意时刻掉电可恢复**。

---

## 1. 典型 Flash 分区规划

### 方案 A：双区（A/B Bank，推荐，Flash 充裕时）

```text
0x0800_0000  [ Bootloader ]  16–32 KB（只读固化，极少升级）
0x0800_8000  [ App Slot A ]  运行区 / 备份区
0x0804_4000  [ App Slot B ]  下载区 / 切换区
0x0808_0000  [ Boot Meta  ]  4 KB（当前激活槽位、试运行计数、确认标志、CRC）
0x0808_1000  [ Config     ]  4 KB（业务配置记录）
```

### 方案 B：单区 + 外部 Flash 暂存（内部 Flash 紧张时）

- App 运行时将新固件写入外部 SPI Flash 暂存区并校验完整 CRC32；
- 写升级请求标志后复位进入 Bootloader；
- Bootloader 再次校验外部镜像 -> 擦写内部 App 区 -> 读回校验 -> 清除标志并跳转。

---

## 2. 镜像头（Image Header）规范

不要直接传输裸 `.bin` 而不带元数据。在镜像首部或尾部附加定长、显式字节序的头结构（主机侧构建脚本自动生成，可做主机单测）：

```c
typedef struct {
    uint32_t magic;        /* 固定魔数，例如 0x46574844 ("FWHD") */
    uint16_t header_ver;   /* 头部格式版本 */
    uint16_t flags;        /* 硬件型号/加密/压缩标志 */
    uint32_t fw_version;   /* (major<<16) | (minor<<8) | patch */
    uint32_t image_size;   /* 有效载荷字节数（不含头部） */
    uint32_t image_crc32;  /* 有效载荷的 IEEE CRC-32 */
    uint32_t header_crc32; /* 本结构前 24 字节的 CRC-32 */
} fw_image_header_t;
```

- 校验规则：先校验 `magic`、`header_ver`、`header_crc32`、`image_size <= SLOT_MAX_SIZE`，再全量计算 `image_crc32`；**任一项不通过绝不擦除当前可运行固件**。

---

## 3. Bootloader 安全跳转到 App（Cortex-M）

跳转前最常见的坑是“Bootloader 留下的 SysTick/UART/DMA 中断在 App 还没初始化好时触发，直接 HardFault”。标准跳转流程如下：

```c
#include <stdint.h>
#include "stm32l4xx.h" /* 按实际芯片替换 */

#define APP_BASE_ADDR   0x08008000u
#define RAM_START_ADDR  0x20000000u
#define RAM_END_ADDR    0x20010000u

typedef void (*entry_fn_t)(void);

int bootloader_jump_to_app(uint32_t app_addr) {
    uint32_t app_msp   = *(volatile uint32_t *)(app_addr + 0u);
    uint32_t app_reset = *(volatile uint32_t *)(app_addr + 4u);

    /* 1. 合法性检查：MSP 必须落在合法 RAM 区间，复位向量必须落在 Flash 且带 Thumb 位 */
    if ((app_msp < RAM_START_ADDR) || (app_msp > RAM_END_ADDR)) {
        return -1;
    }
    if ((app_reset < app_addr) || ((app_reset & 1u) == 0u)) {
        return -2;
    }

    /* 2. 关闭全局中断、停止 SysTick、反初始化 Bootloader 用过的外设 */
    __disable_irq();
    SysTick->CTRL = 0u;
    SysTick->LOAD = 0u;
    SysTick->VAL  = 0u;

    /* 清除所有 NVIC 使能与挂起位 */
    for (uint32_t i = 0; i < 8u; i++) {
        NVIC->ICER[i] = 0xFFFFFFFFu;
        NVIC->ICPR[i] = 0xFFFFFFFFu;
    }

    /* 3. 重定向向量表并执行内存屏障 */
    SCB->VTOR = app_addr;
    __DSB();
    __ISB();

    /* 4. 切换主栈指针并跳转到 App Reset_Handler（App 启动后再开中断） */
    __set_MSP(app_msp);
    entry_fn_t jump = (entry_fn_t)app_reset;
    jump();

    return -3; /* 正常不会到达此处 */
}
```

---

## 4. App 侧必须同步修改的 2 处配置

1. **链接脚本 `.ld`**：将 `FLASH ORIGIN` 改为 `APP_BASE_ADDR`（如 `0x08008000`），并相应缩减 `LENGTH`。
2. **App `SystemInit()` / `main()`**：确保没有把 `SCB->VTOR` 硬编码重置回 `0x08000000`（STM32 标准启动文件常定义 `VECT_TAB_OFFSET`，必须与 `APP_BASE_ADDR - 0x08000000` 保持一致）。

---

## 5. 掉电安全与自动回滚（Trial Boot）

1. **试运行机制**：切换到新镜像后，Bootloader 将元数据状态置为 `PENDING_CONFIRM` 并设 `boot_attempts = 3`，每次启动减 1。
2. **新固件自检确认**：新 App 成功完成关键自检（外设初始化 + 至少一次正常业务循环或联网心跳）后，将状态写为 `CONFIRMED`。
3. **自动回滚**：若新固件反复崩溃或触发看门狗导致 `boot_attempts` 归零仍未 `CONFIRMED`，Bootloader 自动切回上一个已知良好的槽位。
4. **看门狗协同**：Flash 整页擦除耗时较长（数十毫秒至数秒，因芯片而异），擦写前确认看门狗超时足够或在页间喂狗。

---

## 6. 自检清单

- [ ] 镜像头解析与 CRC32 校验有完整的主机单元测试（含坏魔数、截断、翻转 1 bit）。
- [ ] 已在真机模拟**下载中断电**和**写入 50% 时断电**，确认设备不会变砖。
- [ ] 已验证新固件启动崩溃时能自动回滚到旧版本。
- [ ] App 的 `.ld` 起始地址、`VECT_TAB_OFFSET` 与 Bootloader 的 `APP_BASE_ADDR` 由同一配置源定义。
