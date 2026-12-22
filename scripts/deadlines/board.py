#!/usr/bin/env python3

import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
from datetime import datetime
from pathlib import Path
from typing import NoReturn
from urllib.parse import unquote, urlparse

HOME = Path.home()
NOTES = HOME / "notes" / "isep"
AGENDA = HOME / ".local" / "state" / "quickshell" / "agenda.json"
COLORS = HOME / ".local" / "share" / "theme-engine" / "bare-colors.json"
RENDERS = HOME / ".cache" / "deadlines-render"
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
REPOS = HOME / "repos"
FRONT = re.compile(r"\A---\n(.*?)\n---\n?(.*)\Z", re.DOTALL)
TASK = re.compile(r"^(\s*)[-*+] \[([ xX])\][ \t]*(.*)$")
URL = re.compile(r"https?://[^\s<>()\[\]`\"']+")
PATH = re.compile(r"(?<![\w/])(~/|/home/[^/\s]+/|materials/)[^\s<>()\[\]`\"']+")
NOTE_KINDS = (".md", ".html")
RECENT = 4
KINDS = ("delivery", "presentation", "test", "exam")
TALKS = KINDS[1:]


def die(msg) -> NoReturn:
    print(f"board: {msg}", file=sys.stderr)
    sys.exit(1)


def split(path):
    text = path.read_text(errors="replace")
    match = FRONT.match(text)
    meta, body, offset = {}, text, 0
    if match:
        for line in match[1].splitlines():
            name, _, value = line.partition(":")
            meta[name.strip()] = value.strip().strip("\"'")
        body = match[2]
        offset = text[: match.start(2)].count("\n")
    return meta, body, offset


def due_ms(text):
    try:
        return int(
            datetime.strptime(text, "%d/%m/%Y %H:%M").astimezone().timestamp() * 1000
        )
    except ValueError:
        return 0


def typst(src):
    """Return the path of a PNG of a typst block in the theme's colours, or None."""
    try:
        colors = json.loads(COLORS.read_text())
    except (OSError, ValueError):
        colors = {}
    fg = colors.get("fg", "#e4e4e4")
    full = "".join(
        f'#let {name} = rgb("{colors[key]}")\n'
        for name, key in INKS.items()
        if key in colors
    )
    full += src
    renderer = shutil.which("system-manager")
    if not renderer:
        return None
    version = os.path.realpath(renderer)
    key = hashlib.sha1(f"{version}\0{fg}\0{full}".encode()).hexdigest()
    png, err = RENDERS / f"{key}.png", RENDERS / f"{key}.err"
    if png.exists():
        return str(png)
    if err.exists():
        return None
    RENDERS.mkdir(parents=True, exist_ok=True)
    source = RENDERS / f"{key}.src"
    source.write_text(full)
    try:
        done = subprocess.run(
            [renderer, "render", "typst", str(source), str(png), fg, "1"],
            capture_output=True,
            text=True,
            timeout=60,
        )
        failed = done.returncode != 0 and done.stderr
    except subprocess.TimeoutExpired:
        failed = "render timed out"
    source.unlink(missing_ok=True)
    if failed or not png.exists():
        err.write_text(failed or "render failed")
        return None
    return str(png)


