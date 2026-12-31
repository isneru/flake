import QtQuick
import Quickshell.Io
import Quickshell.Services.UPower
import "root:/singletons"
import "root:/components"

Item {
    id: root

    readonly property var b: BareState.battery
    readonly property int pct: b ? Math.round(b.percentage * 100) : 0
    readonly property bool charging: b?.state === UPowerDeviceState.Charging
    readonly property bool full: b?.state === UPowerDeviceState.FullyCharged
    readonly property real hours: 6
    property var history: []
    readonly property int side: Math.round(Mode.barFont * 13)
    readonly property int scale: Math.round(Mode.barFont * 3)
    readonly property int slots: 72
    readonly property var bins: {
        const now = Date.now(), from = now - hours * 3600000, step = (now - from) / slots;
        const pts = history.concat(b ? [{ t: now, v: pct, state: charging ? 1 : 2 }] : []);
        const out = [];
        let j = -1;
        for (let k = 0; k < slots; k++) {
            const end = from + (k + 1) * step;
            while (j + 1 < pts.length && pts[j + 1].t <= end)
                j++;
            out.push(j < 0 ? null : { v: pts[j].v, charging: pts[j].state === 1 });
        }
        return out;
    }

    implicitHeight: Math.round(Mode.barFont * 11)

    component Label: Text {
        color: Theme.fg
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
        elide: Text.ElideRight
    }

    Process {
        running: true
        command: ["sh", "-c", 'd=$(upower -e | grep -m1 -i battery) && busctl --json=short call org.freedesktop.UPower "$d" org.freedesktop.UPower.Device GetHistory suu charge "$1" 2016', "sh", String(7 * 86400)]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.history = JSON.parse(text).data[0].filter(e => e[2] !== 0).map(e => ({ t: e[0] * 1000, v: e[1], state: e[2] })).sort((a, b) => a.t - b.t);
                } catch (e) {
                    root.history = [];
                }
            }
        }
    }

    Column {
        width: root.side
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Label {
            text: "battery"
            color: Theme.fgMuted
        }
        Row {
            spacing: 6
            Label {
                id: num
                text: root.b ? root.pct : "-"
                font.pixelSize: Math.round(Mode.barFont * 2.2)
                color: root.pct <= 15 && !root.charging ? Theme.error : root.charging ? Theme.success : Theme.number
            }
            Label {
                anchors.baseline: num.baseline
                text: "%"
                color: Theme.fgMuted
            }
        }
        Label {
            width: parent.width
            text: !root.b ? "no battery" : root.full ? "full, on power" : root.charging ? "charging" + (root.b.timeToFull > 0 ? ", full in " + BareState.mins(root.b.timeToFull) : "")
                : root.b.timeToEmpty > 0 ? BareState.mins(root.b.timeToEmpty) + " left" : "on battery"
            color: root.charging ? Theme.success : Theme.fgMuted
        }
        Label {
            visible: !!root.b && Math.abs(root.b.changeRate) > 0.05
            text: root.b ? Math.abs(root.b.changeRate).toFixed(1) + " W " + (root.charging ? "in" : "draw") : ""
            color: Theme.number
        }
        Label {
            visible: !!root.b && root.b.energyCapacity > 0
            text: root.b ? root.b.energy.toFixed(1) + " of " + root.b.energyCapacity.toFixed(1) + " Wh" : ""
            color: Theme.fgMuted
        }
        Label {
            width: parent.width
            visible: text !== ""
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            text: root.b ? BareState.batteryHealth().replace(/ /g, "\u00a0").replace(/,\u00a0/g, ", ") : ""
            color: Theme.fgMuted
        }
    }

    Item {
        id: plot
        x: root.side + 20
        width: root.width - x - root.scale
        height: root.height - axis.height - 6

        function at(v) {
            return dots.at(v);
        }

        LedPlot {
            id: dots
            width: parent.width
            rows: Math.floor(plot.height / cell)
            slots: root.slots
            data: root.bins
            field: "v"
            tint: Theme.fg
            tintOf: d => d.charging ? Theme.success : Theme.fg
        }

        Repeater {
            model: [25, 50, 75, 100]
            Label {
                required property int modelData
                x: plot.width + 8
                y: Math.round(plot.at(modelData) - height / 2)
                text: modelData + "%"
                color: Theme.fgMuted
            }
        }
    }

    Item {
        id: axis
        x: plot.x
        y: plot.height + 6
        width: plot.width
        height: Mode.barFont + 4

        Label {
            text: root.hours + " hours ago"
            color: Theme.fgMuted
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.history.some(e => e.state === 1)
            text: "charging"
            color: Theme.success
        }
        Label {
            anchors.right: parent.right
            text: "now"
            color: Theme.fgMuted
        }
    }
}
