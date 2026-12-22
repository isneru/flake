#!/usr/bin/env python3

import base64
import fcntl
import hashlib
import html
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from typing import NoReturn

SECRETS_DIR = Path(os.environ.get("GCAL_SECRETS_DIR", "/run/secrets"))
STATE_FILE = Path.home() / ".local" / "state" / "quickshell" / "agenda.json"
LOCK_FILE = STATE_FILE.with_name("deadlines.lock")
AGENDA_LOCK = STATE_FILE.with_name("agenda.lock")
NOTES = Path.home() / "notes" / "isep"
DEADLINES = "Deadlines"
KINDS = ("delivery", "presentation", "test", "exam")
FRONT = re.compile(r"\A---\n(.*?)\n---\n?(.*)\Z", re.DOTALL)
DUE = re.compile(r"\d{2}/\d{2}/\d{4} \d{2}:\d{2}")
TOKEN_URL = "https://oauth2.googleapis.com/token"
API = "https://www.googleapis.com/calendar/v3"
SCOPE = "https://www.googleapis.com/auth/calendar"
PAST_DAYS = 60
FUTURE_DAYS = 365
PAGE_SIZE = 250


def die(msg) -> NoReturn:
    print(msg, file=sys.stderr)
    sys.exit(1)


def secret(name):
    path = SECRETS_DIR / name
    try:
        return path.read_text().strip()
    except OSError:
        die(
            f"missing secret {path} - add it to secrets/secrets.yaml and run just switch"
        )


def post_form(url, data):
    body = urllib.parse.urlencode(data).encode()
    req = urllib.request.Request(url, data=body)
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        die(f"{url} returned {e.code}: {e.read().decode(errors='replace')}")
    except (urllib.error.URLError, TimeoutError) as e:
        die(f"could not reach {url}: {getattr(e, 'reason', e)}")


def api(method, path, token, params=None, body=None):
    url = f"{API}{path}"
    if params:
        url = f"{url}?{urllib.parse.urlencode(params)}"
    headers = {"Authorization": f"Bearer {token}"}
    data = None
    if body is not None:
        data = json.dumps(body).encode()
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            body = r.read()
            return json.loads(body) if body else {}
    except urllib.error.HTTPError as e:
        die(f"{method} {path} returned {e.code}: {e.read().decode(errors='replace')}")
    except (urllib.error.URLError, TimeoutError) as e:
        die(
            f"could not reach Google Calendar ({method} {path}): {getattr(e, 'reason', e)}"
        )


def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=")


def sign(data, pem):
    read, write = os.pipe()
    os.write(write, pem.encode())
    os.close(write)
    try:
        out = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", f"/dev/fd/{read}"],
            input=data,
            capture_output=True,
            check=False,
            pass_fds=(read,),
        )
    finally:
        os.close(read)
    if out.returncode:
        die(f"openssl could not sign: {out.stderr.decode(errors='replace')}")
    return out.stdout


def access_token():
    account = json.loads(secret("gcal-service-account"))
    now = int(time.time())
    claims = {
        "iss": account["client_email"],
        "scope": SCOPE,
        "aud": TOKEN_URL,
        "iat": now,
        "exp": now + 3600,
    }
    head = b64(b'{"alg":"RS256","typ":"JWT"}') + b"." + b64(json.dumps(claims).encode())
    tok = post_form(
        TOKEN_URL,
        {
            "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
            "assertion": (
                head + b"." + b64(sign(head, account["private_key"]))
            ).decode(),
        },
    )
    if "access_token" not in tok:
        die(f"no access token in response: {tok}")
    return tok["access_token"]


def when(slot):
    stamp = slot.get("dateTime")
    if stamp:
        return stamp, False
    day = slot.get("date")
    return (f"{day}T00:00:00", True) if day else (None, False)


def calendars(token):
    for cal in api("GET", "/users/me/calendarList", token).get("items", []):
        if cal.get("selected", True) and not cal.get("primary"):
            yield cal


