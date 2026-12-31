import base64
import difflib
import json
import os
import re
import select
import shlex
import signal
import socket
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
CLAUDE = os.path.join(HOME, ".claude")
REGISTRY = os.path.join(CLAUDE, "sessions")
PROJECTS = os.path.join(CLAUDE, "projects")
TICK = 0.5
HISTORY = 400
TAIL = 256 << 10
USAGE = "claude-usage.json"
UPLOAD = 15 << 20
SHOT = re.compile(
    r"\n*\[attached image: (/\S+/claude-phone-images/([0-9a-f]{16}\.(?:jpg|png)))\]"
)
BUILTIN = [
    ("add-dir", "Add a working directory"),
    ("clear", "Clear the conversation and start fresh"),
    (
        "compact",
        "Summarise the conversation to free context, optionally with instructions",
    ),
    ("context", "Show what is using the context window"),
    ("cost", "Show this session's token use"),
    ("exit", "End the session"),
    ("init", "Write a CLAUDE.md for this project"),
    ("model", "Switch model, for example /model opus"),
    ("review", "Review a pull request"),
    ("todos", "Show the todo list"),
]
ASK_SLACK = 10_000
DIRS = 12
ENDED = 12
ENDED_EVERY = 5
START_WAIT = 25
PHONE_SLACK = 5
FLOAT_WORKSPACE = 5
STARTING = []
TITLES = {}
SKIP = ("<local-command-caveat>", "<task-notification>", "<system-reminder>", "Caveat:")
KEYS = {
    "enter": ("Enter", b"\r"),
    "esc": ("Escape", b"\x1b"),
    "up": ("Up", b"\x1b[A"),
    "down": ("Down", b"\x1b[B"),
    "tab": ("Tab", b"\t"),
    "space": ("Space", b" "),
}


def emit(message):
    sys.stdout.write(json.dumps(message, separators=(",", ":")) + "\n")
    sys.stdout.flush()


def home(path):
    return (
        "~" + path[len(HOME) :] if path == HOME or path.startswith(HOME + "/") else path
    )


def alive(pid):
    try:
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            return b"claude" in f.read()
    except OSError:
        return False


def starting(names, found):
    for name in names:
        pid = name.split(".", 1)[0]
        if (
            not name.endswith(".key")
            or not pid.isdigit()
            or pid in found
            or not alive(int(pid))
        ):
            continue
        try:
            cwd = os.readlink(f"/proc/{pid}/cwd")
            started = os.path.getmtime(os.path.join(REGISTRY, name))
        except OSError:
            continue
        found[pid] = {
            "pid": int(pid),
            "cwd": cwd,
            "kind": "interactive",
            "name": os.path.basename(cwd) or "~",
            "status": "waiting",
            "waitingFor": "trust this folder",
            "statusUpdatedAt": int(started * 1000),
            "trust": True,
        }


def registry():
    found = {}
    try:
        names = os.listdir(REGISTRY)
    except OSError:
        return found
    for name in names:
        if not name.endswith(".json"):
            continue
        try:
            with open(os.path.join(REGISTRY, name)) as f:
                entry = json.load(f)
        except (OSError, ValueError):
            continue
        pid = entry.get("pid")
        if entry.get("kind") == "interactive" and isinstance(pid, int) and alive(pid):
            found[str(pid)] = entry
    starting(names, found)
    return found


def target(entry):
    pane = entry.get("tmux")
    if isinstance(pane, str) and "%" in pane:
        return ("tmux", pane[pane.index("%") :])
    try:
        with open(f"/proc/{entry['pid']}/environ", "rb") as f:
            env = f.read().split(b"\0")
    except OSError:
        return None
    for var in env:
        if var.startswith(b"CLAUDE_DTACH="):
            sock = var.split(b"=", 1)[1].decode()
            if os.path.exists(sock):
                return ("dtach", sock)
    return None


def transcript(entry):
    sid, cwd = entry.get("sessionId", ""), entry.get("cwd", "")
    path = os.path.join(PROJECTS, re.sub(r"[^A-Za-z0-9]", "-", cwd), sid + ".jsonl")
    if os.path.exists(path):
        return path
    try:
        for project in os.listdir(PROJECTS):
            candidate = os.path.join(PROJECTS, project, sid + ".jsonl")
            if os.path.exists(candidate):
                return candidate
    except OSError:
        pass
    return None


