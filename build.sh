#!/usr/bin/env bash
# digipack/build.sh -- build the digipack SD image from Raspberry Pi OS Lite.
# Runs ON THE IMAGING HOST (the build host: arm64 with 32-bit compat, so the armhf chroot runs
# natively) as root:
#
#   sudo ./build.sh <raspios-trixie-armhf-lite.img> <authorized_keys> <out.img> \
#                   <direwolf_*+armv6_armhf.deb> [home-wifi.nmconnection]
#
# The direwolf .deb comes from build-direwolf-armv6.sh: the archive's armhf direwolf is
# built with NEON and crashes (SIGILL) on the Zero W. The optional home-wifi profile comes
# from stage-home-wifi.sh (run by the user; it holds the home PSK) -- delete it after.
#
# Base is the 32-bit (armhf, ARMv6) Lite image: it boots the ORIGINAL Pi Zero W (ARMv6,
# which cannot run arm64 at all -- it blinks 7/8 and stops) as well as the Zero 2 W.
# The result boots straight into:
#   - Dire Wolf on the DigiRig (CM108 audio + CP210x RTS PTT), KISS :8001, AGW :8000
#   - Dire Wolf's callsign from CALLSIGN= in /etc/default/digipack (N0CALL unless built with CALLSIGN=)
#   - its own Wi-Fi AP "digipack" / 12345678 at 192.168.73.1, DHCP with no gateway
#   - avahi advertising _kiss-tnc._tcp so aprs.fi / RadioMail find the TNC
#   - ssh for user pi, keys only, NOPASSWD sudo
# Everything is installed at build time; the card never needs internet.
# Then: sudo ./burn.sh <out.img> /dev/sdX --yes
set -euo pipefail

usage="usage: sudo $0 <base.img> <authorized_keys> <out.img> <direwolf_armv6.deb> [home-wifi.nmconnection]"
src=${1:?$usage}
keys=${2:?$usage}
out=${3:?$usage}
dwdeb=${4:?$usage}
homewifi=${5:-}
here=$(cd "$(dirname "$0")" && pwd)
F=$here/files
K=$here/kernel
[ "$(id -u)" = 0 ] || { echo "run as root (sudo)" >&2; exit 1; }
case $(uname -m) in aarch64|armv7l|armv6l) ;; *) echo "this host is $(uname -m); the chroot needs an ARM host" >&2; exit 1;; esac
[ -f "$src" ] && [ -s "$keys" ] && [ -d "$F" ] || { echo "missing base image, keys file or $F" >&2; exit 1; }
[ -s "$K/build-cp210x.sh" ] && [ -s "$K/cp210x-no-rts-on-open.patch" ] || { echo "missing $K" >&2; exit 1; }
[ "$src" != "$out" ] || { echo "out must differ from the base image" >&2; exit 1; }
case $(basename "$dwdeb") in direwolf_*+armv6_armhf.deb) ;; *) echo "$dwdeb is not a direwolf_*+armv6_armhf.deb (build-direwolf-armv6.sh)" >&2; exit 1;; esac
[ -f "$dwdeb" ] || { echo "no such file: $dwdeb" >&2; exit 1; }
[ -z "$homewifi" ] || [ -s "$homewifi" ] || { echo "no such file: $homewifi" >&2; exit 1; }

R=/mnt/dpk-root; loop=
cleanup() {
  set +e
  sync
  [ -f "$R/etc/resolv.conf.digipack" ] && mv -f "$R/etc/resolv.conf.digipack" "$R/etc/resolv.conf"
  rm -f "$R/usr/sbin/policy-rc.d"
  mountpoint -q "$R" && umount -R "$R"
  mountpoint -q "$R" && { echo "!! $R still mounted, lazy unmount" >&2; umount -l "$R"; }
  [ -n "$loop" ] && losetup -d "$loop"
}
trap cleanup EXIT

