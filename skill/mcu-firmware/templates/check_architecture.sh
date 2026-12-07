#!/bin/sh
# Enforce the layer boundaries described in references/layered-architecture.md.
#
# Usage:
#   ./check_architecture.sh [OPTIONS] [firmware-root]
#
# Options:
#   --allow-missing   Skip checks for layer directories that do not exist yet
#                     (useful when adopting the layout incrementally).
#   -h, --help        Show this help message and exit.
#
# Arguments:
#   firmware-root     Path to the firmware source root (default: current directory).
#                     Expected layer directories: app service driver bsp common config mcu.
#
# Exit codes:
#   0  All architecture checks passed.
#   1  One or more architecture violations or invalid arguments.
#
# Compatibility: POSIX sh + GNU/BSD grep (Linux, macOS, MSYS2 UCRT64, Git Bash).
set -u

usage() {
    cat <<'EOF'
Usage: check_architecture.sh [OPTIONS] [firmware-root]

Enforce layered firmware dependency boundaries:
  app / service / driver / bsp / common / config / mcu

Options:
  --allow-missing   Do not fail if some layer directories are not created yet;
                    only check existing directories.
  -h, --help        Show this help message and exit.

Examples:
  ./check_architecture.sh
  ./check_architecture.sh firmware
  ./check_architecture.sh --allow-missing ./Core
EOF
}

ALLOW_MISSING=0
ROOT=""

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        --allow-missing)
            ALLOW_MISSING=1
            shift
            ;;
        --)
            shift
            break
            ;;
        -*)
            echo "check_architecture: unknown option '$1' (use --help)" >&2
            exit 1
            ;;
        *)
            if [ -n "$ROOT" ]; then
                echo "check_architecture: unexpected extra argument '$1'" >&2
                exit 1
            fi
            ROOT="$1"
            shift
            ;;
    esac
done

if [ -z "$ROOT" ] && [ $# -gt 0 ]; then
    ROOT="$1"
fi
ROOT=${ROOT:-.}

cd "$ROOT" || { echo "check_architecture: cannot enter '$ROOT'" >&2; exit 1; }

ALL_LAYERS="app service driver bsp common config mcu"
for dir in $ALL_LAYERS; do
    if [ ! -d "$dir" ]; then
        if [ "$ALLOW_MISSING" -eq 0 ]; then
            echo "check_architecture: missing layer directory '$dir' (run from firmware root or pass --allow-missing)" >&2
            exit 1
        fi
    fi
done

status=0

# Check that no .c/.h file in the given existing directories matches an ERE pattern.
# Single-line // comments are stripped before matching to reduce false positives.
check_absent() {
    description=$1
    pattern=$2
    shift 2

    targets=""
    for d in "$@"; do
        if [ -d "$d" ]; then
            targets="$targets $d"
        fi
    done

    if [ -z "$targets" ]; then
        printf 'skip: %s (directory not present)\n' "$description"
        return 0
    fi

    # shellcheck disable=SC2086
    hits=$(grep -rnE "$pattern" --include='*.c' --include='*.h' $targets 2>/dev/null \
        | grep -vE '^[^:]+:[0-9]+:[[:space:]]*//' || true)

    if [ -n "$hits" ]; then
        printf 'FAIL: %s\n' "$description"
        printf '%s\n' "$hits" | sed 's/^/  /'
        status=1
    else
        printf 'ok:   %s\n' "$description"
    fi
}

# service/ must not touch vendor HAL/SDK (STM32/GD32/CH32), CMSIS, or RISC-V core headers directly.
check_absent "service/ has no direct vendor HAL/SDK or core includes" \
    '^[[:space:]]*#[[:space:]]*include[[:space:]]*[<"](stm32|STM32|gd32|GD32|ch32|CH32|HAL_|core_cm|core_riscv|cmsis_)' service
check_absent "service/ has no direct HAL API calls" \
    '(^|[^A-Za-z0-9_])HAL_[A-Za-z0-9_]+' service

# driver/ talks to hardware only through bsp/ and must not depend on upper layers or mcu/.
check_absent "driver/ has no direct vendor HAL/SDK, core, or upper-layer includes" \
    '^[[:space:]]*#[[:space:]]*include[[:space:]]*[<"](app/|service/|mcu/|stm32|STM32|gd32|GD32|ch32|CH32|HAL_|core_cm|core_riscv|cmsis_)' driver
check_absent "driver/ has no direct HAL API calls" \
    '(^|[^A-Za-z0-9_])HAL_[A-Za-z0-9_]+' driver

# The lowest layers must stay dependency-free.
check_absent "bsp/, common/, config/ have no upper-layer or vendor/core dependencies" \
    '^[[:space:]]*#[[:space:]]*include[[:space:]]*[<"](app/|service/|driver/|mcu/|stm32|STM32|gd32|GD32|ch32|CH32|HAL_|core_cm|core_riscv|cmsis_)' \
    bsp common config

# mcu/ must not depend on application or business logic.
check_absent "mcu/ has no app/service/driver dependencies" \
    '^[[:space:]]*#[[:space:]]*include[[:space:]]*[<"](app/|service/|driver/)' mcu

# bsp/ is an interface-only layer (no .c files).
if [ -d "bsp" ]; then
    bsp_c_files=$(find bsp -name '*.c' 2>/dev/null)
    if [ -n "$bsp_c_files" ]; then
        echo "FAIL: bsp/ must contain headers only"
        printf '%s\n' "$bsp_c_files" | sed 's/^/  /'
        status=1
    else
        echo "ok:   bsp/ contains no .c files"
    fi
else
    echo "skip: bsp/ contains no .c files (directory not present)"
fi

# Production layers must not contain stray test or fake source files (keep them in test/).
prod_dirs=""
for d in app service driver bsp common config mcu; do
    if [ -d "$d" ]; then
        prod_dirs="$prod_dirs $d"
    fi
done
if [ -n "$prod_dirs" ]; then
    # shellcheck disable=SC2086
    stray_tests=$(find $prod_dirs -type f \( -name 'test_*.c' -o -name '*_test.c' -o -name 'fake_*.c' \) 2>/dev/null)
    if [ -n "$stray_tests" ]; then
        echo "FAIL: production layers must not contain test/fake files (move to test/)"
        printf '%s\n' "$stray_tests" | sed 's/^/  /'
        status=1
    else
        echo "ok:   no stray test/fake files in production layers"
    fi
fi

# No heap allocation in portable/business code (static pools only).
check_absent "no dynamic allocation in app/service/driver/common/bsp/config" \
    '(^|[^A-Za-z0-9_])(malloc|calloc|realloc|free)[[:space:]]*\(' \
    app service driver common bsp config

printf '\n'
if [ "$status" -eq 0 ]; then
    echo "architecture: all checks passed"
else
    echo "architecture: violations found"
fi
exit "$status"
