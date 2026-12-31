import QtQuick
import "root:/singletons"
import "root:/components"

Column {
    id: root

    readonly property int big: Math.round(Mode.barFont * 2.2)
    readonly property int side: Math.round(Mode.barFont * 13)
    readonly property int scale: Math.round(Mode.barFont * 3)
    readonly property int plotH: Math.round(Mode.barFont * 6.5)
    readonly property bool anyFull: Fans.history.some(d => d.full)

    spacing: 22

    component Label: Text {
        color: Theme.fg
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
    }

    component Plot: Item {
        id: plot
        property string field
        property real lo
        property real hi
        property var ticks
        property string unit
        property color tint
        property real line: -1
        property bool shade: false

        height: root.plotH

        function at(v) {
            return dots.at(v);
        }

        LedPlot {
            id: dots
            width: parent.width - root.scale
            rows: Math.floor(plot.height / cell)
            data: Fans.history
            slots: Fans.span
            field: plot.field
            lo: plot.lo
            peak: plot.hi
            tint: plot.tint
            mark: plot.line
            markTint: Theme.error
            tintOf: plot.shade ? (d => d.full ? Theme.warning : plot.tint) : null
        }

        Label {
            visible: plot.line >= 0
            x: 8
            y: Math.round(plot.at(plot.line)) - height - 2
            text: "full speed above " + plot.line + " " + plot.unit + " in automatic"
            color: Theme.error
        }

        Repeater {
            model: plot.ticks

            Label {
                required property real modelData
                visible: modelData !== plot.lo
                x: dots.width + 8
                y: Math.round(plot.at(modelData) - height / 2)
                text: modelData >= 1000 ? modelData / 1000 + "k" : modelData + (plot.unit === "°C" ? "°" : "")
                color: Theme.fgMuted
            }
        }
    }

    component Block: Row {
        id: block
        property string title
        property string value
        property string unit
        property string sub
        property color subColor: Theme.fgMuted
        property color tint
        property alias plot: plotSlot.data
        width: parent.width
        spacing: 20

        Column {
            width: root.side
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Label {
                text: block.title
                color: Theme.fgMuted
            }
            Row {
                spacing: 6
                Label {
                    id: num
                    text: block.value
                    font.pixelSize: root.big
                    color: block.tint
                }
                Label {
                    anchors.baseline: num.baseline
                    text: block.unit
                    color: Theme.fgMuted
                }
            }
            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                text: block.sub
                color: block.subColor
            }
        }

        Item {
            id: plotSlot
            width: block.width - root.side - block.spacing
            height: root.plotH
        }
    }

    Block {
        title: "cpu temperature"
        value: Fans.temp || "-"
        unit: "°C"
        tint: Fans.temp >= Fans.hot ? Theme.error : Theme.accent
        sub: Fans.gaming ? "game running" : ""
        plot: Plot {
            width: parent.width
            field: "t"
            lo: 20
            hi: 100
            ticks: [20, 40, 60, 80, 100]
            unit: "°C"
            tint: Theme.accent
            line: Fans.hot
        }
    }

    Block {
        title: "fans"
        value: Fans.rpm || "-"
        unit: "rpm"
        tint: Fans.full ? Theme.warning : Theme.number
        sub: Fans.full ? "full speed" : "automatic"
        subColor: Fans.full ? Theme.warning : Theme.fgMuted
        plot: Plot {
            width: parent.width
            field: "r"
            lo: 0
            hi: 6000
            ticks: [0, 2000, 4000, 6000]
            unit: "rpm"
            tint: Theme.number
            shade: true
        }
    }

    Item {
        x: root.side + 20
        width: parent.width - x - root.scale
        height: timeLeft.implicitHeight

        Label {
            id: timeLeft
            text: "5 min ago"
            color: Theme.fgMuted
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.anyFull
            text: "full speed"
            color: Theme.warning
        }
        Label {
            anchors.right: parent.right
            text: "now"
            color: Theme.fgMuted
        }
    }
}
