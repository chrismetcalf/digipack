# digipack: minimal Dire Wolf TNC image for the KT-8900 manpack

This repo builds an SD-card image for a **Pi Zero W + DigiRig** that turns the "KYT manpack"
(a QYT KT-8900 mobile radio in a pack) into a KISS TNC for phone apps such as aprs.fi and
RadioMail. It also holds the debugging record for the card and radio cable.

Split out of `~/src/github.com/the infra repo/digipack/` on 2026-12-12. The history up to
then lives in that repo's untracked copy, and everything that matters is restated here. It
replaces the DigiPi `manpack` card (`the infra repo/digipi/`), which was unreliable with
this radio and the DigiRig.

---

## ▶ Where we left off (2026-12-15, 07:30 UTC): hub HAT in, no drops since, Winlink works

**Since the Waveshare hub HAT went in, there have been 0 USB drops.** That covers about 85
Winlink SABMs, 22 test frames, 22 digipeats, one Winlink session and 1.5 h of digipeating. Before
the HAT, the pack also went 25 transmissions clean before failing, so this is a strong sign, not
proof. **The cause of the drops is still unknown.**

**2026-12-13 11:04, stuck PTT (before the HAT):** during a RadioMail Winlink attempt, USB dropped
0.17 s into a transmission (`disabled by hub (EMI?)`, then `USB disconnect`) and PTT latched on.
This is the failure that "Stuck PTT is still possible" (below) warned about. The radio's TOT is
still the only backstop.

**The hub HAT:** a Terminus `1a40:0101`, 4 ports, 480M. The DigiRig is on HAT port 3 and its
CP2102N and CM108 still come up at full speed (12M). It fits with the screen.

**Results, 2026-12-14/15 UTC:**

| Test | Result |
| --- | --- |
| Wiggling the plugs, radio off (~45 s) | 0 drops |
| 10 frames, pack still, full power | 10 of 10 decoded by K1NOT-10, 0 drops |
| 10 frames, pack being moved | 10 of 10 decoded, 0 drops |
| Digipeating run 1 (35 min, stopped by the user) | 65 heard, 8 repeated, 0 drops. Whip, then J-pole |
| Frame with path `WIDE2-1`, on the J-pole | **repeated by K1RPN-10** |
| **Winlink to W7MIR-12**, RadioMail, J-pole | **connected** ("Welcome to the MIRO Station 92 gateway!"), 0 drops |
| W7AUX-10 (145.050), N7RDE-11 (144.930) | no reply to 11-17 SABMs each, nothing heard from them. Not the pack's fault as far as is known |
| Digipeating run 2 (1 h, auto-off) | 229 heard, 14 repeated, 0 drops. Levels 33-50. **Antenna not recorded** |

- **The antenna for most of this was the user's borrowed J-pole**, so **the whip-in-the-pack
  case, which is what dropped before, is still barely tested** with the HAT.
- **Wi-Fi fallback quirk:** if home Wi-Fi isn't seen at boot, the card raises the AP and stays
  there until a reboot. Signal at the pack is about -78 dBm. Several boots on 12-14 came up in AP
  mode, and others ended in power cuts (no shutdown marker in the journal). **Fixed 2026-12-15 by
  `digipack-wifi-check`** (see Wi-Fi under Image design); the AP-mode path isn't tested yet.
- **Amp:** the user tried a **Tokyo Hy-Power HL-35V** (rated 0.5-5 W in, 16-35 W out). Driving it
  from the KT-8900 at 25 W is about 5x overdrive: use the radio's low power, and turn off the amp's
  preamp. With the amp in line, RX clipped at level 199.
- **RX level drifts with the knob:** it read 199 (clipping) until the user reset it to the paint
  mark, then 54. Since then 33-50.
- **Winlink gateways:** confirm a gateway does **Packet 1200** before trying it. W7ACS-7 is VARA
  only. W7MIR-12 works from home. W7AUX-10 is packet on 145.050. W7AW-10 is on 439.850 (Packet and
  VARA FM).
- **RadioMail doesn't discover the TNC:** enter it by hand: host `<home-IP>` at home or
  `192.168.73.1` on the AP, port 8001.
- `tools/kiss-tx.py --path WIDE2-1` asks for digipeating.

**Next:**
1. A long digipeating run **on the whip, pack closed and worn**.
2. Test the AP away from home (phones joining is still untested).
3. Build and test a new image: `build.sh` includes the patched driver and the 22% TX level, but
   **has not been run since**. the build host's disk was 100% full on 2026-12-13.
4. A PTT backstop besides the radio's TOT (a hardware timer on the PTT line). Check the TOT is
   set short (30-60 s).
5. Test `digipack-wifi-check` from the AP: boot away from home Wi-Fi, then bring it in range.
6. The cleanup list below.

**Done 2026-12-15:**
- **Dire Wolf backs off when it keeps dying** (see "The DigiRig is found at every start").
  Tested on the card: the third quick restart waited 60 s.
- **Root is read-only** on the card (overlayroot). See "Changing the card" below.
- **`digipack-wifi-check`** leaves the AP for home Wi-Fi when it comes into range.

## 2026-12-13, 10:45 UTC: working TNC, USB drops unexplained

**The pack works as a TNC end to end.** From aprs.fi on the user's phone (`K1NOT-4`): two beacons
were heard and repeated by K1NOT-10, and a message to `WXBOT` was acked and answered over the air.

- **TX audio decodes:** K1NOT-10 logged 11 of 11 `kiss-tx.py` frames at `TX_LEVEL=22%`. That was
  strong signal at close range, so it says nothing about range or exact deviation.
