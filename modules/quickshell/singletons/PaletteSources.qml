pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "root:/singletons"

Singleton {
    id: root

    property int rev: 0
    property var clip: []
    property bool clipLoaded: false
    property var clipReady: []
    property var repos: []
    property var saved: []
    property var books: []
    property var topics: ({})
    property var dirs: ({})
    property var calcLog: []
    property var deadlines: []
    property var courses: []
    property var calcVars: []
    property string calcLast: ""
    property string calcLive: ""
    property string calcLiveFor: ""

    readonly property string home: Quickshell.env("HOME")
    readonly property var levels: ["windows", "clip", "clipdel", "timer", "audio", "audiolevel", "repos", "displays", "display", "displayopt", "displaymode",
        "net", "seek", "players", "record", "send", "peers", "trusted", "browse", "input", "shelf", "shelfitem", "calendar", "event", "notes", "topics",
        "weather", "places", "tray", "traymenu", "calc", "saved", "device", "deadlines", "deadline", "dlcourse", "dltimeline", "wifiqr", "monitor", "music", "musicqueue"]
    readonly property var imageExts: ["png", "jpg", "jpeg", "gif", "webp", "bmp", "avif"]

    function handles(key) {
        return root.levels.indexOf(key) >= 0;
    }

    function parse(text) {
        return String(text || "").split("\n").filter(l => l.indexOf("\t") > 0).map(l => {
            const t = l.indexOf("\t");
            let label = l.slice(t + 1);
            const r = { key: l.slice(0, t), cat: "" };
            const m = /^\[( |x)\] /.exec(label);
            if (m) {
                r.box = "check";
                r.on = m[1] === "x";
                label = label.slice(4);
            }
            if (/ >$/.test(label)) {
                r.sub = true;
                label = label.slice(0, -2);
            }
            r.label = label;
            return r;
        });
    }

    function info(label) {
        return [{ key: "info", label: label, info: true }];
    }

    function dur(text) {
        const s = String(text).replace(/\s/g, "");
        let m;
        if (/^\d+$/.test(s))
            return parseInt(s) * 60;
        if ((m = /^(\d+)h(\d+)$/.exec(s)))
            return parseInt(m[1]) * 3600 + parseInt(m[2]) * 60;
        if (s && (m = /^(?:(\d+)h)?(?:(\d+)(?:m|min))?(?:(\d+)s)?$/.exec(s)))
            return parseInt(m[1] || 0) * 3600 + parseInt(m[2] || 0) * 60 + parseInt(m[3] || 0);
        return 0;
    }

    function rows(lv) {
        root.rev;
        switch (lv.key) {
        case "windows": return root.windowRows();
        case "clip": return !root.clipLoaded ? root.info("Reading the clipboard.") : root.clip.map(c => root.clipRow(c))
            .concat([{ key: "delete", label: "delete an entry", menu: "clipdel", action: true }, { key: "wipe", label: "wipe the history", ask: true, action: true }]);
        case "clipdel": return !root.clipLoaded ? root.info("Reading the clipboard.") : root.clip.map(c => root.clipRow(c));
        case "timer": return root.timerRows();
        case "audio": return root.audioRows();
        case "audiolevel": {
            const n = Menu.audioNode(lv.node);
            return [{ key: "mute", label: "muted", box: "check", on: !!n?.audio?.muted }]
                .concat([100, 75, 50, 25].map(v => ({ key: "lvl:" + v, label: v + "%", box: "radio", on: Math.round((n?.audio?.volume ?? 0) * 100) === v })));
        }
        case "repos": return root.repos.map(r => ({ key: r, label: r.split("/").pop() }));
        case "displays": {
            const all = root.parse(Menu.displays());
            if (all.length === 1)
                return root.displayRows(all[0].key);
            return all.map(r => r.key === "mode" ? Object.assign(r, { menu: "displaymode", title: "displays mode" })
                : Object.assign(r, { menu: "display", title: r.key, args: { name: r.key } }));
        }
        case "display": return root.displayRows(lv.name);
        case "displayopt": return root.parse(Menu.displayOptions(lv.name, lv.opt)).map(r => Object.assign(r, { box: "radio" }));
        case "displaymode": return root.parse(Menu.displayModes()).map(r => Object.assign(r, { box: "radio" }));
        case "net": return root.parse(Menu.net()).map(r => r.key.startsWith("dns:") ? Object.assign(r, { box: "radio" })
            : r.key === "qr" ? Object.assign(r, { menu: "wifiqr", title: "wifi qr code" }) : r);
        case "wifiqr": return [];
        case "monitor": return [];
        case "seek": return ["-10s", "+10s", "-30s", "+30s", "start"].map(s => ({ key: s, label: s }));
        case "players": return BareState.mediaPlayers.map(p => ({ key: p.desktopEntry || p.identity, label: Menu.line(p.trackTitle || p.identity),
                right: Menu.short(p.identity) + (p.isPlaying ? " ▸" : "") }));
        case "record": return [["none", "no audio"], ["system", "system audio"], ["mic", "microphone"], ["both", "system audio and microphone"]]
            .map(r => ({ key: r[0], label: r[1] }));
        case "send": return root.sendRows();
        case "peers": return LocalSend.peers.map(p => ({ key: p.fingerprint, label: Menu.line(p.alias), right: p.deviceModel || p.deviceType || "device" }))
            .concat([{ key: ":rescan", label: "rescan" }]);
        case "trusted": return root.trustedRows();
        case "browse": return root.browseRows(lv);
        case "input": return [];
        case "shelf": return root.shelfRows();
        case "shelfitem": return [["open", "open"], ["reveal", "reveal"], ["copy", "copy the file"], ["copyPath", "copy the path"], ["send", "send"], ["remove", "remove"]]
            .map(r => ({ key: r[0], label: r[1] }));
        case "calendar": return [{ key: "add", label: "add an event", menu: "input", title: "new event (gym tomorrow 7pm)", args: { target: "cal" } }, { key: "sync", label: "sync now" }]
            .concat(root.calRows());
        case "event": return root.parse(Menu.calActions(lv.id)).map(r => r.key === "delete" ? Object.assign(r, { label: "delete the event", ask: true }) : r);
        case "notes": return root.books.map(b => ({ key: b, label: b, menu: "topics", title: b + " topic", args: { book: b } }));
        case "topics": return (root.topics[lv.book] ?? []).map(t => ({ key: t, label: t }));
        case "weather": return root.parse(Menu.weather()).map(r => r.key === "place" ? Object.assign(r, { menu: "input", title: "city", args: { target: "weather" } })
            : r);
        case "places":
            if (Weather.searching)
                return root.info(`Looking for ${Menu.name(lv.q)}.`);
            return Weather.places.length ? root.parse(Menu.weatherPlaces()) : root.info(`Found no place called ${Menu.name(lv.q)}.`);
        case "tray": {
            const all = root.parse(Menu.tray());
            return all.length ? all : root.info("Nothing is in the tray.");
        }
        case "traymenu": return root.parse(Menu.trayRows()).map(r => r.sub ? Object.assign(r, { menu: "traymenu", title: r.label, args: { sub: parseInt(r.key.slice(4)) } }) : r);
        case "deadlines": return [{ key: "new", label: "add a deadline", menu: "dlcourse", title: "course" }, { key: "timeline", label: "see the timeline", menu: "dltimeline", title: "timeline" }]
            .concat(root.deadlineRows());
        case "dltimeline": return root.deadlineRows();
        case "deadline": return [{ key: "open", label: "open" }, { key: "done", label: "mark done" }];
        case "dlcourse": return root.courses.map(c => ({ key: c, label: c, menu: "input", title: c.toUpperCase() + " deadline title", args: { target: "dltitle", course: c } }));
        case "calc": return root.calcLog.map((c, i) => ({ key: "log:" + i, label: c.text }));
        case "music": return root.musicRows();
        case "musicqueue": return Music.queue.map((t, i) => ({ key: "q:" + i, label: Menu.line(t.title), right: Menu.line(t.artist) + (i === Music.pos ? " ▸" : ""), icon: t.thumb }));
        case "saved": return root.saved.length
            ? root.saved.map(n => ({ key: n, label: Menu.line(n), ask: true, askLabel: "forget " + Menu.name(n) }))
            : root.info("No saved networks.");
        case "device": return root.parse(Menu.btActions(lv.addr))
            .filter(r => r.key.startsWith("noise-") || r.key === "forget")
            .map(r => r.key === "forget" ? Object.assign(r, { ask: true }) : Object.assign(r, { box: "radio" }));
        }
        return [];
    }

    function typed(lv, q) {
        const text = q.trim();
        if (!text)
            return [];
        switch (lv.key) {
        case "timer": {
            const secs = root.dur(text);
            if (!secs)
                return [];
            return Countdown.active ? [{ key: "add:" + secs, label: "add " + text }] : [{ key: "start:" + secs, label: "start a " + text + " timer" }];
        }
        case "audiolevel":
            return /^\d+%?$/.test(text) ? [{ key: "lvl:" + parseInt(text), label: "set to " + parseInt(text) + "%" }] : [];
        case "seek":
            return [{ key: text, label: "seek to " + text }];
        case "notes":
            return [{ key: "new", label: "new notebook " + Menu.name(text), menu: "topics", title: text + " topic", args: { book: text } }];
        case "topics":
            return [{ key: "new:" + text, label: "new topic " + Menu.name(text) }];
        case "calc":
            return [{ key: "eval", label: root.calcLiveFor === text && root.calcLive ? text + " = " + root.calcLive : text + " = ?", pin: true }];
        case "music": {
            if (!Music.ready)
                return [];
            if (Music.error && Music.resultsFor === text)
                return [{ key: "s:err", label: "Search failed: " + Music.error, info: true, pin: true }];
            if (Music.results.length)
                return Music.results.map(it => Object.assign(root.musicRow(it, "s:"), { pin: true }));
            return [{ key: "s:none", label: Music.resultsFor === text ? "Found nothing for " + Menu.name(text) : "Searching for " + Menu.name(text) + ".", info: true, pin: true }];
        }
        }
        return [];
    }

    function header(lv) {
        switch (lv.key) {
        case "timer": return [{ type: "text", label: Countdown.active ? `${Countdown.title.toLowerCase()} ${Countdown.label}${Countdown.paused ? " (paused)" : ""}` : "no timer running, type a length (12m, 1h30, 90s)" }];
        case "audiolevel": return [{ type: "text", label: Menu.level(Menu.audioNode(lv.node)) }];
        case "seek": return [{ type: "text", label: "or type a position (1:30, 50%, -5s)" }];
        case "send": {
            const s = Menu.sendState();
            return s && s !== "down" ? [{ type: "text", label: "staged: " + s }] : [];
        }
        case "calendar": return [{ type: "text", label: Menu.calState() }];
        case "display": return [{ type: "text", label: Menu.displayLabel(lv.name) }];
        case "calc": return [{ type: "text", label: "name = expr stores a variable, _ is the last result" }];
        case "music": {
            const cur = Music.current;
            const line = cur ? "now playing " + Menu.name(cur.title) + (cur.artist ? " by " + Menu.name(cur.artist) : "")
                : !Music.ready || Music.auth ? "type to search YouTube Music" : "not signed in to YouTube Music, so no personal mixes";
            return [{ type: "text", label: line }].concat(root.playerControls());
        }
        case "device": {
            const d = Bluetooth.devices.values.find(x => x.address === lv.addr);
            return d ? [{ type: "check", key: "conn", label: "connected", on: d.connected }, { type: "check", key: "trust", label: "trusted", on: d.trusted }] : [];
        }
        }
        return [];
    }

    function emptyText(lv) {
        if (lv.key === "notes" || lv.key === "topics")
            return "type a name to start a new one";
        if (lv.key === "calc")
            return "type an expression";
        return "";
    }

    readonly property string clipDir: (Quickshell.env("XDG_CACHE_HOME") || root.home + "/.cache") + "/palette/clip"

    function clipRow(c) {
        const m = /^\[\[ binary data (.+) (\w+) (\d+)x(\d+) \]\]$/.exec(c.text);
        if (!m)
            return { key: c.id, label: c.text };
        return { key: c.id, label: `image ${m[3]}×${m[4]}`, right: `${m[2]} - ${m[1]}`, thumb: root.clipReady.includes(c.id) ? root.clipDir + "/" + c.id : "" };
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
            p.canGoPrevious && ["previous", "previous"],
            p.canTogglePlaying && ["toggle", p.isPlaying ? "pause" : "play"],
            p.canGoNext && ["next", "next"],
            p.shuffleSupported && ["shuffle", "shuffle", p.shuffle],
            p.loopSupported && ["loop", loop ? "loop " + loop : "loop", !!loop],
            p.canSeek && p.length > 0 && ["seek", "seek"],
            ["players", "players"]
        ].filter(c => c).map(c => ({ type: "btn", key: c[0], label: c[1], on: !!c[2] }));
    }

    function musicRows() {
        if (!Music.ready)
            return root.info(Music.down ? "The music player is not running." : "Connecting to the music player.");
        const rows = [];
        if (!Music.auth)
            rows.push({ key: ":login", label: "sign in to YouTube Music" });
        const cur = Music.current;
        if (cur)
            rows.push({ key: ":queue", label: "queue", right: Math.max(0, Music.queue.length - Music.pos - 1) + " up next", menu: "musicqueue", title: "queue", section: "playing" },
                { key: ":radio", label: "start a radio from " + Menu.name(cur.title) });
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
            rows.push(...root.info(Music.loading ? "Loading your home feed." : "Type to search YouTube Music."));
        return rows;
    }

    function deadlineRows() {
        return root.deadlines.map(d => ({ key: d.file, lead: d.when, label: Menu.line(d.title), right: d.course, late: d.state === "overdue",
            detail: d.state === "unparsed" ? "(due not understood)" : "",
            menu: "deadline", title: Menu.name(d.title), args: { file: d.file } }));
    }

    function dueTime(when) {
        const m = /^\w+\s+(\d+)\s+(\w+)\s+(\d+):(\d+)$/.exec(String(when).trim());
        if (!m)
            return 0;
        const month = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"].indexOf(m[2]);
        if (month < 0)
            return 0;
        const now = new Date();
        const d = new Date(now.getFullYear(), month, parseInt(m[1]), parseInt(m[3]), parseInt(m[4]));
        if (d.getTime() < now.getTime() - 180 * 86400000)
            d.setFullYear(d.getFullYear() + 1);
        return d.getTime();
    }

    function loadDeadlines() {
        dlProc.running = true;
    }

    function calRows() {
        const now = Date.now();
        const day = d => Qt.formatDateTime(d, "ddd") + " " + String(d.getDate()).padStart(2) + " " + Qt.formatDateTime(d, "MMM");
        return Agenda.events
            .filter(e => new Date(e.end).getTime() > now)
            .sort((a, b) => new Date(a.start).getTime() - new Date(b.start).getTime())
            .map(e => ({ key: e.id, lead: day(new Date(e.start)) + "  " + (!e.allDay && e.start === e.end ? Agenda.hhmm(e.start) : Agenda.span(e)), label: Menu.line(e.title), right: e.location && !e.title.includes(e.location) ? Menu.line(e.location) : "",
                menu: "event", title: Menu.name(e.title), args: { id: e.id } }));
    }

    function windowRows() {
        return Hyprland.toplevels.values
            .map(t => t.lastIpcObject)
            .filter(o => o?.address && (o.workspace?.id ?? 0) > 0)
            .sort((a, b) => (a.focusHistoryID === 0) - (b.focusHistoryID === 0) || (a.focusHistoryID < 0) - (b.focusHistoryID < 0) || a.focusHistoryID - b.focusHistoryID)
            .map(o => {
                const cls = Menu.short(o.class || "?");
                const title = cls === "qutebrowser" ? (o.title ?? "").replace(/ - qutebrowser$/, "") : (o.title ?? "");
                const icon = DesktopEntries.heuristicLookup(o.class ?? "")?.icon || (o.class ?? "").toLowerCase();
                return { key: o.address, label: Menu.line(title), right: cls + " - " + o.workspace.name, icon: icon ? Quickshell.iconPath(icon, true) : "" };
            });
    }

    function timerRows() {
        if (!Countdown.active)
            return [{ key: "pomodoro", label: "pomodoro" }].concat(["1m", "5m", "10m", "15m", "25m", "45m"].map(s => ({ key: "start:" + root.dur(s), label: s })));
        return [{ key: "toggle", label: Countdown.paused ? "resume" : "pause" }, { key: "add:60", label: "+1m" }, { key: "add:300", label: "+5m" }, { key: "stop", label: "stop" }];
    }

    function audioRows() {
        const level = (key, label, n, section) => ({ key: key, label: label, cat: "", section: section, menu: "audiolevel", title: label, args: { node: key }, adjust: true,
            hint: "[Left/Right] 5% steps", meter: n?.audio?.volume ?? 0, muted: !!n?.audio?.muted,
            right: n?.audio?.muted ? "muted" : Math.round((n?.audio?.volume ?? 0) * 100) + "%" });
        const devs = Menu.audioNodes.filter(n => !n.isStream);
        const device = (list, current, section) => {
            const names = root.shortNames(list.map(n => Menu.nodeName(n)));
            return list.map((n, i) => ({ key: "dev:" + n.id, label: names[i], cat: "", box: "radio", on: current === n }))
                .sort((a, b) => a.label.localeCompare(b.label, undefined, { numeric: true }))
                .map((r, i) => i === 0 ? Object.assign(r, { section: section }) : r);
        };
        const streams = Menu.audioNodes.filter(n => n.isStream && n.isSink);
        const external = Hyprland.monitors.values.some(m => !m.name.startsWith("eDP"));
        return [level("volume", "volume", Audio.sink, "levels"), level("mic", "microphone", Audio.micNode)]
            .concat(device(devs.filter(n => n.isSink && (external || n === Pipewire.defaultAudioSink || !/HDMI|DisplayPort/.test(n.description ?? ""))), Pipewire.defaultAudioSink, "outputs"))
            .concat(device(devs.filter(n => !n.isSink), Pipewire.defaultAudioSource, "inputs"))
            .concat(streams.map((n, i) => level("stream:" + n.id, Menu.line(Apps.nameFor(n)), n, i === 0 ? "apps" : undefined)));
    }

    function shortNames(names) {
        const words = names.map(n => n.split(" "));
        const head = w => w.slice(0, 3).join(" ");
        return words.map(w => {
            const group = words.filter(o => head(o) === head(w));
            if (group.length < 2 || w.length < 4)
                return w.join(" ");
            let k = 0;
            while (group.every(o => k < o.length - 1 && o[k] === w[k]))
                k++;
            return k >= 3 ? w.slice(k).join(" ") : w.join(" ");
        });
    }


    function displayRows(name) {
        return root.parse(Menu.displayActions(name)).map(r => r.sub
            ? Object.assign(r, { menu: "displayopt", title: name + " " + r.label, args: { name: name, opt: r.key } })
            : Object.assign(r, { name: name }));
    }

    function sendRows() {
        const state = Menu.sendState();
        if (state === "down")
            return root.info("The LocalSend daemon is not running.");
        const list = [];
        if (state)
            list.push({ key: "to", label: "send to a device", menu: "peers", title: "device" });
        list.push({ key: "file", label: "add a file", menu: "browse", title: "~", args: { dir: root.home, purpose: "send" } },
            { key: "clipboard", label: "add the clipboard" }, { key: "shelf", label: "add the shelf" },
            { key: "text", label: "write a message", menu: "input", title: "message", args: { target: "send" } });
        if (state)
            list.push({ key: "clear", label: "clear everything" });
        list.push({ key: "trusted", label: "trusted devices", menu: "trusted", title: "trusted devices" });
        return list;
    }

    function trustedRows() {
        const seen = LocalSend.peers.map(p => ({ key: p.fingerprint, label: Menu.line(p.alias), right: p.deviceModel || p.deviceType || "device" }));
        const gone = LocalSend.targets.filter(d => !d.visible).map(d => ({ key: d.fingerprint, label: Menu.line(d.alias), right: "not visible" }));
        return seen.concat(gone).map(r => Object.assign(r, { box: "check", on: LocalSend.isTrusted(r.key) }))
            .concat([{ key: ":rescan", label: "rescan" }]);
    }

    function browseRows(lv) {
        const entries = root.dirs[lv.dir];
        if (!entries)
            return root.info("Reading the folder.");
        const up = lv.dir === "/" ? [] : [{ key: "..", label: "../", menu: "browse", title: root.tilde(root.parent(lv.dir)), args: { dir: root.parent(lv.dir), purpose: lv.purpose } }];
        return up.concat(entries.map(e => e.dir
            ? { key: e.name, label: e.name + "/", menu: "browse", title: root.tilde(lv.dir + "/" + e.name), args: { dir: (lv.dir === "/" ? "" : lv.dir) + "/" + e.name, purpose: lv.purpose } }
            : { key: e.name, label: e.name, thumb: root.isImage(e.name) ? lv.dir + "/" + e.name : "" }));
    }

    function shelfRows() {
        const list = Shelf.items.map(i => ({
            key: i.path,
            label: Shelf.name(i.path) + (i.state === "dir" ? "/" : ""),
            detail: "(" + Shelf.dir(i.path).replace(root.home, "~") + ")" + (i.state === "missing" ? " [missing]" : ""),
            thumb: Shelf.isImage(i) ? i.path : "",
            menu: "shelfitem", title: Menu.name(Shelf.name(i.path)), args: { path: i.path }
        }));
        list.push({ key: ":add", label: "add a file", menu: "browse", title: "~", args: { dir: root.home, purpose: "shelf" } });
        if (Shelf.items.length)
            list.push({ key: ":clear", label: "clear the shelf" });
        return list;
    }

    function parent(dir) {
        const p = dir.replace(/\/[^/]*$/, "");
        return p || "/";
    }

    function tilde(dir) {
        return dir.startsWith(root.home) ? "~" + dir.slice(root.home.length) : dir;
    }

    function isImage(name) {
        return root.imageExts.indexOf(name.split(".").pop().toLowerCase()) >= 0;
    }

    function enter(lv) {
        switch (lv.key) {
        case "clip":
        case "clipdel":
            clipProc.running = true;
            break;
        case "repos":
            reposProc.running = true;
            break;
        case "net":
            Net.readDns();
            break;
        case "browse":
            root.list(lv.dir);
            break;
        case "notes":
            booksProc.running = true;
            break;
        case "topics":
            topicsProc.book = lv.book;
            topicsProc.running = true;
            break;
        case "saved":
            savedProc.running = true;
            break;
        case "deadlines":
        case "dltimeline":
            dlProc.running = true;
            break;
        case "wifiqr":
            Net.makeQr();
            break;
        case "dlcourse":
            coursesProc.running = true;
            break;
        case "music":
            Music.refresh();
            break;
        case "musicqueue":
            PaletteState.selKey = "q:" + Music.pos;
            PaletteState.sel = Math.max(0, Music.pos);
            break;
        case "traymenu":
            if (lv.sub !== undefined)
                Menu.traySub(lv.sub);
            break;
        case "displays":
            Hyprland.refreshMonitors();
            settle.restart();
            break;
        }
    }

    function leave(lv) {
        if (lv.key === "wifiqr")
            Net.clearQr();
        else if (lv.key === "traymenu")
            Menu.trayBack();
        else if (lv.key === "tray")
            Menu.trayClose();
        else if (lv.key === "music")
            Music.search("");
    }

    function headAct(lv, c) {
        if (lv.key === "music") {
            if (c.key === "seek" || c.key === "players")
                return PaletteState.push({ key: c.key, title: c.key });
            return Menu.mediaAct(c.key);
        }
        if (lv.key !== "device")
            return;
        const d = Bluetooth.devices.values.find(x => x.address === lv.addr);
        if (c.key === "conn")
            Menu.btAct(lv.addr, d?.connected ? "disconnect" : "connect");
        else if (c.key === "trust")
            Menu.btAct(lv.addr, "trust");
    }

    function adjust(lv, it, d) {
        if (lv.key !== "audio" || !it.adjust)
            return false;
        const n = Menu.audioNode(it.key);
        if (n?.audio)
            Menu.audioLevel(it.key, Math.round(n.audio.volume * 100) + d * 5);
        return true;
    }

    function run(lv, it, fresh) {
        const S = PaletteState, k = it.key;
        switch (lv.key) {
        case "windows":
            S.close();
            return Menu.focus(k);
        case "clip":
            if (k === "wipe") {
                Quickshell.execDetached(["cliphist", "wipe"]);
                return S.close();
            }
            S.close();
            return Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | cliphist decode | wl-copy', "sh", k]);
        case "clipdel":
            Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$1" | cliphist delete', "sh", k]);
            root.clip = root.clip.filter(c => c.id !== k);
            return;
        case "timer":
            if (k === "pomodoro")
                Countdown.start(Countdown.focusSecs, "focus");
            else if (k === "toggle")
                Countdown.toggle();
            else if (k === "stop")
                Countdown.stop();
            else if (k.startsWith("start:"))
                Countdown.start(parseInt(k.slice(6)), "timer");
            else if (k.startsWith("add:"))
                Countdown.extend(parseInt(k.slice(4)));
            return S.close();
        case "audio":
            return Menu.audioDefault(k);
        case "audiolevel":
            if (k === "mute")
                return Menu.audioMute(lv.node);
            return Menu.audioLevel(lv.node, parseInt(k.slice(4)));
        case "repos":
            S.close();
            return Menu.spawn(["kitty", "--directory", k, "-e", "nvim", "."]);
        case "displays":
        case "display":
            return root.applyDisplay(it.name ?? lv.name, k, "");
        case "displayopt":
            root.applyDisplay(lv.name, lv.opt, k);
            return S.back();
        case "displaymode":
            Menu.displayMode(k);
            root.busy("Displays", "applying");
            settle.restart();
            return S.back();
        case "net":
            return Menu.netAct(k);
        case "seek": {
            const s = k.replace(/\s/g, "");
            const spec = s === "start" ? "0" : s.startsWith("-") ? "back:" + s.replace(/\D/g, "") : s.startsWith("+") ? "ahead:" + s.replace(/\D/g, "") : s;
            return Menu.mediaSeek(spec);
        }
        case "players":
            Menu.pin(k);
            return S.back();
        case "record":
            S.close();
            return Quickshell.execDetached(["system-manager", "rec", k]);
        case "send":
            if (k === "clipboard")
                return Menu.sendPaste();
            if (k === "shelf")
                return Menu.sendShelf();
            if (k === "clear")
                return Menu.sendClear();
            return;
        case "peers":
            if (k === ":rescan")
                return Menu.sendScan();
            S.close();
            return Menu.sendTo(k);
        case "trusted":
            if (k === ":rescan")
                return Menu.sendScan();
            return LocalSend.toggleTrust(k);
        case "browse": {
            const path = (lv.dir === "/" ? "" : lv.dir) + "/" + k;
            if (lv.purpose === "send") {
                Menu.sendStage(path);
                return S.popTo("send");
            }
            Shelf.add([path]);
            return S.popTo("shelf");
        }
        case "shelf":
            if (k === ":clear")
                Shelf.clear();
            return;
        case "shelfitem": {
            const path = lv.path;
            if (k === "remove") {
                Shelf.remove(path);
                return S.back();
            }
            if (k === "send") {
                Menu.sendStage(path);
                return S.push({ key: "send", title: "send" });
            }
            S.close();
            if (k === "open")
                return Shelf.open(path);
            if (k === "reveal") {
                const i = Shelf.items.find(x => x.path === path);
                return i ? Shelf.reveal(i) : null;
            }
            return k === "copy" ? Shelf.copyFile(path) : Shelf.copyPath(path);
        }
        case "calendar":
            if (k === "sync") {
                Menu.calSync();
                root.busy("Calendar", "syncing");
                idle.restart();
            }
            return;
        case "event":
            if (k === "delete") {
                Menu.calAct(lv.id, "delete");
                return S.back();
            }
            S.close();
            return Menu.calAct(lv.id, k);
        case "deadline":
            if (k === "done") {
                Quickshell.execDetached(["system-manager", "cal", "done", lv.file]);
                root.deadlines = root.deadlines.filter(d => d.file !== lv.file);
                return S.back();
            }
            S.close();
            return Quickshell.execDetached(["system-manager", "deadline", "open", lv.file]);
        case "topics":
            S.close();
            return Quickshell.execDetached(["system-manager", "note", lv.book, k.startsWith("new:") ? k.slice(4) : k]);
        case "weather":
            return Menu.weatherAct(k);
        case "places":
            S.close();
            return Menu.weatherPick(parseInt(k));
        case "tray":
            if (Menu.trayOpen(k) === "menu")
                return S.push({ key: "traymenu", title: it.label });
            return S.close();
        case "traymenu":
            S.close();
            if (k === "activate")
                return Menu.trayActivate(Menu.trayId);
            return Menu.trayTrigger(parseInt(k));
        case "music":
            if (k === ":radio") {
                Music.radio();
                return S.close();
            }
            if (k === ":login") {
                Quickshell.execDetached(["system-manager", "ytm-login"]);
                return S.close();
            }
            if (!it.item)
                return;
            if (fresh)
                return Music.playNext(it.item);
            Music.play(it.item);
            return S.close();
        case "musicqueue":
            Music.jump(parseInt(k.slice(2)));
            return S.close();
        case "calc":
            if (k === "eval")
                return root.keep(S.query.trim());
            S.close();
            return Quickshell.execDetached(["wl-copy", root.calcLog[parseInt(k.slice(4))]?.result ?? ""]);
        case "saved":
            Quickshell.execDetached(["nmcli", "connection", "delete", "id", k]);
            root.saved = root.saved.filter(n => n !== k);
            return;
        case "device":
            if (k === "forget") {
                Menu.btAct(lv.addr, "forget");
                return S.back();
            }
            return Menu.btAct(lv.addr, k);
        }
    }

    function submit(lv, text) {
        const S = PaletteState, t = text.trim();
        if (!t)
            return;
        if (lv.target === "send") {
            Menu.sendCompose(t);
            return S.back();
        }
        if (lv.target === "cal") {
            Menu.calAdd(t);
            return S.close();
        }
        if (lv.target === "dltitle")
            return S.push({ key: "input", title: "due (20/10/2026 23:59, 20/10 23:59, fri 23:59)", target: "dldue", course: lv.course, name: t });
        if (lv.target === "dldue") {
            dueProc.lv = lv;
            dueProc.text = t;
            dueProc.running = true;
            return;
        }
        if (lv.target === "weather") {
            Weather.search(t);
            S.back();
            return S.push({ key: "places", title: "place", q: t });
        }
    }

    function busy(label, sub) {
        BareState.showOsd("busy", { label: label, sub: sub });
    }

    function applyDisplay(name, key, value) {
        if (Menu.displaySet(name, key, value).startsWith("refused"))
            return BareState.showOsd("msg", { label: "Displays", sub: name + " is the last screen on, it stays enabled", color: Theme.warning });
        root.busy("Displays", "applying");
        settle.restart();
    }

    Timer {
        id: settle
        interval: 1000
        onTriggered: {
            Hyprland.refreshMonitors();
            idle.restart();
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: PaletteState.open && PaletteState.level.key === "music"
        onTriggered: BareState.mediaPlayer?.positionChanged()
    }

    Timer {
        id: idle
        interval: 400
        onTriggered: {
            root.rev++;
            if (BareState.osdKind === "busy")
                BareState.close();
        }
    }

    function list(dir) {
        const p = dirProc.createObject(root, { dir: dir });
        p.running = true;
    }

    Component {
        id: dirProc
        Process {
            id: proc
            property string dir
            command: ["sh", "-c", 'cd "$1" 2>/dev/null || exit 0; find -L . -mindepth 1 -maxdepth 1 -not -name ".*" -type d -printf "d\\t%f\\n" 2>/dev/null | sort; '
                + 'find -L . -mindepth 1 -maxdepth 1 -not -name ".*" -type f -printf "f\\t%f\\n" 2>/dev/null | sort', "sh", proc.dir]
            stdout: StdioCollector {
                onStreamFinished: {
                    const next = Object.assign({}, root.dirs);
                    next[proc.dir] = text.split("\n").filter(l => l).map(l => ({ dir: l[0] === "d", name: l.slice(2) }));
                    root.dirs = next;
                    proc.destroy();
                }
            }
        }
    }

    function keep(text) {
        if (!text || calcKeep.running)
            return;
        let expr = text.replace(/\b_\b/g, "ans");
        let name = "";
        const m = /^\s*([A-Za-z][A-Za-z0-9_]*)\s*:?=\s*([^=].*)$/.exec(expr);
        if (m) {
            name = m[1];
            expr = m[2];
        }
        calcKeep.text = text;
        calcKeep.name = name;
        calcKeep.command = root.qalc(expr);
        calcKeep.running = true;
    }

    function qalc(expr) {
        const lines = root.calcVars.concat(root.calcLast ? ["ans := " + root.calcLast] : [], [expr]);
        return ["sh", "-c", 'printf "%s\\n" "$@" | qalc -t -f - 2>/dev/null | sed "/^$/d" | tail -n 1', "sh"].concat(lines);
    }

    function live(text) {
        const t = text.trim();
        if (!t)
            return;
        const m = /^\s*([A-Za-z][A-Za-z0-9_]*)\s*:?=\s*([^=].*)$/.exec(t.replace(/\b_\b/g, "ans"));
        const cmd = root.qalc(m ? m[2] : t.replace(/\b_\b/g, "ans"));
        calcPeek.running = false;
        calcPeek.command = ["sh", "-c", 'printf "%s\\n" "$1"; shift; exec "$@"', "sh", t].concat(cmd);
        calcPeek.running = true;
    }

    Process {
        id: calcPeek
        stdout: StdioCollector {
            onStreamFinished: {
                const nl = text.indexOf("\n");
                if (nl < 0)
                    return;
                root.calcLive = text.slice(nl + 1).trim();
                root.calcLiveFor = text.slice(0, nl);
            }
        }
    }

    Process {
        id: calcKeep
        property string text
        property string name
        stdout: StdioCollector {
            onStreamFinished: {
                const result = text.trim();
                if (result) {
                    root.calcLast = result;
                    if (calcKeep.name)
                        root.calcVars = root.calcVars.concat([calcKeep.name + " := " + result]);
                }
                root.calcLog = [{ text: (calcKeep.name || calcKeep.text) + " = " + (result || "?"), result: result }].concat(root.calcLog);
                PaletteState.query = "";
            }
        }
    }

    Process {
        id: clipProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.clip = text.split("\n").filter(l => l.indexOf("\t") > 0).slice(0, 300)
                    .map(l => ({ id: l.slice(0, l.indexOf("\t")), text: l.slice(l.indexOf("\t") + 1) }));
                root.clipLoaded = true;
                clipThumbs.command = ["sh", "-c", 'mkdir -p "$1"; d=$1; shift; '
                    + 'for f in "$d"/*; do [ -e "$f" ] || continue; case " $* " in *" ${f##*/} "*) ;; *) rm -f -- "$f" ;; esac; done; '
                    + 'for id; do [ -s "$d/$id" ] || { cliphist decode "$id" >"$d/.$id" 2>/dev/null && mv -f "$d/.$id" "$d/$id"; } && echo "$id"; done', "sh", root.clipDir]
                    .concat(root.clip.filter(c => c.text.startsWith("[[ binary data ")).map(c => c.id));
                clipThumbs.running = true;
            }
        }
    }

    Process {
        id: clipThumbs
        stdout: StdioCollector {
            onStreamFinished: root.clipReady = text.split("\n").filter(l => l)
        }
    }

    Process {
        id: reposProc
        command: ["sh", "-c", 'find -L "$HOME/repos" -maxdepth 1 -mindepth 1 -type d 2>/dev/null | sort']
        stdout: StdioCollector {
            onStreamFinished: root.repos = text.split("\n").filter(l => l)
        }
    }

    Process {
        id: dlProc
        command: ["system-manager", "deadline", "list"]
        stdout: StdioCollector {
            onStreamFinished: root.deadlines = text.split("\n").filter(l => l).map(l => {
                const f = l.split("\t");
                return { file: f[0], when: f[1], course: f[2], title: f[3], state: f[4] ?? "" };
            })
        }
    }

    Process {
        id: coursesProc
        command: ["system-manager", "deadline", "courses"]
        stdout: StdioCollector {
            onStreamFinished: root.courses = text.split("\n").filter(l => l)
        }
    }

    Process {
        id: dueProc
        property var lv: null
        property string text: ""
        command: ["system-manager", "deadline", "due", text]
        onExited: code => {
            const S = PaletteState, lv = dueProc.lv;
            if (code === 0) {
                S.close();
                return Quickshell.execDetached(["system-manager", "deadline", "add", lv.course, lv.name, dueProc.text]);
            }
            if (S.level === lv)
                S.stack = S.stack.slice(0, -1).concat([Object.assign({}, lv, { title: `due (${Menu.name(dueProc.text)} not understood)` })]);
        }
    }

    Process {
        id: savedProc
        command: ["sh", "-c", 'nmcli -t -f TYPE,NAME connection show 2>/dev/null | sed -n "s/^802-11-wireless://p" | sed "s/\\\\\\\\:/:/g" | sort -u']
        stdout: StdioCollector {
            onStreamFinished: root.saved = text.split("\n").filter(l => l)
        }
    }

    Process {
        id: booksProc
        command: ["system-manager", "note", "--books"]
        stdout: StdioCollector {
            onStreamFinished: root.books = text.split("\n").filter(l => l)
        }
    }

    Process {
        id: topicsProc
        property string book
        command: ["system-manager", "note", "--topics", topicsProc.book]
        stdout: StdioCollector {
            onStreamFinished: {
                const next = Object.assign({}, root.topics);
                next[topicsProc.book] = text.split("\n").filter(l => l);
                root.topics = next;
            }
        }
    }
}
