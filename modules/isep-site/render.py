import hashlib
import html
import json
import os
import re
import shutil
import subprocess
import time
from pathlib import Path

CACHE = Path(os.environ["STATE_DIRECTORY"]) / os.environ["RENDER_VERSION"]
CACHE.mkdir(exist_ok=True)
for stale in CACHE.parent.iterdir():
    if stale != CACHE:
        shutil.rmtree(stale, ignore_errors=True)
NOTES = Path(os.environ["NOTES"])
THEME = Path(os.environ["THEME"])
SKETCH = Path(os.environ["SKETCH"]).read_text()
COMMANDS = {
    "plantuml": [os.environ["PLANTUML"], "-pipe", "-tsvg", "-charset", "UTF-8"],
    "dot": [os.environ["DOT"], "-Tsvg"],
    "typst": [
        os.environ["TYPST"],
        "compile",
        "--root",
        "/var/empty",
        "--format",
        "svg",
        "-",
        "-",
    ],
}
COMMANDS["sketch"] = COMMANDS["typst"]
KINDS = {
    "plantuml": "plantuml",
    "puml": "plantuml",
    "dot": "dot",
    "graphviz": "dot",
    "typst": "typst",
    "sketch": "sketch",
}
INKS = ["fg", "muted", "accent", "red", "green", "yellow", "blue", "magenta", "cyan"]
SKIP = {"node_modules", "archive"}
FENCE = re.compile(r"(`{3,}|~{3,})\s*([\w-]*)")


def normalise(text):
    """Return text without blockquote or list indentation and cloze markers."""
    text = text.replace("{?", "").replace("?}", "")
    lines = (
        re.sub(r"[ \t]+$", "", re.sub(r"^[ \t>]*", "", line))
        for line in text.split("\n")
    )
    return "\n".join(lines).strip()


def notes():
    """Return every served note path."""
    for root, dirs, files in os.walk(NOTES, followlinks=True):
        dirs[:] = [d for d in dirs if not d.startswith(".") and d not in SKIP]
        for name in files:
            if name.endswith(".md"):
                yield Path(root) / name


def diagrams(text):
    """Yield (kind, source) for every PlantUML or Graphviz fence in a note."""
    fence, kind, body = None, None, []
    for raw in text.split("\n"):
        line = re.sub(r"^[ \t>]*", "", raw)
        if fence is None:
            m = FENCE.match(line)
            if m:
                fence, kind, body = m.group(1), KINDS.get(m.group(2).lower()), []
        elif line.rstrip().startswith(fence) and not line.strip(fence[0]).strip():
            if kind:
                yield kind, normalise("\n".join(body))
            fence = None
        else:
            body.append(raw)


def palette(theme):
    """Return the site's CSS variables from the rendered theme."""
    found = dict(re.findall(r"--([\w-]+):\s*([^;]+);", theme))
    colour = {
        k: v.strip()
        for k, v in found.items()
        if re.fullmatch(r"#[0-9a-fA-F]{3,8}", v.strip())
    }
    font = found.get("sans", "sans-serif").strip().strip('"')
    if not re.fullmatch(r"[\w .-]+", font):
        font = "sans-serif"
    return colour, font


