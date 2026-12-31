pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "root:/singletons"

Singleton {
    id: root

    readonly property bool canvas: Quickshell.env("XDG_CURRENT_DESKTOP") === "driftwm"
    readonly property var api: root.canvas ? drift : Hyprland

    property var last: null
    property var recent: []
    property var pinnedFrom: ({})
    property var stills: ({})
    property var games: ({})
    property real leftAt: 0
    property real jumpedAt: 0

    signal stepped
    readonly property var online: ["3241660", "4508340"]

    function focusWindow(addr) {
        if (root.canvas) {
            root.jumpedAt = Date.now();
            const at = root.last?.fullscreen.length ? root.last.windows.find(o => o.id === Number(addr))?.position : null;
            if (at)
                root.send({ Camera: at });
            root.send({ Focus: Number(addr) });
            if (root.games[addr]?.left) {
                root.games[addr].chase = true;
                chaser.restart();
            }
            return;
        }
        Hyprland.dispatch(`hl.dsp.focus{ window = "address:${addr}" }`);
    }

    function focusPid(pid) {
        if (!root.canvas)
            return Hyprland.dispatch(`hl.dsp.focus{ window = "pid:${pid}" }`);
        const w = root.all().find(o => o.pid === pid);
        if (w)
            root.focusWindow(w.id);
    }

    function togglePad() {
        if (!root.canvas)
            return Hyprland.dispatch(`hl.dsp.workspace.toggle_special("pad")`);
        const discord = root.all().find(o => o.app_id === "vesktop");
        if (!discord)
            return Menu.spawn(["vesktop"]);
        if (drift.activeToplevel?.address !== String(discord.id))
            return root.focusWindow(discord.id);
        const back = root.recent.find(id => id !== discord.id && root.all().some(o => o.id === id));
        if (back !== undefined)
            root.focusWindow(back);
    }

    function togglePin() {
        const id = Number(drift.activeToplevel?.address ?? -1);
        const s = root.last;
        if (!s || id < 0)
            return;
        if (s.pinned.some(o => o.id === id)) {
            root.send({ Pin: { window: id, value: false } });
            const from = root.pinnedFrom[id];
            const now = s.pinned.find(o => o.id === id).size;
            if (from) {
                root.send({ Resize: { window: id, to: from.size } });
                root.send({ Move: { window: id, to: [
                    Math.round(from.position[0] - from.size[0] / 2 + now[0] / 2),
                    Math.round(from.position[1] + from.size[1] / 2 - now[1] / 2)
                ] } });
            }
            return;
        }
        const w = s.windows.find(o => o.id === id);
        const out = s.outputs.find(o => o.active) ?? s.outputs[0];
        if (!w || !out)
            return;
        root.pinnedFrom = Object.assign({}, root.pinnedFrom, { [id]: { size: w.size, position: w.position } });
        const k = out.size[1] / 4 / w.size[1];
        const width = Math.max(200, Math.floor(w.size[0] * k)), height = Math.max(150, Math.floor(w.size[1] * k));
        root.send({ Zoom: 1 });
        root.send({ Resize: { window: id, to: [width, height] } });
        root.send({ Move: { window: id, to: [
            Math.round(out.camera[0] + out.size[0] / 2 - width + w.size[0] / 2 - 8),
            Math.round(out.camera[1] - out.size[1] / 2 + Mode.barHeight + height - w.size[1] / 2 + 8)
        ] } });
        pinTimer.target = id;
        pinTimer.restart();
    }

    Timer {
        id: pinTimer
        property int target: -1
        interval: 500
        onTriggered: root.send({ Pin: { window: target, value: true } });
    }

    function captureStills() {
        root.stills = {};
        for (const o of root.all())
            root.send({ Screenshot: { target: { Window: { window: o.id } }, scale: 0.5, path: root.stillPath(o.id) } });
    }

    function stillPath(id) {
        return `${Quickshell.env("XDG_RUNTIME_DIR")}/quickshell-still-${id}.png`;
    }

    function stillFor(w) {
        const o = root.all().find(o => o.app_id === w.appId && o.title === w.title);
        return o ? root.stillPath(o.id) : "";
    }

    function logout() {
        if (root.canvas)
            return root.send({ Action: "quit" });
        Hyprland.dispatch("hl.dsp.exit()");
    }

    function all() {
        const s = root.last;
        return s ? s.windows.concat(s.pinned ?? [], s.fullscreen ?? []).filter(o => !o.is_widget) : [];
    }

    function send(request) {
        if (!socket.connected)
            return;
        socket.write(JSON.stringify(request) + "\n");
        socket.flush();
    }

    QtObject {
        id: drift

        signal rawEvent(var event)

        property var toplevels: ({ values: [] })
        property var monitors: ({ values: [] })
        readonly property var workspaces: ({ values: [] })
        property var activeToplevel: null
        property var focusedMonitor: null

        function monitorFor(screen) {
            return drift.monitors.values.find(m => m.name === screen?.name) ?? null;
        }
        function refreshToplevels() {}
        function refreshMonitors() {
            randr.running = true;
        }
    }

    component Win: QtObject {
        id: win
        property string address
        property string appId
        property string title
        property int pid
        property int rank: -1
        readonly property bool activated: win.rank === 0
        readonly property var workspace: ({ id: 1, name: "" })
        readonly property var wayland: {
            const all = ToplevelManager.toplevels.values.filter(t => t.appId === win.appId);
            return (win.activated ? all.find(t => t.activated) : null) ?? all.find(t => t.title === win.title) ?? all[0] ?? { appId: win.appId, title: win.title };
        }
        readonly property var lastIpcObject: ({
                address: win.address,
                class: win.appId,
                title: win.title,
                pid: win.pid,
                focusHistoryID: win.rank,
                floating: true,
                grouped: [],
                workspace: win.workspace
            })
    }

    component Mon: QtObject {
        id: mon
        property string name
        property int width
        property int height
        property int x
        property int y
        property real scale: 1
        property var info: ({})
        property int visibleWindows: 0
        readonly property var activeWorkspace: ({ id: 1, name: "", toplevels: { values: Array(mon.visibleWindows).fill(null) } })
        readonly property var lastIpcObject: Object.assign({
                name: mon.name,
                x: mon.x,
                y: mon.y,
                width: mon.width,
                height: mon.height,
                scale: mon.scale,
                focused: drift.focusedMonitor === mon
            }, mon.info)
    }

    Component { id: winMaker; Win {} }
    Component { id: monMaker; Mon {} }

    function apply(s) {
        const before = root.last;
        root.last = s;
        const wins = root.all();
        root.applyFocus(s, wins);
        root.applyWindows(wins);
        root.applyMonitors(s, wins);
        root.applyGames(s, before);
        if (!before)
            return;
        const gone = before.layers.slice();
        for (const name of s.layers) {
            const i = gone.indexOf(name);
            if (i >= 0)
                gone.splice(i, 1);
        }
        for (const name of gone)
            drift.rawEvent({ name: "closelayer", data: name });
        if (before.caps_lock !== s.caps_lock)
            BareState.capsToggled();
    }

    function focusedIn(s) {
        const w = s.windows.find(o => o.is_focused);
        if (w)
            return w.id;
        const top = ToplevelManager.activeToplevel;
        const apart = (s.fullscreen ?? []).concat(s.pinned ?? []);
        return apart.find(o => top && o.app_id === top.appId && o.title === top.title)?.id;
    }

    function applyFocus(s, wins) {
        const id = root.focusedIn(s);
        const live = root.recent.filter(i => i !== id && wins.some(o => o.id === i));
        const next = id === undefined ? live : [id].concat(live);
        if (next.join() !== root.recent.join())
            root.recent = next;
    }

    Connections {
        target: root.canvas ? ToplevelManager : null
        function onActiveToplevelChanged() {
            if (!root.last)
                return;
            const wins = root.all();
            root.applyFocus(root.last, wins);
            root.applyWindows(wins);
        }
    }

    function applyGames(s, before) {
        const known = before ? before.windows.concat(before.fullscreen, before.pinned).map(o => o.id) : [];
        const zoomOf = t => t?.outputs.find(o => o.active)?.zoom ?? 1;
        const next = {};
        const zoom = zoomOf(s);
        const appOf = o => /^steam_app_(\d+)/.exec(o.app_id ?? "")?.[1];
        const playing = appOf(s.windows.find(o => o.is_focused) ?? {});
        for (const o of s.fullscreen ?? []) {
            const app = appOf(o);
            if (!app)
                continue;
            const was = root.games[o.id];
            if (was?.away) {
                root.setFrozen(app, false);
                root.setVeil(o.id, app, false);
            }
            next[o.id] = { app: app, away: false, full: true, windowed: false, focused: true, base: was?.full ? was.base : zoomOf(before) };
            const fresh = s.windows.find(w => known.length && !known.includes(w.id) && !/^(steam|kitty-phone$)/i.test(w.app_id ?? ""));
            if (fresh && !fresh.is_focused)
                root.focusWindow(fresh.id);
        }
        for (const o of s.windows) {
            const found = !before && appOf(o) ? { app: appOf(o), away: true, full: false, windowed: false, focused: false, base: zoom } : null;
            const was = root.games[o.id] ?? found;
            if (!was)
                continue;
            const focused = playing === was.app;
            const far = was.focused && zoom < was.base * 0.95;
            const toggled = was.full && Date.now() - root.leftAt < 1000;
            const covers = s.outputs.some(t => o.size[0] >= t.size[0] && o.size[1] >= t.size[1]);
            const left = focused && !toggled && covers && (was.full || was.left && !(was.far && !far));
            const away = !focused || far || left;
            const windowed = was.full ? toggled || focused && !covers : was.windowed && !was.away || was.left && !covers;
            next[o.id] = { app: was.app, away: away, full: false, windowed: windowed, focused: focused, left: left, far: far, base: focused && !was.focused ? zoom : was.base, chase: !away && o.is_focused && !windowed };
            if (away && (!before || !was.away)) {
                freezer.restart();
                root.setVeil(o.id, was.app, true);
            }
            if (!away && was.away) {
                root.setFrozen(was.app, false);
                root.setVeil(o.id, was.app, false);
            }
            if (next[o.id].chase && !was.chase)
                chaser.restart();
        }
        for (const id in root.games)
            if (!next[id] && root.games[id].away)
                root.setFrozen(root.games[id].app, false);
        root.games = next;
    }

    function toggleFullscreen() {
        root.leftAt = Date.now();
        root.send({ Action: "toggle-fullscreen" });
    }

    Process {
        running: root.canvas
        command: ["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1", "--object-path", "/org/freedesktop/login1"]
        stdout: SplitParser {
            onRead: line => {
                if (line.includes("'LidClosed': <true>"))
                    Quickshell.execDetached(["sh", "-c", "systemctl --user is-active --quiet caffeinate && quickshell ipc call lock lock"]);
            }
        }
    }

    Timer {
        id: chaser
        interval: 60
        onTriggered: {
            const id = Object.keys(root.games).find(id => root.games[id].chase);
            const win = drift.toplevels.values.find(w => w.address === id);
            if (win?.wayland)
                win.wayland.fullscreen = true;
        }
    }

    function setFrozen(app, on) {
        if (!on || !root.online.includes(app))
            Quickshell.execDetached(["system-manager", "game", on ? "freeze" : "thaw", app]);
    }

    function setVeil(id, app, on) {
        if (root.online.includes(app))
            return;
        const icons = [128, 96, 64, 48, 32].map(n => `${Quickshell.env("HOME")}/.local/share/icons/hicolor/${n}x${n}/apps/steam_icon_${app}.png`);
        const rgb = [Theme.bg.r, Theme.bg.g, Theme.bg.b].map(v => Math.round(v * 255));
        root.send({ Veil: on ? { window: Number(id), color: rgb.concat(166), icons: icons } : { window: Number(id) } });
    }

    Connections {
        target: root.canvas ? Theme : null
        function onBgChanged() {
            for (const id in root.games)
                if (root.games[id].away)
                    root.setVeil(id, root.games[id].app, true);
        }
    }

    Timer {
        id: freezer
        interval: 600
        onTriggered: {
            for (const id in root.games)
                if (root.games[id].away)
                    root.setFrozen(root.games[id].app, true);
        }
    }

    function applyWindows(wins) {
        const old = drift.toplevels.values;
        const next = wins.map(o => {
            const address = String(o.id);
            const w = old.find(t => t.address === address) ?? winMaker.createObject(root, { address: address });
            w.appId = o.app_id ?? "";
            w.title = o.title ?? "";
            w.pid = o.pid ?? 0;
            w.rank = root.recent.indexOf(o.id);
            return w;
        }).sort((a, b) => Number(a.address) - Number(b.address));
        const changed = next.length !== old.length || next.some((w, i) => w !== old[i]);
        const active = next.find(w => w.rank === 0) ?? null;
        if (drift.activeToplevel !== active)
            drift.activeToplevel = active;
        if (!changed)
            return;
        drift.toplevels = { values: next };
        for (const w of old)
            if (!next.includes(w))
                w.destroy(1000);
    }

    function applyMonitors(s, wins) {
        const old = drift.monitors.values;
        let fresh = false;
        const next = s.outputs.map(o => {
            let m = old.find(t => t.name === o.name);
            if (!m) {
                m = monMaker.createObject(root, { name: o.name });
                fresh = true;
                Quickshell.execDetached(["system-manager", "wallpaper", "output", o.name]);
            }
            const w = o.size[0] / o.zoom / 2, h = o.size[1] / o.zoom / 2;
            m.visibleWindows = (s.fullscreen ?? []).filter(f => f.output === o.name).length + (s.pinned ?? []).length + s.windows.filter(t => !t.is_widget
                    && Math.abs(t.position[0] - o.camera[0]) < w + t.size[0] / 2
                    && Math.abs(t.position[1] - o.camera[1]) < h + t.size[1] / 2).length;
            return m;
        });
        const active = next[s.outputs.findIndex(o => o.active)] ?? next[0] ?? null;
        if (drift.focusedMonitor !== active)
            drift.focusedMonitor = active;
        if (!fresh && next.length === old.length)
            return;
        drift.monitors = { values: next };
        for (const m of old)
            if (!next.includes(m))
                m.destroy(1000);
        randr.running = true;
    }

    Process {
        id: randr
        command: ["wlr-randr", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                const turns = ["normal", "90", "180", "270", "flipped", "flipped-90", "flipped-180", "flipped-270"];
                for (const o of JSON.parse(text || "[]")) {
                    const m = drift.monitors.values.find(t => t.name === o.name);
                    const mode = (o.modes ?? []).find(x => x.current);
                    if (!m || !mode)
                        continue;
                    m.width = mode.width;
                    m.height = mode.height;
                    m.x = o.position?.x ?? 0;
                    m.y = o.position?.y ?? 0;
                    m.scale = o.scale ?? 1;
                    m.info = {
                        description: o.description ?? "",
                        refreshRate: mode.refresh,
                        transform: Math.max(0, turns.indexOf(o.transform)),
                        availableModes: o.modes.map(x => `${x.width}x${x.height}@${x.refresh.toFixed(2)}Hz`)
                    };
                }
            }
        }
    }

    Connections {
        target: root.canvas ? Quickshell : null
        function onScreensChanged() {
            monitors.restart();
        }
    }

    Timer {
        id: monitors
        running: root.canvas
        interval: 300
        onTriggered: Quickshell.execDetached(["system-manager", "monitors"])
    }

    Socket {
        id: socket
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/driftwm/ipc-${Quickshell.env("WAYLAND_DISPLAY")}.sock`
        connected: root.canvas
        onConnectedChanged: {
            if (connected)
                root.send("Subscribe");
            else if (root.canvas)
                retry.restart();
        }
        parser: SplitParser {
            onRead: line => {
                const reply = JSON.parse(line);
                if (reply.State)
                    root.apply(reply.State);
                else if (reply.Step)
                    root.stepped();
                else if (reply.Ok?.Screenshot)
                    root.stills = Object.assign({}, root.stills, { [reply.Ok.Screenshot.path]: true });
                else if (reply.Err)
                    console.warn("driftwm:", reply.Err);
            }
        }
    }

    Timer {
        id: retry
        interval: 1000
        onTriggered: socket.connected = true
    }
}
