#!/usr/bin/env python3
import base64
import email
import email.errors
import email.header
import email.policy
import email.utils
import errno
import fcntl
import html
import imaplib
import json
import mimetypes
import os
import re
import shutil
import smtplib
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from contextlib import contextmanager
from email.message import EmailMessage
from html.parser import HTMLParser
from pathlib import Path

TENANT = "7a60a629-e61f-430c-9c63-266653b2b899"
CLIENT = "9e5f94bc-e8a4-4e73-b8be-63364c29d753"
SCOPE = " ".join(
    [
        "https://outlook.office.com/IMAP.AccessAsUser.All",
        "https://outlook.office.com/SMTP.Send",
        "https://outlook.office.com/EWS.AccessAsUser.All",
        "offline_access",
    ]
)
AUTH = f"https://login.microsoftonline.com/{TENANT}/oauth2/v2.0"
IMAP_HOST = "outlook.office365.com"
SMTP_HOST = "smtp.office365.com"
STATE = (
    Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "outlook"
)
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "outlook"
KEEP = 400
AHEAD = {"inbox": KEEP, "sent": KEEP}
AHEAD_OTHER = 100
BIG = 3 * 1024 * 1024
HIDDEN = {
    "calendar",
    "contacts",
    "conversation history",
    "journal",
    "notes",
    "outbox",
    "sync issues",
    "tasks",
}
ROLES = {
    "\\sent": "sent",
    "\\trash": "trash",
    "\\drafts": "drafts",
    "\\junk": "junk",
    "\\archive": "archive",
}
ORDER = ["inbox", "clutter", "drafts", "sent", "archive", "junk", "trash", ""]
FIELDS = "FROM TO CC SUBJECT DATE MESSAGE-ID X-MS-HAS-ATTACH CONTENT-TYPE"


def die(msg):
    print(msg, file=sys.stderr)
    sys.exit(1)


def read_json(path, default):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return default


def write_json(path, data):
    text = json.dumps(data, ensure_ascii=False)
    try:
        if path.read_text() == text:
            return
    except (OSError, ValueError):
        pass
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_text(text)
    tmp.replace(path)


@contextmanager
def locked(name):
    STATE.mkdir(parents=True, exist_ok=True)
    with open(STATE / f".{name}.lock", "w") as f:
        fcntl.flock(f, fcntl.LOCK_EX)
        yield


def update_index(**changes):
    with locked("index"):
        index = read_json(STATE / "index.json", {})
        index.update(changes)
        write_json(STATE / "index.json", index)


def post(url, fields):
    body = urllib.parse.urlencode(fields).encode()
    try:
        return json.load(urllib.request.urlopen(url, body, timeout=30))
    except urllib.error.HTTPError as e:
        return json.load(e)


def claims(token):
    part = token.split(".")[1]
    return json.loads(base64.urlsafe_b64decode(part + "=" * (-len(part) % 4)))


def save_token(tok):
    info = claims(tok["access_token"])
    tok["user"] = (info.get("upn") or info.get("unique_name") or "").lower()
    tok["name"] = info.get("name") or ""
    tok["expires_at"] = time.time() + int(tok.get("expires_in", 3600)) - 120
    STATE.mkdir(parents=True, exist_ok=True)
    tmp = STATE / "token.json.tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump(tok, f)
    tmp.replace(STATE / "token.json")
    return tok


def account():
    with locked("token"):
        tok = read_json(STATE / "token.json", None)
        if not tok or "refresh_token" not in tok:
            update_index(state="login")
            die("not signed in: run outlook login")
        if tok.get("expires_at", 0) > time.time():
            return tok
        try:
            new = post(
                f"{AUTH}/token",
                {
                    "grant_type": "refresh_token",
                    "client_id": CLIENT,
                    "refresh_token": tok["refresh_token"],
                    "scope": SCOPE,
                },
            )
        except (urllib.error.URLError, OSError) as e:
            update_index(state="offline")
            die(f"offline: {e}")
        if "access_token" not in new:
            update_index(
                state="login", error=new.get("error_description", "").split("\r")[0]
            )
            die("sign-in expired: run outlook login")
        return save_token(new)


