import asyncio
import json
import os
import sqlite3
import sys
import time
from pathlib import Path

from requests import RequestException
from yt_dlp import YoutubeDL
from yt_dlp.cookies import extract_cookies_from_browser
from yt_dlp.utils import DownloadError
from ytmusicapi import YTMusic
from ytmusicapi.exceptions import YTMusicError

RUN = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "ytm"
DATA = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
STORES = [DATA / "ytm/webengine"]
LISTEN = 30
STALE = 5 * 3600
FRESH = 600
AHEAD = 3
FAILS = (YTMusicError, RequestException, KeyError, TypeError)


class Quiet:
    def debug(self, *a, **k):
        pass

    info = warning = error = debug


def esc(s):
    s = str(s)
    return f"%{len(s.encode())}%{s}"


def thumb(raw):
    ts = raw.get("thumbnails") or raw.get("thumbnail") or []
    if isinstance(ts, dict):
        ts = ts.get("thumbnails", [])
    fit = [t for t in ts if t.get("width", 0) >= 120]
    return (fit[0] if fit else ts[-1])["url"] if ts else ""


def artists(raw):
    found = [a["name"] for a in raw.get("artists") or [] if a.get("name")]
    if found:
        return ", ".join(found)
    author = raw.get("author")
    if isinstance(author, list):
        return ", ".join(a.get("name", "") for a in author)
    return author or ""


def item(raw):
    if not raw:
        return None
    kind = raw.get("resultType")
    vid, pid, bid = raw.get("videoId"), raw.get("playlistId"), raw.get("browseId") or ""
    if kind in ("song", "video") or (not kind and vid):
        kind, key = "song", vid
    elif kind == "album" or bid.startswith("MPRE"):
        kind, key = "album", bid
    elif kind == "artist" or bid.startswith("UC"):
        kind, key = "artist", bid
    elif kind == "playlist" or pid:
        kind, key = "playlist", pid or bid.removeprefix("VL")
    else:
        return None
    if not key:
        return None
    album = raw.get("album")
    return {
        "kind": kind,
        "id": key,
        "title": raw.get("title") or raw.get("artist") or "",
        "artist": artists(raw),
        "album": album.get("name", "") if isinstance(album, dict) else "",
        "thumb": thumb(raw),
        "length": raw.get("length") or raw.get("duration") or "",
    }


class Api:
    def __init__(self):
        self.yt, self.authed, self.made = YTMusic(), False, 0.0

    def fresh(self):
        self.yt, self.authed = YTMusic(), False
        for store in STORES:
            if not (store / "Cookies").exists():
                continue
            try:
                jar = extract_cookies_from_browser("chromium", str(store), Quiet())
            except (OSError, ValueError, sqlite3.Error):
                continue
            c = {k.name: k.value for k in jar if k.domain.endswith("youtube.com")}
            if "__Secure-3PAPISID" not in c:
                continue
            yt = YTMusic(
                auth={
                    "cookie": "; ".join(f"{k}={v}" for k, v in c.items()),
                    "authorization": "SAPISIDHASH 0",
                    "x-goog-authuser": "0",
                    "origin": "https://music.youtube.com",
                }
            )
            try:
                yt.get_account_info()
            except FAILS:
                continue
            self.yt, self.authed = yt, True
            break
        self.made = time.time()

    def call(self, fn):
        if not self.made:
            self.fresh()
        try:
            return fn(self.yt)
        except FAILS:
            self.fresh()
            return fn(self.yt)


def songs(raw):
    return [x for x in map(item, raw) if x and x["kind"] == "song"]


def tracks(api, it):
    kind, key = it["kind"], it["id"]
    if kind == "song":
        out = songs(
            api.call(
                lambda yt: yt.get_watch_playlist(videoId=key, radio=True, limit=50)
            )["tracks"]
        )
        return (
            out
            if out and out[0]["id"] == key
            else [it] + [t for t in out if t["id"] != key]
        )
    if kind == "album":
        pid = api.call(lambda yt: yt.get_album(key))["audioPlaylistId"]
    elif kind == "artist":
        a = api.call(lambda yt: yt.get_artist(key))
        pid = a.get("radioId") or a.get("shuffleId")
    elif key == "LM":
        return songs(api.call(lambda yt: yt.get_liked_songs(limit=200))["tracks"])
    else:
        pid = key
    return songs(
        api.call(lambda yt: yt.get_watch_playlist(playlistId=pid, limit=200))["tracks"]
    )


