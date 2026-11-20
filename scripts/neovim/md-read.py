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
from mdit_py_plugins.front_matter import front_matter_plugin
from mdit_py_plugins.tasklists import tasklists_plugin
from pygments import lex
from pygments.lexers import get_lexer_by_name
from pygments.token import Comment, Keyword, Name, Number, Operator, String
from pygments.util import ClassNotFound
from pylatexenc.latex2text import LatexNodes2Text
from wcwidth import wcswidth

MAX_WIDTH = 100
MAX_FACTOR = 4
WIDE = "\x1b[m"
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


RULE = style("border")
MUTED = style("fgMuted")
BLOCK = style(bg="bgDim")

SYNTAX = [
    (Comment, style("fgMuted", italic=True)),
    (String, style("green")),
    (Number, style("yellow")),
    (Keyword, style("magenta")),
    (Name.Function, style("blue")),
    (Name.Builtin, style("cyan")),
    (Name.Class, style("yellow")),
    (Name.Decorator, style("cyan")),
    (Operator, style("fgDim")),
]


SCRIPTS = {
    "^": dict(zip("0123456789+-=()in", "⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻⁼⁽⁾ⁱⁿ")),
    "_": dict(
        zip("0123456789+-=()aehijklmnoprstuvx", "₀₁₂₃₄₅₆₇₈₉₊₋₌₍₎ₐₑₕᵢⱼₖₗₘₙₒₚᵣₛₜᵤᵥₓ")
    ),
}


def inline_math(src):
    def script(m):
        table, body = SCRIPTS[m[1]], m[2] or m[3]
        return (
            "".join(table[c] for c in body) if all(c in table for c in body) else m[0]
        )

    return (
        LatexNodes2Text()
        .latex_to_text(re.sub(r"([\^_])(?:\{([^{}]*)\}|(\w))", script, src))
        .strip()
    )


def width_of(text):
    return max(0, wcswidth(text))


class Renders:
    """Renders diagrams and math through system-manager render, and images through magick."""

    def __init__(self, wake):
        self.dir = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "md-read"
        self.dir.mkdir(parents=True, exist_ok=True)
        renderer = shutil.which("system-manager") or ""
        self.version = os.path.realpath(renderer) if renderer else ""
        self.salt = f"{self.version}\0{__file__}"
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
                scale, gaps = (1 if kind == "plantuml" else 2) * factor, []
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
        self.depth, self.max_pan = 0, 0
        self.images = images
        self.cell = cell
        self.md = (
            MarkdownIt("commonmark", {"breaks": False})
            .enable(["table", "strikethrough"])
            .use(front_matter_plugin)
            .use(dollarmath_plugin, double_inline=True)
            .use(amsmath_plugin)
            .use(tasklists_plugin)
        )
        self.math_color = PALETTE.get("fg", "#e4e4e4")

    def render(self, source, width):
        self.source = source.split("\n")
        return self.blocks(SyntaxTreeNode(self.md.parse(source)).children, width)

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
            if level == 1:
                h1 = style("bg", "accent", bold=True)
                return [
                    [(" ", h1), *[(t, h1) for t, _ in line], (" ", h1)]
                    for line in wrap(spans, width - 2)
                ]
            return wrap(
                [("#" * level + " ", style("accent", bold=True)), *spans], width
            )
        if kind == "paragraph":
            kids = [
                c
                for c in node.children[0].children
                if c.type != "softbreak" and (c.type != "text" or c.content.strip())
            ]
            if len(kids) == 1 and kids[0].type == "image":
                return self.picture(kids[0], width)
            return wrap(self.inline(node.children[0]), width)
        if kind in ("fence", "code_block"):
            lang = node.info.strip().split(" ")[0].lower() if kind == "fence" else ""
            if lang in VISUAL:
                return self.visual(VISUAL[lang], node.content.rstrip("\n"), width)
            return code_block(node.content.rstrip("\n"), lang, width)
        if kind in ("math_block", "math_block_label"):
            return self.visual("math", node.content.strip(), width)
        if kind == "amsmath":
            return self.visual("math", node.content.strip(), width)
        if kind == "blockquote":
            bar = ("│ ", style("border"))
            return [[bar, *line] for line in self.blocks(node.children, width - 2)]
        if kind in ("bullet_list", "ordered_list"):
            return self.list(node, width)
        if kind == "table":
            return self.table(node, width)
        if kind == "hr":
            return [[("─" * width, RULE)]]
        if kind == "html_block":
            return [[(line, MUTED)] for line in node.content.rstrip("\n").split("\n")]
        return None

    def list(self, node, width):
        ordered = node.type == "ordered_list"
        start = int(node.attrs.get("start", 1)) if ordered else 1
        marker_width = len(f"{start + len(node.children) - 1}.") + 1 if ordered else 2
        out = []
        for k, item in enumerate(node.children):
            task = not ordered and item.attrs.get("class") == "task-list-item"
            marker = f"{start + k}." if ordered else "" if task else "•"
            body = self.blocks(
                item.children,
                width - marker_width,
                gap=not node.meta.get("tight", True),
            ) or [[]]
            for n, line in enumerate(body):
                head = (
                    ("" if task else marker.ljust(marker_width))
                    if n == 0
                    else " " * marker_width
                )
                out.append([(head, style("accent")), *line])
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
        edge = lambda left, mid, right: [
            (left + mid.join("─" * (w + 2) for w in widths) + right, RULE)
        ]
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
        color = self.math_color if kind == "math" else ""
        state = self.renders.get(kind, src, color)
        if state[0] == "ok":
            base = 1 if kind == "plantuml" else 2
            return self.place(
                state, width, height, self.sharper(kind, src, base, color)
            )
        note = f"⚠ {state[1]}" if state[0] == "error" else "rendering…"
        return [
            *code_block(src, "latex" if kind == "math" else kind, width),
            [(note, MUTED)],
        ]

    def inline(self, node, base=""):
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
                    (inline_math(n.content), current + style("magenta", italic=True))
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

        for child in node.children:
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


def code_block(src, lang, width):
    try:
        tokens = list(lex(src, get_lexer_by_name(lang))) if lang else [(None, src)]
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
        return rows

    def draw(rows):
        nonlocal top
        view = rows - 1
        top = max(0, min(top, len(lines) - view))
        out = ["\x1b[H"]
        for line in lines[top : top + view]:
            out.append(to_ansi(line) + "\x1b[K\r\n")
        out.append("\x1b[J")
        end = min(len(lines), top + view)
        pct = 100 if len(lines) <= view else round(100 * end / len(lines))
        zoom = f"  zoom {round(100 * 1.25**level)}%" if level else ""
        hint = "  h/l pan" if max_pan else ""
        status = f" {path.name}  {pct}%{zoom}{hint}  q quit"
        out.append(f"\x1b[{rows};1H{MUTED}{status}\x1b[0m\x1b[K")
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
                    if key in ("q", "\x1b", "\x03"):
                        return
                    action = KEYS.get(key)
                    if key == "r":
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
