#!/usr/bin/env bash
# digipi/burn.sh -- write a raw .img to a removable SD card and read it back.
# Runs ON THE IMAGING HOST (the build host) as root:
#
#   sudo ./burn.sh <image.img> /dev/sdX [--yes]
#
# Without --yes it only prints what it would do. Refuses: the disk holding /,
# a non-removable disk, a disk with anything mounted, a disk smaller than the
# image, or one outside 4-256 GB (an SD card, not a NAS or the root SSD).
set -euo pipefail

img=${1:?usage: sudo $0 <image.img> /dev/sdX [--yes]}
dev=${2:?usage: sudo $0 <image.img> /dev/sdX [--yes]}
yes=${3:-}
[ "$(id -u)" = 0 ] || { echo "run as root (sudo)" >&2; exit 1; }
[ -f "$img" ] || { echo "no such image: $img" >&2; exit 1; }
[ -b "$dev" ] || { echo "not a block device: $dev" >&2; exit 1; }

name=$(basename "$dev")
[ -e "/sys/block/$name" ] || { echo "$dev is a partition, give the whole disk" >&2; exit 1; }

rootsrc=$(findmnt -no SOURCE /)
rootdisk=$(lsblk -no PKNAME "$rootsrc" 2>/dev/null || true)
[ "$rootdisk" != "$name" ] && [ "$rootsrc" != "$dev" ] || { echo "REFUSING: $dev holds the root filesystem" >&2; exit 1; }
[ "$(cat "/sys/block/$name/removable")" = 1 ] || { echo "REFUSING: $dev is not flagged removable" >&2; exit 1; }
if lsblk -nro MOUNTPOINT "$dev" | grep -q .; then
  echo "REFUSING: something on $dev is mounted:" >&2; lsblk -o NAME,MOUNTPOINT "$dev" >&2; exit 1
fi

devsize=$(blockdev --getsize64 "$dev")
imgsize=$(stat -c %s "$img")
gib=$((devsize / 1024 / 1024 / 1024))
[ "$devsize" -ge $((4 * 1024 ** 3)) ] && [ "$devsize" -le $((256 * 1024 ** 3)) ] || { echo "REFUSING: $dev is ${gib} GiB, outside the 4-256 GiB SD-card window" >&2; exit 1; }
[ "$imgsize" -le "$devsize" ] || { echo "REFUSING: image ($imgsize bytes) larger than $dev ($devsize bytes)" >&2; exit 1; }

echo "image : $img ($((imgsize / 1024 / 1024)) MiB)"
echo "target: $dev  $(lsblk -dno VENDOR,MODEL,TRAN "$dev" | tr -s ' ')  ${gib} GiB removable"
lsblk -o NAME,SIZE,FSTYPE,LABEL "$dev"
if [ "$yes" != "--yes" ]; then
  echo; echo "dry run. Re-run with --yes to ERASE $dev and write the image."; exit 0
fi

echo; echo "writing..."
dd if="$img" of="$dev" bs=4M conv=fsync status=progress
sync; blockdev --flushbufs "$dev"

echo "verifying (reading $((imgsize / 1024 / 1024)) MiB back)..."
# drop the page cache so the compare reads the card, not what we just wrote
echo 3 > /proc/sys/vm/drop_caches 2>/dev/null || true
if cmp -n "$imgsize" "$img" "$dev"; then
  echo "VERIFY OK: $dev matches $img byte for byte"
else
  echo "VERIFY FAILED: $dev differs from $img -- do not boot this card" >&2; exit 2
fi
partprobe "$dev" 2>/dev/null || true
lsblk -o NAME,SIZE,FSTYPE,LABEL "$dev"
