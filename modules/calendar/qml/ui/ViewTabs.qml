import QtQuick
import "root:/singletons"
import "root:/store"

Item {
    id: root

    property var options: []
    property string current: ""
    signal picked(string key)

    implicitHeight: 32
    implicitWidth: tabs.implicitWidth

    Row {
        id: tabs
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        Repeater {
            model: root.options

            delegate: Rectangle {
                id: tab

                required property var modelData
                readonly property bool active: root.current === tab.modelData.key

                width: lbl.implicitWidth + 24
                height: 32
                radius: Style.r(9)
                color: tab.active ? Style.picked : hov.hovered ? Style.hover : Style.clear

                Behavior on color {
                    ColorAnimation {
                        duration: 140
                    }
                }

                HoverHandler {
                    id: hov
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: root.picked(tab.modelData.key)
                }

                Text {
                    id: lbl
                    anchors.centerIn: parent
                    text: tab.modelData.label
                    font.family: Style.family
                    font.pixelSize: Style.body
                    font.weight: Font.Medium
                    color: tab.active ? Style.text : (hov.hovered ? Style.dim : Style.muted)

                    Behavior on color {
                        ColorAnimation {
                            duration: 160
                        }
                    }
                }
            }
        }
    }
}
