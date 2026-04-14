#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  tools/make-sdimg.sh --pi pi3 --firmware /path/to/pi-boot-files --output out/sdimg-pi3.img

Required firmware files for Pi 3:
  - start.elf
  - fixup.dat
  - (optional but recommended) bootcode.bin

The script also copies:
  - sdcard/config.txt  -> config.txt
  - out/pi3/kernel8.img -> kernel8.img

Then it creates a single-partition MBR disk image with a FAT32 partition and
populates it with the files above.
EOF
}

PI=""
FIRMWARE_DIR=""
OUT_IMG=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --pi) PI="${2:-}"; shift 2;;
    --firmware) FIRMWARE_DIR="${2:-}"; shift 2;;
    --output) OUT_IMG="${2:-}"; shift 2;;
    -h|--help) usage; exit 0;;
    *) echo "Unknown arg: $1" >&2; usage; exit 2;;
  esac
done

if [[ "$PI" != "pi3" ]]; then
  echo "Only --pi pi3 is supported right now." >&2
  exit 2
fi
if [[ -z "$FIRMWARE_DIR" || -z "$OUT_IMG" ]]; then
  echo "--firmware and --output are required." >&2
  exit 2
fi

KERNEL_BIN="out/pi3/kernel8.img"
CONFIG_TXT="sdcard/config.txt"

if [[ ! -f "$KERNEL_BIN" ]]; then
  echo "Missing $KERNEL_BIN. Run: make pi3" >&2
  exit 2
fi
if [[ ! -f "$CONFIG_TXT" ]]; then
  echo "Missing $CONFIG_TXT" >&2
  exit 2
fi

START_ELF="$FIRMWARE_DIR/start.elf"
FIXUP_DAT="$FIRMWARE_DIR/fixup.dat"
BOOTCODE_BIN="$FIRMWARE_DIR/bootcode.bin"

if [[ ! -f "$START_ELF" ]]; then
  echo "Missing firmware file: $START_ELF" >&2
  exit 2
fi
if [[ ! -f "$FIXUP_DAT" ]]; then
  echo "Missing firmware file: $FIXUP_DAT" >&2
  exit 2
fi

WORKDIR="$(mktemp -d)"
cleanup() {
  set +e
  if mountpoint -q "$WORKDIR/mnt"; then
    sudo umount "$WORKDIR/mnt"
  fi
  if [[ -n "${LOOPDEV:-}" ]]; then
    sudo losetup -d "$LOOPDEV" >/dev/null 2>&1 || true
  fi
  rm -rf "$WORKDIR"
}
trap cleanup EXIT

mkdir -p "$WORKDIR/mnt"

# 64MiB image is plenty for firmware + tiny kernel.
IMG_SIZE_MIB=64
mkdir -p "$(dirname "$OUT_IMG")"
dd if=/dev/zero of="$OUT_IMG" bs=1M count="$IMG_SIZE_MIB" status=none

# Create an MBR with one FAT32 LBA partition starting at 1MiB.
parted -s "$OUT_IMG" mklabel msdos
parted -s "$OUT_IMG" unit MiB mkpart primary fat32 1 100%
parted -s "$OUT_IMG" set 1 lba on

# Attach loop device with partitions.
LOOPDEV="$(sudo losetup --find --partscan --show "$OUT_IMG")"
PART="${LOOPDEV}p1"

# Format the partition FAT32 and mount it.
sudo mkfs.vfat -F 32 -n BOOT "$PART" >/dev/null
sudo mount "$PART" "$WORKDIR/mnt"

# Copy firmware.
sudo cp -v "$START_ELF" "$WORKDIR/mnt/" >/dev/null
sudo cp -v "$FIXUP_DAT" "$WORKDIR/mnt/" >/dev/null
if [[ -f "$BOOTCODE_BIN" ]]; then
  sudo cp -v "$BOOTCODE_BIN" "$WORKDIR/mnt/" >/dev/null
fi

# Copy our boot files.
sudo cp -v "$CONFIG_TXT" "$WORKDIR/mnt/config.txt" >/dev/null
sudo cp -v "$KERNEL_BIN" "$WORKDIR/mnt/kernel8.img" >/dev/null

sync
sudo umount "$WORKDIR/mnt"
sudo losetup -d "$LOOPDEV"
LOOPDEV=""

echo "Wrote image: $OUT_IMG"
echo "Flash with (double-check /dev/sdX!):"
echo "  sudo dd if=\"$OUT_IMG\" of=/dev/sdX bs=4M conv=fsync status=progress"

