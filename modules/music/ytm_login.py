import os
import re
import subprocess
import sys
from pathlib import Path

from PyQt6.QtCore import QUrl
from PyQt6.QtWebEngineCore import (
    QWebEnginePage,
    QWebEngineProfile,
    QWebEngineUrlRequestInterceptor,
)
from PyQt6.QtWebEngineWidgets import QWebEngineView
from PyQt6.QtWidgets import QApplication

DATA = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
STORE = DATA / "ytm/webengine"
SIGNED = "__Secure-3PAPISID"
FIREFOX = "Mozilla/5.0 (X11; Linux x86_64; rv:149.0) Gecko/20100101 Firefox/149.0"
START = (
    "https://accounts.google.com/ServiceLogin"
    "?service=youtube&continue=https://music.youtube.com/"
)


class Agent(QWebEngineUrlRequestInterceptor):
    def interceptRequest(self, info):
        if info.requestUrl().host() == "accounts.google.com":
            info.setHttpHeader(b"User-Agent", FIREFOX.encode())


def main():
    app = QApplication(sys.argv)
    app.setApplicationName("ytm-login")
    app.setDesktopFileName("ytm-login")
    profile = QWebEngineProfile("ytm")
    profile.setPersistentStoragePath(str(STORE))
    profile.setPersistentCookiesPolicy(
        QWebEngineProfile.PersistentCookiesPolicy.ForcePersistentCookies
    )
    profile.setHttpUserAgent(re.sub(r" QtWebEngine/\S+", "", profile.httpUserAgent()))
    agent = Agent()
    profile.setUrlRequestInterceptor(agent)
    view = QWebEngineView()
    page = QWebEnginePage(profile, view)
    view.setPage(page)
    seen = set()

    def added(cookie):
        if cookie.domain().endswith("youtube.com"):
            seen.add(bytes(cookie.name()).decode())

    def loaded(ok):
        if ok and page.url().host() == "music.youtube.com" and SIGNED in seen:
            app.closeAllWindows()

    profile.cookieStore().cookieAdded.connect(added)
    view.loadFinished.connect(loaded)
    view.setWindowTitle("Sign in to YouTube Music")
    view.resize(520, 720)
    view.load(QUrl(START))
    view.show()
    code = app.exec()
    del view
    del profile
    subprocess.run(["systemctl", "--user", "restart", "ytm"], check=False)
    return code


if __name__ == "__main__":
    sys.exit(main())
