import base64
import binascii
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

BOARD = sys.argv[1]
SKIP = ("com.whatsapp", "com.discord", "com.termux")
KEYWORD = re.compile(
    r"code|c[oó]digo|otp|verifica|2fa|pin|passcode|token|autentica|one.time|login|sign.in",
    re.IGNORECASE,
)
CODE = re.compile(r"(?<![\d.,])(\d{3}[- ]\d{3}|\d{4,8})(?![\d.,])")
APPROVE = Path("/run/phone-approve")
REQUEST = re.compile(r"[0-9a-f]{64}")
IMAGE = re.compile(r"image/[a-z0-9.+-]+")
QS = ["quickshell", "ipc", "call"]
REMOTE = {
    "play": QS + ["bare", "playPause"],
    "next": QS + ["bare", "next"],
    "previous": QS + ["bare", "previous"],
    "louder": ["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "5%+"],
    "quieter": ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "5%-"],
    "mute": ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"],
    "forward": ["wtype", "-k", "Next"],
    "back": ["wtype", "-k", "Prior"],
    "lock": QS + ["lock", "lock"],
}


def session():
    out = subprocess.run(
        ["systemctl", "--user", "show-environment"],
        capture_output=True,
        text=True,
        check=False,
    ).stdout
    env = dict(os.environ)
    env.update(line.split("=", 1) for line in out.splitlines() if "=" in line)
    env["PATH"] = os.environ.get("PATH", "") + ":" + env.get("PATH", "")
    return env


def locked():
    runtime = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    try:
        return (Path(runtime) / "quickshell-lock").read_text().strip() == "locked"
    except OSError:
        return False


def clean(value, limit):
    return " ".join(str(value or "").split())[:limit]


def read(limit):
    data = sys.stdin.buffer.read(limit + 1)
    if len(data) > limit:
        sys.exit(1)
    return data.decode("utf-8", "replace")


def copy(env, text):
    subprocess.run(
        ["wl-copy"],
        input=text.encode(),
        env=env,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )


def toast(env, app, title, body):
    subprocess.run(
        ["notify-send", "-a", app, title, body], env=env, check=False, timeout=10
    )


def code(title, text):
    words = f"{title} {text}"
    if not KEYWORD.search(words):
        return None
    found = CODE.search(words)
    return re.sub(r"[- ]", "", found.group(1)) if found else None


def notify():
    try:
        note = json.loads(read(16384))
    except ValueError:
        sys.exit(1)
    pkg = clean(note.get("pkg"), 200)
    if pkg.startswith(SKIP) or pkg.startswith("dev.neru."):
        print("ok")
        return
    app = clean(note.get("app"), 60) or "Phone"
    title = clean(note.get("title"), 200)
    text = clean(note.get("text"), 1000)
    if not title and not text:
        print("ok")
        return
    if locked():
        print("ok")
        return
    env = session()
    found = code(title, text)
    if found:
        copy(env, found)
        toast(env, f"{app} (phone)", f"Code {found} copied", title)
    else:
        toast(env, f"{app} (phone)", title or text, text if title else "")
    print("ok")


