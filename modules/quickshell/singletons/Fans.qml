pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Singleton {
    id: root

    property string mode: "auto"
    property int rpm1: 0
    property int rpm2: 0
    property int temp: 0
    property bool full: false
    property bool gaming: false
    property var history: []
    property string hp: ""
    property string core: ""

    readonly property int span: 150
    readonly property int hot: 85
    readonly property string modeFile: Quickshell.env("XDG_RUNTIME_DIR") + "/fan-mode"
    readonly property var modes: [
        ["quiet", "quiet", "fans on automatic and power saver, games leave both alone"],
        ["auto", "automatic", "full speed when a game runs hot"],
        ["full", "full speed", "fans at full speed until you change it"]
    ]
    readonly property bool watching: PaletteState.open && PaletteState.level.key === "fans"
    readonly property int rpm: Math.max(root.rpm1, root.rpm2)

    function set(m) {
        if (root.modes.findIndex(x => x[0] === m) < 0 || !root.hp)
            return;
        root.mode = m;
        modeView.setText(m + "\n");
        Quickshell.execDetached(["sh", "-c", 'case "$1" in '
            + 'quiet) systemctl --user stop gamefan.service; echo 2 >"$2"; powerprofilesctl set power-saver ;; '
            + 'full) systemctl --user stop gamefan.service; echo 0 >"$2" ;; '
            + 'auto) echo 2 >"$2"; gamemoded -s | grep -q "is active" && { powerprofilesctl set performance; systemctl --user start gamefan.service; } ;; '
            + 'esac', "sh", m, root.hp + "/pwm1_enable"]);
    }

    FileView {
        id: modeView
        path: root.modeFile
        printErrors: false
        onLoaded: {
            const m = text().trim();
            if (root.modes.findIndex(x => x[0] === m) >= 0)
                root.mode = m;
        }
    }

    Process {
        running: true
        command: ["sh", "-c", 'for h in /sys/class/hwmon/hwmon*; do n=$(cat "$h/name"); case "$n" in hp|coretemp) echo "$n $h" ;; esac; done']
        stdout: StdioCollector {
            onStreamFinished: {
                for (const l of text.split("\n")) {
                    const [name, dir] = l.split(" ");
                    if (name === "hp")
                        root.hp = dir;
                    else if (name === "coretemp")
                        root.core = dir;
                }
            }
        }
    }

    FileView {
        id: fan1
        path: root.hp ? root.hp + "/fan1_input" : ""
        onLoaded: root.rpm1 = parseInt(text()) || 0
    }
    FileView {
        id: fan2
        path: root.hp ? root.hp + "/fan2_input" : ""
        printErrors: false
        onLoaded: root.rpm2 = parseInt(text()) || 0
    }
    FileView {
        id: pwm
        path: root.hp ? root.hp + "/pwm1_enable" : ""
        onLoaded: root.full = text().trim() === "0"
    }
    FileView {
        id: coreTemp
        path: root.core ? root.core + "/temp1_input" : ""
        onLoaded: root.temp = Math.round((parseInt(text()) || 0) / 1000)
    }

    Timer {
        interval: 2000
        running: root.hp !== ""
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            fan1.reload();
            fan2.reload();
            pwm.reload();
            coreTemp.reload();
            if (root.watching)
                gameProc.running = true;
            if (root.temp > 0)
                root.history = root.history.slice(-(root.span - 1)).concat([{ t: root.temp, r: root.rpm, full: root.full }]);
        }
    }

    Process {
        id: gameProc
        command: ["sh", "-c", 'gamemoded -s 2>/dev/null | grep -q "is active" && echo gaming']
        stdout: StdioCollector {
            onStreamFinished: root.gaming = text.trim() === "gaming"
        }
    }
}
