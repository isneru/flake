import base64
import fcntl
import hashlib
import json
import math
import os
import random
import re
import select
import shutil
import signal
import struct
import subprocess
import sys
import termios
import tty
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from markdown_it import MarkdownIt
from markdown_it.tree import SyntaxTreeNode
from mdit_py_plugins.amsmath import amsmath_plugin
from mdit_py_plugins.dollarmath import dollarmath_plugin
from mdit_py_plugins.footnote import footnote_plugin
from mdit_py_plugins.front_matter import front_matter_plugin
from mdit_py_plugins.tasklists import tasklists_plugin
from pygments import lex
from pygments.lexers import get_lexer_by_name
from pygments.token import Comment, Keyword, Name, Number, Operator, Punctuation, String
from pygments.util import ClassNotFound
from wcwidth import wcswidth, wcwidth

MAX_WIDTH = 100
MAX_FACTOR = 4
WIDE = "\x1b[m"
HEAD = "\x1b[23m"
CONT = "\x1b[24m"
SIZES = {1: (2, 1, 1, 1), 2: (2, 3, 4, 4), 3: (2, 5, 8, 8)}
PLACEHOLDER = "\U0010eeee"
DIACRITIC_RANGES = (
    "305 30D-30E 310 312 33D-33F 346 34A-34C 350-352 357 35B 363-36F 483-487 592-595 "
    "597-599 59C-5A1 5A8-5A9 5AB-5AC 5AF 5C4 610-617 657-65B 65D-65E 6D6-6DC 6DF-6E2 "
    "6E4 6E7-6E8 6EB-6EC 730 732-733 735-736 73A 73D 73F-741 743 745 747 749-74A "
    "7EB-7F1 7F3 816-819 81B-823 825-827 829-82D 951 953-954 F82-F83 F86-F87 "
    "135D-135F 17DD 193A 1A17 1A75-1A7C 1B6B 1B6D-1B73 1CD0-1CD2 1CDA-1CDB 1CE0 "
    "1DC0-1DC1 1DC3-1DC9 1DCB-1DCC 1DD1-1DE6 1DFE 20D0-20D1 20D4-20D7 20DB-20DC 20E1 "
    "20E7 20E9 20F0 2CEF-2CF1 2DE0-2DFF A66F A67C-A67D A6F0-A6F1 A8E0-A8F1 AAB0 "
    "AAB2-AAB3 AAB7-AAB8 AABE-AABF AAC1 FE20-FE26 10A0F 10A38 1D185-1D189 1D1AA-1D1AD "
    "1D242-1D244"
)
DIACRITICS = [
    chr(c)
    for span in DIACRITIC_RANGES.split()
    for lo, _, hi in [span.partition("-")]
    for c in range(int(lo, 16), int(hi or lo, 16) + 1)
]
VISUAL = {
    "mermaid": "mermaid",
    "plantuml": "plantuml",
    "puml": "plantuml",
    "uml": "plantuml",
    "math": "math",
    "typst": "typst",
    "sketch": "sketch",
}
INKS = {
    "fg": "fg",
    "muted": "fgMuted",
    "accent": "accent",
    "red": "red",
    "green": "green",
    "yellow": "yellow",
    "blue": "blue",
    "magenta": "magenta",
    "cyan": "cyan",
}
DIAGRAM_FILES = {
    ".mmd": "mermaid",
    ".mermaid": "mermaid",
    ".puml": "plantuml",
    ".plantuml": "plantuml",
    ".pu": "plantuml",
    ".uml": "plantuml",
    ".iuml": "plantuml",
    ".wsd": "plantuml",
    ".typ": "typst",
    ".sketch": "sketch",
}
MARKDOWN_FILES = {"", ".md", ".markdown", ".mkd", ".mdown", ".mdx"}
VECTOR = {".svg", ".svgz"}


def load_palette():
    data = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
    try:
        return json.loads((data / "theme-engine/bare-colors.json").read_text())
    except (OSError, ValueError):
        return {}


PALETTE = load_palette()


def rgb(name, layer=38):
    value = PALETTE.get(name, "")
    if len(value) != 7:
        return ""
    r, g, b = (int(value[i : i + 2], 16) for i in (1, 3, 5))
    return f"\x1b[{layer};2;{r};{g};{b}m"


def mix(name, over, amount):
    a, b = PALETTE.get(name, ""), PALETTE.get(over, "")
    if len(a) != 7 or len(b) != 7:
        return ""
    r, g, bl = (
        round(int(a[i : i + 2], 16) * amount + int(b[i : i + 2], 16) * (1 - amount))
        for i in (1, 3, 5)
    )
    return f"\x1b[48;2;{r};{g};{bl}m"


def underline(name, dotted=False):
    value = PALETTE.get(name, "")
    kind = "\x1b[4:4m" if dotted else "\x1b[4m"
    if len(value) != 7:
        return kind
    r, g, b = (int(value[i : i + 2], 16) for i in (1, 3, 5))
    return f"{kind}\x1b[58:2::{r}:{g}:{b}m"


def site_inline(md):
    def icon(state, silent):
        found = re.match(r":([a-z]+):", state.src[state.pos :])
        if not found or found[1] not in ICONS:
            return False
        if not silent:
            state.push("icon", "", 0).content = found[1]
        state.pos += len(found[0])
        return True

    def pair(name, open_, close):
        def rule(state, silent):
            src, start = state.src, state.pos
            if not src.startswith(open_, start):
                return False
            end = src.find(close, start + len(open_))
            inner = src[start + len(open_) : end]
            if end < 0 or not inner or inner[0].isspace() or inner[-1].isspace():
                return False
            if not silent:
                state.push(f"{name}_open", "", 1)
                limit = state.posMax
                state.pos, state.posMax, state.src = start + len(open_), end, src[:end]
                state.md.inline.tokenize(state)
                state.posMax, state.src = limit, src
                state.push(f"{name}_close", "", -1)
            state.pos = end + len(close)
            return True

        md.inline.ruler.before("emphasis", name, rule)

    md.inline.ruler.before("emphasis", "icon", icon)
    pair("mark", "==", "==")
    pair("cloze", "{?", "?}")


def style(fg=None, bg=None, bold=False, italic=False, underline=False, strike=False):
    return "".join(
        [
            "\x1b[1m" if bold else "",
            "\x1b[3m" if italic else "",
            "\x1b[4m" if underline else "",
            "\x1b[9m" if strike else "",
            rgb(fg) if fg else "",
            rgb(bg, 48) if bg else "",
        ]
    )


def alpha(n):
    if n < 1:
        return str(n)
    out = ""
    while n > 0:
        n, r = divmod(n - 1, 26)
        out = chr(97 + r) + out
    return out


def roman(n):
    if n < 1:
        return str(n)
    out = ""
    for value, digits in (
        (1000, "m"),
        (900, "cm"),
        (500, "d"),
        (400, "cd"),
        (100, "c"),
        (90, "xc"),
        (50, "l"),
        (40, "xl"),
        (10, "x"),
        (9, "ix"),
        (5, "v"),
        (4, "iv"),
        (1, "i"),
    ):
        while n >= value:
            out += digits
            n -= value
    return out


