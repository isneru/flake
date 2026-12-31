import itertools
import os
import shutil
import subprocess
import time
from pathlib import Path

from PyQt6.QtCore import (
    QObject,
    QProcess,
    QProcessEnvironment,
    QSocketNotifier,
    QTimer,
    pyqtProperty,
    pyqtSignal,
    pyqtSlot,
)
from PyQt6.QtGui import QClipboard, QGuiApplication

from . import paths

_ids = itertools.count(1)


def _user_dir(name, fallback):
    try:
        out = subprocess.run(
            ["xdg-user-dir", name],
            capture_output=True,
            text=True,
            timeout=2,
            check=False,
        ).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        out = ""
    if not out or out == str(Path.home()):
        out = str(Path.home() / fallback)
    return out


_SKIP = {"node_modules", "__pycache__", "target"}


def _is_dir(entry, follow):
    try:
        return entry.is_dir(follow_symlinks=follow)
    except OSError:
        return False


def _walk_folders(root, depth=6):
    out, stack = [], [(root, 0)]
    while stack:
        folder, level = stack.pop()
        try:
            entries = list(os.scandir(folder))
        except OSError:
            continue
        for e in entries:
            if e.name.startswith(".") or e.name in _SKIP or not _is_dir(e, False):
                continue
            rel = e.path[len(root) + 1 :]
            out.append((rel, rel.lower(), e.name.lower()))
            if level < depth:
                stack.append((e.path, level + 1))
    return out


class _Fifo(QObject):
    line = pyqtSignal(str)

    def __init__(self, path, parent):
        super().__init__(parent)
        self.path = path
        os.mkfifo(path, 0o600)
        self._fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
        self._keep = os.open(path, os.O_WRONLY | os.O_NONBLOCK)
        self._buf = b""
        self._notifier = QSocketNotifier(self._fd, QSocketNotifier.Type.Read, self)
        self._notifier.activated.connect(self._read)

    def _read(self, *_):
        try:
            chunk = os.read(self._fd, 65536)
        except BlockingIOError:
            return
        self._buf += chunk
        *lines, self._buf = self._buf.split(b"\n")
        for raw in lines:
            text = raw.decode("utf-8", "replace").strip()
            if text:
                self.line.emit(text)

    def close(self):
        self._read()
        self._notifier.setEnabled(False)
        for fd in (self._fd, self._keep):
            os.close(fd)
        Path(self.path).unlink(missing_ok=True)
        self.deleteLater()