def title(entry):
    name = entry.get("name") or os.path.basename(entry.get("cwd", ""))
    if entry.get("nameSource", "derived") != "derived":
        return name
    path = transcript(entry)
    if not path:
        return name
    seen = TITLES.setdefault(path, {"offset": 0, "customTitle": "", "aiTitle": ""})
    end = size(path)
    if end > seen["offset"]:
        with open(path, "rb") as f:
            f.seek(seen["offset"])
            data = f.read(end - seen["offset"])
        complete, newline, _ = data.rpartition(b"\n")
        seen["offset"] += len(complete) + len(newline)
        for line in complete.split(b"\n"):
            if b'-title"' not in line:
                continue
            try:
                found = json.loads(line)
            except ValueError:
                continue
            for field in ("customTitle", "aiTitle"):
                if isinstance(found.get(field), str) and found[field].strip():
                    seen[field] = found[field].strip()
    return seen["customTitle"] or seen["aiTitle"] or name


def flatten(content):
    if isinstance(content, str):
        return content
    parts = []
    for block in content or []:
        if block.get("type") == "text":
            parts.append(block.get("text", ""))
        elif block.get("type") == "image":
            parts.append("[image]")
    return "\n".join(parts)


def unreminded(text):
    return re.sub(
        r"<system-reminder>.*?</system-reminder>", "", text, flags=re.DOTALL
    ).strip()


def prompt(text):
    text = unreminded(text)
    shots = [
        {"k": "image", "id": f"f:{name}:0"}
        for _, name in SHOT.findall(text)
        if os.path.exists(os.path.join(runtime("claude-phone-images"), name))
    ]
    if shots:
        text = SHOT.sub("", text).strip()
        return ([{"k": "user", "text": text}] if text else []) + shots
    if not text or text.startswith(SKIP):
        return []
    command = re.match(r"<command-name>(.*?)</command-name>", text, re.DOTALL)
    if command:
        args = re.search(r"<command-args>(.*?)</command-args>", text, re.DOTALL)
        line = command.group(1).strip()
        if args and args.group(1).strip():
            line += " " + args.group(1).strip()
        return [{"k": "user", "text": line}]
    stdout = re.match(
        r"<local-command-stdout>(.*?)</local-command-stdout>", text, re.DOTALL
    )
    if stdout:
        body = stdout.group(1).strip()
        return [{"k": "note", "text": body[:2000]}] if body else []
    if text.startswith("[Request interrupted"):
        return [{"k": "note", "text": "interrupted"}]
    if text.startswith("This session is being continued"):
        return [{"k": "note", "text": "continued from a compacted conversation"}]
    return [{"k": "user", "text": text}]


def relative(path, cwd):
    if cwd and path.startswith(cwd.rstrip("/") + "/"):
        return path[len(cwd.rstrip("/")) + 1 :]
    return home(path)


def diff(old, new):
    lines = difflib.unified_diff(old.splitlines(), new.splitlines(), lineterm="", n=2)
    return "\n".join(list(lines)[2:])


