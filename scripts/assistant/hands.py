"""Claude's hands: a virtual mouse and keyboard, and the folder a window is working in.

Steps on the screen are refused once another window is in front, and stop as soon as he talks
or takes the mouse. Steps in a window by its number (remote.py) leave the screen to him.
"""

import os
import re
import subprocess
import time
from pathlib import Path

import remote
from editor import emacs
from evdev import AbsInfo, UInput, ecodes

HOME = Path.home()
SPAN = 65535
BUTTONS = {"direito": ecodes.BTN_RIGHT, "meio": ecodes.BTN_MIDDLE}
MODS = {"control": "ctrl", "super": "logo", "win": "logo", "mod": "logo"}
NAMES = {
    "enter": "Return",
    "esc": "Escape",
    "del": "Delete",
    "backspace": "BackSpace",
    "tab": "Tab",
    "space": "space",
    "espaço": "space",
    "up": "Up",
    "down": "Down",
    "left": "Left",
    "right": "Right",
    "home": "Home",
    "end": "End",
    "pageup": "Prior",
    "pagedown": "Next",
}
TERMINALS = re.compile(r"kitty|foot|alacritty|terminal|konsole|xterm", re.I)
CHATS = re.compile(r"whatsapp|vesktop|discord|outlook|telegram|signal|slack|mail", re.I)
BROWSER = re.compile(r"vela", re.I)
EDITORS = {"nvim", "vim", "less", "man", "bat"}


def away_from_view(act):
    return any(
        k in act for k in ("janela", "corre", "le", "edita", "foca", "abre", "espera")
    )


class Stopped(Exception):
    """Why the rest of the steps did not happen."""


class NeedsWord(Exception):
    """A step that runs or sends something: ask him first, then do the rest."""

    def __init__(self, question, done, rest):
        super().__init__(question[0])
        self.question, self.done, self.rest = question, done, rest


def told(acts):
    """The steps in words, so that Claude knows what was typed and pressed."""
    out = []
    for act in acts:
        name = next(iter(act), "") if isinstance(act, dict) else str(act)
        what = act.get(name) if isinstance(act, dict) else ""
        out.append(
            f"escreve «{str(what)[:300]}»" if name == "escreve" else f"{name} {what}"
        )
    return ", ".join(out)


def foreground(pid):
    """The program in front in a terminal window: the most recently used of its tabs."""
    best = None
    for child in Path(f"/proc/{pid}/task/{pid}/children").read_text().split():
        try:
            stat = Path(f"/proc/{child}/stat").read_text().rsplit(")", 1)[1].split()
            tty = os.readlink(f"/proc/{child}/fd/0")
            used = os.stat(tty).st_mtime if tty.startswith("/dev/pts/") else 0
        except OSError:
            continue
        front = int(stat[5])
        if front > 0 and (best is None or used > best[0]):
            best = (used, front)
    return best[1] if best else pid


def folder(app, window):
    """Where that window is working, or None when it is nowhere in particular."""
    pid = window.get("pid")
    path = None
    if app and "emacs" in app.lower():
        ask = "(buffer-local-value 'default-directory (window-buffer (frame-selected-window)))"
        try:
            path = Path(emacs(pid, ask, 1).strip('"')).expanduser()
        except (OSError, LookupError, subprocess.TimeoutExpired):
            return None
    elif pid:
        try:
            path = Path(os.readlink(f"/proc/{foreground(pid)}/cwd"))
        except OSError:
            return None
    if (
        not path
        or not path.is_absolute()
        or not path.is_dir()
        or HOME not in path.parents
    ):
        return None
    return None if path.relative_to(HOME).parts[0].startswith(".") else path


def about(path, known):
    """The project's own instructions and memory index, each file only once."""
    out = []
    for place in [path, *path.parents]:
        if place == HOME:
            break
        slug = re.sub(r"[^A-Za-z0-9]", "-", str(place))
        memory = HOME / ".claude/projects" / slug / "memory/MEMORY.md"
        for file in (place / "CLAUDE.md", memory):
            if file not in known and file.is_file():
                known.add(file)
                out.append(f"## {file}\n\n{file.read_text()[:12_000]}")
    return "\n\n".join(out)[:30_000]


