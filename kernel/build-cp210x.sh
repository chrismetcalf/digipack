#!/bin/bash
# kernel/build-cp210x.sh -- build (and optionally install) the cp210x driver with
# cp210x-no-rts-on-open.patch, so opening the DigiRig's serial port does not key the radio.
#
# Runs ON THE CARD as a normal user, or as root in build.sh's chroot (once per kernel, with
# KVER set). The kernel headers and gcc are in the base image.
#   ./build-cp210x.sh [--install] [cp210x.c]
# Without cp210x.c it downloads the one matching the kernel version. Builds for the running
# kernel, or for $KVER. Must be re-run if the card's kernel is ever updated.
#
# --install puts it in /lib/modules/$KVER/updates/, which depmod prefers over the stock
# driver. It does NOT reload the driver: reboot, or modprobe -r cp210x && modprobe cp210x.
# To undo: sudo rm /lib/modules/$KVER/updates/cp210x.ko.xz && sudo depmod $KVER
#
# The build directory is left in /tmp, which the card clears at boot.
set -euo pipefail

install=0; [ "${1:-}" = --install ] && { install=1; shift; }
src=${1:-}
KVER=${KVER:-$(uname -r)}
sudo=sudo; [ "$(id -u)" = 0 ] && sudo=
here=$(cd "$(dirname "$0")" && pwd)
kdir=/lib/modules/$KVER/build
[ -d "$kdir" ] || { echo "no kernel headers for $KVER" >&2; exit 1; }

work=$(mktemp -d /tmp/cp210x-build.XXXXXX)
if [ -n "$src" ]; then cp "$src" "$work/cp210x.c"
else curl -fsSL -o "$work/cp210x.c" \
  "https://raw.githubusercontent.com/gregkh/linux/v${KVER%%+*}/drivers/usb/serial/cp210x.c"
fi
patch -d "$work" -p1 --fuzz=0 < "$here/cp210x-no-rts-on-open.patch"
echo 'obj-m := cp210x.o' > "$work/Makefile"
make -C "$kdir" M="$work" modules

ko=$work/cp210x.ko
[ -f "$ko" ] || { echo "no cp210x.ko was built in $work" >&2; exit 1; }
grep -aq "vermagic=$KVER " "$ko" || { echo "built module is not for $KVER" >&2; exit 1; }
out=$here/cp210x-$KVER.ko.xz
xz --check=crc32 --lzma2=dict=1MiB -c "$ko" > "$out"     # the format the kernel can unpack
echo "built $out"

if [ "$install" = 1 ]; then
  $sudo install -D -m 644 "$out" "/lib/modules/$KVER/updates/cp210x.ko.xz"
  $sudo depmod "$KVER"
  grep -q '^updates/cp210x\.ko' "/lib/modules/$KVER/modules.dep" \
    || { echo "the stock driver would still win" >&2; exit 1; }
  echo "installed; the next load of cp210x uses updates/cp210x.ko.xz"
fi