def tool(block, cwd):
    name, given = block.get("name", "tool"), block.get("input") or {}
    path = relative(given.get("file_path") or given.get("notebook_path") or "", cwd)
    head, body, options, asks = "", "", [], []
    if name == "Bash":
        command = given.get("command", "")
        head = given.get("description") or (command.splitlines()[0] if command else "")
        body = "$ " + command
    elif name == "Edit":
        head = path
        body = diff(given.get("old_string", ""), given.get("new_string", ""))
    elif name == "MultiEdit":
        head = path
        body = "\n".join(
            diff(e.get("old_string", ""), e.get("new_string", ""))
            for e in given.get("edits", [])
        )
    elif name == "Write":
        head = path
        body = "\n".join(
            "+" + line for line in given.get("content", "").splitlines()[:80]
        )
    elif name in ("Read", "NotebookEdit"):
        head = path
    elif name in ("Grep", "Glob"):
        head = given.get("pattern", "")
        if given.get("path"):
            head += " in " + relative(given["path"], cwd)
    elif name == "WebFetch":
        head, body = given.get("url", ""), given.get("prompt", "")
    elif name == "WebSearch":
        head = given.get("query", "")
    elif name in ("Agent", "Task"):
        head, body = given.get("description", ""), given.get("prompt", "")
    elif name == "TodoWrite":
        todos = given.get("todos", [])
        head = f"{len(todos)} todos"
        marks = {"completed": "[x]", "in_progress": "[>]"}
        body = "\n".join(
            f"{marks.get(t.get('status'), '[ ]')} {t.get('content', '')}" for t in todos
        )
    elif name == "AskUserQuestion":
        questions = given.get("questions", [])
        head = questions[0].get("question", "") if questions else ""
        asks = [
            {
                "question": q.get("question", ""),
                "header": q.get("header", ""),
                "multi": bool(q.get("multiSelect")),
                "options": [o.get("label", "") for o in q.get("options", [])],
                "notes": [o.get("description", "") for o in q.get("options", [])],
            }
            for q in questions
        ]
        body = "\n\n".join(
            q.get("question", "")
            + "\n"
            + "\n".join(
                f"{i + 1}. {o.get('label', '')}: {o.get('description', '')}"
                for i, o in enumerate(q.get("options", []))
            )
            for q in questions
        )
    else:
        head = next((v for v in given.values() if isinstance(v, str) and v), "")
        body = json.dumps(given, indent=1, ensure_ascii=False)
    if name.startswith("mcp__"):
        name = " ".join(name.split("__")[1:])
    item = {
        "k": "tool",
        "ref": block.get("id", ""),
        "name": name,
        "head": head.splitlines()[0][:200] if head else "",
        "body": body[:8000],
    }
    if options:
        item["options"] = options
    if asks:
        item["questions"] = asks
    return item


def items(entry, cwd):
    kind = entry.get("type")
    if (
        entry.get("isSidechain")
        or entry.get("isMeta")
        or kind not in ("user", "assistant")
    ):
        return []
    if entry.get("promptSource") == "system":
        return []
    content = (entry.get("message") or {}).get("content")
    if isinstance(content, str):
        return prompt(content) if kind == "user" else [{"k": "text", "text": content}]
    found = []
    for index, block in enumerate(content or []):
        part = block.get("type")
        if part == "text" and block.get("text", "").strip():
            found += (
                prompt(block["text"])
                if kind == "user"
                else [{"k": "text", "text": block["text"].strip()}]
            )
        elif part == "image":
            uuid = entry.get("uuid")
            found.append(
                {"k": "image", "id": f"u:{uuid}:{index}"}
                if uuid
                else {"k": "note", "text": "[image]"}
            )
        elif part == "tool_use":
            found.append(tool(block, cwd))
        elif part == "tool_result":
            ref = block.get("tool_use_id", "")
            inner = block.get("content")
            shots = [
                f"r:{ref}:{i}"
                for i, b in enumerate(inner if isinstance(inner, list) else [])
                if b.get("type") == "image"
            ]
            text = flatten(
                [b for b in inner if b.get("type") != "image"]
                if isinstance(inner, list)
                else inner
            )
            result = {
                "k": "result",
                "ref": ref,
                "text": text[:4000],
                "error": bool(block.get("is_error")),
            }
            if shots:
                result["images"] = shots
            found.append(result)
    return found


def parse(lines, cwd):
    found = []
    for line in lines:
        if '"message"' not in line:
            continue
        try:
            found += items(json.loads(line), cwd)
        except (ValueError, AttributeError, TypeError):
            continue
    return found


def pending(path, cwd):
    try:
        with open(path, "rb") as f:
            f.seek(max(0, os.path.getsize(path) - TAIL))
            lines = f.read().decode(errors="replace").splitlines()[1:]
    except OSError:
        return None
    asked, answered = [], set()
    for item in parse(lines, cwd):
        if item["k"] == "tool":
            asked.append(item)
        elif item["k"] == "result":
            answered.add(item["ref"])
    return next((item for item in reversed(asked) if item["ref"] not in answered), None)


def size(path):
    try:
        return os.path.getsize(path)
    except OSError:
        return 0


def runtime(name):
    run = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    folder = os.path.join(run, name)
    os.makedirs(folder, mode=0o700, exist_ok=True)
    return folder


def asked(entry):
    path = os.path.join(runtime("claude-ask"), entry.get("sessionId", "") + ".json")
    try:
        if (
            os.path.getmtime(path) * 1000
            < (entry.get("statusUpdatedAt") or 0) - ASK_SLACK
        ):
            return None
        with open(path) as f:
            hook = json.load(f)
    except (OSError, ValueError):
        return None
    block = {
        "name": hook.get("tool_name", ""),
        "input": hook.get("tool_input") or {},
        "id": hook.get("tool_use_id", ""),
    }
    return tool(block, entry.get("cwd", ""))