class Hands:
    def __init__(self, screen, show):
        self.screen, self.show = screen, show
        self.mouse = None
        self.put = None
        self.got = []

    def plug(self):
        if self.mouse:
            return
        axis = AbsInfo(value=0, min=0, max=SPAN, fuzz=0, flat=0, resolution=0)
        self.mouse = UInput(
            {
                ecodes.EV_KEY: [ecodes.BTN_LEFT, *BUTTONS.values()],
                ecodes.EV_ABS: [(ecodes.ABS_X, axis), (ecodes.ABS_Y, axis)],
                ecodes.EV_REL: [ecodes.REL_WHEEL, ecodes.REL_WHEEL_HI_RES],
            },
            name="claude-pointer",
        )
        time.sleep(0.6)

    def gate(self, act):
        """The question to ask before running or sending something: to read, and to hear."""
        *mods, key = str(act.get("tecla", "")).lower().replace(" ", "").split("+")
        enter = key in ("enter", "return", "kp_enter")
        enter = enter or (mods and key in ("j", "m", "o"))
        enter = enter or bool(
            re.search(r"[\x00-\x08\x0a-\x1f]", str(act.get("escreve", "")))
        )
        if "abre" in act:
            url = str(act["abre"])
            if not re.fullmatch(r"https?://[^\s'\"]+", url):
                raise Stopped("isso não é um endereço da net")
            return f"Posso abrir {url} no Vela?", "Posso abrir esta página no Vela?"
        if "corre" in act or (enter and "janela" in act):
            window = remote.find(self.screen, act.get("janela"))
            act["alvo"] = remote.pane(window, act.get("alvo"))["id"]
            if "corre" in act:
                shown = f"Posso correr «{act['corre']}» no terminal?"
                return shown, "Posso correr este comando no terminal?"
            return "Posso carregar no Enter nesse terminal?", None
        if not enter:
            return None
        app, window = self.screen.front()
        if CHATS.search(app or ""):
            return "Posso enviar?", None
        if TERMINALS.search(app or "") and self.program(window) not in EDITORS:
            return "Posso carregar no Enter? Isto corre no terminal.", None
        return None

    def program(self, window):
        try:
            front = foreground(window["pid"])
            return Path(f"/proc/{front}/comm").read_text().strip().strip(".")
        except (OSError, KeyError):
            return ""

    def run(self, acts, go, sure=False):
        """Do the steps in order. His yes (sure) covers one gated step, not the next."""
        self.put = None
        self.got = []
        here = [a for a in acts if not away_from_view(a)]
        if here and self.screen.moved():
            raise Stopped("ele passou para outra janela desde a captura")
        if here:
            self.plug()
        for i, act in enumerate(acts):
            if not go():
                raise Stopped("ele falou")
            if act in here and self.put and self.screen.away(self.put):
                raise Stopped("ele pegou no rato")
            if question := self.gate(act):
                if not sure:
                    raise NeedsWord(question, acts[:i], acts[i:])
                sure = False
            if act in here or "espera" in act:
                self.step(act)
            else:
                self.reach(act, go)
            time.sleep(0.15)

    def reach(self, act, go):
        """A step in a window by its number, whatever he has in front of him."""
        if "edita" in act:
            path, old, new = act["edita"], act["de"], act["para"]
            self.got.append(remote.edit(self.screen, path, old, new))
            return
        if "abre" in act:
            subprocess.Popen(
                ["xdg-open", str(act["abre"])],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            time.sleep(2)
            return
        key = act.get("janela", act.get("le", act.get("foca")))
        window, known = remote.find(self.screen, key), act.get("alvo")
        if "corre" in act:
            state, text = remote.run_in(window, known, str(act["corre"]), go)
            self.got.append(f"{state} O terminal {key} mostra:\n{text}\n")
        elif "escreve" in act:
            remote.type_in(window, known, str(act["escreve"]))
        elif "tecla" in act:
            remote.press_in(window, known, str(act["tecla"]))
        elif "foca" in act:
            self.screen.focus(window)
            self.screen.settle()
        elif "le" in act and remote.is_kitty(window):
            text = remote.text_of(window, remote.pane(window))
            self.got.append(f"O terminal {key} mostra:\n{text}\n")
        elif "le" in act:
            self.got.append(remote.picture(window, 1400))
        else:
            raise Stopped(f"só escrevo e carrego em teclas em terminais, e não {act}")

    def step(self, act):
        if "clica" in act:
            self.move(*act["clica"][:2])
            button = BUTTONS.get(act.get("botao"), ecodes.BTN_LEFT)
            for _ in range(min(3, int(act.get("vezes", 1)))):
                self.press(button, 1)
                self.press(button, 0)
        elif "arrasta" in act:
            x1, y1, x2, y2 = act["arrasta"]
            self.move(x1, y1)
            self.press(ecodes.BTN_LEFT, 1)
            try:
                for k in range(1, 13):
                    self.place(x1 + (x2 - x1) * k / 12, y1 + (y2 - y1) * k / 12)
                    time.sleep(0.02)
            finally:
                self.press(ecodes.BTN_LEFT, 0)
        elif "rola" in act:
            x, y, turns = act["rola"]
            self.move(x, y)
            way = -1 if turns > 0 else 1
            for _ in range(min(40, abs(int(turns)))):
                self.mouse.write(ecodes.EV_REL, ecodes.REL_WHEEL_HI_RES, 120 * way)
                self.mouse.write(ecodes.EV_REL, ecodes.REL_WHEEL, way)
                self.mouse.syn()
                time.sleep(0.02)
        elif "escreve" in act:
            self.typing()
            self.keys("-d", "6", "--", str(act["escreve"]))
        elif "tecla" in act:
            self.typing()
            *mods, key = [k.strip() for k in str(act["tecla"]).split("+")]
            mods = [MODS.get(m.lower(), m.lower()) for m in mods]
            key = NAMES.get(key.lower(), key)
            held = [part for m in mods for part in ("-M", m)]
            freed = [part for m in mods for part in ("-m", m)]
            self.keys(*held, "-k", key, *freed)
        elif "espera" in act:
            time.sleep(min(5.0, float(act["espera"])))
        else:
            raise Stopped(f"não conheço o passo {act}")

    def typing(self):
        if BROWSER.search(self.screen.front()[0] or ""):
            raise Stopped("no Vela só posso apontar, não escrever")

    def keys(self, *args):
        done = subprocess.run(["wtype", *args], capture_output=True, text=True)
        if done.returncode:
            raise Stopped("o teclado recusou: " + done.stderr.strip()[:120])

    def press(self, button, down):
        self.mouse.write(ecodes.EV_KEY, button, down)
        self.mouse.syn()
        time.sleep(0.04)

    def move(self, x, y):
        """Claude's cursor goes first, so he sees where the press will land."""
        at = self.screen.where(x, y)
        if any(BROWSER.search(a or "") for a in self.screen.under(*at)):
            raise Stopped("no Vela só posso apontar, não clicar")
        self.show(*(v * self.screen.scale for v in at))
        time.sleep(0.45)
        self.place(x, y)
        time.sleep(0.06)
        if self.screen.away(self.put):
            raise Stopped("ele pegou no rato")

    def place(self, x, y):
        at = self.screen.where(x, y)
        wide, tall = self.screen.seen.size
        self.mouse.write(ecodes.EV_ABS, ecodes.ABS_X, round(at[0] / wide * SPAN))
        self.mouse.write(ecodes.EV_ABS, ecodes.ABS_Y, round(at[1] / tall * SPAN))
        self.mouse.syn()
        self.put = at
