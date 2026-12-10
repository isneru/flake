import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["music", "musicqueue", "seek", "players"]
    readonly property var width: ({ music: 900, musicqueue: 900 })
    readonly property var visual: ({ music: BareState.mediaPlayer && PaletteState.q === "" ? "MediaView" : "" })

    function rows(lv) {
        if (lv.key === "music")
            return root.musicRows();
        if (lv.key === "musicqueue")
            return Music.queue.map((t, i) => ({ key: "q:" + i, label: Menu.line(t.title), right: Menu.line(t.artist) + (i === Music.pos ? " ▸" : ""), icon: t.thumb }));
        if (lv.key === "seek")
            return ["-10s", "+10s", "-30s", "+30s", "start"].map(s => ({ key: s, label: s }));
        return BareState.mediaPlayers.map(p => ({ key: p.desktopEntry || p.identity, label: Menu.line(p.trackTitle || p.identity),
                right: Menu.short(p.identity) + (p.isPlaying ? " ▸" : "") }));
    }

    function typed(lv, q) {
        const text = q.trim();
        if (lv.key === "seek")
            return [{ key: text, label: "seek to " + text }];
        if (lv.key !== "music")
            return [];
        if (!Music.ready)
            return [];
        if (Music.error && Music.resultsFor === text)
            return [{ key: "s:err", label: "Search failed: " + Music.error, info: true, pin: true }];
        if (Music.results.length)
            return Music.results.map(it => Object.assign(root.musicRow(it, "s:"), { pin: true }));
        return [{ key: "s:none", label: Music.resultsFor === text ? "Found nothing for " + Menu.name(text) : "Searching for " + Menu.name(text) + ".", info: true, pin: true }];
    }

    function header(lv) {
        if (lv.key === "seek")
            return [{ type: "text", label: "or type a position (1:30, 50%, -5s)" }];
        if (lv.key !== "music")
            return [];
        const cur = Music.current;
        const line = cur ? "now playing " + Menu.name(cur.title) + (cur.artist ? " by " + Menu.name(cur.artist) : "")
            : !Music.ready || Music.auth ? "type to search YouTube Music" : "not signed in to YouTube Music, so no personal mixes";
        return [{ type: "text", label: line }].concat(root.playerControls());
    }

    function enter(lv) {
        if (lv.key === "music") {
            Music.refresh();
        } else if (lv.key === "musicqueue") {
            PaletteState.selKey = "q:" + Music.pos;
            PaletteState.sel = Math.max(0, Music.pos);
        }
    }

    function leave(lv) {
        if (lv.key === "music")
            Music.search("");
    }

    function query(lv, text) {
        if (lv.key === "music")
            Music.search(text);
    }

    function headAct(lv, c) {
        if (lv.key !== "music")
            return;
        if (c.key === "seek" || c.key === "players")
            return PaletteState.push({ key: c.key, title: c.key });
        root.act(c.key);
    }

    function run(lv, it, fresh) {
        const k = it.key;
        if (lv.key === "seek") {
            const s = k.replace(/\s/g, "");
            const spec = s === "start" ? "0" : s.startsWith("-") ? "back:" + s.replace(/\D/g, "") : s.startsWith("+") ? "ahead:" + s.replace(/\D/g, "") : s;
            return root.seek(spec);
        }
        if (lv.key === "players") {
            Persist.setMediaPin(Persist.mediaPin === k ? "" : k);
            return PaletteState.back();
        }
        if (lv.key === "musicqueue") {
            Music.jump(parseInt(k.slice(2)));
            return PaletteState.close();
        }
        if (k === ":radio") {
            Music.radio();
            return PaletteState.close();
        }
        if (k === ":share") {
            Quickshell.execDetached(["wl-copy", "https://music.youtube.com/watch?v=" + Music.current.id]);
            BareState.showOsd("msg", { label: "Music", sub: "copied the link to " + Menu.name(Music.current.title) });
            return PaletteState.close();
        }
        if (k === ":login") {
            Quickshell.execDetached(["system-manager", "ytm-login"]);
            return PaletteState.close();
        }
        if (!it.item)
            return;
        if (fresh)
            return Music.playNext(it.item);
        Music.play(it.item);
        PaletteState.close();
    }

    function musicRow(it, prefix) {
        const kind = ({ album: "album", artist: "artist", playlist: "playlist" })[it.kind];
        return { key: prefix + it.kind + ":" + it.id, label: Menu.line(it.title), right: [kind, Menu.line(it.artist)].filter(x => x).join(", "),
            icon: it.thumb, item: it, hint: "[Shift+Enter] play next" };
    }

    function playerControls() {
        const p = BareState.mediaPlayer;
        if (!p)
            return [];
        const loop = p.loopState === MprisLoopState.Track ? "track" : p.loopState === MprisLoopState.Playlist ? "playlist" : "";
        return [
            p.canGoPrevious && ["previous", "previous", "skip_previous"],
            p.canTogglePlaying && ["toggle", p.isPlaying ? "pause" : "play", p.isPlaying ? "pause" : "play_arrow"],
            p.canGoNext && ["next", "next", "skip_next"],
            p.shuffleSupported && ["shuffle", "shuffle", "shuffle", p.shuffle],
            p.loopSupported && ["loop", loop ? "loop " + loop : "loop", loop === "track" ? "repeat_one" : "repeat", !!loop],
            p.canSeek && p.length > 0 && ["seek", "seek", "fast_forward"],
            ["players", "players", "swap_horiz"]
        ].filter(c => c).map(c => ({ type: "btn", key: c[0], label: c[1], glyph: c[2], on: !!c[3] }));
    }

    function musicRows() {
        if (!Music.ready)
            return PaletteSources.info(Music.down ? "The music player is not running." : "Connecting to the music player.");
        const rows = [];
        if (!Music.auth)
            rows.push({ key: ":login", label: "sign in to YouTube Music" });
        const cur = Music.current;
        if (cur)
            rows.push({ key: ":queue", label: "queue", right: Math.max(0, Music.queue.length - Music.pos - 1) + " up next", menu: "musicqueue", title: "queue", section: "playing" },
                { key: ":radio", label: "start a radio from " + Menu.name(cur.title) },
                { key: ":share", label: "copy the youtube link to " + Menu.name(cur.title) });
        const seen = new Set();
        for (const s of Music.home) {
            let first = true;
            for (const it of s.items) {
                const r = root.musicRow(it, "");
                if (seen.has(r.key))
                    continue;
                seen.add(r.key);
                rows.push(first ? Object.assign(r, { section: s.title.toLowerCase() }) : r);
                first = false;
            }
        }
        if (!Music.home.length)
            rows.push(...PaletteSources.info(Music.loading ? "Loading your home feed." : "Type to search YouTube Music."));
        return rows;
    }

    function act(what) {
        const p = BareState.mediaPlayer;
        if (!p)
            return "no player";
        if (what === "toggle" && p.canTogglePlaying)
            p.togglePlaying();
        else if (what === "next" && p.canGoNext)
            p.next();
        else if (what === "previous" && p.canGoPrevious)
            p.previous();
        else if (what === "shuffle" && p.shuffleSupported)
            p.shuffle = !p.shuffle;
        else if (what === "loop" && p.loopSupported)
            p.loopState = p.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                : (p.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None);
        else
            return "not available";
        return what;
    }

    function seek(spec) {
        const p = BareState.mediaPlayer;
        if (!p?.canSeek || !(p.length > 0))
            return "cannot seek";
        const s = String(spec).trim();
        let to;
        let m;
        if ((m = /^(back|ahead):(\d+)$/.exec(s)))
            to = p.position + (m[1] === "back" ? -1 : 1) * parseInt(m[2]);
        else if ((m = /^(\d+(?:\.\d+)?)%$/.exec(s)))
            to = p.length * parseFloat(m[1]) / 100;
        else if ((m = /^(\d+):(\d{1,2})$/.exec(s)))
            to = parseInt(m[1]) * 60 + parseInt(m[2]);
        else if ((m = /^(\d+)s?$/.exec(s)))
            to = parseInt(m[1]);
        else
            return "not understood";
        p.position = Math.max(0, Math.min(p.length - 1, to));
        return Menu.clock(p.position);
    }

    Timer {
        interval: 1000
        repeat: true
        running: PaletteState.open && PaletteState.level.key === "music"
        onTriggered: BareState.mediaPlayer?.positionChanged()
    }
}
