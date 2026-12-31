import hashlib
import time

from PyQt6.QtCore import QObject, QUrl, pyqtSlot

from . import paths

_KEEP = 30 * 86400


class Thumbs(QObject):
    def __init__(self, parent=None):
        super().__init__(parent)
        self._dir = paths.CACHE / "thumbs"
        self._dir.mkdir(exist_ok=True)
        self._dir.chmod(0o700)
        for file in self._dir.iterdir():
            if time.time() - file.stat().st_mtime > _KEEP:
                file.unlink()

    def _file(self, url):
        name = hashlib.sha256(url.split("#")[0].encode()).hexdigest()
        return self._dir / f"{name[:32]}.jpg"

    @pyqtSlot(str, result=str)
    def path(self, url):
        return str(self._file(url))

    @pyqtSlot(str, result=str)
    def find(self, url):
        """The saved preview of a page as a file URL, or an empty string."""
        file = self._file(url)
        return QUrl.fromLocalFile(str(file)).toString() if file.exists() else ""

    @pyqtSlot(str)
    def forget(self, url):
        self._file(url).unlink(missing_ok=True)