echo "== copy + grow (+512 MiB for packages; rpi-resize fills the card on first boot)"
cp --sparse=always "$src" "$out"
truncate -s +512M "$out"
echo ', +' | sfdisk -q --no-reread -N 2 "$out"
loop=$(losetup -fP --show "$out")
e2fsck -pf "${loop}p2" >/dev/null || [ $? -le 1 ]
resize2fs -p "${loop}p2" >/dev/null

mkdir -p "$R"
mount "${loop}p2" "$R"
mount "${loop}p1" "$R/boot/firmware"
mount -t proc proc "$R/proc"
mount -t sysfs sys "$R/sys"
mount --bind /dev "$R/dev"
mount -t devpts devpts "$R/dev/pts"
chroot "$R" /bin/true || { echo "this host cannot run the image's binaries natively" >&2; exit 1; }
mv "$R/etc/resolv.conf" "$R/etc/resolv.conf.digipack" 2>/dev/null || true
cp -L /etc/resolv.conf "$R/etc/resolv.conf"
printf '#!/bin/sh\nexit 101\n' > "$R/usr/sbin/policy-rc.d"; chmod 755 "$R/usr/sbin/policy-rc.d"

echo "== packages"
cp "$dwdeb" "$R/tmp/"
chroot "$R" env DEBIAN_FRONTEND=noninteractive LC_ALL=C DWDEB="/tmp/$(basename "$dwdeb")" bash -euc '
  apt-get -qq update
  apt-get -qq install -y --no-install-recommends "$DWDEB" \
      python3-spidev python3-libgpiod python3-pil fonts-dejavu-core overlayroot >/dev/null
  apt-mark hold direwolf >/dev/null          # never "upgrade" back to the NEON build
  rm -f "$DWDEB"
  apt-get -qq clean
  rm -rf /var/lib/apt/lists/*
'

echo "== cp210x driver that does not key the radio when its port is opened"
install -d "$R/tmp/kernel"
cp "$K/build-cp210x.sh" "$K/cp210x-no-rts-on-open.patch" "$R/tmp/kernel/"
for d in "$R"/lib/modules/*/build; do           # every kernel the image has headers for (v6, v7)
  kv=$(basename "$(dirname "$d")")
  chroot "$R" env LC_ALL=C KVER="$kv" bash /tmp/kernel/build-cp210x.sh --install >"$R/tmp/kernel/$kv.log" 2>&1 \
    || { tail -20 "$R/tmp/kernel/$kv.log" >&2; echo "cp210x build failed for $kv" >&2; exit 1; }
  echo "  $kv"
done
find "$R/tmp" -mindepth 1 -delete

echo "== files"
install -Dm644 "$F/direwolf.conf.in"         "$R/etc/digipack/direwolf.conf.in"
install -Dm755 "$F/digipack-direwolf"        "$R/usr/local/sbin/digipack-direwolf"
install -Dm644 "$F/digipack.default"         "$R/etc/default/digipack"
if [ -n "${CALLSIGN:-}" ]; then    # bake your callsign: sudo CALLSIGN=K1ABC ./build.sh ...
  [[ ${CALLSIGN^^} =~ ^[A-Z0-9]{3,6}(-([0-9]|1[0-5]))?$ ]] || { echo "CALLSIGN=$CALLSIGN is not a callsign" >&2; exit 1; }
  sed -i "s/^CALLSIGN=.*/CALLSIGN=${CALLSIGN^^}/" "$R/etc/default/digipack"
