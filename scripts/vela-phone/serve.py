import base64
import datetime
import json
import os
import pathlib
import re
import shlex
import subprocess
import sys

DATA = (
    pathlib.Path(
        os.environ.get("XDG_DATA_HOME") or pathlib.Path.home() / ".local/share"
    )
    / "vela"
)
AGENDA = (
    pathlib.Path(
        os.environ.get("XDG_STATE_HOME") or pathlib.Path.home() / ".local/state"
    )
    / "quickshell/agenda.json"
)
START = pathlib.Path.home() / "flake/modules/vela/app/start"
LIMIT = 1024 * 1024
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


def deadlines():
    """The open deadlines the calendar mirror holds, soonest first."""
    try:
        events = json.loads(AGENDA.read_text())["events"]
        found = []
        for event in events:
            if not event["file"] or "/deadlines/done/" in event["file"]:
                continue
            course, _, title = event["title"].partition(" - ")
            start = datetime.datetime.fromisoformat(event["start"])
            found.append(
                {
                    "course": course if title else "",
                    "title": title or course,
                    "due": int(start.timestamp() * 1000),
                }
            )
    except (OSError, ValueError, KeyError):
        return []
    return sorted(found, key=lambda d: d["due"])


def blob(file):
    """A file as base64, or None when it is missing, unreadable or too large."""
    try:
        if file.is_file() and file.stat().st_size <= LIMIT:
            return base64.b64encode(file.read_bytes()).decode()
    except OSError:
        pass
    return None


def start_page():
    """The start page's own files, and the local files its modules name."""
    page = {}
    written = []
    for file in sorted(START.rglob("*")):
        if data := blob(file):
            page[str(file.relative_to(START))] = data
            if file.suffix in (".html", ".js", ".css"):
                written.append(file.read_text(errors="replace"))
    named = set(re.findall(r"""["'`](~?/[^"'`\n]+)["'`]""", "\n".join(written)))
    files = {name: blob(pathlib.Path(name).expanduser()) for name in named}
    return page, {name: data for name, data in files.items() if data}


def sync():
    page, files = start_page()
    json.dump(
        {
            "quickmarks": pairs("quickmarks"),
            "bookmarks": pairs("bookmarks"),
            "light": lines("light-sites"),
            "deadlines": deadlines(),
            "start": page,
            "files": files,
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
        kind not in ("bookmark", "quickmark", "light")
        or op not in ("add", "remove")
        or not url
        or " " in url
    ):
        sys.exit(1)
    if kind == "light":
        hosts = set(lines("light-sites")) - {url}
        if op == "add":
            hosts.add(url)
        (DATA / "light-sites").write_text("".join(f"{h}\n" for h in sorted(hosts)))
        print("ok")
        return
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


def on_canvas(env):
    return env.get("XDG_CURRENT_DESKTOP") == "driftwm"


def desktop():
    env = session()
    return env if env.get("HYPRLAND_INSTANCE_SIGNATURE") or on_canvas(env) else None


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
    line = "vela " + shlex.quote(url)
    done = subprocess.run(
        ["driftwm", "msg", "action", "exec " + line]
        if on_canvas(env)
        else ["hyprctl", "dispatch", f"hl.dsp.exec_cmd({json.dumps(line)})"],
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
