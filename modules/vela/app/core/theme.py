import json

from PyQt6.QtCore import QFileSystemWatcher, QObject, pyqtProperty, pyqtSignal

from . import paths


class Palette(QObject):
    changed = pyqtSignal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._colors = {}
        self._solid = False
        self._watch = QFileSystemWatcher(self)
        self._watch.directoryChanged.connect(self._load)
        self._watch.fileChanged.connect(self._load)
        self._load()

    def _rewatch(self):
        for path in (paths.THEME, paths.LOOK):
            for target in (path.parent, path):
                if target.exists() and str(target) not in (
                    self._watch.files() + self._watch.directories()
                ):
                    self._watch.addPath(str(target))

    def _load(self, *_):
        self._rewatch()
        try:
            colors = json.loads(paths.THEME.read_text())
        except (OSError, ValueError):
            colors = self._colors
        try:
            solid = paths.LOOK.read_text().strip() == "solid"
        except OSError:
            solid = self._solid
        if colors != self._colors or solid != self._solid:
            self._colors = colors
            self._solid = solid
            self.changed.emit()

    @pyqtProperty("QVariantMap", notify=changed)
    def colors(self):
        return self._colors

    @pyqtProperty(bool, notify=changed)
    def solid(self):
        return self._solid
