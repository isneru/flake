import QtQuick
import "root:/singletons"

Item {
    id: root

    property string key: ""
    property string label: ""
    property bool primary: false
    property bool interactive: false
    property int size: Mode.barFont
    signal clicked

    implicitWidth: row.implicitWidth
    implicitHeight: cap.height

    Row {
        id: row
        spacing: Math.round(root.size * 0.55)

        Rectangle {
            id: cap
            width: keyText.implicitWidth + Math.round(root.size * 0.9)
            height: Math.round(root.size * 1.6)
            color: root.primary ? Theme.accent : area.containsMouse ? Theme.border : Theme.bgAlt
            border.width: 1
            border.color: root.primary ? Theme.accent : Theme.border

            Behavior on color {
                ColorAnimation { duration: Motion.glide; easing.type: Motion.curve }
            }

            Text {
                id: keyText
                anchors.centerIn: parent
                text: root.key
                color: root.primary ? Theme.bg : Theme.fg
                font.family: Theme.themeMono
                font.pixelSize: Math.round(root.size * 0.85)
                renderType: Text.NativeRendering
            }
        }

        Text {
            anchors.verticalCenter: cap.verticalCenter
            visible: root.label !== ""
            text: root.label
            color: root.primary || area.containsMouse ? Theme.fg : Theme.fgMuted
            font.family: Theme.themeMono
            font.pixelSize: root.size
            renderType: Text.NativeRendering
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: root.interactive
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
