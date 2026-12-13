#!/usr/bin/env python3
"""Run ON THE CARD, RADIO OFF, Dire Wolf stopped: does opening the DigiRig's port raise RTS (PTT)?

THIS ASSERTS PTT. With the radio on it keys the transmitter.

Opens the port the way Dire Wolf does and reads RTS back, then checks that RTS can still be
switched on and off. Exit 0: the open leaves RTS off and switching works.
"""
import fcntl
import glob
import os
import struct
import sys
import termios

ports = sys.argv[1:] or glob.glob("/dev/serial/by-id/usb-Silicon_Labs_CP210*")
if not ports:
    sys.exit("no CP210x port")


def get(fd):
    return struct.unpack("I", fcntl.ioctl(fd, termios.TIOCMGET, b"\0" * 4))[0]


def set_rts(fd, on):
    v = get(fd)
    v = v | termios.TIOCM_RTS if on else v & ~termios.TIOCM_RTS
    fcntl.ioctl(fd, termios.TIOCMSET, struct.pack("I", v))
    return bool(get(fd) & termios.TIOCM_RTS)


def word(on):
    return "ON" if on else "off"


ok = True
for n in (1, 2, 3):
    fd = os.open(ports[0], os.O_RDONLY | os.O_NONBLOCK | os.O_NOCTTY)
    try:
        opened = bool(get(fd) & termios.TIOCM_RTS)
        speed = termios.tcgetattr(fd)[5]
        on = set_rts(fd, True)
        off = set_rts(fd, False)
    finally:
        os.close(fd)
    print(f"open {n}: RTS after open = {word(opened)} (speed code {speed}); "
          f"switched on -> {word(on)}, switched off -> {word(off)}")
    ok = ok and not opened and on and not off
print("OK: opening the port does not raise RTS" if ok else "FAIL")
sys.exit(0 if ok else 1)