- **RX level is 53-57.** The user put a paint mark on the radio's volume knob at that position.
- **Starting Dire Wolf no longer keys the radio** (patched `cp210x` driver, see "Startup keying").
- **The USB drops did not come back,** on either supply, so **the buck is not shown to be the
  cause.** All at full power, TX lead in, old USB cable, no isolator:

  | Test | TX light | Drops |
  | --- | --- | --- |
  | 5 starts, battery pack, stock driver | flashed | 0 of 5 |
  | 5 starts, **buck**, stock driver (the setup that dropped 4 of 5 on 12-12) | 5 of 5 | 0 of 5 |
  | 5 starts, buck, patched driver | none | 0 of 5 |
  | 1 + 10 APRS frames, buck, patched driver | not counted for the 10 | 0 of 11 |
  | 3 packets from aprs.fi, buck, patched driver | not recorded | 0 of 3 |

- **What changed since 12-12:** the DigiRig's USB cable was unplugged and replugged, the Pi's power
  lead was swapped twice, and things in the pack probably moved. Suspects: a poor USB or power
  connection, or cable position (RF).
- **The isolator plus a new USB cable did not work:** the DigiRig never enumerated
  (`usb usb1-port1: attempt power cycle`). Not yet known which of the two is at fault.

**Next:**
1. One-hour digipeating run on 144.390 (needs the user's go).
2. Winlink over packet with RadioMail. Untested.
3. Fit the Waveshare hub HAT on its own (check it fits with the screen on the GPIO header). The
   "before" result is 10 frames, 0 drops. `start-test.sh` no longer keys, so it no longer provokes
   drops unless the stock driver is put back.
4. Test the pack closed and worn, and the AP away from home (phones joining is still untested).
5. Build and test a new image: `build.sh` now includes the patched driver and the 22% TX level,
   but **has not been run since**. the build host's disk was 100% full on 2026-12-13.

**Did the home station hear it?** `ssh <the home iGate>` (now the Graywolf host), then
`journalctl -u graywolf --since ... | grep 'source=K1NOT'`. aprs.fi's lookup only finds stations
that sent a position. **Before sending test frames, check Dire Wolf's log for received packets:**
on 2026-12-13 the radio was on 144.390 when everyone thought it wasn't.

The rest of this section is the 2026-12-12 record. Its State and Next steps are superseded above
where they differ.

### 2026-12-12: TX side knocks the DigiRig off USB

**State:**
- **RX works.** On 144.390 it decodes K1NOT-10. Volume was knocked up to level 194, then
  turned down to **72** (target about 50).
- **TX works, unreliably.** 6 APRS frames went out cleanly through the TX lead and PTT
  released, but the DigiRig still drops off USB in some conditions.
- **The Pi no longer reboots.** No reboot was seen on 2026-12-12, only USB drops. Dire Wolf
  recovers from a single drop in about 6 s.

**The failure signature** (the whole DigiRig: hub, CP2102N, CM108):
```
usb usb1-port1: disabled by hub (EMI?), re-enabling...
usb 1-1: USB disconnect
```
"EMI?" is only the kernel's guess. No undervoltage was ever flagged (`get_throttled` 0x0).

**What changed in the pack on 2026-12-12:** feedline re-routed, battery moved between the Pi
and the antenna, then the feedline ferrite moved up to the antenna.

**Results, in order:**

| Test | USB drops |
| --- | --- |
| Hand mic, after the re-route, ferrite mid-run | 1 in about 5 key-ups |
| Hand mic, ferrite at the antenna (last 10: pack closed, full power) | 0 of 16 |
| TX lead, real APRS frames | 0 of 6 |
| Wiggling the USB plugs, radio off | 0 |
| Dire Wolf starting, on 144.390, pack being handled | 1 drop, then 4 clean, then **11 of 11** |

Then `tools/start-test.sh`, 5 Dire Wolf starts per run:

| Pi power | Radio | TX lead | Drops |
| --- | --- | --- | --- |
| Buck | Off | In | 0 of 5 |
| Buck | On, full power | In | **4 of 5** |
| Buck | On, full power | Unplugged | 0 of 5 |
| Buck | On, low power | In | **3 of 5** (user was pressing buttons in the 2 clean ones) |
| **Battery pack** | On, full power | In | **0 of 5** |

In the loop, every drop came 0.25-0.45 s after Dire Wolf started. Dire Wolf exits on a drop
and systemd restarts it 5 s later, so **one bad start can loop**.

**What is and isn't known:**
- A drop on a Dire Wolf start needs the radio on **and** the TX lead connected.
- **Power side is the main suspect**, from one 0-of-5 run. Not yet repeated, and not yet
  shown to come back on the buck. Changing supplies may also have moved cables.
- Each start keyed the radio (confirmed 2026-12-13), so these runs were all short transmissions.
- The TX and RX leads have **no ferrites**. The user plans to solder the cable up properly.

**Next steps:**
1. **Before soldering, on the old cable:** repeat `start-test.sh` on the battery pack, then
   go back to the buck with nothing else changed. **Watch the TX light on every run.**
2. **If it is the power side,** separate the causes:
   - ground loop (radio return current through the audio grounds, DigiRig, USB and Pi): an
     isolated 12->5 V converter of about 10 W, or USB isolation
   - battery sag, or noise through the buck: running the buck from its own 12 V battery
     removes the shared ground and the sag but keeps the buck
   - **USB isolator** (the user has one; model not recorded) between the Pi and the DigiRig,
     on the buck: no drops means the DigiRig-to-Pi ground or USB power was the path. It must
     do full speed (12 Mbps) and feed the DigiRig enough current.
   - the **Waveshare 4-port USB hub HAT** (bought 2026-12-12) is not isolated, so it is not
     a fix for a ground path. Leave it out until the drops are solved.
3. **If it is RF:** ferrites on the TX and RX leads at the DigiRig, a counterpoise at the
   antenna base (about 19 in for 2 m), shielding. A 25 W dummy load splits RF from current.
4. **Then solder the cable,** ferrites close to the DigiRig, pin 7 (+8 V) insulated. Re-test.
5. ~~Confirm the TX level decodes~~ (done 2026-12-13).
6. **Long digipeating run** on 144.390, and a run with the pack worn.
7. **Stuck PTT is still possible** if USB dies mid-transmission. The radio's TOT is the only
   backstop. Also stop Dire Wolf from looping on repeated drops.
8. **Cleanup once debugging is done:**
   - remove `/etc/systemd/journald.conf.d/zz-debug-persistent.conf` (now also
     `SyncIntervalSec=1s`) and `/var/log/journal` on the card
   - remove `/root/digipack-display.bak` and `/root/digipack.default.bak` on the card
   - `sudo nmcli connection delete digipack-home` (the home Wi-Fi profile; see Rules)

**Debugging notes:**
- **Reset cause:** `vcgencmd get_rsts` reads `1000` after a power-on and `1020` after an
  ordinary `reboot`, so the `20` bit alone doesn't prove a watchdog reset. Raspberry Pi OS arms the hardware watchdog (1 min), so a
  hang can look like a spontaneous reboot.
- Without `SyncIntervalSec=1s` the journal syncs every 5 min and loses the crash.
- SSH multiplexing drops with the Wi-Fi: use `-o ControlPath=none`, and run tests on the card
  with `nohup`.

**First failures, 2026-12-11 (before the re-route):** the first APRS frame dropped the whole
USB tree and left **PTT stuck on** until the user cleared it. Two 2 s hand-mic key-ups then
each rebooted the Pi, with the TX lead unplugged.

**Other loose ends:**
- **Rear-jack readings:** the 2.3 Ω / 2 Ω readings were taken with the plug *in* the radio. A
  short inside the cable's plug would read the same. Confirm with the cable alone, which
  should read open. It doesn't change the TX plan.
- **RX level:** the radio's volume works only near minimum, where a small bump clips. A
  resistor divider in the RX line would let the knob sit mid-travel.

---

## Rules for working on this

- **Never key the transmitter without the user's explicit go for that test.** `tools/kiss-tx.py`
  and anything that asserts RTS on the CP210x count as keying. So does `tools/rts-check.py`.
  **Starting Dire Wolf keys it briefly too with the stock `cp210x` driver** (any image without
  the patch, or after a kernel update). There are no beacons, and digipeating is **off at
  every boot**. While `digipack-digi` has it on, the radio transmits by itself.
- **Confirm before state changes on the card:** package installs, service restarts, config
  edits, reboots. Read-only checks are fine.
- **Secrets:**
  - `.env` (`WIFI_SSID`/`WIFI_PSK`) is the user's to read. `stage-home-wifi.sh` is
    **run by the user**, and Claude never reads `.env`.
  - **An image built with the home profile contains the home PSK:** never share it, never
    commit it (`.gitignore` covers `*.img*`).
  - Delete the staged `home-wifi.nmconnection` on the build host after a build.
- **Commit or push only when asked.**

## Reaching the card

| | |
| --- | --- |
| At home (now) | `ssh pi@<home-IP>` on the `digipack-home` NM profile (priority 200). Keys only. **No `~/.ssh/config` alias.** |
| In the field | its own AP: SSID **`digipack`**, PSK set by the user (not recorded here), `ssh pi@192.168.73.1` or `pi@digipack.local` |
| sudo | NOPASSWD. `pi` password locked; login shell bash |
| Clock | UTC; no RTC |

**SSH over Wi-Fi is slow and stalls,** with output stuck for 60–120 s. wlan0 power save is on
in station mode (RTT 4–321 ms, 10% loss). So:
- use `timeout 100` or more, or run checks in the background
- filter the `SSH may not work…`/`rptl.io` banner and the `setlocale` warning
- a stall can also mean the card just rebooted: `ping` and `uptime` tell them apart

The fix, not yet applied, would be `wifi.powersave=2` in an NM conf.d drop-in (AP mode is
unaffected).

**Live state on the card (2026-12-13):**
- **Patched `cp210x` driver** in `/lib/modules/6.18.50+rpt-rpi-v6/updates/` (see "Startup keying").
- **Dire Wolf:** `direwolf.service`, started via `/usr/local/sbin/digipack-direwolf`.
  - Banner: `digipack: DigiRig audio card 0, PTT /dev/ttyUSB0 (RTS), TX 22%, RX 43%, digipeat off`.
  - Logs: `journalctl -u direwolf -f`.
- **DigiRig:** the CP210x is
  `usb-Silicon_Labs_CP2102N_USB_to_UART_Bridge_Controller_a44b7e421bcef011baa88cc5e9520995-if00-port0`.
  The CM108 is `0d8c:0012`. The mixer is re-applied on every Dire Wolf start
  from `/etc/default/digipack`: `TX_LEVEL=22%` (Speaker 8/37), `RX_LEVEL=43%`.
- **Generated Dire Wolf config:** `/run/direwolf/direwolf.conf`. `MYCALL` from `CALLSIGN=` in `/etc/default/digipack` (the card: `K1NOT`), `PTT
  /dev/ttyUSB0 RTS`, `TXDELAY 30`, `TXTAIL 10`, KISS 8001, AGW 8000, no beacons.
- **TEMPORARY:** `/etc/systemd/journald.conf.d/zz-debug-persistent.conf` (`Storage=persistent`,
  `SystemMaxUse=32M`) plus `/var/log/journal/`.

## Hardware

- **Board:** an **original Pi Zero W v1.1** (single-core ARMv6, read off the silkscreen
  2026-11-16), not a Zero 2 W.
- **Screen:** 1.3" 240x240 ST7789 (Adafruit Mini PiTFT, DigiPi's wiring). It shows:
  - Wi-Fi/AP state and clients, and the IP
  - TNC/DigiRig state and apps connected
  - the last station heard and its audio level
  - RX/TX counts and uptime
  - a second page with the last 5 packets (RX, DIGI, TX)
  - **Buttons:** hold GPIO23 for 1.5 s to toggle `WIDE1-1` digipeating; press GPIO24 to switch pages
- **DigiRig:** a CM108 sound card plus a CP2102N serial chip, behind its own USB hub. PTT is
  on **RTS**. The cable goes into the DigiRig's **AUDIO** jack (TRRS):
  - **tip** = audio **in** (from the radio's speaker)
  - **ring 1** = audio **out** (to the radio's mic)
  - **ring 2** = PTT (pulled to ground to key)
  - **sleeve** = ground
- **Radio:** a **QYT KT-8900, plain, not a D** (the label checked 2026-11-17). Digirig's
  KT-8900**D** cable table doesn't apply.
- **Power:** the radio and the Pi currently share one battery (see the TX problem above).

## The physical manpack: plan vs. as-built

The build plan is the vault note
`<vault>/01 - Personal/01.10 - Projects/01.10.50 - Radio/KT8900 Manpack Build Plan.md`
(2,234 lines, last reviewed 2026-09-10/13, written before the build began). **It is a plan, not an
as-built record,** and reality has since diverged:
- it assumes a Pi Zero **2** W running DigiPi, with no screen
- its §4 cable table is the KT-8900**D** one, which is wrong for this radio

Its "📌 Settled" table near the top is its own summary. When it disagrees with this file,
trust this file for anything measured.

**The planned pack, from the plan:**

| Area | Plan |
| --- | --- |
| Battery | **BtrPower 12 V 10 Ah LiFePO4**, 10 A BMS, 152.4 × 95.25 × 63.5 mm, about 1 kg |
| Radio draw (third-party bench figures, ±20%) | RX 0.27 A; TX 2.7 A (VHF low) to 3.0–3.3 A (high). QYT rates the DC input 13.8 V, 7 A peak. **It won't transmit below 10 V.** |
| Power layout | One battery feeding **two separately fused branches** on PowerPoles. The main fuse is **7.5–10 A** (it must blow before the 10 A BMS). The radio keeps its factory-fused lead. A **2 A** fuse protects a **12→5 V buck** (≥2 A out, input ≥14.6 V, a real switcher) that feeds the Pi. |
| Wiring | 14 AWG on the radio branch, 20–22 AWG on the Pi branch; short, twisted 12 V/5 V leads; ferrites on both sides of the buck and on the USB lead. An optional DC-rated ≥10 A master switch on the connector edge. |
| USB | A **USB HAT** on the GPIO header fans the Pi's one USB port out to the DigiRig and a cabled u-blox GPS puck. A micro-USB dongle hub is the field spare. |
| Enclosure | A "Delta Bag" knock-off: clamshell, opens to the right, dual loop fields. The radio and electronics go on a laser-cut panel (two layers of 3 mm birch, 223 × 144 mm) Velcroed inside. The battery is in the opposite half or outside. Run it open to vent; the radio's fan edge faces right. |
| Antenna | A ¼-wave whip on a fold-over hinge, on a **~490 mm aluminium MOLLE spine bonded to the coax shield as a counterpoise**. RG-316 through a drainage eyelet or SO-239 bulkhead. A roll-up J-pole for deployed use. **Plan: a common-mode choke at the feedpoint.** |
| Callsign | The plan says **K1NOT-7**. digipack uses `CALLSIGN=K1NOT` on the card. **The repo default is `N0CALL`** (2026-12-15), so nobody else ships the user's call by accident. |

**Why it matters for the TX problem:** the plan's risk table predicted this failure.
- **Risk #4, common-mode current on the coax braid:** "Pi/DigiRig lockups or USB dropouts
  **only when transmitting**". The fix is a common-mode choke (several turns of coax through
  a large ferrite, or a commercial 1:1 choke) at the feedpoint, plus a sane counterpoise.
- **Risk #8a, USB hub RF sensitivity:** ferrite the hub's cable, and suspect the hub before
  the radio. lsusb shows a **`0424:2412` hub** on the card, probably the HAT or DigiRig's own.
- **Risk #3, buck-converter RF hash:** it raises the noise floor, so A/B test with the buck
  off and on.
- **Phase 4 (power integration)** includes "verify 5 V under load before connecting the Pi"
  and a noise A/B test. It was never recorded as done.

**As-built (from the user, 2026-12-12):**

| Area | As built |
| --- | --- |
| Pi power | A 12→5 V **buck converter** on the shared battery. **The buck branch is not fused**; the plan called for 2 A. Which converter, and its ratings, are still unrecorded. |
| Fusing | A fuse on the **main power line** and one on the **radio's lead**. Ratings unrecorded. |
| RF suppression | **Chokes/ferrites on all USB lines and on the feedline.** |
| Antenna | A **~28 in folding, flat "tactical" whip**, the foldable tape-style type (corrected 2026-12-12; first described as a 3-foot quarter-wave). Its make, model and bands are unrecorded. The **feedpoint is about 5 inches from the Pi** (corrected 2026-12-12; first recorded as 60 in). |
| USB | Until 2026-12-14, **no external hub or HAT:** the DigiRig was plugged straight into the Pi. The `0424:2412` hub in lsusb is **the DigiRig's own internal hub**, which joins its CP2102N and CM108. **Since 2026-12-14, the Waveshare hub HAT** (`1a40:0101`) sits between them; see the top. |
| TX power | **Full power** (25 W on VHF, roughly 3–3.3 A, maybe 4 A). |

**What this changes:**
- **RF and power are both strong suspects.**
  - The chokes and ferrites are in, but the feedpoint is about 5 in from the Pi at 25 W.
    That near field can couple straight into the Pi and the DigiRig, whatever is on the
    cables.
  - Full power is also the biggest current step on the shared battery at key-up.
- Still unknown: how the buck's input is tapped. Is it a separate run to the battery, or does
  it share a lead or ground return with the radio? Shared wiring puts the radio's TX current
  dip directly on the buck's input.
- **Safety gap:** the buck branch has no fuse of its own, so a fault in its thin wire is
  protected only by the main fuse. The plan specifies **2 A ATC** on that branch.

**Discriminating tests, best first:**
- **Dummy load at FULL power, everything else unchanged.** This is the cleanest split: full
  TX current, no radiated field near the Pi.
  - **It survives:** it's RF. Fixes:
    - move the antenna or feedpoint away from the electronics, or put it outside the pack on
      the planned MOLLE spine
    - shield the Pi and DigiRig (a metal box, or foil-lined)
    - more choke turns at the feedpoint
    - run low power when body-worn
  - **It still reboots:** it's power. Go to the power-bank test.
- **Pi on a USB power bank, radio at full power into the antenna.** If it survives, it's the
  power path.
- **No dummy load?** Key on LOW power. If it survives, the cause is TX-level dependent (RF or
  current), which is still useful.
- **Power-path fixes:**
  - a separate fused run for the buck, straight to the battery terminals
  - a big input capacitor
  - check the buck's minimum input voltage against the sag

## Radio wiring (QYT KT-8900, plain, not D)

**Rear 3.5 mm jack: RX only.** It's **3-pole**:
- **tip** = switched speaker audio (the radio's speaker mutes when plugged in)
- **ring** = a low-impedance line (~0.9 V DC on, ~2.3 Ω to ground off; likely an amp
  output). It isn't MIC or PTT.
- **sleeve** = ground

A TRRS plug's ring 2 lands on the jack's sleeve contact, which is why it once looked 4-pole.
Miklor's notes call this jack programming-only with no speaker jack; **this unit differs**.
Its programming cable goes in the **front** 3.5 mm jack, which the manual labels "DATA,
Programming Jack".

**Front RJ-45 mic jack: TX.** The pinout comes from **QYT's own manual** ("Overview of the
Front Panel", manual p. 2, drawn looking into the socket with pin 1 on the left):

| Pin | Function | Wire (T568B patch-cable lead) | Goes to |
| --- | --- | --- | --- |
| 1 | Data Input | orange-white | unused |
| 2 | RPT CTRL | orange | unused |
| **3** | **MIC** | **green-white** | DigiRig **ring 1** (audio out) |
| **4** | **MIC Ground** | **blue** | DigiRig **sleeve** |
| **5** | **PTT** | **blue-white** | DigiRig **ring 2** (PTT) |
| **6** | **GND** | **green** | DigiRig **sleeve** |
| 7 | +8V DC Out | brown-white | **unused: cut back and insulate on its own** |
| 8 | Null | brown | unused |

- The manual is a scanned PDF with no text layer:
  `https://www.qytradio.com/uploadfile/downloads/8900%E4%B8%AD%E6%80%A7%E8%8B%B1%E6%96%87%E8%AF%B4%E6%98%8E%E4%B9%A6.pdf`.
  Render a page with `pdftoppm -r 200 -png -f 3 -l 3`; PDF page 3 is manual pp. 1–2.
- The pinout matches an unverified KT-8900R post on the Digirig forum.
- The user identified the wire colours by looking at the plug: brown is pin 8, blue is 4.
- Check on the plug with the radio on: **pin 7↔6 ≈ +8 V** confirms the order isn't mirrored.

**Current cable, as built 2026-12-11:**
- DigiRig **tip ↔ rear-jack tip**, and **sleeve ↔ sleeve** (RX)
- DigiRig **ring 2 → RJ-45 pin 5**, **ring 1 → pin 3**
- sleeve → pins 4 and 6

The radio's mic input wants tens of mV, so start with a low DigiRig TX level.

## Startup keying and the patched cp210x driver

- **Cause:** the kernel's `tty_port_block_til_ready()` raises DTR and RTS on every open unless the
  port's speed is 0 (B0). Dire Wolf clears RTS straight away, but the radio has already keyed. No
  Dire Wolf setting avoids it.
- **Fix:** `kernel/cp210x-no-rts-on-open.patch` makes the port start at B0. Nothing is sent over
  the port, and PTT switching still works at B0.
- **Build:** `kernel/build-cp210x.sh [--install]` on the card (headers and gcc are in the base
  image; it downloads the driver source unless given one). The undo is in its header.
- **Check, RADIO OFF:** `sudo python3 tools/rts-check.py`. Stock driver: RTS ON after open.
  Patched: off.
- **In images:** `build.sh` runs it for the v6 and v7 kernels and checks the result (added
  2026-12-13, no image built since). Any image built before that keys at every boot.
- A kernel update on the card brings the stock driver back.

## Image design: choices worth not re-deriving

Base: Raspberry Pi OS Lite **trixie armhf** (`2026-10-06-raspios-trixie-armhf-lite`). It
boots the Zero W (`kernel.img`) and the Zero 2 W (`kernel7.img`) from the same card.
Everything is baked at build time, so **the card never needs internet**, to flash or to run.

| | |
| --- | --- |
| Hostname | `digipack` (`digipack.local` over mDNS) |
| AP | SSID `digipack`, PSK `12345678` in images (the card's was changed by the user), ch 6, 2.4 GHz, WPA2; **192.168.73.1/24**, DHCP via NM `shared` |
| TNC | Dire Wolf 1.7 (rebuilt for ARMv6), **KISS TCP :8001**, AGW :8000, 1200 baud, `MYCALL` from `CALLSIGN=` in `/etc/default/digipack`: **`N0CALL` by default**, `sudo CALLSIGN=... ./build.sh` bakes one in. While it's N0CALL, `digipack-digi on` refuses and `digipack-direwolf` leaves out the DIGIPEAT line. `tools/kiss-tx.py` needs `--src` |
| Discovery | avahi advertises `_kiss-tnc._tcp` port 8001 as "Dire Wolf on digipack" |
| Login | `pi`, **keys only**: the keys repo's 13 authorized_keys (from `the infra repo/the keys repo`); NOPASSWD sudo; password locked |

**Phone setup:**
- **aprs.fi (iOS):** join the `digipack` Wi-Fi, and the TNC appears under KISS TNC discovery.
  aprs.fi 2.7.0 and later can also add a TCP TNC by hand.
- **RadioMail:** Packet → KISS over TCP → host `192.168.73.1`, port `8001`, entered by hand (it
  doesn't discover the TNC). At home the host is `<home-IP>`. It sets TXDELAY 30 over KISS.

- **It's 32-bit because the board is a Zero W.**
  - The first build (2026-11-14) used the arm64 Lite base. On the Zero W v1.1 the green LED
    blinked **8 times in a loop** and nothing started. There's no ARMv6 kernel in an arm64
    image, and the ARM1176 can't run AArch64 at all.
  - `build.sh` now refuses to call an image good without:
    - `kernel.img` and `bcm2708-rpi-zero-w.dtb`
    - `arm_64bit` unset
    - a `direwolf` whose ELF says `Tag_CPU_arch: v6`
- **Dire Wolf is rebuilt here without NEON.** `build-direwolf-armv6.sh` produces
  `direwolf_1.7+dfsg-2+deb13u1+armv6_armhf.deb`, held with `apt-mark hold`.
  - **Why:** the archive's armhf direwolf carries `Tag_FP_arch: VFPv3` and
    `Tag_Advanced_SIMD_arch: NEONv1`, with 387 NEON instructions across all 15 binaries.
    Direwolf's `cmake/modules/FindCPUflags.cmake` `try_run()`s a NEON test on the *build*
    machine and adds `-mfpu=neon` when it passes. On the Zero W the result dies with SIGILL
    immediately.
  - **The fix:** the script patches that test to `if(FALSE)`, rebuilds the package in a
    throwaway chroot of the armhf base, and refuses the result if any ELF is tagged
    NEON/VFPv3. `build.sh` checks the same for direwolf and the display's packages.
  - **Not a problem:** other NEON-tagged libraries (openssl, libjpeg, libwebp, gcrypt,
    nettle, abseil hwaes, `libarmmem-v7l`) pick their code path at runtime.
- **Home Wi-Fi for maintenance (optional).**
  - The user runs `stage-home-wifi.sh`. It reads `WIFI_SSID`/`WIFI_PSK` from this repo's
    `.env` (or `$DIGIPACK_ENV`), prints only lengths, and ships a `digipack-home` NM profile
    (mode 0600) to `the build host:~/digipack/home-wifi.nmconnection`. `build.sh`'s 5th argument
    installs it.
  - The profile has priority **200** vs the AP's **100**. NetworkManager holds Wi-Fi
    autoconnect while a scan runs (NM 1.52 `nm-device-wifi.c`, `get_autoconnect_allowed()`).
    So at home the card joins the LAN, and anywhere else it raises the AP.
  - The screen shows "home Wi-Fi · no AP" in that mode.
  - `.env` used to live in `~/src/github.com/the infra repo/.env`. This repo doesn't have
    one yet: the user creates it, or sets `DIGIPACK_ENV`.
- **One ARMv6 core** is shared by Dire Wolf's demodulator and everything else. So the status
  screen:
  - runs at `Nice=15`
  - skips the 115 KB SPI push when the frame is unchanged
  - repaints every 30 s regardless, because RF from the transmitter can garble an SPI panel
- **No default gateway and no DNS in the DHCP offer**
  (`/etc/NetworkManager/dnsmasq-shared.d/no-gateway.conf`).
  - **Why:** iOS then keeps cellular for the internet (aprs.fi maps, RadioMail's CMS) and
    uses this Wi-Fi only for the local subnet.
  - NM `firewall-backend=none`.
  - Checked against NM 1.52 `nm-dnsmasq-manager.c`: NM only adds `option:router` and
    `dns-server` when the interface has a default route or nameservers, and ours has neither.
- **Dire Wolf's own `DNSSD` does nothing here.** Debian's build isn't linked against
  libavahi-client, so the advertisement is a static avahi service file instead. It's
  advertised even while Dire Wolf is down; the app then connects and gets refused.
- **The DigiRig is found at every start, not configured.**
  - `direwolf.service` runs `/usr/local/sbin/digipack-direwolf`. It finds the CM108 through
    `/proc/asound/card*/usbid` and the PTT tty through
    `/dev/serial/by-id/usb-Silicon_Labs_CP210*`.
  - It fills `/etc/digipack/direwolf.conf.in` into `/run/direwolf/direwolf.conf`, sets the
    mixer and execs Dire Wolf.
  - No DigiRig means exit 1 with a message. `Restart=always` every 5 s with
    `StartLimitIntervalSec=0`, so plugging the DigiRig in after boot just works.
  - **Backoff (2026-12-15):** a run shorter than 120 s that ended in the last 10 min counts as
    short. From 3 short runs, each start waits 60 s, doubling to a 10 min cap, before running
    Dire Wolf. The history is `/run/direwolf/starts{,.runs}` (`RuntimeDirectoryPreserve=yes`
    keeps it across restarts). `digipack-digi` deletes it, since its restarts are wanted. So does
    a reboot. **Restarting by hand with `systemctl restart direwolf` counts**, so three of those
    in a row trigger the wait.
  - Our `/etc/systemd/system/direwolf.service` overrides Debian's unit in `/usr/lib`.
- **The mixer is set on every start:**
  - `Speaker` = TX level and `Mic` capture = RX level, both from `/etc/default/digipack`.
    The current values are `TX_LEVEL=22%` and `RX_LEVEL=43%`.
  - `Mic` **playback** is always muted: it's the CM108's RX→TX monitor loop.
  - AGC is off.
- **Status screen** (`digipack-display.service`, root, 2 s refresh).
  - **Wiring** is from DigiPi 2.2-1's `direwatch.py`: SPI0 CE0, **DC = GPIO25**, 24 MHz,
    240x240 with the visible area at RAM rows 80–319, rotated 180°. The backlight (GPIO22) is
    left at its power-on default.
  - **Driver:** its own ~40-line spidev + libgpiod driver, no Blinka and no numpy. Frames are
    drawn in PIL palette mode and turned into RGB565 with `bytes.translate`.
  - `digipack-display --png F` renders one frame to a file.
- **Reliability settings:**
  - the journal is RAM-only (`Storage=volatile`, 16 MB); this card has a temporary override,
    see above
  - cloud-init, the userconfig wizard, Bluetooth (`dtoverlay=disable-bt`), onboard audio, the
    apt/man-db timers and rpi-eeprom-update are all disabled
  - **Root is read-only on the card since 2026-12-15:** `overlayroot` is installed and
    `overlayroot=tmpfs` is in `cmdline.txt` (`raspi-config nonint do_overlayfs 0`), so a power
    cut can't corrupt it. Everything written to `/` goes to RAM and **is gone after a reboot**,
    including the persistent debug journal. Images ship `overlayroot` installed but **not
    enabled**: Pi OS's first boot writes SSH host keys and the like, which would be lost.
    Enable it after the first boot.
  - **Changing the card:** `sudo raspi-config nonint do_overlayfs 1`, reboot, make the change,
    then `sudo raspi-config nonint do_overlayfs 0` and reboot again. `findmnt /` shows
    `overlayroot` while it's on.
- **Wi-Fi:**
  - `cfg80211.ieee80211_regdom=US` in cmdline
  - `digipack-rfkill.service` unblocks Wi-Fi before NM
  - **`digipack-wifi`** (2026-12-15): `list`, `add SSID [--open] [--priority N]`,
    `remove SSID`, `ap-password`. Passwords are prompted for (or `DIGIPACK_WIFI_PSK`), 8-63
    printable ASCII. Added profiles are named `wifi-<SSID>`, priority 200 by default (it must be
    above the AP's 100). **Every change is also written to the real root with
    `overlayroot-chroot`** when root is read-only, so it survives a reboot. `ap-password`
    restarts the AP if it's up. The card's AP password was changed on 2026-12-15. **Don't write it into
    the repo**: the user asked for it to stay out of the docs. Builds take `AP_PSK=...` to override the profile in `files/`.
  - **`digipack-wifi-check`** (timer: 3 min after boot, then every 5 min). It does nothing
    unless the card is on the AP, a known network exists (any autoconnecting client profile:
    `digipack-home` or one `digipack-wifi add` made) and **no phone is joined
    to the AP**. Then it scans for their SSIDs (read from the NM profiles) with
    `iw scan ap-force`, and if the driver refuses that, it takes the AP down for a ~10 s
    station-mode scan. It tries the ones in range, best priority first, and if none joins it
    brings the AP back.
    So in the field with no phone joined, the AP may drop for ~10 s every 5 min.
  - AP `powersave=2` (off) and `pmf=1` (disabled), to keep the brcmfmac AP on plain WPA2-PSK
  - `/etc/modprobe.d/brcmfmac-digipack.conf` sets `brcmfmac.feature_disable=0x182000` (FWAUTH
    bit 20 + SAE bit 19 + FWSUP bit 13, from `rpi-6.18.y` `brcmfmac/feature.h`). It's a fix
    for phones failing to join the AP, **still untested in AP mode** (see Field history).

## Build (on the build host)

the build host is in `the infra repo/the build host/`: an arm64 kernel with 32-bit compat, so the armhf
chroot runs natively, and NOPASSWD sudo.
- **The kit** lives in `the build host:~/digipack/`: `src/` (a copy of this repo's build files),
  `authorized_keys` and `burn.sh`.
- **Disk:** the build host's disk is tight. It was 88% after a cleanup on 2026-12-11; see its doc.

```
cd ~/digipack
xz -dk 2026-10-06-raspios-trixie-armhf-lite.img.xz      # sha256 in armhf-base.img.xz.sha256
sudo ./src/build-direwolf-armv6.sh 2026-10-06-raspios-trixie-armhf-lite.img debs
# optional, the USER runs (from this repo): ./stage-home-wifi.sh
sudo ./src/build.sh 2026-10-06-raspios-trixie-armhf-lite.img authorized_keys digipack.img \
     debs/direwolf_*+armv6_armhf.deb [home-wifi.nmconnection]
rm -f home-wifi.nmconnection                             # holds the home PSK
xz -T0 -k digipack.img
```

- **Base image:** from
  `downloads.raspberrypi.com/raspios_lite_armhf/images/raspios_lite_armhf-2026-10-06/`.
- **What `build.sh` does:**
  - copies the base and grows root by 512 MiB
  - chroot-installs direwolf, builds the patched `cp210x` (downloads its source) and drops in `files/`
  - enables and disables units, and edits `cmdline.txt`/`config.txt`
  - `fstrim`s, so the `.xz` compresses better
  - prints its checks and exits non-zero if any fail

  It takes about 2 min plus the xz.
- **The current card was built 2026-11-16 01:32** (armhf, ARMv6 direwolf, home Wi-Fi profile).
  `digipack.img.xz` is 549 MB, sha256 `55cc1e6f…`, and passed 25/25 checks.
- **It contains the home PSK.** Copies are at the build host `~/digipack/digipack.img*` and the file server
  `~/digipack/`.
- `files/digipack.default` has had `RX_LEVEL=43%` since then; that change isn't in an image yet.

## Flash

- **Any flasher works:** Raspberry Pi Imager → *Use custom*, balenaEtcher, or `dd`, with
  `digipack.img.xz`.
- **Don't use Imager's "OS customisation":** cloud-init is disabled.
- **From the build host:** `sudo ./burn.sh digipack.img /dev/sdX --yes`. Use a USB **2** port for the
  Alcor reader; see `the infra repo/digipi/CLAUDE.md`. Without `--yes` it only prints
  what it would do. It refuses the disk holding `/`.
- **Offline kit on the file server `~/digipack/`:** the image `.xz` and its `.sha256`, plus
  `balenaEtcher/` v2.1.9 (macOS, Windows and Linux builds, verified). From Windows it's
  `a Windows share`.

## Field history (oldest first)

- **2026-11-16, armhf build on the Zero W v1.1:**
  - It boots, and the `digipack` SSID is visible, but **phones can't join with the PSK**
    (iOS reports a wrong password).
  - This matches a DigiPi-group report about trixie (6.18 `rpi-v6`) hotspots on the Zero W
    v1.1: `nl80211: kernel reports: key setting validation failed` / `supplicant-timeout`.
  - The `feature_disable=0x182000` fix is baked into the 01:32 build but **not yet tested in
    AP mode**, because the card has been on home Wi-Fi.
  - A RAM-only journal leaves no log of a failed join. A future build could dump the
    NM/wpa_supplicant/brcmfmac logs to the FAT partition.
- **2026-11-16, Dire Wolf crash-looped** on the archive's NEON build. Fixed by
  `build-direwolf-armv6.sh`. Since then Dire Wolf runs, with the banner `gpsd hamlib
  cm108-ptt`.
- **Avahi discovery works.** the build host resolves "Dire Wolf on digipack" → <home-IP>:8001, and
  aprs.fi on the iPhone listed the TNC.
- **RX debugging, 2026-11-16 → 17:**
  - The audio started out about 30 dB too low (−78 dBFS). The first cable followed
    Digirig's KT-8900**D** table, which is wrong for this radio: the plain KT-8900 has speaker
    audio on the rear jack's **tip**, where the D has PTT.
  - **RX was fixed with an RX-only cable** (tip↔tip, sleeve↔sleeve):
    - At volume ¼ the DigiRig's analog input clipped. At volume near minimum, hiss was about
      −19 dBFS and Dire Wolf decoded K1NOT-10's packets at level 27–29.
    - `RX_LEVEL` was raised to **43%** (Mic Capture 15). Packets now arrive at **49–52**,
      against a target of 50.
- **2026-12-11, TX lead built** (front RJ-45, above).
  - The rear jack was confirmed 3-pole, with no MIC or PTT.
  - The first TX test led to the USB drop and reboots described at the top.

## Related, in `~/src/github.com/the infra repo/`

- `digipi/`: the old DigiPi `manpack` card, the origin of `burn.sh`, and the Alcor
  card-reader notes.
- `the build host/CLAUDE.md`: the build host. Its rsnapshot problem is filling its disk.
- `the file server/CLAUDE.md`: the offline flashing kit and its Samba share.
- `the keys repo/`: the source of the 13 `authorized_keys` baked into the image.
- `the home iGate/` and `graywolf/`: the home station (K1NOT-10) that hears digipack's test
  packets. To check that a packet reached APRS-IS, use the `aprs` skill or aprs.fi for
  `K1NOT`.
- **The original build plan** is in the vault note `01 - Personal/01.10 - Projects/01.10.50 -
  Radio/KT8900 Manpack Build Plan.md`. Its §4 cable table is the KT-8900D one, which is
  wrong for this radio.
