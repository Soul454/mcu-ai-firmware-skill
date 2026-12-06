# Cortex-M HardFault 与异常定位（HardFault Debugging）

当 MCU 陷入 `HardFault_Handler` 时，不要靠猜或盲目加延时。Cortex-M 硬件在进入异常的瞬间已经把**现场寄存器**和**故障状态寄存器**完整保留了下来，按以下步骤通常 2 分钟内即可定位到崩溃的精确源码行。

---

## 1. Cortex-M 异常压栈模型

发生异常时，硬件自动将 8 个寄存器压入当前使用的栈（MSP 或 PSP）：

```text
低地址 (SP)  -> [0] R0
                [1] R1
                [2] R2
                [3] R3
                [4] R12
                [5] LR  (R14，异常前返回地址)
                [6] PC  (R15，触发异常的指令地址 — 最关键！)
高地址       -> [7] xPSR
```

**如何判断用的是 MSP 还是 PSP？**
检查进入 `HardFault_Handler` 时的 `LR`（即 `EXC_RETURN`）第 2 位（`0x4`）：
- `LR & 0x4 == 0`：使用 **MSP**（裸机程序或 ISR 内崩溃）。
- `LR & 0x4 != 0`：使用 **PSP**（RTOS 任务上下文崩溃）。

---

## 2. 最小 HardFault 现场捕获代码（`mcu/` 层）

在 `mcu/fault_handler.c` 中加入以下汇编入口与 C 转储函数（GCC / `arm-none-eabi-gcc` 可直接编译）：

```c
#include <stdint.h>
#include "stm32l4xx.h" /* 按实际芯片替换为 stm32f1xx.h / stm32f4xx.h 等 */

typedef struct {
    uint32_t r0, r1, r2, r3, r12, lr, pc, psr;
    uint32_t cfsr, hfsr, dfsr, afsr, mmfar, bfar;
    uint32_t exc_return;
} fault_snapshot_t;

/* 放到全局静态区（或 .noinit 段），方便 SWD/OpenOCD 直接读取 */
volatile fault_snapshot_t g_fault_snapshot;

void hardfault_capture_c(uint32_t *stack, uint32_t exc_return) {
    g_fault_snapshot.r0   = stack[0];
    g_fault_snapshot.r1   = stack[1];
    g_fault_snapshot.r2   = stack[2];
    g_fault_snapshot.r3   = stack[3];
    g_fault_snapshot.r12  = stack[4];
    g_fault_snapshot.lr   = stack[5];
    g_fault_snapshot.pc   = stack[6];
    g_fault_snapshot.psr  = stack[7];
    g_fault_snapshot.exc_return = exc_return;

#if (__CORTEX_M >= 3U)
    g_fault_snapshot.cfsr  = SCB->CFSR;
    g_fault_snapshot.hfsr  = SCB->HFSR;
    g_fault_snapshot.dfsr  = SCB->DFSR;
    g_fault_snapshot.afsr  = SCB->AFSR;
    g_fault_snapshot.mmfar = SCB->MMFAR;
    g_fault_snapshot.bfar  = SCB->BFAR;
#endif

    __BKPT(0); /* 调试器连接时自动断下；量产构建可改为写备份寄存器后 NVIC_SystemReset() */
    while (1) {
    }
}

/* Cortex-M3/M4/M7/M33 通用入口（裸函数，不破坏栈） */
__attribute__((naked)) void HardFault_Handler(void) {
    __asm volatile (
        "tst lr, #4                 \n"
        "ite eq                     \n"
        "mrseq r0, msp              \n"
        "mrsne r0, psp              \n"
        "mov r1, lr                 \n"
        "b hardfault_capture_c      \n"
    );
}
```

> **Cortex-M0/M0+ 注意**：M0/M0+ 不支持 `ite` 指令且没有 `CFSR/HFSR/MMFAR/BFAR`；可用 `mov r0, lr; movs r1, #4; tst r0, r1; beq 1f; mrs r0, psp; b 2f; 1: mrs r0, msp; 2: mov r1, lr; ldr r2, =hardfault_capture_c; bx r2`。

---

## 3. 用 OpenOCD + `addr2line` / GDB 定位崩溃源码行

以下命令适用于 **Linux / macOS / Windows MSYS2 UCRT64**（需保留带 `-g3` 调试符号的 `.elf`）：

