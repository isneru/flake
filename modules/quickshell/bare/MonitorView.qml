import QtQuick
import "root:/singletons"

Column {
    id: root

    readonly property int side: Math.round(Mode.barFont * 13)
    readonly property int scale: Math.round(Mode.barFont * 6)
    readonly property int plotH: Math.round(Mode.barFont * 5.5)
    readonly property real netMax: Math.max(1, ...Sensors.history.map(h => Math.max(h.down, h.up)))

    spacing: 22

    Component.onCompleted: {
        Sensors.watchers++;
        Sensors.procWatchers++;
    }
    Component.onDestruction: {
        Sensors.watchers--;
        Sensors.procWatchers--;
    }

    function rate(mb) {
        return mb >= 1 ? mb.toFixed(1) + " MB/s" : Math.round(mb * 1024) + " KB/s";
    }

    component Label: Text {
        color: Theme.fg
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
        elide: Text.ElideRight
    }

    component Readout: Column {
        id: ro
        property string title
        property string value
        property string unit
        property string sub
        property color tint: Theme.fg
        width: root.side
        spacing: 2

        Label {
            text: ro.title
            color: Theme.fgMuted
        }
        Row {
            spacing: 6
            Label {
                id: num
                text: ro.value
                font.pixelSize: Math.round(Mode.barFont * 2.2)
                color: ro.tint
            }
            Label {
                anchors.baseline: num.baseline
                text: ro.unit
                color: Theme.fgMuted
            }
        }
        Label {
            width: parent.width
            visible: text !== ""
            text: ro.sub
            color: Theme.fgMuted
        }
    }

    component Chart: Item {
        id: chart
        property var series: []
        property real peak: 100
        property var ticks: []
        property string unit: ""
        width: parent.width - root.side - 20
        height: root.plotH

        function at(v) {
            return 1 + (height - 2) * (1 - Math.min(v, peak) / peak);
        }

        Rectangle {
            id: frame
            width: parent.width - root.scale
            height: parent.height
            color: "transparent"
            border.width: 1
            border.color: Theme.border

            Canvas {
                anchors.fill: parent
                property var data: Sensors.history
                property real peak: chart.peak
                property color grid: Theme.border
                onDataChanged: requestPaint()
                onPeakChanged: requestPaint()
                onWidthChanged: requestPaint()

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    const w = width - 2, step = w / 59;
                    const x = i => 1 + w - (data.length - 1 - i) * step;
                    ctx.strokeStyle = grid;
                    ctx.lineWidth = 1;
                    for (const t of chart.ticks.slice(0, -1)) {
                        ctx.beginPath();
                        ctx.moveTo(1, Math.round(chart.at(t)) + 0.5);
                        ctx.lineTo(1 + w, Math.round(chart.at(t)) + 0.5);
                        ctx.stroke();
                    }
                    if (data.length < 2)
                        return;
                    for (const s of chart.series) {
                        ctx.beginPath();
                        for (let i = 0; i < data.length; i++)
                            i ? ctx.lineTo(x(i), chart.at(data[i][s.field])) : ctx.moveTo(x(i), chart.at(data[i][s.field]));
                        if (s.fill) {
                            ctx.lineTo(x(data.length - 1), height - 1);
                            ctx.lineTo(x(0), height - 1);
                            ctx.closePath();
                            ctx.fillStyle = Mode.alpha(s.color, 0.14);
                            ctx.fill();
                            ctx.beginPath();
                            for (let i = 0; i < data.length; i++)
                                i ? ctx.lineTo(x(i), chart.at(data[i][s.field])) : ctx.moveTo(x(i), chart.at(data[i][s.field]));
                        }
                        ctx.strokeStyle = s.color;
                        ctx.lineWidth = 2;
                        ctx.lineJoin = "round";
                        ctx.stroke();
                    }
                }
            }
        }

        Row {
            x: 8
            y: 4
            spacing: 14
            Repeater {
                model: chart.series
                Label {
                    required property var modelData
                    text: modelData.name
                    color: modelData.color
                }
            }
        }

        Repeater {
            model: chart.ticks
            Label {
                required property real modelData
                visible: modelData > 0
                x: frame.width + 8
                y: Math.round(chart.at(modelData) - height / 2)
                text: chart.unit === "%" ? modelData + "%" : root.rate(modelData)
                color: Theme.fgMuted
            }
        }
    }

    Row {
        width: parent.width
        spacing: 20

        Readout {
            anchors.verticalCenter: parent.verticalCenter
            title: "cpu"
            value: Sensors.cpu
            unit: "%"
            sub: `ram ${Sensors.ram}%, ${Sensors.temp} °C`
            tint: Sensors.cpu >= 85 ? Theme.error : Theme.accent
        }
        Chart {
            series: [{ field: "cpu", name: "cpu", color: Theme.accent, fill: true }, { field: "ram", name: "ram", color: Theme.fgDim, fill: false }]
            ticks: [0, 50, 100]
            unit: "%"
        }
    }

    Row {
        width: parent.width
        spacing: 20

        Readout {
            anchors.verticalCenter: parent.verticalCenter
            title: "network"
            value: Sensors.netDown >= 1 ? Sensors.netDown.toFixed(1) : Math.round(Sensors.netDown * 1024)
            unit: Sensors.netDown >= 1 ? "MB/s down" : "KB/s down"
            sub: root.rate(Sensors.netUp) + " up"
            tint: Theme.info
        }
        Chart {
            series: [{ field: "down", name: "download", color: Theme.info, fill: true }, { field: "up", name: "upload", color: Theme.fgDim, fill: false }]
            peak: root.netMax * 1.15
            ticks: [0, root.netMax / 2, root.netMax]
            unit: "net"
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

    Column {
        width: parent.width
        spacing: 6

        Label {
            text: "busiest processes"
            color: Theme.fgMuted
        }

        Repeater {
            model: Sensors.procs.slice(0, 5)

            Row {
                required property var modelData
                spacing: 16

                Label {
                    width: root.side
                    text: modelData.name
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.round(root.width * 0.35)
                    height: 6
                    color: Theme.bgAlt
                    border.width: 1
                    border.color: Theme.border

                    Rectangle {
                        width: Math.min(1, parseFloat(modelData.cpu) / 100) * parent.width
                        height: parent.height
                        color: Theme.accent
                    }
                }
                Label {
                    width: Math.round(Mode.barFont * 5)
                    horizontalAlignment: Text.AlignRight
                    text: modelData.cpu + "%"
                }
                Label {
                    width: Math.round(Mode.barFont * 6)
                    horizontalAlignment: Text.AlignRight
                    text: modelData.mem + " MB"
                    color: Theme.fgMuted
                }
            }
        }
    }

    Label {
        width: parent.width
        text: `up ${Sensors.uptime}, disk ${Sensors.disk}% full, hyprland ${Sensors.hyprland}, kernel ${Sensors.kernel}`
        color: Theme.fgMuted
    }
}
