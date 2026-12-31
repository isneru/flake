import glob
import json
import os
import select
import time
from pathlib import Path

DEVICE = "/dev/input/by-id/usb-1532_Razer_BlackShark_V2_Pro_2.4_*-if03-hidraw"
CALL = (
    Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state"))
    / "quickshell/discord.json"
)
OUT = Path(os.environ["XDG_RUNTIME_DIR"]) / "headset-mute"
STATE = OUT / "state"
BATTERY = OUT / "battery"
IDLE = OUT / "idle"

CMD_MIC_MUTE = 0x55
CMD_BATTERY = 0x21
CMD_CHARGING = 0x2A
POLL = 1.0
BATTERY_POLL = 60


def frame(cmd_type, cmd, flag=0, total=0x08, inner=0x08):
    b = bytearray(64)
    b[0], b[1], b[2], b[5], b[6], b[7] = 0x02, 0x80, total, 0x50, 0x41, inner
    b[9], b[10], b[11] = cmd_type, cmd, flag
    return bytes(b)


class Headset:
    def __init__(self, path):
        self.fd = os.open(path, os.O_RDWR | os.O_NONBLOCK)

    def close(self):
        os.close(self.fd)

    def remote(self, on):
        os.write(self.fd, frame(0x02, 0xE1, int(on), total=0x07, inner=0x0E))
        time.sleep(0.035)

    def reply(self, cmd, timeout):
        deadline = time.monotonic() + timeout
        while (left := deadline - time.monotonic()) > 0:
            if not select.select([self.fd], [], [], left)[0]:
                return None
            d = os.read(self.fd, 64)
            if len(d) > 15 and d[12] == cmd and d[13] == 0x01:
                return d[15]
        return None

    def query(self, cmd):
        """Return the one-byte answer to a query, or None if the headset is off."""
        self.remote(True)
        value = None
        for _ in range(3):
            self.remote(True)
            os.write(self.fd, frame(0x03, cmd))
            value = self.reply(cmd, 0.15)
            if value is not None:
                break
        self.remote(False)
        return value


def in_call():
    try:
        return bool(json.loads(CALL.read_text()).get("call"))
    except (OSError, ValueError):
        return False


def publish(muted):
    with STATE.open("w") as f:
        f.write("-" if muted is None else "1" if muted else "0")


def publish_battery(level, charging, present=True):
    with BATTERY.open("w") as f:
        if not present:
            f.write("-")
        elif level is None:
            f.write("sleep")
        else:
            f.write(f"{level} {int(charging == 1)}")


def open_headset():
    paths = glob.glob(DEVICE)
    try:
        return Headset(paths[0]) if paths else None
    except OSError:
        return None


def main():
    OUT.mkdir(exist_ok=True)
    IDLE.unlink(missing_ok=True)
    publish(None)
    publish_battery(None, None, present=False)
    headset = None
    last = None
    battery_due = 0.0
    while True:
        if time.monotonic() >= battery_due and not IDLE.exists():
            battery_due = time.monotonic() + BATTERY_POLL
            headset = headset or open_headset()
            try:
                level = headset.query(CMD_BATTERY) if headset else None
                charging = headset.query(CMD_CHARGING) if level is not None else None
            except OSError:
                headset.close()
                headset = level = charging = None
            publish_battery(level, charging, present=headset is not None)
        if not in_call():
            if last is not None:
                publish(last := None)
            time.sleep(POLL)
            continue
        headset = headset or open_headset()
        try:
            value = headset.query(CMD_MIC_MUTE) if headset else None
        except OSError:
            headset.close()
            headset = value = None
        muted = None if value is None else value == 1
        if muted != last:
            publish(last := muted)
        time.sleep(POLL)


if __name__ == "__main__":
    main()
