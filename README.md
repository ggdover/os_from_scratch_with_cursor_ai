## Minimal Raspberry Pi OS (bare metal)

This repo builds a **tiny 64-bit bare-metal “kernel”** for:

- **Raspberry Pi 3 Model B / B+**
- **Raspberry Pi 4 Model B**

It prints a short string over **UART (GPIO14/15)** to prove it booted.

### What you get

- `out/pi3/kernel8.img`: build for Pi 3 (PL011 UART)
- `out/pi4/kernel8.img`: build for Pi 4 (PL011 UART)
- `sdcard/`: ready-to-copy boot partition files (`config.txt` etc.)

### Build (on this machine)

This uses Rust as the cross toolchain (no system packages required).

```bash
make
```

### QEMU quick test (Pi 3 model)

If `qemu-system-aarch64` is installed:

```bash
make run-qemu
```

You should see:

`[pi3] hello from bare metal`

### Boot on real hardware (microSD)

1. Format a microSD card with a **FAT32** partition (boot).
2. Copy the Raspberry Pi firmware files into the boot partition:
   - For Pi 4: `start4.elf`, `fixup4.dat`
   - For Pi 3: `start.elf`, `fixup.dat` (Pi 3 can also use `start4.elf`/`fixup4.dat`)
   - Also copy `bootcode.bin` if your setup requires it (older Pi 3 boot flows).

   Tips for obtaining these files:
   - Get them from the official Raspberry Pi firmware repository (they live under `boot/`).
     https://github.com/raspberrypi/firmware/tree/master
   - Download Raspberry Pi OS, flash it once, then copy `start.elf` and `fixup.dat`
     from the **boot** (FAT) partition.

3. Copy our files:
   - `sdcard/config.txt`
   - `out/pi3/kernel8.img` (for Pi 3) **or** `out/pi4/kernel8.img` (for Pi 4)
4. Insert the microSD and boot.

### Build a flashable microSD image (Pi 3)

This repo can generate a `dd`-flashable image, but you must provide a directory
containing Pi boot firmware files:

- `start.elf`
- `fixup.dat`
- (optional) `bootcode.bin`

Example (Pi firmware directory is wherever you copied those files to):

```bash
make sdimg-pi3 FIRMWARE_DIR=/path/to/pi-firmware
sudo dd if=out/sdimg-pi3.img of=/dev/sdX bs=4M conv=fsync status=progress
```

### Wiring / serial settings

- Use a **3.3V USB-UART adapter** (not 5V).
- Pi GPIO:
  - GPIO14 (TXD) -> adapter RX
  - GPIO15 (RXD) -> adapter TX
  - GND -> GND
- Serial config: **115200 8N1**, no flow control.

