#!/bin/bash
# tools/start-test.sh -- run ON THE CARD: start Dire Wolf 5 times, 4 s each, and count USB
# drops per start. KEYS THE TRANSMITTER with the stock cp210x driver: only with the user's go. Always ends stopped.
trap 'sudo systemctl stop direwolf' EXIT
drops=0
for i in 1 2 3 4 5; do
  for _ in $(seq 20); do [ -e /dev/ttyUSB0 ] && [ -e /proc/asound/card0 ] && break; sleep 0.5; done
  sleep 2
  s=$(date '+%Y-%m-%d %H:%M:%S.%6N')
  sudo systemctl start direwolf; sleep 4; sudo systemctl stop direwolf
  up=$(journalctl -u direwolf --since "$s" -o cat --no-pager | grep -c 'Ready to accept KISS')
  d=$(journalctl -k --since "$s" -o short-precise --no-pager | grep 'disabled by hub\|1-1: USB disconnect')
  [ -z "$d" ] && r=clean || { r=DROP; drops=$((drops+1)); }
  echo "start $i at ${s#* }: Dire Wolf ready=$up, $r"; [ -z "$d" ] || echo "$d"
done
echo "drops: $drops of 5"
sudo systemctl stop direwolf; systemctl is-active direwolf; uptime