def summary(key, entry):
    cwd = entry.get("cwd", "")
    row = {
        "key": key,
        "id": entry.get("sessionId", ""),
        "name": title(entry),
        "cwd": home(cwd),
        "status": entry.get("status", "idle"),
        "since": entry.get("statusUpdatedAt") or entry.get("startedAt") or 0,
        "via": (target(entry) or ("", ""))[0],
    }
    if entry.get("trust"):
        row["waiting"] = entry["waitingFor"]
        row["ask"] = {
            "k": "tool",
            "ref": "trust",
            "name": "trust",
            "head": f"Let Claude work in {home(cwd)}?",
            "body": "",
            "options": ["No, exit", "Yes, I trust this folder"],
        }
        return row
    if row["status"] == "waiting":
        row["waiting"] = entry.get("waitingFor") or "input"
        path = transcript(entry)
        ask = asked(entry) or (pending(path, cwd) if path else None)
        if ask:
            row["ask"] = ask
    return row


def press(where, keys):
    kind, address = where
    for key in keys:
        if kind == "tmux":
            subprocess.run(
                ["tmux", "send-keys", "-t", address, KEYS[key][0]], check=False
            )
        else:
            subprocess.run(["dtach", "-p", address], input=KEYS[key][1], check=False)
        time.sleep(0.3 if key == "enter" else 0.05)


def typed(where, text):
    kind, address = where
    if kind == "tmux":
        subprocess.run(
            ["tmux", "load-buffer", "-b", "sessions", "-"],
            input=text.encode(),
            check=False,
        )
        subprocess.run(
            ["tmux", "paste-buffer", "-p", "-d", "-b", "sessions", "-t", address],
            check=False,
        )
    else:
        subprocess.run(
            ["dtach", "-p", address],
            input=b"\x1b[200~" + text.encode() + b"\x1b[201~",
            check=False,
        )
    time.sleep(0.12)


def paste(where, text):
    typed(where, text)
    press(where, ["enter"])


class Watch:
    def __init__(self, key, entry):
        self.key = key
        self.sid = entry.get("sessionId")
        self.cwd = entry.get("cwd", "")
        self.entry = entry
        self.path = transcript(entry)
        self.offset = 0
        self.rest = ""
        self.live = os.path.join(runtime("claude-live"), f"{self.sid}.jsonl")
        self.live_offset = size(self.live)
        self.shown = set()

    def history(self):
        if not self.path:
            emit({"t": "history", "key": self.key, "items": []})
            return
        with open(self.path, "rb") as f:
            data = f.read()
        self.offset = len(data)
        text = data.decode(errors="replace")
        complete, _, self.rest = text.rpartition("\n")
        emit(
            {
                "t": "history",
                "key": self.key,
                "items": parse(complete.splitlines(), self.cwd)[-HISTORY:],
            }
        )

    def poll(self):
        self.path = self.path or transcript(self.entry)
        found = []
        if self.path and size(self.path) > self.offset:
            with open(self.path, "rb") as f:
                f.seek(self.offset)
                data = f.read()
            self.offset += len(data)
            text = self.rest + data.decode(errors="replace")
            complete, _, self.rest = text.rpartition("\n")
            found = self.fresh(parse(complete.splitlines(), self.cwd))
        found += self.started()
        if found:
            emit({"t": "items", "key": self.key, "items": found})

    def fresh(self, found):
        kept = []
        for item in found:
            if item["k"] == "tool":
                if item["ref"] in self.shown:
                    continue
                self.shown.add(item["ref"])
            kept.append(item)
        return kept

    def started(self):
        end = size(self.live)
        if end < self.live_offset:
            self.live_offset = 0
        if end <= self.live_offset:
            return []
        with open(self.live, "rb") as f:
            f.seek(self.live_offset)
            data = f.read()
        complete, _, _ = data.rpartition(b"\n")
        self.live_offset += len(complete) + 1 if complete else 0
        found = []
        for line in complete.splitlines():
            try:
                found.append(json.loads(line))
            except ValueError:
                continue
        return self.fresh(found)


