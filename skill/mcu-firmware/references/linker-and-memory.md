# 链接脚本与内存布局（Linker Script & Memory Layout）

链接脚本（`.ld`）决定了代码、中断向量表、全局变量、堆栈以及配置页在 Flash 和 SRAM 中的精确位置。一次错误的链接脚本修改可能导致“烧录成功但上电毫无反应”或“升级覆盖配置页”。

---

## 1. Cortex-M 典型内存布局

```text
Flash (0x0800_0000 起)                 SRAM (0x2000_0000 起)
+-------------------------+            +-------------------------+ 低地址
| .isr_vector (向量表)     |            | .data (有初值全局变量)    |  <- 启动时从 _sidata 拷贝
+-------------------------+            +-------------------------+
| .text (指令代码)         |            | .bss  (零初值全局变量)    |  <- 启动时清零
+-------------------------+            +-------------------------+
| .rodata (只读常量)       |            | .noinit (复位保留区)      |  <- 不清零，存重启诊断
+-------------------------+            +-------------------------+
| _sidata (.data 的 LMA)   |            | Heap (可选，裸机常设为 0) |  -> 向上增长
+-------------------------+            |       ... 空闲区 ...     |
| 未使用 Flash             |            | Main Stack (MSP)        |  <- 向下增长
+-------------------------+            +-------------------------+ 高地址 (_estack)
| 保留配置页 (CFG_PAGE)    |
+-------------------------+
```

核心概念：
- **VMA vs LMA（`.data` 段）**：`.data` 运行时在 RAM（VMA），初始值存放在 Flash（LMA，通常记为 `_sidata`）。启动汇编 `Reset_Handler` 负责把 `_sidata` 拷贝到 `_sdata.._edata`。若链接脚本里 `_sidata` 计算错误，所有带初值的全局变量都会变成垃圾值。
- **`.isr_vector` 对齐**：向量表首字为初始 MSP（`_estack`），第二字为 `Reset_Handler` 入口。若配合 Bootloader 重定向 `SCB->VTOR`，向量表基址必须按硬件要求对齐（通常为 `>= 256` 或 `512` 字节的 2 的幂次）。
- **`.noinit` 段**：用于跨软件复位/看门狗复位保留故障快照（如 `g_fault_snapshot`），需在 `.ld` 中显式声明 `(NOLOAD)` 且不在启动代码清零。

---

## 2. 保留配置页的 `.ld` 片段示例

把最后 1–2 页 Flash 显式从 `FLASH LENGTH` 中扣除，防止固件增长后静默覆盖配置区：

```ld
/* 示例：256 KB Flash 的 STM32L4，保留最后 4 KB (2 页) 给配置记录 */
MEMORY
{
  FLASH (rx)      : ORIGIN = 0x08000000, LENGTH = 252K
  CFG_FLASH (r)   : ORIGIN = 0x0803F000, LENGTH = 4K
  RAM (xrw)       : ORIGIN = 0x20000000, LENGTH = 64K
}

_Min_Heap_Size  = 0x0;     /* 裸机无堆项目直接设为 0 */
_Min_Stack_Size = 0x1000;  /* 至少预留 4 KB 主栈，不足时链接期直接报错 */

SECTIONS
{
  .noinit (NOLOAD) :
  {
    . = ALIGN(4);
    _snoinit = .;
    *(.noinit)
    *(.noinit.*)
    . = ALIGN(4);
    _enoinit = .;
  } >RAM
}
```

---

## 3. 栈溢出检测（静态分析 + 运行期水位）

### 3.1 编译期静态栈分析

在 `CFLAGS` 中增加 `-fstack-usage`，GCC 会为每个 `.o` 生成对应的 `.su` 文件，列出每个函数的栈帧大小：

```bash
# Linux / macOS / MSYS2 UCRT64：按栈消耗降序查看前 15 个函数
find build/stm32 -name '*.su' -exec cat {} + | sort -k2 -nr | head -n 15
```

### 3.2 运行期栈涂色（Stack Painting）

在启动早期用魔数（如 `0xA5A5A5A5`）填充未使用栈区，运行一段时间后通过 SWD 或诊断命令统计从栈底向上仍保持魔数的字数，即可算出**真实历史最大栈深度**。

---

## 4. ELF 布局与体积 CI 检查命令

以下命令适用于 **Linux / macOS / MSYS2 UCRT64**，可直接集成进 `make ci`：

```bash
# 1. 查看各段大小与 Flash/RAM 占用
arm-none-eabi-size -A build/stm32/firmware.elf
arm-none-eabi-size --format=berkeley build/stm32/firmware.elf

# 2. 检查向量表与关键段地址/对齐
arm-none-eabi-readelf -S build/stm32/firmware.elf

# 3. 列出占用 Flash/RAM 最大的前 20 个符号（用于排查体积突增）
arm-none-eabi-nm --size-sort --reverse-sort --radix=d build/stm32/firmware.elf | head -n 20

# 4. 检查是否意外链接了堆分配符号（裸机禁堆项目）
arm-none-eabi-nm build/stm32/firmware.elf | grep -E ' (malloc|calloc|realloc|free|_sbrk)$' || echo "OK: no heap symbols"
```

---

## 5. 自检清单

- [ ] `FLASH LENGTH` 已扣除 Bootloader 与保留配置页空间，且与代码中的配置页地址常量一致。
- [ ] `LDFLAGS` 已启用 `-Wl,--gc-sections` 和 `-Wl,--print-memory-usage`，并生成 `.map` 文件。
- [ ] 已验证 `.isr_vector` 位于期望起始地址、`_sidata` 落在 Flash 内且 `.data` VMA 落在 RAM 内。
- [ ] 设置了合理的 `_Min_Stack_Size`，并定期用 `-fstack-usage` 或栈涂色复核主栈余量。
