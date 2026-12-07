# GD32 & WCH CH32 Guide (ARM Cortex-M & RISC-V)

How to apply the 7-layer firmware workflow to domestic MCUs — **GigaDevice GD32**
(`GD32F` / `GD32E` / `GD32L` ARM Cortex-M and `GD32VF` RISC-V) and **WCH CH32**
(`CH32F` ARM Cortex-M and `CH32V` / `CH32X` / `CH32L` QingKe RISC-V) — while
keeping `app/`, `service/`, `driver/`, `bsp/`, `common/`, and `config/` 100%
vendor-neutral and host-testable.

---

## 1. Project Bootstrap Flow (Getting the Vendor SDK Safely)

Before writing MCU-specific code in `mcu/`, follow this strict priority order:

1. **Inspect & ask first** — scan the workspace for existing project files
   (`.ioc`, `.wvproj`, `.uvprojx`, `Makefile`, `mcu/`) and ask whether the user
   already has a CubeMX / MounRiver / Keil starter project or vendor SDK.
2. **Priority 1 — Official trusted SDK whitelist** — if starting from scratch,
   pull only from official vendor repositories or official download pages below
   (never grab unverified third-party forks blindly):

| Vendor & Family | Core | Official SDK / Starter Source | Notes |
|---|---|---|---|
| **STM32** (`F1/F4/L4/G4/G0/H7`) | ARM Cortex-M | `https://github.com/STMicroelectronics/STM32CubeF1` (replace `F1` with `F4`/`L4`/`G4`/`G0`/`H7`) | Official HAL/LL, CMSIS, startup & linker examples |
| **WCH CH32V / CH32F** (`CH32V003/V20x/V30x/F10x/F20x`) | QingKe RISC-V / Cortex-M3 | `https://github.com/openwch` (`ch32v003`, `ch32v20x`, `ch32v307`, `ch32f103`, `ch32f20x`, `ch32x035`, `ch32l103`) | Official WCH EVT packages (headers, startup, `.ld`, examples) |
| **WCH CH32V (lightweight C)** | QingKe RISC-V | `https://github.com/cnlohr/ch32fun` | Widely used open-source minimal Make-friendly framework for CH32V |
| **GigaDevice GD32** (`GD32F10x/F30x/F4xx/E23x/VF103`) | Cortex-M3/M4/M23 / RISC-V | `https://www.gigadevice.com/products/microcontrollers` (official Firmware Library & AddOn packs) | Download the exact series Firmware Library zip matching chip Flash/package |

3. **Priority 2 — Local IDE cache reuse or host-first development**:
   - If the user already installed STM32CubeMX (`~/STM32Cube/Repository/`) or
     MounRiver Studio, reuse the local cached vendor headers, startup assembly,
     and linker script directly.
   - If the vendor SDK or hardware board is not ready yet, **do not block**:
     implement `app/`, `service/`, `driver/`, `bsp/`, `common/`, `config/`, and
     `test/` first and pass 100% of host unit tests (`make test` + `make arch`).
     Drop the vendor SDK into `mcu/` and wire `mcu/hw_platform_impl.c` once
     available.

---

## 2. Architecture & Toolchain Matrix

| Chip Series | Core | `TARGET_ARCH` | Cross Compiler (`CROSS_PREFIX`) | Typical `MCU` Flags | Typical Probe / Flasher |
|---|---|---|---|---|---|
| `STM32F1/F4/L4/G4/G0/H7` | Cortex-M0+/M3/M4F/M7 | `arm` | `arm-none-eabi-` | `-mcpu=cortex-m4 -mthumb -mfpu=fpv4-sp-d16 -mfloat-abi=hard` | ST-Link / DAPLink / J-Link + `openocd` |
| `GD32F10x` / `CH32F10x` | Cortex-M3 | `arm` | `arm-none-eabi-` | `-mcpu=cortex-m3 -mthumb` | DAPLink / ST-Link / WCH-LinkE (ARM mode) + `openocd` |
| `GD32F30x` / `GD32F4xx` | Cortex-M4F | `arm` | `arm-none-eabi-` | `-mcpu=cortex-m4 -mthumb -mfpu=fpv4-sp-d16 -mfloat-abi=hard` | DAPLink / J-Link / ST-Link + `openocd` |
| `GD32E23x` | Cortex-M23 | `arm` | `arm-none-eabi-` | `-mcpu=cortex-m23 -mthumb` | DAPLink / J-Link + `openocd` |
| `CH32V20x` / `CH32V30x` / `GD32VF103` | RV32IMAC (FPU optional on V307) | `riscv` | `riscv-none-elf-` / `riscv-wch-elf-` / `riscv-none-embed-` | `-march=rv32imac -mabi=ilp32` (or `rv32imacf` / `ilp32f`) | WCH-LinkE (RV mode) + `wlink` / WCH OpenOCD |
| `CH32V003` | RV32EC (2 KB RAM / 16 KB Flash) | `riscv` | `riscv-none-elf-` / `riscv-wch-elf-` / `riscv-none-embed-` | `-march=rv32ec -mabi=ilp32e` | WCH-LinkE (RV mode, 1-wire SDI) + `wlink` |

Run `templates/check_env.sh --arch auto --full` to auto-detect ARM vs RISC-V
from the project tree and verify compiler availability. Add `--probe` before
flashing or HIL debugging to check USB probe presence and driver health.

---

## 3. Layer Isolation Rules for GD32 & CH32

`templates/check_architecture.sh` enforces that **only `mcu/`** may include:

