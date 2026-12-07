#!/bin/sh
# Verify local embedded firmware toolchain completeness and optional debug probe/driver health.
#
# Usage:
#   ./check_env.sh [OPTIONS]
#
# Options:
#   --host                  Require host build/test tools (git, make, gcc/clang);
#                           report cross/debug tools as informational warnings (default).
#   --full                  Require both host tools and target cross-compilation tools
#                           for the selected/detected MCU architecture.
#   --arch <auto|arm|riscv> Target MCU architecture (default: auto).
#                           - auto:  inspect project files (STM32/GD32F/CH32F -> arm;
#                                    CH32V/CH32X/GD32VF -> riscv; fallback -> arm).
#                           - arm:   ARM Cortex-M (STM32, GD32F/E/L, CH32F).
#                           - riscv: RISC-V (WCH CH32V/CH32X/CH32L, GD32VF).
#   --project-dir <dir>     Project directory to inspect when --arch auto is used (default: .).
#   --probe                 Check connected hardware debug probes and OS driver health
#                           (ST-Link, WCH-Link/LinkE, CMSIS-DAP/DAPLink, J-Link).
#   -h, --help              Show this help message and exit.
#
# Exit codes:
#   0  All required tools for the selected mode are available (and no broken probe driver found).
#   1  Missing required tools, broken probe driver detected under --probe, or invalid arguments.
#
# Compatibility: POSIX sh (Linux, macOS, Windows MSYS2 UCRT64, Git Bash, WSL).
set -u

usage() {
    cat <<'EOF'
Usage: check_env.sh [--host | --full] [--arch auto|arm|riscv] [--project-dir DIR] [--probe]

Verify local toolchain completeness (and optional hardware probe/driver health)
for MCU firmware development (STM32 / GD32 / WCH CH32):
  --host                  Check host unit-test & architecture gate tools (default).
                          Cross-compile and debug tools are reported as informational.
  --full                  Require both host tools and target cross-compilation toolchain.
  --arch auto|arm|riscv   Select target architecture (default: auto).
                          auto inspects project files and falls back to arm.
  --project-dir DIR       Directory inspected by --arch auto (default: current directory).
  --probe                 Check connected USB debug probes and driver health
                          (ST-Link, WCH-Link/LinkE, CMSIS-DAP/DAPLink, J-Link).
  -h, --help              Show this help message and exit.

Examples:
  ./check_env.sh
  ./check_env.sh --host --arch auto
  ./check_env.sh --full --arch arm
  ./check_env.sh --full --arch riscv
  ./check_env.sh --host --arch auto --probe
EOF
}

MODE="host"
ARCH_REQ="auto"
PROJECT_DIR="."
CHECK_PROBE=0

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        --host)
            MODE="host"
            shift
            ;;
        --full)
            MODE="full"
            shift
            ;;
        --arch)
            if [ $# -lt 2 ]; then
                echo "check_env: --arch requires an argument (auto|arm|riscv)" >&2
                exit 1
            fi
            case "$2" in
                auto|arm|riscv)
                    ARCH_REQ="$2"
                    ;;
                *)
                    echo "check_env: invalid --arch '$2' (expected auto, arm, or riscv)" >&2
                    exit 1
                    ;;
            esac
            shift 2
            ;;
        --arch=*)
            arch_val=${1#--arch=}
            case "$arch_val" in
                auto|arm|riscv)
                    ARCH_REQ="$arch_val"
                    ;;
                *)
                    echo "check_env: invalid --arch '$arch_val' (expected auto, arm, or riscv)" >&2
                    exit 1
                    ;;
            esac
            shift
            ;;
        --project-dir)
            if [ $# -lt 2 ]; then
                echo "check_env: --project-dir requires a directory path" >&2
                exit 1
            fi
            PROJECT_DIR="$2"
            shift 2
            ;;
        --project-dir=*)
            PROJECT_DIR=${1#--project-dir=}
            shift
            ;;
        --probe)
            CHECK_PROBE=1
            shift
            ;;
        *)
            echo "check_env: unknown option '$1' (use --help)" >&2
            exit 1
            ;;
    esac
