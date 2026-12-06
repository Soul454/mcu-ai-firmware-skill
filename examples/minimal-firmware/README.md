# Minimal Layered Firmware Starter (`examples/minimal-firmware`)

这是一个**可直接复制作为新项目起点**的最小 7 层 MCU 固件骨架示例，无需任何硬件即可在 PC 上一键跑通架构边界门禁和主机单元测试。

## 目录结构

```text
examples/minimal-firmware/
├── config/app_config.h       # 纯宏常量（零依赖）
├── common/ring_buffer.h/.c   # 零依赖通用算法
├── bsp/hw_platform.h         # 纯头文件硬件抽象接口（禁止放 .c）
├── driver/sensor_stub.h/.c   # 外设驱动（仅通过 bsp/ 访问硬件）
├── service/heartbeat.h/.c    # 业务逻辑（零 HAL/CMSIS 依赖，100% 主机可测）
├── app/main.c                # 主循环编排
├── mcu/hw_platform_impl.c    # 唯一允许调用 HAL/CMSIS 的层（上板时替换此处实现）
├── test/fake_bsp.c           # 主机侧可注入 Fake BSP
├── test/test_firmware.c      # 覆盖 common + driver + service 的主机单元测试
└── Makefile                  # 支持 make arch / make test / make ci
```

## 快速体验

在 Linux / macOS / Windows MSYS2 UCRT64（或 WSL）下运行：

```bash
cd examples/minimal-firmware
make ci
```

期望输出：
1. `architecture: all checks passed`（7 层依赖边界与禁堆检查全部通过）
2. `PASS 28 / 28`（全部主机单元测试通过）

## 作为你自己的新项目起点

1. 将本目录复制到你的新仓库，并把 `skill/mcu-ai-firmware/templates/CLAUDE.md` 与 `check_architecture.sh` 一并复制过去。
2. 按 `skill/mcu-ai-firmware/templates/Makefile.example` 补齐 `arm-none-eabi-gcc` 目标板编译规则与链接脚本。
3. 将 `mcu/hw_platform_impl.c` 中的占位实现替换为你的 STM32/Cortex-M HAL 调用，保持 `service/` 与 `driver/` 不变。
