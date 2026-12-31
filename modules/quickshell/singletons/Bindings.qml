pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var groups: root.common

    readonly property var extra: [
        {
            title: "INSIDE A MENU",
            items: [
                ["ESC", "Close it"],
                ["UP / DOWN", "Move the selection"],
                ["CTRL+N / CTRL+P", "Move the selection"],
                ["ENTER", "Pick the selection"],
                ["SHIFT+ENTER", "Use what you typed"],
                ["TAB", "Complete to the selection"],
                ["TAB", "In share files, jump between the files and the devices"],
                ["TAB", "In wallpaper, switch between yours and the trending ones"],
                ["UP", "From the top row, reach the controls above the list"],
                ["LEFT / RIGHT", "Step a control, or a volume by 5%"],
                ["RIGHT", "Open a submenu, or add arguments to a command"],
                ["CTRL+ENTER", "Toggle a switch row, or mark a file"]
            ]
        },
        {
            title: "MENU PREFIXES",
            items: [
                [">", "Commands"],
                [":", "Shell command line"],
                ["=", "Calculator"],
                ["?", "Search the web"],
                ["@", "Windows"]
            ]
        },
        {
            title: "MENU ROWS",
            items: [
                ["SHIFT+ENTER", "On an app, open a new window"],
                ["SHIFT+ENTER", "On a song, play it next"],
                ["SHIFT+ENTER", "On a command, run it in a terminal"]
            ]
        },
        {
            title: "CALCULATOR",
            items: [
                ["NAME = EXPR", "Store a variable"],
                ["_", "The last result"]
            ]
        },
        {
            title: "OVERVIEW",
            items: [
                ["ARROWS", "Select a window"],
                ["SHIFT+LEFT / RIGHT", "Move the column"],
                ["SHIFT+UP / DOWN", "Send to a workspace"],
                ["ENTER", "Focus it"],
                ["ESC", "Close"]
            ]
        },
        {
            title: "DIALOGS",
            items: [
                ["ENTER", "Allow, or share"],
                ["TAB", "Remember the answer"],
                ["R", "Share a region instead"],
                ["ESC", "Deny"]
            ]
        },
        {
            title: "SCREENSHOT EDITOR",
            items: [
                ["ENTER / CTRL+C", "Copy"],
                ["CTRL+S", "Save"],
                ["CTRL+Z", "Undo"],
                ["ARROWS", "Nudge the area, CTRL for 10px, SHIFT to resize"],
                ["SCROLL", "Pen size"],
                ["ESC", "Close"]
            ]
        },
        {
            title: "EMACS",
            items: [
                ["CTRL+?", "Shortcuts of the tool you are in"],
                ["CTRL+K CTRL+S", "Search every shortcut"],
                ["CTRL+SHIFT+P", "Commands"],
                ["CTRL+J", "Terminal"],
                ["F5", "Run the Java program"]
            ]
        },
        {
            title: "PHONE CALLS",
            items: [
                ["ENTER", "Answer"],
                ["M", "Mute"],
                ["0-9 * #", "Send keypad tones"],
                ["X", "Hang up"],
                ["ESC", "Decline, or hide"]
            ]
        },
        {
            title: "TRANSFERS",
            items: [
                ["ENTER", "Accept, or open"],
                ["F", "Show in yazi"],
                ["Y", "Copy the path"],
                ["C", "Copy the file, text or link"],
                ["S", "Move to the shelf"],
                ["T", "Trust the sender"],
                ["X", "Cancel"],
                ["ESC", "Decline, hide or close"]
            ]
        }
    ]

    readonly property var common: root.extra.filter(g => !Wm.canvas || g.title !== "OVERVIEW")

    readonly property var mods: [[64, "SUPER"], [4, "CTRL"], [8, "ALT"], [1, "SHIFT"]]
    readonly property var names: ({
            "mouse:272": "left-drag",
            "mouse:273": "right-drag",
            "mouse_down": "wheel",
            "mouse_up": "wheel",
            "ESCAPE": "ESC",
            "PERIOD": ".",
            "COMMA": ",",
            "plus": "+",
            "minus": "-"
        })
    readonly property var families: [[["UP", "DOWN", "LEFT", "RIGHT"], "ARROWS"], [["H", "J", "K", "L"], "HJKL"], [["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"], "1…0"]]

    function refresh(): void {
        reader.running = true;
    }

    function collapse(keys) {
        let out = keys.slice();
        for (const [set, name] of root.families) {
            if (!set.every(k => out.includes(k)))
                continue;
            const at = Math.min(...set.map(k => out.indexOf(k)));
            out = out.filter(k => !set.includes(k));
            out.splice(at, 0, name);
        }
        return out;
    }

    function format(combos) {
        const byMods = [];
        for (const c of combos) {
            let m = byMods.find(x => x.mods === c.mods);
            if (!m) {
                m = { mods: c.mods, keys: [] };
                byMods.push(m);
            }
            if (!m.keys.includes(c.key))
                m.keys.push(c.key);
        }
        return byMods.map(m => m.mods + root.collapse(m.keys).join(" / ")).join(" / ");
    }

    function parse(text) {
        let binds;
        try {
            binds = JSON.parse(text);
        } catch (e) {
            return;
        }
        const groups = [];
        for (const b of binds) {
            if (!b.has_description)
                continue;
            const [title, label, keys] = b.description.split("\t");
            if (!label)
                continue;
            let g = groups.find(x => x.title === title);
            if (!g) {
                g = { title: title, rows: [] };
                groups.push(g);
            }
            let r = g.rows.find(x => x.label === label);
            if (!r) {
                r = { label: label, keys: keys ?? "", combos: [] };
                g.rows.push(r);
            }
            r.combos.push({
                mods: root.mods.filter(([bit]) => b.modmask & bit).map(([, n]) => n + "+").join(""),
                key: root.names[b.key] ?? String(b.key).toUpperCase()
            });
        }
        root.groups = groups.map(g => ({
                    title: g.title,
                    items: g.rows.map(r => [r.keys || root.format(r.combos), r.label])
                })).concat(root.common);
    }

    Component.onCompleted: root.refresh()

    Process {
        id: reader
        command: Wm.canvas ? ["cat", (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/driftwm/cheats.json"] : ["hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: root.parse(text)
        }
    }
}