def mine(cal):
    return cal.get("accessRole") in ("owner", "writer") and not cal["id"].endswith(
        "calendar.google.com"
    )


def plain(markup):
    if not markup:
        return ""
    text = re.sub(r"<br\s*/?>|</p\s*>|</div\s*>", "\n", markup, flags=re.IGNORECASE)
    text = re.sub(r"<[^>]+>", "", text)
    return re.sub(r"\n{3,}", "\n\n", html.unescape(text)).strip()


def meeting_link(e):
    if e.get("hangoutLink"):
        return e["hangoutLink"]
    for point in (e.get("conferenceData") or {}).get("entryPoints", []):
        if point.get("entryPointType") == "video" and point.get("uri"):
            return point["uri"]
    return ""


def row(e, cal, rules=None):
    if e.get("status") == "cancelled":
        return None
    start, all_day = when(e.get("start", {}))
    end, _ = when(e.get("end", {}))
    if not start:
        return None
    key = (e.get("extendedProperties") or {}).get("private", {}).get("deadline")
    return {
        "uid": e.get("iCalUID", e.get("id", "")),
        "id": e.get("id", ""),
        "calendarId": cal.get("id", ""),
        "title": e.get("summary", "(no title)"),
        "short": re.sub(
            r"^(PL|TP|T) - (\S+) - (.+)$",
            r"\2 \3",
            e.get("summary", "(no title)"),
        ),
        "location": e.get("location", ""),
        "description": plain(e.get("description", "")),
        "meetLink": meeting_link(e),
        "link": e.get("htmlLink", ""),
        "writable": cal.get("accessRole", "") in ("owner", "writer"),
        "start": start,
        "end": end or start,
        "allDay": all_day,
        "calendar": label(cal),
        "color": cal.get("backgroundColor", "#7fa8f5"),
        "colorId": e.get("colorId", ""),
        "file": str(NOTES / key) if key else "",
        "recurringId": e.get("recurringEventId", ""),
        "recurrence": (rules or {}).get(e.get("recurringEventId", ""), []),
    }


def label(cal):
    return "My calendar" if mine(cal) else cal.get("summary", "")


def masters(token, cal, lo, hi):
    params = {
        "timeMin": lo.isoformat(),
        "timeMax": hi.isoformat(),
        "maxResults": str(PAGE_SIZE),
    }
    path = f"/calendars/{urllib.parse.quote(cal['id'])}/events"
    rules = {}
    while True:
        page = api("GET", path, token, params)
        for e in page.get("items", []):
            if e.get("recurrence"):
                rules[e["id"]] = e["recurrence"]
        if not page.get("nextPageToken"):
            return rules
        params["pageToken"] = page["nextPageToken"]


def events_in(token, cal, lo, hi):
    rules = masters(token, cal, lo, hi)
    params = {
        "singleEvents": "true",
        "orderBy": "startTime",
        "timeMin": lo.isoformat(),
        "timeMax": hi.isoformat(),
        "maxResults": str(PAGE_SIZE),
    }
    path = f"/calendars/{urllib.parse.quote(cal['id'])}/events"
    while True:
        page = api("GET", path, token, params)
        for e in page.get("items", []):
            found = row(e, cal, rules)
            if found:
                yield found
        token_next = page.get("nextPageToken")
        if not token_next:
            return
        params["pageToken"] = token_next


def window():
    now = datetime.now().astimezone()
    lo = (now - timedelta(days=PAST_DAYS)).replace(
        hour=0, minute=0, second=0, microsecond=0
    )
    return now, lo, now + timedelta(days=FUTURE_DAYS)


