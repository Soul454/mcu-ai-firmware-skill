#!/bin/sh
# Verify local embedded firmware toolchain completeness before building or testing.
#
# Usage:
#   ./check_env.sh [OPTIONS]
#
# Options:
#   --host   Require host build/test tools (git, make, gcc/clang); report cross/debug
#            tools as optional warnings (default).
#   --full   Require both host tools and ARM Cortex-M cross-compilation tools
#            (arm-none-eabi-gcc, objcopy, size, addr2line); report debug/static tools
#            as optional.
#   -h, --help  Show this help message and exit.
#
# Exit codes:
#   0  All required tools for the selected mode are available.
#   1  One or more required tools are missing, or invalid arguments.
#
# Compatibility: POSIX sh (Linux, macOS, Windows MSYS2 UCRT64, Git Bash, WSL).
set -u

usage() {
    cat <<'EOF'
Usage: check_env.sh [--host | --full]

Verify local toolchain completeness for MCU firmware development:
  --host   Check host unit-test & architecture gate tools (default).
           Cross-compile and debug tools are reported as informational.
  --full   Require both host tools and ARM cross-compilation toolchain
           (arm-none-eabi-gcc, objcopy, size, addr2line).
  -h, --help  Show this help message and exit.

Examples:
  ./check_env.sh
  ./check_env.sh --host
  ./check_env.sh --full
EOF
}

MODE="host"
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
        *)
            echo "check_env: unknown option '$1' (use --help)" >&2
            exit 1
            ;;
    esac
done

missing_required=0
missing_cross=0
missing_optional=0

check_tool() {
    label=$1
    cmd=$2
    level=$3  # required | cross | optional

    path=$(command -v "$cmd" 2>/dev/null || true)
    if [ -n "$path" ]; then
        ver=$("$cmd" --version 2>&1 | head -n 1 | tr -d '\r')
        printf 'ok:      %-24s %s (%s)\n' "$label" "$path" "$ver"
        return 0
    fi

    if [ "$level" = "required" ]; then
        printf 'MISSING: %-24s [required]\n' "$label"
        missing_required=$((missing_required + 1))
    elif [ "$level" = "cross" ]; then
        if [ "$MODE" = "full" ]; then
            printf 'MISSING: %-24s [required in --full]\n' "$label"
            missing_required=$((missing_required + 1))
        else
            printf 'warn:    %-24s [not in PATH; required for MCU cross-build]\n' "$label"
        fi
        missing_cross=$((missing_cross + 1))
    else
        printf 'info:    %-24s [optional; not in PATH]\n' "$label"
        missing_optional=$((missing_optional + 1))
    fi
}

echo "=== Host & Workflow Tools (mode: $MODE) ==="
check_tool "git" "git" "required"
check_tool "make" "make" "required"
if command -v gcc >/dev/null 2>&1; then
    check_tool "host C compiler" "gcc" "required"
elif command -v clang >/dev/null 2>&1; then
    check_tool "host C compiler" "clang" "required"
else
    check_tool "host C compiler (gcc)" "gcc" "required"
fi

echo ""
echo "=== ARM Cortex-M Cross-Compilation Toolchain ==="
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

echo ""
if [ "$missing_required" -eq 0 ]; then
    if [ "$MODE" = "full" ]; then
        echo "check_env: full firmware toolchain ready"
    else
        echo "check_env: host test & architecture gate environment ready"
    fi
    exit 0
else
    echo "check_env: $missing_required required tool(s) missing for --$MODE mode" >&2
    exit 1
fi
