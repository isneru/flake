#!/usr/bin/env python3
"""Switch the system to the flake, writing progress for the shell."""

import json
import os
import re
import signal
import socket
import subprocess
import sys
import time

FLAKE = os.environ.get("FLAKE", os.path.expanduser("~/flake"))
DIR = os.path.join(os.environ["XDG_RUNTIME_DIR"], "rebuild")
STATE = os.path.join(DIR, "state.json")
LOG = os.path.join(DIR, "log")
SUDO = "/run/wrappers/bin/sudo"
SW = "/run/current-system/sw/bin"
ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")
UNITS = re.compile(
    r"^(stopping|restarting|reloading|starting) the following (user )?units: (.*)$"
)
NEW_UNITS = re.compile(r"^the following new units were started: (.*)$")
FAILED_UNITS = re.compile(r"^warning: the following units failed: (.*)$")
PAST = {
    "stopping": "stopped",
    "restarting": "restarted",
    "reloading": "reloaded",
    "starting": "started",
}
ACTIVATE = (
    "echo @authorized\n"
    "read -r p || exit 1\n"
    '[ -f "$p/nixos-version" ] || exit 1\n'
    f'{SW}/nix-env -p /nix/var/nix/profiles/system --set "$p" || exit 1\n'
    f"NIXOS_INSTALL_BOOTLOADER=0 exec {SW}/systemd-run"
    " -E LOCALE_ARCHIVE -E NIXOS_INSTALL_BOOTLOADER -E NIXOS_NO_CHECK"
    " --collect --no-ask-password --pipe --quiet --service-type=exec"
    ' --unit=nixos-rebuild-switch-to-configuration "$p/bin/switch-to-configuration" switch\n'
)

state = {}
written = 0.0
child = None
root = None
log = None


def now():
    return int(time.time() * 1000)


def write(force=False):
    global written
    t = time.monotonic()
    if not force and t - written < 0.2:
        return
    written = t
    tmp = STATE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(state, f)
    os.replace(tmp, STATE)


def phase(name, **extra):
    state["phase"] = name
    state.update(extra)
    write(True)


def note(line):
    log.write(line + "\n")
    log.flush()


def finish(name, error=None):
    state["ended"] = now()
    if error is not None:
        state["error"] = error[-12:]
    phase(name)
    sys.exit(0 if name == "done" else 1)


def stopped(*_):
    if child and child.poll() is None:
        child.terminate()
    if root and root.poll() is None:
        root.stdin.close()
    note("stopped")
    finish("stopped")


def short(path):
    base = os.path.basename(path)
    base = base.split("-", 1)[1] if "-" in base else base
    return base.removesuffix(".drv")


def build():
    phase("evaluating")
    host = socket.gethostname()
    cmd = [
        "nix",
        "build",
        f"{FLAKE}#nixosConfigurations.{host}.config.system.build.toplevel",
        "--no-link",
        "--print-out-paths",
        "--log-format",
        "internal-json",
        "-v",
    ]
    global child
    child = subprocess.Popen(
        cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, bufsize=1
    )
    kinds, names, transfers = {}, {}, {}
    builds = [0, 0]
    copies = [0, 0]
    errors = []
    for raw in child.stderr:
        if not raw.startswith("@nix "):
            note(ANSI.sub("", raw.rstrip("\n")))
            continue
        try:
            ev = json.loads(raw[5:])
        except ValueError:
            continue
        act = ev.get("action")
        if act == "start":
            kind = ev.get("type")
            kinds[ev["id"]] = kind
            fields = ev.get("fields") or []
            if kind in (105, 108) and fields:
                names[ev["id"]] = short(fields[0])
            if kind == 105:
                note(f"building {short(fields[0])}" if fields else "building")
            if state["phase"] == "evaluating" and kind in (102, 104, 105, 108):
                state["phase"] = "building"
        elif act == "stop":
            names.pop(ev["id"], None)
            kinds.pop(ev["id"], None)
        elif act == "result":
            kind = kinds.get(ev["id"])
            fields = ev.get("fields") or []
            rtype = ev.get("type")
            if rtype == 105 and kind == 104:
                builds = fields[:2]
            elif rtype == 105 and kind == 103:
                copies = fields[:2]
            elif rtype == 105 and kind == 101 and len(fields) > 1:
                transfers[ev["id"]] = fields[0]
            elif rtype == 106 and kind == 102 and fields and fields[0] == 101:
                state["fetchTotal"] = fields[1]
            elif rtype == 101 and fields:
                note(ANSI.sub("", str(fields[0])))
        elif act == "msg":
            msg = ANSI.sub("", ev.get("msg", ""))
            if ev.get("level", 9) <= 3:
                note(msg)
            if ev.get("level", 9) == 0:
                errors.extend(msg.splitlines())
        running = [n for i, n in names.items() if kinds.get(i) == 105]
        fetching = [n for i, n in names.items() if kinds.get(i) == 108]
        state.update(
            built=builds[0],
            builds=builds[1],
            fetched=copies[0],
            fetches=copies[1],
            bytes=sum(transfers.values()),
            running=running[:3],
            fetching=fetching[:3],
        )
        write()
    out = child.stdout.read().strip()
    if child.wait() != 0 or not out:
        finish("failed", errors or ["nix build failed"])
    return out