def cmd_sync():
    token = access_token()
    now, lo, hi = window()

    with agenda_lock():
        events = []
        cals = []
        seen = set()
        for cal in calendars(token):
            cals.append(
                {
                    "id": cal["id"],
                    "name": label(cal),
                    "color": cal.get("backgroundColor", "#7fa8f5"),
                    "writable": cal.get("accessRole", "") in ("owner", "writer"),
                }
            )
            for e in events_in(token, cal, lo, hi):
                key = (e["uid"], e["start"])
                if key in seen:
                    continue
                seen.add(key)
                events.append(e)
        events.sort(key=lambda e: e["start"])
        write_state({"updated": now.isoformat(), "calendars": cals, "events": events})
    print(f"{len(events)} events -> {STATE_FILE}")


def agenda_lock():
    AGENDA_LOCK.parent.mkdir(parents=True, exist_ok=True)
    lock = AGENDA_LOCK.open("w")
    fcntl.flock(lock, fcntl.LOCK_EX)
    return lock


def write_state(data):
    STATE_FILE.parent.mkdir(parents=True, exist_ok=True)
    tmp = STATE_FILE.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(data))
    tmp.replace(STATE_FILE)


def splice(calendar_id, ids, rows=()):
    with agenda_lock():
        try:
            data = json.loads(STATE_FILE.read_text())
        except (OSError, ValueError):
            data = {"events": []}
        events = [
            e
            for e in data.get("events", [])
            if e.get("calendarId") != calendar_id
            or (e.get("id") not in ids and e.get("recurringId") not in ids)
        ]
        events.extend(r for r in rows if r)
        events.sort(key=lambda e: e["start"])
        data["events"] = events
        write_state(data)


def series(token, cal, event_id):
    path = f"/calendars/{urllib.parse.quote(cal['id'])}/events/{urllib.parse.quote(event_id)}"
    master = api("GET", path, token)
    if not master.get("recurrence"):
        return [row(master, cal)]
    _, lo, hi = window()
    rules = {event_id: master["recurrence"]}
    params = {
        "timeMin": lo.isoformat(),
        "timeMax": hi.isoformat(),
        "maxResults": str(PAGE_SIZE),
    }
    out = []
    while True:
        page = api("GET", f"{path}/instances", token, params)
        out.extend(row(e, cal, rules) for e in page.get("items", []))
        if not page.get("nextPageToken"):
            return out
        params["pageToken"] = page["nextPageToken"]


def refresh(token, cal, *ids):
    rows = [r for i in ids for r in series(token, cal, i)]
    splice(cal["id"], set(ids), rows)


def slot(value, all_day, clear, zone):
    if all_day:
        out = {"date": value[:10]}
    else:
        out = {
            "dateTime": datetime.fromisoformat(value).astimezone().isoformat(),
            "timeZone": zone,
        }
    if clear:
        out.update({"dateTime": None, "timeZone": None} if all_day else {"date": None})
    return out


def parse(text):
    try:
        got = json.loads(text)
        datetime.fromisoformat(got["start"])
        datetime.fromisoformat(got["end"])
        return got
    except (ValueError, KeyError, TypeError) as e:
        die(f"bad event fields {text!r}: {e}")


def fields(got, clear, zone):
    all_day = bool(got.get("allDay"))
    body = {
        "summary": got.get("title", ""),
        "location": got.get("location", ""),
        "description": got.get("description", ""),
        "start": slot(got["start"], all_day, clear, zone),
        "end": slot(got["end"], all_day, clear, zone),
    }
    if "recurrence" in got:
        body["recurrence"] = got["recurrence"]
    if got.get("colorId"):
        body["colorId"] = got["colorId"]
    elif "colorId" in got and clear:
        body["colorId"] = None
    return body


def instant(slot_obj):
    if slot_obj.get("dateTime"):
        return datetime.fromisoformat(slot_obj["dateTime"]).astimezone()
    return date.fromisoformat(slot_obj["date"])


def day_of(value):
    return value.date() if isinstance(value, datetime) else value