def picture(path, ident):
    kind, anchor, index = (ident.split(":") + ["", "", ""])[:3]
    if kind == "f":
        if not re.fullmatch(r"[0-9a-f]{16}\.(jpg|png)", anchor):
            return None
        try:
            with open(os.path.join(runtime("claude-phone-images"), anchor), "rb") as f:
                data = base64.b64encode(f.read()).decode()
        except OSError:
            return None
        return ("image/png" if anchor.endswith(".png") else "image/jpeg"), data
    if kind not in ("r", "u") or not anchor or not index.isdigit() or not path:
        return None
    try:
        with open(path, errors="replace") as f:
            for line in f:
                if anchor not in line or '"image"' not in line:
                    continue
                try:
                    entry = json.loads(line)
                except ValueError:
                    continue
                content = (entry.get("message") or {}).get("content")
                if not isinstance(content, list):
                    continue
                if kind == "u":
                    if entry.get("uuid") != anchor or int(index) >= len(content):
                        continue
                    found = content[int(index)]
                else:
                    blocks = [
                        b
                        for b in content
                        if b.get("type") == "tool_result"
                        and b.get("tool_use_id") == anchor
                    ]
                    if not blocks or not isinstance(blocks[0].get("content"), list):
                        continue
                    inner = blocks[0]["content"]
                    if int(index) >= len(inner):
                        continue
                    found = inner[int(index)]
                source = found.get("source") or {}
                if found.get("type") == "image" and source.get("type") == "base64":
                    return source.get("media_type", ""), source.get("data", "")
    except OSError:
        return None
    return None


def usage():
    path = os.path.join(
        os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}", USAGE
    )
    try:
        stamp = os.path.getmtime(path)
        with open(path) as f:
            limits = json.load(f).get("rateLimits") or []
    except (OSError, ValueError, AttributeError):
        return None
    return {
        "t": "usage",
        "at": int(stamp * 1000),
        "limits": [
            {
                "kind": limit.get("kind", ""),
                "percent": limit.get("percentUsed", 0),
                "resets": limit.get("resetsAt") or "",
            }
            for limit in limits
            if isinstance(limit, dict)
        ],
    }


def front(path):
    found = {}
    try:
        with open(path, errors="replace") as f:
            if f.readline().strip() != "---":
                return found
            for _, line in zip(range(40), f):
                if line.strip() == "---":
                    break
                key, _, value = line.partition(":")
                found[key.strip()] = value.strip().strip("\"'")
    except OSError:
        pass
    return found


def commands(cwd):
    found = {name: desc for name, desc in BUILTIN}
    for base in (CLAUDE, os.path.join(cwd, ".claude")):
        folder = os.path.join(base, "commands")
        for root, _, files in os.walk(folder):
            for name in files:
                if name.endswith(".md"):
                    path = os.path.join(root, name)
                    command = os.path.relpath(path, folder)[:-3].replace(os.sep, ":")
                    found[command] = front(path).get("description", "")
        skills = os.path.join(base, "skills")
        try:
            names = sorted(os.listdir(skills))
        except OSError:
            names = []
        for name in names:
            meta = front(os.path.join(skills, name, "SKILL.md"))
            if meta and meta.get("user-invocable", "true") != "false":
                found[meta.get("name") or name] = meta.get("description", "")
    return [{"name": name, "desc": desc[:160]} for name, desc in sorted(found.items())]


def upload(images):
    folder = runtime("claude-phone-images")
    paths = []
    for image in images[:6]:
        try:
            data = base64.b64decode(str(image.get("data", "")), validate=True)
        except (ValueError, AttributeError):
            continue
        if not data or len(data) > UPLOAD:
            continue
        ext = "png" if data.startswith(b"\x89PNG") else "jpg"
        path = os.path.join(folder, f"{os.urandom(8).hex()}.{ext}")
        with open(path, "wb") as f:
            f.write(data)
        paths.append(path)
    return paths


def project_cwd(path):
    try:
        with open(path) as f:
            for _, line in zip(range(50), f):
                cwd = re.search(r'"cwd":"((?:[^"\\]|\\.)*)"', line)
                if cwd:
                    return json.loads('"' + cwd.group(1) + '"')
    except (OSError, ValueError):
        return None
    return None


