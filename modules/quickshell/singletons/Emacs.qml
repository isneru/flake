pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property var focused: Wm.api.activeToplevel
    readonly property bool watching: (root.focused?.wayland?.appId ?? "").toLowerCase() === "emacs"
    readonly property int pid: root.watching ? (root.focused?.lastIpcObject?.pid ?? 0) : 0
    readonly property string title: root.watching ? (root.focused?.title ?? "") : ""

    property var state: ({})
    property int retries: 0

    readonly property bool running: root.pid > 0 && root.state.server !== undefined
    readonly property string mode: state.mode ?? ""
    readonly property string message: state.message ?? ""
    readonly property string hint: state.hint ?? ""
    readonly property color modeColor: root.mode === "INSERT" ? Theme.success : root.mode === "SELECT" ? Theme.ansiBrightMagenta : Theme.accent

    onFocusedChanged: {
        if (root.watching)
            Wm.api.refreshToplevels();
    }
    onWatchingChanged: {
        if (root.watching)
            Wm.api.refreshToplevels();
    }
    onPidChanged: {
        root.state = {};
        root.retries = 0;
    }
    onTitleChanged: {
        if (!root.running)
            root.retries = 0;
    }

    function click(what, button) {
        if (!root.running)
            return;
        Quickshell.execDetached(["emacsclient", "--socket-name", root.state.server, "--eval", `(neru-bar-click '${what} '${button === Qt.RightButton ? "right" : "left"})`]);
    }

    LazyLoader {
        id: loader
        active: root.pid > 0
        component: FileView {
            path: root.pid > 0 ? `${Quickshell.env("XDG_RUNTIME_DIR")}/emacs-bar-${root.pid}.json` : ""
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
            onLoaded: root.apply(text())
            onLoadFailed: root.state = {}
        }
    }

    Timer {
        interval: 250
        repeat: true
        running: root.pid > 0 && !root.running && root.retries < 8
        onTriggered: {
            root.retries++;
            loader.active = false;
            loader.active = Qt.binding(() => root.pid > 0);
        }
    }

    function apply(txt) {
        try {
            root.state = JSON.parse(txt);
        } catch (e) {}
    }
}
