# MCU Firmware Skill

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-0.3.0-green.svg)](CHANGELOG.md)

把 **AI 辅助开发单片机固件**（**STM32 / 兆易创新 GD32 / 沁恒 CH32**，覆盖 **ARM Cortex-M 与 RISC-V**，支持裸机与 FreeRTOS）的整套工程工作流做成一个可复用的 Agent Skill：

> **不锁死构建系统与芯片厂**：虽然模板默认提供 GNU Make，但 7 层架构、主机单元测试、架构门禁脚本（`check_architecture.sh`）、环境/烧录器体检脚本（`check_env.sh`）和全部 16 份实战参考手册同样适用于 **CMake + Ninja / STM32CubeIDE / MounRiver Studio / PlatformIO / Keil** 工程，按需替换构建文件即可。

- 分层架构与依赖边界（`app` / `service` / `driver` / `bsp` / `common` / `config` / `mcu`）+ 自动化脚本门禁
- 主机（PC）单元测试 + 目标板交叉编译的双构建体系与可运行模板
- 中断/并发/DMA、Cortex-M HardFault 定位、链接脚本与内存布局、FreeRTOS、Bootloader/OTA 实战指南
- SWD / OpenOCD 真机调试与硬件在环（HIL）验收方法
- 协议先行、变更留痕、发布门禁与 AI 协作规则

适用于**新项目初始化**，也适用于**日常功能开发、真机排障与旧工程重构**。

---

## 快速开始

### 前置依赖（按需）

| 用途 | 推荐工具 |
|---|---|
| 主机单元测试 | `gcc` / `clang`、`make` |
| ARM 目标板交叉编译（STM32 / GD32F / CH32F） | `arm-none-eabi-gcc`、`arm-none-eabi-objcopy`、`arm-none-eabi-size`、`arm-none-eabi-addr2line` |
| RISC-V 目标板交叉编译（CH32V / GD32VF） | `riscv-none-elf-gcc`（或 MounRiver 自带 `riscv-wch-elf-gcc` / `riscv-none-embed-gcc`） |
| 真机烧录与调试 | `openocd`、`wlink`（WCH-LinkE）、`gdb`、ST-Link / WCH-LinkE / DAPLink / J-Link |
| Windows 推荐终端 | MSYS2 UCRT64 或 Git Bash（见 `references/windows-toolchain.md`） |

### 安装到 Claude Code

**macOS / Linux / Windows Git Bash & MSYS2：**

```bash
# 个人级（所有项目可用）
mkdir -p ~/.claude/skills
cp -r skill/mcu-firmware ~/.claude/skills/

# 或项目级（只对当前固件仓库生效）
mkdir -p <firmware-repo>/.claude/skills
cp -r skill/mcu-firmware <firmware-repo>/.claude/skills/
```

**Windows PowerShell：**

```powershell
# 个人级
New-Item -ItemType Directory -Force "$HOME\.claude\skills" | Out-Null
Copy-Item -Recurse -Force ".\skill\mcu-firmware" "$HOME\.claude\skills\"
```

### 其他 AI 工具（Codex / Cursor / Antigravity / 自建 Agent）

- **Codex / Antigravity / 兼容 Agent Skills 规范的工具**：将 `skill/mcu-firmware/` 复制到对应工具的 `skills/` 目录（例如 `~/.agents/skills/` 或项目内 `.agents/skills/`）。
- **Cursor / 通用系统提示**：导入 `skill/mcu-firmware/SKILL.md` 作为项目规则，让 Agent 按 `Reference map` 渐进式按需读取 `references/*.md`，避免一次性塞满上下文。

### 示例触发提示词

- “给这个 STM32L4 工程加一个 Modbus 从站服务并补齐主机单元测试。”
- “我有一块国产 GD32F303 / 沁恒 CH32V307 板子，按 7 层架构帮我初始化工程，先查工具链和烧录器驱动，再把上层逻辑和主机单测跑通。”
- “板子偶发进 HardFault，帮我加现场捕获代码并用 OpenOCD + addr2line 定位。”
- “梳理这个固件的链接脚本和 Flash 配置页边界，补上 `make ci` 门禁。”

### 直接套用模板与最小可运行示例

- `examples/minimal-firmware/` — **开箱即用的 7 层固件最小骨架**，无需硬件即可一键跑通环境核验、架构检查与主机单测：
  ```bash
  make -C examples/minimal-firmware ci
  ```
- `skill/mcu-firmware/templates/check_env.sh` — 一键核对本机工具链与烧录器驱动：支持 `--arch auto|arm|riscv` 自动识别项目架构、`--host` / `--full` 工具链检查、`--probe` 检查 ST-Link / WCH-Link / CMSIS-DAP / J-Link 连接与驱动状态
- `skill/mcu-firmware/templates/CLAUDE.md` — 复制到固件仓库根目录，按顶部检查清单替换占位符
- `skill/mcu-firmware/templates/check_architecture.sh` — 强制检查分层依赖与禁堆规则（拦截 `stm32*` / `gd32*` / `ch32*` / `core_cm*` / `core_riscv.h` 越界，支持 `--allow-missing` 渐进接入）
- `skill/mcu-firmware/templates/Makefile.example` — 主机单测 + 目标板交叉编译双构建骨架（支持 `TARGET_ARCH=arm|riscv` 与 `CROSS_PREFIX` 切换）
- `skill/mcu-firmware/templates/fake_bsp.c` + `skill/mcu-firmware/templates/test_example.c` — 可直接 `gcc` 编译运行的最小主机单测示例
- `skill/mcu-firmware/templates/firmware-ci.yml` — 复制到固件仓库 `.github/workflows/` 的 CI 模板

