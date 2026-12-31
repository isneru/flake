import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["theme", "font"]
    readonly property var kinds: ["theme", "font"]
    readonly property string home: Quickshell.env("HOME")
    property var palettes: ({})
    property string pendingTheme: ""
    property var fonts: []
    property string fontOverride: ""
    property string fontDefault: ""
    property string pendingFont: ""

    function rows(lv) {
        return lv.key === "theme" ? root.themeRows() : root.fontRows();
    }

    function rootRows() {
        return root.themeRows().concat(root.fontRows());
    }

    function busy(lv) {
        return lv.key === "theme" ? palettesProc.running : fontsProc.running;
    }

    function emptyText(lv) {
        return "no match";
    }

    function show() {
        if (!Object.keys(root.palettes).length)
            palettesProc.running = true;
        fontsProc.running = true;
    }

    function enter(lv) {
        const S = PaletteState;
        if (lv.key === "theme") {
            palettesProc.running = true;
            S.selKey = "theme:" + (Theme.loaded.theme ?? "");
        } else {
            fontsProc.running = true;
            S.selKey = "font:" + root.fontOverride;
        }
        S.sel = Math.max(0, S.items.findIndex(x => x.key === S.selKey));
    }

    function act(kind, arg) {
        if (kind === "theme") {
            if (arg !== Theme.loaded.theme) {
                root.pendingTheme = arg;
                themeGiveUp.restart();
            }
            Quickshell.execDetached(["system-manager", "theme", arg]);
            return;
        }
        const want = arg || root.fontDefault;
        root.fontOverride = arg;
        if (want && want !== Theme.loaded.mono) {
            root.pendingFont = want;
            fontGiveUp.restart();
        }
        Quickshell.execDetached(["system-manager", "theme", "font", arg || "default"]);
    }

    function themeRows() {
        const cur = Theme.loaded.theme ?? "";
        return Object.keys(root.palettes).sort().map(n => ({ key: "theme:" + n, name: n, kind: "theme", label: "theme: " + n, short: n, aliases: ["colours", "colors", "scheme"], cat: "theme", box: "radio", on: n === cur }));
    }

    function fontRows() {
        const def = { key: "font:", name: root.fontDefault, kind: "font", label: "font: theme default", short: "theme default", aliases: ["typeface", "reset"], cat: "font",
            box: "radio", on: !root.fontOverride, tint: { detail: "named" }, detail: root.fontDefault.replace(/ Nerd Font Mono$/, "") };
        return [def].concat(root.fonts.map(f => {
            const n = f.replace(/ Nerd Font Mono$/, "");
            return { key: "font:" + f, name: f, kind: "font", label: "font: " + n, short: n, aliases: ["typeface"], cat: "font", box: "radio", on: root.fontOverride === f };
        }));
    }

    function syncPreview() {
        const cur = PaletteState.open ? PaletteState.current : null;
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
}
