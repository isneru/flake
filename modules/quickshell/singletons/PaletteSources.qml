pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "root:/singletons"
import "root:/menus" as M

Singleton {
    id: root

    property int rev: 0
    property var dirs: ({})
    property var calcLog: []
    property var deadlines: []
    property var courses: []
    property var calcVars: []
    property string calcLast: ""
    property string calcLive: ""
    property string calcLiveFor: ""

    readonly property string home: Quickshell.env("HOME")
    readonly property var levels: ["audio", "audiolevel", "displays", "display", "displayopt", "displaymode",
        "seek", "players", "send", "peers", "trusted", "browse", "input", "shelf", "shelfitem",
        "calc", "device", "deadlines", "deadline", "dlcourse", "dltimeline", "monitor", "music", "musicqueue"]
    readonly property var imageExts: ["png", "jpg", "jpeg", "gif", "webp", "bmp", "avif"]

    readonly property var groups: [weatherMenu, trayMenu, netMenu, calendarMenu, recordMenu, reposMenu, timerMenu, clipboardMenu, notesMenu, savedNetworksMenu, windowsMenu]

    M.WeatherMenu {
        id: weatherMenu
    }
    M.TrayMenu {
        id: trayMenu
    }
    M.NetMenu {
        id: netMenu
    }
    M.CalendarMenu {
        id: calendarMenu
    }
    M.RecordMenu {
        id: recordMenu
    }
    M.ReposMenu {
        id: reposMenu
    }
    M.TimerMenu {
        id: timerMenu
    }
    M.ClipboardMenu {
        id: clipboardMenu
    }
    M.NotesMenu {
        id: notesMenu
    }
    M.SavedNetworksMenu {
        id: savedNetworksMenu
    }
    M.WindowsMenu {
        id: windowsMenu
    }

    function of(key) {
        return root.groups.find(g => g.levels.includes(key)) ?? null;
    }

    function handles(key) {
        return root.levels.indexOf(key) >= 0 || root.of(key) !== null;
    }

    function info(label) {
        return [{ key: "info", label: label, info: true }];
    }

    function rows(lv) {
        root.rev;
        const g = root.of(lv.key);
        if (g)
            return g.rows(lv);
        switch (lv.key) {
        case "audio": return root.audioRows();
        case "audiolevel": {
            const n = Menu.audioNode(lv.node);
            return [{ key: "mute", label: "muted", box: "check", on: !!n?.audio?.muted }]
                .concat([100, 75, 50, 25].map(v => ({ key: "lvl:" + v, label: v + "%", box: "radio", on: Math.round((n?.audio?.volume ?? 0) * 100) === v })));
        }
        case "displays": {
            const all = Menu.displays();
            if (all.length === 1)
                return root.displayRows(all[0].key);
            return all.map(r => r.key === "mode" ? Object.assign(r, { menu: "displaymode", title: "displays mode" })
                : Object.assign(r, { menu: "display", title: r.key, args: { name: r.key } }));
        }
        case "display": return root.displayRows(lv.name);
        case "displayopt": return Menu.displayOptions(lv.name, lv.opt).map(r => Object.assign(r, { box: "radio" }));
        case "displaymode": return Menu.displayModes().map(r => Object.assign(r, { box: "radio" }));
        case "monitor": return [];
        case "seek": return ["-10s", "+10s", "-30s", "+30s", "start"].map(s => ({ key: s, label: s }));
        case "players": return BareState.mediaPlayers.map(p => ({ key: p.desktopEntry || p.identity, label: Menu.line(p.trackTitle || p.identity),
                right: Menu.short(p.identity) + (p.isPlaying ? " ▸" : "") }));
        case "send": return root.sendRows();
        case "peers": return LocalSend.peers.map(p => ({ key: p.fingerprint, label: Menu.line(p.alias), right: p.deviceModel || p.deviceType || "device" }))
            .concat([{ key: ":rescan", label: "rescan" }]);
        case "trusted": return root.trustedRows();
        case "browse": return root.browseRows(lv);
        case "input": return [];
        case "shelf": return root.shelfRows();
        case "shelfitem": return [["open", "open"], ["reveal", "reveal"], ["copy", "copy the file"], ["copyPath", "copy the path"], ["send", "send"], ["remove", "remove"]]
            .map(r => ({ key: r[0], label: r[1] }));
        case "deadlines": return [{ key: "new", label: "add a deadline", menu: "dlcourse", title: "course" }, { key: "timeline", label: "see the timeline", menu: "dltimeline", title: "timeline" }]
            .concat(root.deadlineRows());
        case "dltimeline": return root.deadlineRows();
        case "deadline": return [{ key: "open", label: "open" }, { key: "done", label: "mark done" }];
        case "dlcourse": return root.courses.map(c => ({ key: c, label: c, menu: "input", title: c.toUpperCase() + " deadline title", args: { target: "dltitle", course: c } }));
        case "calc": return root.calcLog.map((c, i) => ({ key: "log:" + i, label: c.text }));
        case "music": return root.musicRows();
        case "musicqueue": return Music.queue.map((t, i) => ({ key: "q:" + i, label: Menu.line(t.title), right: Menu.line(t.artist) + (i === Music.pos ? " ▸" : ""), icon: t.thumb }));
        case "device": return Menu.btActions(lv.addr)
            .filter(r => r.key.startsWith("noise-") || r.key === "forget")
            .map(r => r.key === "forget" ? Object.assign(r, { ask: true }) : Object.assign(r, { box: "radio" }));
        }
        return [];
    }

    function typed(lv, q) {
        const text = q.trim();
        if (!text)
            return [];
        const g = root.of(lv.key);
        if (g)
            return g.typed ? g.typed(lv, q) : [];
        switch (lv.key) {
        case "audiolevel":
            return /^\d+%?$/.test(text) ? [{ key: "lvl:" + parseInt(text), label: "set to " + parseInt(text) + "%" }] : [];
        case "seek":
            return [{ key: text, label: "seek to " + text }];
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
        const g = root.of(lv.key);
        if (g)
            return g.header ? g.header(lv) : [];
        switch (lv.key) {
        case "audiolevel": return [{ type: "text", label: Menu.level(Menu.audioNode(lv.node)) }];
        case "seek": return [{ type: "text", label: "or type a position (1:30, 50%, -5s)" }];
        case "send": {
            const s = Menu.sendState();
            return s && s !== "down" ? [{ type: "text", label: "staged: " + s }] : [];
        }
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
        const g = root.of(lv.key);
        if (g)
            return g.emptyText ? g.emptyText(lv) : "";
        if (lv.key === "calc")
            return "type an expression";
        return "";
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
        return Menu.displayActions(name).map(r => r.sub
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
        const g = root.of(lv.key);
        if (g) {
            if (g.enter)
                g.enter(lv);
            return;
        }
        switch (lv.key) {
        case "browse":
            root.list(lv.dir);
            break;
        case "deadlines":
        case "dltimeline":
            dlProc.running = true;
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
        case "displays":
            Hyprland.refreshMonitors();
            settle.restart();
            break;
        }
    }

    function leave(lv) {
        const g = root.of(lv.key);
        if (g) {
            if (g.leave)
                g.leave(lv);
            return;
        }
        if (lv.key === "music")
            Music.search("");
    }

    function headAct(lv, c) {
        const g = root.of(lv.key);
        if (g) {
            if (g.headAct)
                g.headAct(lv, c);
            return;
        }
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
        const g = root.of(lv.key);
        if (g)
            return g.adjust ? g.adjust(lv, it, d) : false;
        if (lv.key !== "audio" || !it.adjust)
            return false;
        const n = Menu.audioNode(it.key);
        if (n?.audio)
            Menu.audioLevel(it.key, Math.round(n.audio.volume * 100) + d * 5);
        return true;
    }

    function run(lv, it, fresh) {
        const S = PaletteState, k = it.key;
        const g = root.of(lv.key);
        if (g) {
            if (g.run)
                g.run(lv, it, fresh);
            return;
        }
        switch (lv.key) {
        case "audio":
            return Menu.audioDefault(k);
        case "audiolevel":
            if (k === "mute")
                return Menu.audioMute(lv.node);
            return Menu.audioLevel(lv.node, parseInt(k.slice(4)));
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
        case "seek": {
            const s = k.replace(/\s/g, "");
            const spec = s === "start" ? "0" : s.startsWith("-") ? "back:" + s.replace(/\D/g, "") : s.startsWith("+") ? "ahead:" + s.replace(/\D/g, "") : s;
            return Menu.mediaSeek(spec);
        }
        case "players":
            Menu.pin(k);
            return S.back();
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
        case "deadline":
            if (k === "done") {
                Quickshell.execDetached(["system-manager", "cal", "done", lv.file]);
                root.deadlines = root.deadlines.filter(d => d.file !== lv.file);
                return S.back();
            }
            S.close();
            return Quickshell.execDetached(["system-manager", "deadline", "open", lv.file]);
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
        const g = root.groups.find(x => (x.targets ?? []).includes(lv.target));
        if (g)
            return g.submit(lv, t);
        if (lv.target === "send") {
            Menu.sendCompose(t);
            return S.back();
        }
        if (lv.target === "dltitle")
            return S.push({ key: "input", title: "due (20/10/2026 23:59, 20/10 23:59, fri 23:59)", target: "dldue", course: lv.course, name: t });
        if (lv.target === "dldue") {
            dueProc.lv = lv;
            dueProc.text = t;
            dueProc.running = true;
            return;
        }
    }

    function busy(label, sub) {
        BareState.showOsd("busy", { label: label, sub: sub });
    }

    function settleSoon() {
        idle.restart();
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

}
