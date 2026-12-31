import QtQuick
import "root:/singletons"
import "root:/store"
import "root:/components"

Row {
    id: root

    property string label: ""
    property real value: 0
    property string until: ""

    spacing: 7

    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        font.family: Style.family
        font.pixelSize: Style.tiny
        color: Style.dim
    }
    Led {
        anchors.verticalCenter: parent.verticalCenter
        width: 40
        cell: 4
        rows: 2
        outline: false
        interactive: false
        track: Theme.alpha(Style.muted, 0.25)
        segments: [{ start: 0, end: Math.min(1, root.value), color: number.color, density: 0.8, gain: 1 }]
    }
    Text {
        id: number
        anchors.verticalCenter: parent.verticalCenter
        text: Math.round(root.value * 100) + "%"
        font.family: Style.monoFamily
        font.pixelSize: Style.tiny
        color: root.value >= 0.8 ? Theme.error : root.value >= 0.5 ? Theme.warning : Theme.success
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        visible: text
        text: root.until ? "until " + root.until : ""
        font.family: Style.family
        font.pixelSize: Style.tiny
        color: Theme.time
    }
}
