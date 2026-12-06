# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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
