import QtQuick
import "root:/singletons"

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
            return 1 + (height - 2) * (1 - (Math.max(lo, Math.min(hi, v)) - lo) / (hi - lo));
        }

        Rectangle {
            id: frame
            width: parent.width - root.scale
            height: parent.height
            color: "transparent"
            border.width: 1
            border.color: Theme.border

            Canvas {
                id: canvas
                anchors.fill: parent

                property var data: Fans.history
                property color tint: plot.tint
                property color grid: Theme.border
                property color hot: Theme.error
                property color full: Theme.warning

                onDataChanged: requestPaint()
                onTintChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    const w = width - 2, step = w / (Fans.span - 1);
                    const x = i => 1 + w - (data.length - 1 - i) * step;
                    const hline = v => {
                        ctx.beginPath();
                        ctx.moveTo(1, Math.round(plot.at(v)) + 0.5);
                        ctx.lineTo(1 + w, Math.round(plot.at(v)) + 0.5);
                        ctx.stroke();
                    };

                    if (plot.shade) {
                        ctx.fillStyle = Mode.alpha(full, 0.18);
                        for (let i = 0; i < data.length; i++)
                            if (data[i].full)
                                ctx.fillRect(Math.floor(x(i) - step / 2), 1, Math.ceil(step) + 1, height - 2);
                    }

                    ctx.lineWidth = 1;
                    ctx.strokeStyle = grid;
                    for (const t of plot.ticks.slice(1, -1))
                        hline(t);
                    if (plot.line >= 0) {
                        ctx.strokeStyle = hot;
                        ctx.setLineDash([4, 4]);
                        hline(plot.line);
                        ctx.setLineDash([]);
                    }

                    if (data.length < 2)
                        return;
                    const trace = () => {
                        ctx.beginPath();
                        for (let i = 0; i < data.length; i++)
                            i ? ctx.lineTo(x(i), plot.at(data[i][plot.field])) : ctx.moveTo(x(i), plot.at(data[i][plot.field]));
                    };
                    trace();
                    ctx.lineTo(x(data.length - 1), height - 1);
                    ctx.lineTo(x(0), height - 1);
                    ctx.closePath();
                    ctx.fillStyle = Mode.alpha(tint, 0.14);
                    ctx.fill();
                    trace();
                    ctx.strokeStyle = tint;
                    ctx.lineWidth = 2;
                    ctx.lineJoin = "round";
                    ctx.stroke();
                }
            }

            Label {
                visible: plot.line >= 0
                x: 8
                y: Math.round(plot.at(plot.line)) - height - 2
                text: "full speed above " + plot.line + " " + plot.unit + " in automatic"
                color: Theme.error
            }
        }

        Repeater {
            model: plot.ticks

            Label {
                required property real modelData
                visible: modelData !== plot.lo
                x: frame.width + 8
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
        tint: Fans.full ? Theme.warning : Theme.fg
        sub: Fans.full ? "full speed" : "automatic"
        subColor: Fans.full ? Theme.warning : Theme.fgMuted
        plot: Plot {
            width: parent.width
            field: "r"
            lo: 0
            hi: 6000
            ticks: [0, 2000, 4000, 6000]
            unit: "rpm"
            tint: Theme.fg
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
            text: "shaded: fans at full speed"
            color: Theme.warning
        }
        Label {
            anchors.right: parent.right
            text: "now"
            color: Theme.fgMuted
        }
    }
}
