#!/usr/bin/env bash
# stage-home-wifi.sh -- turn WIFI_SSID / WIFI_PSK from this repo's .env (or $DIGIPACK_ENV)
# into a NetworkManager profile for the digipack card and ship it to the imaging host.
#
#   ./stage-home-wifi.sh [--host BUILD-HOST]   (default: $DIGIPACK_BUILD_HOST, else "buildhost")
#
# RUN THIS YOURSELF (e.g. with the `!` prefix). It reads .env, which Claude may not.
# It prints variable NAMES and lengths only -- never a value -- and keeps no local
# copy: the profile goes straight to ~/digipack/home-wifi.nmconnection (mode 0600) on
# the imaging host, where build.sh installs it. Delete it there after the build.
#
# The profile ("digipack-home", priority 200) outranks the AP ("digipack", 100), and
# NetworkManager waits for its Wi-Fi scan before autoconnecting: at home the card joins
# the home network (reachable over ssh for maintenance); anywhere else it raises the AP.
set -euo pipefail
host=${DIGIPACK_BUILD_HOST:-buildhost}   # ssh name of the imaging host
while [ $# -gt 0 ]; do
  case $1 in
    --host) host=$2; shift ;;
    -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 1 ;;
  esac
  shift
done
repo=$(cd "$(dirname "$0")" && pwd)
# This repo's .env, or point DIGIPACK_ENV at another one.
envfile=${DIGIPACK_ENV:-$repo/.env}
[ -r "$envfile" ] || { echo "cannot read $envfile (create it, or set DIGIPACK_ENV)" >&2; exit 1; }

# dotenv parser (same as digipi/preseed-env.sh): KEY=VALUE, optional `export `, optional
# matching quotes. Never sourced -- nothing in a secrets file should run.
while IFS= read -r line || [ -n "$line" ]; do
  line=${line#"${line%%[![:space:]]*}"}
  case $line in ''|'#'*) continue ;; esac
  line=${line#export }
  [[ $line == *=* ]] || continue
  key=${line%%=*}; val=${line#*=}
  [[ $key =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
  case $val in
    \"*\") val=${val#\"}; val=${val%\"} ;;
    \'*\') val=${val#\'}; val=${val%\'} ;;
    *)      val=${val%%[[:space:]]#*}; val=${val%"${val##*[![:space:]]}"} ;;
  esac
  declare -g "$key=$val"
done < "$envfile"

die() { echo "ERROR: $*" >&2; exit 1; }
ssid=${WIFI_SSID:-}
psk=${WIFI_PSK:-${WIFI_PASSWORD:-}}
[ -n "$ssid" ] || die "WIFI_SSID is not set in .env"
[ -n "$psk" ]  || die "WIFI_PSK (or WIFI_PASSWORD) is not set in .env"
LC_ALL=C
[ ${#ssid} -le 32 ] || die "WIFI_SSID is ${#ssid} bytes; an SSID is at most 32"
if [[ $psk =~ ^[0-9A-Fa-f]{64}$ ]]; then :      # raw 256-bit key
else
  [ ${#psk} -ge 8 ] && [ ${#psk} -le 63 ] || die "WIFI_PSK is ${#psk} chars; a WPA passphrase is 8-63"
  [[ $psk == *[[:cntrl:]]* ]] && die "WIFI_PSK contains a control character"
  [[ $psk == [[:space:]]* || $psk == *[[:space:]] ]] && die "WIFI_PSK starts or ends with whitespace (keyfile would strip it)"
fi

# keyfile values: SSID as a plain string when that round-trips, else as a byte list
# (NM reads both); PSK with GKeyFile's one escape that can occur here (backslash).
if [[ $ssid == *[\;\\[:cntrl:]]* || $ssid == [[:space:]]* || $ssid == *[[:space:]] ]]; then
  ssid_kf=
  for ((i = 0; i < ${#ssid}; i++)); do printf -v b '%d;' "'${ssid:i:1}"; ssid_kf+=$b; done
else
  ssid_kf=$ssid
fi
psk_kf=${psk//\\/\\\\}

profile=$(cat <<EOT
# /etc/NetworkManager/system-connections/digipack-home.nmconnection (mode 600)
# Home Wi-Fi for maintenance (ssh over the LAN). Outranks the "digipack" AP (priority
# 100); NetworkManager scans before autoconnecting, so away from home the AP comes up.
# Generated $(date -u +%FT%TZ) by digipack/stage-home-wifi.sh. Remove with:
#   sudo nmcli connection delete digipack-home
[connection]
id=digipack-home
type=wifi
interface-name=wlan0
autoconnect=true
autoconnect-priority=200

[wifi]
mode=infrastructure
ssid=$ssid_kf

[wifi-security]
key-mgmt=wpa-psk
psk=$psk_kf

[ipv4]
method=auto

[ipv6]
method=auto
EOT
)

dest="~/digipack/home-wifi.nmconnection"
printf '%s\n' "$profile" | ssh "$host" "umask 077; mkdir -p ~/digipack && cat > $dest && chmod 600 $dest && echo shipped: \$(hostname):$dest \$(wc -c < $dest) bytes, mode \$(stat -c %a $dest)"
echo "WIFI_SSID: ${#ssid} chars$([ "$ssid_kf" = "$ssid" ] || echo ' (written as a byte list)')   WIFI_PSK: ${#psk} chars"
echo "Next: Claude runs build.sh with it, then deletes it from $host."