done

if [ ! -d "$PROJECT_DIR" ]; then
    echo "check_env: project directory '$PROJECT_DIR' does not exist" >&2
    exit 1
fi

ARCH="$ARCH_REQ"
ARCH_REASON="explicit"

detect_arch() {
    dir=$1

    # 1) Explicit TARGET_ARCH / compiler prefix in project Makefile
    if [ -f "$dir/Makefile" ]; then
        if grep -Eiq '^[[:space:]]*TARGET_ARCH[[:space:]]*(\?=|:=|=)[[:space:]]*riscv' "$dir/Makefile" 2>/dev/null \
            || grep -Eiq 'riscv-(none|wch)-|-march=rv32' "$dir/Makefile" 2>/dev/null; then
            ARCH="riscv"
            ARCH_REASON="auto-detected from Makefile"
            return 0
        fi
        if grep -Eiq '^[[:space:]]*TARGET_ARCH[[:space:]]*(\?=|:=|=)[[:space:]]*arm' "$dir/Makefile" 2>/dev/null \
            || grep -Eiq 'arm-none-eabi|-mcpu=cortex-m' "$dir/Makefile" 2>/dev/null; then
            ARCH="arm"
            ARCH_REASON="auto-detected from Makefile"
            return 0
        fi
    fi

    # 2) MCU layer headers/sources (strongest hardware signal)
    if [ -d "$dir/mcu" ]; then
        if grep -rEiq '(ch32v|ch32x|ch32l|gd32vf|core_riscv)' "$dir/mcu" 2>/dev/null; then
            ARCH="riscv"
            ARCH_REASON="auto-detected from mcu/ sources"
            return 0
        fi
        if grep -rEiq '(stm32|gd32[efglh]|ch32f|core_cm)' "$dir/mcu" 2>/dev/null; then
            ARCH="arm"
            ARCH_REASON="auto-detected from mcu/ sources"
            return 0
        fi
    fi

    # 3) IDE project metadata in project root (depth 2, excluding .git/build)
    if find "$dir" -maxdepth 2 \( -name '.git' -o -name 'build' \) -prune -o -name '*.wvproj' -print 2>/dev/null | grep -q .; then
        ARCH="riscv"
        ARCH_REASON="auto-detected from MounRiver .wvproj"
        return 0
    fi
    if find "$dir" -maxdepth 2 \( -name '.git' -o -name 'build' \) -prune -o \( -name '*.ioc' -o -name '*.uvprojx' -o -name '*.uvproj' \) -print 2>/dev/null | grep -q .; then
        ARCH="arm"
        ARCH_REASON="auto-detected from CubeMX/Keil project file"
        return 0
    fi

    # 4) Fallback to ARM Cortex-M for backward compatibility
    ARCH="arm"
    ARCH_REASON="auto fallback (no MCU markers found; defaulting to arm)"
    return 0
}

if [ "$ARCH_REQ" = "auto" ]; then
    detect_arch "$PROJECT_DIR"
fi

missing_required=0
missing_cross=0
missing_optional=0
probe_driver_errors=0

check_tool() {
    label=$1
    cmd=$2
    level=$3  # required | cross | optional

    path=$(command -v "$cmd" 2>/dev/null || true)
    if [ -n "$path" ]; then
        ver=$("$cmd" --version 2>&1 | head -n 1 | tr -d '\r')
        printf 'ok:      %-28s %s (%s)\n' "$label" "$path" "$ver"
        return 0
    fi

    if [ "$level" = "required" ]; then
        printf 'MISSING: %-28s [required]\n' "$label"
        missing_required=$((missing_required + 1))
    elif [ "$level" = "cross" ]; then
        if [ "$MODE" = "full" ]; then
            printf 'MISSING: %-28s [required in --full]\n' "$label"
            missing_required=$((missing_required + 1))
        else
            printf 'warn:    %-28s [not in PATH; required for MCU cross-build]\n' "$label"
        fi
        missing_cross=$((missing_cross + 1))
    else
        printf 'info:    %-28s [optional; not in PATH]\n' "$label"
        missing_optional=$((missing_optional + 1))
    fi
}

