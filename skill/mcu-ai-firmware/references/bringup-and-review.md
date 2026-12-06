# 硬件 Bring-up、静态审查与交付指纹（Bring-up, Review & Delivery）

本文补齐固件开发全生命周期的“头”和“尾”：**拿到新板子怎么不走弯路点亮**、**提交前怎么用静态分析与清单拦住隐蔽缺陷**、**交付后怎么一眼确认板子里烧的到底是哪一版**。

---

## 1. 新板硬件 Bring-up（6 步冒烟流程）

拿到新 PCB 或新芯片时，**绝不直接烧完整业务代码**，严格按顺序逐级排除硬件问题：

1. **建引脚与电源表**：对照原理图列出所有关键引脚（SWDIO/SWCLK、NRST、BOOT0、晶振、USB/UART/RS485、电源使能脚），写进项目 `CLAUDE.md` 的 `Critical Invariants`。
2. **限流上电测静态电流**：直流电源限流（如 100–200 mA）上电，实测 3.3V/核心供电轨电压与空载电流，确认无短路、无异常发烫。
3. **SWD 识别芯片 ID**：用 OpenOCD 确认调试链通畅（Linux / macOS / MSYS2 UCRT64）：
   ```bash
   openocd -f interface/stlink.cfg -f target/stm32l4x.cfg -c "init; targets; shutdown"
   ```
4. **最小时钟与点灯**：只初始化时钟树 + 1 个 LED GPIO，实测闪烁周期（如 1 Hz）确认主频与晶振起振正确，没有悄悄回退到内部 HSI。
5. **串口输出版本横幅**：打通 1 路调试 UART，上电打印固件版本与复位原因（`RCC->CSR` + `PWR SBF`）。
6. **逐个挂载外设**：每接通一个外部总线（I2C/SPI/UART/ADC/Flash），先跑最小读写自检并记下实测值，再接入 `service/` 业务逻辑。

---

## 2. 提交前静态分析与 1 分钟自审清单

### 2.1 一行命令跑静态分析（可选增强门禁）

GCC 10+ 内置 `-fanalyzer` 无需额外安装工具，适合在主机单测或目标编译中抓取空指针解引用、未初始化变量和资源泄漏：

```bash
# Linux / macOS / MSYS2 UCRT64：用主机 GCC 静态分析可移植层
gcc -std=c11 -Wall -Wextra -Werror -Wvla -fanalyzer -fsyntax-only \
  -Ibsp -Icommon -Iconfig -Idriver -Iservice \
  common/*.c driver/*.c service/*.c

# 若已安装 cppcheck（可选）
cppcheck --enable=warning,performance,portability --error-exitcode=1 \
  -I bsp -I common -I config -I driver -I service \
  common driver service
```

### 2.2 提交前 1 分钟 AI Code Review 清单

在 `git commit` 或提 PR 前，逐项过一遍本次 `git diff`：

- [ ] **返回值与错误路径**：所有指针参数已判空，所有外设/解析函数返回值均已检查，失败后状态可恢复。
- [ ] **整数与时间溢出**：时间戳差值用无符号减法 `(uint32_t)(now - last) >= period`，无符号/有符号混算无隐患。
- [ ] **并发与中断**：ISR 共享变量有临界区或 SPSC 队列保护，无 `HAL_Delay` / `printf` / `malloc`。
- [ ] **阻塞、性能与看门狗**：热路径严禁 `HAL_Delay`、死等循环和阻塞式外设发送（优先异步 DMA/IT + 非阻塞状态机）；所有等待均有明确超时与喂狗覆盖，并复核主循环最坏单圈耗时（`max_loop_us`）未劣化。
- [ ] **资源与体积**：无变长数组（VLA）、无大局部数组撑爆栈、Flash/RAM 增量在预算内。
- [ ] **仓库洁净与测试零残留**：永久单测/桩仅放在 `test/`；生产目录无残留临时 `printf`、`#if 0` 调试旁路、关闭的看门狗或 `tmp_*`/`test_*` 文件；运行 `git status` 确认无未追踪垃圾文件，按具体路径 `git add <file>`（禁用盲目 `git add .`）；无密钥/敏感信息；协议文档与 `Change Log` 已同步更新。

---

## 3. 交付可维护性：版本指纹与产测自检

### 3.1 编译期自动注入固件版本指纹

在 `Makefile` 中自动注入 Git Commit 与版本号（见 `templates/Makefile.example`），在固件 `.rodata` 中保留固定魔数结构，**串口一条 `ver` 命令或直接 SWD / `strings firmware.bin` 都能查到精确构建来源**：

```c
#ifndef FW_VERSION
#define FW_VERSION "0.0.0-dev"
#endif
#ifndef FW_GIT_SHA
#define FW_GIT_SHA "unknown"
#endif

typedef struct {
    char magic[8];   /* 固定前缀 "FWVER::"，方便在 .bin 中检索 */
    char version[24];
    char git_sha[16];
    char build_date[16];
} fw_identity_t;

const fw_identity_t g_fw_identity = {
    .magic      = "FWVER::",
    .version    = FW_VERSION,
    .git_sha    = FW_GIT_SHA,
    .build_date = __DATE__,
};
```

校验打包出来的 `.bin` 是否包含指纹（Linux / macOS / MSYS2）：

```bash
strings build/stm32/firmware.bin | grep -A 3 "FWVER::"
```

### 3.2 极简产测 / 冒烟自检模式（Self-Test）

交付测试或产线前，建议预留一条触发命令（如串口命令 `selftest` 或上电短接指定测试脚），按固定顺序输出结构化结果：

1. **身份与复位**：打印 `FW_VERSION`、`FW_GIT_SHA`、芯片 UID、复位原因。
2. **电源与时钟**：读取供电/电池电压（ADC 合理区间）、校验外部晶振/RTC 走时。
3. **存储校验**：读写配置区或外部 Flash 的测试扇区并校验 CRC。
4. **外设通信**：探测关键 I2C/SPI/UART 器件的 `WHO_AM_I` 或回环应答。
5. **明确结论**：汇总输出 `SELFTEST PASS` 或具体失败项编码，避免产线靠人工肉眼翻日志。
