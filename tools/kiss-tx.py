#!/usr/bin/env python3
"""Send one APRS status frame through Dire Wolf's KISS TCP port -- a TX test.

THIS KEYS THE TRANSMITTER. Run it on the card only when the user has said go, with the
radio's TOT set and low power or a dummy load:

    scp tools/kiss-tx.py pi@digipack.local:/tmp/ && ssh pi@digipack.local python3 /tmp/kiss-tx.py --src YOURCALL

Usage: kiss-tx.py [text] --src YOURCALL [--path WIDE2-1] [--host 127.0.0.1] [--port 8001]
"""
import argparse
import socket

ap = argparse.ArgumentParser()
ap.add_argument('text', nargs='?', default='digipack TX test')
ap.add_argument('--src', required=True, help='your callsign: the frame goes out as from this station')
ap.add_argument('--path', default='', help='comma-separated digipeater path')
ap.add_argument('--host', default='127.0.0.1')
ap.add_argument('--port', type=int, default=8001)
a = ap.parse_args()


def addr(call, last=False):
    c, _, ssid = call.upper().partition('-')
    return bytes((ord(ch) << 1) for ch in c.ljust(6)) + \
        bytes([0x60 | (int(ssid or 0) << 1) | (1 if last else 0)])


calls = ['APRS', a.src] + [c for c in a.path.split(',') if c]
frame = b''.join(addr(c, i == len(calls) - 1) for i, c in enumerate(calls)) + b'\x03\xf0' + b'>' + a.text.encode()
esc = frame.replace(b'\xdb', b'\xdb\xdd').replace(b'\xc0', b'\xdb\xdc')
s = socket.create_connection((a.host, a.port), 5)
s.sendall(b'\xc0\x00' + esc + b'\xc0')
s.close()
print('sent', len(frame), 'bytes')
