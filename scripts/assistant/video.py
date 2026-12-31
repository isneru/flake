"""Records the screen during a conversation, and keeps the parts where something happens.

Runs in its own process, so that ending the assistant still finishes the video. The engine writes
one JSON line per event to stdin, and closing it stops the recording.
"""

import json
import os
import select
import signal
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path

FPS = 30
BEFORE = 0.3
AFTER = 0.5
# He is only noticed after he has started to talk.
NOTICED = 0.7
PAUSE = 1.5
SIDES = 1600


def spans(events, ends):
    """When somebody is talking or Claude is acting, when the microphone is off, and his questions."""
    kept, off, asked = [], [], []
    phase, his, began, muted = "", False, None, None
    for e in [*events, {"t": "fim", "at": ends}]:
        at, kind, start = e["at"], e["t"], e["at"]
        if kind == "passo":
            phase = "falar"
        elif kind == "estado" and e.get("pausa"):
            start, his = at - (0 if his else NOTICED), True
        elif kind == "estado":
            phase = e["estado"]
        elif kind == "ouvido" and e["final"]:
            if len(e["texto"].split()) > 3:
                asked.append((began if his and began else at, e["texto"]))
            if not his and e["texto"]:
                kept.append((at, at))
            his = False
        elif kind == "mudo":
            if e["v"]:
                muted = muted or at
            elif muted:
                off.append((muted, at))
                muted = None
        elif kind == "fim":
            phase, his = "", False
            if muted:
                off.append((muted, at))
        busy = his or phase in ("falar", "fazer")
        if busy and began is None:
            began = start
        elif not busy and began is not None:
            kept.append((began, at))
            began = None
    return kept, off, asked


def joined(kept, ends):
    """With some room around each part, and without cutting the short pauses."""
    out = []
    for a, b in sorted(kept):
        a, b = max(0.0, a - BEFORE), min(ends, b + AFTER)
        if b <= a:
            continue
        if out and a - out[-1][1] < PAUSE:
            out[-1][1] = max(out[-1][1], b)
        else:
            out.append([a, b])
    return out


def moved(at, parts):
    """Where a moment of the recording ends up in the video."""
    return sum(max(0.0, min(at, b) - a) for a, b in parts)


def length(file):
    ask = [
        "ffprobe",
        "-v",
        "error",
        "-show_entries",
        "format=duration",
        "-of",
        "csv=p=0",
    ]
    return float(subprocess.run([*ask, file], capture_output=True, check=True).stdout)


def during(parts):
    """The picture and the sound are cut on the same grid, one frame, or they drift apart."""
    if len(parts) > 1:
        # As a balanced tree, because ffmpeg refuses a sum more than 100 deep.
        middle = len(parts) // 2
        return f"({during(parts[:middle])}+{during(parts[middle:])})"
    a, b = parts[0]
    half = 0.5 / FPS
    return f"between(t,{a - half:.4f},{b - half:.4f})"


def cut(raw, out, events, stopped, ends):
    zero = stopped - ends
    events = [{**e, "at": max(0.0, e["at"] - zero)} for e in events]
    kept, off, asked = spans(events, ends)
    parts = joined(kept, ends) or [[0.0, ends]]

    marks = [(moved(at, parts), text) for at, text in asked]
    total = moved(ends, parts)
    if not marks or marks[0][0] > 1:
        marks.insert(0, (0.0, "Start"))
    about = [
        ";FFMETADATA1",
        f"title=Session of {datetime.fromtimestamp(zero):%Y-%m-%d %H:%M}",
    ]
    for n, (at, text) in enumerate(marks):
        until = marks[n + 1][0] if n + 1 < len(marks) else total
        title = " ".join(text.split())[:100]
        title = "".join("\\" + c if c in "=;#\\" else c for c in title)
        about += ["[CHAPTER]", "TIMEBASE=1/1000", f"START={at * 1000:.0f}"]
        about += [f"END={max(until, at) * 1000:.0f}", f"title={title}"]
    chapters = raw.with_suffix(".txt")
    chapters.write_text("\n".join(about) + "\n")

    chosen = during(parts)
    quiet = f"volume=0:enable='{during(off)}'," if off else ""
    even = f"aresample=48000,asetnsamples={SIDES}:p=1"
    graph = raw.with_suffix(".graph")
    graph.write_text(
        f"[0:v]fps={FPS},select='{chosen}',setpts=N/{FPS}/TB,format=yuv420p[v];"
        f"[0:a:1]{even},{quiet}anull[mic];[0:a:0]{even}[rest];"
        "[rest][mic]amix=inputs=2:normalize=0:duration=longest,"
        f"{even},aselect='{chosen}',asetpts=N/SR/TB[a]"
    )
    command = ["nice", "-n", "15", "ffmpeg", "-nostdin", "-v", "error", "-y", "-i", raw]
    command += ["-i", chapters, "-/filter_complex", graph, "-map", "[v]", "-map", "[a]"]
    command += ["-map_metadata", "1", "-map_chapters", "1", "-c:v", "libx264"]
    command += ["-preset", "veryfast", "-crf", "23", "-threads", "6", "-c:a", "aac"]
    command += ["-b:a", "160k", "-movflags", "+faststart", out]
    done = subprocess.run(command, check=False).returncode == 0
    chapters.unlink()
    graph.unlink()
    return done


def say(*what):
    subprocess.run(
        ["quickshell", "ipc", "call", *what], capture_output=True, check=False
    )


def main(monitor, folder):
    signal.signal(signal.SIGINT, signal.SIG_IGN)
    signal.signal(signal.SIGTERM, signal.SIG_IGN)
    folder = Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    name = f"session-{datetime.now():%Y%m%d-%H%M%S}"
    raw, out = folder / f".{name}.mkv", folder / f"{name}.mp4"
    command = [
        "gpu-screen-recorder",
        "-w",
        monitor,
        "-f",
        str(FPS),
        "-fm",
        "cfr",
        "-v",
        "no",
    ]
    command += [
        "-q",
        "very_high",
        "-a",
        "default_output",
        "-a",
        "default_input",
        "-o",
        raw,
    ]
    recorder = subprocess.Popen(
        command,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        preexec_fn=lambda: signal.signal(signal.SIGINT, signal.SIG_DFL),
    )
    told = b""
    while recorder.poll() is None:
        if select.select([0], [], [], 0.5)[0]:
            piece = os.read(0, 65536)
            if not piece:
                break
            told += piece
    events = [json.loads(line) for line in told.splitlines()]
    stopped = time.time()
    recorder.send_signal(signal.SIGINT)
    recorder.wait()
    try:
        ends = length(raw)
    except (subprocess.CalledProcessError, ValueError):
        say("bare", "say", "Session not recorded", "The screen recorder stopped")
        return
    if cut(raw, out, events, stopped, ends):
        raw.unlink()
    else:
        out.unlink(missing_ok=True)
        out = raw.rename(folder / f"{name}.mkv")
    say("recording", "saved", str(out))


if __name__ == "__main__":
    main(*sys.argv[1:3])
