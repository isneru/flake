import json
import re
import threading
import time

import adblock
from PyQt6.QtCore import QObject, QTimer, QUrl, pyqtProperty, pyqtSignal, pyqtSlot
from PyQt6.QtNetwork import QNetworkAccessManager, QNetworkReply, QNetworkRequest
from PyQt6.QtWebEngineCore import (
    QWebEngineUrlRequestInfo,
    QWebEngineUrlRequestInterceptor,
)

from . import filters, paths

_UBO = "https://raw.githubusercontent.com/uBlockOrigin/uAssets/master/filters/"
LISTS = [
    (_UBO + "filters.txt", True),
    (_UBO + "badware.txt", True),
    (_UBO + "privacy.txt", True),
    (_UBO + "quick-fixes.txt", True),
    (_UBO + "unbreak.txt", True),
    (_UBO + "resource-abuse.txt", True),
    ("https://easylist.to/easylist/easylist.txt", False),
    ("https://easylist.to/easylist/easyprivacy.txt", False),
    (
        "https://pgl.yoyo.org/adservers/serverlist.php?hostformat=adblockplus&showintro=1&mimetype=plaintext",
        False,
    ),
]
_RELEASE = "https://api.github.com/repos/gorhill/uBlock/releases/latest"
_RESOURCES = (
    "https://api.github.com/repos/gorhill/uBlock/contents/src/js/resources?ref={}"
)
_STALE = 8 * 3600
_PARENT_IMPORT = re.compile(r"""from\s+['"](\.\./[^'"]+\.js)['"]""")

_T = QWebEngineUrlRequestInfo.ResourceType
_TYPES = {
    _T.ResourceTypeMainFrame: "main_frame",
    _T.ResourceTypeSubFrame: "sub_frame",
    _T.ResourceTypeStylesheet: "stylesheet",
    _T.ResourceTypeScript: "script",
    _T.ResourceTypeImage: "image",
    _T.ResourceTypeFontResource: "font",
    _T.ResourceTypeSubResource: "sub_frame",
    _T.ResourceTypeObject: "object",
    _T.ResourceTypeMedia: "media",
    _T.ResourceTypeFavicon: "image",
    _T.ResourceTypeXhr: "xhr",
    _T.ResourceTypePing: "ping",
    _T.ResourceTypeCspReport: "csp_report",
    _T.ResourceTypeWebSocket: "websocket",
}

_CHROME_HOSTS = re.compile(
    r"(^|\.)(microsoft\.com|cloud\.microsoft|sharepoint\.com|ui\.com)$"
)
_FIREFOX = "Mozilla/5.0 (X11; Linux x86_64; rv:149.0) Gecko/20100101 Firefox/149.0"