def until(line, start):
    parts = [
        part
        for part in line.removeprefix("RRULE:").split(";")
        if part.split("=")[0] not in ("UNTIL", "COUNT")
    ]
    if isinstance(start, datetime):
        stamp = (start - timedelta(seconds=1)).astimezone(timezone.utc)
        parts.append(f"UNTIL={stamp:%Y%m%dT%H%M%SZ}")
    else:
        parts.append(f"UNTIL={start - timedelta(days=1):%Y%m%d}")
    return "RRULE:" + ";".join(parts)


def trim(token, base, master, start):
    rules = [
        until(r, start) if r.startswith("RRULE") else r for r in master["recurrence"]
    ]
    api(
        "PATCH",
        f"{base}/{urllib.parse.quote(master['id'])}",
        token,
        body={"recurrence": rules},
    )


def whole_series(got, inst, master):
    old = day_of(instant(inst["originalStartTime"]))
    new_start = datetime.fromisoformat(got["start"])
    new_end = datetime.fromisoformat(got["end"])
    first = day_of(instant(master["start"])) + (new_start.date() - old)
    if got.get("allDay"):
        got["start"] = first.isoformat()
        got["end"] = (first + (new_end.date() - new_start.date())).isoformat()
    else:
        start = datetime.combine(first, new_start.time())
        got["start"] = start.isoformat()
        got["end"] = (start + (new_end - new_start)).isoformat()
    if got.get("recurrence"):
        got["recurrence"] = got["recurrence"] + [
            r for r in master["recurrence"] if not r.startswith("RRULE")
        ]
    return got


def calendar_entry(token, calendar_id):
    return api(
        "GET", f"/users/me/calendarList/{urllib.parse.quote(calendar_id)}", token
    )


def cmd_create(calendar_id, text):
    if not calendar_id or not text:
        die("usage: system-manager cal create <calendarId> '<json>'")
    got = parse(text)
    token = access_token()
    cal = calendar_entry(token, calendar_id)
    zone = cal.get("timeZone", "UTC")
    if not got.get("recurrence"):
        got.pop("recurrence", None)
    created = api(
        "POST",
        f"/calendars/{urllib.parse.quote(calendar_id)}/events",
        token,
        body=fields(got, False, zone),
    )
    refresh(token, cal, created["id"])
    print(f"created: {created.get('summary', '')}")


def cmd_update(calendar_id, event_id, text):
    if not calendar_id or not event_id or not text:
        die("usage: system-manager cal update <calendarId> <eventId> '<json>'")
    got = parse(text)
    scope = got.pop("scope", "one")
    token = access_token()
    cal = calendar_entry(token, calendar_id)
    zone = cal.get("timeZone", "UTC")
    base = f"/calendars/{urllib.parse.quote(calendar_id)}/events"
    inst = api("GET", f"{base}/{urllib.parse.quote(event_id)}", token)
    master_id = inst.get("recurringEventId", "")
    if not master_id or scope == "one":
        if master_id:
            got.pop("recurrence", None)
        updated = api(
            "PATCH",
            f"{base}/{urllib.parse.quote(event_id)}",
            token,
            body=fields(got, True, zone),
        )
        refresh(token, cal, master_id or event_id)
        print(f"updated: {updated.get('summary', '')}")
        return
    master = api("GET", f"{base}/{urllib.parse.quote(master_id)}", token)
    start = instant(inst["originalStartTime"])
    if scope == "all" or start == instant(master["start"]):
        body = fields(whole_series(got, inst, master), True, zone)
        api("PATCH", f"{base}/{urllib.parse.quote(master_id)}", token, body=body)
        refresh(token, cal, master_id)
        print(f"updated all: {got.get('title', '')}")
        return
    trim(token, base, master, start)
    if "recurrence" not in got:
        got["recurrence"] = [r for r in master["recurrence"] if r.startswith("RRULE")]
    if not got["recurrence"]:
        got.pop("recurrence")
    body = fields(got, False, zone)
    if "colorId" not in got and master.get("colorId"):
        body["colorId"] = master["colorId"]
    created = api("POST", base, token, body=body)
    refresh(token, cal, master_id, created["id"])
    print(f"updated following: {got.get('title', '')}")


