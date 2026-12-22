import asyncio
import base64
import json
import os
import re
import shutil
import socket
import subprocess

from mcp.server.mcpserver import Image, MCPServer

RUNTIME = os.path.join(
    os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"), "vela"
)
IPC = os.path.join(RUNTIME, "ipc")
SOCKET = os.path.join(RUNTIME, "claude")
INTERACTIVE = {
    "button",
    "checkbox",
    "combobox",
    "link",
    "listbox",
    "menuitem",
    "menuitemcheckbox",
    "menuitemradio",
    "option",
    "radio",
    "searchbox",
    "slider",
    "spinbutton",
    "switch",
    "tab",
    "textbox",
    "treeitem",
}
SKIP_ROLES = {"none", "generic", "InlineTextBox", "LineBreak", "StaticText", "ignored"}
KEYS = {
    "enter": ("Enter", 13, "\r"),
    "return": ("Enter", 13, "\r"),
    "tab": ("Tab", 9, ""),
    "escape": ("Escape", 27, ""),
    "esc": ("Escape", 27, ""),
    "backspace": ("Backspace", 8, ""),
    "delete": ("Delete", 46, ""),
    "space": (" ", 32, " "),
    "arrowleft": ("ArrowLeft", 37, ""),
    "left": ("ArrowLeft", 37, ""),
    "arrowup": ("ArrowUp", 38, ""),
    "up": ("ArrowUp", 38, ""),
    "arrowright": ("ArrowRight", 39, ""),
    "right": ("ArrowRight", 39, ""),
    "arrowdown": ("ArrowDown", 40, ""),
    "down": ("ArrowDown", 40, ""),
    "home": ("Home", 36, ""),
    "end": ("End", 35, ""),
    "pageup": ("PageUp", 33, ""),
    "pagedown": ("PageDown", 34, ""),
}
MODIFIERS = {
    "alt": 1,
    "ctrl": 2,
    "control": 2,
    "meta": 4,
    "super": 4,
    "cmd": 4,
    "shift": 8,
}


def _vela_running():
    try:
        with socket.socket(socket.AF_UNIX) as s:
            s.connect(IPC)
        return True
    except OSError:
        return False


def _launch():
    subprocess.run(
        [
            "systemd-run",
            "--user",
            "--quiet",
            "--collect",
            shutil.which("vela") or "vela",
        ],
        env={**os.environ, "XDG_RUNTIME_DIR": os.path.dirname(RUNTIME)},
        stdin=subprocess.DEVNULL,
        capture_output=True,
        check=True,
    )


class Vela:
    def __init__(self):
        self.reader = self.writer = None
        self.ids = 0
        self.pending = {}

    async def _open(self):
        return await asyncio.open_unix_connection(SOCKET, limit=1 << 27)

    async def connect(self):
        if self.writer is not None:
            return
        try:
            self.reader, self.writer = await self._open()
        except OSError:
            if _vela_running():
                raise RuntimeError(
                    "Vela is running without Claude support (it was started before that was"
                    " installed). Ask the user to quit and reopen Vela."
                ) from None
            await asyncio.to_thread(_launch)
            for _ in range(60):
                await asyncio.sleep(0.5)
                try:
                    self.reader, self.writer = await self._open()
                    break
                except OSError:
                    pass
            else:
                raise RuntimeError(
                    "started Vela, but it did not come up within 30 s"
                ) from None
        asyncio.get_running_loop().create_task(self._read())

    async def _read(self):
        try:
            while line := await self.reader.readline():
                msg = json.loads(line)
                fut = self.pending.pop(msg.get("id"), None)
                if fut and not fut.done():
                    fut.set_result(msg)
        finally:
            self.reader = self.writer = None
            for fut in self.pending.values():
                if not fut.done():
                    fut.set_exception(RuntimeError("lost the connection to Vela"))
            self.pending.clear()

    async def request(self, op, **fields):
        await self.connect()
        self.ids += 1
        rid = self.ids
        fut = asyncio.get_running_loop().create_future()
        self.pending[rid] = fut
        self.writer.write((json.dumps({"id": rid, "op": op, **fields}) + "\n").encode())
        await self.writer.drain()
        try:
            reply = await asyncio.wait_for(fut, 45)
        except TimeoutError:
            self.pending.pop(rid, None)
            raise RuntimeError(f"Vela did not answer {op}") from None
        if "error" in reply:
            raise RuntimeError(reply["error"])
        return reply["result"]

    async def page(self, tab, method, **params):
        return await self.request("cdp", tab=tab, method=method, params=params)

    async def eval(self, tab, expression):
        r = await self.page(
            tab,
            "Runtime.evaluate",
            expression=expression,
            returnByValue=True,
            awaitPromise=True,
            replMode=True,
        )
        if "exceptionDetails" in r:
            d = r["exceptionDetails"]
            raise RuntimeError(d.get("exception", {}).get("description", d.get("text")))
        return r["result"].get("value")


