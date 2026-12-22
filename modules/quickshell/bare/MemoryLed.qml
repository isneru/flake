import QtQuick
import Quickshell.Io
import "root:/singletons"
import "root:/components"

Column {
    id: root

    property real total: 0
    property real used: 0
    property var apps: []
    readonly property var tones: [Theme.ansiBlue, Theme.ansiGreen, Theme.ansiMagenta, Theme.ansiCyan, Theme.ansiYellow, Theme.ansiRed]
    readonly property real shown: apps.reduce((a, x) => a + x.kb, 0)
    readonly property real fit: shown > used && shown > 0 ? used / shown : 1
    readonly property var parts: {
        if (!total)
            return [];
        const out = [];
        let at = 0;
        apps.forEach((x, i) => {
            const w = x.kb * fit / total;
            out.push({ key: x.name, name: x.name, kb: x.kb, start: at, end: at + w, color: tones[i % tones.length], density: 0.55, gain: 1 });
            at += w;
        });
        const rest = Math.max(0, used / total - at);
        out.push({ key: "other", name: "other", kb: rest * total, start: at, end: at + rest, color: Theme.fgDim, density: 0.4, gain: 0.7 });
        return out;
    }

    spacing: 10

    function gb(kb) {
        return kb >= 1048576 ? (kb / 1048576).toFixed(1) + " GB" : Math.round(kb / 1024) + " MB";
    }

    component Label: Text {
        color: Theme.fg
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
        elide: Text.ElideRight
    }

    Timer {
        interval: 2000
        running: root.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            meminfo.reload();
            ps.running = true;
        }
    }

    FileView {
        id: meminfo
        path: "/proc/meminfo"
        onLoaded: {
            const m = {};
            for (const l of text().split("\n")) {
                const p = l.split(/:\s+/);
                if (p.length === 2)
                    m[p[0]] = parseInt(p[1]);
            }
            root.total = m.MemTotal ?? 0;
            root.used = (m.MemTotal ?? 0) - (m.MemAvailable ?? 0);
        }
    }

    Process {
        id: ps
        command: ["ps", "-eo", "comm=,rss="]
        stdout: StdioCollector {
            onStreamFinished: {
                const sum = {};
                for (const l of text.trim().split("\n")) {
                    const m = /^(.*\S)\s+(\d+)$/.exec(l.trim());
                    const name = m ? m[1].replace(/^\./, "").replace(/-wra(p(p(ed?)?)?)?$/, "") : "";
                    if (name && name !== "ps")
                        sum[name] = (sum[name] ?? 0) + parseInt(m[2]);
                }
                root.apps = Object.keys(sum).map(k => ({ name: k, kb: sum[k] })).sort((a, b) => b.kb - a.kb).slice(0, 6);
            }
        }
    }

    Item {
        width: parent.width
        height: Mode.barFont + 2

        Label {
            text: "memory"
            color: Theme.fgMuted
        }
        Label {
            anchors.right: parent.right
            text: `${root.gb(root.used)} of ${root.gb(root.total)} used`
            color: Theme.fgMuted
        }
    }

    Led {
        id: led
        width: parent.width
        rows: 10
        segments: root.parts
    }

    Grid {
        width: parent.width
        columns: 4
        columnSpacing: 20
        rowSpacing: 6

        Repeater {
            model: root.parts.length

            Item {
                id: entry
                required property int index
                readonly property var part: root.parts[index] ?? ({})
                width: (root.width - 60) / 4
                height: Mode.barFont + 4
                opacity: led.hot === "" || led.hot === part.key ? 1 : 0.45

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8
                    height: 8
                    color: entry.part.color ?? Theme.fgDim
                }
                Label {
                    x: 16
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 16 - size.width - 8
                    text: entry.part.name ?? ""
                }
                Label {
                    id: size
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.gb(entry.part.kb ?? 0)
                    color: Theme.fgMuted
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: led.hot = entry.part.key
                    onExited: led.hot = ""
                }
            }
        }
    }
}
