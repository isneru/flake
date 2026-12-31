import json
import re
import secrets
import urllib.parse
from pathlib import Path

from PyQt6 import sip
from PyQt6.QtCore import (
    QBuffer,
    QByteArray,
    QFileSystemWatcher,
    QIODevice,
    QMimeDatabase,
    QTimer,
    QUrl,
    pyqtProperty,
    pyqtSignal,
    pyqtSlot,
)
from PyQt6.QtNetwork import QNetworkAccessManager, QNetworkReply, QNetworkRequest
from PyQt6.QtWebEngineCore import QWebEngineUrlScheme, QWebEngineUrlSchemeHandler

from . import paths

_ROOT = paths.ROOT / "start"
_TEXT = {".html", ".js", ".css"}
_LIMIT = 8 * 1024 * 1024


def register():
    scheme = QWebEngineUrlScheme(b"start")
    scheme.setSyntax(QWebEngineUrlScheme.Syntax.Host)
    scheme.setFlags(
        QWebEngineUrlScheme.Flag.SecureScheme
        | QWebEngineUrlScheme.Flag.CorsEnabled
        | QWebEngineUrlScheme.Flag.FetchApiAllowed
    )
    QWebEngineUrlScheme.registerScheme(scheme)


class Start(QWebEngineUrlSchemeHandler):
    changed = pyqtSignal()

    def __init__(self, store, agenda, thumbs, pages, parent=None):
        super().__init__(parent)
        self._store = store
        self._agenda = agenda
        self._thumbs = thumbs
        self._pages = pages
        self._key = secrets.token_urlsafe(24)
        self._theme = {}
        self._closed = []
        self._net = QNetworkAccessManager(self)
        self._net.setTransferTimeout(15000)
        self._mime = QMimeDatabase()
        self._debounce = QTimer(self, singleShot=True, interval=120)
        self._debounce.timeout.connect(self._refresh)
        self._watch = QFileSystemWatcher(self)
        self._watch.directoryChanged.connect(self._debounce.start)
        self._watch.fileChanged.connect(self._debounce.start)
        self._rewatch()

    def _files(self):
        return [p for p in sorted(_ROOT.rglob("*")) if p.suffix in _TEXT]

    def _rewatch(self):
        want = {str(p) for p in self._files()}
        want |= {str(p) for p in (_ROOT, *_ROOT.rglob("*/")) if p.is_dir()}
        missing = want - set(self._watch.files()) - set(self._watch.directories())
        if missing:
            self._watch.addPaths(sorted(missing))

    def _refresh(self):
        self._rewatch()
        self.changed.emit()

    def _written(self):
        """Everything the user wrote in the start folder, as one text."""
        return "\n".join(p.read_text(errors="replace") for p in self._files())

    @pyqtProperty(str, constant=True)
    def index(self):
        return str(_ROOT / "index.html")

    @pyqtSlot(bool, result=str)
    def url(self, private):
        return f"start://page/?key={self._key}" + ("&private" if private else "")

    @pyqtSlot("QVariantMap")
    def setTheme(self, theme):
        if theme != self._theme:
            self._theme = theme
            self.changed.emit()

    @pyqtSlot("QVariantList")
    def setClosed(self, tabs):
        self._closed = tabs

    def _page(self):
        modules = {
            p.stem: p.read_text(errors="replace")
            for p in (_ROOT / "modules").glob("*.html")
        }
        theme = "".join(f"--{k}:{v};" for k, v in self._theme.items())
        listed = json.dumps(modules).replace("<", "\\u003c")
        return (
            "<!doctype html><meta charset='utf-8'>"
            f"<style>:root{{{theme}}}{(paths.JS / 'start.css').read_text()}</style>"
            f"<script>window.modules={listed};{(paths.JS / 'start.js').read_text()}</script>"
            + (_ROOT / "index.html").read_text(errors="replace")
        )

    def _data(self, name, count):
        if name == "deadlines":
            return self._agenda.deadlines
        if name == "sites":
            sites = self._store.topSites(count)
            return [{**s, "shot": bool(self._thumbs.find(s["url"]))} for s in sites]
        if name == "quickmarks":
            marks = self._store.quickmarks
            return [{"name": n, "url": marks[n]} for n in sorted(marks, key=str.lower)]
        if name == "bookmarks":
            return [{"title": t, "url": u} for u, t in self._store.bookmarks.items()]
        if name == "closed":
            return [{**t, "at": i} for i, t in enumerate(self._closed)][::-1]
        raise ValueError(f"There is no data called {name}")

    def _read(self, path):
        if path not in self._written():
            raise ValueError(f"Write {path} out in a module file to let it be read")
        file = Path(path).expanduser()
        if not file.is_absolute():
            file = _ROOT / file
        if file.stat().st_size > _LIMIT:
            raise ValueError(f"{path} is too large")
        return file.read_text(errors="replace")

    def _send(self, job, data, mime="application/json"):
        buf = QBuffer(job)
        buf.setData(QByteArray(data))
        buf.open(QIODevice.OpenModeFlag.ReadOnly)
        job.reply(QByteArray(mime.encode()), buf)

    def _answer(self, job, **value):
        self._send(job, json.dumps(value).encode())

    def _fetch(self, job, url, options):
        target = QUrl(url)
        if target.scheme() not in ("http", "https"):
            raise ValueError(f"{url} is not a web address")
        if not re.search(
            rf"//{re.escape(target.host())}(?![\w.-])", self._written(), re.IGNORECASE
        ):
            raise ValueError(
                f"Write {target.scheme()}://{target.host()} out in a module file to let it be reached"
            )
        request = QNetworkRequest(target)
        manual = QNetworkRequest.LoadControl.Manual
        request.setAttribute(
            QNetworkRequest.Attribute.CookieLoadControlAttribute, manual
        )
        request.setAttribute(
            QNetworkRequest.Attribute.CookieSaveControlAttribute, manual
        )
        request.setAttribute(
            QNetworkRequest.Attribute.RedirectPolicyAttribute,
            QNetworkRequest.RedirectPolicy.SameOriginRedirectPolicy,
        )
        request.setRawHeader(b"User-Agent", b"Mozilla/5.0")
        for name, value in (options.get("headers") or {}).items():
            request.setRawHeader(name.encode(), str(value).encode())
        reply = self._net.sendCustomRequest(
            request,
            options.get("method", "GET").upper().encode(),
            QByteArray((options.get("body") or "").encode()),
        )
        reply.setParent(self)

        def done():
            reply.deleteLater()
            if sip.isdeleted(job):
                return
            status = reply.attribute(QNetworkRequest.Attribute.HttpStatusCodeAttribute)
            text = bytes(reply.readAll()).decode(errors="replace")
            if status is None or 300 <= status < 400:
                self._answer(job, error=f"{target.host()}: {reply.errorString()}")
            elif reply.error() == QNetworkReply.NetworkError.NoError:
                self._answer(job, value=text)
            else:
                self._answer(job, error=f"{target.host()} answered {status}")

        reply.finished.connect(done)

    def _static(self, job, name):
        file = (_ROOT / name).resolve()
        if not file.is_relative_to(_ROOT.resolve()) or not file.is_file():
            job.fail(job.Error.UrlNotFound)
            return
        self._send(job, file.read_bytes(), self._mime.mimeTypeForFile(str(file)).name())

    def requestStarted(self, job):
        url = job.requestUrl()
        query = dict(
            urllib.parse.parse_qsl(
                url.query(QUrl.ComponentFormattingOption.FullyEncoded),
                keep_blank_values=True,
            )
        )
        path = url.path().lstrip("/")
        if path == "" and secrets.compare_digest(query.get("key", ""), self._key):
            self._send(job, self._page().encode(), "text/html")
            return
        if job.initiator().scheme() != "start":
            job.fail(job.Error.RequestDenied)
            return
        try:
            if path == "~data":
                count = int(query.get("count") or 8)
                self._answer(job, value=self._data(query["name"], count))
            elif path == "~file":
                self._answer(job, value=self._read(query["path"]))
            elif path == "~fetch":
                self._fetch(job, query["url"], json.loads(query["options"]))
            elif path == "~icon":
                self._pages.icon(job, query["url"])
            elif path == "~shot":
                file = Path(QUrl(self._thumbs.find(query["url"])).toLocalFile())
                self._send(job, file.read_bytes(), "image/jpeg")
            else:
                self._static(job, path)
        except (OSError, ValueError, KeyError) as error:
            text = error.strerror if isinstance(error, OSError) else str(error)
            shown = query.get("path") or query.get("url", "")
            self._answer(
                job, error=f"{shown}: {text}" if isinstance(error, OSError) else text
            )