def marker(ordered, n, depth):
    if ordered:
        return f"{(str, alpha, roman)[depth % 3](n)}."
    return "-*+"[depth % 3]


RULE = style("line" if "line" in PALETTE else "border")
MUTED = style("fgMuted")
BLOCK = style(bg="bgDim")

CALLOUT = re.compile(r"\s*>\s*\[!([\w-]+)\]([+-]?)[ \t]*(.*)")
CALLOUTS = {
    name: (colour, icon)
    for names, colour, icon in [
        (("note",), "blue", "\U000f03eb"),
        (("abstract", "summary", "tldr"), "cyan", "\U000f0a38"),
        (("info",), "blue", "\U000f02fd"),
        (("todo",), "blue", "\U000f05e1"),
        (("tip", "hint", "important"), "cyan", "\U000f0238"),
        (("success", "check", "done"), "green", "\U000f012c"),
        (("question", "help", "faq"), "yellow", "\U000f0625"),
        (("warning", "caution", "attention"), "warning", "\U000f002a"),
        (("failure", "fail", "missing"), "red", "\U000f0156"),
        (("danger", "error"), "error", "\U000f140b"),
        (("bug",), "red", "\U000f0a30"),
        (("example",), "magenta", "\U000f0279"),
        (("quote", "cite"), "fgMuted", "\U000f027e"),
    ]
    for name in names
}

SITE_CALLOUTS = {
    "def": ("blue", "\uf02d", "Definição"),
    "steps": ("accent", "\uf0cb", "Passos"),
    "vs": ("accent", "\uf0db", "Comparação"),
    "cards": ("fgDim", "\uf009", "Conceitos"),
    "warn": ("warning", "\uf071", "Atenção"),
    "formula": ("yellow", "\uf1ec", "Fórmula"),
    "timeline": ("green", "\uf017", "Linha temporal"),
    "q": ("magenta", "\uf059", "Pergunta"),
}
CELL_COLOURS = ("blue", "magenta", "green", "yellow")
MAP_TONES = ("blue", "magenta", "green", "yellow", "cyan", "accent")
MAP_LABEL = 26
SUPERSCRIPT = str.maketrans("0123456789", "⁰¹²³⁴⁵⁶⁷⁸⁹")
ICONS = {
    "archive": "\uf187",
    "arrows": "\uf047",
    "balance": "\uf24e",
    "ban": "\uf05e",
    "bars": "\uf080",
    "bell": "\uf0f3",
    "bolt": "\uf0e7",
    "book": "\uf02d",
    "brush": "\uf1fc",
    "bug": "\uf188",
    "bullhorn": "\uf0a1",
    "building": "\uf1ad",
    "calculator": "\uf1ec",
    "calendar": "\uf073",
    "camera": "\uf030",
    "cart": "\uf07a",
    "certificate": "\uf0a3",
    "chart": "\uf201",
    "check": "\uf00c",
    "child": "\uf1ae",
    "clock": "\uf017",
    "cloud": "\uf0c2",
    "code": "\uf121",
    "cog": "\uf013",
    "cogs": "\uf085",
    "comment": "\uf075",
    "comments": "\uf086",
    "copy": "\uf0c5",
    "cutlery": "\uf0f5",
    "cube": "\uf1b2",
    "cubes": "\uf1b3",
    "database": "\uf1c0",
    "diamond": "\uf219",
    "desktop": "\uf108",
    "down": "\uf165",
    "download": "\uf019",
    "envelope": "\uf0e0",
    "euro": "\uf153",
    "exchange": "\uf0ec",
    "eye": "\uf06e",
    "file": "\uf15b",
    "filter": "\uf0b0",
    "fire": "\uf06d",
    "flag": "\uf024",
    "flask": "\uf0c3",
    "folder": "\uf07b",
    "gamepad": "\uf11b",
    "gauge": "\uf0e4",
    "gavel": "\uf0e3",
    "globe": "\uf0ac",
    "graduation": "\uf19d",
    "handshake": "\uf2b5",
    "hdd": "\uf0a0",
    "heartbeat": "\uf21e",
    "heart": "\uf004",
    "history": "\uf1da",
    "home": "\uf015",
    "hourglass": "\uf254",
    "id": "\uf2c1",
    "image": "\uf03e",
    "inbox": "\uf01c",
    "industry": "\uf275",
    "info": "\uf05a",
    "key": "\uf084",
    "laptop": "\uf109",
    "leaf": "\uf06c",
    "lightbulb": "\uf0eb",
    "link": "\uf0c1",
    "list": "\uf03a",
    "lock": "\uf023",
    "magic": "\uf0d0",
    "map": "\uf279",
    "microchip": "\uf2db",
    "minus": "\uf068",
    "mobile": "\uf10b",
    "money": "\uf0d6",
    "moon": "\uf186",
    "music": "\uf001",
    "pause": "\uf04c",
    "pencil": "\uf040",
    "pie": "\uf200",
    "pin": "\uf041",
    "plane": "\uf072",
    "play": "\uf04b",
    "plug": "\uf1e6",
    "plus": "\uf067",
    "power": "\uf011",
    "puzzle": "\uf12e",
    "question": "\uf059",
    "random": "\uf074",
    "recycle": "\uf1b8",
    "refresh": "\uf021",
    "retweet": "\uf079",
    "road": "\uf018",
    "rocket": "\uf135",
    "save": "\uf0c7",
    "search": "\uf002",
    "send": "\uf1d8",
    "server": "\uf233",
    "share": "\uf064",
    "shield": "\uf132",
    "signal": "\uf012",
    "signin": "\uf090",
    "signout": "\uf08b",
    "sitemap": "\uf0e8",
    "sliders": "\uf1de",
    "sort": "\uf0dc",
    "star": "\uf005",
    "stop": "\uf04d",
    "sun": "\uf185",
    "table": "\uf0ce",
    "tag": "\uf02b",
    "target": "\uf05b",
    "terminal": "\uf120",
    "ticket": "\uf145",
    "times": "\uf00d",
    "trash": "\uf1f8",
    "tree": "\uf1bb",
    "truck": "\uf0d1",
    "undo": "\uf0e2",
    "university": "\uf19c",
    "unlink": "\uf127",
    "unlock": "\uf09c",
    "up": "\uf164",
    "upload": "\uf093",
    "user": "\uf007",
    "users": "\uf0c0",
    "video": "\uf03d",
    "warning": "\uf071",
    "wifi": "\uf1eb",
    "wrench": "\uf0ad",
}
MIN_CELL = 26

SYNTAX = [
    (Comment, style("fgMuted", italic=True)),
    (String.Escape, style("escape")),
    (String, style("success")),
    (Number, style("brightYellow")),
    (Keyword.Constant, style("brightYellow")),
    (Keyword.Type, style("brightCyan")),
    (Keyword, style("accent", bold=True)),
    (Name.Builtin.Pseudo, style("accent")),
    (Name.Builtin, style("brightBlue")),
    (Name.Function, style("brightBlue")),
    (Name.Class, style("brightCyan")),
    (Name.Namespace, style("brightCyan")),
    (Name.Decorator, style("brightMagenta")),
    (Operator.Word, style("accent")),
    (Operator, style("fgDim")),
    (Punctuation, style("fgDim")),
]
CALLABLE = (Name, Name.Other, Name.Attribute, Name.Property)


