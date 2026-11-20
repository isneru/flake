#!/usr/bin/env python3
import json
import re
import socket
import struct
import sys
import uuid

SERVICE = uuid.UUID("aeac4a03-dff5-498f-843a-34487cf133eb").bytes
BATTERY = 0xC007
NOISE = 0xC01E
SET_NOISE = 0xF00F
PARTS = {2: "left", 3: "right", 4: "case"}
MODES = {1, 2, 3, 4, 5, 7}
TIMEOUT = 4


def rfcomm_channel(mac):
    """Ask the buds' SDP server which RFCOMM channel carries the control service."""
    pattern = b"\x35\x11\x1c" + SERVICE
    params = pattern + b"\xff\xff" + b"\x35\x03\x09\x00\x04" + b"\x00"
    with socket.socket(
        socket.AF_BLUETOOTH, socket.SOCK_SEQPACKET, socket.BTPROTO_L2CAP
    ) as s:
        s.settimeout(TIMEOUT)
        s.connect((mac, 1))
        s.send(struct.pack(">BHH", 0x06, 1, len(params)) + params)
        reply = s.recv(1024)
    found = re.search(rb"\x19\x00\x03\x08(.)", reply, re.DOTALL)
    if not found:
        sys.exit("ear: no Nothing control service")
    return found[1][0]


def crc16(data):
    c = 0xFFFF
    for b in data:
        c ^= b
        for _ in range(8):
            c = (c >> 1) ^ 0xA001 if c & 1 else c >> 1
    return c


def frame(command, payload=b""):
    head = struct.pack("<BHHHB", 0x55, 0x0120, command, len(payload), 0) + payload
    return head + struct.pack("<H", crc16(head))


def exchange(s, requests):
    for command, payload in requests:
        s.send(frame(command, payload))
    pending = {command & 0x7FFF for command, _ in requests}
    replies, buf = {}, b""
    while pending - replies.keys():
        chunk = s.recv(1024)
        if not chunk:
            sys.exit("ear: connection closed")
        buf += chunk
        start = buf.find(b"\x55")
        buf = buf[start:] if start >= 0 else b""
        while len(buf) >= 8:
            control, command, length = struct.unpack_from("<HHH", buf, 1)
            size = 8 + length + (2 if control & 0x20 else 0)
            if len(buf) < size:
                break
            replies[command & 0x7FFF] = buf[8 : 8 + length]
            buf = buf[size:]
    return replies


def main():
    args = sys.argv[1:]
    if (
        len(args) == 3
        and args[1] == "mode"
        and args[2].isdigit()
        and int(args[2]) in MODES
    ):
        requests = [(SET_NOISE, bytes([1, int(args[2]), 0]))]
    elif len(args) == 1:
        requests = []
    else:
        sys.exit("usage: system-manager ear <mac> [mode 1|2|3|4|5|7]")
    mac = args[0]
    with socket.socket(
        socket.AF_BLUETOOTH, socket.SOCK_STREAM, socket.BTPROTO_RFCOMM
    ) as s:
        s.settimeout(TIMEOUT)
        s.connect((mac, rfcomm_channel(mac)))
        replies = exchange(s, requests + [(BATTERY, b""), (NOISE, b"")])
    battery, noise = replies[BATTERY & 0x7FFF], replies[NOISE & 0x7FFF]
    out = {"mode": noise[1]}
    for i in range(battery[0]):
        part, level = battery[1 + 2 * i], battery[2 + 2 * i]
        out[PARTS.get(part, str(part))] = level & 0x7F
    print(json.dumps(out))


if __name__ == "__main__":
    main()
