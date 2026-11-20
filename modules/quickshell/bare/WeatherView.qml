import QtQuick
import "root:/singletons"
import "root:/components"

Column {
    id: root

    readonly property var hours: Weather.hourly.slice(0, 24)
    readonly property real tLo: hours.length ? Math.min(...hours.map(h => h.temp)) : 0
    readonly property real tHi: hours.length ? Math.max(...hours.map(h => h.temp)) : 1
    readonly property int chartH: Math.round(Mode.barFont * 7)
    readonly property int rainH: Math.round(Mode.barFont * 3)

    spacing: 20

    component Label: Text {
        color: Theme.fg
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
    }

    Label {
        visible: !Weather.ready
        text: !Weather.configured ? "No location set." : Weather.error ? "Could not load the forecast: " + Weather.error : "Loading the forecast."
        color: Theme.fgMuted
    }

    Row {
        visible: Weather.ready
        spacing: 16

        Icon {
            anchors.verticalCenter: parent.verticalCenter
            text: Weather.info.icon
            size: Math.round(Mode.barFont * 3.2)
            crisp: false
            color: Theme.accent
        }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: Weather.temp
            font.pixelSize: Math.round(Mode.barFont * 2.6)
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Label {
                text: Weather.info.label + (Weather.place ? " in " + Weather.place.split(",")[0] : "")
            }
            Label {
                text: Weather.current ? `feels ${Math.round(Weather.current.feels)}°, humidity ${Weather.current.humidity}%, wind ${Math.round(Weather.current.wind)} km/h` : ""
                color: Theme.fgMuted
            }
        }
    }

    Item {
        visible: Weather.ready && root.hours.length > 1
        width: parent.width
        height: root.chartH + root.rainH + 2 * Mode.barFont + 16

        Canvas {
            id: chart
            width: parent.width
            height: root.chartH + root.rainH

            property var data: root.hours
            property color tempColor: Theme.accent
            property color rainColor: Theme.info
            property color gridColor: Theme.border
            onDataChanged: requestPaint()
            onWidthChanged: requestPaint()
            onTempColorChanged: requestPaint()

            function px(i) {
                return (i + 0.5) * width / data.length;
            }
            function ty(t) {
                const pad = Mode.barFont * 1.6;
                const span = Math.max(1, root.tHi - root.tLo);
                return pad + (root.chartH - pad - 6) * (1 - (t - root.tLo) / span);
            }

            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const n = data.length, slot = width / n;

                ctx.strokeStyle = gridColor;
                ctx.lineWidth = 1;
                ctx.beginPath();
                ctx.moveTo(0, root.chartH + 0.5);
                ctx.lineTo(width, root.chartH + 0.5);
                ctx.stroke();

                for (let i = 0; i < n; i++) {
                    const p = data[i].rain / 100;
                    if (p <= 0)
                        continue;
                    ctx.fillStyle = Mode.alpha(rainColor, 0.25 + 0.6 * p);
                    const h = Math.max(2, p * (root.rainH - 4));
                    ctx.fillRect(Math.round(i * slot + 2), root.chartH + 2, Math.max(1, Math.round(slot - 4)), h);
                }

                ctx.beginPath();
                for (let i = 0; i < n; i++)
                    i ? ctx.lineTo(px(i), ty(data[i].temp)) : ctx.moveTo(px(i), ty(data[i].temp));
                ctx.strokeStyle = tempColor;
                ctx.lineWidth = 2;
                ctx.lineJoin = "round";
                ctx.stroke();

                ctx.fillStyle = tempColor;
                for (let i = 0; i < n; i += 3) {
                    ctx.beginPath();
                    ctx.arc(px(i), ty(data[i].temp), 3, 0, 2 * Math.PI);
                    ctx.fill();
                }
            }
        }

        Repeater {
            model: root.hours.length

            Item {
                required property int index
                readonly property var h: root.hours[index]
                readonly property real cx: chart.px(index)
                visible: index % 3 === 0

                Label {
                    x: parent.cx - width / 2
                    y: chart.ty(parent.h.temp) - height - 4
                    text: Math.round(parent.h.temp) + "°"
                }
                Label {
                    x: parent.cx - width / 2
                    y: root.chartH + root.rainH + 4
                    text: parent.h.rain >= 10 ? parent.h.rain + "%" : "dry"
                    color: parent.h.rain >= 10 ? Theme.info : Theme.fgMuted
                }
                Label {
                    x: parent.cx - width / 2
                    y: root.chartH + root.rainH + Mode.barFont + 10
                    text: index === 0 ? "now" : Weather.hourLabel(parent.h.time)
                    color: Theme.fgMuted
                }
            }
        }
    }

    Row {
        visible: Weather.ready && Weather.daily.length > 0
        width: parent.width

        Repeater {
            model: Weather.daily.slice(0, 5)

            Column {
                required property var modelData
                required property int index
                width: root.width / Math.min(5, Weather.daily.length)
                spacing: 4

                Label {
                    text: index === 0 ? "today" : Weather.dayLabel(modelData.date).toLowerCase()
                    color: index === 0 ? Theme.fg : Theme.fgMuted
                }
                Row {
                    spacing: 8
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Weather.codeInfo(modelData.code, 1).icon
                        size: Math.round(Mode.barFont * 1.5)
                        crisp: false
                        color: Theme.fgDim
                    }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(modelData.max) + "°"
                    }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(modelData.min) + "°"
                        color: Theme.fgMuted
                    }
                }
                Label {
                    text: modelData.rain > 0 ? "rain " + modelData.rain + "%" : "dry"
                    color: modelData.rain >= 50 ? Theme.info : Theme.fgMuted
                }
            }
        }
    }
}
