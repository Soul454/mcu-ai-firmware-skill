---
name: mcu-firmware
description: AI-driven workflow for MCU firmware (STM32, GD32, WCH CH32; ARM Cortex-M & RISC-V, bare-metal or FreeRTOS) with layered architecture, vendor SDK bootstrap, auto toolchain & probe/driver doctor, host unit tests, SWD/WCH-Link HIL debugging, DMA/HardFault analysis, linker budgets, and release gates. Use when developing or debugging STM32/GD32/CH32 firmware, setting up an embedded repo, or fixing HardFault/DMA/watchdog/driver issues. 适用于 STM32/GD32/沁恒 CH32 固件开发、国产芯片移植、驱动与协议编写、主机单测、工具链与烧录器驱动自检、HardFault/DMA/低功耗排障与工程规范化。
license: MIT
compatibility: Works with Claude Code, Codex, Cursor, Antigravity, and other Agent Skills compatible tools. Firmware build/debug assumes arm-none-eabi-gcc (ARM Cortex-M) or riscv-none-elf-gcc / MounRiver GCC (RISC-V), Make, host gcc, and OpenOCD / wlink (Linux/macOS/Windows MSYS2 UCRT64).
metadata:
  version: "0.3.0"
  author: Soul454
---

# MCU Firmware Workflow

A repeatable loop for developing embedded firmware with an AI agent. The point is
not "generate code fast" — it is **making AI-generated firmware verifiable**.

## When to use

- Starting a new bare-metal or FreeRTOS MCU project:
  - **STM32** (`STM32F1/F4/L4/G4/G0/H7`, ARM Cortex-M0+/M3/M4/M7)
  - **GD32** (`GD32F/E/L` ARM Cortex-M, `GD32VF` RISC-V)
  - **WCH CH32** (`CH32F` ARM Cortex-M3, `CH32V/X/L` QingKe RISC-V)
- Adding a driver, service or protocol handler to an existing firmware, or porting business logic across STM32 / GD32 / CH32.
- Debugging behavior that only appears on hardware (HardFault, DMA/ISR races,
  sleep, watchdog, timing, modem/4G, sensors).
- Setting up a repository so an AI agent can work in it safely.

## The loop (follow in order, every change)

1. **Recon & Bootstrap** — read the project's `CLAUDE.md` / `AGENTS.md`, the
   protocol doc and the change log. Identify the *active* source tree;
   frozen/legacy trees are read-only.
   - **New project SDK bootstrap**: first inspect the workspace and ask whether
     the user already has a CubeMX / MounRiver / Keil starter project or vendor
     SDK. If not: (1) pull only from the official vendor SDK whitelist in
     [references/gd32-and-ch32.md](references/gd32-and-ch32.md); (2) otherwise
     reuse local IDE SDK caches, or implement & verify all upper 6 layers with
     host unit tests first and wire `mcu/` once the vendor SDK is supplied.
   - **Environment & probe doctor**: run `templates/check_env.sh --arch auto`
     (`--host` or `--full`) to auto-detect ARM vs RISC-V and verify local
     toolchain completeness; before flashing or HIL debugging, also pass
     `--probe` to verify USB debug probe connection and OS driver health. Then
     run baseline checks (`make doctor`, host tests, target build) before
     touching anything.
2. **Reproduce** — get a deterministic repro. For logic bugs, write a host test
   that fails. For hardware bugs, capture real evidence (SWD memory, bus frames,
   measured timing). Never fix a bug you cannot reproduce.
3. **Design** — decide which layer owns the change. Keep hardware access behind
   `bsp/`; pure logic must be host-testable. Write the wire format down before
   implementing it.
4. **Implement + host test** — add/extend a host test binary covering the new
   behavior, including edge cases and at least one regression test for the bug.
5. **Build target** — cross-compile with the project's flags; check size/layout
   budgets. Warnings are errors.
