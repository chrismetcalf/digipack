# digipack

**A packet-radio modem (a KISS TNC) for a backpack radio.** A Raspberry Pi Zero W
and a [DigiRig](https://digirig.net/) turn a QYT KT-8900 mobile radio, carried in a
pack, into a 1200-baud APRS and Winlink station. Phone apps such as aprs.fi and
RadioMail connect to it over Wi-Fi.

This repo builds the SD-card image the Pi runs. It also holds the patches, tools
and debugging notes from getting it to work.

```
        ┌──────────────┐   Wi-Fi    ┌─────────────────────────┐   USB    ┌─────────┐  audio + PTT  ┌──────────┐
        │  iPhone      │ ─────────▶ │  Pi Zero W "digipack"   │ ───────▶ │ DigiRig │ ────────────▶ │ KT-8900  │ ))) 2 m
        │  aprs.fi     │  KISS/TCP  │  Dire Wolf 1.7 soft TNC │  (hub    │ CM108 + │ ◀──────────── │  25 W    │
        │  RadioMail   │  :8001     │  status screen, buttons │   HAT)   │ CP2102N │   speaker     │  mobile  │
        └──────────────┘            └─────────────────────────┘          └─────────┘               └──────────┘
```

**Status (December 2026):** it works end to end.
- APRS beacons and messages from aprs.fi are heard and repeated.
- A Winlink session over packet connected to the W7MIR-12 gateway.
- Fill-in digipeating (`WIDE1-1`) has run for hours.

The open problem is the DigiRig dropping off USB while the radio transmits. It
hasn't happened since a USB hub HAT went in, but the cause is still unknown. See
[Known issues](#known-issues).

---

## Contents

- [What it does](#what-it-does)
- [Hardware](#hardware)
- [Construction](#construction)
- [Software design](#software-design)
- [Using it](#using-it)
- [Building the image](#building-the-image)
- [Flashing](#flashing)
- [Tools](#tools)
- [Known issues](#known-issues)
- [Repo layout](#repo-layout)
- [How this was built: working with Claude](#how-this-was-built-working-with-claude)

---

## What it does

- **KISS TNC over TCP** on port **8001**, plus AGW on **8000**, at 1200 baud (Bell 202 AFSK).
- **Its own Wi-Fi network** in the field (`digipack`), or your home Wi-Fi when it's in range.
- **Advertised over mDNS** as `_kiss-tnc._tcp`, so aprs.fi finds it without typing an address.
- **Optional `WIDE1-1` fill-in digipeating**, switched by a button on the screen. It's **off at every boot**.
- **A 240×240 status screen**: Wi-Fi state, connected apps, the last station heard and
  its audio level, RX/TX counts, and a page of recent packets.
- **Never transmits by itself.** There are no beacons. The radio keys only when an app
  sends a packet, or while digipeating is switched on.
- **Needs no internet**, to flash or to run. Everything is baked into the image.

---

## Hardware

| Part | What it is | Notes |
| --- | --- | --- |
| Computer | **Raspberry Pi Zero W v1.1** | The original, single-core ARMv6. Not a Zero 2 W, which is why the image is 32-bit. |
| Screen | Adafruit Mini PiTFT 1.3" 240×240 (ST7789) | Same wiring as DigiPi. Two buttons: GPIO23 and GPIO24. |
| USB | Waveshare 4-port USB hub HAT (`1a40:0101`) | Added 2026-12-14. No USB drops since. |
| Interface | **DigiRig Mobile** | CM108 sound card, CP2102N serial (PTT on **RTS**), its own USB hub. |
| Radio | **QYT KT-8900** (plain, not the D) | 2 m / 70 cm, 25 W. The KT-8900**D** cable tables do **not** apply. |
| Power | 12 V LiFePO4 (planned: BtrPower 10 Ah) | The radio directly; the Pi through a 12→5 V buck. |
| Antenna | ~28 in folding tape-style whip; a roll-up J-pole when deployed | The whip's feedpoint is about 5 in from the Pi. |
| Pack | "Delta Bag" style clamshell | Electronics on a laser-cut birch panel, Velcroed in. |

### Block diagram

```
                                   ┌───────────────────────── manpack ─────────────────────────────┐
                                   │                                                                │
   ┌─────────────────┐  12 V       │   ┌──────────┐ fuse   ┌──────────────────┐                     │
   │ 12 V LiFePO4    │─────────────┼──▶│ main fuse├───────▶│ QYT KT-8900      │── coax ──▶ whip /   │
   │ battery         │             │   └────┬─────┘ (lead)│ 25 W, 2 m / 70cm │  (choke)   J-pole   │
   └─────────────────┘             │        │             └──▲──────────┬────┘                     │
                                   │        │ 12 V          MIC + PTT   │ speaker audio            │
                                   │        ▼              (RJ-45)     │ (rear 3.5 mm)            │
                                   │   ┌──────────┐           │        ▼                           │
                                   │   │ 12→5 V   │      ┌────┴──────────────┐                     │
                                   │   │ buck     │      │ DigiRig  (TRRS)   │                     │
                                   │   └────┬─────┘      │ CM108  ◀▶ audio   │                     │
                                   │        │ 5 V        │ CP2102N ─▶ PTT    │                     │
                                   │        ▼            └────────▲──────────┘                     │
                                   │   ┌────────────────────┐     │ USB (ferrites)                 │
                                   │   │ Pi Zero W          │     │                                │
                                   │   │  + USB hub HAT ────┼─────┘                                │
                                   │   │  + 240×240 screen  │                                      │
                                   │   └─────────┬──────────┘                                      │
                                   └─────────────┼──────────────────────────────────────────────────┘
                                                 │ 2.4 GHz Wi-Fi
                                                 ▼
                                        phone: aprs.fi, RadioMail
```

---

## Construction

### The radio cable

The KT-8900 splits the job across two jacks. Receive comes off the **rear 3.5 mm
jack** and transmit goes in the **front RJ-45 mic jack**. The DigiRig takes both on
one TRRS plug, so the cable is a Y:

```
  DigiRig AUDIO jack (TRRS)                         QYT KT-8900 (plain)
  ─────────────────────────                         ───────────────────

   tip     (audio IN)  ◀──────────────────────────  rear 3.5 mm  tip     (speaker, switched)
   sleeve  (ground)    ───────────────────────┬───  rear 3.5 mm  sleeve  (ground)
                                              │
   ring 1  (audio OUT) ───────────────────────┼──▶  RJ-45 pin 3  MIC       green-white
   ring 2  (PTT)       ───────────────────────┼──▶  RJ-45 pin 5  PTT       blue-white
                                              ├──▶  RJ-45 pin 4  MIC GND   blue
                                              └──▶  RJ-45 pin 6  GND       green

                       RJ-45 pin 7  +8 V DC out  (brown-white)  ── CUT BACK AND INSULATE
                       pins 1, 2, 8  unused
```

**The front RJ-45 pinout**, from QYT's own manual (p. 2, looking into the socket, pin 1 on
the left). Wire colours are for a T568B patch lead:

| Pin | Function | Wire | To |
| --- | --- | --- | --- |
| 1 | Data in | orange-white | — |
| 2 | RPT CTRL | orange | — |
| **3** | **MIC** | green-white | DigiRig ring 1 |
| **4** | **MIC ground** | blue | DigiRig sleeve |
| **5** | **PTT** | blue-white | DigiRig ring 2 |
| **6** | **Ground** | green | DigiRig sleeve |
| 7 | +8 V out | brown-white | **insulate on its own** |
| 8 | — | brown | — |

**Before trusting it:** with the radio on, pins 7 to 6 should read about +8 V. That
confirms the order isn't mirrored.

**Things that tripped us up:**
- **The rear jack is 3-pole on this unit:** tip is speaker audio, ring is a low-impedance
  line that is neither MIC nor PTT, and sleeve is ground. Miklor's notes call it a
  programming-only jack, but this radio differs. Programming goes in the **front** 3.5 mm
  jack.
- **The DigiRig KT-8900D cable is wrong for the plain KT-8900.** It put audio on the
  wrong contact, and RX came in about 30 dB low.
- **The mic input wants tens of millivolts.** The DigiRig's TX level is set to **22 %**.
- **The volume knob works only near minimum.** A small bump clips the DigiRig's input.
  There's a paint mark on the knob at the right spot (Dire Wolf audio level about 50). A
  resistor divider in the RX line would let it sit mid-travel.

### Power

```
  12 V battery ──┬── main fuse ──┬── radio's own fused lead ──▶ KT-8900  (RX 0.3 A, TX ~3 A at 25 W)
                 │               │
                 │               └── (planned: 2 A fuse) ── 12→5 V buck ──▶ Pi Zero W + HAT + DigiRig
                 │
                 └── (planned: ≥10 A master switch)
```

- The radio won't transmit below about 10 V.
- **The buck branch isn't fused yet.** The plan calls for 2 A.
- For the Pi, use a real switching buck rated ≥2 A, and keep the 12 V and 5 V leads short
  and twisted.

### RF hygiene

Transmitting 25 W from a whip a few inches from a Pi is the hard part of this build.
What's in place, and what's planned:
- ferrites on every USB lead, and on the feedline
- **a common-mode choke at the feedpoint** (several turns of coax through a large ferrite)
- a counterpoise: the plan is a ~490 mm aluminium MOLLE spine bonded to the coax shield
- **planned:** ferrites on the TX and RX audio leads close to the DigiRig

---

## Software design

### What runs on the Pi

```
  boot
   │
   ├─ digipack-rfkill.service ── unblock Wi-Fi
   │
   ├─ NetworkManager ─────────── home Wi-Fi (priority 200) if seen, else the "digipack" AP (100)
   │    └─ digipack-wifi-check.timer ── every 5 min: on the AP, no phone joined? look for known networks
   │
   ├─ avahi ──────────────────── advertises "_kiss-tnc._tcp" on port 8001
   │
   ├─ direwolf.service ───────── /usr/local/sbin/digipack-direwolf
   │    │  1. find the DigiRig: CM108 sound card (USB 0d8c:*), CP210x tty (/dev/serial/by-id)
   │    │  2. back off if Dire Wolf keeps dying (3 short runs in 10 min → wait 60 s … 10 min)
   │    │  3. set the mixer from /etc/default/digipack (TX 22 %, RX 43 %, monitor loop muted)
   │    │  4. fill /etc/digipack/direwolf.conf.in → /run/direwolf/direwolf.conf
   │    │     (+ a DIGIPEAT line if /run/digipack/digipeat exists)
   │    └─ exec direwolf ─── KISS :8001, AGW :8000, PTT = RTS on the CP210x
   │         (no DigiRig? exit 1, and systemd retries every 5 s, so plug it in any time)
   │
   └─ digipack-display.service ─ status screen, 2 s refresh, Nice=15
        ├─ GPIO23 held 1.5 s → digipack-digi toggle (digipeating on/off, restarts Dire Wolf)
        └─ GPIO24 press      → next page
```

### Choices worth knowing about

- **32-bit Raspberry Pi OS Lite (trixie armhf).** An arm64 image can't boot an ARMv6 Zero W.
  The first build tried, and the LED blinked 8 times in a loop.
- **Dire Wolf is rebuilt without NEON.** Debian's armhf build probes for NEON on the build
  machine and bakes it in, so on the Zero W it dies with SIGILL. `build-direwolf-armv6.sh`
  disables the probe and refuses any binary tagged NEON or VFPv3.
- **A patched `cp210x` driver.** Linux raises RTS whenever a serial port is opened, and RTS
  is the DigiRig's PTT. So every Dire Wolf start keyed the radio for a moment. The patch
  (`kernel/cp210x-no-rts-on-open.patch`) starts the port at B0, which leaves RTS low.
- **The AP hands out no gateway and no DNS.** iOS then keeps cellular data for the
  internet (maps, Winlink's CMS) and uses the pack's Wi-Fi only for the TNC.
- **Read-only root (overlayroot).** The card survives power cuts, and in a pack that's how
  it gets switched off. The image installs it, but you enable it after the first boot.
- **One CPU core.** The screen runs at low priority, skips unchanged frames, and repaints
  every 30 s in case RF garbled the SPI panel.

### Network modes

```
  At home                                    In the field
  ───────                                    ────────────
  phone ── home router ── digipack           phone ──── digipack AP
           192.168.1.x    <home-IP>                   SSID  digipack
                                                        PSK   (yours)  
                                                        Pi    192.168.73.1
                                                        DHCP  192.168.73.x (no gateway)
```

---

## Using it

### In the field

1. Power up the pack: radio on and set to the frequency, then the Pi. It boots in about a
   minute.
2. On the phone, join Wi-Fi **`digipack`** with the AP password. A fresh image uses `12345678`:
   change it with `sudo digipack-wifi ap-password` (below). iOS will say there's no
   internet: that's expected, and cellular stays in use.
3. Connect an app (below).
4. Watch the screen: it shows connected apps, the last station heard and its audio level.

### aprs.fi (iOS)

**Settings → TNC → KISS TNC**: it finds "Dire Wolf on digipack" by itself. On aprs.fi 2.7.0
and later you can also add it by hand: TCP, `192.168.73.1`, port `8001`.

### RadioMail (Winlink)

**Packet → KISS over TCP**, host **`192.168.73.1`** (or `<home-IP>` at home), port
**`8001`**. RadioMail doesn't discover the TNC, so you enter it by hand.
- **Pick a gateway that does Packet 1200**, not just VARA FM. W7MIR-12 has worked.
- Set the radio to the gateway's frequency, and use TXDELAY 30 (RadioMail sends it over
  KISS).

### Digipeating

Hold the **upper button (GPIO23) for 1.5 s**. The screen shows the new state. Or over SSH:

```
sudo digipack-digi on | off | toggle | status
```

**While it's on, the radio transmits by itself**, repeating packets whose next hop is
`WIDE1-1`. It's always off after a reboot.

### Over SSH

```
ssh pi@digipack.local         # or pi@192.168.73.1 on the AP, pi@<home-IP> at home. Keys only.
journalctl -u direwolf -f     # live packets: [0.x] heard, [0L] sent by an app, [0H] digipeated
```

Wi-Fi power saving makes SSH stall for up to a minute or two at a time. Be patient, or run
long jobs with `nohup`.

### Levels

- **RX:** aim for a Dire Wolf audio level of about **50**. Above about 100 it's too hot. At
  199 it's clipping, and Dire Wolf warns "Audio input level is too high". Adjust with the
  radio's volume knob (the paint mark).
- **TX:** `TX_LEVEL` in `/etc/default/digipack`, now 22 %.

### Wi-Fi: the AP's password, and networks to join

```
sudo digipack-wifi list                          # known networks and what it's on now (no passwords)
sudo digipack-wifi add "Camp WiFi"               # join this network when it's in range; prompts for its password
sudo digipack-wifi add "Library" --open          # an open network
sudo digipack-wifi remove "Camp WiFi"
sudo digipack-wifi ap-password                   # change the AP's password; prompts twice
```

- **Added networks outrank the AP.** At boot the Pi joins one if it's in range, and within 5
  minutes of one coming into range it leaves the AP for it, unless a phone is joined to the AP.
- **Passwords are prompted for and never echoed,** and they must be 8–63 characters.
- **Changes survive a reboot**, read-only root included.
- **Changing the AP password restarts the AP:** joined phones drop off and must rejoin with the
  new password.
- To build an image with a different AP password: `sudo AP_PSK=... ./build.sh ...`.

### Changing settings on the card

Root is read-only, so turn that off first:

```
sudo raspi-config nonint do_overlayfs 1 && sudo reboot
# … edit /etc/default/digipack, /etc/digipack/direwolf.conf.in, etc …
sudo raspi-config nonint do_overlayfs 0 && sudo reboot
```

---

## Building the image

The image is built on an arm64 Pi with 32-bit compat, so the armhf chroot runs natively
(here, a host called *the build host*). It takes about 2 minutes plus compression.

```
cd ~/digipack
xz -dk 2026-10-06-raspios-trixie-armhf-lite.img.xz
sudo ./src/build-direwolf-armv6.sh 2026-10-06-raspios-trixie-armhf-lite.img debs
./stage-home-wifi.sh            # optional: your home Wi-Fi, read from .env (WIFI_SSID / WIFI_PSK)
sudo ./src/build.sh 2026-10-06-raspios-trixie-armhf-lite.img authorized_keys digipack.img \
     debs/direwolf_*+armv6_armhf.deb [home-wifi.nmconnection]
rm -f home-wifi.nmconnection    # it holds your Wi-Fi password
xz -T0 -k digipack.img
```

What `build.sh` does:
- grows the root partition
- installs Dire Wolf, the screen's Python packages and `overlayroot`
- builds the patched `cp210x` for both kernels
- drops in `files/`, enables the services and edits `config.txt`/`cmdline.txt`
- **runs about 30 checks and exits non-zero if any fail**: ARMv6 kernel present, no NEON
  in Dire Wolf, patched driver wins, the screen renders a frame, and more

> **An image built with your home Wi-Fi profile contains your Wi-Fi password.** Don't share it.

---

## Flashing

Any flasher works: Raspberry Pi Imager (*Use custom*), balenaEtcher, or `dd`.
- **Don't use Imager's "OS customisation"**: cloud-init is disabled, and the image is
  already configured.
- From the build host: `sudo ./burn.sh digipack.img /dev/sdX --yes`. Without `--yes` it
  only shows what it would do, and it refuses the disk holding `/`.

After the first boot, enable read-only root:
`sudo raspi-config nonint do_overlayfs 0 && sudo reboot`.

---

## Tools

All of these **key the transmitter** except `rts-check.py` with the radio off. Use them only
when you mean to transmit.

| Tool | Runs on | What it does |
| --- | --- | --- |
| `tools/kiss-tx.py "text" [--src K1NOT] [--path WIDE2-1]` | the card | Sends one APRS status frame through Dire Wolf's KISS port. `--path` asks for digipeating. |
| `tools/rts-check.py` | the card, **radio off** | Opens the PTT port the way Dire Wolf does and reports whether RTS went high. Stock driver: yes. Patched: no. |
| `tools/start-test.sh` | the card | Starts Dire Wolf 5 times and counts USB drops per start. Only keys with the stock driver. |
| `kernel/build-cp210x.sh [--install]` | the card or a chroot | Builds the patched `cp210x` for a kernel. The undo is in its header. |

**Did anyone hear it?** Check a nearby station's log, or aprs.fi's raw packets. aprs.fi's
station search finds only stations that sent a position.

---

## Known issues

- **The DigiRig can drop off USB while transmitting** (`usb 1-1: USB disconnect`, "disabled
  by hub (EMI?)"). A drop in the middle of a transmission **leaves PTT stuck on** until the
  radio's time-out timer cuts it. That happened once, on 2026-12-13.
  - Since the USB hub HAT went in: 0 drops in about 85 Winlink connect attempts, 22 test
    frames and 1.5 h of digipeating.
  - Most of that was on a J-pole, though. The whip inside the pack, the worst case, is
    barely tested.
  - Suspects: RF near-field from the whip, a power or ground path through the shared
    battery, and connectors.
  - **Set the radio's TOT short.** A hardware PTT timer is on the list.
- **Phones joining the AP away from home hasn't been confirmed** on the current image. An
  earlier build had trouble with iOS joining. A driver workaround is in, but untested.
- **Don't overdrive an amplifier.** A Tokyo Hy-Power HL-35V wants 0.5–5 W in. Use the
  radio's low power, and turn off the amp's preamp, which made RX clip.

---

## Repo layout

```
build.sh                    builds the image (chroot, files, checks)
build-direwolf-armv6.sh     rebuilds Debian's direwolf without NEON
burn.sh                     writes an image to a card, carefully
stage-home-wifi.sh          optional home Wi-Fi profile from .env (you run it)
files/                      everything installed on the card
  digipack-direwolf           finds the DigiRig, sets the mixer, backs off, runs Dire Wolf
  direwolf.conf.in            Dire Wolf config template
  digipack-digi               digipeating on/off
  digipack-display            status screen and buttons (spidev + libgpiod, no Blinka)
  digipack-wifi-check         AP → home Wi-Fi when it comes into range
  digipack-wifi               AP password; add/remove/list networks to join
  *.service / *.timer         systemd units
  digipack.nmconnection       the field AP
kernel/                     cp210x no-RTS-on-open patch and its build script
tools/                      test tools (most of them transmit)
CLAUDE.md                   the full engineering log: every test, result and dead end
```

---

## How this was built: working with Claude

The project was built by K1NOT working with **Claude** (Anthropic's AI model, through
Claude Code). K1NOT did everything physical: soldering, building the pack, turning knobs,
reading the multimeter, holding the radio, deciding what to test, and giving the go for
every transmission. Claude worked on the software side and in the logs, over SSH to the Pi
and the home station.

**What Claude did:**

- **Designed and wrote the image build.** That covers `build.sh` and its self-checks, the
  NetworkManager AP with the no-gateway DHCP trick for iOS, the home-Wi-Fi fallback, the mDNS
  advertisement, and the runtime DigiRig detection that lets it be plugged in at any time.
- **Found why the first image wouldn't boot.** It was arm64 on an ARMv6 board, which the
  8-blink LED code gave away. Claude moved the build to 32-bit armhf.
- **Found why Dire Wolf crashed on the Zero W.** Debian's armhf build contains 387 NEON
  instructions because CMake probes the *build* machine. Claude wrote
  `build-direwolf-armv6.sh` to rebuild it without them and to verify the result.
- **Worked out the radio wiring.** Claude read the pinout out of QYT's scanned manual,
  spotted that the DigiRig KT-8900D cable doesn't fit the plain KT-8900, and worked through
  the RX audio from −78 dBFS to a clean decode.
- **Found why the radio keyed on every boot, and patched the kernel.** The cause is the
  Linux tty layer raising RTS on open. Claude wrote the `cp210x` patch, its build script and
  `rts-check.py` to prove it.
- **Wrote the status screen.** It's a small ST7789 driver with no Blinka or numpy, sized for
  one ARMv6 core, plus the digipeat button and the packets page.
- **Ran the USB-drop investigation.** Claude designed tests that changed one thing at a time
  (supply, TX lead, power level, driver, hub HAT), read kernel and journal logs across power
  cuts, and diagnosed the stuck-PTT event as a USB drop 0.17 s into a transmission.
- **Supported the on-air testing.** Claude sent test frames on request and confirmed them on
  the home iGate's logs. It ran timed digipeating burn-ins that stop themselves on a USB drop,
  and watched Winlink connect attempts frame by frame, down to the SABM count.
- **Added the reliability fixes:** Dire Wolf's restart backoff, the Wi-Fi rejoin check, and
  read-only root.
- **Kept the engineering log** in `CLAUDE.md`, and wrote this README.

**House rules it worked under:**
- Claude never keys the transmitter without an explicit go for that specific test.
- It asks before changing anything on the card.
- It never reads the Wi-Fi password file.
- It commits only when asked.

**It wasn't flawless.** For example, Claude once suggested a Winlink gateway without
checking its modes, and it turned out to be VARA-only. Several of its early theories about
the USB drops were ruled out by later tests. The log records the misses along with the
fixes.
