import base64
import binascii
import hashlib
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
    r"\b(?:codes?|c[oó]digos?|otp|2fa|pin|passcode|token)\b"
    r"|verifica|autentica|one.time|login|sign.in",
    re.IGNORECASE,
)
CODE = re.compile(
    r"(?<!\d)(?<!\d[-/.,:])"
    r"(?:(?<!\d )\d{3}[- ]\d{3}(?! \d)|\d{4,8})"
    r"(?!\d|[-/.,:]\d)"
)
APPROVE = Path("/run/phone-approve")
REQUEST = re.compile(r"[0-9a-f]{64}")
IMAGE = re.compile(r"image/[a-z0-9.+-]+")
GRID = 48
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


def mask(env, data):
    """Path of an accent SVG of the launcher's 48x48 one-bit icon, or None."""
    try:
        bits = base64.b64decode(str(data or ""), validate=True)
        theme = json.loads(
            (Path.home() / ".local/share/theme-engine/phone.json").read_text()
        )
        accent = theme["accent"]
    except (binascii.Error, ValueError, OSError, KeyError):
        return None
    if len(bits) != GRID * GRID // 8 or not any(bits):
        return None
    lit = [
        (i % GRID, i // GRID)
        for i in range(GRID * GRID)
        if bits[i // 8] & (128 >> i % 8)
    ]
    left, top = (min(p[axis] for p in lit) for axis in (0, 1))
    right, bottom = (max(p[axis] for p in lit) + 1 for axis in (0, 1))
    side = max(right - left, bottom - top)
    x, y = (left + right - side) / 2, (top + bottom - side) / 2
    path = "".join(f"M{px} {py}h1v1h-1z" for px, py in lit)
    folder = Path(env.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}")
    name = hashlib.sha256(bits + accent.encode()).hexdigest()[:16]
    file = folder / "phone-icons" / f"{name}.svg"
    file.parent.mkdir(exist_ok=True)
    file.write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{x} {y} {side} {side}">'
        f'<path fill="{accent}" d="{path}"/></svg>'
    )
    return file


def toast(env, app, title, body, icon=None):
    args = ["-n", icon.as_uri()] if icon else []
    subprocess.run(
        ["notify-send", "-a", app, *args, "--", title, body],
        env=env,
        check=False,
        timeout=10,
    )


def code(title, text):
    """The digits nearest to a word like "code", from the text before the title."""
    for words, hints in ((text, f"{title} {text}"), (title, title)):
        found = list(CODE.finditer(words))
        if not found or not KEYWORD.search(hints):
            continue
        near = [(k.start(), k.end()) for k in KEYWORD.finditer(words)]
        best = min(
            found,
            key=lambda m: min(
                (max(m.start() - end, start - m.end()) for start, end in near),
                default=0,
            ),
        )
        return re.sub(r"[- ]", "", best.group())
    return None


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
    found = code(title, text)
    if found and not locked():
        env = session()
        copy(env, found)
        icon = mask(env, note.get("icon"))
        toast(env, f"{app} (phone)", f"Code {found} copied", title, icon)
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


def volume():
    done = subprocess.run(
        ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"],
        env=session(),
        capture_output=True,
        text=True,
        check=False,
        timeout=10,
    )
    found = re.search(r"Volume: ([\d.]+)", done.stdout)
    if not found:
        return -1, False
    return round(float(found.group(1)) * 100), "[MUTED]" in done.stdout


def level(value):
    if not value.isdigit() or int(value) > 100:
        sys.exit(1)
    env = session()
    for command in (
        ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "0"],
        ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{int(value)}%"],
    ):
        subprocess.run(command, env=env, capture_output=True, check=False, timeout=10)
    print("ok")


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
    level, muted = volume()
    json.dump(
        {
            "title": clean(state.get("title"), 200),
            "artist": clean(state.get("artist"), 200),
            "playing": bool(state.get("playing")),
            "level": level,
            "muted": muted,
            "locked": locked(),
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
        case ["level", value]:
            level(value)
        case ["pointer"]:
            pointer()
        case ["approve" | "deny" as verdict]:
            answer(verdict)
        case ["deadlines"]:
            deadlines()
        case _:
            sys.exit(1)


main()