6. **HIL verify** — flash the real board, observe the actual behavior, and keep
   the evidence (frame counts, timing, SWD reads). Re-flash variants must be
   explicit about configuration retention.
7. **Document** — update the protocol doc, README and the dated change log in the
   same change. Record test counts and HIL evidence.
8. **Commit / release** — only when the gates pass. Clean up all temporary
   debug probes, scratch scripts, and stray binaries before staging; stage by
   explicit path (never blind `git add .`). Never commit credentials or build
   outputs. Sanitize before publishing anything outside the project.

## Hard rules

- **One source of truth per fact.** If the protocol doc, README and code disagree,
  fix all of them in the same change.
- **Host tests are mandatory for logic.** Parsers, state machines, packing,
  scaling, scheduling: all must run on the PC with no hardware.
- **Hardware access only through the BSP.** `service/` must never include vendor
  HAL/SDK (`stm32*`, `gd32*`, `ch32*`), CMSIS, or `core_riscv.h` headers; `mcu/`
  is the only place that touches registers/HAL.
- **No dynamic allocation** outside `mcu/` (i.e. none in `app/`, `service/`,
  `driver/`, `common/`, `bsp/`, `config/`) unless the project explicitly
  documents and budgets it. Prefer static pools.
- **Verify with the real input path.** Synthetic events and direct function calls
  can pass while the real button, serial line or radio path fails. Test with
  physical inputs, real bus traffic, and real power cycles.
- **Evidence over inference.** "The device must be asleep" is not evidence; a SWD
  read of the backup registers or an RTC alarm target is.
- **Scope discipline.** Do what was asked, at the layer that was asked. Do not add
  unrequested UI text, features, refactors or "nice to have" hints.
- **Report faithfully.** State test counts, failures, skipped steps and HIL gaps
  plainly. Never claim verification that did not run.
- **Keep the repository spotless (test isolation & zero leftovers).** All
  unit tests and fakes live strictly under `test/` — never drop `test_*.c`,
  `fake_*.c`, temporary `printf` probes, `#if 0` debug bypasses, or scratch
  scripts into production layers (`app/`, `service/`, `driver/`, `bsp/`,
  `common/`, `config/`, `mcu/`). Put throwaway artifacts in `build/` or the OS
  temp dir, remove them after verification, and check `git status` + `git diff`
  before every commit.
- **Secrets never enter the repo.** Broker passwords, tokens, private keys and
  per-device credentials stay out of code, docs and commit messages. When a
  credential is already committed, flag it and plan rotation.

## Reference map (load only what you need)

| File | Use it for |
|------|------------|
| [references/layered-architecture.md](references/layered-architecture.md) | Layer boundaries, dependency matrix, BSP pattern, init order, main-loop shape |
| [references/gd32-and-ch32.md](references/gd32-and-ch32.md) | GD32 & WCH CH32 (ARM/RISC-V) integration, official SDK whitelist bootstrap, probe drivers, quick-start prompt |
| [references/build-and-ci.md](references/build-and-ci.md) | Host + target Makefiles, flags, layout/size budgets, CI gates |
| [references/host-testing.md](references/host-testing.md) | Test structure, hardware fakes, tick injection, determinism |
| [references/hil-debugging.md](references/hil-debugging.md) | OpenOCD/SWD recipes, static-state forensics, timing, common traps |
| [references/interrupts-and-dma.md](references/interrupts-and-dma.md) | ISR rules, PRIMASK critical sections, SPSC ring buffer, UART IDLE+DMA, M7 DCache, NVIC |
| [references/hardfault-debugging.md](references/hardfault-debugging.md) | Cortex-M stack frame capture, CFSR/HFSR table, OpenOCD/GDB/`addr2line` workflows |
| [references/linker-and-memory.md](references/linker-and-memory.md) | `.ld` memory layout, reserved config page, stack analysis, ELF size/symbol gates |
| [references/rtos-freertos.md](references/rtos-freertos.md) | Layered testability with FreeRTOS, `FromISR`/priority traps, static allocation, watermarks |
| [references/bootloader-and-ota.md](references/bootloader-and-ota.md) | A/B Flash layout, image header/CRC, safe `VTOR`/MSP jump, trial-boot rollback |
| [references/protocol-design.md](references/protocol-design.md) | Binary framing, endianness, CRC, versioned config records |
| [references/power-and-reliability.md](references/power-and-reliability.md) | Watchdogs, Standby (`PWR SBF`/BKP), RTC alarms, low-voltage protection |
| [references/change-log-and-docs.md](references/change-log-and-docs.md) | Change-log bullet format, doc structure, AI project rules |
| [references/bringup-and-review.md](references/bringup-and-review.md) | New-board bring-up, static analysis (`-fanalyzer`/`cppcheck`), code review, build version fingerprint & self-test |
| [references/windows-toolchain.md](references/windows-toolchain.md) | MSYS2, Python venv, PowerShell encoding, PID traps |
| [references/git-and-release.md](references/git-and-release.md) | Hosting choice, credentials, packaging, pre-publish sanitization |

