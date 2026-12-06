---
name: mcu-firmware
description: AI-driven workflow for MCU firmware (STM32 / ARM Cortex-M, bare-metal or FreeRTOS) with layered architecture, host unit tests, SWD/OpenOCD HIL debugging, interrupts/DMA, HardFault analysis, linker budgets, protocol-first docs, and release gates. Use when developing or debugging STM32/Cortex-M firmware, adding a driver or service, designing a binary/serial protocol, troubleshooting HardFault/watchdog/low-power/DMA issues, or setting up an AI-friendly embedded repo. 适用于 STM32/Cortex-M 固件开发、驱动/服务编写、主机单元测试、串口协议设计、低功耗/看门狗/中断 DMA/HardFault 排障、OpenOCD 调试与工程规范化。
license: MIT
compatibility: Works with Claude Code, Codex, Cursor, Antigravity, and other Agent Skills compatible tools. Firmware build/debug commands assume arm-none-eabi-gcc, Make, host gcc, and OpenOCD (Linux/macOS/Windows MSYS2 UCRT64).
metadata:
  version: "0.2.2"
  author: Soul454
---

# MCU Firmware Workflow

A repeatable loop for developing embedded firmware with an AI agent. The point is
not "generate code fast" — it is **making AI-generated firmware verifiable**.

## When to use

- Starting a new bare-metal or FreeRTOS MCU project (STM32F1/F4/L4/G4/H7, Cortex-M0+/M3/M4/M7).
- Adding a driver, service or protocol handler to an existing firmware.
- Debugging behavior that only appears on hardware (HardFault, DMA/ISR races,
  sleep, watchdog, timing, modem/4G, sensors).
- Setting up a repository so an AI agent can work in it safely.

## The loop (follow in order, every change)

1. **Recon** — read the project's `CLAUDE.md` / `AGENTS.md`, the protocol doc and
   the change log. Identify the *active* source tree; frozen/legacy trees are
   read-only. On a fresh clone or new machine, run `templates/check_env.sh`
   (`--host` or `--full`) first to verify local toolchain completeness, then run
   the baseline checks (`make doctor`, host tests, target build) before touching
   anything.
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
- **Hardware access only through the BSP.** `service/` must never include HAL or
  CMSIS headers; `mcu/` is the only place that touches registers/HAL.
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
| [templates/check_env.sh](templates/check_env.sh) | Local toolchain completeness checker (`--host` / `--full`) with install & STM32CubeIDE PATH hints |
| [templates/check_architecture.sh](templates/check_architecture.sh) | POSIX shell script enforcing layer boundaries in CI (`--allow-missing` for gradual adoption) |
| [templates/Makefile.example](templates/Makefile.example) | Dual-build Makefile skeleton (host unit tests + `arm-none-eabi-gcc` target + `make ci`) |
| [templates/fake_bsp.c](templates/fake_bsp.c) | Minimal host-side fake BSP with injectable tick and captured UART output |
| [templates/test_example.c](templates/test_example.c) | Runnable standalone host unit test paired with `fake_bsp.c` |
| [templates/firmware-ci.yml](templates/firmware-ci.yml) | GitHub Actions workflow template for architecture check, host tests, and target build |

## Quick checklist: adding a service module

1. `service/<name>/<name>.h` + `.c`; header includes no `stm32*`/`HAL_*`.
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