def home(api):
    if time.time() - api.made > FRESH:
        api.fresh()
    out = []
    shelves = api.call(lambda yt: yt.get_home(limit=20))
    if api.authed:
        try:
            mine = api.call(lambda yt: yt.get_library_playlists(limit=None))
        except FAILS:
            mine = []
        shelves.insert(0, {"title": "Your playlists", "contents": mine})
    for s in shelves:
        items = [x for x in map(item, s.get("contents") or []) if x]
        if items:
            out.append({"title": s.get("title", ""), "items": items})
    return out


def search(api, q):
    seen, out = set(), []
    for x in map(item, api.call(lambda yt: yt.search(q, limit=20))):
        if x and (x["kind"], x["id"]) not in seen:
            seen.add((x["kind"], x["id"]))
            out.append(x)
    return out[:30]


class Player:
    def __init__(self, command):
        self.command = command
        self.api = Api()
        self.ydl = YoutubeDL(
            {
                "format": "bestaudio",
                "quiet": True,
                "no_warnings": True,
                "logger": Quiet(),
            }
        )
        self.queue, self.pos, self.paused = [], -1, True
        self.clients = set()
        self.urls = {}
        self.retried = set()
        self.logged = None
        self.extending = False
        self.resolving = asyncio.Lock()
        self.req, self.waiting = 0, {}

    async def start(self):
        RUN.mkdir(mode=0o700, parents=True, exist_ok=True)
        sock = RUN / "mpv.sock"
        sock.unlink(missing_ok=True)
        self.proc = await asyncio.create_subprocess_exec(
            *self.command, f"--input-ipc-server={sock}"
        )
        for _ in range(200):
            if sock.exists():
                break
            await asyncio.sleep(0.05)
        self.reader, self.writer = await asyncio.open_unix_connection(str(sock))
        asyncio.create_task(self.events())
        asyncio.create_task(self.watch())
        asyncio.create_task(self.listen())
        await self.mpv("observe_property", 1, "playlist-pos")
        await self.mpv("observe_property", 2, "pause")
        ctl = RUN / "ctl.sock"
        ctl.unlink(missing_ok=True)
        await asyncio.start_unix_server(self.client, path=str(ctl))

    async def watch(self):
        await self.proc.wait()
        os._exit(1)

    async def mpv(self, *args):
        self.req += 1
        fut = asyncio.get_running_loop().create_future()
        self.waiting[self.req] = fut
        self.writer.write(
            (
                json.dumps({"command": list(args), "request_id": self.req}) + "\n"
            ).encode()
        )
        await self.writer.drain()
        return await fut

    async def events(self):
        while line := await self.reader.readline():
            msg = json.loads(line)
            if "request_id" in msg and msg["request_id"] in self.waiting:
                self.waiting.pop(msg["request_id"]).set_result(msg)
            elif (
                msg.get("event") == "property-change"
                and msg.get("name") == "playlist-pos"
            ):
                await self.moved(msg.get("data"))
            elif msg.get("event") == "property-change" and msg.get("name") == "pause":
                self.paused = bool(msg.get("data"))
            elif msg.get("event") == "end-file" and msg.get("reason") == "error":
                asyncio.create_task(self.failed(msg.get("playlist_entry_id")))
        os._exit(1)

    async def moved(self, pos):
        self.pos = pos if isinstance(pos, int) else -1
        self.broadcast()
        if 0 <= self.pos < len(self.queue):
            for t in self.queue[self.pos + 1 : self.pos + 2]:
                asyncio.create_task(self.resolve(t))
            if self.pos >= len(self.queue) - AHEAD:
                asyncio.create_task(self.extend())

    async def failed(self, entry):
        entries = (await self.mpv("get_property", "playlist")).get("data") or []
        index = next((i for i, e in enumerate(entries) if e.get("id") == entry), -1)
        key = entries[index]["filename"].rsplit("v=", 1)[-1] if index >= 0 else ""
        if not key or key in self.retried:
            return
        self.retried.add(key)
        self.urls.pop(key, None)
        await self.mpv("set_property", f"user-data/ytm/{key}", "")
        await self.mpv("playlist-play-index", index)

    async def resolve(self, t):
        async with self.resolving:
            key = t["id"]
            if time.time() - self.urls.get(key, 0) < STALE:
                return
            try:
                info = await asyncio.to_thread(
                    self.ydl.extract_info,
                    f"https://www.youtube.com/watch?v={key}",
                    download=False,
                )
            except DownloadError:
                return
            tags = ",".join(
                f"{k}={esc(t[k])}" for k in ("title", "artist", "album") if t.get(k)
            )
            edl = (
                f"edl://!global_tags,{tags};{esc(info['url'])}"
                if tags
                else f"edl://{esc(info['url'])}"
            )
            await self.mpv("set_property", f"user-data/ytm/{key}", edl)
            self.urls[key] = time.time()
            self.retried.discard(key)

    @staticmethod
    def url(t):
        return f"https://www.youtube.com/watch?v={t['id']}"

    async def load(self, t, flags):
        opts = f"force-media-title={esc(t['title'])}" if t.get("title") else ""
        await self.mpv("loadfile", self.url(t), flags, -1, opts)

    async def play(self, it):
        found = await asyncio.to_thread(tracks, self.api, it)
        if not found:
            return {"error": "nothing to play"}
        await self.resolve(found[0])
        self.queue = found
        await self.load(found[0], "replace")
        for t in found[1:]:
            await self.load(t, "append")
        await self.mpv("set_property", "pause", False)
        self.broadcast()
        return {"title": found[0]["title"]}

    async def next(self, it):
        found = (
            [it]
            if it["kind"] == "song"
            else await asyncio.to_thread(tracks, self.api, it)
        )
        if not 0 <= self.pos < len(self.queue):
            return await self.play(it)
        for t in reversed(found):
            await self.load(t, "insert-next")
        self.queue[self.pos + 1 : self.pos + 1] = found
        asyncio.create_task(self.resolve(found[0]))
        self.broadcast()
        return {"title": found[0]["title"] if found else ""}

    async def radio(self):
        if not 0 <= self.pos < len(self.queue):
            return {"error": "nothing is playing"}
        cur = self.queue[self.pos]
        found = await asyncio.to_thread(tracks, self.api, cur)
        await self.mpv("playlist-clear")
        self.queue, self.pos = [cur], 0
        for t in found:
            if t["id"] != cur["id"]:
                self.queue.append(t)
                await self.load(t, "append")
        if len(self.queue) > 1:
            asyncio.create_task(self.resolve(self.queue[1]))
        self.broadcast()
        return {"title": cur["title"]}

    async def extend(self):
        if self.extending or not self.queue:
            return
        self.extending = True
        try:
            seen = {t["id"] for t in self.queue}
            found = await asyncio.to_thread(tracks, self.api, self.queue[-1])
            fresh = [t for t in found if t["id"] not in seen][:25]
            for t in fresh:
                await self.load(t, "append")
            self.queue.extend(fresh)
            self.broadcast()
        finally:
            self.extending = False

    async def listen(self):
        while True:
            await asyncio.sleep(5)
            if (
                self.paused
                or not 0 <= self.pos < len(self.queue)
                or not self.api.authed
            ):
                continue
            key = self.queue[self.pos]["id"]
            if self.logged == (self.pos, key):
                continue
            at = (await self.mpv("get_property", "time-pos")).get("data") or 0
            if at < LISTEN:
                continue
            self.logged = (self.pos, key)
            try:
                await asyncio.to_thread(self.record, key)
            except FAILS:
                continue

    def record(self, key):
        yt = self.api.yt
        yt.add_history_item(yt.get_song(key))

    def state(self):
        return {
            "event": "state",
            "queue": self.queue,
            "pos": self.pos,
            "auth": self.api.authed,
        }

    def broadcast(self):
        line = (json.dumps(self.state()) + "\n").encode()
        for w in list(self.clients):
            try:
                w.write(line)
            except (OSError, RuntimeError):
                self.clients.discard(w)

    async def handle(self, msg):
        cmd = msg.get("cmd")
        if cmd == "home":
            sections = await asyncio.to_thread(home, self.api)
            self.broadcast()
            return {"sections": sections}
        if cmd == "search":
            return {
                "q": msg.get("q", ""),
                "items": await asyncio.to_thread(search, self.api, msg.get("q", "")),
            }
        if cmd == "play":
            return await self.play(msg["item"])
        if cmd == "next":
            return await self.next(msg["item"])
        if cmd == "radio":
            return await self.radio()
        if cmd == "jump":
            await self.mpv("playlist-play-index", int(msg["index"]))
            await self.mpv("set_property", "pause", False)
            return {}
        return {"error": f"unknown command {cmd}"}

    async def answer(self, writer, msg):
        try:
            out = await self.handle(msg)
        except Exception as e:  # noqa: BLE001 - reported to the client, which shows it
            out = {"error": str(e) or type(e).__name__}
        try:
            writer.write((json.dumps({"id": msg.get("id"), **out}) + "\n").encode())
            await writer.drain()
        except OSError:
            self.clients.discard(writer)

    async def client(self, reader, writer):
        self.clients.add(writer)
        writer.write((json.dumps(self.state()) + "\n").encode())
        while line := await reader.readline():
            try:
                msg = json.loads(line)
            except ValueError:
                continue
            asyncio.create_task(self.answer(writer, msg))
        self.clients.discard(writer)
        writer.close()


async def main():
    player = Player(sys.argv[1:])
    await player.start()
    await asyncio.Event().wait()


if __name__ == "__main__":
    asyncio.run(main())