def connect(host, port, timeout):
    infos = sorted(
        socket.getaddrinfo(host, port, type=socket.SOCK_STREAM),
        key=lambda i: i[0] != socket.AF_INET,
    )
    errors = []
    for attempt in range(2):
        for family, kind, proto, _, addr in infos:
            sock = socket.socket(family, kind, proto)
            sock.settimeout(20)
            try:
                sock.connect(addr)
                sock.settimeout(timeout)
                return sock
            except OSError as e:
                sock.close()
                errors.append(e)
        if attempt == 0:
            time.sleep(2)
    raise next((e for e in errors if e.errno != errno.ENETUNREACH), errors[0])


class Imap(imaplib.IMAP4_SSL):
    def _create_socket(self, timeout):
        return self.ssl_context.wrap_socket(
            connect(self.host, self.port, timeout), server_hostname=self.host
        )


class Smtp(smtplib.SMTP):
    def _get_socket(self, host, port, timeout):
        return connect(host, port, timeout)


def imap(timeout=60):
    tok = account()
    auth = f"user={tok['user']}\x01auth=Bearer {tok['access_token']}\x01\x01".encode()
    try:
        m = Imap(IMAP_HOST, 993, timeout=timeout)
        m.authenticate("XOAUTH2", lambda _: auth)
    except (OSError, imaplib.IMAP4.error) as e:
        update_index(state="offline")
        die(f"cannot reach Outlook: {e}")
    return m


def q(path):
    return '"' + path.replace("\\", "\\\\").replace('"', '\\"') + '"'


def utf7(name):
    def part(m):
        chunk = m.group(1)
        if not chunk:
            return "&"
        raw = base64.b64decode(chunk.replace(",", "/") + "=" * (-len(chunk) % 4))
        return raw.decode("utf-16-be")

    return re.sub(r"&([A-Za-z0-9+,]*)-", part, name)


def slug(path):
    return re.sub(r"[^a-z0-9]+", "-", path.lower()).strip("-") or "folder"


def dec(value):
    try:
        return str(
            email.header.make_header(email.header.decode_header(value or ""))
        ).strip()
    except (UnicodeDecodeError, LookupError, email.errors.HeaderParseError):
        return (value or "").strip()


def people(value):
    return [[n, a.lower()] for n, a in email.utils.getaddresses([dec(value)]) if a]


def stamp(value):
    try:
        return int(email.utils.parsedate_to_datetime(value).timestamp() * 1000)
    except (TypeError, ValueError, IndexError):
        return 0


def folders(m):
    found = []
    for line in m.list()[1]:
        text = line.decode() if isinstance(line, bytes) else str(line)
        hit = re.match(r'\((?P<flags>[^)]*)\) (?:"[^"]*"|NIL) (?P<name>.+)$', text)
        if not hit:
            continue
        flags = hit.group("flags").lower().split()
        path = hit.group("name")
        if path.startswith('"'):
            path = path[1:-1].replace('\\"', '"').replace("\\\\", "\\")
        top = utf7(path).split("/")[0].lower()
        if "\\noselect" in flags or top in HIDDEN:
            continue
        role = {"INBOX": "inbox", "CLUTTER": "clutter", "ARCHIVE": "archive"}.get(
            path.upper(), ""
        )
        role = role or next((ROLES[f] for f in flags if f in ROLES), "")
        name = "Inbox" if role == "inbox" else utf7(path).split("/")[-1]
        found.append(
            {
                "path": path,
                "name": name,
                "role": role,
                "slug": slug(path),
                "depth": path.count("/"),
            }
        )
    found.sort(key=lambda f: (ORDER.index(f["role"]), f["path"].lower()))
    return found


def folder_file(folder):
    return STATE / "folders" / f"{folder['slug']}.json"


def parse_fetch(data):
    for part in data:
        if not isinstance(part, tuple):
            continue
        head = part[0]
        uid = re.search(rb"UID (\d+)", head)
        flags = re.search(rb"FLAGS \(([^)]*)\)", head)
        size = re.search(rb"RFC822.SIZE (\d+)", head)
        yield (
            int(uid.group(1)) if uid else 0,
            (flags.group(1).decode() if flags else ""),
            part[1],
            int(size.group(1)) if size else 0,
        )


def summary(uid, flags, raw):
    h = email.message_from_bytes(raw)
    sender = people(h["From"])
    name, addr = sender[0] if sender else ["", ""]
    attach = (h["X-MS-Has-Attach"] or "").lower() == "yes" or (
        h["Content-Type"] or ""
    ).lower().startswith("multipart/mixed")
    return {
        "uid": uid,
        "name": name or addr,
        "addr": addr,
        "to": people(h["To"]),
        "cc": people(h["Cc"]),
        "subject": dec(h["Subject"]) or "(no subject)",
        "ts": stamp(h["Date"]),
        "id": (h["Message-ID"] or "").strip(),
        "attach": attach,
        **marks(flags),
    }


