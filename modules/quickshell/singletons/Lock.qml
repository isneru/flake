pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Singleton {
    id: root

    property bool locked: false
    property double lockedAt: 0
    property string wallpaper: ""
    property bool rise: false
    property bool copy: false
    property bool leaving: false
    property bool dimmed: false
    property double dimmedAt: 0

    readonly property int riseMs: 500
    readonly property int fallMs: 630
    readonly property int grace: 10

    function lock() {
        root.engage(true, true, Date.now());
    }

    function snap() {
        root.engage(false, true, Date.now());
    }

    function engage(rise, copy, at) {
        if (root.locked)
            return;
        root.rise = rise;
        root.copy = copy;
        root.lockedAt = at;
        root.leaving = false;
        root.locked = true;
        root.setHint(true);
        held.setText(`locked ${at}\n`);
        settle.restart();
    }

    function dim() {
        if (root.locked || root.dimmed)
            return;
        root.dimmedAt = Date.now();
        root.dimmed = true;
    }

    function undim() {
        root.dimmed = false;
    }

    Timer {
        id: settle
        interval: root.riseMs + 200
        onTriggered: root.dimmed = false
    }

    readonly property string stateFile: `${Quickshell.env("XDG_RUNTIME_DIR")}/quickshell-lock`

    FileView {
        id: held
        path: root.stateFile
        blockLoading: true
    }

    Timer {
        id: startupLock
        interval: 420
        onTriggered: root.engage(true, false, Date.now())
    }

    Component.onCompleted: {
        const [state, at] = held.text().trim().split(" ");
        if (state === "locked")
            root.engage(false, false, Number(at) || Date.now());
        else if (!state)
            startupLock.start();
    }

    Process {
        running: true
        command: [
            "busctl",
            "get-property",
            "org.freedesktop.login1",
            "/org/freedesktop/login1/session/auto",
            "org.freedesktop.login1.Session",
            "LockedHint"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim().split(/\s+/).pop() === "true") {
                    startupLock.stop();
                    root.engage(false, false, Date.now());
                }
            }
        }
    }

    function setHint(on) {
        Quickshell.execDetached([
            "busctl", "call", "org.freedesktop.login1",
            "/org/freedesktop/login1/session/auto",
            "org.freedesktop.login1.Session", "SetLockedHint", "b", on ? "true" : "false"
        ]);
    }

    function release() {
        if (!root.locked || root.leaving)
            return;
        root.leaving = true;
        fall.start();
    }

    Timer {
        id: fall
        interval: root.fallMs + 40
        onTriggered: root.unlock()
    }

    function unlock() {
        if (!root.locked)
            return;
        fall.stop();
        root.locked = false;
        root.leaving = false;
        root.setHint(false);
        held.setText("unlocked\n");
    }

    FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/quickshell/wallpaper`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.wallpaper = text().trim()
        onLoadFailed: root.wallpaper = ""
    }
}