def cmd_add(text):
    if not text:
        die('usage: system-manager cal add "gym tomorrow 7pm"')
    token = access_token()
    cal = next((c for c in calendars(token) if mine(c)), None)
    if not cal:
        die(
            "no calendar of yours is shared - run system-manager cal subscribe <your gmail address>"
        )
    path = f"/calendars/{urllib.parse.quote(cal['id'])}/events/quickAdd"
    created = api("POST", path, token, {"text": text})
    print(f"added: {created.get('summary', text)}")
    cmd_sync()


def cmd_rm(calendar_id, event_id, scope="one"):
    if not calendar_id or not event_id:
        die("usage: system-manager cal rm <calendarId> <eventId> [one|following|all]")
    token = access_token()
    base = f"/calendars/{urllib.parse.quote(calendar_id)}/events"
    if scope == "one":
        api("DELETE", f"{base}/{urllib.parse.quote(event_id)}", token)
        splice(calendar_id, {event_id})
        print("deleted")
        return
    inst = api("GET", f"{base}/{urllib.parse.quote(event_id)}", token)
    master_id = inst.get("recurringEventId") or event_id
    master = api("GET", f"{base}/{urllib.parse.quote(master_id)}", token)
    start = instant(inst.get("originalStartTime") or inst["start"])
    if (
        scope == "all"
        or not master.get("recurrence")
        or start == instant(master["start"])
    ):
        api("DELETE", f"{base}/{urllib.parse.quote(master_id)}", token)
        splice(calendar_id, {master_id})
        print("deleted all")
        return
    trim(token, base, master, start)
    refresh(token, calendar_entry(token, calendar_id), master_id)
    print("deleted following")


def lesson(code, at):
    """The class of this course in agenda.json that is on at `at`, or None."""
    try:
        rows = json.loads(STATE_FILE.read_text()).get("events", [])
    except (OSError, ValueError):
        return None
    name = re.compile(rf"\b{re.escape(code)}\b", re.IGNORECASE)
    for r in rows:
        if r.get("file") or r.get("allDay") or not name.search(r.get("title", "")):
            continue
        start = datetime.fromisoformat(r["start"])
        end = datetime.fromisoformat(r["end"])
        if start <= at < end:
            return r
    return None


def deadline_label(kind, title):
    """Return the display name: the kind, then the deadline's own short name."""
    name = title if title[:2].isupper() else title[:1].lower() + title[1:]
    word = kind.capitalize()
    return word if name.lower() in ("", kind) else f"{word} {name}"


def deadline(path):
    match = FRONT.match(path.read_text())
    if not match:
        return None
    meta = {}
    for line in match[1].splitlines():
        name, _, value = line.partition(":")
        meta[name.strip()] = value.strip().strip("\"'")
    if not DUE.fullmatch(meta.get("due", "")):
        return None
    try:
        due = datetime.strptime(meta["due"], "%d/%m/%Y %H:%M").astimezone()
    except ValueError:
        return None
    body = match[2].strip()
    heading = re.match(r"#[ \t]+(.+)\n*", body)
    title = heading[1].strip() if heading else path.parent.name
    key = str(path.relative_to(NOTES))
    parts = path.relative_to(NOTES).parts
    code = parts[1] if parts[0] == "archive" else parts[0]
    kind = meta.get("kind") if meta.get("kind") in KINDS else "delivery"
    event = {
        "summary": f"{code.upper()} - {deadline_label(kind, title)}",
        "description": body[heading.end() :].strip() if heading else body,
        "start": {"dateTime": due.isoformat()},
        "end": {"dateTime": due.isoformat()},
    }
    if kind != "delivery":
        held = lesson(code, due)
        if held:
            event["end"] = {"dateTime": held["end"]}
            event["location"] = held["location"]
    digest = hashlib.sha256(json.dumps(event, sort_keys=True).encode()).hexdigest()
    event["extendedProperties"] = {"private": {"deadline": key, "hash": digest[:16]}}
    return key, event