def marks(flags):
    f = flags.lower()
    return {
        "seen": "\\seen" in f,
        "flagged": "\\flagged" in f,
        "answered": "\\answered" in f,
    }


def sync_folder(m, folder):
    typ, data = m.select(q(folder["path"]), readonly=True)
    if typ != "OK":
        return []
    validity = int((m.response("UIDVALIDITY")[1] or [b"0"])[0] or 0)
    fresh = []
    with locked(folder["slug"]):
        cached = read_json(folder_file(folder), {})
        first = "messages" not in cached
        if cached.get("uidvalidity") != validity:
            cached = {"messages": []}
        have = {msg["uid"]: msg for msg in cached["messages"]}
        found = m.uid("SEARCH", None, "ALL")[1][0].split()
        uids = [int(u) for u in found][-KEEP:]
        missing = [u for u in uids if u not in have]
        for i in range(0, len(missing), 200):
            chunk = ",".join(map(str, missing[i : i + 200]))
            _, got = m.uid(
                "FETCH",
                chunk,
                f"(UID FLAGS RFC822.SIZE BODY.PEEK[HEADER.FIELDS ({FIELDS})])",
            )
            for uid, flags, raw, size in parse_fetch(got):
                have[uid] = summary(uid, flags, raw) | {"size": size}
                if not first and not have[uid]["seen"]:
                    fresh.append(have[uid])
        if uids:
            _, got = m.uid("FETCH", f"{uids[0]}:*", "(UID FLAGS)")
            for part in got:
                text = part.decode() if isinstance(part, bytes) else ""
                uid = re.search(r"UID (\d+)", text)
                flags = re.search(r"FLAGS \(([^)]*)\)", text)
                if uid and flags and int(uid.group(1)) in have:
                    have[int(uid.group(1))].update(marks(flags.group(1)))
        keep = set(uids)
        messages = sorted(
            (have[u] for u in keep if u in have),
            key=lambda x: (x["ts"], x["uid"]),
            reverse=True,
        )
        write_json(
            folder_file(folder),
            {"path": folder["path"], "uidvalidity": validity, "messages": messages},
        )
    return fresh


def counts(m, folder):
    typ, data = m.status(q(folder["path"]), "(MESSAGES UNSEEN)")
    if typ != "OK":
        return
    text = data[0].decode()
    total = re.search(r"MESSAGES (\d+)", text)
    unseen = re.search(r"UNSEEN (\d+)", text)
    folder["total"] = int(total.group(1)) if total else 0
    folder["unread"] = int(unseen.group(1)) if unseen else 0


def notify(messages):
    for msg in messages[:5]:
        subprocess.run(
            [
                "notify-send",
                "-a",
                "Mail",
                "-i",
                "outlook-app",
                msg["name"],
                msg["subject"],
            ],
            check=False,
        )
    if len(messages) > 5:
        subprocess.run(
            [
                "notify-send",
                "-a",
                "Mail",
                "-i",
                "outlook-app",
                "Mail",
                f"{len(messages) - 5} more new messages",
            ],
            check=False,
        )


def contacts():
    seen = {}
    for path in (STATE / "folders").glob("*.json"):
        for msg in read_json(path, {}).get("messages", []):
            for name, addr in [
                [msg["name"], msg["addr"]],
                *msg.get("to", []),
                *msg.get("cc", []),
            ]:
                if not addr or "noreply" in addr or "no-reply" in addr:
                    continue
                entry = seen.setdefault(
                    addr, {"addr": addr, "name": "", "count": 0, "ts": 0}
                )
                if name and name != addr:
                    entry["name"] = name
                entry["count"] += 1
                entry["ts"] = max(entry["ts"], msg["ts"])
    rows = sorted(seen.values(), key=lambda c: (-c["count"], -c["ts"]))
    write_json(STATE / "contacts.json", {"contacts": rows})


def cmd_sync(only=None):
    tok = account()
    m = imap()
    known = folders(m)
    fresh = []
    for folder in known:
        if only and folder["path"] != only and folder["role"] != only:
            continue
        found = sync_folder(m, folder)
        if folder["role"] == "inbox":
            fresh += found
    for folder in known:
        counts(m, folder)
    m.logout()
    update_index(
        user=tok["user"],
        name=tok["name"],
        folders=known,
        updated=int(time.time() * 1000),
        state="ok",
        error="",
    )
    if not only:
        contacts()
    notify(fresh)


