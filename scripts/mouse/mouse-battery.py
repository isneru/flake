import glob
import os
import select
import sys

DEVICE = "0003:1038:1872."


def node(interface):
    """Return the /dev/hidraw path of the dongle's given interface, or None."""
    for entry in glob.glob("/sys/class/hidraw/hidraw*"):
        device = os.path.realpath(f"{entry}/device")
        if not os.path.basename(device).startswith(DEVICE):
            continue
        with open(f"{device}/../bInterfaceNumber") as f:
            if int(f.read(), 16) == interface:
                return f"/dev/{os.path.basename(entry)}"
    return None


def battery():
    path = node(3)
    if path is None:
        print("-")
        return
    fd = os.open(path, os.O_RDWR)
    try:
        os.write(fd, bytes([0x00, 0xAA, 0x01]))
        ready, _, _ = select.select([fd], [], [], 1.0)
        data = os.read(fd, 64) if ready else b""
    finally:
        os.close(fd)
    if len(data) < 3 or data[0] > 100:
        print("sleep")
    else:
        print(f"{data[0]} {int(bool(data[2]))}")


def wait():
    """Block until the mouse sends a report with motion or a button."""
    path = node(0)
    if path is None:
        sys.exit(1)
    fd = os.open(path, os.O_RDONLY)
    try:
        while not any(os.read(fd, 64)):
            pass
    finally:
        os.close(fd)


if __name__ == "__main__":
    try:
        if sys.argv[1:] == ["wait"]:
            wait()
        else:
            battery()
    except OSError as e:
        sys.exit(f"mouse: {e.strerror}")