def push(token):
    found = api("GET", "/users/me/calendarList", token).get("items", [])
    cal = next((c for c in found if c.get("summary") == DEADLINES), None)
    if not cal:
        die(f'no "{DEADLINES}" calendar - create it in Google Calendar first')
    path = f"/calendars/{urllib.parse.quote(cal['id'])}/events"

    wanted, skipped = {}, set()
    for file in notes():
        parsed = deadline(file)
        if parsed:
            wanted[parsed[0]] = parsed[1]
        else:
            skipped.add(str(file.relative_to(NOTES)))
            print(
                f"skipped {file}: needs ---/due: DD/MM/YYYY HH:MM/---", file=sys.stderr
            )

    existing = {}
    params = {"maxResults": str(PAGE_SIZE)}
    while True:
        page = api("GET", path, token, params)
        for e in page.get("items", []):
            private = (e.get("extendedProperties") or {}).get("private", {})
            if private.get("deadline"):
                existing[private["deadline"]] = e
        if not page.get("nextPageToken"):
            break
        params["pageToken"] = page["nextPageToken"]

    for key, event in wanted.items():
        have = existing.pop(key, None)
        if have is None:
            api("POST", path, token, body=event)
            print(f"added {key}")
        elif (
            have["extendedProperties"]["private"].get("hash")
            != event["extendedProperties"]["private"]["hash"]
        ):
            start = event["start"]["dateTime"]
            if (
                "location" not in event
                and have.get("location")
                and have.get("start", {}).get("dateTime")
                and datetime.fromisoformat(have["start"]["dateTime"])
                == datetime.fromisoformat(start)
                and datetime.fromisoformat(start) < datetime.now().astimezone()
            ):
                event["end"] = have["end"]
                event["location"] = have["location"]
            api("PATCH", f"{path}/{urllib.parse.quote(have['id'])}", token, body=event)
            print(f"updated {key}")
    for key, have in existing.items():
        if key not in skipped:
            api("DELETE", f"{path}/{urllib.parse.quote(have['id'])}", token)
            print(f"removed {key}")


def notes():
    found = []
    for root in ("*", "archive/*"):
        found += sorted(NOTES.glob(f"{root}/deadlines/*/index.md"))
        found += sorted(NOTES.glob(f"{root}/deadlines/done/*/index.md"))
    return found


def cmd_push():
    LOCK_FILE.parent.mkdir(parents=True, exist_ok=True)
    with LOCK_FILE.open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        push(access_token())


def is_deadline(path):
    return (
        path.name == "index.md"
        and path.parent.parent.name == "deadlines"
        and path.parent.name != "done"
        and path.is_file()
    )


def is_note(path):
    return is_deadline(path) or (
        path.name == "index.md"
        and path.parent.parent.name == "done"
        and path.parent.parent.parent.name == "deadlines"
        and path.is_file()
    )


def cmd_done(name):
    if not name:
        die("usage: system-manager cal done <file>")
    src = Path(name).resolve()
    if not is_deadline(src):
        die(f"{name} is not a deadlines/<title>/index.md note")
    dest = src.parent.parent / "done" / src.parent.name
    if dest.exists():
        die(f"{dest} already exists")
    dest.parent.mkdir(exist_ok=True)
    src.parent.rename(dest)
    print(f"done: {dest}")
    cmd_push()
    cmd_sync()