def cmd_login():
    dc = post(f"{AUTH}/devicecode", {"client_id": CLIENT, "scope": SCOPE})
    if "device_code" not in dc:
        die(dc.get("error_description", "could not start sign-in"))
    write_json(
        STATE / "login.json",
        {
            "code": dc["user_code"],
            "url": dc["verification_uri"],
            "expires": int((time.time() + dc["expires_in"]) * 1000),
        },
    )
    print(dc["message"], flush=True)
    end = time.time() + dc["expires_in"]
    try:
        while time.time() < end:
            time.sleep(dc.get("interval", 5))
            tok = post(
                f"{AUTH}/token",
                {
                    "grant_type": "urn:ietf:params:oauth:grant-type:device_code",
                    "client_id": CLIENT,
                    "device_code": dc["device_code"],
                },
            )
            if "access_token" in tok:
                save_token(tok)
                update_index(state="ok", error="")
                break
            if tok.get("error") not in ("authorization_pending", "slow_down"):
                die(tok.get("error_description", "sign-in failed").split("\r")[0])
        else:
            die("sign-in code expired")
    finally:
        (STATE / "login.json").unlink(missing_ok=True)
    cmd_sync()


class Clean(HTMLParser):
    KEEP = {
        "a",
        "b",
        "blockquote",
        "br",
        "code",
        "div",
        "em",
        "h1",
        "h2",
        "h3",
        "h4",
        "h5",
        "h6",
        "hr",
        "i",
        "img",
        "li",
        "ol",
        "p",
        "pre",
        "s",
        "small",
        "span",
        "strong",
        "sub",
        "sup",
        "table",
        "td",
        "th",
        "tr",
        "u",
        "ul",
    }
    DROP = {"head", "script", "style", "title", "xml", "o:p"}
    VOID = {"br", "hr", "img"}

    def __init__(self, images):
        super().__init__(convert_charrefs=True)
        self.images = images
        self.out = []
        self.skip = 0

    def handle_starttag(self, tag, attrs):
        if tag in self.DROP:
            self.skip += 1
            return
        if self.skip or tag not in self.KEEP:
            return
        attrs = dict(attrs)
        keep = ""
        if tag == "a":
            href = (attrs.get("href") or "").strip()
            if re.match(r"(https?|mailto):", href, re.I):
                keep = f' href="{html.escape(href)}"'
        elif tag == "img":
            src = attrs.get("src") or ""
            local = (
                self.images.get(src[4:].strip("<>")) if src.startswith("cid:") else None
            )
            if not local:
                return
            width = (
                int(attrs["width"]) if str(attrs.get("width", "")).isdigit() else 560
            )
            keep = (
                f' src="{html.escape(Path(local).as_uri())}" width="{min(width, 560)}"'
            )
        elif tag in ("td", "th"):
            for key in ("colspan", "rowspan"):
                if str(attrs.get(key, "")).isdigit():
                    keep += f' {key}="{attrs[key]}"'
        self.out.append(f"<{tag}{keep}>")

    def handle_endtag(self, tag):
        if tag in self.DROP:
            self.skip = max(0, self.skip - 1)
            return
        if not self.skip and tag in self.KEEP and tag not in self.VOID:
            self.out.append(f"</{tag}>")

    def handle_data(self, data):
        if not self.skip:
            self.out.append(html.escape(data))


class Plain(HTMLParser):
    BLOCK = {"br", "p", "div", "li", "tr", "h1", "h2", "h3", "h4", "blockquote"}

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.out = []
        self.skip = 0
        self.table = 0

    def handle_starttag(self, tag, attrs):
        if tag in Clean.DROP:
            self.skip += 1
        elif tag == "table":
            self.table += 1
            self.out.append("\n")
        elif tag in ("td", "th"):
            self.out.append("  ")
        elif tag == "tr" or (tag in self.BLOCK and not self.table):
            self.out.append("\n")

    def handle_endtag(self, tag):
        if tag in Clean.DROP:
            self.skip = max(0, self.skip - 1)
        elif tag == "table":
            self.table = max(0, self.table - 1)
            self.out.append("\n")

    def handle_data(self, data):
        if not self.skip:
            self.out.append(re.sub(r"\s+", " ", data))