vela = Vela()
mcp = MCPServer("vela")


def _url(url):
    if url and not re.match(r"^[a-z][a-z0-9+.-]*:", url):
        return "https://" + url
    return url


async def _wait_loaded(tab, timeout=15):
    try:
        async with asyncio.timeout(timeout):
            while True:
                try:
                    if await vela.eval(tab, "document.readyState") == "complete":
                        return
                except RuntimeError:
                    pass
                await asyncio.sleep(0.25)
    except TimeoutError:
        pass


async def _ax_nodes(tab):
    await vela.page(tab, "Accessibility.enable")
    return (await vela.page(tab, "Accessibility.getFullAXTree"))["nodes"]


def _describe(node):
    role = node.get("role", {}).get("value", "")
    name = node.get("name", {}).get("value", "")
    line = f"{role} {json.dumps(name)}" if name else role
    for prop in node.get("properties", []):
        if prop["name"] in ("checked", "expanded", "selected", "disabled", "focused"):
            line += f" {prop['name']}={prop['value'].get('value')}"
    value = node.get("value", {}).get("value")
    if value not in (None, ""):
        line += f" value={json.dumps(str(value)[:200])}"
    if "backendDOMNodeId" in node:
        line += f" [ref={node['backendDOMNodeId']}]"
    return line


async def _point(tab, coordinate, ref):
    if ref is not None:
        await vela.page(tab, "DOM.scrollIntoViewIfNeeded", backendNodeId=ref)
        quads = (await vela.page(tab, "DOM.getContentQuads", backendNodeId=ref))[
            "quads"
        ]
        if not quads:
            raise RuntimeError(f"ref {ref} has no visible box")
        q = quads[0]
        return sum(q[0::2]) / 4, sum(q[1::2]) / 4
    if coordinate is None:
        raise RuntimeError("give a coordinate [x, y] or a ref")
    return coordinate[0], coordinate[1]


async def _mouse(tab, x, y, kind, button="left", clicks=1, modifiers=0):
    await vela.page(
        tab,
        "Input.dispatchMouseEvent",
        type="mouseMoved",
        x=x,
        y=y,
        modifiers=modifiers,
    )
    if kind == "hover":
        return
    for n in range(1, clicks + 1):
        for t in ("mousePressed", "mouseReleased"):
            await vela.page(
                tab,
                "Input.dispatchMouseEvent",
                type=t,
                x=x,
                y=y,
                button=button,
                clickCount=n,
                modifiers=modifiers,
            )


async def _key(tab, combo):
    parts = combo.split("+")
    mods = sum(MODIFIERS.get(p.lower(), 0) for p in parts[:-1])
    name = parts[-1]
    key, code, text = KEYS.get(
        name.lower(),
        (
            name,
            ord(name.upper()) if len(name) == 1 else 0,
            name if len(name) == 1 else "",
        ),
    )
    if mods & ~8:
        text = ""
    base = {"key": key, "windowsVirtualKeyCode": code, "modifiers": mods}
    await vela.page(
        tab,
        "Input.dispatchKeyEvent",
        type="keyDown" if text else "rawKeyDown",
        text=text,
        **base,
    )
    await vela.page(tab, "Input.dispatchKeyEvent", type="keyUp", **base)


async def _screenshot(tab):
    m = await vela.page(tab, "Page.getLayoutMetrics")
    vp = m["cssVisualViewport"]
    dpr = await vela.eval(tab, "window.devicePixelRatio") or 1
    shot = await vela.page(
        tab,
        "Page.captureScreenshot",
        format="jpeg",
        quality=80,
        clip={
            "x": vp["pageX"],
            "y": vp["pageY"],
            "width": vp["clientWidth"],
            "height": vp["clientHeight"],
            "scale": 1 / dpr,
        },
    )
    return Image(data=base64.b64decode(shot["data"]), format="jpeg")


