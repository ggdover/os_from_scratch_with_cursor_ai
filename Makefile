OBJCOPY := tools/rust-objcopy

TARGET := aarch64-unknown-none
TARGET_DIR := $(if $(CARGO_TARGET_DIR),$(CARGO_TARGET_DIR),target)

.PHONY: all pi3 pi4 clean run-qemu sdimg-pi3

all: pi3 pi4

pi3:
	cargo build --target $(TARGET) --release --features pi3
	mkdir -p out/pi3
	cp $(TARGET_DIR)/$(TARGET)/release/minipi out/pi3/minipi
	$(OBJCOPY) -O binary out/pi3/minipi out/pi3/kernel8.img

pi4:
	cargo build --target $(TARGET) --release --features pi4
	mkdir -p out/pi4
	cp $(TARGET_DIR)/$(TARGET)/release/minipi out/pi4/minipi
	$(OBJCOPY) -O binary out/pi4/minipi out/pi4/kernel8.img

run-qemu: pi3
	qemu-system-aarch64 -M raspi3b -kernel out/pi3/kernel8.img -serial stdio -display none

# Build an MBR + FAT32 microSD image for Raspberry Pi 3.
# You must provide FIRMWARE_DIR containing start.elf & fixup.dat (and optionally bootcode.bin).
sdimg-pi3: pi3
	@if [ -z "$(FIRMWARE_DIR)" ]; then echo "FIRMWARE_DIR is required (path containing start.elf and fixup.dat)"; exit 2; fi
	tools/make-sdimg.sh --pi pi3 --firmware "$(FIRMWARE_DIR)" --output out/sdimg-pi3.img

clean:
	rm -rf out target

