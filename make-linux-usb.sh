#!/usr/bin/env bash
# Write a Linux distro ISO to a USB stick (any hybrid ISO: Ubuntu, Debian,
# Fedora, Arch, Mint, openSUSE...). Get the SHA-256 from the distro's download page.
#
# Usage:
#   ISO=~/Downloads/ubuntu-26.04.1-desktop-amd64.iso \
#   ISO_SHA256=601e30fbf5d97759367c632e2c33630665039b7e2158fd068403da3ccf1bda1f \
#   USB=/dev/sdX \
#   ./make-linux-usb.sh
#
# Find USB with:  lsblk -o NAME,SIZE,TRAN,RM,MODEL,MOUNTPOINTS   (look for TRAN=usb)
set -euo pipefail

(( $# == 0 )) || { echo "Takes no arguments; set ISO, ISO_SHA256 and USB env vars" >&2; exit 1; }
: "${ISO:?Set ISO to the path of the downloaded ISO}"
: "${ISO_SHA256:?Set ISO_SHA256 to the official SHA-256 of the ISO}"
: "${USB:?Set USB to the stick device, e.g. /dev/sdb (see: lsblk -o NAME,SIZE,TRAN,MODEL)}"

die() { echo "ERROR: $*" >&2; exit 1; }

# --- 1. Check the ISO ---------------------------------------------------------
[[ -f "$ISO" ]] || die "ISO not found: $ISO"
echo "==> Checking SHA-256 of $ISO (takes a minute)..."
actual=$(sha256sum "$ISO" | cut -d' ' -f1)
[[ "$actual" == "$ISO_SHA256" ]] || die "Checksum mismatch, download again. Got $actual"
echo "    OK"

# --- 2. Check the target device ----------------------------------------------
[[ -b "$USB" ]] || die "$USB is not a block device"
[[ "$(lsblk -dno TYPE "$USB")" == "disk" ]] || die "$USB is not a whole disk (use /dev/sdb, not /dev/sdb1)"
[[ "$(lsblk -dno TRAN "$USB")" == "usb" ]] || die "$USB is not a USB device (TRAN=$(lsblk -dno TRAN "$USB"))"

iso_size=$(stat -c %s "$ISO")
usb_size=$(lsblk -bdno SIZE "$USB")
(( usb_size >= iso_size )) || die "$USB is too small ($usb_size bytes) for the ISO ($iso_size bytes)"

echo
echo "==> About to ERASE this device:"
lsblk -o NAME,SIZE,TRAN,MODEL,LABEL,MOUNTPOINTS "$USB"
echo
read -r -p "Type the device path ($USB) to confirm: " answer
[[ "$answer" == "$USB" ]] || die "Confirmation did not match, nothing written"

# --- 3. Unmount, write, verify, eject ----------------------------------------
echo "==> Unmounting partitions on $USB..."
for part in $(lsblk -lnpo NAME "$USB" | tail -n +2); do
    sudo umount "$part" 2>/dev/null || true
done

echo "==> Writing ISO to $USB..."
sudo dd if="$ISO" of="$USB" bs=4M status=progress oflag=sync conv=fsync

echo "==> Verifying..."
sudo cmp -n "$iso_size" "$ISO" "$USB" || die "Stick contents differ from the ISO, write again or try another stick"
echo "    USB matches ISO"

sudo eject "$USB"
echo
echo "==> Done. Plug the stick into the laptop, open the boot menu (F12/F10/Esc/F2)"
echo "    and pick the USB entry."
