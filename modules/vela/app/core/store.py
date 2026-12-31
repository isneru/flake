import json
import os
import re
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


_SCORE = "visits / (1 + max(:now - atime, 0) / 604800.0)"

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


def _read_json(path):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return {}


def _site(url):
    """The scheme, host and host without www of a web address, or None."""
    m = re.match(r"(https?)://((?:www\.)?([^/?#]+))", url, re.IGNORECASE)
    return (m[1], m[2], m[3].lower()) if m else None


def _read_light():
    try:
        return set((paths.DATA / "light-sites").read_text().split())
    except OSError:
        return set()


class Store(QObject):
    marksChanged = pyqtSignal()
    lightSitesChanged = pyqtSignal()
    zoomsChanged = pyqtSignal()
    permissionsChanged = pyqtSignal()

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
        if self._db.execute("PRAGMA user_version").fetchone()[0] < 1:
            self._count_visits()
        self._quickmarks = _read_pairs(paths.DATA / "quickmarks")
        self._bookmarks = _read_pairs(paths.DATA / "bookmarks")
        if fresh and not self._quickmarks:
            self._quickmarks = _read_pairs(paths.QUTE_CONFIG / "quickmarks")
            self._bookmarks = _read_pairs(paths.QUTE_CONFIG / "bookmarks" / "urls")
            self._save_marks()
        self._light = _read_light()
        self._permissions = _read_json(paths.DATA / "permissions.json")
        self._zooms = _read_json(paths.DATA / "zoom.json")
        try:
            self._commands = (paths.DATA / "cmd-history").read_text().splitlines()
        except OSError:
            self._commands = []
        self._commit = QTimer(self, singleShot=True, interval=2000)
        self._commit.timeout.connect(self._db.commit)
        self._marks = [
            str(paths.DATA / "quickmarks"),
            str(paths.DATA / "bookmarks"),
            str(paths.DATA / "light-sites"),
        ]
        self._watcher = QFileSystemWatcher(self)
        self._watcher.addPaths(self._marks)
        self._watcher.fileChanged.connect(self._reread_marks)
        self._reread = QTimer(self, singleShot=True, interval=200)
        self._reread.timeout.connect(self._load_marks)

    def _reread_marks(self, _path):
        self._reread.start()

    def _load_marks(self):
        missing = [
            p
            for p in self._marks
            if p not in self._watcher.files() and os.path.exists(p)
        ]
        if missing:
            self._watcher.addPaths(missing)
        light = _read_light()
        if light != self._light:
            self._light = light
            self.lightSitesChanged.emit()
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

    def _count_visits(self):
        self._db.execute(
            "UPDATE completion SET visits = max(visits, h.n) FROM "
            "(SELECT url, count(*) AS n FROM history GROUP BY url) AS h "
            "WHERE h.url = completion.url"
        )
        self._db.execute("PRAGMA user_version = 1")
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

    def _match(self, words, limit):
        where = " AND ".join(
            f"(url LIKE :w{i} ESCAPE '\\' OR title LIKE :w{i} ESCAPE '\\')"
            for i in range(len(words))
        )
        sql = "SELECT url, title FROM completion"
        if where:
            sql += f" WHERE {where}"
        sql += f" ORDER BY {_SCORE} DESC, atime DESC LIMIT :limit"
        args = {f"w{i}": _like(w) for i, w in enumerate(words)}
        args |= {"now": int(time.time()), "limit": limit}
        return self._db.execute(sql, args).fetchall()

    @pyqtSlot(int, result="QVariantList")
    def topSites(self, limit):
        """The sites visited most and most recently, one row per host."""
        rows = self._db.execute(
            f"SELECT url, {_SCORE} AS score FROM completion "
            "WHERE url LIKE 'http%' ORDER BY score DESC LIMIT 600",
            {"now": int(time.time())},
        ).fetchall()
        return self._sites(rows)[:limit]

    @staticmethod
    def _sites(rows):
        """Rows of url and score added up per site, best first."""
        scores = {}
        for url, score in rows:
            site = _site(url)
            if site:
                scores[site] = scores.get(site, 0) + score
        sites = {}
        for scheme, host, name in sorted(scores, key=scores.get, reverse=True):
            sites.setdefault(name, {"url": f"{scheme}://{host}/", "host": name})
        return list(sites.values())

    @pyqtSlot(str, result="QVariantMap")
    def siteFor(self, text):
        """The most used site whose address starts with the text, or nothing."""
        text = text.lower().removeprefix("www.")
        if not text:
            return {}
        rows = self._db.execute(
            f"SELECT url, {_SCORE} FROM completion WHERE url LIKE :a ESCAPE '\\' "
            "OR url LIKE :b ESCAPE '\\'",
            {
                "now": int(time.time()),
                "a": f"http%://{_like(text)[1:]}",
                "b": f"http%://www.{_like(text)[1:]}",
            },
        ).fetchall()
        return next((s for s in self._sites(rows) if s["host"].startswith(text)), {})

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
                        {"key": url, "url": url, "title": title} for url, title in rows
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

    @pyqtProperty("QVariantMap", notify=zoomsChanged)
    def zooms(self):
        return self._zooms

    @pyqtSlot(str, float)
    def setZoom(self, site, zoom):
        if not site or self._zooms.get(site, 1) == zoom:
            return
        self._zooms[site] = zoom
        if zoom == 1:
            del self._zooms[site]
        (paths.DATA / "zoom.json").write_text(json.dumps(self._zooms, indent=1))
        self.zoomsChanged.emit()

    @pyqtProperty("QVariantMap", notify=permissionsChanged)
    def permissions(self):
        return self._permissions

    @pyqtSlot(str, str, result="QVariant")
    def permission(self, origin, feature):
        return self._permissions.get(origin, {}).get(feature)

    @pyqtSlot(str, str, "QVariant")
    def remember(self, origin, feature, allowed):
        """Keep an answer for this site, or forget it when allowed is None."""
        site = self._permissions.setdefault(origin, {})
        site.pop(feature, None)
        if allowed is not None:
            site[feature] = allowed
        if not site:
            del self._permissions[origin]
        (paths.DATA / "permissions.json").write_text(
            json.dumps(self._permissions, indent=1)
        )
        self.permissionsChanged.emit()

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
