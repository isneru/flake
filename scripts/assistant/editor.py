"""Takes him to a place in a file: his Emacs, its main window, those lines marked."""

import json
import re
import shlex
import subprocess
import time
from pathlib import Path

HOME = Path.home()
SECRET = re.compile(r"^\.env|\.(pem|key)$|^id_")

# The side trees are dedicated windows: opening a file from one splits the editor in two, so
# the window is picked here. server.el restores the selected window after an eval, hence the timer.
SHOW = """
(let* ((frame (seq-find (lambda (f) (and (frame-visible-p f) (not (frame-parameter f 'parent-frame))))
                        (cons (selected-frame) (frame-list))))
       (all (seq-remove (lambda (w) (or (window-parameter w 'window-side) (window-dedicated-p w)))
                        (window-list frame 'nomini (frame-first-window frame))))
       (buf (find-file-noselect %(file)s t))
       (win (or (seq-find (lambda (w) (eq (window-buffer w) buf)) all)
                (car (memq (frame-selected-window frame) all))
                (car (sort all (lambda (a b) (> (* (window-pixel-width a) (window-pixel-height a))
                                                (* (window-pixel-width b) (window-pixel-height b)))))))))
  (set-window-buffer win buf)
  (with-selected-window win
    (goto-char (point-min))
    (forward-line (1- %(line)d))
    (back-to-indentation)
    (recenter (max 2 (/ (window-body-height) 4)))
    (when (overlayp (bound-and-true-p claude-shown)) (delete-overlay claude-shown))
    (when %(mark)s
      (defvar claude-shown nil)
      (setq claude-shown (make-overlay (line-beginning-position)
                                       (save-excursion (goto-char (point-min))
                                                       (line-beginning-position (1+ %(end)d)))))
      (overlay-put claude-shown 'face 'region)
      (overlay-put claude-shown 'window win)
      (let ((shown claude-shown) hook)
        (setq hook (lambda () (delete-overlay shown) (remove-hook 'pre-command-hook hook)))
        (add-hook 'pre-command-hook hook)))
    (redisplay t)
    (let ((at (posn-x-y (posn-at-point (point) win)))
          (edges (window-inside-pixel-edges win)))
      (run-at-time 0.05 nil (lambda () (when (window-live-p win) (select-window win))))
      (vconcat (list (+ (nth 0 edges) (or (car at) 0))
                     (+ (nth 1 edges) (or (cdr at) 0) (/ (default-line-height) 2))
                     (frame-inner-width frame) (frame-inner-height frame))))))
"""


def emacs(pid, form, wait=4):
    """Each Emacs has its own server, named after its process."""
    command = ["emacsclient", "-s", f"bar-{pid}", "-e", form]
    done = subprocess.run(command, capture_output=True, text=True, timeout=wait)
    if done.returncode:
        raise LookupError("o Emacs não respondeu: " + done.stderr.strip()[:120])
    return done.stdout.strip()


def allowed(file):
    """The same limits as what Claude may read."""
    inside = HOME in file.parents and not any(
        p.startswith(".") for p in file.relative_to(HOME).parts
    )
    return (
        inside
        and not SECRET.search(file.name)
        and "redsc/deadlines/t3" not in str(file)
    )


def windows(screen):
    now = screen.facts()
    mine = [
        w for w in now.windows if "emacs" in (w.get("app_id") or w.get("class") or "")
    ]
    return now, sorted(mine, key=lambda w: w is not now.window)


def launch(screen, path):
    old = {w.get("pid") for w in windows(screen)[1]}
    screen.spawn("emacs " + shlex.quote(str(path)))
    for _ in range(60):
        time.sleep(0.2)
        for w in windows(screen)[1]:
            if w.get("pid") not in old:
                try:
                    emacs(w["pid"], "t")
                    return w
                except (LookupError, subprocess.TimeoutExpired):
                    break
    raise LookupError("o Emacs não abriu a tempo")


def show(screen, path, line=None, end=None):
    """Open it and return where the line landed, in the pixels of the last capture."""
    path = Path(path).expanduser()
    if not path.exists():
        raise LookupError(f"{path} não existe")
    path = path.resolve()
    if not allowed(path):
        raise LookupError(f"{path} é privado")
    now, open_ones = windows(screen)
    if path.is_dir():
        launch(screen, path)
        return None
    window = open_ones[0] if open_ones else launch(screen, path)
    if window is not now.window:
        screen.focus(window)
    first = max(1, int(line or 1))
    form = SHOW % {
        "file": json.dumps(str(path), ensure_ascii=False),
        "line": first,
        "end": max(first, int(end or first)),
        "mark": "t" if line else "nil",
    }
    x, y, wide, tall = json.loads(emacs(window["pid"], form).replace(" ", ","))
    now = screen.settle()
    if now.window.get("pid") != window["pid"]:
        return None
    left, top, right, bottom = next(r[2] for r in now.rects if r[1])
    size = now.window.get("size")
    zoom = (right - left) / size[0] if size else 1
    x = left + (right - left - wide * zoom) / 2 + x * zoom
    y = top + (bottom - top - tall * zoom) / 2 + y * zoom
    return x * screen.scale, y * screen.scale