## Templates

| File | Use it for |
|------|------------|
| [templates/CLAUDE.md](templates/CLAUDE.md) | Project-level AI rules template (copy to firmware repo root and fill placeholders) |
| [templates/check_env.sh](templates/check_env.sh) | Local toolchain & probe/driver doctor (`--host` / `--full`, `--arch auto|arm|riscv`, `--probe`) |
| [templates/check_architecture.sh](templates/check_architecture.sh) | POSIX shell script enforcing layer boundaries in CI (`stm32*`/`gd32*`/`ch32*`/`core_cm`/`core_riscv`, `--allow-missing`) |
| [templates/Makefile.example](templates/Makefile.example) | Dual-build Makefile skeleton (host unit tests + `TARGET_ARCH=arm|riscv` cross-build + `make ci`) |
| [templates/fake_bsp.c](templates/fake_bsp.c) | Minimal host-side fake BSP with injectable tick and captured UART output |
| [templates/test_example.c](templates/test_example.c) | Runnable standalone host unit test paired with `fake_bsp.c` |
| [templates/firmware-ci.yml](templates/firmware-ci.yml) | GitHub Actions workflow template for architecture check, host tests, and target build |

## Quick checklist: adding a service module

1. `service/<name>/<name>.h` + `.c`; header includes no `stm32*`/`gd32*`/`ch32*`/`HAL_*`/`core_riscv.h`.
2. Talk to hardware only through `bsp/hw_platform.h` functions.
3. Add the include path and source to the target Makefile.
4. Add the source to the host Makefile if it is host-testable.
5. Call `<name>_init()` from `service/service_init.c` in dependency order.
6. Add a host test binary; cover happy path, bounds, bad input, retry/timeout.
7. Update the project rules doc, protocol doc (if it has a wire format) and the
   dated change log.

## Quick checklist: fixing a hardware bug

1. Reproduce on hardware; capture the failing state before changing code.
2. Read the relevant static variables over SWD (`.bss` addresses in the `.map`).
3. Decide whether the fault is logic (make a host test) or timing/electrical
   (change the hardware interaction, then measure).
4. Fix the smallest thing that explains the evidence.
5. Re-run host tests, re-flash, and prove the fix with the same measurement that
   showed the bug.
6. Add the regression test and document the root cause.

## Anti-patterns

- Blind retries, `while(1)` delays, and "wait a bit longer" as a fix.
- Inferring device state from a PC/UI indicator instead of the device itself.
- Testing only through the happy-path API while the real transport/driver path
  differs.
- Growing RAM/Flash silently; always check the size report.
- Updating code without updating the docs that other agents rely on.
- Publishing a skill, demo or repo that still contains customer names, internal
  hosts, credentials or proprietary protocol details.