def calls(tokens):
    """The tokens with a plain name followed by an opening parenthesis marked as a function."""
    out = list(tokens)
    for k, (token, value) in enumerate(out):
        if token not in CALLABLE:
            continue
        after = next(
            (out[j][1] for j in range(k + 1, len(out)) if out[j][1].strip()), ""
        )
        if after.startswith("("):
            out[k] = (Name.Function, value)
    return out


class UnicodeMath:
    """Converts inline LaTeX to text with the readable mod's own converter."""

    def __init__(self):
        self.cache = {}
        script, module = (
            os.environ.get(k) for k in ("MD_READ_MATH", "MD_READ_UNICODE_MATH")
        )
        self.command = ["node", script, module] if script and module else None

    def prepare(self, sources):
        missing = sorted({src for src in sources if src not in self.cache})
        if not missing:
            return
        converted = missing
        if self.command:
            try:
                done = subprocess.run(
                    self.command,
                    input=json.dumps(missing),
                    capture_output=True,
                    check=True,
                    text=True,
                    timeout=20,
                )
                converted = json.loads(done.stdout)
            except (OSError, ValueError, subprocess.SubprocessError):
                pass
        self.cache.update(zip(missing, converted))

    def get(self, src):
        self.prepare([src])
        return self.cache[src]


MATH = UnicodeMath()


def width_of(text):
    return max(0, wcswidth(text))


class Renders:
    """Renders diagrams and math through system-manager render, and images through magick."""

    def __init__(self, wake):
        self.dir = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "md-read"
        self.dir.mkdir(parents=True, exist_ok=True)
        renderer = shutil.which("system-manager") or ""
        self.version = os.path.realpath(renderer) if renderer else ""
        self.salt = f"{self.version}\0{__file__}\0{json.dumps(PALETTE, sort_keys=True)}"
        self.pool = ThreadPoolExecutor(max_workers=2)
        self.pending = set()
        self.wake = wake

    def key(self, kind, src, color, stamp, factor):
        return hashlib.sha1(
            f"{self.salt}\0{kind}\0{color}\0{stamp}\0{factor}\0{src}".encode()
        ).hexdigest()

    def get(self, kind, src, color="", stamp="", factor=1):
        """Return ("ok", png, w, h, scale, gaps), ("error", message) or ("pending",)."""
        key = self.key(kind, src, color, stamp, factor)
        meta, err = self.dir / f"{key}.json", self.dir / f"{key}.err"
        if meta.exists():
            w, h, scale, gaps = json.loads(meta.read_text())
            return ("ok", self.dir / f"{key}.png", w, h, scale, gaps)
        if err.exists():
            return (
                "error",
                (err.read_text().strip() or "render failed").splitlines()[0],
            )
        if not self.version and kind != "image":
            return ("error", "system-manager is not on PATH")
        if key not in self.pending:
            self.pending.add(key)
            self.pool.submit(self.run, key, kind, src, color, factor)
        return ("pending",)

    def run(self, key, kind, src, color, factor):
        out = self.dir / f"{key}.png"
        try:
            if kind == "image":
                w, h, scale, gaps = self.convert(key, src, out, factor)
            else:
                source = self.dir / f"{key}.src"
                source.write_text(src)
                command = ["system-manager", "render", kind, str(source), str(out)]
                w, h = map(int, self.sh([*command, color, str(factor)]).split())
                scale, gaps = 2 * factor, []
            (self.dir / f"{key}.json").write_text(json.dumps([w, h, scale, gaps]))
        except (OSError, RuntimeError, subprocess.TimeoutExpired, ValueError) as error:
            (self.dir / f"{key}.err").write_text(str(error))
        self.pending.discard(key)
        os.write(self.wake, b"x")

    def convert(self, key, ref, out, factor):
        source = ref
        vector = Path(urllib.parse.urlparse(ref).path).suffix.lower() in VECTOR
        if re.match(r"https?://", ref):
            source = str(self.dir / f"{key}.download")
            request = urllib.request.Request(ref, headers={"User-Agent": "md-read/1.0"})
            with urllib.request.urlopen(request, timeout=20) as response:
                vector = vector or "svg" in response.headers.get("Content-Type", "")
                Path(source).write_bytes(response.read())
        frames = self.sh(["magick", "identify", "-format", "%m %T\n", source]).split()
        gaps = []
        if len(frames) > 2 and frames[0] in ("GIF", "WEBP"):
            self.sh(["magick", source, "-coalesce", f"png:{self.dir}/{key}-%d.png"])
            os.replace(self.dir / f"{key}-0.png", out)
            gaps = [int(t) * 10 if int(t) > 1 else 100 for t in frames[1::2]]
        else:
            density = ["-density", str(192 * factor), "-background", "none"]
            density = density if vector else []
            self.sh(["magick", *density, f"{source}[0]", "-auto-orient", f"png:{out}"])
        w, h = map(
            int, self.sh(["magick", "identify", "-format", "%w %h", str(out)]).split()
        )
        return w, h, 2 * factor if vector else 1, gaps

    def sh(self, command):
        done = subprocess.run(
            command, capture_output=True, check=False, text=True, timeout=60
        )
        if done.returncode != 0:
            raise RuntimeError(
                done.stderr or f"{command[0]} failed ({done.returncode})"
            )
        return done.stdout


class Images:
    """Places PNGs through kitty's Unicode placeholders, so they scroll as text."""

    def __init__(self):
        self.placed = {}

    def rows(self, png, cols, rows, gaps=(), start=0, shown=0):
        prev = self.placed.get(png)
        if prev and prev[1:] == (cols, rows):
            image_id = prev[0]
        else:
            image_id = prev[0] if prev else random.randint(1, 0xFFFFFF)
            payload = base64.b64encode(str(png).encode()).decode()
            sys.stdout.write(f"\x1b_Ga=d,d=I,i={image_id},q=2\x1b\\")
            sys.stdout.write(
                f"\x1b_Ga=T,U=1,f=100,t=f,i={image_id},c={cols},r={rows},q=2;{payload}\x1b\\"
            )
            for n, gap in enumerate(gaps[1:], 1):
                frame = base64.b64encode(
                    str(png.with_name(f"{png.stem}-{n}.png")).encode()
                ).decode()
                sys.stdout.write(
                    f"\x1b_Ga=f,f=100,t=f,i={image_id},z={gap},q=2;{frame}\x1b\\"
                )
            if gaps:
                sys.stdout.write(f"\x1b_Ga=a,i={image_id},r=1,z={gaps[0]},q=2\x1b\\")
                sys.stdout.write(f"\x1b_Ga=a,i={image_id},s=3,v=1,q=2\x1b\\")
            self.placed[png] = (image_id, cols, rows)
        colour = (
            f"\x1b[38;2;{image_id >> 16 & 255};{image_id >> 8 & 255};{image_id & 255}m"
        )
        cells = PLACEHOLDER * ((shown or cols) - 1)
        return [
            [(PLACEHOLDER + DIACRITICS[r] + DIACRITICS[start] + cells, colour)]
            for r in range(rows)
        ]

    def clear(self):
        for image_id, _, _ in self.placed.values():
            sys.stdout.write(f"\x1b_Ga=d,d=I,i={image_id},q=2\x1b\\")
        self.placed.clear()


