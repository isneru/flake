import QtQuick
import "root:/singletons"

Column {
    id: root

    readonly property int side: Math.round(Mode.barFont * 13)
    readonly property int scale: Math.round(Mode.barFont * 5)
    readonly property int plotH: Math.round(Mode.barFont * 6)
    readonly property real peak: Math.max(125000, ...Net.history.map(h => Math.max(h.rx, h.tx))) * 1.15

    spacing: 20

    Component.onCompleted: Net.watching = true
    Component.onDestruction: Net.watching = false

    function at(v) {
        return 1 + (plotH - 2) * (1 - Math.min(v, peak) / peak);
    }

    component Label: Text {
        color: Theme.fg
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
        elide: Text.ElideRight
    }

    component Result: Column {
        id: res
        property string title
        property string value
        property string sub
        property color tint: Theme.fg
        width: (root.width - 40) / 3
        spacing: 2

        Label {
            text: res.title
            color: Theme.fgMuted
        }
        Label {
            width: parent.width
            text: res.value
            font.pixelSize: Math.round(Mode.barFont * 1.6)
            color: res.tint
        }
        Label {
            width: parent.width
            visible: text !== ""
            text: res.sub
            color: Theme.fgMuted
        }
    }

    Row {
        width: parent.width
        spacing: 20

        Column {
            width: root.side
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Label {
                text: Net.iface || "no connection"
                color: Theme.fgMuted
            }
            Label {
                text: Net.fmtRate(Net.rxRate)
                font.pixelSize: Math.round(Mode.barFont * 2.2)
                color: Theme.info
            }
            Label {
                text: "down, " + Net.fmtRate(Net.txRate) + " up"
                color: Theme.fgMuted
            }
        }

        Item {
            width: parent.width - root.side - 20
            height: root.plotH

            Rectangle {
                id: frame
                width: parent.width - root.scale
                height: parent.height
                color: "transparent"
                border.width: 1
                border.color: Theme.border

                Canvas {
                    anchors.fill: parent
                    property var data: Net.history
                    property color down: Theme.info
                    property color up: Theme.fgDim
                    property color grid: Theme.border
                    onDataChanged: requestPaint()
                    onWidthChanged: requestPaint()

                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        const w = width - 2, step = w / 59;
                        const x = i => 1 + w - (data.length - 1 - i) * step;
                        ctx.strokeStyle = grid;
                        ctx.lineWidth = 1;
                        ctx.beginPath();
                        ctx.moveTo(1, Math.round(root.at(root.peak / 1.15 / 2)) + 0.5);
                        ctx.lineTo(1 + w, Math.round(root.at(root.peak / 1.15 / 2)) + 0.5);
                        ctx.stroke();
                        if (data.length < 2)
                            return;
                        const line = (field, color, fill) => {
                            ctx.beginPath();
                            for (let i = 0; i < data.length; i++)
                                i ? ctx.lineTo(x(i), root.at(data[i][field])) : ctx.moveTo(x(i), root.at(data[i][field]));
                            if (fill) {
                                ctx.lineTo(x(data.length - 1), height - 1);
                                ctx.lineTo(x(0), height - 1);
                                ctx.closePath();
                                ctx.fillStyle = Mode.alpha(color, 0.14);
                                ctx.fill();
                                ctx.beginPath();
                                for (let i = 0; i < data.length; i++)
                                    i ? ctx.lineTo(x(i), root.at(data[i][field])) : ctx.moveTo(x(i), root.at(data[i][field]));
                            }
                            ctx.strokeStyle = color;
                            ctx.lineWidth = 2;
                            ctx.lineJoin = "round";
                            ctx.stroke();
                        };
                        line("rx", down, true);
                        line("tx", up, false);
                    }
                }

                Row {
                    x: 8
                    y: 4
                    spacing: 14
                    Label {
                        text: "download"
                        color: Theme.info
                    }
                    Label {
                        text: "upload"
                        color: Theme.fgDim
                    }
                }
            }

            Repeater {
                model: [root.peak / 1.15 / 2, root.peak / 1.15]
                Label {
                    required property real modelData
                    x: frame.width + 8
                    y: Math.round(root.at(modelData) - height / 2)
                    text: Net.fmtRate(modelData)
                    color: Theme.fgMuted
                }
            }
        }
    }

    Item {
        x: root.side + 20
        width: parent.width - x - root.scale
        height: Mode.barFont + 4

        Label {
            text: "a minute ago"
            color: Theme.fgMuted
        }
        Label {
            anchors.right: parent.right
            text: "now"
            color: Theme.fgMuted
        }
    }

    Row {
        width: parent.width
        spacing: 20

        Result {
            title: "ping"
            value: Net.pinging ? "running" : Net.pingMs >= 0 ? Net.pingMs + " ms" : "not run"
            sub: !Net.pinging && Net.pingLoss >= 0 ? Net.pingLoss + "% packet loss" : ""
            tint: Net.pinging || Net.pingMs < 0 ? Theme.fgMuted : Net.pingLoss > 0 || Net.pingMs > 150 ? Theme.warning : Theme.fg
        }
        Result {
            title: "speed test"
            value: Net.testing ? "running" : Net.downMbps > 0 ? Net.downMbps.toFixed(1) + " Mb/s" : "not run"
            sub: !Net.testing && Net.downMbps > 0 ? "download" : ""
            tint: Net.testing || Net.downMbps <= 0 ? Theme.fgMuted : Theme.fg
        }
        Result {
            title: "dns"
            readonly property var preset: Net.dnsPresets.find(p => p.servers !== "" && p.servers === Net.dns) ?? null
            value: Net.dnsBusy ? "switching" : preset ? preset.label.toLowerCase() : Net.dns ? "automatic" : "unknown"
            sub: Net.dnsBusy ? "to " + Net.dnsBusy.toLowerCase() : (Net.dns ?? "").split(",").join(", ")
            tint: Net.dnsBusy ? Theme.fgMuted : Theme.fg
        }
    }
}
