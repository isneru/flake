import datetime
import html
import json
import urllib.parse

from PyQt6.QtCore import QBuffer, QByteArray, QIODevice, pyqtSlot
from PyQt6.QtWebEngineCore import QWebEngineUrlScheme, QWebEngineUrlSchemeHandler

from . import paths

_STYLE = """
:root {{ color-scheme: {scheme}; }}
* {{ box-sizing: border-box; }}
body {{ margin: 0; background: {bg}; color: {fg}; font: {size}px "{sans}", sans-serif; }}
main {{ width: min(1000px, 92vw); margin: 48px auto; }}
h1 {{ font-weight: 500; font-size: 1.6em; margin: 0 0 24px; }}
h2 {{ color: {fgMuted}; font-weight: 500; font-size: 0.9em; margin: 28px 0 8px; text-transform: lowercase; }}
a {{ color: {fg}; text-decoration: none; }}
a:hover {{ color: {accent}; }}
input {{ width: 100%; padding: 10px 12px; background: {bgDim}; color: {fg}; border: 1px solid {border};
  font: inherit; outline: none; }}
input:focus {{ border-color: {accent}; }}
.row {{ display: grid; grid-template-columns: 4em 1fr; gap: 12px; padding: 5px 0; border-bottom: 1px solid {bgAlt}; }}
.row .t {{ color: {fgMuted}; font-family: "{mono}", monospace; font-size: 0.85em; padding-top: 2px; }}
.row .u {{ color: {fgMuted}; font-family: "{mono}", monospace; font-size: 0.8em; display: block;
  overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }}
.keys {{ display: grid; grid-template-columns: 9em 1fr; gap: 4px 16px; }}
.keys kbd {{ font-family: "{mono}", monospace; color: {accent}; }}
.keys code {{ font-family: "{mono}", monospace; color: {fgDim}; }}
article {{ max-width: 42em; margin: 0 auto; line-height: 1.65; font-size: 1.12em; }}
.reader {{ max-width: 42em; margin: 0 auto 32px; }}
.reader .site {{ color: {accent}; font-size: 0.9em; }}
.reader h1 {{ font-size: 2em; line-height: 1.2; margin: 8px 0; }}
.reader .by {{ color: {fgMuted}; font-size: 0.9em; }}
article img, article video, article figure {{ max-width: 100%; height: auto; }}
article a {{ color: {accent}; text-decoration: underline; text-underline-offset: 2px; }}
article pre, article code {{ font-family: "{mono}", monospace; font-size: 0.88em; background: {bgDim}; }}
article pre {{ padding: 12px; overflow-x: auto; border: 1px solid {border}; }}
article blockquote {{ margin: 0; padding-left: 16px; border-left: 3px solid {border}; color: {fgDim}; }}
article table {{ border-collapse: collapse; }}
article td, article th {{ border: 1px solid {border}; padding: 4px 8px; }}
"""

_DEFAULTS = {
    "bg": "#11121a",
    "bgDim": "#0d0e14",
    "bgAlt": "#1a1b26",
    "border": "#2a2b3a",
    "fg": "#c8ccd8",
    "fgDim": "#8a8fa0",
    "fgMuted": "#5a5f70",
    "accent": "#7fa8f5",
    "mono": "monospace",
    "sans": "Outfit",
    "size": "16",
    "scheme": "dark",
}


def register():
    scheme = QWebEngineUrlScheme(b"vela")
    scheme.setSyntax(QWebEngineUrlScheme.Syntax.Path)
    scheme.setFlags(
        QWebEngineUrlScheme.Flag.SecureScheme
        | QWebEngineUrlScheme.Flag.ContentSecurityPolicyIgnored
    )
    QWebEngineUrlScheme.registerScheme(scheme)


class Handler(QWebEngineUrlSchemeHandler):
    def __init__(self, palette, store, parent=None):
        super().__init__(parent)
        self._palette = palette
        self._store = store
        self._articles = {}
        self._next = 0

    def _page(self, title, body):
        colors = {**_DEFAULTS, **self._palette.colors}
        style = _STYLE.format(**colors)
        return (
            f"<!doctype html><html><head><meta charset='utf-8'><title>{html.escape(title)}</title>"
            f"<style>{style}</style></head><body><main>{body}</main></body></html>"
        )

    def _history(self, query):
        q = urllib.parse.parse_qs(query).get("q", [""])[0]
        rows = self._store.history(q, 0, 1000)
        parts = [
            "<h1>history</h1>",
            "<form><input name='q' autofocus placeholder='search history' value='"
            + html.escape(q, quote=True)
            + "'></form>",
        ]
        day = None
        for row in rows:
            when = datetime.datetime.fromtimestamp(
                row["atime"], tz=datetime.UTC
            ).astimezone()
            label = when.strftime("%A, %d %B %Y")
            if label != day:
                day = label
                parts.append(f"<h2>{label}</h2>")
            title = html.escape(row["title"] or row["url"])
            url = html.escape(row["url"], quote=True)
            parts.append(
                f"<div class='row'><span class='t'>{when:%H:%M}</span>"
                f"<a href='{url}'>{title}<span class='u'>{html.escape(row['url'])}</span></a></div>"
            )
        if not rows:
            parts.append("<h2>nothing found</h2>")
        return self._page("history", "".join(parts))

    def _bindings(self):
        try:
            table = json.loads((paths.ROOT / "bindings.json").read_text())
        except (OSError, ValueError):
            table = {}
        parts = ["<h1>key bindings</h1>"]
        for mode, binds in table.items():
            parts.append(f"<h2>{html.escape(mode)}</h2><div class='keys'>")
            for key, command in binds.items():
                shown = "Space" if key == " " else key
                parts.append(
                    f"<kbd>{html.escape(shown)}</kbd><code>{html.escape(command)}</code>"
                )
            parts.append("</div>")
        return self._page("key bindings", "".join(parts))

    @pyqtSlot("QVariantMap", result=str)
    def reader(self, article):
        self._next += 1
        self._articles[self._next] = article
        while len(self._articles) > 30:
            del self._articles[min(self._articles)]
        return f"vela://reader/{self._next}"

    def _reader(self, key):
        try:
            article = self._articles[int(key)]
        except (KeyError, ValueError):
            return self._page("reader", "<h1>this article is gone</h1>")
        head = (
            f"<header class='reader'><a class='site' href='{html.escape(article.get('url', ''), quote=True)}'>"
            f"{html.escape(article.get('site', ''))}</a>"
            f"<h1>{html.escape(article.get('title', ''))}</h1>"
            f"<div class='by'>{html.escape(article.get('byline', ''))}</div></header>"
        )
        return self._page(
            article.get("title", "reader"),
            head + f"<article>{article.get('content', '')}</article>",
        )

    def requestStarted(self, job):
        url = job.requestUrl()
        page = (url.host() + url.path()).strip("/")
        if page == "history":
            text = self._history(url.query())
        elif page == "bindings":
            text = self._bindings()
        elif page.startswith("reader/"):
            text = self._reader(page.split("/", 1)[1])
        else:
            job.fail(job.Error.UrlNotFound)
            return
        buf = QBuffer(job)
        buf.setData(QByteArray(text.encode()))
        buf.open(QIODevice.OpenModeFlag.ReadOnly)
        job.reply(QByteArray(b"text/html; charset=utf-8"), buf)
