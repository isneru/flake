import json
import re

from PyQt6.QtCore import (
    QFileSystemWatcher,
    QObject,
    QTimer,
    pyqtProperty,
    pyqtSignal,
    pyqtSlot,
)

from . import paths

_HEADER = re.compile(r"//\s*==UserScript==.*?//\s*==/UserScript==[^\n]*\n?", re.DOTALL)
_PRELUDE = """var unsafeWindow = window;
var GM_info = { script: { name: %s }, scriptHandler: "vela" };
function GM_addStyle(css) {
  const style = document.createElement("style");
  style.textContent = css;
  (document.head || document.documentElement).appendChild(style);
  return style;
}
"""


class Scripts(QObject):
    changed = pyqtSignal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._scripts = []
        self._watch = QFileSystemWatcher(self)
        self._debounce = QTimer(self, singleShot=True, interval=200)
        self._debounce.timeout.connect(self.reload)
        self._watch.directoryChanged.connect(self._debounce.start)
        self._watch.fileChanged.connect(self._debounce.start)
        self.reload()

    @pyqtSlot()
    def reload(self):
        found = []
        for path in sorted((paths.JS / "quirks").glob("*.js")):
            found.append({"name": f"quirk:{path.stem}", "source": path.read_text()})
        found.extend(self._scriptlets())
        for path in sorted(paths.GREASEMONKEY.glob("*.js")):
            try:
                text = path.read_text()
            except OSError:
                continue
            header = _HEADER.search(text)
            if header is None:
                continue
            name = re.search(r"@name\s+(.+)", header.group(0))
            label = name.group(1).strip() if name else path.stem
            body = (
                text[: header.end()]
                + _PRELUDE % json.dumps(label)
                + text[header.end() :]
            )
            found.append({"name": f"gm:{path.name}", "source": body})
        watched = [str(paths.GREASEMONKEY)] + [
            str(p) for p in paths.GREASEMONKEY.glob("*.js")
        ]
        stale = [
            p
            for p in self._watch.files() + self._watch.directories()
            if p not in watched
        ]
        if stale:
            self._watch.removePaths(stale)
        fresh = [
            p
            for p in watched
            if p not in self._watch.files() + self._watch.directories()
        ]
        if fresh:
            self._watch.addPaths(fresh)
        if found != self._scripts:
            self._scripts = found
            self.changed.emit()

    def _scriptlets(self):
        try:
            allowed = (paths.DATA / "adblock-allow").read_text().split()
        except OSError:
            allowed = []
        header = (
            "// ==UserScript==\n// @name vela adblock scriptlets\n// @match *://*/*\n"
            + "".join(f"// @exclude *://{host}/*\n" for host in allowed)
            + "// @run-at document-start\n// ==/UserScript==\n"
        )
        found = []
        for world, path in paths.SCRIPTLETS.items():
            try:
                body = path.read_text()
            except OSError:
                continue
            if body:
                found.append(
                    {
                        "name": f"adblock:{world.lower()}",
                        "source": header + body,
                        "world": world,
                        "subframes": True,
                    }
                )
        return found

    @pyqtProperty("QVariantList", notify=changed)
    def list(self):
        return self._scripts