echo "=== Host & Workflow Tools (mode: $MODE, arch: $ARCH [$ARCH_REASON]) ==="
check_tool "git" "git" "required"
check_tool "make" "make" "required"
if command -v gcc >/dev/null 2>&1; then
    check_tool "host C compiler" "gcc" "required"
elif command -v clang >/dev/null 2>&1; then
    check_tool "host C compiler" "clang" "required"
else
    check_tool "host C compiler (gcc)" "gcc" "required"
fi

if [ "$ARCH" = "arm" ]; then
    echo ""
    echo "=== ARM Cortex-M Cross-Compilation Toolchain (STM32 / GD32F / CH32F) ==="
    check_tool "arm-none-eabi-gcc" "arm-none-eabi-gcc" "cross"
    check_tool "arm-none-eabi-objcopy" "arm-none-eabi-objcopy" "cross"
    check_tool "arm-none-eabi-size" "arm-none-eabi-size" "cross"
    check_tool "arm-none-eabi-addr2line" "arm-none-eabi-addr2line" "cross"

    echo ""
    echo "=== Hardware Debug & Static Analysis (Optional) ==="
    check_tool "arm-none-eabi-gdb" "arm-none-eabi-gdb" "optional"
    check_tool "openocd" "openocd" "optional"
    check_tool "cppcheck" "cppcheck" "optional"

    if [ "$missing_cross" -gt 0 ]; then
        echo ""
        echo "Hint: arm-none-eabi-* not found in PATH."
        echo "  - Ubuntu / WSL:    sudo apt-get install -y gcc-arm-none-eabi binutils-arm-none-eabi openocd"
        echo "  - macOS Homebrew:  brew install --cask gcc-arm-embedded && brew install open-ocd"
        echo "  - Windows MSYS2:   pacman -S mingw-w64-ucrt-x86_64-arm-none-eabi-gcc mingw-w64-ucrt-x86_64-openocd"
        echo "  - STM32CubeIDE:    add <STM32CubeIDE>/plugins/*gnu-tools-for-stm32*/tools/bin to PATH"
    fi
else
    RISCV_PREFIX=""
    for cand in riscv-none-elf- riscv-wch-elf- riscv-none-embed-; do
        if command -v "${cand}gcc" >/dev/null 2>&1; then
            RISCV_PREFIX="$cand"
            break
        fi
    done
    if [ -z "$RISCV_PREFIX" ]; then
        RISCV_PREFIX="riscv-none-elf-"
    fi

    echo ""
    echo "=== RISC-V Cross-Compilation Toolchain (WCH CH32V / GD32VF) ==="
    check_tool "${RISCV_PREFIX}gcc" "${RISCV_PREFIX}gcc" "cross"
    check_tool "${RISCV_PREFIX}objcopy" "${RISCV_PREFIX}objcopy" "cross"
    check_tool "${RISCV_PREFIX}size" "${RISCV_PREFIX}size" "cross"
    check_tool "${RISCV_PREFIX}addr2line" "${RISCV_PREFIX}addr2line" "cross"

    echo ""
    echo "=== RISC-V Hardware Debug & Static Analysis (Optional) ==="
    check_tool "${RISCV_PREFIX}gdb" "${RISCV_PREFIX}gdb" "optional"
    check_tool "wlink (WCH-Link CLI)" "wlink" "optional"
    check_tool "openocd" "openocd" "optional"
    check_tool "cppcheck" "cppcheck" "optional"

    if [ "$missing_cross" -gt 0 ]; then
        echo ""
        echo "Hint: RISC-V GCC (riscv-none-elf-* / riscv-wch-elf-* / riscv-none-embed-*) not found in PATH."
        echo "  - MounRiver Studio: add <MounRiver>/toolchain/RISC-V Embedded GCC*/bin to PATH"
        echo "  - xPack RISC-V GCC: download xpack-riscv-none-elf-gcc and add bin/ to PATH"
        echo "  - Ubuntu / WSL:     sudo apt-get install -y gcc-riscv64-unknown-elf (or xPack riscv-none-elf-gcc)"
        echo "  - WCH-Link flasher: cargo install wlink  (or use MounRiver Studio / WCH OpenOCD)"
    fi