def blocks(body, offset):
    """Split a body into markdown text and checklist items with their indented lines."""
    out, text, fence = [], [], False
    lines = body.split("\n")
    i = 0

    def flush():
        md = "\n".join(text).strip("\n")
        if md.strip():
            out.append({"kind": "text", "md": md})
        text.clear()

    while i < len(lines):
        line = lines[i]
        opening = re.match(r"\s*(`{3,}|~{3,})\s*typst\b", line)
        if not fence and opening:
            close = re.compile(rf"\s*{opening[1]}\s*$")
            j = i + 1
            while j < len(lines) and not close.match(lines[j]):
                j += 1
            image = typst("\n".join(lines[i + 1 : j]))
            if image:
                flush()
                out.append({"kind": "typst", "image": image})
            else:
                text.extend(lines[i : j + 1])
            i = j + 1
            continue
        if line.lstrip().startswith("```"):
            fence = not fence
        task = None if fence else TASK.match(line)
        if not task:
            text.append(line)
            i += 1
            continue
        flush()
        indent = len(task[1])
        more = []
        j = i + 1
        while j < len(lines) and (
            not lines[j].strip()
            or len(lines[j]) - len(lines[j].lstrip()) > indent
            and not TASK.match(lines[j])
        ):
            more.append(lines[j])
            j += 1
        while more and not more[-1].strip():
            more.pop()
            j -= 1
        width = min((len(m) - len(m.lstrip()) for m in more if m.strip()), default=0)
        out.append(
            {
                "kind": "task",
                "line": offset + i + 1,
                "done": task[2] != " ",
                "text": task[3].strip(),
                "more": "\n".join(m[width:] for m in more),
            }
        )
        i = j
    flush()
    return [b for b in out if b["kind"] != "task" or b["text"]]


def links(body, home):
    seen, out = set(), []
    for found in URL.findall(body):
        url = found.rstrip(".,;:")
        if url not in seen:
            seen.add(url)
            parts = urlparse(url)
            label = unquote(parts.path.strip("/")) or parts.netloc
            out.append({"kind": "url", "label": label, "target": url})
    for match in PATH.finditer(body):
        raw = match[0].rstrip(".,;:")
        path = (
            home / raw
            if raw.startswith("materials/")
            else Path(os.path.expanduser(raw))
        )
        if str(path) in seen or not path.exists():
            continue
        seen.add(str(path))
        repo = path.is_dir() and path.parent == REPOS
        out.append(
            {
                "kind": "repo" if repo else "dir" if path.is_dir() else "file",
                "label": path.name,
                "target": str(path),
            }
        )
    return out


def lesson(code, at):
    """The class of this course in agenda.json that is on at `at` (ms), or None."""
    try:
        rows = json.loads(AGENDA.read_text()).get("events", [])
    except (OSError, ValueError):
        return None
    name = re.compile(rf"\b{re.escape(code)}\b", re.IGNORECASE)
    for r in rows:
        if r.get("file") or r.get("allDay") or not name.search(r.get("title", "")):
            continue
        start = datetime.fromisoformat(r["start"]).timestamp() * 1000
        end = datetime.fromisoformat(r["end"]).timestamp() * 1000
        if start <= at < end:
            return {"end": int(end), "room": r.get("location", "")}
    return None


def work(home, slug):
    for folder in (home / "deadlines" / slug, home / "deadlines" / "done" / slug):
        note = folder / "index.md"
        if slug and note.is_file():
            return {
                "slug": slug,
                "title": heading(note),
                "files": [{"kind": "file", "label": "note", "target": str(note)}]
                + files(folder),
            }
    return None


def label(kind, title):
    """Return the display name: the kind, then the deadline's own short name."""
    name = title if title[:2].isupper() else title[:1].lower() + title[1:]
    word = kind.capitalize()
    return word if name.lower() in ("", kind) else f"{word} {name}"


def heading(note):
    _, body, _ = split(note)
    found = re.search(r"^#[ \t]+(.+)$", body, re.MULTILINE)
    return found[1].strip() if found else note.parent.name.replace("-", " ")


def deadline(path, home):
    meta, body, offset = split(path)
    heading = re.search(r"^#[ \t]+(.+)$", body, re.MULTILINE)
    title = heading[1].strip() if heading else path.parent.name.replace("-", " ")
    if heading:
        offset += body[: heading.end()].count("\n")
        body = body[heading.end() :]
    parts = blocks(body, offset)
    tasks = [b for b in parts if b["kind"] == "task"]
    due = due_ms(meta.get("due", ""))
    kind = meta.get("kind") if meta.get("kind") in KINDS else "delivery"
    held = lesson(home.name, due) if kind != "delivery" and due else None
    return {
        "file": str(path),
        "title": title,
        "label": label(kind, title),
        "kind": kind,
        "dueText": meta.get("due", ""),
        "due": due,
        "end": held["end"] if held else 0,
        "room": held["room"] if held else "",
        "for": work(home, meta.get("for", "")) if kind == "presentation" else None,
        "blocks": parts,
        "total": len(tasks),
        "ticked": sum(t["done"] for t in tasks),
        "links": links(body, home),
        "files": files(path.parent),
    }