def themed(kind, source, theme):
    c, font = palette(theme)
    fg, soft, muted = (
        c.get("fg", "#dddddd"),
        c.get("soft", "#bbbbbb"),
        c.get("muted", "#888888"),
    )
    raise_, line = c.get("raise", "#333333"), c.get("line", "#555555")
    page = "#set page(width: auto, height: auto, margin: 2pt, fill: none)\n"
    if kind == "sketch":
        inks = ", ".join(f'{k}: rgb("{c.get(k, fg)}")' for k in INKS)
        text = json.dumps(source, ensure_ascii=False)
        return f'{SKETCH}\n{page}#set text(font: "{font}")\n#draw({text}, ({inks}))\n'
    if kind == "typst":
        inks = "".join(f'#let {k} = rgb("{c[k]}")\n' for k in INKS if k in c)
        return (
            page
            + f'#set text(fill: rgb("{fg}"), font: "{font}", size: 11.25pt)\n'
            + inks
            + source
        )
    if kind == "dot":
        head = (
            f'bgcolor="transparent"; fontname="{font}"; fontcolor="{fg}"; '
            f'node [fontname="{font}", fontcolor="{fg}", color="{muted}", style=filled, fillcolor="{raise_}"]; '
            f'edge [fontname="{font}", fontcolor="{soft}", color="{muted}"];\n'
        )
        at = source.find("{")
        return source if at < 0 else source[: at + 1] + "\n" + head + source[at + 1 :]
    head = "\n".join(
        [
            "skinparam backgroundColor transparent",
            f"skinparam defaultFontName {font}",
            f"skinparam defaultFontColor {fg}",
            f"skinparam ArrowColor {muted}",
            f"skinparam ArrowFontColor {soft}",
            f"skinparam BorderColor {muted}",
            f"<style>\nroot {{ FontColor {fg}; LineColor {muted}; FontName {font} }}\n"
            f"element {{ BackGroundColor {raise_}; LineColor {line} }}\n</style>",
        ]
    )
    if "C4" in source:
        tail = "\n".join(
            [
                f'UpdateBoundaryStyle($fontColor="{fg}", $borderColor="{muted}")',
                f'UpdateSystemBoundaryStyle($fontColor="{fg}", $borderColor="{muted}")',
                f'UpdateContainerBoundaryStyle($fontColor="{fg}", $borderColor="{muted}")',
                f'UpdateRelStyle("{soft}", "{muted}")',
            ]
        )
        at = source.rfind("@enduml")
        source = (
            source[:at] + tail + "\n" + source[at:] if at >= 0 else source + "\n" + tail
        )
    lines = source.split("\n")
    for i, text in enumerate(lines):
        if text.strip().startswith("@start"):
            return "\n".join(lines[: i + 1] + [head] + lines[i + 1 :])
    return "@startuml\n" + head + "\n" + source + "\n@enduml\n"


def failure(message):
    """Return an SVG that shows why a diagram could not be drawn."""
    rows = message.strip().splitlines()[:12] or ["render failed"]
    text = "".join(
        f'<text x="8" y="{20 + 18 * i}">{html.escape(r[:120])}</text>'
        for i, r in enumerate(rows)
    )
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="720" '
        f'height="{30 + 18 * len(rows)}" font-family="monospace" font-size="13" '
        f'fill="#e06c75">{text}</svg>'
    ).encode()


def draw(kind, source, theme):
    try:
        done = subprocess.run(
            COMMANDS[kind],
            input=themed(kind, source, theme).encode(),
            capture_output=True,
            timeout=60,
        )
    except subprocess.TimeoutExpired:
        return failure("render timed out")
    if b"<svg" in done.stdout[:4096]:
        return done.stdout
    error = done.stderr.decode(errors="replace")
    panic = re.match(r"error: panicked with: (.*)", error)
    return failure(panic.group(1) if panic else error or "render failed")


def sync(theme):
    wanted = set()
    for path in notes():
        try:
            text = path.read_text(errors="replace")
        except OSError:
            continue
        for kind, source in diagrams(text):
            key = hashlib.sha256(f"{kind}\0{theme}\0{source}".encode()).hexdigest()
            wanted.add(f"{key}.svg")
            target = CACHE / f"{key}.svg"
            if not target.exists():
                partial = target.with_suffix(".tmp")
                partial.write_bytes(draw(kind, source, theme))
                partial.replace(target)
    for old in CACHE.iterdir():
        if old.name not in wanted:
            old.unlink(missing_ok=True)


def signature():
    stamps = []
    for path in [THEME, *notes()]:
        try:
            s = path.stat()
            stamps.append((str(path), s.st_mtime_ns, s.st_size))
        except OSError:
            pass
    return sorted(stamps)


seen = None
while True:
    now = signature()
    if now != seen:
        seen = now
        try:
            sync(THEME.read_text())
        except OSError:
            seen = None
    time.sleep(3)
