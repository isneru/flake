"""Reaches a window without bringing it up, so he can use another one meanwhile.

Terminals through kitty's own socket, files through his Emacs, and a picture of the rest.
"""

import json
import subprocess
import time
from pathlib import Path

from editor import allowed, emacs, windows

SHELLS = {"zsh", "bash", "sh", "fish"}
KEYS = {
    "esc": "escape",
    "return": "enter",
    "del": "delete",
    "espaço": "space",
    "pageup": "page_up",
    "pagedown": "page_down",
}
LONGEST = 10

EDIT = """
(with-current-buffer (find-file-noselect %(file)s t)
  (when (buffer-modified-p) (error "tem alterações dele por guardar"))
  (unless (verify-visited-file-modtime) (error "mudou no disco desde que o Emacs o abriu"))
  (save-excursion
    (let ((case-fold-search nil) (old %(old)s))
      (goto-char (point-min))
      (unless (= 1 (how-many (regexp-quote old))) (error "o texto a trocar não aparece uma só vez"))
      (search-forward old)
      (undo-boundary)
      (replace-match %(new)s t t)
      (undo-boundary)
      (save-buffer)
      (line-number-at-pos))))
"""


def key_of(window):
    return str(window["id"] if "id" in window else window.get("address"))


def find(screen, key):
    for w in screen.facts().windows:
        if key_of(w) == str(key):
            return w
    raise LookupError(f"não há nenhuma janela {key}")


def is_kitty(window):
    return "kitty" in (window.get("app_id") or window.get("class") or "")


def kitty(window, *args, text=None):
    command = ["kitten", "@", "--to", f"unix:/tmp/kitty-{window['pid']}", *args]
    done = subprocess.run(
        command, input=text, capture_output=True, text=True, timeout=4
    )
    if done.returncode:
        raise LookupError("o terminal recusou: " + done.stderr.strip()[:120])
    return done.stdout


def pane(window, known=None):
    """The split in use in that terminal, or the one already chosen."""
    if not is_kitty(window):
        raise LookupError("essa janela não é um terminal")
    panes = [
        (o["is_active"] and t["is_active"] and p["is_active"], p)
        for o in json.loads(kitty(window, "ls"))
        for t in o["tabs"]
        for p in t["windows"]
    ]
    for active, p in panes:
        if p["id"] == known if known else active:
            return p
    raise LookupError("esse terminal já fechou")


def programs(p):
    return {
        Path(part).name.strip(".").removesuffix("-wrapped").lstrip("-")
        for front in p["foreground_processes"]
        for part in front["cmdline"][:2]
    }


def idle(p):
    return all(front["pid"] == p["pid"] for front in p["foreground_processes"])


def text_of(window, p):
    lines = kitty(window, "get-text", "--match", f"id:{p['id']}").rstrip().splitlines()
    return "\n".join(line.rstrip() for line in lines[-70:])[-6000:]


def writable(window, known):
    p = pane(window, known)
    if "claude" in programs(p):
        raise LookupError("nesse terminal está o Claude Code, e aí só ele escreve")
    return p


def type_in(window, known, text):
    p = writable(window, known)
    kitty(window, "send-text", "--match", f"id:{p['id']}", "--stdin", text=text)


def press_in(window, known, combo):
    p = writable(window, known)
    *mods, key = [k.strip().lower() for k in combo.split("+")]
    combo = "+".join([*mods, KEYS.get(key, key)])
    kitty(window, "send-key", "--match", f"id:{p['id']}", combo)


def run_in(window, known, command, go):
    """Run it and wait for the end, or say it is still running."""
    p = writable(window, known)
    local = idle(p) and programs(p) & SHELLS
    # Ctrl+U first: only the command he said yes to may run, not what was half typed.
    type_in(window, p["id"], ("\x15" if local else "") + command + "\r")
    began, still, before = time.monotonic(), time.monotonic(), None
    while time.monotonic() - began < LONGEST and go():
        time.sleep(0.3)
        p, now = pane(window, p["id"]), text_of(window, p)
        if now != before:
            still, before = time.monotonic(), now
        quiet = time.monotonic() - still
        if time.monotonic() - began > 0.6 and quiet > (0.25 if local else 1.5):
            if not local or idle(p):
                return "Acabou." if local else "Deixou de escrever.", before
    return "Ainda está a correr.", before or ""


def picture(window, most):
    """That window alone, wherever it is on the canvas."""
    if "id" not in window:
        raise LookupError("aqui só consigo ver o que está no ecrã")
    scale = min(1, most / max(window["size"]))
    command = ["driftwm", "msg", "screenshot", "--scale", f"{scale:.4f}", "-o", "-"]
    command += ["window", "--id", str(window["id"])]
    done = subprocess.run(command, capture_output=True, timeout=6)
    if done.returncode or not done.stdout:
        raise LookupError("não consegui ver essa janela")
    return done.stdout


def edit(screen, path, old, new):
    path = Path(path).expanduser().resolve()
    if not path.is_file() or not allowed(path):
        raise LookupError(f"{path} não existe ou é privado")
    open_ones = windows(screen)[1]
    if not open_ones:
        raise LookupError("não há nenhum Emacs aberto, mostra primeiro o ficheiro")
    parts = {"file": str(path), "old": str(old), "new": str(new)}
    form = EDIT % {k: json.dumps(v, ensure_ascii=False) for k, v in parts.items()}
    return f"{path} mudado e guardado, linha {emacs(open_ones[0]['pid'], form)}."
