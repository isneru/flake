import QtQuick
import Quickshell.Io
import Quickshell.Services.UPower
import "root:/singletons"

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
        command: ["sh", "-c", 'd=$(upower -e | grep -m1 -i battery) && busctl --json=short call org.freedesktop.UPower "$d" org.freedesktop.UPower.Device GetHistory suu charge "$1" 300', "sh", String(root.hours * 3600)]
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
                color: root.pct <= 15 && !root.charging ? Theme.error : root.charging ? Theme.success : Theme.fg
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
            color: Theme.fgMuted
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
            text: root.b ? BareState.batteryHealth() : ""
            color: Theme.fgMuted
        }
    }

    Item {
        id: plot
        x: root.side + 20
        width: root.width - x - root.scale
        height: root.height - axis.height - 6

        function at(v) {
            return 1 + (height - 2) * (1 - v / 100);
        }

        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: 1
            border.color: Theme.border
        }

        Canvas {
            anchors.fill: parent
            property var data: root.history
            property color line: Theme.fg
            property color charge: Theme.success
            property color grid: Theme.border
            onDataChanged: requestPaint()
            onWidthChanged: requestPaint()
            onLineChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const now = Date.now(), from = now - root.hours * 3600000, w = width - 2;
                const x = t => 1 + Math.max(0, (t - from) / (now - from)) * w;
                ctx.strokeStyle = grid;
                ctx.lineWidth = 1;
                for (const v of [25, 50, 75]) {
                    ctx.beginPath();
                    ctx.moveTo(1, Math.round(plot.at(v)) + 0.5);
                    ctx.lineTo(1 + w, Math.round(plot.at(v)) + 0.5);
                    ctx.stroke();
                }
                const pts = data.concat(root.b ? [{ t: now, v: root.pct, state: root.charging ? 1 : 2 }] : []);
                if (pts.length < 1)
                    return;
                for (let i = 0; i < pts.length - 1; i++)
                    if (pts[i].state === 1) {
                        ctx.fillStyle = Mode.alpha(charge, 0.16);
                        ctx.fillRect(x(pts[i].t), 1, x(pts[i + 1].t) - x(pts[i].t), height - 2);
                    }
                ctx.beginPath();
                ctx.moveTo(x(Math.max(from, pts[0].t)), plot.at(pts[0].v));
                for (let i = 1; i < pts.length; i++)
                    ctx.lineTo(x(pts[i].t), plot.at(pts[i].v));
                ctx.strokeStyle = line;
                ctx.lineWidth = 2;
                ctx.lineJoin = "round";
                ctx.stroke();
            }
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
            text: "shaded: charging"
            color: Theme.success
        }
        Label {
            anchors.right: parent.right
            text: "now"
            color: Theme.fgMuted
        }
    }
}