def clip(kind=None):
    if kind is None:
        text = read(1 << 20)
        if not text:
            sys.exit(1)
        env = session()
        copy(env, text)
        toast(env, "Phone", "Clipboard from the phone", clean(text, 200))
    else:
        if not IMAGE.fullmatch(kind):
            sys.exit(1)
        data = sys.stdin.buffer.read((32 << 20) + 1)
        if not data or len(data) > 32 << 20:
            sys.exit(1)
        env = session()
        subprocess.run(
            ["wl-copy", "--type", kind],
            input=data,
            env=env,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        toast(env, "Phone", "Image from the phone", "Copied to the clipboard.")
    print("ok")


def remote(action):
    command = REMOTE.get(action)
    if command is None:
        sys.exit(1)
    done = subprocess.run(
        command, env=session(), capture_output=True, check=False, timeout=10
    )
    print("ok" if done.returncode == 0 else "failed")


def now():
    done = subprocess.run(
        QS + ["bare", "nowPlaying"],
        env=session(),
        capture_output=True,
        text=True,
        check=False,
        timeout=10,
    )
    try:
        state = json.loads(done.stdout)
    except ValueError:
        state = {}
    if not isinstance(state, dict):
        state = {}
    json.dump(
        {
            "title": clean(state.get("title"), 200),
            "artist": clean(state.get("artist"), 200),
            "playing": bool(state.get("playing")),
        },
        sys.stdout,
        ensure_ascii=False,
    )


def number(value, limit):
    return max(-limit, min(limit, int(value)))


def pointer():
    from evdev import UInput
    from evdev import ecodes as e

    buttons = {"left": e.BTN_LEFT, "right": e.BTN_RIGHT, "middle": e.BTN_MIDDLE}
    device = UInput(
        {
            e.EV_KEY: list(buttons.values()),
            e.EV_REL: [
                e.REL_X,
                e.REL_Y,
                e.REL_HWHEEL,
                e.REL_WHEEL,
                e.REL_WHEEL_HI_RES,
                e.REL_HWHEEL_HI_RES,
            ],
        },
        name="phone-pointer",
    )
    held = set()
    notches = {e.REL_HWHEEL: 0, e.REL_WHEEL: 0}
    print("ready", flush=True)
    try:
        for line in iter(sys.stdin.buffer.readline, b""):
            try:
                match line.decode("ascii").split():
                    case ["m", x, y]:
                        device.write(e.EV_REL, e.REL_X, number(x, 4000))
                        device.write(e.EV_REL, e.REL_Y, number(y, 4000))
                    case ["s", x, y]:
                        for axis, fine, value in (
                            (e.REL_HWHEEL, e.REL_HWHEEL_HI_RES, number(x, 12000)),
                            (e.REL_WHEEL, e.REL_WHEEL_HI_RES, number(y, 12000)),
                        ):
                            if not value:
                                continue
                            device.write(e.EV_REL, fine, value)
                            notches[axis] += value
                            whole = int(notches[axis] / 120)
                            if whole:
                                device.write(e.EV_REL, axis, whole)
                                notches[axis] -= whole * 120
                    case ["d" | "u" as state, name] if name in buttons:
                        device.write(e.EV_KEY, buttons[name], state == "d")
                        (held.add if state == "d" else held.discard)(name)
                    case ["c", name] if name in buttons:
                        device.write(e.EV_KEY, buttons[name], 1)
                        device.syn()
                        device.write(e.EV_KEY, buttons[name], 0)
                    case _:
                        continue
            except (UnicodeDecodeError, ValueError):
                continue
            device.syn()
    finally:
        for name in held:
            device.write(e.EV_KEY, buttons[name], 0)
        device.syn()
        device.close()


def answer(verdict):
    try:
        reply = json.loads(read(4096))
    except ValueError:
        sys.exit(1)
    request = str(reply.get("id", ""))
    if not REQUEST.fullmatch(request) or not (APPROVE / f"{request}.req").exists():
        print("expired")
        return
    if verdict == "approve":
        try:
            base64.b64decode(str(reply.get("sig", "")), validate=True)
        except binascii.Error:
            sys.exit(1)
        (APPROVE / f"{request}.sig").write_text(str(reply["sig"]))
    else:
        (APPROVE / f"{request}.skip").touch()
    print("ok")


def deadlines():
    done = subprocess.run(
        ["python3", "-I", BOARD, "list"],
        capture_output=True,
        text=True,
        check=False,
        timeout=30,
    )
    if done.returncode != 0:
        sys.exit(1)
    now = int(time.time() * 1000)
    rows = [
        {
            "course": course["code"],
            "title": item.get("title", ""),
            "kind": item.get("kind") or "deadline",
            "due": item.get("due") or 0,
            "room": item.get("room") or "",
            "total": item.get("total") or 0,
            "ticked": item.get("ticked") or 0,
        }
        for course in json.loads(done.stdout)["courses"]
        for item in course["deadlines"]
        if not item.get("due") or item["due"] > now - 86_400_000
    ]
    rows.sort(key=lambda row: (row["due"] == 0, row["due"]))
    json.dump(rows, sys.stdout, ensure_ascii=False)


def main():
    match os.environ.get("SSH_ORIGINAL_COMMAND", "").split():
        case ["notify"]:
            notify()
        case ["clip"]:
            clip()
        case ["clip", kind]:
            clip(kind)
        case ["remote", action]:
            remote(action)
        case ["now"]:
            now()
        case ["pointer"]:
            pointer()
        case ["approve" | "deny" as verdict]:
            answer(verdict)
        case ["deadlines"]:
            deadlines()
        case _:
            sys.exit(1)


main()