def diff(new):
    res = subprocess.run(
        ["nix", "store", "diff-closures", "/run/current-system", new],
        capture_output=True,
        text=True,
    )
    changes = []
    for raw in res.stdout.splitlines():
        line = ANSI.sub("", raw)
        name, _, rest = line.partition(": ")
        if not rest:
            continue
        versions, _, size = rest.partition(", ")
        size = size.strip()
        if size and size[0] not in "+-":
            size = ("+" if "\x1b[31" in raw else "-") + size
        old, _, cur = (v.strip() for v in versions.partition(" → "))
        kind = "added" if old == "∅" else "removed" if cur == "∅" else "changed"
        changes.append(
            {
                "name": name,
                "kind": kind,
                "from": "" if old in ("ε", "∅") else old,
                "to": "" if cur in ("ε", "∅") else cur,
                "size": size,
            }
        )
        note(line)
    state["changes"] = changes


def authorize():
    global root
    phase("password")
    root = subprocess.Popen(
        [SUDO, "-A", "--preserve-env=LOCALE_ARCHIVE", "sh", "-c", ACTIVATE],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        bufsize=1,
    )
    for raw in root.stdout:
        line = ANSI.sub("", raw.rstrip("\n"))
        if line == "@authorized":
            return
        note(line)
    root.wait()
    finish("failed", ["the password was not given"])


def activate(new):
    phase("activating")
    root.stdin.write(new + "\n")
    root.stdin.close()
    steps, tail = [], []
    for raw in root.stdout:
        line = ANSI.sub("", raw.rstrip("\n"))
        note(line)
        tail.append(line)
        m = UNITS.match(line)
        n = NEW_UNITS.match(line)
        f = FAILED_UNITS.match(line)
        if m:
            label = ("user units " if m[2] else "") + PAST[m[1]]
            steps.append({"label": label, "detail": m[3]})
        elif n:
            steps.append({"label": "new units started", "detail": n[1]})
        elif f:
            steps.append({"label": "units failed", "detail": f[1], "bad": True})
        elif line:
            steps.append({"label": line, "detail": ""})
        state["steps"] = steps
        write()
    rc = root.wait()
    if rc != 0:
        finish("failed", tail or [f"switch-to-configuration exited with {rc}"])


def main():
    global log
    os.makedirs(DIR, exist_ok=True)
    log = open(LOG, "w")
    state.update(started=now(), flake=FLAKE)
    signal.signal(signal.SIGTERM, stopped)
    signal.signal(signal.SIGINT, stopped)
    authorize()
    new = build()
    note(f"built {new}")
    diff(new)
    activate(new)
    link = os.readlink("/nix/var/nix/profiles/system")
    m = re.match(r"system-(\d+)-link", link)
    state["generation"] = int(m[1]) if m else 0
    note("done")
    finish("done")


if __name__ == "__main__":
    main()
