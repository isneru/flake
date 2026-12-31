import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["wall"]
    readonly property var kinds: ["wall", "wallhaven"]
    readonly property var width: ({ wall: 900 })
    readonly property var grid: ["wall"]
    readonly property string home: Quickshell.env("HOME")
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state") + "/quickshell"
    readonly property string wallDir: home + "/media/images/wallpapers"
    readonly property string recolorShader: "file://" + (Quickshell.env("XDG_DATA_HOME") || home + "/.local/share") + "/quickshell/recolor.frag.qsb"
    readonly property string plateDir: (Quickshell.env("XDG_DATA_HOME") || home + "/.local/share") + "/theme-engine/plates"
    readonly property string thumbDir: (Quickshell.env("XDG_CACHE_HOME") || home + "/.cache") + "/palette/wall"
    property var walls: []
    property var hues: ({})
    property bool recolor: true
    readonly property string trendApi: "https://wallhaven.cc/api/v1/search?sorting=toplist&topRange=1w&purity=100&categories=110&ratios=16x9&atleast=1920x1080"
    property bool online: [NetworkConnectivity.Full, NetworkConnectivity.Unknown].includes(Networking.connectivity)
    property bool metered: false
    property bool trending: false
    property var trends: []
    property double trendsAt: 0
    property bool trendsFailed: false
    property var trendHues: ({})
    property string sharp: ""
    property string wanted: ""
    readonly property string aim: PaletteState.current?.key ?? ""

    onAimChanged: dwell.restart()
    onOnlineChanged: {
        meteredProc.running = true;
        root.loadTrends();
    }

    function rows(lv) {
        return root.trending ? root.trendRows() : root.wallRows();
    }

    function rootRows() {
        return root.wallRows();
    }

    function busy(lv) {
        return root.trending ? trendsProc.running : wallsProc.running;
    }

    function emptyText(lv) {
        if (!root.trending)
            return "no match";
        return !root.online ? "no internet connection" : root.trends.length ? "no match"
            : trendsProc.running ? "loading" : root.trendsFailed ? "could not reach Wallhaven" : "nothing trending";
    }

    function header(lv) {
        return [{ type: "check", key: "recolor", label: "recolor", on: root.recolor },
            { type: "seg", key: "source", label: "source", options: ["yours", "trending"], value: root.trending ? 1 : 0 }];
    }

    function setSeg(lv, c, i) {
        root.setTrending(i === 1);
    }

    function tab(lv, d) {
        root.setTrending(!root.trending);
        return true;
    }

    function setTrending(on) {
        if (on === root.trending)
            return;
        PaletteState.movedAt = Date.now();
        root.trending = on;
        PaletteState.select(0);
        root.loadTrends();
    }

    function loadTrends() {
        if (root.trending && root.online && !trendsProc.running && Date.now() - root.trendsAt > 3600000)
            trendsProc.running = true;
    }

    function own(id) {
        return root.walls.find(w => w.name.startsWith("wallhaven-") && w.name.split(/[-_.]/)[1] === id);
    }

    function trendRows() {
        return !root.online ? [] : root.trends.map(t => {
            const mine = root.own(t.id);
            return { key: "wallhaven:" + t.id, name: t.id + (mine ? "  saved" : ""), path: mine?.path ?? (root.sharp === t.id ? t.full : t.thumb), thumb: t.thumb, kind: "wall", label: t.id, cat: "wallpaper" };
        });
    }

    function untold(path) {
        return root.recolor && path.startsWith("https://") && root.trendHues[path] === undefined;
    }

    function learn(ids, hue) {
        const found = {};
        for (const t of root.trends.filter(x => ids.includes(x.id)))
            found[t.thumb] = found[t.full] = hue;
        root.trendHues = Object.assign({}, root.trendHues, found);
    }

    function untoldIds() {
        return root.trends.filter(t => root.untold(t.thumb)).map(t => t.id);
    }

    function readTrendHues() {
        const ids = root.untoldIds();
        if (!ids.length || trendHuesProc.running)
            return;
        trendHuesProc.command = ["system-manager", "wallhaven", "hues"].concat(ids);
        trendHuesProc.running = true;
    }

    function show() {
        root.trending = false;
        meteredProc.running = true;
        wallsProc.running = true;
        thumbsProc.running = true;
    }

    function act(kind, arg) {
        const w = kind === "wallhaven" ? root.own(arg) : root.walls.find(x => x.name === arg);
        const t = kind === "wallhaven" ? root.trends.find(x => x.id === arg) : null;
        PaletteState.close();
        if (w)
            root.apply(w.path);
        else if (t) {
            root.wanted = t.id;
            PaletteSources.busy("Wallpaper", "downloading");
            root.save();
        }
    }

    function save() {
        const t = root.trends.find(x => x.id === root.wanted);
        if (!t || saveProc.running)
            return;
        saveProc.wallId = t.id;
        saveProc.command = ["system-manager", "wallhaven", "save", t.id, t.full.split(".").pop()];
        saveProc.running = true;
    }

    function apply(path) {
        root.wanted = "";
        Quickshell.execDetached(["system-manager", "theme", "wallpaper", path].concat(root.recolor ? [] : ["--no-recolor"]));
    }

    function wallRows() {
        return root.walls.map(w => ({ key: "wall:" + w.name, name: w.name, path: w.path, thumb: w.thumb, kind: "wall", label: "wallpaper: " + w.name, short: w.name, aliases: ["wall", "background", "bg"], cat: "wallpaper" }));
    }

    function tint(path) {
        const src = root.recolor ? (root.hues[path] ?? root.trendHues[path]) : undefined;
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
        root.readTrendHues();
        Quickshell.execDetached(["sh", "-c", 'src=$(cat "$1/wallpaper-source" 2>/dev/null) || src=; '
            + 'if [ -n "$src" ]; then if [ "$2" = 1 ]; then system-manager theme wallpaper "$src"; else system-manager theme wallpaper "$src" --no-recolor; fi; '
            + 'else mkdir -p "$1" && echo "$2" >"$1/wallpaper-recolor"; fi', "sh", root.stateDir, on ? "1" : "0"]);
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

    Timer {
        id: dwell
        interval: 250
        onTriggered: if (PaletteState.open && !root.metered && root.aim.startsWith("wallhaven:"))
            root.sharp = root.aim.slice(10)
    }

    Process {
        id: meteredProc
        command: ["busctl", "get-property", "org.freedesktop.NetworkManager", "/org/freedesktop/NetworkManager", "org.freedesktop.NetworkManager", "Metered"]
        stdout: StdioCollector {
            onStreamFinished: root.metered = ["u 1", "u 3"].includes(text.trim())
        }
    }

    Process {
        id: trendsProc
        command: ["curl", "-fsS", "--max-time", "15", root.trendApi]
        stdout: StdioCollector {
            id: trendsOut
        }
        onExited: code => {
            try {
                root.trends = JSON.parse(trendsOut.text).data
                    .filter(w => /^[a-z0-9]+$/.test(w.id) && /^https:\/\/w\.wallhaven\.cc\/.+\.(jpg|png)$/.test(w.path) && /^https:\/\/th\.wallhaven\.cc\//.test(w.thumbs.large))
                    .map(w => ({ id: w.id, full: w.path, thumb: w.thumbs.large }));
                root.trendsAt = Date.now();
                root.trendsFailed = false;
                root.readTrendHues();
            } catch (e) {
                root.trendsFailed = true;
            }
        }
    }

    Process {
        id: trendHuesProc
        stdout: SplitParser {
            onRead: line => {
                const [id, hue, sat] = line.split(" ");
                root.learn([id], [Number(hue), Number(sat)]);
            }
        }
        onExited: root.learn(root.untoldIds(), null)
    }

    Process {
        id: saveProc
        property string wallId: ""
        stdout: StdioCollector {
            id: saveOut
        }
        onExited: code => {
            if (root.wanted && root.wanted !== saveProc.wallId)
                return Qt.callLater(root.save);
            PaletteSources.settleSoon();
            if (!root.wanted)
                return;
            if (code === 0)
                return root.apply(saveOut.text.trim());
            root.wanted = "";
            Quickshell.execDetached(["notify-send", "-a", "Wallpaper", "-u", "critical", "Could not download the wallpaper", root.online ? "Wallhaven did not answer" : "No internet connection"]);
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
}
