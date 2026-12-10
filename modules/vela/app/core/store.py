import json
import shutil
import sqlite3
import time

from PyQt6.QtCore import (
    QFileSystemWatcher,
    QObject,
    QTimer,
    pyqtProperty,
    pyqtSignal,
    pyqtSlot,
)

from . import paths

_SKIP = ("vela:", "about:", "data:", "view-source:", "chrome:", "devtools:")


def _like(word):
    return (
        "%" + word.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%"
    )


_CACHES = (
    "GPUCache",
    "DawnGraphiteCache",
    "DawnWebGPUCache",
    "Code Cache",
    "GrShaderCache",
    "Service Worker",
    "Shared Dictionary",
)


def import_qutebrowser_profile():
    """Copy qutebrowser's QtWebEngine storage once, so its sign-ins carry over."""
    target = paths.DATA / "webengine"
    source = paths.QUTE_DATA / "webengine"
    if target.exists() or not source.is_dir():
        return
    try:
        shutil.copytree(
            source, target, ignore=shutil.ignore_patterns(*_CACHES), symlinks=True
        )
    except (OSError, shutil.Error):
        shutil.rmtree(target, ignore_errors=True)
    light = paths.QUTE_DATA / "light-sites"
    if light.exists() and not (paths.DATA / "light-sites").exists():
        shutil.copy(light, paths.DATA / "light-sites")


def _read_pairs(path):
    pairs = {}
    try:
        lines = path.read_text().splitlines()
    except OSError:
        return pairs
    for line in lines:
        key, _, value = line.strip().partition(" ")
        if key:
            pairs[key] = value
    return pairs


def _write_pairs(path, pairs):
    path.write_text("".join(f"{k} {v}\n" for k, v in pairs.items()))


