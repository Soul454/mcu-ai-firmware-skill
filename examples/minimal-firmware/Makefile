# Minimal layered firmware starter template (host-verifiable out of the box)
# Run on Linux / macOS / Windows MSYS2 UCRT64:
#   make doctor # verify local toolchain completeness
#   make arch   # enforce 7-layer dependency boundaries
#   make test   # build & run host unit tests
#   make ci     # run doctor + arch + test

HOSTCC ?= gcc
ENV_CHECK  ?= ../../skill/mcu-firmware/templates/check_env.sh
ARCH_CHECK ?= ../../skill/mcu-firmware/templates/check_architecture.sh
BUILD_HOST := build/host

HOST_CFLAGS := -std=c11 -Wall -Wextra -Werror -Wvla \
               -Ibsp -Icommon -Iconfig -Idriver -Iservice

HOST_SRCS := common/ring_buffer.c \
             driver/sensor_stub.c \
             service/heartbeat.c \
             test/fake_bsp.c \
             test/test_firmware.c

.PHONY: all doctor arch test ci clean

all: ci

doctor:
	@sh "$(ENV_CHECK)" --host

arch:
	@sh "$(ARCH_CHECK)" .

test: $(BUILD_HOST)/test_firmware
	@$(BUILD_HOST)/test_firmware

$(BUILD_HOST)/test_firmware: $(HOST_SRCS)
	@mkdir -p $(BUILD_HOST)
	$(HOSTCC) $(HOST_CFLAGS) -o $@ $^

ci: doctor arch test
	@echo "minimal-firmware: all checks passed"

clean:
	rm -rf build