fi
install -Dm644 "$F/direwolf.service"         "$R/etc/systemd/system/direwolf.service"
install -Dm644 "$F/digipack-rfkill.service"  "$R/etc/systemd/system/digipack-rfkill.service"
install -Dm755 "$F/digipack-digi"            "$R/usr/local/sbin/digipack-digi"
install -Dm755 "$F/digipack-display"         "$R/usr/local/sbin/digipack-display"
install -Dm644 "$F/digipack-display.service" "$R/etc/systemd/system/digipack-display.service"
install -Dm755 "$F/digipack-wifi-check"         "$R/usr/local/sbin/digipack-wifi-check"
install -Dm644 "$F/digipack-wifi-check.service" "$R/etc/systemd/system/digipack-wifi-check.service"
install -Dm644 "$F/digipack-wifi-check.timer"   "$R/etc/systemd/system/digipack-wifi-check.timer"
install -Dm644 "$F/kiss-tnc.service"         "$R/etc/avahi/services/kiss-tnc.service"
install -Dm600 "$F/digipack.nmconnection"    "$R/etc/NetworkManager/system-connections/digipack.nmconnection"
if [ -n "${AP_PSK:-}" ]; then      # a different AP password: sudo AP_PSK=... ./build.sh ...
  { [ ${#AP_PSK} -ge 8 ] && [ ${#AP_PSK} -le 63 ]; } || { echo "AP_PSK must be 8-63 characters" >&2; exit 1; }
  python3 - "$R/etc/NetworkManager/system-connections/digipack.nmconnection" <<'PSK'
import os, re, sys
p = sys.argv[1]; s = open(p).read()
s = re.sub(r"(?m)^psk=.*$", lambda m: "psk=" + os.environ["AP_PSK"].replace("\\", "\\\\"), s, count=1)
open(p, "w").write(s)
PSK
fi
install -Dm755 "$F/digipack-wifi"            "$R/usr/local/sbin/digipack-wifi"
[ -z "$homewifi" ] || install -m600 -o 0 -g 0 "$homewifi" "$R/etc/NetworkManager/system-connections/digipack-home.nmconnection"
install -Dm644 "$F/no-gateway.conf"          "$R/etc/NetworkManager/dnsmasq-shared.d/no-gateway.conf"
install -Dm644 "$F/brcmfmac-digipack.conf"   "$R/etc/modprobe.d/brcmfmac-digipack.conf"
install -Dm644 "$F/nm-digipack.conf"         "$R/etc/NetworkManager/conf.d/digipack.conf"
install -d "$R/var/lib/NetworkManager"
printf '[main]\nNetworkingEnabled=true\nWirelessEnabled=true\nWWANEnabled=false\n' > "$R/var/lib/NetworkManager/NetworkManager.state"
install -Dm644 /dev/stdin "$R/etc/systemd/journald.conf.d/digipack.conf" <<'EOF'
# Journal in RAM only: no log writes to the SD card in the field.
[Journal]
Storage=volatile
RuntimeMaxUse=16M
EOF
install -Dm644 /dev/stdin "$R/etc/ssh/sshd_config.d/digipack.conf" <<'EOF'
PasswordAuthentication no
KbdInteractiveAuthentication no
EOF
install -Dm440 /dev/stdin "$R/etc/sudoers.d/010_pi-nopasswd" <<'EOF'
pi ALL=(ALL) NOPASSWD: ALL
EOF

echo "digipack" > "$R/etc/hostname"
sed -i 's/^127\.0\.1\.1.*/127.0.1.1\t\tdigipack/' "$R/etc/hosts"
grep -q digipack "$R/etc/hosts" || printf '127.0.1.1\t\tdigipack\n' >> "$R/etc/hosts"

echo "== users + services"
chroot "$R" bash -euc '
  getent passwd direwolf >/dev/null || useradd --system --no-create-home --home-dir /nonexistent --shell /usr/sbin/nologin direwolf
  usermod -aG audio,dialout,plugdev direwolf
  usermod -s /bin/bash pi
  passwd -l pi >/dev/null
  install -d -m700 -o pi -g pi /home/pi/.ssh
  systemctl enable  ssh direwolf digipack-rfkill digipack-display digipack-wifi-check.timer avahi-daemon NetworkManager >/dev/null 2>&1
  systemctl disable userconfig rpi-eeprom-update hciuart bluetooth \
                    apt-daily.timer apt-daily-upgrade.timer man-db.timer e2scrub_reap \
                    >/dev/null 2>&1 || true
  # If the Debian package ships its own direwolf.service, ours in /etc overrides it.
'
install -m600 -o 1000 -g 1000 "$keys" "$R/home/pi/.ssh/authorized_keys"
touch "$R/etc/cloud/cloud-init.disabled"    # first boot is fully baked; no cloud-init

echo "== boot partition"
B=$R/boot/firmware
sed -i -e 's/ *cfg80211\.ieee80211_regdom=[^ ]*//' -e 's/$/ cfg80211.ieee80211_regdom=US/' "$B/cmdline.txt"
sed -i -e 's/^dtparam=audio=on/dtparam=audio=off/' \
       -e 's/^camera_auto_detect=1/camera_auto_detect=0/' \
       -e 's/^display_auto_detect=1/display_auto_detect=0/' "$B/config.txt"
grep -q '^dtoverlay=disable-bt' "$B/config.txt" || printf '\n[all]\n# digipack: no Bluetooth; SPI0 for the ST7789 status screen\ndtoverlay=disable-bt\ndtparam=spi=on\n' >> "$B/config.txt"

echo "== checks"
fail=0
ck() { if eval "$2"; then echo "  ok   $1"; else echo "  FAIL $1"; fail=1; fi; }
# Every ELF file the named packages install is free of NEON / VFPv3+, i.e. runs on the
# Zero W's ARM1176. (Tag_CPU_arch alone is not enough: the archive's direwolf says "v6"
# and is full of NEON.) Libraries that pick NEON at runtime (libjpeg, openssl...) are
# deliberately not in this list.
neon_free() {
  local p f
  for p in "$@"; do
    while IFS= read -r f; do
      [ -f "$R$f" ] && [ ! -L "$R$f" ] || continue
      readelf -h "$R$f" >/dev/null 2>&1 || continue
      if readelf -A "$R$f" | grep -qE 'Tag_Advanced_SIMD_arch|Tag_FP_arch: VFPv[34]'; then echo "    NEON/VFPv3: $f" >&2; return 1; fi
    done < <(chroot "$R" dpkg -L "$p")
  done
}
AP=$R/etc/NetworkManager/system-connections/digipack.nmconnection
HOME_NM=$R/etc/NetworkManager/system-connections/digipack-home.nmconnection
ck "direwolf installed ($(chroot "$R" dpkg-query -W -f '${Version}' direwolf))" "[ -x $R/usr/bin/direwolf ]"
ck "direwolf.service enabled"          "[ -L $R/etc/systemd/system/multi-user.target.wants/direwolf.service ]"
ck "ssh enabled"                       "chroot $R systemctl is-enabled ssh >/dev/null 2>&1"
ck "rfkill unblock enabled"            "[ -L $R/etc/systemd/system/multi-user.target.wants/digipack-rfkill.service ]"
ck "userconfig disabled"               "! [ -e $R/etc/systemd/system/multi-user.target.wants/userconfig.service ]"
ck "cloud-init disabled"               "[ -e $R/etc/cloud/cloud-init.disabled ]"
ck "AP profile 600 root"               "[ \"\$(stat -c %a:%U $R/etc/NetworkManager/system-connections/digipack.nmconnection)\" = 600:root ]"
ck "avahi kiss-tnc service is XML"     "python3 -c 'import xml.dom.minidom,sys; xml.dom.minidom.parse(sys.argv[1])' $R/etc/avahi/services/kiss-tnc.service"
ck "wrapper + digi switch parse"       "bash -n $R/usr/local/sbin/digipack-direwolf && bash -n $R/usr/local/sbin/digipack-digi"
ck "direwolf backoff keeps its history" "grep -q '^RuntimeDirectoryPreserve=yes' $R/etc/systemd/system/direwolf.service"
ck "wifi check parses, timer enabled"  "bash -n $R/usr/local/sbin/digipack-wifi-check && bash -n $R/usr/local/sbin/digipack-wifi && [ -L $R/etc/systemd/system/timers.target.wants/digipack-wifi-check.timer ]"
ck "overlayroot installed (not enabled)" "chroot $R dpkg-query -W overlayroot >/dev/null 2>&1 && ! grep -q overlayroot= $B/cmdline.txt"
ck "direwolf user in audio+dialout"    "chroot $R id -nG direwolf | grep -qw audio && chroot $R id -nG direwolf | grep -qw dialout"
ck "pi shell bash, password locked"    "grep -q '^pi:.*:/bin/bash\$' $R/etc/passwd && grep -q '^pi:!' $R/etc/shadow"
ck "authorized_keys ($(wc -l < "$R/home/pi/.ssh/authorized_keys") keys) 600 pi" "[ \"\$(stat -c %a:%u $R/home/pi/.ssh/authorized_keys)\" = 600:1000 ]"
ck "hostname digipack"                 "[ \"\$(cat $R/etc/hostname)\" = digipack ] && grep -q digipack $R/etc/hosts"
ck "regdom US in cmdline"              "grep -q 'cfg80211.ieee80211_regdom=US' $B/cmdline.txt"
ck "cmdline is one line"               "[ \"\$(wc -l < $B/cmdline.txt)\" -le 1 ]"
ck "onboard audio off, bt off"         "grep -q '^dtparam=audio=off' $B/config.txt && grep -q '^dtoverlay=disable-bt' $B/config.txt"
ck "display service enabled, SPI on"   "[ -L $R/etc/systemd/system/multi-user.target.wants/digipack-display.service ] && grep -q '^dtparam=spi=on' $B/config.txt"
ck "display renders a frame"           "chroot $R /usr/local/sbin/digipack-display --png /tmp/digipack-screen.png && [ -s $R/tmp/digipack-screen.png ]"
ck "template has its placeholders"     "grep -q @CARD@ $R/etc/digipack/direwolf.conf.in && grep -q @PTT@ $R/etc/digipack/direwolf.conf.in && grep -q '^MYCALL @CALL@' $R/etc/digipack/direwolf.conf.in"
ck "callsign ($(sed -n 's/^CALLSIGN=//p' "$R/etc/default/digipack"))" "grep -q '^CALLSIGN=' $R/etc/default/digipack"
ck "Zero W kernel + dtb (ARMv6)"       "[ -s $B/kernel.img ] && [ -s $B/bcm2708-rpi-zero-w.dtb ] && [ -s $B/kernel7.img ] && [ -s $B/bcm2710-rpi-zero-2-w.dtb ]"
ck "not forced 64-bit"                 "! grep -q '^arm_64bit=1' $B/config.txt"
ck "direwolf is the +armv6 build, held" "chroot $R dpkg-query -W -f '\${Version}' direwolf | grep -q '+armv6\$' && chroot $R apt-mark showhold | grep -qx direwolf"
ck "no NEON/VFPv3 in direwolf + display deps" "neon_free direwolf python3-spidev python3-libgpiod python3-pil"
ck "patched cp210x wins on the v6 and v7 kernels" "( for v in v6 v7; do grep -q '^updates/cp210x\.ko' $R/lib/modules/*-rpi-\$v/modules.dep || exit 1; done )"
ck "brcmfmac handshake offloads off"   "grep -q '^options brcmfmac feature_disable=0x182000\$' $R/etc/modprobe.d/brcmfmac-digipack.conf"
if [ -n "$homewifi" ]; then
ck "home Wi-Fi profile 600 root, outranks AP" "[ \"\$(stat -c %a:%U $HOME_NM)\" = 600:root ] && grep -q '^autoconnect-priority=200\$' $HOME_NM && grep -q '^autoconnect-priority=100\$' $AP && grep -q '^mode=infrastructure\$' $HOME_NM && grep -q '^psk=.' $HOME_NM"
else
  echo "  --   no home Wi-Fi profile (AP only)"
fi
[ -f "$R/tmp/digipack-screen.png" ] && mv "$R/tmp/digipack-screen.png" "${out%.img}-screen.png"
df -h "$R" | tail -1 | awk '{print "  root: "$3" used, "$4" free (before first-boot resize)"}'
# Discard freed blocks (apt lists, .debs) so they read back as zeros: smaller .xz
fstrim "$R/boot/firmware" 2>/dev/null || true; { fstrim -v "$R" || true; } | sed "s/^/  /"
[ "$fail" = 0 ] || { echo "CHECKS FAILED -- do not burn $out" >&2; exit 2; }
echo "built $out"
