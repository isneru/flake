import json

from PyQt6.QtCore import QObject, pyqtSlot

from . import paths


def _write(path, data, last):
    text = json.dumps(data)
    if text == last:
        return last
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        with open(path, "w") as f:
            f.write(text)
    except OSError:
        return last
    return text


class Bridge(QObject):
    def __init__(self, socket, parent=None):
        super().__init__(parent)
        self._socket = socket
        self._status = None
        self._downloads = None

    @pyqtSlot("QVariantMap")
    def status(self, state):
        self._status = _write(
            paths.STATUS,
            {"running": True, "socket": self._socket, **state},
            self._status,
        )

    @pyqtSlot("QVariantList")
    def downloads(self, items):
        self._downloads = _write(paths.DOWNLOADS, {"active": items}, self._downloads)

    def close(self):
        _write(paths.STATUS, {"running": False}, None)
        _write(paths.DOWNLOADS, {"active": []}, None)
