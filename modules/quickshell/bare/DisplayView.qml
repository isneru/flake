import QtQuick
import "root:/singletons"

Column {
    id: root

    readonly property var mons: Wm.api.monitors.values.map(m => m.lastIpcObject).filter(o => o && o.name).map(o => {
        const turned = (o.transform ?? 0) % 2 === 1;
        const w = (turned ? o.height : o.width) / (o.scale || 1), h = (turned ? o.width : o.height) / (o.scale || 1);
        return { name: o.name, x: o.x, y: o.y, w: w, h: h, mode: `${o.width}×${o.height}`, hz: Math.round(o.refreshRate ?? 0), scale: o.scale ?? 1, focused: !!o.focused, desc: o.description ?? "" };
    })
    readonly property var others: Menu.screens().filter(n => !root.mons.some(m => m.name === n)).map(n => {
        const r = Display.ruleFor(n);
        return { name: n, mirror: r.mirror ?? "" };
    })
    readonly property real minX: mons.length ? Math.min(...mons.map(m => m.x)) : 0
    readonly property real minY: mons.length ? Math.min(...mons.map(m => m.y)) : 0
    readonly property real spanW: mons.length ? Math.max(...mons.map(m => m.x + m.w)) - minX : 1
    readonly property real spanH: mons.length ? Math.max(...mons.map(m => m.y + m.h)) - minY : 1
    readonly property int maxH: Math.round(Mode.barFont * 13)
    readonly property real k: Math.min(width / spanW, maxH / spanH)

    spacing: 14

    component Label: Text {
        color: Theme.fg
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
        elide: Text.ElideRight
    }

    Item {
        width: parent.width
        height: Math.round(root.spanH * root.k)

        Repeater {
            model: root.mons

            Rectangle {
                required property var modelData
                readonly property var mirrors: root.others.filter(o => o.mirror === modelData.name)
                x: Math.round((parent.width - root.spanW * root.k) / 2 + (modelData.x - root.minX) * root.k)
                y: Math.round((modelData.y - root.minY) * root.k)
                width: Math.round(modelData.w * root.k) - 4
                height: Math.round(modelData.h * root.k) - 4
                radius: Mode.roundRow
                color: Theme.bgAlt

                Rectangle {
                    visible: modelData.focused
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 8
                    width: Math.round(Mode.barFont * 1.4)
                    height: 2
                    color: Theme.accent
                }

                Column {
                    anchors.centerIn: parent
                    width: parent.width - 24
                    spacing: 4

                    Label {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData.name
                        font.pixelSize: Math.round(Mode.barFont * 1.6)
                        color: modelData.focused ? Theme.accent : Theme.fg
                    }
                    Label {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: `${modelData.mode} at ${modelData.hz} Hz` + (modelData.scale !== 1 ? `, scale ${modelData.scale.toFixed(2)}` : "")
                        color: Theme.number
                    }
                    Label {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData.desc
                        color: Theme.fgMuted
                    }
                    Label {
                        visible: mirrors.length > 0
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: "also shown on " + mirrors.map(m => m.name).join(" and ")
                        color: Theme.warning
                    }
                }
            }
        }
    }

    Label {
        visible: root.others.some(o => !o.mirror)
        width: parent.width
        text: "turned off: " + root.others.filter(o => !o.mirror).map(o => o.name).join(", ")
        color: Theme.fgMuted
    }
}