fi

check_windows_pnp_probes() {
    ps_cmd='Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { ($_.InstanceId -match "VID_0483|VID_1A86&PID_801|VID_1366|VID_0D28") -or ($_.FriendlyName -match "ST-?Link|WCH-?Link|CMSIS-DAP|DAPLink|J-Link") } | ForEach-Object { "{0}|{1}|{2}" -f $_.Status, $_.FriendlyName, $_.InstanceId }'
    pnp_out=$(powershell.exe -NoProfile -Command "$ps_cmd" 2>/dev/null | tr -d '\r' || true)
    if [ -z "$pnp_out" ]; then
        echo "warn:    no USB debug probe detected via Windows PnP (ST-Link / WCH-Link / CMSIS-DAP / J-Link)"
        return 0
    fi

    found_any=0
    old_ifs=$IFS
    IFS='
'
    for line in $pnp_out; do
        [ -z "$line" ] && continue
        found_any=1
        dev_status=$(printf '%s' "$line" | cut -d'|' -f1)
        dev_name=$(printf '%s' "$line" | cut -d'|' -f2)
        dev_id=$(printf '%s' "$line" | cut -d'|' -f3-)
        if [ "$dev_status" = "OK" ]; then
            printf 'ok:      probe driver OK        %s [%s]\n' "$dev_name" "$dev_id"
        else
            printf 'FAIL:    probe driver %-8s  %s [%s]\n' "$dev_status" "$dev_name" "$dev_id"
            probe_driver_errors=$((probe_driver_errors + 1))
        fi
    done
    IFS=$old_ifs

    if [ "$found_any" -eq 0 ]; then
        echo "warn:    no USB debug probe detected via Windows PnP"
    fi
}

