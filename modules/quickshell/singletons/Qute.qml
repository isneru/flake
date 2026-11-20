pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Singleton {
    id: root

    readonly property bool vela: Hyprland.activeToplevel?.wayland?.appId === "vela"
    readonly property string appId: vela ? "vela" : "org.qutebrowser.qutebrowser"

    property var quteState: ({})
    property var velaState: ({})
    readonly property var state: vela ? velaState : quteState
    property var queue: []

    readonly property bool running: state.running === true
    readonly property string mode: state.mode ?? "normal"
    readonly property string modeName: {
        switch (mode) {
        case "caret":
            return state.selection ? "SELECT" : "CARET";
        case "yesno":
            return "PROMPT";
        case "set_mark":
        case "jump_mark":
            return "MARK";
        case "record_macro":
        case "run_macro":
            return "MACRO";
        }
        return mode.toUpperCase();
    }
    readonly property string url: state.url ?? ""
    readonly property string keys: state.keys ?? ""
    readonly property var match: state.match ?? null
    readonly property var scroll: state.scroll ?? null
    readonly property bool loading: state.loading === true

    readonly property string scrollLabel: {
        if (scroll === null)
            return "???";
        if (scroll <= 0)
            return "top";
        if (scroll >= 100)
            return "bot";
        return `${String(scroll).padStart(2, "0")}%`;
    }

    readonly property color modeColor: {
        switch (mode) {
        case "insert":
            return Theme.success;
        case "caret":
            return Theme.ansiBrightMagenta;
        case "passthrough":
            return Theme.info;
        case "command":
        case "hint":
        case "prompt":
        case "yesno":
            return Theme.warning;
        }
        return Theme.accent;
    }

    readonly property color urlColor: {
        switch (state.urlType) {
        case "success_https":
            return Theme.ansiGreen;
        case "success":
        case "warn":
            return Theme.ansiYellow;
        case "error":
            return Theme.ansiRed;
        case "hover":
            return Theme.ansiBlue;
        }
        return Theme.fg;
    }

    function elide(text, max) {
        return text.length > max ? text.slice(0, max - 1) + "…" : text;
    }

    function send(command) {
        if (!state.socket)
            return;
        queue = queue.concat([command]);
        if (sock.connected)
            drain();
        else
            sock.connected = true;
    }

    function drain() {
        for (const command of queue)
            sock.write(JSON.stringify({
                args: [command],
                target_arg: null,
                protocol_version: 1
            }) + "\n");
        queue = [];
        sock.flush();
        sock.connected = false;
    }

    Socket {
        id: sock
        path: root.state.socket ?? ""
        onConnectionStateChanged: {
            if (connected)
                root.drain();
        }
        onError: root.queue = []
    }

    FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/quickshell/qute.json`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.quteState = JSON.parse(text());
            } catch (e) {}
        }
        onLoadFailed: root.quteState = {}
    }

    FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/quickshell/vela.json`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.velaState = JSON.parse(text());
            } catch (e) {}
        }
        onLoadFailed: root.velaState = {}
    }
}