def cmd_sweep():
    now = datetime.now().astimezone()
    for file in sorted(NOTES.glob("*/deadlines/*/index.md")):
        parsed = deadline(file) if is_deadline(file) else None
        if not parsed or datetime.fromisoformat(parsed[1]["end"]["dateTime"]) > now:
            continue
        dest = file.parent.parent / "done" / file.parent.name
        if dest.exists():
            print(f"skipped {file}: {dest} already exists", file=sys.stderr)
            continue
        dest.parent.mkdir(exist_ok=True)
        file.parent.rename(dest)
        print(f"done: {dest}")


def cmd_note(name, text):
    if not name or not text:
        die("usage: system-manager cal note <file> '<json>'")
    src = Path(name).resolve()
    if not is_note(src):
        die(f"{name} is not a deadlines/[done/]<title>/index.md note")
    try:
        got = json.loads(text)
        due = datetime.fromisoformat(got["start"]).strftime("%d/%m/%Y %H:%M")
        title = got.get("title", "").strip()
    except (ValueError, KeyError, TypeError, AttributeError) as e:
        die(f"bad deadline fields {text!r}: {e}")
    text_in = src.read_text()
    match = FRONT.match(text_in)
    lines = match[1].splitlines() if match else []
    body = (match[2] if match else text_in).strip()
    heading = re.match(r"#[ \t]+(.+)\n*", body)
    if heading:
        body = body[heading.end() :]
    found = [
        i for i, line in enumerate(lines) if line.partition(":")[0].strip() == "due"
    ]
    kind = next(
        (
            line.partition(":")[2].strip()
            for line in lines
            if line.partition(":")[0].strip() == "kind"
        ),
        "delivery",
    )
    first, _, rest = title.partition(" ")
    if first.lower() == kind:
        title = rest.strip() or kind
    if found:
        lines[found[0]] = f"due: {due}"
    else:
        lines.append(f"due: {due}")
    head = f"# {title}\n\n" if title else ""
    src.write_text("---\n" + "\n".join(lines) + "\n---\n\n" + head + body + "\n")
    print(f"saved: {src}")
    parsed = deadline(src)
    back = src.parent.parent.parent / src.parent.name
    if (
        not is_deadline(src)
        and parsed
        and datetime.fromisoformat(parsed[1]["end"]["dateTime"])
        > datetime.now().astimezone()
        and not back.exists()
    ):
        src.parent.rename(back)
        print(f"reopened: {back}")
    cmd_push()
    cmd_sync()


def cmd_subscribe(calendar_id):
    if not calendar_id:
        die("usage: system-manager cal subscribe <calendarId>")
    token = access_token()
    cal = api(
        "POST",
        "/users/me/calendarList",
        token,
        body={"id": calendar_id, "selected": True},
    )
    print(f"subscribed: {cal.get('summary', calendar_id)}")
    cmd_sync()


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "sync"
    args = sys.argv[2:]
    if cmd == "sync":
        cmd_sync()
    elif cmd == "subscribe":
        cmd_subscribe(args[0] if args else "")
    elif cmd == "add":
        cmd_add(" ".join(args).strip())
    elif cmd == "rm":
        cmd_rm(
            args[0] if args else "",
            args[1] if len(args) > 1 else "",
            args[2] if len(args) > 2 else "one",
        )
    elif cmd == "create":
        cmd_create(*(args + ["", ""])[:2])
    elif cmd == "update":
        cmd_update(*(args + ["", "", ""])[:3])
    elif cmd == "push":
        cmd_push()
    elif cmd == "done":
        cmd_done(args[0] if args else "")
    elif cmd == "note":
        cmd_note(*(args + ["", ""])[:2])
    elif cmd == "sweep":
        cmd_sweep()
    else:
        die(
            'usage: system-manager cal [sync|subscribe <calendarId>|add "<text>"'
            "|rm <calendarId> <eventId> [one|following|all]|create <calendarId> '<json>'"
            "|update <calendarId> <eventId> '<json>'|push|done <file>|sweep"
            "|note <file> '<json>']"
        )


if __name__ == "__main__":
    main()