### 3.1 OpenOCD 读取 `g_fault_snapshot`（无需重烧）

```bash
# 1. 从 ELF 查 g_fault_snapshot 的 RAM 地址
arm-none-eabi-nm -n build/firmware.elf | grep g_fault_snapshot
# 示例输出：20000410 B g_fault_snapshot

# 2. 通过 OpenOCD 读取 15 个 32 位字（r0..psr, cfsr..bfar, exc_return）
openocd -f interface/stlink.cfg -f target/stm32l4x.cfg \
  -c "init" -c "halt" \
  -c "mdw 0x20000410 15" \
  -c "shutdown"
```

### 3.2 反查 `PC` 与 `LR` 对应的源码行

```bash
# 假设读出 pc = 0x08003a4c, lr = 0x08003915（Thumb 指令 LR 末位为 1，addr2line 会自动处理）
arm-none-eabi-addr2line -e build/firmware.elf -afpiC 0x08003a4c 0x08003915

# 查看崩溃指令前后汇编，确认解引用了哪个寄存器
arm-none-eabi-objdump -d -S --start-address=0x08003a30 --stop-address=0x08003a68 build/firmware.elf
```

### 3.3 GDB 实时附加查看（最直观）

```bash
# 终端 1：启动 OpenOCD GDB Server
openocd -f interface/stlink.cfg -f target/stm32l4x.cfg

# 终端 2：连接并打印故障现场与调用栈
arm-none-eabi-gdb build/firmware.elf \
  -ex "target extended-remote :3333" \
  -ex "p/x g_fault_snapshot" \
  -ex "info line *g_fault_snapshot.pc" \
  -ex "bt"
```

---

## 4. `CFSR` / `HFSR` 故障签名速查表（Cortex-M3/M4/M7）

`CFSR`（`0xE000ED28`）由三部分组成：`UFSR`（高 16 位）、`BFSR`（bit 8–15）、`MMFSR`（bit 0–7）。

| 寄存器 / 位 | 掩码 | 常见含义与典型根因 |
|---|---|---|
| `HFSR.FORCED` | `0x40000000` | 由 MemManage/BusFault/UsageFault 升级而来，重点看 `CFSR` |
| `BFSR.PRECISERR` + `BFARVALID` | `0x00008200` | **精确总线错误**：`PC` 就是出错指令，`BFAR` 是非法访问地址（常见：空指针偏移、未使能外设时钟就访问寄存器） |
| `BFSR.IMPRECISERR` | `0x00000400` | **非精确总线错误**：写缓冲导致 `PC` 滞后几条指令；调试时可临时置位 `SCnSCB->ACTLR |= 0x2`（`DISDEFWBUF`）关闭写缓冲重现精确 `PC` |
| `MMFSR.DACCVIOL` + `MMARVALID` | `0x00000082` | MPU 违规访问或访问不可达区域（查看 `MMFAR`） |
| `UFSR.UNDEFINSTR` | `0x00010000` | 执行非法指令（函数指针被踩、Flash 损坏、栈溢出破坏返回地址） |
| `UFSR.INVSTATE` | `0x00020000` | 非法 EPSR.T 位（函数指针最低位为 0 未带 Thumb 标志，或跳转表未对齐） |
| `UFSR.UNALIGNED` | `0x01000000` | 非对齐访问（开启 `CCR.UNALIGN_TRP` 或 `LDRD/STRD/LDM` 访问非 4 字节对齐地址） |
| `UFSR.DIVBYZERO` | `0x02000000` | 整数除零（当 `CCR.DIV_0_TRP` 置位时触发） |
| `SP` 低于 `_ebss` 或接近 RAM 下界 | — | **主栈/任务栈溢出**：检查大局部数组、递归、ISR 嵌套或 `printf` 栈消耗 |

---

## 5. 预防与回归清单

- [ ] 保持编译选项 `-Wvla` 禁止变长数组，避免栈空间不可控增长。
- [ ] 在开发版开启 `SCB->CCR |= SCB_CCR_DIV_0_TRP_Msk;` 尽早暴露除零问题。
- [ ] 量产固件的 `HardFault_Handler` 记录 `pc`/`lr`/`cfsr` 到 `.noinit` 或备份寄存器后执行复位，避免现场永久卡死。
- [ ] 每次定位出软件根因的 HardFault 后，必须补一条能复现该边界条件的主机单测（如空指针、越界长度、除零输入）。