class System(QObject):
    command = pyqtSignal(str, str)
    message = pyqtSignal(str, str)
    notificationClicked = pyqtSignal(int)
    notificationClosed = pyqtSignal(int)
    credentials = pyqtSignal(int, str, str)

    def __init__(self, parent=None):
        super().__init__(parent)
        self._downloads = _user_dir("DOWNLOAD", "downloads")
        self._readability = ""
        self._folders = []
        self._folders_at = float("-inf")
        path = os.environ.get("VELA_READABILITY")
        if path:
            try:
                self._readability = Path(path).read_text()
            except OSError:
                pass

    @pyqtProperty(str, constant=True)
    def downloadDir(self):
        return self._downloads

    @pyqtProperty(str, constant=True)
    def home(self):
        return str(Path.home())

    @pyqtProperty(str, constant=True)
    def readability(self):
        return self._readability

    @pyqtSlot(str, result=str)
    def js(self, name):
        try:
            return (paths.JS / f"{name}.js").read_text()
        except OSError:
            return ""

    @pyqtSlot(str, bool)
    def copy(self, text, primary):
        mode = QClipboard.Mode.Selection if primary else QClipboard.Mode.Clipboard
        QGuiApplication.clipboard().setText(text, mode)

    @pyqtSlot(bool, result=str)
    def paste(self, primary):
        mode = QClipboard.Mode.Selection if primary else QClipboard.Mode.Clipboard
        return QGuiApplication.clipboard().text(mode)

    @pyqtSlot(str)
    def open(self, target):
        QProcess.startDetached("xdg-open", [target])

    @pyqtSlot(str)
    def edit(self, path):
        QProcess.startDetached(
            "emacsclient", ["--alternate-editor=", "--create-frame", path]
        )

    @pyqtSlot(str, result=bool)
    def exists(self, path):
        return Path(path).expanduser().exists()

    @pyqtSlot(str, result=str)
    def expand(self, path):
        return str(Path(path).expanduser())

    @pyqtSlot(str, result="QStringList")
    def completeFolder(self, text):
        home = str(Path.home())
        if text.startswith(("~", "/", ".")):
            base = Path(text).expanduser()
            folder, stem = (
                (base, "") if text.endswith("/") else (base.parent, base.name)
            )
            stem = stem.lower()
            try:
                names = [
                    e.name
                    for e in os.scandir(folder)
                    if _is_dir(e, True)
                    and stem in e.name.lower()
                    and (stem.startswith(".") or not e.name.startswith("."))
                ]
            except OSError:
                return []
            names.sort(key=lambda n: (not n.lower().startswith(stem), n.lower()))
            found = [str(folder / n) for n in names]
        else:
            if time.monotonic() - self._folders_at > 10:
                self._folders = _walk_folders(home)
                self._folders_at = time.monotonic()
            words = text.lower().split()
            last = words[-1] if words else ""
            hits = [f for f in self._folders if all(w in f[1] for w in words)]
            hits.sort(
                key=lambda f: (
                    f[2] != last,
                    last not in f[2],
                    not f[2].startswith(last),
                    f[1].count("/"),
                    len(f[1]),
                )
            )
            found = [home + "/" + f[0] for f in hits[:8]]
        return [
            "~" + f[len(home) :] if f == home or f.startswith(home + "/") else f
            for f in found[:8]
        ]

    @pyqtSlot(str, "QStringList", bool, "QVariantMap")
    def spawn(self, window, argv, userscript, env):
        if not argv:
            return
        program = argv[0]
        if userscript:
            local = [
                d / program
                for d in (paths.USERSCRIPTS, paths.QUTE_DATA / "userscripts")
            ]
            found = next((p for p in local if p.exists()), None)
            if found is not None:
                program = str(found)
            elif not shutil.which(program):
                self.message.emit("error", f"Userscript not found: {argv[0]}")
                return
        process = QProcess(self)
        environment = QProcessEnvironment.systemEnvironment()
        fifo = None
        if userscript:
            fifo = _Fifo(
                str(paths.RUNTIME / f"userscript-{next(_ids)}-{os.getpid()}"), self
            )
            fifo.line.connect(lambda text: self.command.emit(window, text))
            environment.insert("QUTE_FIFO", fifo.path)
            environment.insert("QUTE_MODE", "command")
            environment.insert("QUTE_DATA_DIR", str(paths.DATA))
            environment.insert("QUTE_CONFIG_DIR", str(paths.CONFIG_HOME / "vela"))
            environment.insert("QUTE_DOWNLOAD_DIR", self._downloads)
            environment.insert("QUTE_COMMANDLINE_TEXT", "")
        for key, value in env.items():
            environment.insert(str(key), str(value))
        process.setProcessEnvironment(environment)
        process.setProcessChannelMode(QProcess.ProcessChannelMode.ForwardedErrorChannel)

        def done(code, _status):
            output = (
                bytes(process.readAllStandardOutput())
                .decode("utf-8", "replace")
                .strip()
            )
            if fifo is not None:
                QTimer.singleShot(300, fifo.close)
            if code != 0:
                self.message.emit("error", f"{argv[0]} exited with status {code}")
            elif output and not userscript:
                self.message.emit("info", output.splitlines()[-1])
            process.deleteLater()

        def failed(_error):
            if process.state() == QProcess.ProcessState.NotRunning:
                self.message.emit("error", f"Could not start {argv[0]}")
                if fifo is not None:
                    fifo.close()
                process.deleteLater()

        process.finished.connect(done)
        process.errorOccurred.connect(failed)
        process.start(program, list(argv[1:]))

    @pyqtSlot(str, str, str, result=int)
    def notify(self, title, body, origin):
        nid = next(_ids)
        process = QProcess(self)
        args = ["-a", "vela", "-A", "default=Open", "-w", title or origin, body]
        if origin:
            args[4:4] = ["-h", f"string:x-vela-origin:{origin}"]

        def done(*_):
            out = bytes(process.readAllStandardOutput()).decode().strip()
            if out == "default":
                self.notificationClicked.emit(nid)
            self.notificationClosed.emit(nid)
            process.deleteLater()

        process.finished.connect(done)
        process.start("notify-send", args)
        return nid

    @pyqtSlot(result=int)
    def lookupCredentials(self):
        rid = next(_ids)
        process = QProcess(self)

        def done(code, _status):
            lines = bytes(process.readAllStandardOutput()).decode().split("\n")
            if code == 0 and len(lines) >= 2 and lines[0] and lines[1]:
                self.credentials.emit(rid, lines[0], lines[1])
            else:
                self.credentials.emit(rid, "", "")
            process.deleteLater()

        process.finished.connect(done)
        process.errorOccurred.connect(
            lambda _e: (
                process.state() == QProcess.ProcessState.NotRunning
                and self.credentials.emit(rid, "", "")
            )
        )
        process.start("system-manager", ["isep", "login", "get"])
        return rid