def to_plain(markup):
    p = Plain()
    p.feed(markup)
    return tidy(
        "\n".join(
            line.strip()
            for line in re.sub(r"[ \t\r\xa0]+", " ", "".join(p.out)).split("\n")
        )
    )


def tidy(text):
    lines = [line.rstrip() for line in text.replace("\r", "").split("\n")]
    out = []
    for line in lines:
        if line or (out and out[-1]):
            out.append(line)
    return "\n".join(out).strip()


def plain_to_rich(text):
    escaped = html.escape(text.replace("\r", ""))
    linked = re.sub(r"(https?://[^\s<>&]+)", r'<a href="\1">\1</a>', escaped)
    return f'<div style="white-space: pre-wrap">{linked}</div>'


def designed(markup):
    plain = r"(#fff(fff)?|white|transparent|none|inherit|initial)\b"
    colours = re.findall(
        r"(?:bgcolor=[\"']?|background(?:-color)?\s*:\s*)([^;\"'>]+)", markup, re.I
    )
    painted = [c for c in colours if not re.match(plain, c.strip(), re.I)]
    return markup.lower().count("<table") >= 3 or len(painted) >= 3


def page(markup, images):
    out = re.sub(
        r"<(script|iframe|object|embed)\b.*?</\1\s*>", "", markup, flags=re.I | re.S
    )
    out = re.sub(r"<meta[^>]+(charset|http-equiv)[^>]*>", "", out, flags=re.I)
    out = re.sub(r"\son\w+\s*=\s*(\"[^\"]*\"|'[^']*'|[^\s>]+)", "", out, flags=re.I)

    def local(m):
        path = images.get(m.group(2).strip("<>"))
        return f"{m.group(1)}{Path(path).as_uri()}" if path else m.group(0)

    out = re.sub(r"(src=[\"']?)cid:([^\"'\s>]+)", local, out, flags=re.I)
    return '<meta charset="utf-8">' + out


def markdownish(text):
    signals = [
        r"(?m)^#{1,6} \S",
        r"(?m)^\s*```",
        r"\*\*[^*\n]+\*\*",
        r"\[[^\]\n]+\]\((https?|mailto):",
        r"(?m)(^\s*[-*+] \S.*\n){2,}",
        r"(?m)^\|.+\|\s*\n\|\s*:?-{3,}",
    ]
    return sum(bool(re.search(sig, text)) for sig in signals) >= 2


def unique(directory, name):
    name = re.sub(r"[/\x00]", "_", name).strip() or "attachment"
    target = directory / name
    n = 1
    while target.exists():
        stem, dot, ext = name.rpartition(".")
        target = directory / (
            f"{stem} ({n}).{ext}" if dot and stem else f"{name} ({n})"
        )
        n += 1
    return target


def extract(folder, uid, raw):
    msg = email.message_from_bytes(raw, policy=email.policy.default)
    where = CACHE / "files" / folder["slug"] / str(uid)
    shutil.rmtree(where, ignore_errors=True)
    where.mkdir(parents=True, exist_ok=True)
    rich_part = msg.get_body(("html",))
    text_part = msg.get_body(("plain",))
    md_part = next(
        (p for p in msg.walk() if p.get_content_type() == "text/markdown"), None
    )
    images, files = {}, []
    for part in msg.walk():
        if part.is_multipart() or part in (rich_part, text_part, md_part):
            continue
        if part.get_content_type() in (
            "application/pkcs7-signature",
            "application/x-pkcs7-signature",
            "application/pgp-signature",
        ):
            continue
        payload = part.get_payload(decode=True)
        if payload is None:
            continue
        name = part.get_filename()
        cid = (part["Content-ID"] or "").strip().strip("<>")
        inline = (
            part.get_content_disposition() != "attachment"
            and cid
            and part.get_content_maintype() == "image"
        )
        if not name and not inline:
            if part.get_content_type() in ("text/plain", "text/html"):
                continue
            name = "attachment" + (
                mimetypes.guess_extension(part.get_content_type()) or ""
            )
        target = unique(where, name or f"{cid}.img")
        target.write_bytes(payload)
        if inline:
            images[cid] = str(target)
        else:
            files.append(
                {
                    "name": target.name,
                    "size": len(payload),
                    "path": str(target),
                    "type": part.get_content_type(),
                }
            )
    text, kind, web, md = "", "rich", "", ""
    if rich_part is not None:
        markup = rich_part.get_content()
        clean = Clean(images)
        clean.feed(markup)
        body = "".join(clean.out)
        text = to_plain(markup)
        if designed(markup):
            kind, web, body = (
                "web",
                str(where / ".view.html"),
                plain_to_rich(tidy(text)),
            )
            (where / ".view.html").write_text(page(markup, images), encoding="utf-8")
    else:
        text = text_part.get_content() if text_part is not None else ""
        body = plain_to_rich(text)
    if kind == "rich" and md_part is not None:
        kind, md = "markdown", md_part.get_content()
    elif kind == "rich" and rich_part is None and markdownish(text):
        kind, md = "markdown", text
    raw_path = where / ".message.eml"
    raw_path.write_bytes(raw)
    sender = people(msg["From"])
    return {
        "folder": folder["path"],
        "uid": uid,
        "subject": dec(msg["Subject"]) or "(no subject)",
        "from": sender[0] if sender else ["", ""],
        "to": people(msg["To"]),
        "cc": people(msg["Cc"]),
        "replyTo": people(msg["Reply-To"]),
        "ts": stamp(msg["Date"]),
        "id": (msg["Message-ID"] or "").strip(),
        "references": " ".join((msg["References"] or "").split()),
        "kind": kind,
        "html": body,
        "web": web,
        "markdown": md,
        "text": tidy(text),
        "attachments": files,
    }