def dirs():
    newest = []
    try:
        projects = os.listdir(PROJECTS)
    except OSError:
        return []
    for project in projects:
        folder = os.path.join(PROJECTS, project)
        try:
            files = [
                os.path.join(folder, n)
                for n in os.listdir(folder)
                if n.endswith(".jsonl")
            ]
        except OSError:
            continue
        if files:
            latest = max(files, key=os.path.getmtime)
            newest.append((os.path.getmtime(latest), latest))
    found = []
    for _, latest in sorted(newest, reverse=True):
        cwd = project_cwd(latest)
        if cwd and cwd not in found and os.path.isdir(cwd) and cwd.startswith(HOME):
            found.append(cwd)
        if len(found) == DIRS:
            break
    return [{"path": home(d), "full": d} for d in found]


def on_canvas(env):
    return env.get("XDG_CURRENT_DESKTOP") == "driftwm"


def desktop():
    try:
        lines = subprocess.run(
            ["systemctl", "--user", "show-environment"],
            capture_output=True,
            text=True,
            check=False,
        ).stdout.splitlines()
    except OSError:
        return None
    env = dict(os.environ)
    env.update(line.split("=", 1) for line in lines if "=" in line)
    return env if env.get("HYPRLAND_INSTANCE_SIGNATURE") or on_canvas(env) else None


def spare(env):
    try:
        spaces = json.loads(
            subprocess.run(
                ["hyprctl", "workspaces", "-j"],
                env=env,
                capture_output=True,
                text=True,
                check=False,
            ).stdout
        )
        active = json.loads(
            subprocess.run(
                ["hyprctl", "activeworkspace", "-j"],
                env=env,
                capture_output=True,
                text=True,
                check=False,
            ).stdout
        ).get("id")
    except (OSError, ValueError):
        return 10
    busy = {w.get("id") for w in spaces if w.get("windows")} | {active, FLOAT_WORKSPACE}
    return next((n for n in range(1, 11) if n not in busy), 10)


def start(cwd, text, sid=None):
    args = (["--resume", sid] if sid else []) + ([text] if text else [])
    command = ["zsh", "-ic", 'claude "$@"', "zsh"] + args
    env = desktop()
    if env:
        quiet = "--class kitty-phone " if on_canvas(env) else ""
        line = (
            f"kitty {quiet}--directory " + shlex.quote(cwd) + " " + shlex.join(command)
        )
        done = subprocess.run(
            ["driftwm", "msg", "action", "spawn " + line]
            if on_canvas(env)
            else [
                "hyprctl",
                "dispatch",
                f'hl.dsp.exec_cmd({json.dumps(line, ensure_ascii=False)}, {{ workspace = "{spare(env)} silent" }})',
            ],
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )
        if done.returncode == 0 and "error" not in done.stdout:
            return "a kitty window"
    run = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    folder = os.path.join(run, "claude-dtach")
    os.makedirs(folder, mode=0o700, exist_ok=True)
    sock = os.path.join(folder, "phone-" + os.urandom(4).hex())
    inner = ["zsh", "-ic", 'stty rows 50 cols 110; claude "$@"', "zsh"] + args
    subprocess.run(
        ["dtach", "-n", sock, "-E"] + inner,
        cwd=cwd,
        env=dict(os.environ, CLAUDE_DTACH=sock),
        check=False,
    )
    return "the background"


def create(message, live):
    cwd = os.path.realpath(os.path.expanduser(str(message.get("cwd", ""))))
    if not cwd.startswith(HOME) or not os.path.isdir(cwd):
        emit({"t": "failed", "text": f"{home(cwd)} is not a folder in your home"})
        return
    where = start(cwd, str(message.get("text") or "").strip())
    STARTING.append((cwd, set(live), time.time() + START_WAIT, where, None))


def ended(live):
    running = {e.get("sessionId") for e in live.values()}
    files = []
    try:
        projects = os.listdir(PROJECTS)
    except OSError:
        return []
    for project in projects:
        folder = os.path.join(PROJECTS, project)
        try:
            names = os.listdir(folder)
        except OSError:
            continue
        for name in names:
            if name.endswith(".jsonl") and name[:-6] not in running:
                path = os.path.join(folder, name)
                try:
                    files.append((os.path.getmtime(path), path))
                except OSError:
                    continue
    rows = []
    for stamp, path in sorted(files, reverse=True):
        cwd = project_cwd(path)
        if not cwd or not os.path.isdir(cwd):
            continue
        sid = os.path.basename(path)[:-6]
        entry = {"sessionId": sid, "cwd": cwd, "name": os.path.basename(cwd) or "~"}
        rows.append(
            {
                "key": "s:" + sid,
                "id": sid,
                "name": title(entry),
                "cwd": home(cwd),
                "since": int(stamp * 1000),
            }
        )
        if len(rows) == ENDED:
            break
    return rows