class Document:
    def __init__(self, renders, images, cell, base, wide, zoom=1, pan=0):
        self.renders = renders
        self.base = base
        self.wide, self.zoom, self.pan = wide, zoom, pan
        self.depth, self.list_depth, self.max_pan = 0, 0, 0
        self.images = images
        self.cell = cell
        self.md = (
            MarkdownIt("commonmark", {"breaks": False})
            .enable(["table", "strikethrough"])
            .use(front_matter_plugin)
            .use(dollarmath_plugin, double_inline=True)
            .use(amsmath_plugin)
            .use(tasklists_plugin)
            .use(footnote_plugin)
            .use(site_inline)
        )
        self.tone = "accent"
        self.ink = PALETTE.get("fg", "#e4e4e4")

    def render(self, source, width):
        self.source = source.split("\n")
        tree = SyntaxTreeNode(self.md.parse(source))
        MATH.prepare(
            n.content
            for n in tree.walk()
            if n.type in ("math_inline", "math_inline_double")
        )
        return self.blocks(tree.children, width)

    def blocks(self, nodes, width, gap=True):
        self.depth += 1
        out = []
        for node in nodes:
            lines = self.block(node, width)
            if lines is None:
                continue
            if out and gap:
                out.append([])
            out.extend(lines)
        self.depth -= 1
        return out

    def block(self, node, width):
        kind = node.type
        if kind == "front_matter":
            return None
        if kind == "heading":
            level = int(node.tag[1])
            spans = self.inline(node.children[0], style("accent", bold=True))
            sized = (
                self.depth <= 1
                and level in SIZES
                and sized_heading(spans, level, width)
            )
            return sized or wrap(spans, width)
        if kind == "paragraph":
            kids = [
                c
                for c in node.children[0].children
                if c.type != "softbreak" and (c.type != "text" or c.content.strip())
            ]
            if len(kids) == 1 and kids[0].type == "image":
                return self.picture(kids[0], width)
            if len(kids) == 1 and kids[0].type == "math_inline_double":
                return self.visual("math", kids[0].content.strip(), width)
            return wrap(self.inline(node.children[0]), width)
        if kind in ("fence", "code_block"):
            lang = node.info.strip().split(" ")[0].lower() if kind == "fence" else ""
            if lang == "mindmap":
                return self.mindmap(node.content, width)
            if lang == "live":
                name = (node.info.strip()[4:].split() or [""])[0]
                return [[(f"\u25b6 figura ao vivo no site: {name}", MUTED)]]
            if lang in VISUAL:
                return self.visual(VISUAL[lang], node.content.rstrip("\n"), width)
            return code_block(node.content.rstrip("\n"), lang, width)
        if kind in ("math_block", "math_block_label"):
            return self.visual("math", node.content.strip(), width)
        if kind == "amsmath":
            return self.visual("math", node.content.strip(), width)
        if kind == "blockquote":
            found = node.map and CALLOUT.fullmatch(self.source[node.map[0]])
            if found:
                return self.callout(node, found, width)
            bar = ("│ ", RULE)
            return [[bar, *line] for line in self.blocks(node.children, width - 2)]
        if kind in ("bullet_list", "ordered_list"):
            return self.list(node, width)
        if kind == "table":
            return self.table(node, width)
        if kind == "hr":
            return [[("─" * width, RULE)]]
        if kind == "footnote_block":
            return self.footnotes(node, width)
        if kind == "html_block":
            text = node.content.strip()
            if text.startswith("<!--") and text.endswith("-->"):
                return None
            return [[(line, MUTED)] for line in node.content.rstrip("\n").split("\n")]
        return None

    def callout(self, node, found, width):
        name = found[1].lower()
        if name in SITE_CALLOUTS:
            colour, icon, label = SITE_CALLOUTS[name]
        else:
            colour, icon = CALLOUTS.get(name, CALLOUTS["note"])
            label = name.capitalize()
        title = found[3].strip() or label
        children = list(node.children)
        lines = []
        if children and children[0].type == "paragraph":
            words = children.pop(0).children[0]
            breaks = [
                k
                for k, c in enumerate(words.children)
                if c.type in ("softbreak", "hardbreak")
            ]
            after = words.children[breaks[0] + 1 :] if breaks else []
            rest = [
                c
                for c in after
                if c.type not in ("softbreak", "hardbreak")
                and (c.type != "text" or c.content.strip())
            ]
            if len(rest) == 1 and rest[0].type == "math_inline_double":
                self.depth += 1
                lines = self.visual("math", rest[0].content.strip(), width - 3)
                self.depth -= 1
            elif breaks:
                lines = wrap(self.inline(words, skip=breaks[0] + 1), width - 3)
        more = self.callout_body(name, children, width - 3, colour)
        if lines and more:
            lines.append([])
        lines += more
        bg = BLOCK
        bar = ("▌", style(colour) + bg)

        def row(spans):
            used = sum(width_of(t) for t, _ in spans)
            return [
                bar,
                ("  ", bg),
                *[(t, bg + s) for t, s in spans],
                (" " * max(0, width - 3 - used), bg),
            ]

        title = self.inline(
            SyntaxTreeNode(self.md.parseInline(title)).children[0],
            style("fg" if name in ("def", "q") else colour, bold=True),
        )
        head = [(f"{icon} ", style(colour)), *wrap(title, width - 5)[0]]
        gap = [("╌" * (width - 3), RULE)] if name == "q" else []
        return (
            [row(head)] + ([row(gap)] if lines else []) + [row(line) for line in lines]
        )

    def callout_body(self, name, children, width, colour):
        if name in ("vs", "cards"):
            return self.grid(children, width)
        self.depth += 1
        out = []
        for child in children:
            if name == "steps" and child.type == "ordered_list":
                lines = self.steps(child, width, colour)
            elif name == "timeline" and child.type == "bullet_list":
                lines = self.timeline(child, width, colour)
            else:
                lines = self.block(child, width)
            if lines is None:
                continue
            if out:
                out.append([])
            out.extend(lines)
        self.depth -= 1
        return out

    def grid(self, children, width):
        intro, cells = [], []
        for child in children:
            if child.type == "heading":
                cells.append((child, []))
            elif cells:
                cells[-1][1].append(child)
            else:
                intro.append(child)
        if not cells:
            return self.blocks(children, width)
        out = self.blocks(intro, width)
        if out:
            out.append([])
        most = max(1, min(len(cells), (width + 2) // (MIN_CELL + 2)))
        per_row = math.ceil(len(cells) / math.ceil(len(cells) / most))
        cw = (width - 2 * (per_row - 1)) // per_row
        for r in range(0, len(cells), per_row):
            drawn = []
            for k, (head, body) in enumerate(cells[r : r + per_row]):
                c = CELL_COLOURS[(r + k) % len(CELL_COLOURS)]
                title = self.inline(head.children[0], style(c, bold=True))
                drawn.append(
                    [[("━" * cw, style(c))], *wrap(title, cw), *self.blocks(body, cw)]
                )
            for i in range(max(map(len, drawn))):
                line = []
                for k, lines in enumerate(drawn):
                    spans = lines[i] if i < len(lines) else []
                    if k:
                        line.append(("  ", ""))
                    line += spans
                    if k < len(drawn) - 1:
                        used = sum(width_of(t) for t, _ in spans)
                        line.append((" " * (cw - used), ""))
                out.append(line)
            if r + per_row < len(cells):
                out.append([])
        return out

    def steps(self, node, width, colour):
        start = int(node.attrs.get("start", 1))
        items = node.children
        bw = len(str(start + len(items) - 1)) + 2
        pad = (bw - 1) // 2
        rail = [(" " * pad, ""), ("│", style(colour)), (" " * (bw - pad - 1), "")]
        out = []
        for k, item in enumerate(items):
            last = k == len(items) - 1
            badge = [(f"{start + k}".center(bw), style("bg", colour, bold=True))]
            body = self.blocks(
                item.children, width - bw - 1, gap=not node.meta.get("tight", True)
            ) or [[]]
            for i, line in enumerate(body):
                lead = badge if i == 0 else [(" " * bw, "")] if last else rail
                out.append([*lead, (" ", ""), *line])
            if not last:
                out.append(rail)
        return out

    def timeline(self, node, width, colour):
        items = node.children
        out = []
        for k, item in enumerate(items):
            last = k == len(items) - 1
            kids = list(item.children)
            lines = []
            if kids and kids[0].type == "paragraph":
                words = kids[0].children[0]
                lead = 0
                while (
                    lead < len(words.children)
                    and words.children[lead].type == "text"
                    and not words.children[lead].content.strip()
                ):
                    lead += 1
                first = words.children[lead] if lead < len(words.children) else None
                if first is not None and first.type in ("strong", "code_inline"):
                    date = first.content or "".join(
                        c.content for c in first.walk() if c.type == "text"
                    )
                    lines = [[(date, style(colour, bold=True))]]
                    lines += [
                        line
                        for line in wrap(self.inline(words, skip=lead + 1), width - 2)
                        if line
                    ]
                    kids = kids[1:]
            lines += self.blocks(kids, width - 2)
            for i, line in enumerate(lines or [[]]):
                lead = ("■ ", style(colour)) if i == 0 else ("  ", "")
                if i and not last:
                    lead = ("│ ", style(colour))
                out.append([lead, *line])
            if not last:
                out.append([("│", style(colour))])
        return out

    def list(self, node, width):
        ordered = node.type == "ordered_list"
        start = int(node.attrs.get("start", 1)) if ordered else 1
        depth = self.list_depth
        labels = [marker(ordered, start + k, depth) for k in range(len(node.children))]
        marker_width = max(map(len, labels)) + 1 if ordered else 2
        out = []
        self.list_depth += 1
        for k, item in enumerate(node.children):
            task = not ordered and item.attrs.get("class") == "task-list-item"
            body = self.blocks(
                item.children,
                width - marker_width,
                gap=not node.meta.get("tight", True),
            ) or [[]]
            for n, line in enumerate(body):
                head = (
                    ("" if task else labels[k].ljust(marker_width))
                    if n == 0
                    else " " * marker_width
                )
                out.append([(head, MUTED), *line])
        self.list_depth -= 1
        return out

    def table(self, node, width):
        rows = [row for section in node.children for row in section.children]
        cells = [
            [
                self.inline(
                    cell.children[0], style(bold=True) if cell.type == "th" else ""
                )
                if cell.children
                else []
                for cell in row.children
            ]
            for row in rows
        ]
        align = [
            (cell.attrs.get("style") or "").removeprefix("text-align:")
            for cell in rows[0].children
        ]
        widths = [
            max(3, *(sum(width_of(t) for t, _ in r[k]) for r in cells if k < len(r)))
            for k in range(len(align))
        ]
        room = width - 3 * len(widths) - 1
        if room < 3 * len(widths):
            return [[(line, "")] for line in self.raw(node)]
        floor = [
            max(
                [
                    3,
                    *(
                        width_of(word)
                        for r in cells
                        if k < len(r)
                        for word in "".join(t for t, _ in r[k]).split()
                    ),
                ]
            )
            for k in range(len(widths))
        ]
        while sum(widths) > room:
            k = max(range(len(widths)), key=lambda k: (widths[k] > floor[k], widths[k]))
            widths[k] -= 1

        def edge(left, mid, right):
            return [(left + mid.join("─" * (w + 2) for w in widths) + right, RULE)]

        out = [edge("┌", "┬", "┐")]
        for n, r in enumerate(cells):
            wrapped = [
                wrap(r[k] if k < len(r) else [], w) for k, w in enumerate(widths)
            ]
            for i in range(max(map(len, wrapped))):
                line = []
                for k, w in enumerate(widths):
                    spans = wrapped[k][i] if i < len(wrapped[k]) else []
                    gap = w - sum(width_of(t) for t, _ in spans)
                    left = (
                        gap
                        if align[k] == "right"
                        else gap // 2
                        if align[k] == "center"
                        else 0
                    )
                    line += [
                        ("│ " if k == 0 else " │ ", RULE),
                        (" " * left, ""),
                        *spans,
                        (" " * (gap - left), ""),
                    ]
                out.append([*line, (" │", RULE)])
            if n == 0:
                out.append(edge("├", "┼", "┤"))
        out.append(edge("└", "┴", "┘"))
        return out

    def raw(self, node):
        start, end = node.map or (0, 0)
        return self.source[start:end]

    def place(self, state, width, height, sharper=None):
        _, png, w, h, scale, gaps = state
        cols, rows = w / scale / self.cell[0], h / scale / self.cell[1]
        fit = min(1, width / cols, height / rows) * self.zoom
        fit = min(fit, len(DIACRITICS) / cols, len(DIACRITICS) / rows)
        cols, rows = max(1, round(cols * fit)), max(1, round(rows * fit))
        density = cols * self.cell[0] * scale / w
        if sharper and density > scale:
            better = sharper(density)
            if better[0] == "ok":
                _, png, w, h, scale, gaps = better
        wide = self.depth <= 1
        room = self.wide if wide else width
        shown = min(cols, room)
        start = min(self.pan, cols - shown)
        self.max_pan = max(self.max_pan, cols - shown)
        pad = (" " * ((room - shown) // 2), WIDE if wide else "")
        return [
            [pad, *line]
            for line in self.images.rows(png, cols, rows, gaps, start, shown)
        ]

    def sharper(self, kind, src, base, color="", stamp=""):
        return lambda density: self.renders.get(
            kind, src, color, stamp, min(MAX_FACTOR, math.ceil(density / base))
        )

    def image(self, ref, width, height=255, alt=""):
        try:
            stamp = "" if re.match(r"https?://", ref) else Path(ref).stat().st_mtime_ns
            state = self.renders.get("image", ref, stamp=stamp)
        except OSError as error:
            state = ("error", error.strerror)
        if state[0] == "ok":
            vector = state[4] == 2
            sharper = self.sharper("image", ref, 2, stamp=stamp) if vector else None
            return self.place(state, width, height, sharper)
        note = f"⚠ {state[1]}" if state[0] == "error" else "loading…"
        label = [(f"▣ {alt}  ", style("accent"))] if alt else []
        return wrap([*label, (note, MUTED)], width)

    def picture(self, node, width):
        src = node.attrs.get("src", "")
        alt = node.content or src
        if re.match(r"https?://", src):
            return self.image(src, width, alt=alt)
        parsed = urllib.parse.urlparse(src)
        if parsed.scheme not in ("", "file"):
            return wrap([(f"▣ {alt}", style("accent"))], width)
        local = self.base / Path(urllib.parse.unquote(parsed.path)).expanduser()
        return self.image(str(local), width, alt=alt)

    def visual(self, kind, src, width, height=255):
        color = self.ink
        drawn = src
        if kind == "typst":
            drawn = "".join(
                f'#let {name} = rgb("{PALETTE[key]}")\n'
                for name, key in INKS.items()
                if key in PALETTE
            )
            drawn += src
        state = self.renders.get(kind, drawn, color)
        if state[0] == "ok":
            base = 1 if kind == "plantuml" else 2
            return self.place(
                state, width, height, self.sharper(kind, drawn, base, color)
            )
        note = f"⚠ {state[1]}" if state[0] == "error" else "rendering…"
        return [
            *code_block(src, "latex" if kind == "math" else kind, width),
            [(note, MUTED)],
        ]

    def footnotes(self, node, width):
        out = [[("─" * min(width, 20), RULE)]]
        for note in node.children:
            label = f"{note.meta['id'] + 1}. "
            body = self.blocks(note.children, width - len(label), gap=False) or [[]]
            for k, line in enumerate(body):
                lead = (label, style("accent")) if k == 0 else (" " * len(label), "")
                out.append([lead, *[(t, s + MUTED) for t, s in line]])
        return out

    def map_label(self, node, depth, tone, room):
        sgr = (
            style("fg", bold=True)
            if depth == 0
            else style(tone, bold=True)
            if depth == 1
            else style(tone)
            if depth == 2
            else style("fgDim")
        )
        self.tone = tone
        spans = self.inline(
            SyntaxTreeNode(self.md.parseInline(node[0])).children[0], sgr
        )
        self.tone = "accent"
        return wrap(spans, max(1, room))

    def mindmap(self, src, width):
        rows = []
        for raw in src.split("\n"):
            if raw.strip():
                found = re.match(r"(\s*)(?:[-*+]\s+)?(.*)", raw)
                rows.append((len(found[1].replace("\t", "  ")), found[2]))
        if not rows:
            return []
        root = (rows[0][1], [])
        stack = [(-1, root)]
        for indent, text in rows[1:]:
            node = (text, [])
            while len(stack) > 1 and stack[-1][0] >= indent:
                stack.pop()
            stack[-1][1][1].append(node)
            stack.append((indent, node))

        def span_width(line):
            return sum(width_of(t) for t, _ in line)

        def across(node, depth, tone):
            label = self.map_label(node, depth, tone, MAP_LABEL)
            lw = max(map(span_width, label))
            label = [[*line, (" " * (lw - span_width(line)), "")] for line in label]
            kids = node[1]
            if not kids:
                return label, lw
            drawn = []
            for i, kid in enumerate(kids):
                t = MAP_TONES[i % len(MAP_TONES)] if depth == 0 else tone
                drawn.append((*across(kid, depth + 1, t), t))
            right, n = [], len(drawn)
            for i, (lines, _, t) in enumerate(drawn):
                below = style(drawn[i + 1][2]) if i < n - 1 else ""
                for j, line in enumerate(lines):
                    if j == 0:
                        conn = (
                            "─── "
                            if n == 1
                            else "─┬─ "
                            if i == 0
                            else " └─ "
                            if i == n - 1
                            else " ├─ "
                        )
                        right.append(([(conn, style(t))], line))
                    else:
                        right.append(([(" │  " if i < n - 1 else "    ", below)], line))
                if depth == 0 and i < n - 1:
                    right.append(([(" │  ", below)], []))
            out = []
            for r in range(max(len(label), len(right))):
                left = label[r] if r < len(label) else [(" " * lw, "")]
                conn, line = right[r] if r < len(right) else ([("    ", "")], [])
                out.append([*left, *conn, *line])
            return out, lw + 4 + max(w for _, w, _ in drawn)

        def down(node, depth, tone, lead, out):
            for i, kid in enumerate(node[1]):
                t = MAP_TONES[i % len(MAP_TONES)] if depth == 0 else tone
                last = i == len(node[1]) - 1
                cont = [*lead, ("   " if last else "│  ", style(t))]
                label = self.map_label(kid, depth + 1, t, width - span_width(lead) - 3)
                out.append([*lead, ("└─ " if last else "├─ ", style(t)), *label[0]])
                out.extend([*cont, *line] for line in label[1:])
                down(kid, depth + 1, t, cont, out)

        lines, used = across(root, 0, "accent")
        if used <= width:
            return lines
        out = self.map_label(root, 0, "accent", width)
        down(root, 0, "accent", [], out)
        return out

    def inline(self, node, base="", skip=0):
        out = []
        marks = []

        def walk(n):
            current = base + "".join(marks)
            t = n.type
            if t == "text":
                out.append((n.content, current))
            elif t == "softbreak":
                out.append((" ", current))
            elif t == "hardbreak":
                out.append(("\n", current))
            elif t == "code_inline":
                out.append((n.content, current + style("green")))
            elif t in ("math_inline", "math_inline_double"):
                out.append(
                    (MATH.get(n.content), current + style("magenta", italic=True))
                )
            elif t == "html_inline":
                if "task-list-item-checkbox" in n.content:
                    out.append(
                        ("\U000f0132 ", current + style("green"))
                        if "checked" in n.content
                        else ("\U000f0131 ", current + MUTED)
                    )
                else:
                    out.append((n.content, current + MUTED))
            elif t == "icon":
                out.append((ICONS[n.content], current + style(self.tone)))
            elif t == "footnote_ref":
                number = str(n.meta["id"] + 1).translate(SUPERSCRIPT)
                out.append((number, current + style("accent")))
            elif t == "footnote_anchor":
                pass
            elif t == "image":
                out.append(
                    (
                        "▣ " + (n.content or n.attrs.get("src", "")),
                        current + style("accent"),
                    )
                )
            else:
                mark = {
                    "strong": style(bold=True),
                    "em": style(italic=True),
                    "s": style(strike=True),
                    "link": style("accent", underline=True),
                    "mark": mix("yellow", "bg", 0.3) + style("fg"),
                    "cloze": underline("magenta", dotted=True),
                }.get(t, "")
                marks.append(mark)
                for child in n.children:
                    walk(child)
                marks.pop()
                if t == "link":
                    href = n.attrs.get("href", "")
                    label = "".join(c.content for c in n.walk() if c.type == "text")
                    if href and href != label and not href.startswith("#"):
                        out.append((f" {href}", base + MUTED))

        for child in node.children[skip:]:
            walk(child)
        return out


def wrap(spans, width):
    width = max(1, width)
    lines, line, used, gap = [], [], 0, None
    for text, sgr in spans:
        for n, segment in enumerate(text.split("\n")):
            if n:
                lines.append(line)
                line, used, gap = [], 0, None
            for k, word in enumerate(segment.split(" ")):
                if k and line:
                    gap = sgr
                if not word:
                    continue
                w = width_of(word)
                if gap is not None and used + 1 + w > width:
                    lines.append(line)
                    line, used, gap = [], 0, None
                if gap is not None:
                    line.append((" ", gap))
                    used += 1
                    gap = None
                while used + w > width:
                    cut = 0
                    while cut < len(word) and width_of(word[: cut + 1]) <= width - used:
                        cut += 1
                    cut = cut or (0 if line else 1)
                    line.append((word[:cut], sgr))
                    lines.append(line)
                    line, used = [], 0
                    word = word[cut:]
                    w = width_of(word)
                if word:
                    line.append((word, sgr))
                    used += w
    lines.append(line)
    return lines


def sized_heading(spans, level, width):
    s, n, d, chunk = SIZES[level]
    if chunk > 1 and any(wcwidth(c) != 1 for t, _ in spans for c in t):
        return None
    per = width * d // (s * n) // chunk * chunk
    rows = []
    for line in wrap(spans, per):
        chars = [(c, sgr) for t, sgr in line for c in t]
        if chunk == 1:
            groups, meta = [], f"s={s}"
            for c, sgr in chars:
                if groups and groups[-1][1] == sgr:
                    groups[-1][0] += c
                else:
                    groups.append([c, sgr])
        else:
            chars += [(" ", "")] * (-len(chars) % chunk)
            meta = f"s={s}:n={n}:d={d}:w={chunk * n // d}:v=2"
            groups = [
                ["".join(c for c, _ in chars[k : k + chunk]), chars[k][1]]
                for k in range(0, len(chars), chunk)
            ]
        text = "".join(f"{sgr}\x1b]66;{meta};{g}\x07\x1b[0m" for g, sgr in groups)
        rows += [[(text, ""), ("", HEAD)], [("", CONT)]]
    return rows


def code_block(src, lang, width):
    try:
        tokens = calls(lex(src, get_lexer_by_name(lang))) if lang else [(None, src)]
    except ClassNotFound:
        tokens = [(None, src)]
    inner = max(1, width - 4)
    lines, line, used = [], [], 0
    for token, value in tokens:
        sgr = BLOCK + next(
            (s for t, s in SYNTAX if token is not None and token in t), ""
        )
        for n, piece in enumerate(value.replace("\t", "    ").split("\n")):
            if n:
                lines.append(line)
                line, used = [], 0
            room = inner - used
            if piece and room > 0:
                line.append((piece[:room], sgr))
                used += min(len(piece), room)
    if line:
        lines.append(line)
    while lines and not lines[-1]:
        lines.pop()
    pad = [(" " * width, BLOCK)]
    return [
        pad,
        *(
            [
                ("  ", BLOCK),
                *line,
                (" " * (width - 2 - sum(len(t) for t, _ in line)), BLOCK),
            ]
            for line in lines
        ),
        pad,
    ]


def cell_size():
    try:
        rows, cols, xpx, ypx = struct.unpack(
            "HHHH", fcntl.ioctl(sys.stdout.fileno(), termios.TIOCGWINSZ, b"\0" * 8)
        )
    except OSError:
        return 80, 24, 10, 21
    return cols, rows, (xpx / cols if xpx else 10), (ypx / rows if ypx else 21)


def to_ansi(line):
    return "".join(f"{sgr}{text}\x1b[0m" if sgr else text for text, sgr in line)


HIT = style(fg="bg", bg="warning")
CURRENT_HIT = style(fg="bg", bg="accent")
ESCAPES = re.compile(r"\x1b\]66;[^;]*;|\x07|\x1b\[[0-9;:]*m")
SIZED = re.compile(r"((?:\x1b\[[0-9;:]*m)*)\x1b\]66;([^;]*);([^\x07]*)\x07")


def find(lines, query):
    if not query:
        return []
    pattern = re.compile(re.escape(query), 0 if query != query.lower() else re.I)
    return [
        (n, hit.start(), hit.end())
        for n, line in enumerate(lines)
        for hit in pattern.finditer("".join(ESCAPES.sub("", t) for t, _ in line))
    ]


def sized(text, pos, ranges):
    groups = SIZED.findall(text)
    if not groups:
        return text
    chars = [(c, sgr) for sgr, _, t in groups for c in t]
    fields = dict(f.split("=") for f in groups[0][1].split(":"))
    if "w" in fields:
        end = pos + len(chars)
        marks = [m for s, e, m in ranges if s < end and e > pos]
        if not marks:
            return text
        mark = CURRENT_HIT if CURRENT_HIT in marks else marks[0]
        return (
            "".join(
                f"\x1b[0m{sgr}{mark}\x1b]66;{meta};{body}\x07"
                for sgr, meta, body in groups
            )
            + "\x1b[0m"
        )
    cuts = sorted(
        {0, len(chars)}
        | {min(max(c - pos, 0), len(chars)) for s, e, _ in ranges for c in (s, e)}
    )
    out = []
    for a, b in zip(cuts, cuts[1:]):
        hit = next((m for s, e, m in ranges if s < pos + b and e > pos + a), "")
        for c, sgr in chars[a:b]:
            out.append(f"\x1b[0m{sgr}{hit}\x1b]66;{groups[0][1]};{c}\x07")
    return "".join(out) + "\x1b[0m"


def highlight(line, ranges):
    out, pos = [], 0
    for text, sgr in line:
        if not text or "\x1b" in text:
            out.append((sized(text, pos, ranges), sgr))
            pos += len(ESCAPES.sub("", text))
            continue
        k = 0
        for start, end, mark in ranges:
            a, b = max(start - pos, k), min(end - pos, len(text))
            if a >= b:
                continue
            if a > k:
                out.append((text[k:a], sgr))
            out.append((text[a:b], sgr + mark))
            k = b
        if k < len(text):
            out.append((text[k:], sgr))
        pos += len(text)
    return out


KEYS = {
    "j": 1,
    "\x1b[B": 1,
    "\x0e": 1,
    "\r": 1,
    "k": -1,
    "\x1b[A": -1,
    "\x10": -1,
    "d": "half",
    "\x04": "half",
    "u": "-half",
    "\x15": "-half",
    " ": "page",
    "f": "page",
    "\x1b[6~": "page",
    "\x06": "page",
    "b": "-page",
    "\x1b[5~": "-page",
    "\x02": "-page",
    "g": "top",
    "\x1b[H": "top",
    "G": "bottom",
    "\x1b[F": "bottom",
    "+": "zoom",
    "=": "zoom",
    "-": "-zoom",
    "0": "reset",
    "l": "pan",
    "\x1b[C": "pan",
    "h": "-pan",
    "\x1b[D": "-pan",
}


def main():
    if len(sys.argv) != 2:
        sys.exit("usage: md-read <file.md|diagram|image>")
    path = Path(sys.argv[1])
    suffix = path.suffix.lower()
    kind = DIAGRAM_FILES.get(suffix) or (
        "markdown" if suffix in MARKDOWN_FILES else "image"
    )
    if not sys.stdout.isatty():
        sys.exit("md-read: stdout is not a terminal")

    wake_r, wake_w = os.pipe()
    renders = Renders(wake_w)
    images = Images()
    signal.signal(signal.SIGWINCH, lambda *_: os.write(wake_w, b"r"))

    fd = sys.stdin.fileno()
    saved = termios.tcgetattr(fd)
    tty.setraw(fd)
    sys.stdout.write("\x1b[?1049h\x1b[?25l")
    top, lines, mtime = 0, [], None
    level, pan, max_pan = 0, 0, 0
    query, typing, hits, focus, origin = "", None, [], 0, 0

    def layout():
        nonlocal lines, pan, max_pan
        cols, rows, cw, ch = cell_size()
        wide = cols - 4
        width = min(MAX_WIDTH, wide) if kind == "markdown" else wide
        doc = Document(renders, images, (cw, ch), path.parent, wide, 1.25**level, pan)
        try:
            if kind == "markdown":
                body = doc.render(path.read_text(), width)
            elif kind == "image":
                body = doc.image(str(path), width, rows - 3)
            else:
                body = doc.visual(kind, path.read_text().rstrip("\n"), width, rows - 3)
        except OSError as error:
            body = [[(f"⚠ {error}", style("error"))]]
        margin, gutter = " " * ((cols - width) // 2), " " * ((cols - wide) // 2)
        lines = [
            [(gutter if line and line[0][1] == WIDE else margin, ""), *line]
            for line in [[], *body, []]
        ]
        max_pan = doc.max_pan
        pan = min(pan, max_pan)
        if typing or query:
            search(typing if typing is not None else query, top, reveal=False)
        return rows

    def search(text, start, reveal=True):
        nonlocal hits, focus
        hits = find(lines, text)
        focus = next((k for k, hit in enumerate(hits) if hit[0] >= start), 0)
        if reveal:
            show()

    def show():
        nonlocal top
        if not hits:
            return
        line, view = hits[focus][0], cell_size()[1] - 1
        if not top <= line < top + view:
            top = max(0, line - view // 3)

    def draw(rows):
        nonlocal top
        view = rows - 1
        top = max(0, min(top, len(lines) - view))
        out = ["\x1b[?2026h\x1b[H\x1b[2J"]
        shown = lines[top : top + view]
        marks = {}
        for k, (n, a, b) in enumerate(hits):
            if top <= n < top + view:
                marks.setdefault(n, []).append(
                    (a, b, CURRENT_HIT if k == focus else HIT)
                )
        for k, line in enumerate(shown):
            mark = line[-1][1] if line else ""
            cut = (mark == CONT and k == 0) or (mark == HEAD and k == len(shown) - 1)
            if top + k in marks:
                line = highlight(line, marks[top + k])
            out.append(("" if cut else to_ansi(line)) + "\r\n")
        end = min(len(lines), top + view)
        pct = 100 if len(lines) <= view else round(100 * end / len(lines))
        zoom = f"  zoom {round(100 * 1.25**level)}%" if level else ""
        hint = "  h/l pan" if max_pan else ""
        if typing is not None:
            found = f"  {len(hits)} found" if hits else "  no match" if typing else ""
            status = f" /{typing}\x1b[7m \x1b[27m{found}  enter keep  esc cancel"
        else:
            found = (
                f"  {focus + 1}/{len(hits)} n/N next"
                if hits
                else f"  no match for {query}"
                if query
                else ""
            )
            status = f" {path.name}  {pct}%{zoom}{hint}{found}  / search  q quit"
        status = status[
            : cell_size()[0] + len(status) - len(ESCAPES.sub("", status)) - 1
        ]
        out.append(f"\x1b[{rows};1H{MUTED}{status}\x1b[0m\x1b[K\x1b[?2026l")
        sys.stdout.write("".join(out))
        sys.stdout.flush()

    try:
        rows = layout()
        mtime = path.stat().st_mtime if path.exists() else None
        draw(rows)
        while True:
            ready, _, _ = select.select([fd, wake_r], [], [], 0.5)
            relayout = False
            if wake_r in ready:
                os.read(wake_r, 1024)
                relayout = True
            if fd in ready:
                view = rows - 1
                for key in re.findall(
                    r"\x1b\[[0-9;]*[A-Za-z~]|.",
                    os.read(fd, 64).decode(errors="ignore"),
                    re.DOTALL,
                ):
                    if typing is not None:
                        if key in ("\r", "\n"):
                            query, typing = typing, None
                            continue
                        if key in ("\x1b", "\x03"):
                            query, typing, hits, top = "", None, [], origin
                            continue
                        if key in ("\x7f", "\x08"):
                            typing = typing[:-1]
                        elif key == "\x15":
                            typing = ""
                        elif len(key) == 1 and key.isprintable():
                            typing += key
                        else:
                            continue
                        top = origin
                        search(typing, origin)
                        continue
                    if key == "\x1b" and query:
                        query, hits = "", []
                        continue
                    if key in ("q", "\x1b", "\x03"):
                        return
                    action = KEYS.get(key)
                    if key == "/":
                        typing, origin = "", top
                    elif key in ("n", "N") and hits:
                        focus = (focus + (1 if key == "n" else -1)) % len(hits)
                        show()
                    elif key == "r":
                        relayout = True
                    elif isinstance(action, int):
                        top += action
                    elif action in ("half", "-half"):
                        top += view // 2 * (-1 if action[0] == "-" else 1)
                    elif action in ("page", "-page"):
                        top += (view - 1) * (-1 if action[0] == "-" else 1)
                    elif action == "top":
                        top = 0
                    elif action == "bottom":
                        top = len(lines)
                    elif action in ("zoom", "-zoom", "reset"):
                        step = {"zoom": 1, "-zoom": -1}.get(action, -level)
                        level = max(-6, min(10, level + step))
                        pan = 0 if action == "reset" else pan
                        anchor = top / max(1, len(lines))
                        rows = layout()
                        top = round(anchor * len(lines))
                    elif action in ("pan", "-pan"):
                        step = max(4, cell_size()[0] // 8)
                        pan = max(
                            0, min(max_pan, pan + (step if action == "pan" else -step))
                        )
                        relayout = True
            current = path.stat().st_mtime if path.exists() else None
            if current != mtime:
                mtime, relayout = current, True
            if relayout:
                rows = layout()
            draw(rows)
    finally:
        images.clear()
        sys.stdout.write("\x1b[?25h\x1b[?1049l")
        sys.stdout.flush()
        termios.tcsetattr(fd, termios.TCSADRAIN, saved)


if __name__ == "__main__":
    main()
    os._exit(0)