def files(folder):
    found = [
        p
        for p in folder.iterdir()
        if p.name != "index.md" and not p.name.startswith(".")
    ]
    found.sort(key=lambda p: (not p.is_dir(), p.name.lower()))
    return [
        {
            "kind": "dir" if p.is_dir() else "file",
            "label": p.name + ("/" if p.is_dir() else ""),
            "target": str(p),
        }
        for p in found
    ]


def note_title(path):
    if path.suffix == ".md":
        for line in path.read_text(errors="replace").splitlines():
            if line.startswith("# "):
                return line[2:].strip()
    return path.stem.replace("-", " ")


def recent(home):
    found = [
        p for p in (home / "notes").rglob("*") if p.suffix in NOTE_KINDS and p.is_file()
    ]
    found.sort(key=lambda p: p.stat().st_mtime, reverse=True)
    return [
        {
            "path": str(p),
            "title": note_title(p),
            "when": int(p.stat().st_mtime * 1000),
        }
        for p in found[:RECENT]
    ]


def course(home):
    folder = home / "deadlines"
    open_ = sorted(folder.glob("*/index.md")) if folder.is_dir() else []
    main = home / f"{home.name}.md"
    items = [deadline(p, home) for p in open_]
    items.sort(key=lambda d: (d["due"] == 0, d["due"]))
    past = sorted(folder.glob("done/*/index.md")) if folder.is_dir() else []
    return {
        "code": home.name,
        "home": str(home),
        "file": str(main) if main.is_file() else "",
        "done": len(list((folder / "done").glob("*/index.md"))),
        "notes": recent(home),
        "deadlines": items,
        "work": [
            {"slug": p.parent.name, "title": heading(p)}
            for p in open_ + past
            if split(p)[0].get("kind") not in TALKS
        ],
    }


def cmd_list():
    homes = sorted(
        p
        for p in NOTES.iterdir()
        if p.is_dir() and not p.name.startswith(".") and p.name != "archive"
    )
    print(json.dumps({"courses": [course(h) for h in homes]}, ensure_ascii=False))


def cmd_toggle(name, line):
    path = Path(name).resolve()
    if (
        path.name != "index.md"
        or path.parent.parent.name != "deadlines"
        or path.parent.name == "done"
        or not path.is_file()
    ):
        die(f"{name} is not a deadlines/<title>/index.md note")
    lines = path.read_text().split("\n")
    index = int(line) - 1
    task = TASK.match(lines[index]) if 0 <= index < len(lines) else None
    if not task:
        die(f"line {line} of {name} is not a checklist item")
    mark = " " if task[2] != " " else "x"
    at = lines[index].index("[") + 1
    lines[index] = lines[index][:at] + mark + lines[index][at + 1 :]
    path.write_text("\n".join(lines))


def cmd_watch():
    os.execvp(
        "inotifywait",
        [
            "inotifywait",
            "-m",
            "-r",
            "-q",
            "-e",
            "close_write,moved_to,moved_from,delete,create",
            "--exclude",
            r"/(materials|archive|\.[^/]*)(/|$)",
            "--format",
            "%w%f",
            str(NOTES),
        ],
    )


def main():
    args = sys.argv[1:]
    match args:
        case ["list"]:
            cmd_list()
        case ["toggle", name, line]:
            cmd_toggle(name, line)
        case ["watch"]:
            cmd_watch()
        case _:
            die("usage: board list | toggle <file> <line> | watch")


if __name__ == "__main__":
    main()