@mcp.tool()
async def tabs_context() -> str:
    """List the tabs in Vela's 'claude' tab group (the only ones Claude may use):
    tabId, title, url, and whether the user is looking at it."""
    return json.dumps(await vela.request("tabs"), indent=1)


@mcp.tool()
async def tabs_create(url: str = "about:blank") -> str:
    """Open a background tab in Vela's 'claude' group (it does not steal focus) and return its tabId."""
    tab = (await vela.request("open", url=_url(url)))["tabId"]
    await _wait_loaded(tab)
    return json.dumps({"tabId": tab, "url": await vela.eval(tab, "location.href")})


@mcp.tool()
async def tabs_close(tabId: str) -> str:
    """Close a tab in the 'claude' group."""
    await vela.request("close", tab=tabId)
    return "closed"


@mcp.tool()
async def navigate(tabId: str, url: str) -> str:
    """Load a url in a tab, or go "back" / "forward" in its history. Waits for the page to load."""
    if url in ("back", "forward"):
        await vela.eval(tabId, f"history.{url}()")
        await asyncio.sleep(0.5)
    else:
        r = await vela.page(tabId, "Page.navigate", url=_url(url))
        if r.get("errorText"):
            raise RuntimeError(r["errorText"])
    await _wait_loaded(tabId)
    return json.dumps(
        await vela.eval(tabId, "({title: document.title, url: location.href})")
    )


@mcp.tool(
    description='Act on a tab with mouse and keyboard, or look at it. action: screenshot, left_click, right_click, double_click, triple_click, hover, type (text), key (text: a key or combo such as "Enter", "ctrl+a", "shift+Tab"; several separated by spaces), scroll (scroll_direction up/down/left/right, scroll_amount in notches), wait (duration seconds). Coordinates are CSS pixels of the screenshot; a ref from read_page/find can replace them.'
)
async def computer(
    tabId: str,
    action: str,
    coordinate: list[float] | None = None,
    ref: int | None = None,
    text: str | None = None,
    scroll_direction: str = "down",
    scroll_amount: int = 3,
    duration: float = 1,
):
    if action == "screenshot":
        return await _screenshot(tabId)
    if action == "wait":
        await asyncio.sleep(min(duration, 30))
        return "waited"
    if action == "type":
        await vela.page(tabId, "Input.insertText", text=text or "")
        return "typed"
    if action == "key":
        for combo in (text or "").split():
            await _key(tabId, combo)
        return "pressed"
    if action == "scroll":
        if coordinate is None and ref is None:
            vp = (await vela.page(tabId, "Page.getLayoutMetrics"))["cssVisualViewport"]
            coordinate = [vp["clientWidth"] / 2, vp["clientHeight"] / 2]
        x, y = await _point(tabId, coordinate, ref)
        step = 100 * scroll_amount
        dx = {"left": -step, "right": step}.get(scroll_direction, 0)
        dy = {"up": -step, "down": step}.get(scroll_direction, 0)
        await vela.page(
            tabId,
            "Input.dispatchMouseEvent",
            type="mouseWheel",
            x=x,
            y=y,
            deltaX=dx,
            deltaY=dy,
        )
        await asyncio.sleep(0.3)
        return "scrolled"
    clicks = {
        "left_click": 1,
        "right_click": 1,
        "double_click": 2,
        "triple_click": 3,
        "hover": 0,
    }
    if action not in clicks:
        raise RuntimeError(f"unknown action {action}")
    x, y = await _point(tabId, coordinate, ref)
    await _mouse(
        tabId,
        x,
        y,
        "hover" if action == "hover" else "click",
        button="right" if action == "right_click" else "left",
        clicks=clicks[action],
    )
    return f"{action} at ({round(x)}, {round(y)})"


