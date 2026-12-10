import json
import os
import pathlib
import shlex
import subprocess
import sys

DATA = (
    pathlib.Path(
        os.environ.get("XDG_DATA_HOME") or pathlib.Path.home() / ".local/share"
    )
    / "vela"
)
FILES = {
    "adblock": "adblock.dat",
    "main": "scriptlets-main.js",
    "isolated": "scriptlets-isolated.js",
}


def lines(name):
    try:
        return [
            line.strip()
            for line in (DATA / name).read_text().splitlines()
            if line.strip()
        ]
    except OSError:
        return []


def pairs(name):
    return [(line.split(None, 1) + [""])[:2] for line in lines(name)]


def stamp():
    try:
        return int(max((DATA / name).stat().st_mtime for name in FILES.values()))
    except OSError:
        return 0


def sync():
    json.dump(
        {
            "quickmarks": pairs("quickmarks"),
            "bookmarks": pairs("bookmarks"),
            "light": lines("light-sites"),
            "adblock": stamp(),
        },
        sys.stdout,
    )


def get(name):
    if name not in FILES:
        sys.exit(1)
    with open(DATA / FILES[name], "rb") as source:
        while chunk := source.read(1 << 16):
            sys.stdout.buffer.write(chunk)


def mark():
    try:
        change = json.loads(sys.stdin.read(65536))
    except ValueError:
        sys.exit(1)
    kind, op = change.get("kind"), change.get("op")
    url = str(change.get("url", "")).strip()
    if (
        kind not in ("bookmark", "quickmark")
        or op not in ("add", "remove")
        or not url
        or " " in url
    ):
        sys.exit(1)
    name = "bookmarks" if kind == "bookmark" else "quickmarks"
    table = dict(pairs(name))
    if kind == "bookmark":
        table.pop(url, None)
        if op == "add":
            table[url] = " ".join(str(change.get("title", "")).split())
    else:
        key = str(change.get("name", "")).strip()
        if not key or " " in key:
            sys.exit(1)
        table.pop(key, None)
        if op == "add":
            table[key] = url
    (DATA / name).write_text("".join(f"{k} {v}\n" for k, v in table.items()))
    print("ok")


def session():
    try:
        out = subprocess.run(
            ["systemctl", "--user", "show-environment"],
            capture_output=True,
            text=True,
            check=False,
        ).stdout
    except OSError:
        out = ""
    env = dict(os.environ)
    env.update(line.split("=", 1) for line in out.splitlines() if "=" in line)
    return env


def desktop():
    env = session()
    return env if env.get("HYPRLAND_INSTANCE_SIGNATURE") else None


def login():
    env = session() | {"PATH": os.environ.get("PATH", "")}
    found = []
    for field in ("user", "password"):
        try:
            done = subprocess.run(
                ["secret-tool", "lookup", "service", "isep-login", "field", field],
                env=env,
                capture_output=True,
                text=True,
                timeout=10,
                check=False,
            )
        except (OSError, subprocess.TimeoutExpired):
            sys.exit(1)
        value = done.stdout.rstrip("\n")
        if done.returncode != 0 or not value:
            sys.exit(1)
        found.append(value)
    print("\n".join(found))


def open_tab():
    url = sys.stdin.read(8192).strip()
    if not url.startswith(("http://", "https://")) or any(c.isspace() for c in url):
        print("not a web address")
        sys.exit(1)
    env = desktop()
    if env is None:
        print("no desktop session")
        sys.exit(1)
    lua = f"hl.dsp.exec_cmd({json.dumps('vela ' + shlex.quote(url))})"
    done = subprocess.run(
        ["hyprctl", "dispatch", lua],
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    print(
        "ok"
        if done.returncode == 0 and "error" not in done.stdout
        else done.stdout.strip()
    )


def main():
    words = os.environ.get("SSH_ORIGINAL_COMMAND", "").split()
    match words:
        case ["sync"]:
            sync()
        case ["get", name]:
            get(name)
        case ["open"]:
            open_tab()
        case ["mark"]:
            mark()
        case ["login"]:
            login()
        case _:
            sys.exit(1)


main()