def find(path):
    for folder in read_json(STATE / "index.json", {}).get("folders", []):
        if folder["path"] == path or folder["role"] == path:
            return folder
    die(f"unknown folder {path}")


def message_file(folder, uid):
    return STATE / "messages" / folder["slug"] / f"{uid}.json"


def local_mark(folder, uids, **changes):
    with locked(folder["slug"]):
        data = read_json(folder_file(folder), {"messages": []})
        for msg in data["messages"]:
            if msg["uid"] in uids:
                msg.update(changes)
        write_json(folder_file(folder), data)


def local_drop(folder, uids):
    with locked(folder["slug"]):
        data = read_json(folder_file(folder), {"messages": []})
        data["messages"] = [msg for msg in data["messages"] if msg["uid"] not in uids]
        write_json(folder_file(folder), data)


def store(folder, uid, raw):
    with locked(f"{folder['slug']}-bodies"):
        if not message_file(folder, uid).exists():
            write_json(message_file(folder, uid), extract(folder, uid, raw))


def ahead(m, folder):
    limit = AHEAD.get(folder["role"], AHEAD_OTHER)
    data = read_json(folder_file(folder), {"messages": []})
    todo = [
        x["uid"]
        for x in data["messages"][:limit]
        if x.get("size", 0) < BIG and not message_file(folder, x["uid"]).exists()
    ]
    if not todo:
        return
    m.select(q(folder["path"]), readonly=True)
    for i in range(0, len(todo), 10):
        _, got = m.uid(
            "FETCH", ",".join(map(str, todo[i : i + 10])), "(UID BODY.PEEK[])"
        )
        for uid, _, raw, _ in parse_fetch(got):
            if uid:
                store(folder, uid, raw)


def cmd_prefetch(roles=None):
    STATE.mkdir(parents=True, exist_ok=True)
    with open(STATE / ".prefetch.lock", "w") as f:
        try:
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        m = imap()
        for folder in read_json(STATE / "index.json", {}).get("folders", []):
            if roles is None or folder["role"] in roles:
                ahead(m, folder)
        m.logout()


def cmd_peek(path, uid):
    folder, uid = find(path), int(uid)
    if message_file(folder, uid).exists():
        return
    m = imap()
    m.select(q(folder["path"]), readonly=True)
    _, got = m.uid("FETCH", str(uid), "(UID BODY.PEEK[])")
    m.logout()
    raw = next((part[1] for part in got if isinstance(part, tuple)), None)
    if raw is None:
        die("message no longer exists")
    store(folder, uid, raw)


def cmd_read(path, uid):
    folder, uid = find(path), int(uid)
    cached = message_file(folder, uid)
    local_mark(folder, {uid}, seen=True)
    m = imap()
    m.select(q(folder["path"]))
    if cached.exists():
        m.uid("STORE", str(uid), "+FLAGS.SILENT", "(\\Seen)")
    else:
        _, got = m.uid("FETCH", str(uid), "(BODY[])")
        raw = next((part[1] for part in got if isinstance(part, tuple)), None)
        if raw is None:
            die("message no longer exists")
        store(folder, uid, raw)
    counts(m, folder)
    m.logout()
    refresh_count(folder)