class Blocker(QObject):
    changed = pyqtSignal()
    message = pyqtSignal(str, str)
    _built = pyqtSignal(object, int)

    def __init__(self, parent=None):
        super().__init__(parent)
        self._engine = None
        self._cache = paths.DATA / "adblock.dat"
        self._net = QNetworkAccessManager(self)
        self._fetching = 0
        self._blocked = 0
        self._allowed = set()
        try:
            self._allowed = set((paths.DATA / "adblock-allow").read_text().split())
        except OSError:
            pass
        source = (
            self._cache
            if self._cache.exists()
            else paths.QUTE_DATA / "adblock-cache.dat"
        )
        if source.exists():
            engine = adblock.Engine(adblock.FilterSet())
            try:
                engine.deserialize_from_file(str(source))
                self._engine = engine
            except (adblock.DeserializationError, OSError, ValueError):
                self._engine = None
        self._built.connect(self._install)
        self._timer = QTimer(self, interval=3600 * 1000)
        self._timer.timeout.connect(self._refresh)
        self._timer.start()
        self._refresh()

    def _refresh(self):
        try:
            age = time.time() - min(
                p.stat().st_mtime for p in (self._cache, *paths.SCRIPTLETS.values())
            )
        except OSError:
            age = _STALE + 1
        if self._engine is None or age > _STALE:
            self.update(quiet=True)

    @pyqtProperty(bool, notify=changed)
    def ready(self):
        return self._engine is not None

    @pyqtProperty(int, notify=changed)
    def blocked(self):
        return self._blocked

    @pyqtSlot(str, result=bool)
    def isAllowed(self, host):
        return host in self._allowed

    @pyqtSlot(str, result=bool)
    def toggleHost(self, host):
        if host in self._allowed:
            self._allowed.discard(host)
        else:
            self._allowed.add(host)
        (paths.DATA / "adblock-allow").write_text(
            "".join(f"{h}\n" for h in sorted(self._allowed))
        )
        self.changed.emit()
        return host not in self._allowed

    @pyqtSlot()
    def update(self, quiet=False):
        if self._fetching:
            return
        self._quiet = quiet
        self._failed = False
        self._lists = {}
        self._sources = {}
        for url, trusted in LISTS:
            self._list(url, trusted)
        self._get(_RELEASE, self._release)
        if not quiet:
            self.message.emit("info", f"Adblock: fetching {len(LISTS)} lists")

    def _get(self, url, done):
        request = QNetworkRequest(QUrl(url))
        request.setAttribute(
            QNetworkRequest.Attribute.RedirectPolicyAttribute,
            QNetworkRequest.RedirectPolicy.NoLessSafeRedirectPolicy,
        )
        request.setRawHeader(b"User-Agent", b"vela")
        reply = self._net.get(request)
        self._fetching += 1
        reply.finished.connect(lambda: self._got(reply, done))

    def _got(self, reply, done):
        self._fetching -= 1
        if reply.error() == QNetworkReply.NetworkError.NoError:
            try:
                done(bytes(reply.readAll()).decode("utf-8", "replace"))
            except (KeyError, TypeError, ValueError):
                self._failed = True
        else:
            self._failed = True
        reply.deleteLater()
        if not self._fetching:
            self._build()

    def _list(self, url, trusted):
        if url in self._lists:
            return
        self._lists[url] = None

        def done(text):
            lines, includes = filters.preprocess(text)
            self._lists[url] = (lines, trusted)
            for name in includes:
                self._list(QUrl(url).resolved(QUrl(name)).toString(), trusted)

        self._get(url, done)

    def _release(self, text):
        self._get(_RESOURCES.format(json.loads(text)["tag_name"]), self._resources)

    def _resources(self, text):
        for item in json.loads(text):
            if item["name"].endswith(".js"):
                self._source(item["download_url"])

    def _source(self, url):
        name = QUrl(url).fileName()
        if name in self._sources:
            return
        self._sources[name] = ""

        def done(body):
            self._sources[name] = body
            for parent in _PARENT_IMPORT.findall(body):
                self._source(QUrl(url).resolved(QUrl(parent)).toString())

        self._get(url, done)

    def _build(self):
        if self._failed or not self._sources:
            if not self._quiet:
                self.message.emit("error", "Adblock: download failed, kept old filters")
            return
        lists = list(self._lists.values())
        sources = self._sources
        self._lists = {}
        self._sources = {}
        self._fetching = 1
        threading.Thread(
            target=self._compile, args=(lists, sources), daemon=True
        ).start()

    def _compile(self, lists, sources):
        try:
            filterset = adblock.FilterSet()
            for lines, _ in lists:
                filterset.add_filter_list("\n".join(lines))
            engine = adblock.Engine(filterset)
            code, registry = filters.library(sources)
            tables = filters.compile_tables(
                (
                    rule
                    for lines, trusted in lists
                    for rule in filters.scriptlet_rules(lines, trusted)
                ),
                registry,
            )
            for world, path in paths.SCRIPTLETS.items():
                tmp = path.with_suffix(".tmp")
                tmp.write_text(filters.bundle(code, tables[world]))
                tmp.replace(path)
            engine.serialize_to_file(str(self._cache))
        except (OSError, ValueError):
            engine = None
        self._built.emit(engine, len(lists))

    def _install(self, engine, count):
        self._fetching = 0
        if engine is None:
            if not self._quiet:
                self.message.emit("error", "Adblock: build failed, kept old filters")
            return
        self._engine = engine
        self.changed.emit()
        if not self._quiet:
            self.message.emit("info", f"Adblock: filters read from {count} lists")

    def blocks(self, info):
        if self._engine is None:
            return False
        first = info.firstPartyUrl()
        if not first.isValid() or first.scheme() not in ("http", "https"):
            return False
        if first.host() in self._allowed:
            return False
        result = self._engine.check_network_urls(
            info.requestUrl().toString(),
            first.toString(),
            _TYPES.get(info.resourceType(), "other"),
        )
        if not result.matched or (
            result.exception is not None and not result.important
        ):
            return False
        self._blocked += 1
        return True

    @pyqtSlot(str, result="QVariantMap")
    def cosmetic(self, url):
        if self._engine is None:
            return {}
        res = self._engine.url_cosmetic_resources(url)
        return {"hide": list(res.hide_selectors), "generic": not res.generichide}

    @pyqtSlot(str, "QStringList", "QStringList", result="QStringList")
    def hidden(self, url, classes, ids):
        if self._engine is None:
            return []
        exceptions = set(self._engine.url_cosmetic_resources(url).exceptions)
        return list(self._engine.hidden_class_id_selectors(classes, ids, exceptions))


class Interceptor(QWebEngineUrlRequestInterceptor):
    def __init__(self, blocker, chrome_ua):
        super().__init__()
        self._blocker = blocker
        self._chrome = chrome_ua

    def interceptRequest(self, info):
        host = info.requestUrl().host()
        if host == "accounts.google.com":
            info.setHttpHeader(b"User-Agent", _FIREFOX.encode())
        elif _CHROME_HOSTS.search(host):
            info.setHttpHeader(b"User-Agent", self._chrome.encode())
        elif host == "matchmaker.krunker.io":
            info.setHttpHeader(b"Accept-Language", b"")
        if self._blocker.blocks(info):
            info.block(True)
