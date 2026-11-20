pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.UPower
import "root:/singletons"

Singleton {
    id: root

    property bool open: false
    property var stack: []
    property var trail: []
    property string query: ""
    property string scope: ""
    property string armed: ""
    property var scripts: []
    property int sel: 0
    property string selKey: ""
    property int head: -1
    property string screen: ""
    property double movedAt: 0
    property int moveDir: 0

    property var palettes: ({})
    property string pendingTheme: ""
    property var fonts: []
    property string fontOverride: ""
    property string fontDefault: ""
    property string pendingFont: ""
    property var walls: []
    property var hues: ({})
    property var vpns: []
    property bool caffeinate: false
    property bool recolor: true
    property string calc: ""
    property string calcFor: ""
    property var connecting: null

    readonly property string home: Quickshell.env("HOME")
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state") + "/quickshell"
    readonly property string wallDir: home + "/media/images/wallpapers"
    readonly property string recolorShader: "file://" + (Quickshell.env("XDG_DATA_HOME") || home + "/.local/share") + "/quickshell/recolor.frag.qsb"
    readonly property string plateDir: (Quickshell.env("XDG_DATA_HOME") || home + "/.local/share") + "/theme-engine/plates"
    readonly property string thumbDir: (Quickshell.env("XDG_CACHE_HOME") || home + "/.cache") + "/palette/wall"

    readonly property var level: stack.length ? stack[stack.length - 1] : ({ key: "root", title: "menu" })
    readonly property string q: query.trim().toLowerCase()
    readonly property bool grid: ["wall", "clip", "clipdel"].includes(level.key) && q === ""
    readonly property var levelGroup: PaletteSources.of(level.key)
    readonly property int cardWidth: levelGroup?.width?.[level.key] ?? ({ wall: 900, fans: 1120, audio: 1000, clip: 1000, clipdel: 1000, calendar: 900, music: 900, musicqueue: 900, displays: 900, dltimeline: 1000, power: 900, monitor: 1000, net: 900 })[level.key] ?? 760
    readonly property string visual: levelGroup?.visual?.[level.key] ?? ({ fans: "FanGraph", music: BareState.mediaPlayer && root.q === "" ? "MediaView" : "", displays: "DisplayView", dltimeline: "DeadlineView", power: "PowerView", night: "NightView", monitor: "MonitorView", net: "NetView", wifiqr: "QrView" })[level.key] ?? ""
    readonly property bool password: level.key === "password"

    readonly property var wifiDevice: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var adapter: Bluetooth.defaultAdapter

    readonly property var menus: [
        ["theme", "theme", ["colours", "colors", "scheme"]],
        ["font", "font", ["typeface", "nerd font", "mono"]],
        ["wall", "wallpaper", ["wall", "background", "bg"]],
        ["control", "control", ["toggles", "settings", "quick settings"]],
        ["power", "power", ["shutdown", "session", "battery"]],
        ["fans", "fans", ["fan", "noise", "loud", "silent", "cooling", "temperature"]],
        ["windows", "windows", ["switch", "focus", "alt tab"]],
        ["clip", "clipboard", ["paste", "history", "copy"]],
        ["timer", "timer", ["pomodoro", "countdown", "focus"]],
        ["audio", "audio", ["sound", "volume", "output", "mic"]],
        ["repos", "repositories", ["git", "code", "project"]],
        ["displays", "displays", ["monitor", "screen", "resolution"]],
        ["net", "network tools", ["dns", "ip", "firewall"]],
        ["music", "music", ["youtube music", "song", "radio", "mix", "listen", "spotify", "media", "player", "rmpc"]],
        ["record", "record the screen", ["rec", "capture", "video"]],
        ["send", "send with localsend", ["share", "phone", "transfer"]],
        ["shelf", "files shelf", ["drag", "files"]],
        ["calendar", "calendar", ["events", "agenda", "schedule"]],
        ["notes", "notes", ["note", "jot"]],
        ["weather", "weather", ["forecast", "rain"]],
        ["tray", "tray", ["systray", "applets"]],
        ["calc", "calculator", ["qalc", "math"]],
        ["apps", "apps", ["launcher", "run", "programs"]],
        ["deadlines", "deadlines", ["deadline", "due", "assignment", "homework"]]
    ]

    readonly property var power: [
        ["lock", "lock", ["lock screen"], false],
        ["suspend", "suspend", ["sleep", "zzz"], false],
        ["logout", "logout", ["exit", "log out", "quit hyprland"], true],
        ["reboot", "reboot", ["restart"], true],
        ["windows", "reboot into windows", ["win", "boot windows", "dual boot", "gaming"], true],
        ["uefi", "reboot into uefi", ["bios", "firmware", "setup"], true],
        ["poweroff", "poweroff", ["shutdown", "shut down", "off"], true]
    ]

    readonly property var scopes: [
        { sigil: ">", key: "commands", title: "commands", hint: "filter commands" },
        { sigil: ":", key: "shell", title: "shell", hint: "command line" },
        { sigil: "=", menu: "calc", title: "calculator" },
        { sigil: "?", key: "web", title: "web", hint: "search the web" },
        { sigil: "@", menu: "windows", title: "windows" }
    ]
    readonly property var scopeInfo: root.scopes.find(s => s.key === root.scope) ?? null

    readonly property var profileNames: [[PowerProfile.PowerSaver, "power saver"], [PowerProfile.Balanced, "balanced"], [PowerProfile.Performance, "performance"]]
        .filter(p => p[0] !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)
    readonly property var temps: [2500, 3000, 3500, 4000, 4500, 5000, 5500, 6000]

    function toggleRows() {
        const t = BareState.toggles;
        const rows = [
            { key: "scope:wifi", label: "wifi", aliases: ["wireless", "network", "internet", "ssid"], cat: "control", box: "check", on: t.wifi, flip: "wifi", menu: "wifi",
                detail: t.wifi ? (BareState.ssid ? Menu.name(BareState.ssid) : "not connected") : "off" },
            { key: "scope:bt", label: "bluetooth", aliases: ["bt", "headphones", "earbuds", "pair"], cat: "control", box: "check", on: t.bt, flip: "bt", menu: "bt",
                detail: t.bt ? BareState.btConnected + " connected" : "off" },
            { key: "scope:night", label: "night light", aliases: ["redshift", "warm", "blue light", "gamma"], cat: "control", box: "check", on: t.night, flip: "night", menu: "night",
                detail: NightLight.temperature + " K" },
            { key: "toggle:dnd", label: "do not disturb", aliases: ["dnd", "notifications", "quiet", "silence"], cat: "control", box: "check", on: t.dnd },
            { key: "toggle:idleInhibit", label: "keep the screen on", aliases: ["idle", "inhibit", "no lock", "presentation", "movie"], cat: "control", box: "check", on: t.idleInhibit },
            { key: "toggle:caffeinate", label: "keep running with the lid shut", aliases: ["caffeinate", "lid", "clamshell"], cat: "control", box: "check", on: root.caffeinate }
        ];
        for (const v of root.vpns)
            rows.push({ key: "vpn:" + v.unit, label: "vpn " + v.unit.replace(/^wg-quick-/, ""), aliases: ["wireguard", "tunnel", "wg"], cat: "control", box: "check", on: v.on });
        return rows;
    }

    function powerRows() {
        return root.power.map(p => ({ key: "power:" + p[0], label: p[1], aliases: p[2], cat: "power", ask: p[3] }));
    }

    function profileRows() {
        return root.profileNames.map(p => ({ key: "profile:" + p[0], label: "power profile: " + p[1], aliases: ["battery", "saver", "profile"], cat: "power", box: "radio", on: PowerProfiles.profile === p[0] }));
    }

    function fanRows(top) {
        return Fans.modes.map(m => ({ key: "fan:" + m[0], label: top ? "fans: " + m[1] : m[1], aliases: ["fan", "noise", "loud", "silent", "cooling"], cat: top ? "power" : "",
            box: "radio", on: Fans.mode === m[0], detail: top ? "" : m[2] }));
    }

    function themeRows() {
        const cur = Theme.loaded.theme ?? "";
        return Object.keys(root.palettes).sort().map(n => ({ key: "theme:" + n, name: n, kind: "theme", label: "theme: " + n, short: n, aliases: ["colours", "colors", "scheme"], cat: "theme", detail: n === cur ? "current" : "" }));
    }

    function fontRows() {
        const def = { key: "font:", name: root.fontDefault, kind: "font", label: "font: theme default", short: "theme default", aliases: ["typeface", "reset"], cat: "font",
            box: "radio", on: !root.fontOverride, detail: root.fontDefault.replace(/ Nerd Font Mono$/, "") };
        return [def].concat(root.fonts.map(f => {
            const n = f.replace(/ Nerd Font Mono$/, "");
            return { key: "font:" + f, name: f, kind: "font", label: "font: " + n, short: n, aliases: ["typeface"], cat: "font", box: "radio", on: root.fontOverride === f };
        }));
    }

    function wallRows() {
        return root.walls.map(w => ({ key: "wall:" + w.name, name: w.name, path: w.path, thumb: w.thumb, kind: "wall", label: "wallpaper: " + w.name, short: w.name, aliases: ["wall", "background", "bg"], cat: "wallpaper" }));
    }

    readonly property var apps: DesktopEntries.applications.values
        .filter(a => !a.noDisplay)
        .map(a => ({ id: a.id, name: a.name, aliases: [a.genericName || "", ...(a.keywords || [])].filter(x => x), icon: a.icon ? Quickshell.iconPath(a.icon, true) : "" }))

    function appRows() {
        return root.apps.map(a => ({ key: "app:" + a.id, label: a.name, aliases: a.aliases, icon: a.icon, cat: "app", uses: Usage.count(a.id) }));
    }

    function shellRows(line) {
        const l = line.toLowerCase();
        const term = "[Shift+Enter] in a terminal";
        const exact = root.scripts.filter(s => l === s.name || l.startsWith(s.name + " "));
        const found = exact.length ? exact.map(s => ({ s: s, m: null }))
            : !l ? root.scripts.map(s => ({ s: s, m: null }))
            : root.scripts.map(s => ({ s: s, m: root.match(s.name, l) })).filter(x => x.m).sort((a, b) => b.m.score - a.m.score);
        const rows = found.map(({ s, m }) => {
            const cmd = exact.length ? s.name + line.slice(s.name.length) : s.name;
            const done = l.startsWith(s.name + " ");
            return { key: "sh:system-manager " + cmd, label: cmd, text: cmd, idx: m?.idx ?? [], detail: s.desc, cat: "script",
                complete: done ? "" : s.name + " ", hint: term + (done ? "" : "   [Right] add arguments") };
        });
        if (line)
            rows.push({ key: "sh:" + line, label: "run " + Menu.name(line), text: "run " + Menu.name(line), cat: "shell", hint: term });
        return rows;
    }

    function monitorRows() {
        return [{ key: "monitor", label: "system monitor", aliases: ["cpu", "ram", "btop", "temps"], cat: "monitor", menu: "monitor", title: "system monitor" }];
    }

    function menuRows() {
        return root.menus.map(m => ({ key: "menu:" + m[0], label: m[1], aliases: m[2], cat: "menu", menu: m[0] }));
    }

    function wifiRows() {
        const d = root.wifiDevice;
        if (!BareState.toggles.wifi || !d)
            return [{ key: "info", label: "The radio is off. Press Up and Enter to turn it on.", info: true }];
        const seen = {};
        const nets = d.networks.values
            .filter(n => n.name && !seen[n.name] && (seen[n.name] = true))
            .sort((a, b) => (b.connected - a.connected) || (b.signalStrength - a.signalStrength));
        const rows = nets.map(n => ({ key: "net:" + n.name, label: Menu.line(n.name), cat: "", box: "check", on: n.connected,
            detail: Math.round(n.signalStrength * 100) + "%" + (n.security === WifiSecurityType.Open ? " (open)" : "") + (n.known && !n.connected ? " (saved)" : "") + (n.stateChanging ? " (working)" : "") }));
        rows.push({ key: "rescan", label: "rescan", cat: "" });
        rows.push({ key: "saved", label: "saved networks", cat: "", menu: "saved" });
        return rows;
    }

    function btRows() {
        const a = root.adapter;
        if (!a || !a.enabled)
            return [{ key: "info", label: "Bluetooth is off. Press Up and Enter to turn it on.", info: true }];
        const all = Bluetooth.devices.values;
        const rows = all.filter(d => d.paired || d.bonded).map(d => ({ key: "dev:" + d.address, label: Menu.btName(d), cat: "", box: "check", on: d.connected,
            detail: d.batteryAvailable ? Math.round((d.battery ?? 0) * 100) + "%" : "", menu: "device", args: { addr: d.address }, flip: "dev:" + d.address }));
        for (const d of all.filter(d => !(d.paired || d.bonded)))
            rows.push({ key: "bt:" + d.address, label: (d.pairing ? "pairing " : "pair ") + Menu.name(Menu.btName(d)), cat: "" });
        rows.push({ key: "btscan", label: a.discovering ? "stop scanning" : "scan for devices", cat: "" });
        return rows;
    }

    function nightRows() {
        return root.temps.map(k => ({ key: "temp:" + k, label: k + " K", cat: "", box: "radio", on: NightLight.temperature === k }));
    }

    function levelRows() {
        switch (root.level.key) {
        case "control": return root.toggleRows();
        case "power": return root.powerRows();
        case "theme": return root.themeRows();
        case "font": return root.fontRows();
        case "wall": return root.wallRows();
        case "wifi": return root.wifiRows();
        case "bt": return root.btRows();
        case "night": return root.nightRows();
        case "fans": return root.fanRows(false);
        case "apps": return root.appRows().sort((a, b) => b.uses - a.uses || a.label.localeCompare(b.label));
        case "root": break;
        default: return PaletteSources.rows(root.level);
        case "netact": return [{ key: "disconnect", label: "disconnect", cat: "" }, { key: "forget", label: "forget this network", cat: "" }];
        case "password": return [];
        }
        return root.menuRows()
            .concat(root.toggleRows(), root.monitorRows(), root.powerRows(), root.profileRows(), root.fanRows(true), root.themeRows(), root.fontRows(), root.wallRows(), root.appRows());
    }

    readonly property var sep: /[\s:\-_.(\/\["\u2068]/

    function match(text, q) {
        const t = text.toLowerCase();
        const span = (a, n) => Array.from({ length: n }, (_, k) => a + k);
        if (t.startsWith(q))
            return { score: 1000 - t.length, idx: span(0, q.length) };
        for (let k = 1; k < t.length; k++)
            if (root.sep.test(t[k - 1]) && t.startsWith(q, k))
                return { score: 800 - k, idx: span(k, q.length) };
        const i = t.indexOf(q);
        if (i > 0)
            return { score: 600 - i, idx: span(i, q.length) };
        const idx = [];
        let from = 0, last = -1, gaps = 0, bonus = 0;
        for (const ch of q) {
            if (ch === " ")
                continue;
            const p = t.indexOf(ch, from);
            if (p < 0)
                return null;
            if (last >= 0)
                gaps += p - last - 1;
            if (p === 0 || root.sep.test(t[p - 1]))
                bonus += 20;
            idx.push(p);
            last = p;
            from = p + 1;
        }
        return { score: 400 - gaps * 4 + bonus, idx: idx };
    }

    function styled(text, idx, base, name, hot) {
        const esc = c => c.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
        const set = new Set(idx ?? []);
        const named = text.indexOf("\u2068") >= 0;
        let out = "", run = "", color = null, inside = false;
        const flush = () => {
            if (run)
                out += color ? `<font color="${color}">${run}</font>` : run;
            run = "";
        };
        [...text].forEach((c, i) => {
            if (c === "\u2068" || c === "\u2069") {
                inside = c === "\u2068";
                return;
            }
            const want = named ? (inside ? name : base) : null;
            if (want !== color) {
                flush();
                color = want;
            }
            run += set.has(i) && hot ? hot.arg(esc(c)) : esc(c);
        });
        flush();
        return out;
    }

    function uses(it) {
        return it.uses ?? Usage.count("palette:" + it.key);
    }

    readonly property var items: root.aligned(root.rawItems())

    function aligned(list) {
        const w = Math.max(0, ...list.map(i => (i.lead ?? "").length));
        return w ? list.map(i => i.lead !== undefined ? Object.assign({}, i, { lead: i.lead.padEnd(w) }) : i) : list;
    }

    function rawItems() {
        if (!root.stack.length)
            return [];
        const atRoot = root.level.key === "root";
        const sc = atRoot ? root.scope : "";
        const q = root.q;
        const webRow = t => ({ key: "web", label: "search the web", text: "search the web for " + Menu.name(t), cat: "web" });
        if (sc === "shell")
            return root.shellRows(root.query.trim());
        if (sc === "web")
            return q ? [webRow(root.query.trim())] : [];
        const base = root.levelRows().filter(it => sc !== "commands" || it.cat !== "app");
        const all = base.map(it => Object.assign(it, { text: atRoot ? it.label : (it.short ?? it.label) }));
        const typed = PaletteSources.handles(root.level.key) ? PaletteSources.typed(root.level, root.query)
            .map(it => Object.assign(it, { text: it.label, cat: it.cat ?? "" })) : [];
        if (root.level.key === "netact")
            return all;
        if (!q) {
            if (!atRoot)
                return all;
            const top = all.filter(it => root.uses(it) > 0)
                .sort((a, b) => root.uses(b) - root.uses(a)).slice(0, 8);
            const rest = all.filter(it => (it.menu || it.key === "monitor") && !top.includes(it));
            if (top.length)
                top[0] = Object.assign({}, top[0], { section: "most used" });
            if (rest.length)
                rest[0] = Object.assign({}, rest[0], { section: "menus" });
            return top.concat(rest);
        }
        const web = (atRoot && sc === "") || root.level.key === "apps";
        const ask = root.query.trim().replace(/^\?\s*/, "");
        if (root.level.key === "apps" && root.query.trim().startsWith("?"))
            return ask ? [webRow(ask)] : [];
        const out = [];
        if (atRoot && sc === "" && root.calcFor === q && root.calc)
            out.push({ key: "calc", label: "= " + root.calc, text: "= " + root.calc, cat: "calc", score: 1e6 });
        for (const it of all) {
            if (it.info)
                continue;
            const m = root.match(it.text, q);
            let best = m ? { score: m.score, idx: m.idx, via: "" } : null;
            for (const a of it.aliases ?? []) {
                const am = root.match(a, q);
                if (am && am.score >= 500 && (!best || am.score - 40 > best.score))
                    best = { score: am.score - 40, idx: [], via: a };
            }
            const ctx = [it.lead, it.right].filter(x => x).join(" ");
            const cm = !best && ctx ? root.match(ctx, q) : null;
            if (cm && cm.score >= 500)
                best = { score: cm.score - 60, idx: [], via: "" };
            if (!best)
                continue;
            out.push(Object.assign({}, it, { score: best.score + Math.min(root.uses(it) * 2, 60), idx: best.idx, via: best.via }));
        }
        out.sort((a, b) => b.score - a.score);
        if (typed.length)
            return typed.filter(t => t.pin).concat(out, typed.filter(t => !t.pin));
        if (web)
            out.push(webRow(ask));
        if (root.level.key === "apps")
            out.push({ key: "ns", label: "find in nixpkgs", text: "find " + Menu.name(ask) + " in nixpkgs", cat: "nix" });
        return out;
    }

    readonly property var current: root.head < 0 ? (root.items[root.sel] ?? null) : null

    readonly property bool anyBox: root.items.some(i => i.box)
    readonly property bool anyIcon: root.items.some(i => i.icon)
    readonly property bool anyThumb: root.items.some(i => i.thumb)

    readonly property var header: {
        let n = 0;
        return root.headerRows().map(c => c.type === "text" ? c : Object.assign(c, { ci: n++ }));
    }

    function headerRows() {
        const k = root.level.key, t = BareState.toggles;
        if (PaletteSources.handles(k))
            return PaletteSources.header(root.level);
        if (k === "wifi")
            return [{ type: "check", key: "wifi", label: "wifi", on: t.wifi },
                { type: "text", label: !t.wifi ? "radio off" : BareState.ssid ? "connected to " + Menu.name(BareState.ssid) : "not connected" }];
        if (k === "bt")
            return [{ type: "check", key: "bt", label: "powered", on: t.bt },
                { type: "check", key: "visible", label: "visible", on: root.adapter?.discoverable ?? false }];
        if (k === "night")
            return [{ type: "check", key: "night", label: "night light", on: t.night }];
        if (k === "wall")
            return [{ type: "check", key: "recolor", label: "recolor", on: root.recolor }];
        if (k === "fans")
            return [{ type: "seg", key: "profile", label: "profile", options: root.profileNames.map(p => p[1]), value: root.profileNames.findIndex(p => p[0] === PowerProfiles.profile) }];
        if (k === "power")
            return [{ type: "seg", key: "profile", label: "profile", options: root.profileNames.map(p => p[1]), value: root.profileNames.findIndex(p => p[0] === PowerProfiles.profile) }];
        return [];
    }
    readonly property var controls: root.header.filter(c => c.type !== "text")

    function itemHints(it) {
        const parts = [];
        if (!it || it.info)
            return parts;
        if (it.hint)
            parts.push(it.hint);
        else if (it.cat === "app")
            parts.push("[Shift+Enter] new window");
        if (it.flip)
            parts.push(`[Ctrl+Enter] turn ${it.label} ${it.on ? "off" : "on"}`);
        return parts;
    }

    readonly property string hints: {
        const parts = [];
        if (root.level.key === "root" && !root.scope && root.q === "")
            parts.push(...root.scopes.map(s => `[${s.sigil}] ${s.title}`));
        if (root.head >= 0) {
            if (root.controls[root.head]?.type === "seg")
                parts.push("[Left/Right] change");
            else if (root.controls[root.head]?.type === "btn")
                parts.push("[Left/Right] move", "[Enter] press");
        } else if (!root.password && root.level.key !== "input") {
            parts.push(...root.itemHints(root.current));
        }
        if (root.controls.length && root.head < 0 && root.sel < (root.grid ? 3 : 1))
            parts.push("[Up] " + (root.level.key === "music" ? "player controls" : root.level.title + " settings"));
        return parts.join("   ");
    }
    readonly property bool hasHints: (root.level.key === "root" && !root.scope) || root.controls.length > 0 || root.items.some(i => root.itemHints(i).length > 0)
    readonly property var hintParts: root.hints === "" ? [] : root.hints.split(/\s{3}(?=\[)/).map(p => {
        const m = /^\[([^\]]+)\]\s*(.*)$/.exec(p);
        return m ? { key: m[1], label: m[2] } : { key: "", label: p };
    })

    readonly property string emptyText: root.password || root.level.key === "input" || (root.visual && root.q === "") ? ""
        : root.level.key === "root" && root.scope === "web" ? "type what to search for"
        : PaletteSources.handles(root.level.key) ? (PaletteSources.emptyText(root.level) || "nothing here") : "no match"

    readonly property string backdrop: root.current?.kind === "wall" ? root.current.path : ""

    onCurrentChanged: root.syncPreview()
    function syncPreview() {
        const cur = root.open ? root.current : null;
        const name = cur?.kind === "theme" ? cur.name : root.pendingTheme;
        const font = cur?.kind === "font" ? cur.name : root.pendingFont;
        const base = name && root.palettes[name] ? root.palettes[name] : null;
        Theme.preview = font ? Object.assign({}, base ?? Theme.loaded, { mono: font }) : base;
    }

    Connections {
        target: Theme
        function onLoadedChanged() {
            if (root.pendingTheme && Theme.loaded.theme === root.pendingTheme) {
                root.pendingTheme = "";
                themeGiveUp.stop();
                root.syncPreview();
            }
            if (root.pendingFont && Theme.loaded.mono === root.pendingFont) {
                root.pendingFont = "";
                fontGiveUp.stop();
                palettesProc.running = true;
                root.syncPreview();
            }
        }
    }

    Timer {
        id: themeGiveUp
        interval: 10000
        onTriggered: {
            if (!root.pendingTheme)
                return;
            BareState.showOsd("msg", { label: "Theme unchanged", sub: Menu.line(root.pendingTheme) + " did not apply", color: Theme.error });
            root.pendingTheme = "";
            root.syncPreview();
        }
    }

    Timer {
        id: fontGiveUp
        interval: 10000
        onTriggered: {
            if (!root.pendingFont)
                return;
            BareState.showOsd("msg", { label: "Font unchanged", sub: Menu.line(root.pendingFont) + " did not apply", color: Theme.error });
            root.pendingFont = "";
            fontsProc.running = true;
            root.syncPreview();
        }
    }

    readonly property ListModel rows: ListModel {}
    property var lastItems: []
    property string lastFor: ""

    onItemsChanged: {
        const ctx = [root.stack.length, root.level.key, root.scope, root.query].join("\n");
        const steady = ctx === root.lastFor && (root.level.key !== "root" || root.q === "");
        const held = root.selKey || (steady ? (root.lastItems[root.sel]?.key ?? "") : "");
        const i = held ? root.items.findIndex(x => x.key === held) : -1;
        root.sel = i >= 0 ? i : Math.min(root.sel, Math.max(0, root.items.length - 1));
        if (ctx.split("\n", 2).join("\n") !== root.lastFor.split("\n", 2).join("\n"))
            root.rows.clear();
        root.lastItems = root.items;
        root.lastFor = ctx;
        root.syncRows();
    }

    function syncRows() {
        const list = root.items;
        const keys = new Set(list.map(r => String(r.key)));
        for (let i = root.rows.count - 1; i >= 0; i--)
            if (!keys.has(root.rows.get(i).key))
                root.rows.remove(i);
        for (let i = 0; i < list.length; i++) {
            const key = String(list[i].key);
            const json = JSON.stringify(list[i]);
            let j = -1;
            for (let k = i; k < root.rows.count; k++)
                if (root.rows.get(k).key === key) {
                    j = k;
                    break;
                }
            if (j < 0) {
                root.rows.insert(i, { key: key, json: json });
                continue;
            }
            if (j !== i)
                root.rows.move(j, i, 1);
            if (root.rows.get(i).json !== json)
                root.rows.setProperty(i, "json", json);
        }
        while (root.rows.count > list.length)
            root.rows.remove(root.rows.count - 1);
    }

    onQueryChanged: {
        if (root.level.key === "root" && !root.scope) {
            const s = root.scopes.find(x => root.query.startsWith(x.sigil));
            if (s) {
                const rest = root.query.slice(1).replace(/^\s+/, "");
                if (s.menu)
                    return root.openWith(s.menu, rest);
                root.scope = s.key;
                root.query = rest;
                return;
            }
        }
        root.armed = "";
        root.sel = 0;
        root.selKey = "";
        root.head = -1;
        const e = root.query.trim();
        if (root.level.key === "root" && e && !root.scope && /\d/.test(e) && /^[\d\s+\-*/^().%,a-z]+$/i.test(e) && /[+\-*/^%]/.test(e)) {
            qalc.running = false;
            qalc.command = ["sh", "-c", 'printf "%s\\n" "$1"; exec qalc -t "$1"', "sh", e];
            qalc.running = true;
        }
        if (root.level.key === "calc")
            PaletteSources.live(root.query);
        if (root.level.key === "music")
            Music.search(root.query);
    }

    Timer {
        id: settle
        interval: Motion.exit + 30
        onTriggered: {
            root.stack = [];
            root.scope = "";
            root.query = "";
        }
    }

    function toggle(key) {
        if (root.open)
            root.close();
        else
            root.show(key || "root");
    }

    function show(key) {
        root.trail = [];
        root.screen = Hyprland.focusedMonitor?.name ?? "";
        Hyprland.refreshToplevels();
        probe.running = true;
        if (!Object.keys(root.palettes).length)
            palettesProc.running = true;
        fontsProc.running = true;
        wallsProc.running = true;
        thumbsProc.running = true;
        scriptsProc.running = true;
        settle.stop();
        root.moveDir = 0;
        root.movedAt = Date.now();
        root.stack = [{ key: "root", title: "menu" }];
        root.pointer = Qt.point(-1, -1);
        root.scope = "";
        root.query = "";
        root.sel = 0;
        root.selKey = "";
        root.head = -1;
        root.open = true;
        if (key && key !== "root") {
            const m = root.menus.find(x => x[0] === key);
            root.push({ key: key, title: m ? m[1] : ({ bt: "bluetooth", night: "night light", dltimeline: "timeline", monitor: "system monitor", wifiqr: "wifi qr code" })[key] ?? key });
            root.moveDir = 0;
        }
    }

    function close() {
        root.armed = "";
        root.trail = [];
        for (const lv of root.stack.slice().reverse())
            PaletteSources.leave(lv);
        root.open = false;
        settle.restart();
        if (root.wifiDevice)
            root.wifiDevice.scannerEnabled = false;
        root.syncPreview();
    }

    function push(lv) {
        root.trail = root.trail.concat([{ query: root.query, scope: root.scope, key: root.current?.key ?? root.selKey, sel: root.sel }]);
        root.moveDir = 1;
        root.movedAt = Date.now();
        root.stack = root.stack.concat([lv]);
        root.armed = "";
        root.scope = "";
        root.query = "";
        root.sel = 0;
        root.selKey = "";
        root.head = -1;
        if (lv.key === "wifi" && root.wifiDevice)
            root.wifiDevice.scannerEnabled = true;
        if (lv.key === "theme") {
            palettesProc.running = true;
            root.selKey = "theme:" + (Theme.loaded.theme ?? "");
            root.sel = Math.max(0, root.items.findIndex(x => x.key === root.selKey));
        }
        if (lv.key === "font") {
            fontsProc.running = true;
            root.selKey = "font:" + root.fontOverride;
            root.sel = Math.max(0, root.items.findIndex(x => x.key === root.selKey));
        }
        PaletteSources.enter(lv);
    }

    function openWith(key, text) {
        root.query = "";
        root.push({ key: key, title: root.menus.find(m => m[0] === key)?.[1] ?? key });
        root.query = text;
    }

    function popTo(key) {
        while (root.stack.length > 1 && root.level.key !== key)
            root.back();
    }

    function back() {
        if (root.head >= 0) {
            root.head = -1;
            return;
        }
        if (root.scope) {
            root.scope = "";
            root.sel = 0;
            root.selKey = "";
            return;
        }
        if (root.stack.length <= 1)
            return root.close();
        const gone = root.level.key;
        root.armed = "";
        PaletteSources.leave(root.level);
        const prev = root.trail[root.trail.length - 1] ?? { query: "", scope: "", key: "", sel: 0 };
        root.trail = root.trail.slice(0, -1);
        root.moveDir = -1;
        root.movedAt = Date.now();
        root.stack = root.stack.slice(0, -1);
        root.scope = prev.scope ?? "";
        root.query = prev.query;
        root.selKey = prev.key;
        const i = prev.key ? root.items.findIndex(x => x.key === prev.key) : -1;
        root.sel = i >= 0 ? i : Math.max(0, Math.min(prev.sel, root.items.length - 1));
        if (gone === "wifi" && root.wifiDevice)
            root.wifiDevice.scannerEnabled = false;
    }

    function move(d) {
        const n = root.items.length;
        if (root.head >= 0) {
            if (d > 0)
                root.head = -1;
            return;
        }
        if (d < 0 && root.sel + d < 0 && root.controls.length) {
            root.head = 0;
            return;
        }
        if (!n)
            return;
        root.select(root.grid ? Math.max(0, Math.min(n - 1, root.sel + d)) : (root.sel + d + n) % n);
    }

    function side(d) {
        if (root.head < 0)
            return !!root.current?.adjust && PaletteSources.adjust(root.level, root.current, d);
        const c = root.controls[root.head];
        if (c.type === "seg")
            root.setProfile(Math.max(0, Math.min(c.options.length - 1, c.value + d)));
        else
            root.head = Math.max(0, Math.min(root.controls.length - 1, root.head + d));
        return true;
    }

    function headAct(i) {
        const c = root.controls[i];
        if (!c)
            return;
        if (PaletteSources.handles(root.level.key))
            PaletteSources.headAct(root.level, c);
        else if (c.key === "visible")
            Bt.setDiscoverable(!(root.adapter?.discoverable ?? false));
        else if (c.key === "recolor")
            root.setRecolor(!root.recolor);
        else if (c.type === "check")
            root.flip(c.key);
    }

    function setProfile(i) {
        const p = root.profileNames[i];
        if (p)
            PowerProfiles.profile = p[0];
    }

    function bump(it) {
        if (root.level.key === "root" && (root.scope === "" || root.scope === "commands") && it.cat !== "app")
            Usage.bump("palette:" + it.key);
    }

    function flip(key) {
        if (key === "caffeinate") {
            root.caffeinate = !root.caffeinate;
            Quickshell.execDetached(root.caffeinate
                ? ["systemd-run", "--user", "--quiet", "--collect", "--unit=caffeinate", "systemd-inhibit", "--what=handle-lid-switch", "--who=caffeinate", "--why=caffeinate is on", "--mode=block", "sleep", "infinity"]
                : ["systemctl", "--user", "stop", "caffeinate"]);
        } else if (key.startsWith("dev:")) {
            Menu.btDevice(key.slice(4));
        } else if (key.startsWith("vpn:")) {
            const unit = key.slice(4);
            const v = root.vpns.find(x => x.unit === unit);
            Quickshell.execDetached(["sh", "-c", `BARE_ASK_SOURCE=sudo sudo -A systemctl ${v?.on ? "stop" : "start"} "$1"`, "sh", unit]);
            vpnSettle.restart();
        } else {
            BareState.toggle(key);
        }
    }

    function activate(alt, fresh) {
        if (root.head >= 0)
            return root.headAct(root.head);
        if (root.password)
            return root.connectWith(root.level.ssid, root.query);
        if (root.level.key === "input")
            return PaletteSources.submit(root.level, root.query);
        const it = root.current;
        if (!it || it.info)
            return;
        if (alt) {
            if (it.flip)
                root.flip(it.flip);
            return;
        }
        if (it.ask && root.armed !== it.key) {
            root.armed = it.key;
            return;
        }
        root.armed = "";
        root.bump(it);
        if (it.menu)
            return root.push(Object.assign({ key: it.menu, title: it.title ?? it.label }, it.args ?? {}));
        root.dispatch(root.level, it, fresh);
    }

    function dispatch(lv, it, fresh) {
        if (PaletteSources.handles(lv.key))
            return PaletteSources.run(lv, it, fresh);
        root.run(it.key, fresh);
    }

    property point pointer: Qt.point(-1, -1)

    function hover(i, p) {
        if (p.x === root.pointer.x && p.y === root.pointer.y)
            return;
        const first = root.pointer.x < 0;
        root.pointer = p;
        if (first || (root.sel === i && root.head < 0))
            return;
        root.head = -1;
        root.select(i);
    }

    function select(i) {
        root.armed = "";
        root.sel = i;
        root.selKey = root.items[i]?.key ?? "";
    }

    function click(i, onBox) {
        root.head = -1;
        if (root.armed && root.items[i]?.key === root.armed) {
            root.sel = i;
            root.selKey = root.armed;
        } else {
            root.select(i);
        }
        root.activate(onBox && !!root.current?.flip);
    }

    function run(key, fresh) {
        const [kind, ...rest] = key.split(":");
        const arg = rest.join(":");
        switch (kind) {
        case "toggle":
            return root.flip(arg);
        case "vpn":
            return root.flip(key);
        case "profile":
            PowerProfiles.profile = parseInt(arg);
            return;
        case "fan":
            return Fans.set(arg);
        case "temp":
            NightLight.setTemperature(parseInt(arg));
            if (!NightLight.enabled)
                NightLight.setEnabled(true);
            return;
        case "theme":
            if (arg !== Theme.loaded.theme) {
                root.pendingTheme = arg;
                themeGiveUp.restart();
            }
            Quickshell.execDetached(["system-manager", "theme", arg]);
            return;
        case "font": {
            const want = arg || root.fontDefault;
            root.fontOverride = arg;
            if (want && want !== Theme.loaded.mono) {
                root.pendingFont = want;
                fontGiveUp.restart();
            }
            Quickshell.execDetached(["system-manager", "theme", "font", arg || "default"]);
            return;
        }
        case "wall": {
            const w = root.walls.find(x => x.name === arg);
            root.close();
            if (w)
                Quickshell.execDetached(["system-manager", "theme", "wallpaper", w.path].concat(root.recolor ? [] : ["--no-recolor"]));
            return;
        }
        case "app": {
            root.close();
            if (fresh)
                return Menu.launch(arg);
            const order = Hyprland.toplevels.values
                .map(t => t.lastIpcObject)
                .filter(o => o?.address)
                .sort((a, b) => (a.focusHistoryID === 0) - (b.focusHistoryID === 0) || (a.focusHistoryID < 0) - (b.focusHistoryID < 0) || a.focusHistoryID - b.focusHistoryID)
                .map(o => o.address).join(" ");
            return Menu.open(arg, order);
        }
        case "power":
            root.close();
            return root.powerAct(arg);
        case "web": {
            const text = root.query.trim().replace(/^\?\s*/, "");
            root.close();
            return Menu.spawn(["vela", text]);
        }
        case "ns": {
            const text = root.query.trim();
            root.close();
            return Menu.spawn(["kitty", "-T", "ns", "-e", "bash", "-c", 'export FZF_DEFAULT_OPTS="${FZF_DEFAULT_OPTS:-} --query=$(printf %q "$1")"; exec ns', "ns", text]);
        }
        case "sh":
            root.close();
            return Menu.spawn(fresh ? ["kitty", "--hold", "sh", "-c", arg] : ["sh", "-c", arg]);
        case "calc":
            return root.openWith("calc", root.query.trim());
        case "net":
            return root.pickNetwork(arg);
        case "rescan":
            if (root.wifiDevice) {
                root.wifiDevice.scannerEnabled = false;
                root.wifiDevice.scannerEnabled = true;
            }
            return;
        case "disconnect":
        case "forget": {
            const n = root.network(root.level.ssid);
            root.close();
            if (n)
                kind === "forget" ? n.forget() : n.disconnect();
            return;
        }
        case "bt":
            return Menu.btDevice(arg);
        case "btscan":
            return Menu.btScan();
        }
    }

    function powerAct(what) {
        switch (what) {
        case "lock": return Lock.lock();
        case "suspend": return Quickshell.execDetached(["systemctl", "suspend"]);
        case "logout": return Hyprland.dispatch("hl.dsp.exit()");
        case "reboot": return Quickshell.execDetached(["systemctl", "reboot"]);
        case "windows": return Quickshell.execDetached(["systemctl", "reboot", "--boot-loader-entry=auto-windows"]);
        case "uefi": return Quickshell.execDetached(["systemctl", "reboot", "--firmware-setup"]);
        case "poweroff": return Quickshell.execDetached(["systemctl", "poweroff"]);
        }
    }

    function network(ssid) {
        return root.wifiDevice?.networks.values.find(n => n.name === ssid) ?? null;
    }

    function pickNetwork(ssid) {
        const n = root.network(ssid);
        if (!n)
            return;
        if (n.connected)
            return root.push({ key: "netact", title: Menu.name(ssid), ssid: ssid });
        if (n.known || n.security === WifiSecurityType.Open) {
            root.connecting = n;
            root.close();
            BareState.showOsd("busy", { label: "Wi-Fi", sub: "connecting to " + Menu.name(ssid) });
            return n.connect();
        }
        root.push({ key: "password", title: Menu.name(ssid) + " password", ssid: ssid });
    }

    function connectWith(ssid, psk) {
        const n = root.network(ssid);
        if (!n || !psk)
            return;
        root.connecting = n;
        root.close();
        BareState.showOsd("busy", { label: "Wi-Fi", sub: "connecting to " + Menu.name(ssid) });
        n.connectWithPsk(psk);
    }

    Connections {
        target: root.connecting
        ignoreUnknownSignals: true
        function onConnectedChanged() {
            if (!root.connecting?.connected)
                return;
            BareState.showOsd("msg", { label: "Wi-Fi", sub: "connected to " + Menu.name(root.connecting.name) });
            root.connecting = null;
        }
        function onConnectionFailed(reason) {
            BareState.showOsd("msg", { label: "Wi-Fi", sub: "could not connect to " + Menu.name(root.connecting?.name ?? ""), color: Theme.error });
            root.connecting = null;
        }
    }

    function tint(path) {
        const src = root.recolor ? root.hues[path] : undefined;
        if (!src)
            return null;
        const r = Theme.accent.r, g = Theme.accent.g, b = Theme.accent.b;
        const v = Math.max(r, g, b), d = v - Math.min(r, g, b);
        const sat = v > 0 ? d / v : 0;
        let hue = 0;
        if (d > 0)
            hue = (v === r ? (g - b) / d : v === g ? (b - r) / d + 2 : (r - g) / d + 4) / 6;
        hue = ((hue % 1) + 1) % 1;
        return {
            shift: sat > 0.05 ? ((Math.round((hue - src[0]) * 256) % 256) + 256) % 256 : 0,
            ratio: src[1] > 0.02 ? Math.min(1.6, sat / src[1]) : 1
        };
    }

    function setRecolor(on) {
        root.recolor = on;
        Quickshell.execDetached(["sh", "-c", 'src=$(cat "$1/wallpaper-source" 2>/dev/null) || src=; '
            + 'if [ -n "$src" ]; then if [ "$2" = 1 ]; then system-manager theme wallpaper "$src"; else system-manager theme wallpaper "$src" --no-recolor; fi; '
            + 'else mkdir -p "$1" && echo "$2" >"$1/wallpaper-recolor"; fi', "sh", root.stateDir, on ? "1" : "0"]);
    }

    Process {
        id: qalc
        stdout: StdioCollector {
            onStreamFinished: {
                const nl = text.indexOf("\n");
                if (nl < 0)
                    return;
                root.calc = text.slice(nl + 1).trim().replace(/\n+/g, " ");
                root.calcFor = text.slice(0, nl).trim().toLowerCase();
            }
        }
    }

    Process {
        id: palettesProc
        command: ["system-manager", "theme", "palettes"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.palettes = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Process {
        id: fontsProc
        command: ["sh", "-c", 'system-manager theme font; grep -h "^mono = " "$1/themes/$(cat "$1/current").toml"; '
            + 'fc-list : family | tr , "\\n" | grep " Nerd Font Mono$" | sort -u', "sh", (Quickshell.env("XDG_CONFIG_HOME") || root.home + "/.config") + "/theme-engine"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l);
                const def = lines.map(l => /^mono = "(.*)"$/.exec(l)).find(m => m);
                const over = lines[0] && lines[0] !== "(theme default)" && !lines[0].startsWith("mono = ") ? lines[0] : "";
                root.fontOverride = over;
                root.fontDefault = def?.[1] ?? "";
                root.fonts = [...new Set(lines.slice(1).filter(l => l.endsWith(" Nerd Font Mono")).concat(over ? [over] : []))].sort();
            }
        }
    }

    Process {
        id: wallsProc
        command: ["sh", "-c", 'find -L "$1" -maxdepth 1 -type f -printf "%f\\n" 2>/dev/null | sort; '
            + 'find -L "$2" -maxdepth 1 -type f -name "*.jpg" -printf "plates/%f\\n" 2>/dev/null | sort; '
            + 'echo "recolor $(cat "$3/wallpaper-recolor" 2>/dev/null)"', "sh", root.wallDir, root.plateDir, root.stateDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l);
                const rec = lines.find(l => l.startsWith("recolor "));
                root.recolor = rec?.slice(8).trim() !== "0";
                root.walls = lines.filter(l => !l.startsWith("recolor ")).map(n => ({
                    name: n,
                    path: n.startsWith("plates/") ? root.plateDir + "/" + n.slice(7) : root.wallDir + "/" + n,
                    thumb: root.thumbDir + "/" + n
                }));
                huesProc.command = ["system-manager", "theme", "wallpaper-hues"]
                    .concat(root.walls.filter(w => !w.name.startsWith("plates/")).map(w => w.path));
                huesProc.running = true;
            }
        }
    }

    Process {
        id: huesProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.hues = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Process {
        id: thumbsProc
        command: ["system-manager", "wall-thumbs"]
        stdout: StdioCollector {
            onStreamFinished: if (text.trim()) wallsProc.running = true
        }
    }

    Process {
        id: scriptsProc
        command: ["system-manager"]
        stdout: StdioCollector {
            onStreamFinished: root.scripts = text.split("\n")
                .map(l => /^\s+system-manager (.+?)\s{2,}(.+)$/.exec(l))
                .filter(m => m)
                .map(m => ({ name: m[1], desc: m[2] }))
        }
    }

    Process {
        id: probe
        command: ["sh", "-c", 'systemctl list-unit-files --no-legend --plain "wg-quick-*.service" 2>/dev/null | while read -r u _; do '
            + 'u=${u%.service}; if systemctl is-active --quiet "$u"; then echo "$u 1"; else echo "$u 0"; fi; done; '
            + 'if systemctl --user is-active --quiet caffeinate; then echo "caffeinate 1"; else echo "caffeinate 0"; fi']
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l);
                root.caffeinate = lines.includes("caffeinate 1");
                root.vpns = lines.filter(l => l.startsWith("wg-quick-")).map(l => ({ unit: l.split(" ")[0], on: l.endsWith(" 1") }));
            }
        }
    }

    Timer {
        id: vpnSettle
        interval: 1500
        onTriggered: probe.running = true
    }
}