def past(sid):
    if not re.fullmatch(r"[A-Za-z0-9-]+", sid):
        return None
    path = transcript({"sessionId": sid, "cwd": ""})
    cwd = project_cwd(path) if path else None
    if not cwd or not os.path.isdir(cwd):
        return None
    return {"sessionId": sid, "cwd": cwd}


def compose(message):
    shots = upload(message.get("images") or [])
    text = str(message.get("text") or "").strip()
    return "\n\n".join(
        [text] * bool(text) + [f"[attached image: {path}]" for path in shots]
    )


def resume(message, live):
    sid = str(message.get("id", ""))
    entry = past(sid)
    if entry is None:
        emit({"t": "failed", "text": "that conversation is no longer on the PC"})
        return
    with open(os.path.join(runtime("claude-phone"), sid), "w"):
        pass
    text = compose(message)
    for key, current in live.items():
        if current.get("sessionId") == sid:
            where = target(current)
            if text and where:
                paste(where, text)
            emit({"t": "started", "key": key, "where": ""})
            return
    where = start(entry["cwd"], text, sid)
    STARTING.append((entry["cwd"], set(live), time.time() + START_WAIT, where, sid))


def started(live):
    for job in list(STARTING):
        cwd, before, until, where, sid = job
        fresh = [k for k, e in live.items() if sid and e.get("sessionId") == sid] or [
            k for k, e in live.items() if k not in before and e.get("cwd") == cwd
        ]
        if fresh:
            STARTING.remove(job)
            emit({"t": "started", "key": fresh[0], "where": where})
        elif time.time() > until:
            STARTING.remove(job)
            emit(
                {
                    "t": "failed",
                    "text": f"no session appeared in {home(cwd)} after {START_WAIT} s",
                }
            )


def handle(message, live, watch):
    kind, key = message.get("t"), str(message.get("key", ""))
    entry = live.get(key) or (
        past(key[2:]) if key.startswith("s:") and kind in ("open", "image") else None
    )
    if kind == "close":
        return None
    if kind == "resume":
        resume(message, live)
        return watch
    if kind == "dirs":
        emit({"t": "dirs", "list": dirs()})
        return watch
    if kind == "new":
        create(message, live)
        return watch
    if entry is None:
        emit({"t": "gone", "key": key})
        return watch
    if kind == "open":
        watch = Watch(key, entry)
        watch.history()
        emit({"t": "commands", "key": key, "list": commands(entry.get("cwd", ""))})
        return watch
    if kind == "image":
        ident = str(message.get("id", ""))
        found = picture(
            watch.path if watch and watch.key == key else transcript(entry), ident
        )
        if found:
            emit(
                {
                    "t": "image",
                    "key": key,
                    "id": ident,
                    "mime": found[0],
                    "data": found[1],
                }
            )
        return watch
    if kind == "kill":
        pid = entry.get("pid")
        if isinstance(pid, int) and alive(pid):
            os.kill(pid, signal.SIGHUP)
        return watch
    where = target(entry)
    if where is None:
        emit(
            {
                "t": "note",
                "key": key,
                "text": "this session runs outside dtach and tmux, so it can only be watched",
            }
        )
        return watch
    if kind in ("send", "keys") and entry.get("sessionId"):
        with open(os.path.join(runtime("claude-phone"), entry["sessionId"]), "w"):
            pass
    text = compose(message) if kind == "send" else ""
    if kind == "send" and text:
        paste(where, text)
    elif kind == "keys":
        for step in message.get("keys", []):
            if isinstance(step, dict) and isinstance(step.get("text"), str):
                typed(where, " ".join(step["text"].split()))
                time.sleep(0.2)
            elif isinstance(step, str) and step in KEYS:
                press(where, [step])
    return watch


