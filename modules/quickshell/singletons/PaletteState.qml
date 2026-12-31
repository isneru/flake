pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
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

    property string calc: ""
    property string calcFor: ""

    readonly property string home: Quickshell.env("HOME")

    readonly property var level: stack.length ? stack[stack.length - 1] : ({ key: "root", title: "menu" })
    readonly property string q: query.trim().toLowerCase()
    readonly property bool grid: (levelGroup?.grid ?? []).includes(level.key) && q === "" && !(items.length === 1 && items[0].info)
    readonly property var levelGroup: PaletteSources.of(level.key)
    readonly property int cardWidth: levelGroup?.width?.[level.key] ?? 760
    readonly property string visual: levelGroup?.visual?.[level.key] ?? ""
    readonly property bool visualTop: level.key === "music"
    readonly property string placeholder: password ? "" : scopeInfo ? scopeInfo.placeholder : (PaletteSources.handles(level.key) ? PaletteSources.placeholder(level) : "") || (stack.length > 1 ? "filter " + level.title : "search")
    readonly property bool drawn: (levelGroup?.drawn ?? []).includes(level.key)
    readonly property int cols: drawn ? (levelGroup?.cols?.[level.key] ?? 1) : 1
    readonly property bool password: level.key === "password"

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
        ["music", "music", ["youtube music", "song", "radio", "mix", "listen", "spotify", "media", "player"]],
        ["capture", "capture", ["ocr", "read text", "colour picker", "color picker", "pick a colour", "eyedropper", "screenshot"]],
        ["record", "record the screen", ["rec", "video", "stop recording"]],
        ["replay", "clip the last seconds", ["clip", "replay", "instant replay", "save a clip"]],
        ["share", "share files", ["send", "shelf", "localsend", "phone", "transfer", "drag", "files"]],
        ["call", "call", ["phone call", "dial", "contacts", "ring"]],
        ["phone", "phone", ["android", "mirror", "scrcpy", "webcam", "camera", "tether", "clipboard"]],
        ["calendar", "calendar", ["events", "agenda", "schedule"]],
        ["notes", "notes", ["note", "jot"]],
        ["weather", "weather", ["forecast", "rain"]],
        ["tray", "tray", ["systray", "applets"]],
        ["calc", "calculator", ["qalc", "math"]],
        ["apps", "apps", ["launcher", "run", "programs"]]
    ]

    readonly property var scopes: [
        { sigil: ">", key: "commands", title: "commands", placeholder: "filter commands" },
        { sigil: ":", key: "shell", title: "shell", placeholder: "command line" },
        { sigil: "=", menu: "calc", title: "calculator" },
        { sigil: "?", key: "web", title: "web", placeholder: "search the web" },
        { sigil: "@", menu: "windows", title: "windows" }
    ]
    readonly property var scopeInfo: root.scopes.find(s => s.key === root.scope) ?? null

    function shellRows(line) {
        const l = line.toLowerCase();
        const exact = root.scripts.filter(s => l === s.name || l.startsWith(s.name + " "));
        const found = exact.length ? exact.map(s => ({ s: s, m: null }))
            : !l ? root.scripts.map(s => ({ s: s, m: null }))
            : root.scripts.map(s => ({ s: s, m: root.match(s.name, l) })).filter(x => x.m).sort((a, b) => b.m.score - a.m.score);
        const rows = found.map(({ s, m }) => {
            const cmd = exact.length ? s.name + line.slice(s.name.length) : s.name;
            const done = l.startsWith(s.name + " ");
            return { key: "sh:system-manager " + cmd, label: cmd, text: cmd, idx: m?.idx ?? [], detail: s.desc, cat: "script",
                complete: done ? "" : s.name + " " };
        });
        if (line)
            rows.push({ key: "sh:" + line, label: "run " + Menu.name(line), text: "run " + Menu.name(line), cat: "shell" });
        return rows;
    }

    readonly property var needs: ({ music: "ytm-login", replay: "clip", calendar: "cal", call: "phone", phone: "phone" })

    function menuRows() {
        const has = c => !c || !root.scripts.length || root.scripts.some(s => s.name.split(" ")[0] === c);
        return root.menus.filter(m => has(root.needs[m[0]])).map(m => ({ key: "menu:" + m[0], label: m[1], aliases: m[2], cat: "menu", menu: m[0] }));
    }

    function levelRows() {
        switch (root.level.key) {
        case "root": break;
        default: return PaletteSources.rows(root.level);
        }
        return root.menuRows()
            .concat(...["control", "monitor", "rebuild", "power", "fans", "theme", "wall", "apps"].map(k => PaletteSources.of(k).rootRows()));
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
        return PaletteSources.handles(root.level.key) ? PaletteSources.header(root.level) : [];
    }
    readonly property var controls: root.header.filter(c => c.type !== "text")

    readonly property bool busy: root.items.length === 0 && (root.levelGroup?.busy?.(root.level) ?? false)
    property bool slow: false

    onBusyChanged: root.slow = false

    Timer {
        interval: 150
        running: root.busy
        onTriggered: root.slow = true
    }

    readonly property string emptyText: root.busy ? (root.slow ? "loading" : "") : root.password || root.level.key === "input" || (root.visual && root.q === "") ? ""
        : root.level.key === "root" && root.scope === "web" ? "type what to search for"
        : PaletteSources.handles(root.level.key) ? (PaletteSources.emptyText(root.level) ?? "nothing here") : "no match"

    readonly property string backdrop: root.current?.kind === "wall" ? root.current.path : ""

    onCurrentChanged: PaletteSources.of("theme").syncPreview()

    readonly property ListModel rows: ListModel {}
    property var held: []
    property var lastItems: []
    property string lastFor: ""

    onItemsChanged: {
        const ctx = [root.stack.length, root.level.key, root.scope, root.query].join("\n");
        const steady = ctx === root.lastFor && (root.level.key !== "root" || root.q === "");
        const held = root.selKey || (steady ? (root.lastItems[root.sel]?.key ?? "") : "");
        const i = held ? root.items.findIndex(x => x.key === held) : -1;
        root.sel = i >= 0 ? i : Math.min(root.sel, Math.max(0, root.items.length - 1));
        if (ctx.split("\n", 2).join("\n") !== root.lastFor.split("\n", 2).join("\n"))
        {
            root.rows.clear();
            root.held = [];
        }
        root.lastItems = root.items;
        root.lastFor = ctx;
        root.syncRows();
    }

    function syncRows() {
        const next = root.items.map(r => ({ key: String(r.key), json: JSON.stringify(r) }));
        const held = root.held;
        if (!held.length) {
            root.rows.append(next);
            root.held = next;
            return;
        }
        const wanted = new Set(next.map(r => r.key));
        for (let i = held.length - 1; i >= 0; i--)
            if (!wanted.has(held[i].key)) {
                root.rows.remove(i);
                held.splice(i, 1);
            }
        const known = new Set(held.map(r => r.key));
        for (let i = 0; i < next.length; i++) {
            const j = known.has(next[i].key) ? held.findIndex((r, k) => k >= i && r.key === next[i].key) : -1;
            if (j < 0) {
                root.rows.insert(i, next[i]);
                held.splice(i, 0, next[i]);
                continue;
            }
            if (j !== i) {
                root.rows.move(j, i, 1);
                held.splice(i, 0, held.splice(j, 1)[0]);
            }
            if (held[i].json !== next[i].json)
                root.rows.setProperty(i, "json", next[i].json);
        }
        if (held.length > next.length)
            root.rows.remove(next.length, held.length - next.length);
        root.held = next;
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
        PaletteSources.query(root.level, root.query);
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
        root.screen = Wm.api.focusedMonitor?.name ?? "";
        Wm.api.refreshToplevels();
        PaletteSources.show();
        scriptsProc.running = true;
        settle.stop();
        root.movedAt = Date.now();
        const m = root.menus.find(x => x[0] === key);
        const lv = key && key !== "root" ? { key: key, title: m ? m[1] : ({ bt: "bluetooth", night: "night light", monitor: "system monitor", rebuild: "switch", wifiqr: "wifi qr code" })[key] ?? key } : null;
        const base = { key: "root", title: "menu" };
        root.stack = lv ? [base, lv] : [base];
        root.pointer = Qt.point(-1, -1);
        root.scope = "";
        root.query = "";
        root.sel = 0;
        root.selKey = "";
        root.head = -1;
        root.open = true;
        if (lv) {
            root.trail = [{ query: "", scope: "", key: "", sel: 0 }];
            PaletteSources.enter(lv);
        }
    }

    function close() {
        root.armed = "";
        root.trail = [];
        for (const lv of root.stack.slice().reverse())
            PaletteSources.leave(lv);
        root.open = false;
        settle.restart();
        PaletteSources.hide();
        PaletteSources.of("theme").syncPreview();
    }

    function push(lv) {
        root.trail = root.trail.concat([{ query: root.query, scope: root.scope, key: root.current?.key ?? root.selKey, sel: root.sel }]);
        root.movedAt = Date.now();
        root.stack = root.stack.concat([lv]);
        root.armed = "";
        root.scope = "";
        root.query = "";
        root.sel = 0;
        root.selKey = "";
        root.head = -1;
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
        root.movedAt = Date.now();
        root.stack = root.stack.slice(0, -1);
        root.scope = prev.scope ?? "";
        root.query = prev.query;
        root.selKey = prev.key;
        const i = prev.key ? root.items.findIndex(x => x.key === prev.key) : -1;
        root.sel = i >= 0 ? i : Math.max(0, Math.min(prev.sel, root.items.length - 1));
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
        root.select(root.grid || root.drawn ? Math.max(0, Math.min(n - 1, root.sel + d)) : (root.sel + d + n) % n);
    }

    function tab(d) {
        if (root.head < 0 && root.levelGroup?.tab?.(root.level, d))
            return;
        root.move(d);
    }

    function side(d) {
        if (root.head < 0)
            return !!root.current?.adjust && PaletteSources.adjust(root.level, root.current, d);
        const c = root.controls[root.head];
        if (c.type === "seg")
            PaletteSources.setSeg(root.level, c, Math.max(0, Math.min(c.options.length - 1, c.value + d)));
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
    }

    function bump(it) {
        if (root.level.key === "root" && (root.scope === "" || root.scope === "commands") && it.cat !== "app")
            Usage.bump("palette:" + it.key);
    }

    function flip(key) {
        PaletteSources.of("control").flip(key);
    }

    function activate(alt, fresh) {
        if (root.head >= 0)
            return root.headAct(root.head);
        if (root.password)
            return PaletteSources.of("password").connectWith(root.level.ssid, root.query);
        if (root.level.key === "input")
            return PaletteSources.submit(root.level, root.query);
        const it = root.current;
        if (!it || it.info)
            return;
        if (alt) {
            if (it.flip)
                root.flip(it.flip);
            else if (root.levelGroup?.mark)
                root.levelGroup.mark(root.level, it);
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
        if (PaletteSources.of(lv.key)?.run)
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
        const g = PaletteSources.groups.find(x => (x.kinds ?? []).includes(kind));
        if (g)
            return g.act(kind, arg, key, fresh);
        switch (kind) {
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
        }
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
        id: scriptsProc
        command: ["system-manager"]
        stdout: StdioCollector {
            onStreamFinished: root.scripts = text.split("\n")
                .map(l => /^\s+system-manager (.+?)\s{2,}(.+)$/.exec(l))
                .filter(m => m)
                .map(m => ({ name: m[1], desc: m[2] }))
        }
    }

}
