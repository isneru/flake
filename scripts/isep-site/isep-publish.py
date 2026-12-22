import os
import shutil
import subprocess
import sys
import threading
import time

import pathspec

SRC = os.environ["NOTES"]
DEST = os.environ["PUBLIC"]


def hidden(name):
    return name.startswith(".") or name == "node_modules"


def load(directory):
    try:
        with open(os.path.join(directory, ".ignore")) as f:
            return pathspec.GitIgnoreSpec.from_lines(f)
    except FileNotFoundError:
        return None


def ignored(rules, rel, is_dir):
    verdict = False
    for base, spec in rules:
        path = os.path.relpath(rel, base) if base else rel
        if is_dir:
            path += "/"
        for pattern in spec.patterns:
            if pattern.include is not None and pattern.match_file(path) is not None:
                verdict = pattern.include
    return verdict


def wanted():
    files, dirs = {}, set()

    def walk(rel, rules):
        here = os.path.join(SRC, rel)
        spec = load(here)
        if spec:
            rules = [*rules, (rel, spec)]
        try:
            entries = sorted(os.scandir(here), key=lambda e: e.name)
        except OSError:
            return
        for entry in entries:
            if hidden(entry.name):
                continue
            child = os.path.join(rel, entry.name) if rel else entry.name
            is_dir = entry.is_dir(follow_symlinks=True)
            if ignored(rules, child, is_dir):
                continue
            if is_dir:
                dirs.add(child)
                walk(child, rules)
            elif entry.is_file(follow_symlinks=True):
                files[child] = os.path.realpath(entry.path)

    walk("", [])
    return files, dirs


def place(src, dest):
    st = os.stat(src)
    try:
        cur = os.stat(dest, follow_symlinks=False)
        if cur.st_ino == st.st_ino and cur.st_dev == st.st_dev:
            return
    except FileNotFoundError:
        pass
    tmp = f"{dest}.publish-tmp"
    try:
        os.unlink(tmp)
    except FileNotFoundError:
        pass
    try:
        os.link(src, tmp)
    except OSError:
        shutil.copy2(src, tmp)
    os.replace(tmp, dest)


def sync():
    files, dirs = wanted()
    for d in sorted(dirs):
        os.makedirs(os.path.join(DEST, d), exist_ok=True)
    for rel, src in files.items():
        try:
            place(src, os.path.join(DEST, rel))
        except OSError as e:
            print(f"skip {rel}: {e}", file=sys.stderr)
    for root, subdirs, names in os.walk(DEST, topdown=False):
        rel = os.path.relpath(root, DEST)
        rel = "" if rel == "." else rel
        for name in names:
            child = os.path.join(rel, name) if rel else name
            if child not in files:
                os.unlink(os.path.join(root, name))
        for name in subdirs:
            child = os.path.join(rel, name) if rel else name
            path = os.path.join(root, name)
            if child not in dirs:
                if os.path.islink(path):
                    os.unlink(path)
                else:
                    shutil.rmtree(path)


def main():
    os.makedirs(DEST, exist_ok=True)
    sync()
    if "--once" in sys.argv:
        return
    changed = threading.Event()

    def watch():
        proc = subprocess.Popen(
            [
                "inotifywait",
                "-m",
                "-r",
                "-q",
                "-e",
                "close_write,create,delete,move,attrib",
                "--exclude",
                "/node_modules(/|$)",
                SRC,
            ],
            stdout=subprocess.PIPE,
            text=True,
        )
        for _ in proc.stdout:
            changed.set()
        os._exit(1)

    threading.Thread(target=watch, daemon=True).start()
    while True:
        changed.wait(60)
        time.sleep(0.15)
        changed.clear()
        sync()


if __name__ == "__main__":
    main()