---

## 目录结构

```text
skill/mcu-firmware/
├── SKILL.md                         # 入口：工作流循环 + 硬规则 + 全量索引
├── references/
│   ├── layered-architecture.md      # 分层、依赖矩阵、BSP 抽象、初始化顺序
│   ├── gd32-and-ch32.md             # 国产 GD32 / 沁恒 CH32 接入、官方 SDK 白名单、驱动排错与启动模板
│   ├── build-and-ci.md              # 双构建、编译选项、布局/大小预算、CI 门禁
│   ├── host-testing.md              # 主机单测结构、桩注入、确定性、回归规则
│   ├── hil-debugging.md             # OpenOCD/SWD、静态量取证、时序测量、排障坑
│   ├── interrupts-and-dma.md        # ISR 准则、临界区、SPSC 无锁队列、DMA/DCache、NVIC
│   ├── hardfault-debugging.md       # Cortex-M 压栈现场捕获、CFSR/HFSR、addr2line/GDB 定位
│   ├── linker-and-memory.md         # .ld 内存布局、保留配置页、栈分析、ELF 体积检查
│   ├── rtos-freertos.md             # FreeRTOS 与分层可测架构、中断优先级、静态分配、栈水位
│   ├── bootloader-and-ota.md        # A/B 分区、镜像头校验、VTOR/MSP 安全跳转、回滚机制
│   ├── protocol-design.md           # 二进制帧、字节序、CRC、配置记录版本化
│   ├── power-and-reliability.md     # 看门狗（IWDG/WWDG）、Standby、RTC 闹钟、低压保护
│   ├── change-log-and-docs.md       # CLAUDE.md / 协议文档 / 变更日志写法
│   ├── bringup-and-review.md        # 新板 Bring-up 6 步、静态分析/Review 清单、版本指纹与产测自检
│   ├── windows-toolchain.md         # MSYS2 UCRT64、Python venv、PowerShell 编码等
│   └── git-and-release.md           # 托管选择、凭证、打包、发布前脱敏
└── templates/
    ├── CLAUDE.md                    # 固件项目规则模板（含启用清单与 Change Log）
    ├── check_env.sh                 # 本地工具链与烧录器驱动一键体检（--host/--full/--arch/--probe）
    ├── check_architecture.sh        # 分层依赖与禁堆检查脚本（STM32/GD32/CH32，POSIX sh）
    ├── Makefile.example             # 双构建 Makefile 骨架（支持 ARM / RISC-V 切换）
    ├── fake_bsp.c                   # 最小主机 Fake BSP
    ├── test_example.c               # 配套可运行主机单元测试示例
    └── firmware-ci.yml              # 固件仓库 GitHub Actions CI 模板

examples/minimal-firmware/           # 完整 7 层最小可运行固件骨架（支持 make ci）
```

---

## 这套流程解决什么问题

1. **AI 写的固件能验收**：纯逻辑全部在主机上可测，硬件相关代码被压缩到最薄的 `mcu/` 层。
2. **排障有证据**：用 SWD 读静态变量、抓 HardFault 栈帧、量真实时序，而不是凭空猜测。
3. **改动可追溯**：每个行为变更都写进带日期的变更日志（文件、原因、测试数、HIL 证据）。
4. **不会悄悄跑偏**：分层检查、大小预算、看门狗和复位原因都是自动校验项。
5. **人机协作可控**：范围受控、真实输入验证、如实报告、密钥绝不落库。

---

## 贡献与版本

- 版本变更记录见 [CHANGELOG.md](CHANGELOG.md)。
- 欢迎提交 Issue 或 Pull Request，协作规范与自检命令见 [CONTRIBUTING.md](CONTRIBUTING.md)。

---

## English

A portable Agent Skill for AI-driven MCU firmware development (**STM32, GD32,
and WCH CH32** across **ARM Cortex-M and RISC-V**, bare-metal or FreeRTOS):
layered architecture with enforced boundary checks, trusted vendor SDK
bootstrap, auto-detected ARM/RISC-V toolchain and USB debug probe driver doctor,
deterministic host-side unit tests, HIL debugging over SWD/OpenOCD/WCH-Link,
interrupts/DMA, HardFault forensics, linker budgets, Bootloader/OTA,
protocol-first docs, and release gates. Copy `skill/mcu-firmware/` into your
agent's skills directory, start from `SKILL.md`, and load references on demand.

## License

MIT — see [LICENSE](LICENSE).
