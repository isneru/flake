import json
from datetime import datetime

from PyQt6.QtCore import (
    QFileSystemWatcher,
    QObject,
    QProcess,
    QStandardPaths,
    pyqtProperty,
    pyqtSignal,
    pyqtSlot,
)

from . import paths


def _deadline(event):
    course, _, title = event["title"].partition(" - ")
    return {
        "course": course if title else "",
        "title": title or course,
        "due": int(datetime.fromisoformat(event["start"]).timestamp() * 1000),
    }


class Agenda(QObject):
    changed = pyqtSignal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._deadlines = []
        self._stamp = None
        self._watch = QFileSystemWatcher(self)
        self._watch.directoryChanged.connect(self._load)
        self._watch.fileChanged.connect(self._load)
        if paths.SHELL_STATE.is_dir():
            self._watch.addPath(str(paths.SHELL_STATE))
        self._load()

    def _load(self, *_):
        try:
            stamp = paths.AGENDA.stat().st_mtime_ns
            if stamp == self._stamp:
                return
            events = json.loads(paths.AGENDA.read_text())["events"]
            found = [
                _deadline(e)
                for e in events
                if e["file"] and "/deadlines/done/" not in e["file"]
            ]
        except (OSError, ValueError, KeyError):
            return
        self._stamp = stamp
        self._watch.addPath(str(paths.AGENDA))
        self._deadlines = sorted(found, key=lambda d: d["due"])
        self.changed.emit()

    @pyqtProperty("QVariantList", notify=changed)
    def deadlines(self):
        return self._deadlines

    @pyqtSlot()
    def open(self):
        entry = QStandardPaths.locate(
            QStandardPaths.StandardLocation.ApplicationsLocation, "deadlines.desktop"
        )
        if entry:
            QProcess.startDetached("gio", ["launch", entry])
