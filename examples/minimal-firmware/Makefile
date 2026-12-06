# Minimal layered firmware starter template (host-verifiable out of the box)
# Run on Linux / macOS / Windows MSYS2 UCRT64:
#   make arch   # enforce 7-layer dependency boundaries
#   make test   # build & run host unit tests
#   make ci     # run arch + test

HOSTCC ?= gcc
ARCH_CHECK ?= ../../skill/mcu-ai-firmware/templates/check_architecture.sh
BUILD_HOST := build/host

HOST_CFLAGS := -std=c11 -Wall -Wextra -Werror -Wvla \
               -Ibsp -Icommon -Iconfig -Idriver -Iservice

HOST_SRCS := common/ring_buffer.c \
             driver/sensor_stub.c \
             service/heartbeat.c \
             test/fake_bsp.c \
             test/test_firmware.c

.PHONY: all arch test ci clean

all: ci

arch:
	@sh "$(ARCH_CHECK)" .

test: $(BUILD_HOST)/test_firmware
	@$(BUILD_HOST)/test_firmware

$(BUILD_HOST)/test_firmware: $(HOST_SRCS)
	@mkdir -p $(BUILD_HOST)
	$(HOSTCC) $(HOST_CFLAGS) -o $@ $^

ci: arch test
	@echo "minimal-firmware: all checks passed"

clean:
	rm -rf build
