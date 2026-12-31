import json
import os
import re
import signal
import sys
import traceback

from PyQt6.QtCore import QObject, QTimer, QUrl, pyqtProperty, pyqtSignal, pyqtSlot
from PyQt6.QtGui import QGuiApplication, QIcon
from PyQt6.QtQml import QQmlApplicationEngine, qmlRegisterSingletonInstance
from PyQt6.QtQuick import QQuickWindow
from PyQt6.QtWebEngineQuick import QQuickWebEngineProfile, QtWebEngineQuick

from . import ipc, paths, schemes, start
from .agenda import Agenda
from .blocker import Blocker, Interceptor
from .bridge import Bridge
from .claude import Claude
from .keys import Keys
from .scripts import Scripts
from .store import Store, import_qutebrowser_profile
from .system import System
from .theme import Palette
from .thumbs import Thumbs

_P = QQuickWebEngineProfile


def _bindings():
    try:
        return json.loads((paths.ROOT / "bindings.json").read_text())
    except (OSError, ValueError):
        return {}


class Core(QObject):
    argsReceived = pyqtSignal("QStringList")
    bindingsChanged = pyqtSignal()

    def __init__(self, profile, private, args, parent=None):
        super().__init__(parent)
        self._profile = profile
        self._private = private
        self._args = args
        self._bindings = _bindings()

    @pyqtProperty(QObject, constant=True)
    def profile(self):
        return self._profile

    @pyqtProperty(QObject, constant=True)
    def privateProfile(self):
        return self._private

    @pyqtProperty("QStringList", constant=True)
    def startArgs(self):
        return self._args

    @pyqtProperty("QVariantMap", notify=bindingsChanged)
    def bindings(self):
        return self._bindings

    @pyqtSlot()
    def reloadBindings(self):
        self._bindings = _bindings()
        self.bindingsChanged.emit()

    @pyqtProperty(str, constant=True)
    def version(self):
        return QQuickWebEngineProfile.defaultProfile().httpUserAgent()

    @pyqtSlot(QObject, QObject)
    def adopt(self, child, owner):
        child.setParent(owner)

    @pyqtSlot()
    def quit(self):
        QGuiApplication.quit()


def _profile(storage, interceptor, handlers, private=False):
    if private:
        profile = QQuickWebEngineProfile()
        profile.setOffTheRecord(True)
    else:
        profile = QQuickWebEngineProfile(storage)
        profile.setPersistentStoragePath(str(paths.DATA / "webengine"))
        profile.setCachePath(str(paths.CACHE))
        profile.setPersistentCookiesPolicy(
            _P.PersistentCookiesPolicy.AllowPersistentCookies
        )
    profile.setPersistentPermissionsPolicy(_P.PersistentPermissionsPolicy.AskEveryTime)
    profile.setHttpUserAgent(re.sub(r" QtWebEngine/\S+", "", profile.httpUserAgent()))
    hints = profile.clientHints()
    hints.setFullVersionList(
        {**hints.fullVersionList(), "Google Chrome": hints.fullVersion()}
    )
    profile.setHttpAcceptLanguage("en-US,en;q=0.9")
    profile.setUrlRequestInterceptor(interceptor)
    for scheme, handler in handlers.items():
        profile.installUrlSchemeHandler(scheme, handler)
    return profile


def _report(kind, value, tb):
    traceback.print_exception(kind, value, tb, file=sys.stderr)


def _local(arg):
    if arg.startswith(":") or not os.path.exists(arg):
        return arg
    return QUrl.fromLocalFile(os.path.abspath(arg)).toString()


def build(argv):
    sys.excepthook = _report
    paths.ensure()
    args = [_local(a) for a in argv[1:]]
    if ipc.forward(args or [":open -w"]):
        return None
    schemes.register()
    start.register()
    flags = os.environ.get("QTWEBENGINE_CHROMIUM_FLAGS", "")
    flags += " --enable-features=FluentOverlayScrollbar,WebRTCPipeWireCapturer"
    flags += " --disable-features=DocumentPictureInPictureAPI"
    widevine = os.environ.get("VELA_WIDEVINE")
    if widevine:
        flags += f" --widevine-path={widevine}"
    os.environ["QTWEBENGINE_CHROMIUM_FLAGS"] = flags.strip()
    QtWebEngineQuick.initialize()
    QQuickWindow.setDefaultAlphaBuffer(True)
    app = QGuiApplication([argv[0]])
    app.setApplicationName("vela")
    app.setDesktopFileName("vela")
    app.setWindowIcon(QIcon.fromTheme("vela"))
    app.setQuitOnLastWindowClosed(False)

    import_qutebrowser_profile()
    palette = Palette(app)
    store = Store(app)
    blocker = Blocker(app)
    system = System(app)
    keys = Keys(app)
    server = ipc.Ipc(app)
    bridge = Bridge(ipc.SOCKET, app)
    claude = Claude(app)
    scripts = Scripts(app)
    agenda = Agenda(app)
    thumbs = Thumbs(app)
    blocker.changed.connect(scripts.reload)
    handler = schemes.Handler(palette, store, app)
    starter = start.Start(store, agenda, thumbs, handler, app)

    interceptor = Interceptor(blocker)
    handlers = {b"vela": handler, b"start": starter}
    profile = _profile("default", interceptor, handlers)
    private = _profile("", interceptor, handlers, private=True)

    core = Core(profile, private, args, app)
    server.received.connect(core.argsReceived)

    for name, obj in (
        ("Core", core),
        ("Palette", palette),
        ("Store", store),
        ("Blocker", blocker),
        ("Sys", system),
        ("Input", keys),
        ("Bridge", bridge),
        ("Claude", claude),
        ("Scripts", scripts),
        ("Pages", handler),
        ("Agenda", agenda),
        ("Thumbs", thumbs),
        ("Start", starter),
    ):
        qmlRegisterSingletonInstance("Vela.Core", 1, 0, name, obj)

    engine = QQmlApplicationEngine()
    engine.warnings.connect(lambda ws: [print(w.toString(), flush=True) for w in ws])
    handler.engine = engine
    engine.load(QUrl.fromLocalFile(str(paths.QML / "Main.qml")))

    def shutdown():
        bridge.close()
        claude.close()
        server.close()
        store.close()

    app.aboutToQuit.connect(shutdown)
    signal.signal(signal.SIGINT, lambda *_: app.quit())
    signal.signal(signal.SIGTERM, lambda *_: app.quit())
    tick = QTimer(app, interval=500)
    tick.timeout.connect(lambda: None)
    tick.start()
    app._vela = (engine, interceptor, handler, tick)
    return app


def main(argv):
    app = build(argv)
    if app is None:
        return 0
    return app.exec()
