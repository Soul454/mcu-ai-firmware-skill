# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.3.0] - 2026-12-07

### Added
- Native multi-vendor support for **GigaDevice GD32** (`GD32F/E/L` ARM Cortex-M & `GD32VF` RISC-V) and **WCH CH32** (`CH32F` ARM Cortex-M3 & `CH32V/X/L` QingKe RISC-V) alongside STM32.
- `skill/mcu-firmware/references/gd32-and-ch32.md`: practical integration guide covering official trusted vendor SDK whitelist sources, local IDE cache reuse / host-first fallback, GD32 migration traps, CH32V RISC-V fast-interrupt / small-RAM / WCH-LinkE mode pitfalls, USB debug probe driver troubleshooting, and a copy-paste quick-start prompt template.
- `check_env.sh` enhancements:
  - `--arch auto|arm|riscv` and `--project-dir <dir>` to auto-detect project architecture (ARM Cortex-M vs RISC-V) and check `riscv-none-elf-*` / `riscv-wch-elf-*` / `riscv-none-embed-*` plus `wlink` / `openocd`.
  - `--probe` to inspect connected USB debug probes (ST-Link, WCH-Link/LinkE, CMSIS-DAP/DAPLink, J-Link) and OS driver health across Windows (PnP status), WSL (`lsusb` + Windows interop), Linux (`lsusb` + `udev`), and macOS (`system_profiler`), plus read-only `wlink status` when available.
- `Makefile.example`: `TARGET_ARCH ?= arm` (`arm` / `riscv`) and `CROSS_PREFIX` switching with preset `MCU` flags for STM32, GD32F/E, CH32F, CH32V20x/V30x/GD32VF103 (`rv32imac`), and CH32V003 (`rv32ec`).

### Changed
- `skill/mcu-firmware/templates/check_architecture.sh`: extended vendor/core header boundary checks to block direct `gd32*`, `ch32*`, and `core_riscv.h` includes outside `mcu/`.
- `skill/mcu-firmware/SKILL.md`: bumped to `v0.3.0`, added STM32/GD32/CH32 triggers, formalized Step 1 Recon & SDK Bootstrap flow (ask for existing project/SDK first -> official trusted SDK whitelist -> local cache reuse or host-first unit testing), and indexed `references/gd32-and-ch32.md`.
- `.github/workflows/ci.yml`: added `--arch auto/riscv`, `--probe`, project auto-detection tests, and `gd32f10x.h` / `ch32v30x.h` / `core_riscv.h` negative architecture-gate tests.
- Updated `README.md` with GD32/CH32 toolchain table, prompt examples, and directory index.

## [0.2.2] - 2026-12-06

### Added
- `skill/mcu-firmware/templates/check_env.sh` (`100755`, POSIX sh): one-command local toolchain doctor (`--host` / `--full`) checking host compilers, ARM Cortex-M cross-toolchain, OpenOCD/GDB/cppcheck, and printing OS/STM32CubeIDE install & PATH hints.
- `make doctor` target in `examples/minimal-firmware/Makefile` wired into `make ci` (`doctor -> arch -> test`).

### Changed
- Updated `SKILL.md` Recon step and Templates index, `.github/workflows/ci.yml`, and `README.md` to run and document `check_env.sh` on fresh clones.

## [0.2.1] - 2026-12-06

### Changed
- Renamed repository and skill from `mcu-ai-firmware-skill` / `mcu-ai-firmware` to `mcu-firmware-skill` / `mcu-firmware` (`skill/mcu-firmware/SKILL.md`) for cleaner discovery and concise naming.

## [0.2.0] - 2026-12-06

### Added
- `.gitattributes` to enforce LF line endings on shell scripts, Makefiles, C sources, and Markdown files across Windows/Linux/macOS.
- New core & advanced embedded references:
  - `skill/mcu-ai-firmware/references/interrupts-and-dma.md`
  - `skill/mcu-ai-firmware/references/hardfault-debugging.md`
  - `skill/mcu-ai-firmware/references/linker-and-memory.md`
  - `skill/mcu-ai-firmware/references/rtos-freertos.md`
  - `skill/mcu-ai-firmware/references/bootloader-and-ota.md`
  - `skill/mcu-ai-firmware/references/bringup-and-review.md`
- Runnable project templates:
  - `skill/mcu-ai-firmware/templates/fake_bsp.c`
  - `skill/mcu-ai-firmware/templates/test_example.c`
  - `skill/mcu-ai-firmware/templates/Makefile.example`
  - `skill/mcu-ai-firmware/templates/firmware-ci.yml`
- Complete starter example project `examples/minimal-firmware/` implementing all 7 layers (`app`, `service`, `driver`, `bsp`, `common`, `config`, `mcu`) with host unit tests and `make ci` gate.
- Repository self-check GitHub Actions workflow (`.github/workflows/ci.yml`), `CHANGELOG.md`, and `CONTRIBUTING.md`.

### Changed
- Updated `skill/mcu-ai-firmware/SKILL.md` frontmatter with `license`, `compatibility`, `metadata.version`, and bilingual trigger keywords; indexed all references and templates with standard relative Markdown links.
- Hardened `skill/mcu-ai-firmware/templates/check_architecture.sh` (executable mode `100755`, POSIX/BSD grep compatibility, `--help`, `--allow-missing`, CMSIS and `driver/` HAL/reverse-dependency checks).
- Updated `skill/mcu-ai-firmware/templates/CLAUDE.md` with an adoption checklist, consistent `driver/` dependency rules, and a `## Change Log` section.
- Expanded `.gitignore` for additional embedded build artifacts (`*.lst`, `*.su`, `*.cyclo`, `compile_commands.json`) and secret files (`.env*`, `*.pem`, `*.key`).
- Expanded `README.md` with Windows/Linux/macOS install commands, prerequisites, prompt examples, and full directory index.

### Fixed
- Corrected STM32 IWDG startup sequence in `power-and-reliability.md` and `hil-debugging.md` (added mandatory `IWDG_KR = 0x5555` unlock and documented STM32F1/F4/L4 family differences).
- Added hardware `PWR` Standby/Wakeup flag checks (`SBF`/`WUF`) alongside backup-register magic for Standby wake discrimination.
- Fixed out-of-bounds buffer read and field overlap in `host-testing.md` protocol packing example.
- Completed target Makefile example in `build-and-ci.md` (`-MMD -MP`, `--specs=nano.specs`, `.bin` objcopy rule, core-specific `MCU` notes).
- Clarified RS485 DE deassertion on UART `TC` (not `TXE`) in `layered-architecture.md` and strict-aliasing-safe float serialization via `memcpy` in `protocol-design.md`.

## [0.1.0] - 2026-11-10

### Added
- Initial release of `mcu-ai-firmware` Agent Skill (`SKILL.md`, 9 core reference guides, `templates/CLAUDE.md`, `templates/check_architecture.sh`, `README.md`, `AGENTS.md`, `LICENSE`).