def serve():
    emit({"t": "hello", "host": socket.gethostname()})
    shown, watch, buffer, metered = None, None, b"", None
    recent, recent_at, recent_live = [], 0.0, None
    stdin = sys.stdin.fileno()
    while True:
        meter = usage()
        if meter and meter != metered:
            metered = meter
            emit(meter)
        live = registry()
        rows = sorted(
            (summary(k, e) for k, e in live.items()), key=lambda r: -r["since"]
        )
        if time.time() >= recent_at or set(live) != recent_live:
            recent, recent_at, recent_live = (
                ended(live),
                time.time() + ENDED_EVERY,
                set(live),
            )
        if (rows, recent) != shown:
            shown = (rows, recent)
            emit({"t": "sessions", "list": rows, "ended": recent})
        if STARTING:
            started(live)
        if watch is not None:
            current = live.get(watch.key)
            if watch.key.startswith("s:"):
                watch.poll()
            elif current is None:
                emit({"t": "gone", "key": watch.key})
                watch = None
            elif current.get("sessionId") != watch.sid:
                watch = Watch(watch.key, current)
                watch.history()
            else:
                watch.poll()
        ready, _, _ = select.select([stdin], [], [], TICK)
        if not ready:
            continue
        chunk = os.read(stdin, 65536)
        if not chunk:
            return
        buffer += chunk
        *lines, buffer = buffer.split(b"\n")
        for line in lines:
            try:
                message = json.loads(line)
            except ValueError:
                continue
            watch = handle(message, registry(), watch)


def locked():
    try:
        with open(
            os.path.join(
                os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}",
                "quickshell-lock",
            )
        ) as f:
            return f.read().startswith("locked")
    except OSError:
        return False


def last_text(path, cwd):
    try:
        with open(path, "rb") as f:
            f.seek(max(0, os.path.getsize(path) - TAIL))
            lines = f.read().decode(errors="replace").splitlines()[1:]
    except OSError:
        return ""
    texts = [item["text"] for item in parse(lines, cwd) if item["k"] == "text"]
    return texts[-1] if texts else ""


def hook():
    try:
        data = json.load(sys.stdin)
    except ValueError:
        return
    event, sid = data.get("hook_event_name"), str(data.get("session_id", ""))
    if not re.fullmatch(r"[A-Za-z0-9-]+", sid):
        return
    if event == "PreToolUse" and not data.get("agent_id"):
        block = {
            "name": data.get("tool_name", ""),
            "input": data.get("tool_input") or {},
            "id": data.get("tool_use_id", ""),
        }
        if block["id"]:
            line = json.dumps(tool(block, data.get("cwd", "")), ensure_ascii=False)
            with open(os.path.join(runtime("claude-live"), sid + ".jsonl"), "a") as f:
                f.write(line + "\n")
    if event == "PreToolUse" and data.get("tool_name") != "AskUserQuestion":
        return
    if event in ("PermissionRequest", "PreToolUse"):
        path = os.path.join(runtime("claude-ask"), sid + ".json")
        with open(path + ".tmp", "w") as f:
            json.dump(data, f)
        os.replace(path + ".tmp", path)
    marker = os.path.join(runtime("claude-phone"), sid)
    if event == "UserPromptSubmit":
        try:
            os.remove(os.path.join(runtime("claude-live"), sid + ".jsonl"))
        except OSError:
            pass
        try:
            if os.path.getmtime(marker) < time.time() - PHONE_SLACK:
                os.remove(marker)
        except OSError:
            pass
        return
    if not (locked() or os.path.exists(marker)):
        return
    live = registry()
    key, entry = next(
        ((k, e) for k, e in live.items() if e.get("sessionId") == sid), (None, {})
    )
    if key is None:
        return
    cwd = data.get("cwd") or entry.get("cwd", "")
    if event == "Stop":
        kind, text = "finished", last_text(data.get("transcript_path", ""), cwd)
    else:
        ask = tool(
            {"name": data.get("tool_name", ""), "input": data.get("tool_input") or {}},
            cwd,
        )
        kind = "question" if ask["name"] == "AskUserQuestion" else "permission"
        text = ask["head"] if kind == "question" else f"{ask['name']}: {ask['head']}"
    note = {
        "key": key,
        "name": title(entry),
        "kind": kind,
        "text": text[:600],
    }
    subprocess.Popen(
        ["sessions-push", json.dumps(note, ensure_ascii=False)],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )


if __name__ == "__main__":
    if sys.argv[1:] == ["hook"]:
        hook()
        sys.exit(0)
    try:
        serve()
    except (BrokenPipeError, KeyboardInterrupt):
        pass