def refresh_count(folder):
    with locked("index"):
        index = read_json(STATE / "index.json", {})
        for f in index.get("folders", []):
            if f["path"] == folder["path"] and "unread" in folder:
                f["unread"], f["total"] = folder["unread"], folder["total"]
        write_json(STATE / "index.json", index)


def cmd_mark(path, uid, what):
    folder, uid = find(path), int(uid)
    flag, on = {
        "seen": ("\\Seen", True),
        "unseen": ("\\Seen", False),
        "flag": ("\\Flagged", True),
        "unflag": ("\\Flagged", False),
    }[what]
    local_mark(folder, {uid}, **{"seen" if flag == "\\Seen" else "flagged": on})
    m = imap()
    m.select(q(folder["path"]))
    m.uid("STORE", str(uid), ("+" if on else "-") + "FLAGS.SILENT", f"({flag})")
    counts(m, folder)
    m.logout()
    refresh_count(folder)


def cmd_move(path, uid, dest):
    folder, uid, target = find(path), int(uid), find(dest)
    local_drop(folder, {uid})
    m = imap()
    m.select(q(folder["path"]))
    if folder["path"] == target["path"] and folder["role"] == "trash":
        m.uid("STORE", str(uid), "+FLAGS.SILENT", "(\\Deleted)")
        m.uid("EXPUNGE", str(uid))
    else:
        typ, data = m.uid("MOVE", str(uid), q(target["path"]))
        if typ != "OK":
            die(f"move failed: {data}")
    shutil.rmtree(CACHE / "files" / folder["slug"] / str(uid), ignore_errors=True)
    message_file(folder, uid).unlink(missing_ok=True)
    sync_folder(m, target)
    for f in (folder, target):
        counts(m, f)
        refresh_count(f)
    m.logout()


def build(draft, tok):
    msg = EmailMessage()
    msg["From"] = email.utils.formataddr((tok["name"], tok["user"]))
    for key in ("to", "cc", "bcc"):
        if draft.get(key):
            msg[key.capitalize()] = ", ".join(draft[key])
    msg["Subject"] = draft.get("subject", "")
    msg["Date"] = email.utils.formatdate(localtime=True)
    msg["Message-ID"] = email.utils.make_msgid(domain=tok["user"].split("@")[-1])
    origin = None
    if draft.get("reply"):
        folder = find(draft["reply"]["folder"])
        origin = (
            folder,
            int(draft["reply"]["uid"]),
            read_json(message_file(folder, int(draft["reply"]["uid"])), {}),
        )
        if draft["reply"].get("mode") != "forward" and origin[2].get("id"):
            msg["In-Reply-To"] = origin[2]["id"]
            msg["References"] = (
                origin[2].get("references", "") + " " + origin[2]["id"]
            ).strip()
    if draft.get("draft"):
        folder, uid = find(draft["draft"]["folder"]), int(draft["draft"]["uid"])
        raw = CACHE / "files" / folder["slug"] / str(uid) / ".message.eml"
        if raw.is_file():
            old = email.message_from_bytes(raw.read_bytes())
            for key in ("In-Reply-To", "References"):
                if old[key]:
                    msg[key] = " ".join(old[key].split())
            origin = locate(old["In-Reply-To"])
    msg.set_content(draft.get("body", ""))
    for path in draft.get("attachments", []):
        p = Path(path)
        if not p.is_file():
            die(f"attachment missing: {p}")
        kind = mimetypes.guess_type(p.name)[0] or "application/octet-stream"
        major, minor = kind.split("/", 1)
        msg.add_attachment(
            p.read_bytes(), maintype=major, subtype=minor, filename=p.name
        )
    return msg, origin


def locate(message_id):
    wanted = (message_id or "").strip()
    if not wanted:
        return None
    for folder in read_json(STATE / "index.json", {}).get("folders", []):
        for x in read_json(folder_file(folder), {}).get("messages", []):
            if x["id"] == wanted:
                return folder, x["uid"], {}
    return None


def cmd_draft(arg=None):
    draft = json.loads(arg) if arg else json.load(sys.stdin)
    msg, _ = build(draft, account())
    drafts = find("drafts")
    m = imap()
    typ, data = m.append(
        q(drafts["path"]),
        "(\\Draft \\Seen)",
        imaplib.Time2Internaldate(time.time()),
        msg.as_bytes(),
    )
    if typ != "OK":
        die(f"draft not saved: {data}")
    sync_folder(m, drafts)
    ahead(m, drafts)
    counts(m, drafts)
    m.logout()
    refresh_count(drafts)
    if draft.get("replace"):
        cmd_move(drafts["path"], draft["replace"], "trash")
    saved = locate(msg["Message-ID"])
    print(json.dumps({"folder": drafts["path"], "uid": saved[1] if saved else None}))


