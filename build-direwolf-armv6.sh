#!/usr/bin/env bash
# digipack/build-direwolf-armv6.sh -- rebuild Raspbian's direwolf package WITHOUT NEON,
# so it runs on ARMv6 (original Pi Zero W, Pi 1).
#
# Why: direwolf's cmake (cmake/modules/FindCPUflags.cmake) try_run()s a NEON test
# program on the BUILD machine and, if it runs, adds -mfpu=neon. Raspbian's builders
# have NEON, so the armhf direwolf in the archive (1.7+dfsg-2+deb13u1) carries NEON +
# VFPv3 code although its ELF says Tag_CPU_arch v6 -- on an ARM1176 it dies with
# SIGILL the moment it starts. the build host (Cortex-A72) would detect NEON the same way, so
# the test is patched out rather than relied on.
#
# Runs ON THE IMAGING HOST (the build host) as root, in a throwaway copy of the armhf base:
#
#   sudo ./build-direwolf-armv6.sh <raspios-trixie-armhf-lite.img> <outdir>
#
# Leaves <outdir>/direwolf_<version>+armv6_armhf.deb; build.sh installs it.
set -euo pipefail

src=${1:?usage: sudo $0 <raspios-trixie-armhf-lite.img> <outdir>}
outdir=${2:?usage: sudo $0 <raspios-trixie-armhf-lite.img> <outdir>}
[ "$(id -u)" = 0 ] || { echo "run as root (sudo)" >&2; exit 1; }
[ -f "$src" ] || { echo "no such image: $src" >&2; exit 1; }
mkdir -p "$outdir"
outdir=$(cd "$outdir" && pwd)
work=$outdir/dwbuild.img
R=/mnt/dpk-dwbuild; loop=; xt=

cleanup() {
  set +e
  sync
  mountpoint -q "$R" && umount -R "$R"
  mountpoint -q "$R" && umount -l "$R"
  [ -n "$loop" ] && losetup -d "$loop"
  rm -f "$work"
  [ -n "$xt" ] && rm -rf "$xt"
}
trap cleanup EXIT

echo "== throwaway build chroot (+2 GiB for build deps)"
cp --sparse=always "$src" "$work"
truncate -s +2G "$work"
echo ', +' | sfdisk -q --no-reread -N 2 "$work"
loop=$(losetup -fP --show "$work")
e2fsck -pf "${loop}p2" >/dev/null || [ $? -le 1 ]
resize2fs "${loop}p2" >/dev/null
mkdir -p "$R"
mount "${loop}p2" "$R"
mount -t proc proc "$R/proc"
mount -t sysfs sys "$R/sys"
mount --bind /dev "$R/dev"
mount -t devpts devpts "$R/dev/pts"
chroot "$R" /bin/true || { echo "this host cannot run armhf binaries natively" >&2; exit 1; }
rm -f "$R/etc/resolv.conf"; cp -L /etc/resolv.conf "$R/etc/resolv.conf"   # throwaway: no restore
printf '#!/bin/sh\nexit 101\n' > "$R/usr/sbin/policy-rc.d"; chmod 755 "$R/usr/sbin/policy-rc.d"
# deb-src for the same Raspbian archive/suite the image installs binaries from
sed 's/^Types: deb$/Types: deb-src/' "$R/etc/apt/sources.list.d/raspbian.sources" \
  > "$R/etc/apt/sources.list.d/raspbian-src.sources"

echo "== build deps + source"
chroot "$R" env DEBIAN_FRONTEND=noninteractive LC_ALL=C bash -euc '
  apt-get -qq update
  apt-get -qq install -y --no-install-recommends build-essential fakeroot dpkg-dev >/dev/null
  apt-get -qq build-dep -y direwolf >/dev/null
  rm -rf /build && mkdir /build && cd /build
  apt-get -qq source direwolf >/dev/null 2>&1
  cd /build/direwolf-*/
  f=cmake/modules/FindCPUflags.cmake
  grep -q "if(COMPILE_NEON AND RUN_NEON EQUAL 0)" "$f" || { echo "NEON test not found in $f -- upstream changed, re-check" >&2; exit 1; }
  sed -i "s/if(COMPILE_NEON AND RUN_NEON EQUAL 0)/if(FALSE)  # digipack: never NEON (ARMv6)/" "$f"
  v=$(dpkg-parsechangelog -S Version)
  { printf "direwolf (%s+armv6) trixie; urgency=medium\n\n" "$v"
    printf "  * digipack: build without NEON/VFPv3 so it runs on ARMv6 (Pi Zero W, Pi 1).\n\n"
    printf " -- digipack <root@localhost>  %s\n\n" "$(date -R)"
    cat debian/changelog; } > debian/changelog.new
  mv debian/changelog.new debian/changelog
  echo "building direwolf $v+armv6"
  DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" dpkg-buildpackage -b -uc -us > /build/build.log 2>&1 \
    || { tail -40 /build/build.log; exit 1; }
  grep -E "Use NEON|does not have NEON" /build/build.log || true
'

deb=$(ls "$R"/build/direwolf_*+armv6_armhf.deb)
echo "== verify: no NEON / VFPv3+ in any ELF file of $(basename "$deb")"
xt=$(mktemp -d)
dpkg-deb -x "$deb" "$xt"
[ -x "$xt/usr/bin/direwolf" ] || { echo "no usr/bin/direwolf in the package" >&2; exit 1; }
bad=0; n=0
while IFS= read -r -d '' f; do
  readelf -h "$f" >/dev/null 2>&1 || continue
  n=$((n + 1))
  if readelf -A "$f" | grep -qE 'Tag_Advanced_SIMD_arch|Tag_FP_arch: VFPv[34]'; then
    echo "  NEON/VFPv3: ${f#"$xt"}"; bad=1
  fi
done < <(find "$xt" -type f -print0)
readelf -A "$xt/usr/bin/direwolf" | grep -E 'Tag_CPU_arch:|Tag_FP_arch' | sed 's/^/  direwolf /'
[ "$bad" = 0 ] || { echo "ARMv6 check FAILED" >&2; exit 2; }
echo "  ok   $n ELF files, none use NEON or VFPv3"
cp "$deb" "$outdir/"
echo "built $outdir/$(basename "$deb")"
