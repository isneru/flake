"""Open on sc.neru.sh only the lesson that is happening now.

A Google Calendar event "SC <course> - Aula N" opens ~/sharkcoders/turmas/<class>/aulaNN/exercicios
from 30 min before it starts until 15 min after it ends. The class is the event's weekday and
start time, so an event on Saturday at 11:30 is `sabado-11h30`. The site is a folder of symlinks
that Caddy serves: <class>/site.md for every class, <class>/aulaNN only while it is open.

Usage: sc-aulas [ISO time to pretend it is now]
"""

import json
import os
import re
import sys
from datetime import datetime, timedelta
from pathlib import Path

AGENDA = Path.home() / ".local/state/quickshell/agenda.json"
TURMAS = Path.home() / "sharkcoders/turmas"
SITE = Path.home() / ".local/state/sc-site"
# Where Caddy sees TURMAS (a bind mount; the home folder itself is closed to it).
TURMAS_IN_CADDY = "/srv/sc-turmas"
BEFORE, AFTER = timedelta(minutes=30), timedelta(minutes=15)
DAYS = ["segunda", "terca", "quarta", "quinta", "sexta", "sabado", "domingo"]


def turma(start):
    minutes = f"{start.minute:02d}" if start.minute else ""
    return f"{DAYS[start.weekday()]}-{start.hour}h{minutes}"


def open_lessons(now):
    try:
        events = json.loads(AGENDA.read_text())["events"]
    except (OSError, ValueError, KeyError) as e:
        # Closed is the safe side: a lesson must never stay up because the agenda broke.
        print(f"no agenda ({e}): every lesson closed", file=sys.stderr)
        return
    for e in events:
        m = re.fullmatch(r"SC .+ - Aula (\d+)", e.get("title", ""))
        if not m or "T" not in e.get("start", ""):
            continue
        start = datetime.fromisoformat(e["start"]).astimezone()
        end = datetime.fromisoformat(e["end"]).astimezone()
        if start - BEFORE <= now <= end + AFTER:
            yield turma(start), f"aula{int(m[1]):02d}"


def main():
    now = datetime.fromisoformat(sys.argv[1]) if len(sys.argv) > 1 else datetime.now()
    now = now.astimezone()

    want = {}
    for t in TURMAS.iterdir():
        if (t / "site.md").is_file():
            want[f"{t.name}/site.md"] = f"{TURMAS_IN_CADDY}/{t.name}/site.md"
    for t, aula in open_lessons(now):
        if f"{t}/site.md" in want and (TURMAS / t / aula / "exercicios").is_dir():
            want[f"{t}/{aula}"] = f"{TURMAS_IN_CADDY}/{t}/{aula}/exercicios"

    # Change SITE in place: Caddy bind-mounts it, so the folder itself must never be replaced.
    SITE.mkdir(parents=True, exist_ok=True)
    for d in SITE.iterdir():
        if d.is_dir() and not d.is_symlink():
            for link in d.iterdir():
                if link.is_symlink() and f"{d.name}/{link.name}" not in want:
                    link.unlink()
            if not any(d.iterdir()):
                d.rmdir()
    for rel, target in want.items():
        link = SITE / rel
        if link.is_symlink() and os.readlink(link) == target:
            continue
        link.parent.mkdir(exist_ok=True)
        if link.is_symlink():
            link.unlink()
        link.symlink_to(target)

    print(
        "open:",
        " ".join(sorted(r for r in want if not r.endswith("site.md"))) or "none",
    )


if __name__ == "__main__":
    main()
