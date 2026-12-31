import QtQuick
import "root:/singletons"
import "root:/components"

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
            return plot.y + plot.height * (1 - Math.min(v, peak) / peak);
        }

        Row {
            id: legend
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

        LedPlot {
            id: plot
            y: legend.height + 6
            width: parent.width - root.scale
            rows: Math.floor((chart.height - y) / cell)
            data: Sensors.history
            field: chart.series[0]?.field ?? ""
            lineField: chart.series[1]?.field ?? ""
            tint: chart.series[0]?.color ?? Theme.accent
            lineTint: chart.series[1]?.color ?? Theme.fgDim
            peak: chart.peak
        }

        Repeater {
            model: chart.ticks
            Label {
                required property real modelData
                visible: modelData > 0
                x: plot.width + 8
                y: Math.round(Math.max(plot.y, chart.at(modelData) - height / 2))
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
            series: [{ field: "cpu", name: "cpu", color: Theme.accent, fill: true }, { field: "ram", name: "ram", color: Theme.number, fill: false }]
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
            tint: Theme.named
        }
        Chart {
            series: [{ field: "down", name: "download", color: Theme.named, fill: true }, { field: "up", name: "upload", color: Theme.number, fill: false }]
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

    MemoryLed {
        width: parent.width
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
                Led {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.round(root.width * 0.35)
                    rows: 2
                    outline: false
                    interactive: false
                    segments: [{ start: 0, end: Math.min(1, parseFloat(modelData.cpu) / 100), color: Theme.accent, density: 0.6, gain: 1 }]
                }
                Label {
                    width: Math.round(Mode.barFont * 5)
                    horizontalAlignment: Text.AlignRight
                    text: modelData.cpu + "%"
                    color: parseFloat(modelData.cpu) >= 50 ? Theme.warning : Theme.fg
                }
                Label {
                    width: Math.round(Mode.barFont * 6)
                    horizontalAlignment: Text.AlignRight
                    text: modelData.mem + " MB"
                    color: Theme.number
                }
            }
        }
    }

    Label {
        width: parent.width
        text: [`up ${Sensors.uptime}`, `disk ${Sensors.disk}% full`, Sensors.hyprland ? `hyprland ${Sensors.hyprland}` : "", Sensors.kernel ? `kernel ${Sensors.kernel}` : ""].filter(s => s).join(", ")
        color: Theme.fgMuted
    }
}
