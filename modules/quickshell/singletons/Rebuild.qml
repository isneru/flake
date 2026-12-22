pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Singleton {
    id: root

    readonly property string dir: Quickshell.env("XDG_RUNTIME_DIR") + "/rebuild"
    property var st: ({})
    property bool unseen: false
    property double now: Date.now()

    readonly property string phase: st.phase ?? ""
    readonly property bool busy: ["evaluating", "building", "password", "activating"].includes(phase)
    readonly property bool canStop: phase === "evaluating" || phase === "building"
    readonly property bool failed: phase === "failed" || phase === "stopped"
    readonly property int done: (st.built ?? 0) + (st.fetched ?? 0)
    readonly property int total: (st.builds ?? 0) + (st.fetches ?? 0)
    readonly property real fraction: phase === "done" || phase === "activating" ? 1 : total > 0 ? done / total : 0
    readonly property int percent: Math.floor(100 * fraction)
    readonly property double elapsed: st.started ? ((st.ended ?? (busy ? now : st.started)) - st.started) / 1000 : 0

    function clock(s) {
        const m = Math.floor(s / 60);
        const sec = Math.floor(s % 60);
        return m > 0 ? `${m}m ${sec}s` : `${sec}s`;
    }

    function bytes(n) {
        if (n < 1024 * 1024)
            return Math.round(n / 1024) + " KB";
        if (n < 1024 * 1024 * 1024)
            return (n / (1024 * 1024)).toFixed(1) + " MB";
        return (n / (1024 * 1024 * 1024)).toFixed(1) + " GB";
    }

    readonly property string summary: {
        switch (phase) {
        case "evaluating": return "evaluating the flake";
        case "building": return total > 0 ? `building, ${done} of ${total} done` : "building";
        case "password": return "waiting for your password";
        case "activating": return "activating";
        case "done": return `switched to generation ${st.generation ?? "?"} in ${clock(elapsed)}`;
        case "failed": return `failed after ${clock(elapsed)}`;
        case "stopped": return "stopped";
        default: return "";
        }
    }

    function start() {
        if (root.busy)
            return;
        root.unseen = false;
        root.now = Date.now();
        root.st = { phase: "password", started: Date.now() };
        Quickshell.execDetached(["systemd-run", "--user", "--unit=rebuild", "--collect", "--quiet", "system-manager", "rebuild"]);
    }

    function stop() {
        if (root.canStop)
            Quickshell.execDetached(["systemctl", "--user", "stop", "rebuild"]);
    }

    function openLog() {
        Menu.spawn(["kitty", "-e", "nvim", "+", root.dir + "/log"]);
    }

    function apply(txt) {
        try {
            const next = JSON.parse(txt);
            if (root.st.started && (next.started ?? 0) < root.st.started - 2000)
                return;
            if (root.busy && !["evaluating", "building", "password", "activating"].includes(next.phase)
                    && !(PaletteState.open && PaletteState.level.key === "rebuild"))
                root.unseen = true;
            root.st = next;
        } catch (e) {}
    }

    FileView {
        id: file
        path: root.dir + "/state.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.apply(text())
    }

    Timer {
        running: root.unseen && root.phase === "done"
        interval: 8000
        onTriggered: root.unseen = false
    }

    Timer {
        running: true
        repeat: true
        interval: root.busy ? 250 : 3000
        onTriggered: {
            root.now = Date.now();
            file.reload();
        }
    }
}