@mcp.tool()
async def read_page(tabId: str, filter: str = "all", max_chars: int = 40000) -> str:
    """Accessibility tree of a tab, one node per line with [ref=N] to click or fill by ref.
    filter="interactive" lists only controls (buttons, links, fields...)."""
    nodes = await _ax_nodes(tabId)
    if filter == "interactive":
        lines = [
            _describe(n)
            for n in nodes
            if not n.get("ignored") and n.get("role", {}).get("value") in INTERACTIVE
        ]
    else:
        by_id = {n["nodeId"]: n for n in nodes}
        lines = []

        def walk(node, depth):
            role = node.get("role", {}).get("value", "")
            shown = not node.get("ignored") and not (
                role in SKIP_ROLES and not node.get("name", {}).get("value")
            )
            if role == "StaticText" and node.get("name", {}).get("value"):
                shown = True
            if shown:
                lines.append("  " * depth + _describe(node))
            for child in node.get("childIds", []):
                if child in by_id:
                    walk(by_id[child], depth + 1 if shown else depth)

        roots = [n for n in nodes if "parentId" not in n]
        for root in roots:
            walk(root, 0)
    out = "\n".join(lines)
    if len(out) > max_chars:
        out = (
            out[:max_chars]
            + f"\n… truncated at {max_chars} characters; use filter='interactive' or find"
        )
    return out


@mcp.tool()
async def find(tabId: str, query: str) -> str:
    """Find elements whose accessible name, role or value contains query (case-insensitive); returns refs."""
    q = query.lower()
    hits = [
        _describe(n)
        for n in await _ax_nodes(tabId)
        if not n.get("ignored")
        and n.get("role", {}).get("value") not in ("StaticText", "InlineTextBox")
        and q in _describe(n).lower()
    ]
    return "\n".join(hits[:50]) or "no match"


@mcp.tool()
async def get_page_text(tabId: str, max_chars: int = 60000) -> str:
    """The visible text of a tab (title, url, then document.body.innerText)."""
    r = await vela.eval(
        tabId,
        "({t: document.title, u: location.href, b: document.body ? document.body.innerText : ''})",
    )
    text = f"{r['t']}\n{r['u']}\n\n{r['b']}"
    return text[:max_chars] + ("\n… truncated" if len(text) > max_chars else "")


@mcp.tool()
async def form_input(tabId: str, ref: int, value: str) -> str:
    """Set a field by ref: text inputs and textareas get the value, selects pick the option by value or label,
    checkboxes and radios take "true"/"false". Fires input and change events."""
    obj = (await vela.page(tabId, "DOM.resolveNode", backendNodeId=ref))["object"][
        "objectId"
    ]
    r = await vela.page(
        tabId,
        "Runtime.callFunctionOn",
        objectId=obj,
        arguments=[{"value": value}],
        returnByValue=True,
        functionDeclaration="""function (v) {
            if (this.tagName === 'SELECT') {
                const o = [...this.options].find(o => o.value === v || o.label.trim() === v);
                if (!o) throw new Error('no option ' + v);
                this.value = o.value;
            } else if (this.type === 'checkbox' || this.type === 'radio') {
                this.checked = v === 'true';
            } else if (this.isContentEditable) {
                this.textContent = v;
            } else {
                const proto = this.tagName === 'TEXTAREA' ? HTMLTextAreaElement : HTMLInputElement;
                Object.getOwnPropertyDescriptor(proto.prototype, 'value').set.call(this, v);
            }
            this.dispatchEvent(new Event('input', {bubbles: true}));
            this.dispatchEvent(new Event('change', {bubbles: true}));
            return this.tagName.toLowerCase();
        }""",
    )
    if "exceptionDetails" in r:
        raise RuntimeError(
            r["exceptionDetails"].get("exception", {}).get("description")
        )
    return f"set {r['result']['value']}"


@mcp.tool()
async def javascript(tabId: str, code: str) -> str:
    """Run JavaScript in a tab; the value of the last expression is returned as JSON. Top-level await works."""
    return json.dumps(await vela.eval(tabId, code), indent=1, default=str)


@mcp.tool()
async def read_console_messages(
    tabId: str, pattern: str | None = None, clear: bool = False, limit: int = 100
) -> str:
    """Console messages and uncaught exceptions of a tab, captured since Claude first acted on it.
    pattern is a regex filter; clear empties the buffer after reading."""
    log = await vela.request("console", tab=tabId, clear=clear)
    lines = [m for m in log if not pattern or re.search(pattern, m)]
    return "\n".join(lines[-limit:]) or "no messages"


if __name__ == "__main__":
    mcp.run()
