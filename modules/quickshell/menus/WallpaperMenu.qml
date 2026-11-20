import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["wall"]
    readonly property var kinds: ["wall"]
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

    function rows(lv) {
        return root.wallRows();
    }

    function rootRows() {
        return root.wallRows();
    }

    function emptyText(lv) {
        return "no match";
    }

    function header(lv) {
        return [{ type: "check", key: "recolor", label: "recolor", on: root.recolor }];
    }

    function headAct(lv, c) {
        if (c.key === "recolor")
            root.setRecolor(!root.recolor);
    }

    function show() {
        wallsProc.running = true;
        thumbsProc.running = true;
    }

    function act(kind, arg) {
        const w = root.walls.find(x => x.name === arg);
        PaletteState.close();
        if (w)
            Quickshell.execDetached(["system-manager", "theme", "wallpaper", w.path].concat(root.recolor ? [] : ["--no-recolor"]));
    }

    function wallRows() {
        return root.walls.map(w => ({ key: "wall:" + w.name, name: w.name, path: w.path, thumb: w.thumb, kind: "wall", label: "wallpaper: " + w.name, short: w.name, aliases: ["wall", "background", "bg"], cat: "wallpaper" }));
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
}
