import QtQuick
import QtQuick.Layouts
import "root:/singletons"
import "root:/components"
import "root:/store"

Rectangle {
    id: root

    color: Style.sidebar

    signal create

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 14

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Icon {
                text: "calendar_month"
                size: 20
                color: Theme.accent
            }

            Text {
                Layout.fillWidth: true
                text: "Calendar"
                font.family: Style.family
                font.pixelSize: Style.row
                font.weight: Font.DemiBold
                color: Style.text
            }

            IconButton {
                glyph: "sync"
                spinning: Cal.syncing
                onActivated: Cal.sync()
            }
        }

        TextButton {
            Layout.fillWidth: true
            text: "New event"
            glyph: "add"
            filled: true
            onActivated: root.create()
        }

        MiniMonth {
            Layout.fillWidth: true
        }

        Text {
            Layout.topMargin: 4
            text: "CALENDARS"
            font.family: Style.family
            font.pixelSize: Style.tiny
            font.weight: Font.DemiBold
            font.letterSpacing: 1
            color: Style.muted
        }

        Column {
            Layout.fillWidth: true
            spacing: 2

            Repeater {
                model: Cal.calendars

                delegate: Rectangle {
                    id: cal

                    required property var modelData
                    required property int index
                    readonly property bool on: !Cal.hidden.includes(cal.modelData.id)
                    readonly property color tint: Cal.palette[cal.index % Cal.palette.length]

                    width: parent.width
                    height: 32
                    color: hover.hovered ? Style.surfaceHover : "transparent"

                    HoverHandler {
                        id: hover
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: Cal.toggle(cal.modelData.id)
                    }

                    Rectangle {
                        id: box
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14
                        height: 14
                        color: cal.on ? cal.tint : "transparent"
                        border.color: cal.tint
                        border.width: 2
                    }

                    Text {
                        anchors.left: box.right
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: cal.modelData.name
                        elide: Text.ElideRight
                        font.family: Style.family
                        font.pixelSize: Style.body
                        color: cal.on ? Style.text : Style.muted
                    }
                }
            }
        }

        Item {
            Layout.fillHeight: true
        }

        Text {
            Layout.fillWidth: true
            text: Cal.writing ? "saving..." : (Cal.syncing ? "syncing..." : Cal.stampAgo(Cal.updated))
            elide: Text.ElideRight
            font.family: Style.family
            font.pixelSize: Style.tiny
            color: Style.faint
        }
    }
}