check_probes() {
    echo ""
    echo "=== Debug Probe Connection & Driver Health (--probe) ==="
    uname_s=$(uname -s 2>/dev/null || echo "Unknown")
    is_wsl=0
    if [ -r /proc/version ] && grep -Eiq '(microsoft|wsl)' /proc/version 2>/dev/null; then
        is_wsl=1
    fi

    case "$uname_s" in
        MINGW*|MSYS*|CYGWIN*)
            if command -v powershell.exe >/dev/null 2>&1; then
                check_windows_pnp_probes
            else
                echo "warn:    powershell.exe not found; inspect Device Manager for ST-Link / WCH-Link / CMSIS-DAP / J-Link"
            fi
            ;;
        Linux)
            if [ "$is_wsl" -eq 1 ]; then
                echo "info:    WSL detected (Linux kernel cannot access Windows USB directly without usbipd-win)"
                if command -v lsusb >/dev/null 2>&1; then
                    wsl_usb=$(lsusb 2>/dev/null | grep -Ei '(0483:|1a86:801|1366:|0d28:|c251:|ST-?LINK|WCH-?Link|CMSIS-DAP|DAPLink|J-Link)' || true)
                    if [ -n "$wsl_usb" ]; then
                        printf '%s\n' "$wsl_usb" | sed 's/^/ok:      WSL USB attached       /'
                    else
                        echo "info:    no debug probe currently attached into WSL (use 'usbipd attach --wsl' or flash from Windows shell)"
                    fi
                fi
                if command -v powershell.exe >/dev/null 2>&1; then
                    echo "info:    checking host Windows PnP driver status via powershell.exe..."
                    check_windows_pnp_probes
                fi
            else
                if command -v lsusb >/dev/null 2>&1; then
                    usb_hits=$(lsusb 2>/dev/null | grep -Ei '(0483:|1a86:801|1366:|0d28:|c251:|ST-?LINK|WCH-?Link|CMSIS-DAP|DAPLink|J-Link)' || true)
                    if [ -n "$usb_hits" ]; then
                        printf '%s\n' "$usb_hits" | sed 's/^/ok:      USB probe detected     /'
                    else
                        echo "warn:    no USB debug probe detected via lsusb (ST-Link / WCH-Link / CMSIS-DAP / J-Link)"
                    fi
                else
                    echo "info:    lsusb not installed (install usbutils to inspect USB debug probes)"
                fi
                if [ -d /etc/udev/rules.d ]; then
                    if grep -rEiq '(0483|1a86|1366|0d28|stlink|openocd|wch|cmsis-dap|jlink)' /etc/udev/rules.d 2>/dev/null; then
                        echo "ok:      udev probe rules found in /etc/udev/rules.d"
                    else
                        echo "info:    no probe udev rules detected in /etc/udev/rules.d (may need sudo or udev rules for non-root flashing)"
                    fi
                fi
            fi
            ;;
        Darwin)
            if command -v system_profiler >/dev/null 2>&1; then
                mac_hits=$(system_profiler SPUSBDataType 2>/dev/null | grep -Ei '(ST-?LINK|STM32|WCH-?Link|CMSIS-DAP|DAPLink|J-Link)' || true)
                if [ -n "$mac_hits" ]; then
                    printf '%s\n' "$mac_hits" | sed 's/^[[:space:]]*/ok:      macOS USB probe        /'
                else
                    echo "warn:    no USB debug probe detected via system_profiler"
                fi
            else
                echo "info:    system_profiler unavailable"
            fi
            ;;
        *)
            echo "info:    unsupported OS '$uname_s' for automatic USB probe scan"
            ;;
    esac

    if [ "$ARCH" = "riscv" ] && command -v wlink >/dev/null 2>&1; then
        echo "info:    probing WCH-Link status (read-only: wlink status)..."
        if wlink status 2>&1 | sed 's/^/  /'; then
            :
        else
            echo "warn:    wlink status failed (check WCH-LinkE USB driver, RV mode LED, or target wiring)"
        fi
    fi

    if [ "$probe_driver_errors" -gt 0 ]; then
        echo ""
        echo "Hint: One or more debug probes show a Windows driver error:"
        echo "  - ST-Link:           install STSW-LINK009 driver (or Zadig WinUSB for OpenOCD)"
        echo "  - WCH-Link/LinkE:    install WCH-Link driver from MounRiver Studio / WCH website (or Zadig WinUSB for wlink)"
        echo "  - WCH-LinkE mode:    blue LED OFF = RISC-V (CH32V) mode; blue LED ON = ARM DAP (CH32F/GD32F/STM32) mode"
        echo "  - CMSIS-DAP/J-Link:  verify WinUSB / SEGGER J-Link driver in Device Manager"
    fi
}

if [ "$CHECK_PROBE" -eq 1 ]; then
    check_probes
fi

echo ""
if [ "$missing_required" -eq 0 ] && [ "$probe_driver_errors" -eq 0 ]; then
    if [ "$MODE" = "full" ]; then
        echo "check_env: full $ARCH firmware toolchain ready"
    else
        echo "check_env: host test & architecture gate environment ready (target arch: $ARCH)"
    fi
    exit 0
else
    if [ "$missing_required" -gt 0 ]; then
        echo "check_env: $missing_required required tool(s) missing for --$MODE ($ARCH) mode" >&2
    fi
    if [ "$probe_driver_errors" -gt 0 ]; then
        echo "check_env: $probe_driver_errors debug probe driver error(s) detected under --probe" >&2
    fi
    exit 1
fi
