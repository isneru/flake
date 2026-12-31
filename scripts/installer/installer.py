"""Asks the questions, then hands the answers to the engine."""

import curses
import json
import os
import re
import subprocess
import sys
import threading
import time
import tomllib
from pathlib import Path
from urllib.request import urlopen

import engine

SOURCE = Path(os.environ["INSTALL_SOURCE"])
CATALOGUE = Path(os.environ["INSTALL_CATALOGUE"])
XKB = Path(os.environ["INSTALL_XKB"])
STEPS = [
    "Preparing your system",
    "Preparing the disk",
    "Writing your configuration",
    "Installing",
    "Finishing",
]
BASE, MUTED, ACCENT, SELECTED, ERROR, SUCCESS, WARNING, FIELD = range(1, 9)
ENTER = ("\n", "\r", curses.KEY_ENTER)
ERASE = ("\x7f", "\b", curses.KEY_BACKSPACE)


def human(size):
    return (
        f"{size / (1 << 40):.1f} TB"
        if size >= 1 << 40
        else f"{size / (1 << 30):.0f} GB"
    )


def load_theme(name):
    return tomllib.loads(
        (SOURCE / f"modules/theme-engine/themes/{name}.toml").read_text()
    )["colors"]


BITLOCKER = "Have your BitLocker recovery key ready, Windows can ask for it once."