class Store(QObject):
    marksChanged = pyqtSignal()
    lightSitesChanged = pyqtSignal()

    def __init__(self, parent=None):
        super().__init__(parent)
        fresh = not (paths.DATA / "history.sqlite").exists()
        self._db = sqlite3.connect(paths.DATA / "history.sqlite")
        self._db.executescript(
            "CREATE TABLE IF NOT EXISTS history (url TEXT NOT NULL, title TEXT NOT NULL, atime INTEGER NOT NULL);"
            "CREATE TABLE IF NOT EXISTS completion (url TEXT PRIMARY KEY, title TEXT NOT NULL, atime INTEGER NOT NULL, visits INTEGER NOT NULL DEFAULT 1);"
            "CREATE INDEX IF NOT EXISTS completion_atime ON completion (atime);"
        )
        if fresh:
            self._import_qutebrowser()
        self._quickmarks = _read_pairs(paths.DATA / "quickmarks")
        self._bookmarks = _read_pairs(paths.DATA / "bookmarks")
        if fresh and not self._quickmarks:
            self._quickmarks = _read_pairs(paths.QUTE_CONFIG / "quickmarks")
            self._bookmarks = _read_pairs(paths.QUTE_CONFIG / "bookmarks" / "urls")
            self._save_marks()
        try:
            self._light = set((paths.DATA / "light-sites").read_text().split())
        except OSError:
            self._light = set()
        try:
            self._permissions = json.loads(
                (paths.DATA / "permissions.json").read_text()
            )
        except (OSError, ValueError):
            self._permissions = {}
        try:
            self._commands = (paths.DATA / "cmd-history").read_text().splitlines()
        except OSError:
            self._commands = []
        self._commit = QTimer(self, singleShot=True, interval=2000)
        self._commit.timeout.connect(self._db.commit)
        self._marks = [str(paths.DATA / "quickmarks"), str(paths.DATA / "bookmarks")]
        self._watcher = QFileSystemWatcher(self)
        self._watcher.addPaths(self._marks)
        self._watcher.fileChanged.connect(self._reread_marks)
        self._reread = QTimer(self, singleShot=True, interval=200)
        self._reread.timeout.connect(self._load_marks)

    def _reread_marks(self, _path):
        self._reread.start()

    def _load_marks(self):
        missing = [p for p in self._marks if p not in self._watcher.files()]
        if missing:
            self._watcher.addPaths(missing)
        quickmarks = _read_pairs(paths.DATA / "quickmarks")
        bookmarks = _read_pairs(paths.DATA / "bookmarks")
        if quickmarks == self._quickmarks and bookmarks == self._bookmarks:
            return
        self._quickmarks = quickmarks
        self._bookmarks = bookmarks
        self.marksChanged.emit()

    def _import_qutebrowser(self):
        source = paths.QUTE_DATA / "history.sqlite"
        if not source.exists():
            return
        try:
            qute = sqlite3.connect(f"file:{source}?mode=ro", uri=True)
            rows = qute.execute(
                "SELECT url, title, last_atime FROM CompletionHistory"
            ).fetchall()
            visits = qute.execute(
                "SELECT url, title, atime FROM History WHERE redirect = 0"
            ).fetchall()
            qute.close()
        except sqlite3.Error:
            return
        self._db.executemany(
            "INSERT OR IGNORE INTO completion (url, title, atime) VALUES (?, ?, ?)",
            rows,
        )
        self._db.executemany(
            "INSERT INTO history (url, title, atime) VALUES (?, ?, ?)", visits
        )
        self._db.commit()

    @pyqtSlot(str, str)
    def visit(self, url, title):
        if not url or url.startswith(_SKIP):
            return
        now = int(time.time())
        self._db.execute(
            "INSERT INTO history (url, title, atime) VALUES (?, ?, ?)",
            (url, title, now),
        )
        self._db.execute(
            "INSERT INTO completion (url, title, atime) VALUES (?, ?, ?) "
            "ON CONFLICT(url) DO UPDATE SET atime = excluded.atime, visits = visits + 1, "
            "title = CASE WHEN excluded.title != '' THEN excluded.title ELSE title END",
            (url, title, now),
        )
        self._commit.start()

    @pyqtSlot(str, str)
    def retitle(self, url, title):
        if not url or not title or url.startswith(_SKIP):
            return
        self._db.execute("UPDATE completion SET title = ? WHERE url = ?", (title, url))
        self._db.execute(
            "UPDATE history SET title = ? WHERE rowid = (SELECT max(rowid) FROM history WHERE url = ?)",
            (title, url),
        )
        self._commit.start()

    @pyqtSlot(str)
    def forget(self, url):
        self._db.execute("DELETE FROM completion WHERE url = ?", (url,))
        self._db.execute("DELETE FROM history WHERE url = ?", (url,))
        self._commit.start()

    def _match(self, words, limit, table="completion", order="atime DESC"):
        where = " AND ".join(
            "(url LIKE ? ESCAPE '\\' OR title LIKE ? ESCAPE '\\')" for _ in words
        )
        args = [p for w in words for p in (_like(w), _like(w))]
        sql = f"SELECT url, title, atime FROM {table}"
        if where:
            sql += f" WHERE {where}"
        sql += f" ORDER BY {order} LIMIT ?"
        return self._db.execute(sql, [*args, limit]).fetchall()

    @staticmethod
    def _hit(words, *fields):
        hay = " ".join(fields).lower()
        return all(w in hay for w in words)

    @pyqtSlot(str, int, result="QVariantList")
    def complete(self, text, limit):
        words = text.lower().split()
        groups = []
        marks = [
            {"key": name, "url": url, "title": name}
            for name, url in self._quickmarks.items()
            if self._hit(words, name, url)
        ]
        if marks:
            groups.append({"name": "quickmarks", "items": marks})
        books = [
            {"key": url, "url": url, "title": title}
            for url, title in self._bookmarks.items()
            if self._hit(words, url, title)
        ]
        if books:
            groups.append({"name": "bookmarks", "items": books})
        rows = self._match(words, limit)
        if rows:
            groups.append(
                {
                    "name": "history",
                    "items": [
                        {"key": url, "url": url, "title": title, "atime": atime}
                        for url, title, atime in rows
                    ],
                }
            )
        return groups

    @pyqtSlot(str, int, int, result="QVariantList")
    def history(self, text, offset, limit):
        words = text.lower().split()
        where = " AND ".join(
            "(url LIKE ? ESCAPE '\\' OR title LIKE ? ESCAPE '\\')" for _ in words
        )
        args = [p for w in words for p in (_like(w), _like(w))]
        sql = "SELECT url, title, atime FROM history"
        if where:
            sql += f" WHERE {where}"
        sql += " ORDER BY atime DESC LIMIT ? OFFSET ?"
        return [
            {"url": u, "title": t, "atime": a}
            for u, t, a in self._db.execute(sql, [*args, limit, offset]).fetchall()
        ]

    def _save_marks(self):
        _write_pairs(paths.DATA / "quickmarks", self._quickmarks)
        _write_pairs(paths.DATA / "bookmarks", self._bookmarks)
        self.marksChanged.emit()

    @pyqtProperty("QVariantMap", notify=marksChanged)
    def quickmarks(self):
        return self._quickmarks

    @pyqtProperty("QVariantMap", notify=marksChanged)
    def bookmarks(self):
        return self._bookmarks

    @pyqtSlot(str, str)
    def setQuickmark(self, name, url):
        self._quickmarks[name] = url
        self._save_marks()

    @pyqtSlot(str, result=bool)
    def dropQuickmark(self, name):
        if self._quickmarks.pop(name, None) is None:
            return False
        self._save_marks()
        return True

    @pyqtSlot(str, str, result=bool)
    def toggleBookmark(self, url, title):
        if url in self._bookmarks:
            del self._bookmarks[url]
            added = False
        else:
            self._bookmarks[url] = title
            added = True
        self._save_marks()
        return added

    @pyqtSlot(str, result=bool)
    def isLight(self, host):
        return host in self._light

    @pyqtProperty("QStringList", notify=lightSitesChanged)
    def lightSites(self):
        return sorted(self._light)

    @pyqtSlot(str, result=bool)
    def toggleLight(self, host):
        if host in self._light:
            self._light.discard(host)
        else:
            self._light.add(host)
        (paths.DATA / "light-sites").write_text(
            "".join(f"{h}\n" for h in sorted(self._light))
        )
        self.lightSitesChanged.emit()
        return host in self._light

    @pyqtSlot(str, str, result="QVariant")
    def permission(self, origin, feature):
        return self._permissions.get(origin, {}).get(feature)

    @pyqtSlot(str, str, bool)
    def remember(self, origin, feature, allowed):
        self._permissions.setdefault(origin, {})[feature] = allowed
        (paths.DATA / "permissions.json").write_text(
            json.dumps(self._permissions, indent=1)
        )

    @pyqtProperty("QStringList")
    def commandHistory(self):
        return self._commands

    @pyqtSlot(str)
    def pushCommand(self, line):
        if not line.strip():
            return
        if line in self._commands:
            self._commands.remove(line)
        self._commands.append(line)
        del self._commands[:-200]
        (paths.DATA / "cmd-history").write_text(
            "".join(f"{c}\n" for c in self._commands)
        )

    @pyqtSlot(result="QVariant")
    def loadSession(self):
        try:
            return json.loads((paths.DATA / "session.json").read_text())
        except (OSError, ValueError):
            return None

    @pyqtSlot(str)
    def saveSession(self, data):
        target = paths.DATA / "session.json"
        tmp = target.with_suffix(".tmp")
        tmp.write_text(data)
        tmp.replace(target)

    def close(self):
        self._db.commit()
        self._db.close()