def cmd_send(arg=None):
    draft = json.loads(arg) if arg else json.load(sys.stdin)
    if not draft.get("to") and not draft.get("cc") and not draft.get("bcc"):
        die("no recipients")
    tok = account()
    msg, origin = build(draft, tok)
    auth = base64.b64encode(
        f"user={tok['user']}\x01auth=Bearer {tok['access_token']}\x01\x01".encode()
    ).decode()
    try:
        with Smtp(SMTP_HOST, 587, timeout=120) as s:
            s.starttls()
            s.ehlo()
            code, reply = s.docmd("AUTH", "XOAUTH2 " + auth)
            if code != 235:
                die(f"send refused: {reply.decode(errors='replace')}")
            s.send_message(msg)
    except (OSError, smtplib.SMTPException) as e:
        die(f"send failed: {e}")
    m = imap()
    if origin and (draft.get("reply") or {}).get("mode") != "forward":
        m.select(q(origin[0]["path"]))
        m.uid("STORE", str(origin[1]), "+FLAGS.SILENT", "(\\Answered)")
        local_mark(origin[0], {origin[1]}, answered=True)
    sent = next(
        (
            f
            for f in read_json(STATE / "index.json", {}).get("folders", [])
            if f["role"] == "sent"
        ),
        None,
    )
    if sent:
        for _ in range(4):
            time.sleep(1.5)
            m.select(q(sent["path"]), readonly=True)
            if m.uid("SEARCH", None, "HEADER", "Message-ID", msg["Message-ID"])[1][0]:
                break
        else:
            m.append(
                q(sent["path"]),
                "\\Seen",
                imaplib.Time2Internaldate(time.time()),
                msg.as_bytes(),
            )
        sync_folder(m, sent)
    m.logout()
    if draft.get("draft"):
        try:
            cmd_move(draft["draft"]["folder"], draft["draft"]["uid"], "trash")
        except (SystemExit, OSError, imaplib.IMAP4.error) as e:
            print(f"sent, but the draft was not removed: {e}", file=sys.stderr)


def cmd_watch():
    while True:
        try:
            cmd_sync()
            cmd_prefetch()
            m = imap(timeout=None)
            m.select("INBOX", readonly=True)
            inbox = find("inbox")
            end = time.time() + 25 * 60
            while time.time() < end:
                with m.idle(duration=min(9 * 60, max(1, end - time.time()))) as idler:
                    changed = any(True for _ in idler.burst())
                if changed:
                    notify(sync_folder(m, inbox))
                    ahead(m, inbox)
                    m.select("INBOX", readonly=True)
                    counts(m, inbox)
                    refresh_count(inbox)
            m.logout()
        except SystemExit:
            time.sleep(60)
        except (OSError, imaplib.IMAP4.error, ValueError) as e:
            print(f"watch: {e}", file=sys.stderr, flush=True)
            time.sleep(30)


def main():
    args = sys.argv[1:]
    usage = "usage: outlook login|sync [folder]|read <folder> <uid>|peek <folder> <uid>|mark <folder> <uid> seen|unseen|flag|unflag|move <folder> <uid> <dest>|send [json]|draft [json]|prefetch|watch"
    if not args:
        die(usage)
    cmd, rest = args[0], args[1:]
    if cmd == "login":
        cmd_login()
    elif cmd == "sync":
        cmd_sync(rest[0] if rest else None)
    elif cmd == "read" and len(rest) == 2:
        cmd_read(*rest)
    elif cmd == "peek" and len(rest) == 2:
        cmd_peek(*rest)
    elif cmd == "mark" and len(rest) == 3:
        cmd_mark(*rest)
    elif cmd == "move" and len(rest) == 3:
        cmd_move(*rest)
    elif cmd == "send":
        cmd_send(rest[0] if rest else None)
    elif cmd == "draft":
        cmd_draft(rest[0] if rest else None)
    elif cmd == "prefetch":
        cmd_prefetch()
    elif cmd == "watch":
        cmd_watch()
    else:
        die(usage)


if __name__ == "__main__":
    main()
