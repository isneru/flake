pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io

Singleton {
    id: root

    property var mouse: null
    property var headset: null
    property bool mouseAsleep: false
    readonly property var earbuds: {
        const d = Bluetooth.devices.values.find(x => x.connected && x.batteryAvailable && x.icon.startsWith("audio-"));
        return d ? { level: Math.round(d.battery * 100), charging: false, asleep: false } : null;
    }

    function parse(text, prev) {
        const [level, charging] = text.trim().split(" ");
        if (level === "sleep")
            return prev ? Object.assign({}, prev, { asleep: true, charging: false }) : null;
        if (level === "-")
            return null;
        if (!level)
            return prev;
        return { level: Number(level), charging: charging === "1", asleep: false };
    }

    function refresh() {
        mouseRead.running = true;
    }

    Process {
        id: mouseRead
        running: true
        command: ["system-manager", "mouse", "battery"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.mouseAsleep = text.trim() === "sleep";
                root.mouse = root.parse(text, root.mouse);
                mouseWake.running = root.mouseAsleep;
            }
        }
    }

    Process {
        id: mouseWake
        command: ["system-manager", "mouse", "wait"]
        onExited: code => {
            if (code === 0 && root.mouseAsleep)
                plugged.restart();
        }
    }

    Timer {
        interval: 60000
        running: !mouseWake.running
        repeat: true
        onTriggered: root.refresh()
    }

    Timer {
        id: plugged
        interval: 1500
        onTriggered: root.refresh()
    }

    Process {
        running: true
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=hidraw"]
        stdout: SplitParser {
            onRead: line => {
                if (/\b(add|remove)\b.*:1038:/.test(line))
                    plugged.restart();
            }
        }
    }

    FileView {
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/headset-mute/battery"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const t = text();
            if (t !== "")
                root.headset = root.parse(t, root.headset);
        }
    }
}