class Screen:
    """Draws one question at a time, centred, in the colours of the chosen theme."""

    def __init__(self, window):
        self.window = window
        self.theme = None
        window.keypad(True)
        curses.set_escdelay(25)
        curses.curs_set(0)
        curses.start_color()
        self.paint("mocha")
        for pair, fg, bg in (
            (BASE, 7, 0),
            (MUTED, 5, 0),
            (ACCENT, 4, 0),
            (SELECTED, 0, 4),
            (ERROR, 1, 0),
            (SUCCESS, 2, 0),
            (WARNING, 3, 0),
            (FIELD, 7, 6),
        ):
            curses.init_pair(pair, fg, bg)
        window.bkgd(" ", curses.color_pair(BASE))

    def paint(self, theme):
        if theme == self.theme or not curses.can_change_color():
            return
        self.theme = theme
        self.window.clearok(True)
        colors = load_theme(theme)
        names = (
            "bg",
            "error",
            "success",
            "warning",
            "accent",
            "fgMuted",
            "bgAlt",
            "fg",
        )
        for index, name in enumerate(names):
            red, green, blue = (int(colors[name][i : i + 2], 16) for i in (1, 3, 5))
            curses.init_color(
                index, *(round(c * 1000 / 255) for c in (red, green, blue))
            )

    def begin(self, title, notes=(), keys=()):
        self.window.erase()
        rows, cols = self.window.getmaxyx()
        self.width = min(78, cols - 4)
        self.left = (cols - self.width) // 2
        self.height = min(30, rows - 2)
        self.top = (rows - self.height) // 2
        self.text(0, 0, title, ACCENT)
        for row, (note, color) in enumerate(notes, 1):
            self.text(row, 0, note, color)
        at = 0
        for key, meaning in keys:
            self.text(self.height - 1, at, key, ACCENT)
            self.text(self.height - 1, at + len(key) + 1, meaning, MUTED)
            at += len(key) + len(meaning) + 4
        return 2 + len(notes)

    def text(self, row, col, text, color=BASE):
        room = self.width - col
        if room <= 0 or not 0 <= row < self.height:
            return
        if len(text) > room:
            text = text[: room - 1] + "…"
        try:
            self.window.addstr(
                self.top + row, self.left + col, text, curses.color_pair(color)
            )
        except curses.error:
            pass

    def key(self):
        self.window.refresh()
        try:
            return self.window.get_wch()
        except curses.error:
            return None

    def choose(self, title, rows, notes=(), start=0, search=False, moved=None):
        """Returns the value of the picked row, or None to go back. Rows are (value, label, detail)."""
        query, at = "", start
        while True:
            shown = [r for r in rows if query.lower() in f"{r[1]} {r[2]}".lower()]
            at = max(0, min(at, len(shown) - 1))
            if moved and shown:
                moved(shown[at][0])
            keys = [("↑↓", "move"), ("enter", "choose"), ("esc", "back")]
            top = self.begin(title, notes, keys)
            if search:
                self.text(top, 0, (query or "Type to search").ljust(self.width), FIELD)
                top += 2
            space = self.height - top - 2
            first = max(0, min(at - space // 2, len(shown) - space))
            wide = max((len(r[1]) for r in rows), default=0) + 3
            for row, (_, label, detail) in enumerate(shown[first : first + space]):
                here = first + row == at
                if here:
                    self.text(top + row, 0, " " * self.width, SELECTED)
                self.text(top + row, 1, label, SELECTED if here else BASE)
                self.text(top + row, 1 + wide, detail, SELECTED if here else MUTED)
            key = self.key()
            if key == curses.KEY_UP:
                at -= 1
            elif key == curses.KEY_DOWN:
                at += 1
            elif key == curses.KEY_PPAGE:
                at -= space
            elif key == curses.KEY_NPAGE:
                at += space
            elif key == "\x1b":
                return None
            elif key in ENTER and shown:
                return shown[at][0]
            elif search and key in ERASE:
                query, at = query[:-1], 0
            elif search and isinstance(key, str) and key.isprintable():
                query, at = query + key, 0

    def pick(self, title, rows, chosen):
        """Ticks any number of rows. A row without a name is the heading of a group."""
        chosen, at = set(chosen), next(i for i, r in enumerate(rows) if r[0])
        while True:
            keys = [
                ("↑↓", "move"),
                ("space", "add or remove"),
                ("enter", "next"),
                ("esc", "back"),
            ]
            top = self.begin(title, keys=keys)
            space = self.height - top - 2
            first = max(0, min(at - space // 2, len(rows) - space))
            for row, (name, label, detail) in enumerate(rows[first : first + space]):
                if not name:
                    self.text(top + row, 0, label, ACCENT)
                    continue
                here = first + row == at
                if here:
                    self.text(top + row, 0, " " * self.width, SELECTED)
                mark = "[x]" if name in chosen else "[ ]"
                self.text(top + row, 1, f"{mark} {label}", SELECTED if here else BASE)
                self.text(top + row, 26, detail, SELECTED if here else MUTED)
            key = self.key()
            if key in (curses.KEY_UP, curses.KEY_DOWN):
                step = 1 if key == curses.KEY_DOWN else -1
                spot = at + step
                while 0 <= spot < len(rows) and not rows[spot][0]:
                    spot += step
                at = spot if 0 <= spot < len(rows) else at
            elif key == " ":
                chosen ^= {rows[at][0]}
            elif key == "\x1b":
                return None
            elif key in ENTER:
                return chosen

    def form(self, title, fields, values, check, notes=()):
        """Fills in text fields (key, label, hidden). check(values) returns {key: problem}."""
        values = {key: values.get(key, "") for key, _, _ in fields}
        at, problems = 0, {}
        while True:
            keys = [("↑↓", "move"), ("enter", "next"), ("esc", "back")]
            top = self.begin(title, notes, keys)
            for row, (key, label, hidden) in enumerate(fields):
                line = top + row * 3
                self.text(line, 0, label, ACCENT if row == at else MUTED)
                shown = "*" * len(values[key]) if hidden else values[key]
                cursor = "_" if row == at else ""
                self.text(line + 1, 0, f" {shown}{cursor}".ljust(self.width), FIELD)
                if key in problems:
                    self.text(line, len(label) + 2, problems[key], ERROR)
            key, field = self.key(), fields[at][0]
            if key == "\x1b":
                return None
            if key == curses.KEY_UP:
                at = max(0, at - 1)
            elif key in (curses.KEY_DOWN, "\t"):
                at = min(len(fields) - 1, at + 1)
            elif key in ENTER:
                if at < len(fields) - 1:
                    at += 1
                    continue
                problems = {k: p for k, p in check(values).items() if p}
                if not problems:
                    return values
                at = next(i for i, f in enumerate(fields) if f[0] in problems)
            elif key in ERASE:
                values[field] = values[field][:-1]
            elif isinstance(key, str) and key.isprintable():
                values[field] += key

    def tell(self, title, lines, keys):
        """Shows lines of (text, colour) and returns the first of keys that is pressed."""
        while True:
            top = self.begin(title, keys=keys)
            for row, (text, color) in enumerate(lines):
                self.text(top + row, 0, text, color)
            key = self.key()
            pressed = {"\x1b": "esc", **dict.fromkeys(ENTER, "enter")}.get(key, key)
            if pressed in dict(keys):
                return pressed


def layouts():
    text = (XKB / "rules/base.lst").read_text().split("! layout\n")[1].split("\n\n")[0]
    rows = [line.split(None, 1) for line in text.splitlines()]
    named = ((code, name, code) for code, name in rows if code != "custom")
    return sorted(named, key=lambda row: row[1])


def set_keyboard(layout):
    keymap = engine.run("ckbcomp", f"-I{XKB}", "-layout", layout, secret=True)
    engine.run("loadkeys", stdin=keymap, secret=True)


def timezones():
    lines = (Path("/etc/zoneinfo") / "zone1970.tab").read_text().splitlines()
    names = sorted(line.split("\t")[2] for line in lines if not line.startswith("#"))
    return [(name, name.replace("_", " "), "") for name in [*names, "UTC"]]


def online(patience=0):
    """Whether the package cache answers, trying again for some seconds."""
    end = time.monotonic() + patience
    while True:
        try:
            with urlopen("http://cache.nixos.org/nix-cache-info", timeout=4) as answer:
                return b"StoreDir" in answer.read()
        except OSError:
            if time.monotonic() >= end:
                return False
            time.sleep(0.5)


class Wizard:
    def __init__(self, screen):
        self.screen = screen
        self.listing = engine.catalogue(CATALOGUE)
        self.firmware = engine.firmware()
        self.cards = engine.graphics()
        self.answers = {
            "keyboard": "us",
            "timezone": "UTC",
            "theme": "mocha",
            "encrypt": False,
            "secure_boot": False,
            "modules": [m["name"] for m in self.listing["module"] if m["default"]],
        }

    def ask(self):
        pages = [
            self.keyboard,
            self.network,
            self.person,
            self.timezone,
            self.disk,
            self.encryption,
            self.secure_boot,
            self.modules,
            self.theme,
            self.summary,
        ]
        at, direction = 0, 1
        while at < len(pages):
            done = pages[at]()
            if done is not None:
                direction = 1 if done else -1
            at = max(0, at + direction)
        return self.answers

    def keyboard(self):
        rows = layouts()
        start = next(i for i, r in enumerate(rows) if r[0] == self.answers["keyboard"])
        picked = self.screen.choose("Keyboard", rows, start=start, search=True)
        if not picked:
            return False
        set_keyboard(picked)
        self.answers["keyboard"] = picked
        return True

    def network(self):
        looking = True
        while True:
            self.screen.begin("Looking for the internet")
            self.screen.window.refresh()
            if online(patience=8):
                return None if looking else True
            looking = False
            lines = [
                ("The installer downloads your system, so it needs the internet.", BASE)
            ]
            keys = [("enter", "choose a network"), ("r", "try again"), ("esc", "back")]
            pressed = self.screen.tell("No connection", lines, keys)
            if pressed == "esc":
                return False
            if pressed == "enter":
                curses.endwin()
                subprocess.run(["nmtui", "connect"], check=False)
                self.screen.window.refresh()

    def person(self):
        def check(values):
            return {
                "full_name": engine.check_full_name(values["full_name"]),
                "user": engine.check_user(values["user"]),
                "host": engine.check_host(values["host"]),
                "password": None if values["password"] else "Type a password",
                "again": None
                if values["again"] == values["password"]
                else "Not the same",
            }

        fields = [
            ("full_name", "Your name", False),
            ("user", "Username", False),
            ("host", "Name of this computer", False),
            ("password", "Password", True),
            ("again", "Password again", True),
        ]
        values = self.screen.form("You and this computer", fields, self.answers, check)
        self.answers.update(values or {})
        return bool(values)

    def timezone(self):
        rows = timezones()
        start = next(i for i, r in enumerate(rows) if r[0] == self.answers["timezone"])
        picked = self.screen.choose("Time zone", rows, start=start, search=True)
        self.answers["timezone"] = picked or self.answers["timezone"]
        return bool(picked)

    def disk(self):
        while True:
            found = engine.disks()
            if not found:
                lines = [("No disk of 30 GB or more is free to use.", ERROR)]
                keys = [("r", "look again"), ("esc", "back")]
                if self.screen.tell("Disk", lines, keys) == "esc":
                    return False
                continue
            rows = [
                (d["path"], f"{d['model']}, {human(d['size'])}", self.contents(d))
                for d in found
            ]
            picked = self.screen.choose("Disk", rows)
            if not picked:
                return False
            if self.place(next(d for d in found if d["path"] == picked)):
                return True

    def contents(self, disk):
        parts = [
            engine.describe(p)
            for p in disk["partitions"]
            if p["type"] not in (engine.ESP, engine.XBOOTLDR, engine.MSR)
        ]
        return ", ".join(dict.fromkeys(parts)) or (
            "Boot files" if disk["partitions"] else "Empty"
        )

    def place(self, disk):
        rows = [
            (
                ("gap", gap[:2]),
                f"Use {human(gap[2])} of free space",
                "Keeps everything else",
            )
            for gap in disk["gaps"]
        ]
        if disk["gpt"]:
            rows += [
                (
                    ("replace", part["path"]),
                    f"Replace {part['label'] or part['path']}, {human(part['size'])}",
                    f"Erases {engine.describe(part)}, keeps the rest",
                )
                for part in disk["partitions"]
                if engine.replaceable(part)
            ]
        rows.append((("erase", None), "Use the whole disk", "Erases everything on it"))
        notes = [(f"{disk['model']}, {human(disk['size'])}", MUTED)]
        picked = self.screen.choose("Where on the disk", rows, notes)
        if not picked:
            return False
        mode, value = picked
        self.answers.update(
            disk=disk["path"],
            disk_name=f"{disk['model']}, {human(disk['size'])}",
            mode=mode,
            gap=value if mode == "gap" else None,
            partition=value if mode == "replace" else None,
            windows=mode != "erase"
            and any("Windows" in engine.describe(p) for p in disk["partitions"]),
        )
        return True

    def encryption(self):
        rows = [
            (False, "No encryption", "Anyone with the disk can read it"),
            (True, "Encrypt the disk", "Asks for a password at every start"),
        ]
        picked = self.screen.choose(
            "Encryption", rows, start=int(self.answers["encrypt"])
        )
        if picked is None:
            return False
        self.answers["encrypt"] = picked
        if not picked:
            return True

        def check(values):
            return {
                "disk_password": None
                if len(values["disk_password"]) >= 8
                else "8 or more characters",
                "disk_again": None
                if values["disk_again"] == values["disk_password"]
                else "Not the same",
            }

        fields = [
            ("disk_password", "Disk password", True),
            ("disk_again", "Disk password again", True),
        ]
        notes = [
            ("There is no way to recover the disk without this password.", WARNING)
        ]
        values = self.screen.form("Encryption", fields, self.answers, check, notes)
        self.answers.update(values or {})
        return bool(values) or self.encryption()

    def secure_boot(self):
        if not self.firmware["setup_mode"]:
            self.answers["secure_boot"] = False
            return None
        rows = [
            (False, "Off", "Works on every computer"),
            (True, "On", "Only starts systems signed by you or Microsoft"),
        ]
        notes = []
        if self.answers["windows"]:
            notes = [(BITLOCKER, WARNING)]
        start = int(self.answers["secure_boot"])
        picked = self.screen.choose("Secure Boot", rows, notes, start=start)
        if picked is None:
            return False
        self.answers["secure_boot"] = picked
        return True

    def modules(self):
        rows, group = [], None
        for module in self.listing["module"]:
            if module["group"] != group:
                rows += [(None, "", "")] if group else []
                group = module["group"]
                rows.append((None, group, ""))
            rows.append((module["name"], module["label"], module["desc"]))
        chosen = self.screen.pick("What to install", rows, self.answers["modules"])
        if chosen is None:
            return False
        self.answers["modules"] = sorted(chosen)
        return True

    def theme(self):
        folder = SOURCE / "modules/theme-engine/themes"
        names = sorted(p.stem for p in folder.glob("*.toml"))
        rows = [(name, name.replace("-", " ").capitalize(), "") for name in names]
        start = names.index(self.answers["theme"])
        picked = self.screen.choose("Theme", rows, start=start, moved=self.screen.paint)
        self.answers["theme"] = picked or self.answers["theme"]
        self.screen.paint(self.answers["theme"])
        return bool(picked)

    def summary(self):
        answers = self.answers
        labels = {m["name"]: m["label"] for m in self.listing["module"]}
        place = {
            "erase": "Everything on it is erased",
            "gap": "Only the free space is used",
            "replace": f"{answers['partition']} is erased",
        }[answers["mode"]]
        extras = [labels[m] for m in labels if m in answers["modules"]]
        facts = [
            ("User", f"{answers['full_name']} ({answers['user']})"),
            ("Computer", answers["host"]),
            ("Keyboard", answers["keyboard"]),
            ("Time zone", answers["timezone"]),
            ("Disk", answers["disk_name"]),
            ("", place),
            ("Encryption", "On" if answers["encrypt"] else "Off"),
            ("Secure Boot", "On" if answers["secure_boot"] else "Off"),
            ("Theme", answers["theme"]),
            ("Installing", ", ".join(extras[:4])),
            *(("", ", ".join(extras[i : i + 4])) for i in range(4, len(extras), 4)),
        ]
        keys = [("i", "install"), ("esc", "back")]
        while True:
            notes = [(BITLOCKER, WARNING)] if answers["windows"] else []
            top = self.screen.begin("Ready to install", notes, keys)
            for row, (name, value) in enumerate(facts):
                self.screen.text(top + row, 0, name, MUTED)
                self.screen.text(
                    top + row, 14, value, WARNING if value == place else BASE
                )
            key = self.screen.key()
            if key == "i":
                return True
            if key == "\x1b":
                return False


def progress(screen, listing, answers):
    """Installs in a thread and draws how far it is. Returns the error, if any."""
    state = {"step": STEPS[0], "error": None}

    def work():
        try:
            engine.install(
                SOURCE, listing, answers, lambda title: state.update(step=title)
            )
        except Exception as error:
            engine.log(repr(error))
            state["error"] = error

    worker = threading.Thread(target=work, daemon=True)
    worker.start()
    began = time.monotonic()
    screen.window.timeout(200)
    drawn = None
    while worker.is_alive():
        top = screen.begin("Installing")
        now = STEPS.index(state["step"])
        if now != drawn:
            screen.window.clearok(True)
            drawn = now
        for row, title in enumerate(STEPS):
            mark, color = ("done", SUCCESS) if row < now else ("", MUTED)
            if row == now:
                minutes, seconds = divmod(int(time.monotonic() - began), 60)
                mark, color = f"{minutes}:{seconds:02}", ACCENT
            screen.text(top + row, 0, title, color)
            screen.text(top + row, 32, mark, color)
        lines = engine.LOG.read_text(errors="replace").splitlines()[
            -(screen.height - top - 8) :
        ]
        for row, line in enumerate(lines, top + len(STEPS) + 1):
            line = re.sub(r"/nix/store/[a-z0-9]{32}-", "", line.replace("\t", " "))
            screen.text(row, 0, line, MUTED)
        screen.key()
    screen.window.timeout(-1)
    return state["error"]


def interactive(window):
    screen = Screen(window)
    if not engine.firmware()["uefi"]:
        lines = [
            (
                "This computer started in legacy BIOS mode, which this system cannot use.",
                ERROR,
            ),
            (
                "Turn on UEFI in the firmware settings and start from the USB drive again.",
                BASE,
            ),
        ]
        screen.tell("Cannot install here", lines, [("enter", "restart")])
        return "reboot"
    wizard = Wizard(screen)
    while True:
        answers = wizard.ask()
        error = progress(screen, wizard.listing, answers)
        if not error:
            lines = [("Remove the USB drive when the screen goes dark.", BASE)]
            if answers["secure_boot"]:
                lines += [
                    ("Then turn Secure Boot on in the firmware settings.", BASE),
                ]
            screen.tell("Your system is ready", lines, [("enter", "restart")])
            return "reboot"
        lines = [
            (str(error), ERROR),
            (f"Everything that happened is in {engine.LOG}", MUTED),
        ]
        keys = [("enter", "change the answers"), ("esc", "leave to a terminal")]
        if screen.tell("The installation stopped", lines, keys) == "esc":
            return None


def unattended(path):
    answers = json.loads(Path(path).read_text())
    try:
        engine.install(SOURCE, engine.catalogue(CATALOGUE), answers, print)
    except engine.Failure as error:
        sys.exit(f"The installation stopped: {error}")


def main():
    engine.LOG.touch()
    if sys.argv[1:2] == ["--answers"]:
        return unattended(sys.argv[2])
    try:
        after = curses.wrapper(interactive)
    finally:
        sys.stdout.write("\033]R")
        sys.stdout.flush()
    if after == "reboot":
        subprocess.run(["systemctl", "reboot"], check=False)


if __name__ == "__main__":
    main()