- `stm32*` / `HAL_*` / `core_cm*` / `cmsis_*`
- `gd32*` (e.g. `gd32f10x.h`, `gd32f30x.h`, `gd32f4xx.h`, `gd32vf103.h`)
- `ch32*` (e.g. `ch32f10x.h`, `ch32v00x.h`, `ch32v20x.h`, `ch32v30x.h`, `ch32fun.h`)
- `core_riscv.h`

All upper layers (`app/`, `service/`, `driver/`, `bsp/`, `common/`, `config/`)
talk to peripherals solely through `bsp/hw_platform.h`. Swapping an existing
product from STM32 to GD32 or CH32 therefore means rewriting only `mcu/` and the
target linker/Makefile settings while keeping all business logic and host unit
tests intact.

---

## 4. GD32 Practical Traps (STM32 Migration Checklist)

Even when a GD32 package is pin-compatible with STM32, treat it as a distinct
MCU in `mcu/`:

- **Higher max clock & zero-wait Flash**: e.g., `GD32F103` runs up to 108 MHz
  (vs 72 MHz on `STM32F103`) and executes from internal Flash faster; soft
  `for`-loop delays break — always use hardware timers or SysTick/DWT via `bsp/`.
- **Clock & peripheral registers**: use GD32's own `rcu_*` / `gpio_*` / `usart_*`
  firmware library rather than assuming STM32 HAL register bits match 1:1
  (especially I2C, ADC calibration, FMC Flash wait/erase timing, and Backup/RTC).
- **Startup & linker script**: match exact Flash/SRAM size and vector table from
  the GigaDevice Firmware Library for the specific part suffix.

---

## 5. WCH CH32 Practical Traps (RISC-V & Small-RAM Checklist)

- **WCH fast interrupt attribute**: MounRiver GCC supports
  `__attribute__((interrupt("WCH-Interrupt-fast")))` (hardware push/pop), while
  generic upstream `riscv-none-elf-gcc` may reject `"WCH-Interrupt-fast"` and
  require standard `__attribute__((interrupt))` (or disabling HPE in `INTSYSCR`).
  Keep ISR attributes confined to `mcu/` and verify the disassembly on target
  compiler changes.
- **Tiny RAM/Flash budgets (e.g. CH32V003: 2 KB RAM / 16 KB Flash)**:
  - Never pull `printf`/`snprintf` or floating-point formatting into small-RAM
    builds; use fixed-size static buffers and integer math in `common/`.
  - Check `.map` + `size` output (`-Wl,--print-memory-usage`) on every build and
    explicitly budget ISR + call stack depth (`-fstack-usage`).
- **1-wire SDI debug pin (`PD1` / `SWIO` on CH32V003)**: avoid remapping or
  reconfiguring `SWIO` immediately after reset; leave a brief boot window or
  use `wlink sdi-print` / `wlink erase` recovery procedure if locked out.
- **WCH-LinkE mode mismatch (most common pitfall)**:
  - **Blue LED OFF** = **RISC-V mode** (for `CH32V` / `CH32X` / `CH32L`).
  - **Blue LED ON** = **ARM DAP mode** (for `CH32F` / `GD32F` / `STM32`).
  - If `wlink status` or OpenOCD fails to detect the chip, verify the mode LED
    first before suspecting wiring.

---

## 6. Debug Probe & Driver Troubleshooting (`--probe`)

Run `templates/check_env.sh --arch auto --probe` before first flash:

| Probe | USB VID | Common Failure | Fix |
|---|---|---|---|
| **ST-Link V2/V3** | `0483` | Yellow bang in Windows Device Manager or OpenOCD `LIBUSB_ERROR_NOT_SUPPORTED` | Install `STSW-LINK009` driver (or switch interface to WinUSB via Zadig for OpenOCD) |
| **WCH-Link / LinkE** | `1A86` (`PID 8010/8012`) | `wlink` cannot open device or wrong mode | Install WCH-Link driver from MounRiver Studio (or WinUSB via Zadig for `wlink` CLI); verify RV vs ARM mode LED |
| **CMSIS-DAP / DAPLink** | `0D28` / `C251` | Permission denied on Linux or busy COM/HID port | Add `/etc/udev/rules.d` rules + `plugdev` group on Linux; close serial monitors/IDEs holding the probe |
| **J-Link** | `1366` | OpenOCD cannot claim J-Link USB | Use SEGGER J-Link tools directly or install WinUSB on a dedicated interface if using OpenOCD |
| **WSL Users** | — | Probe visible in Windows but missing in WSL `lsusb` | Forward via `usbipd list` + `usbipd attach --wsl`, or run flash/probe commands from Windows MSYS2 / Git Bash / PowerShell |

---

## 7. Quick-Start Prompt Template (Giving Requirements + Hardware Info to AI)

Copy and fill in the blanks when starting a new STM32 / GD32 / CH32 project:

```text
请按 mcu-firmware-skill 的 7 层架构开发一个固件项目：
- 目标芯片：<例如 STM32F103C8T6 / GD32F303RCT6 / CH32V307VCT6 / CH32V003F4P6>
- 现有工程或原厂 SDK：<有则填目录路径；无则写“暂无，请按官方白名单指引准备，或先完成上层逻辑与主机单测”>
- 硬件资料与引脚：<粘贴关键引脚分配、外设/传感器型号、通信协议文档路径>
- 功能需求：<用 3–5 条写清核心功能、时序/功耗要求与验收标准>
- 第一步请先运行 check_env.sh --arch auto（上板前加 --probe）核对本机编译器与烧录器驱动状态，再输出分层设计方案。
```
