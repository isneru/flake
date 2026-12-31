import QtQuick
import QtQuick.Layouts
import "root:/singletons"
import "root:/components"
import "root:/store"

Rectangle {
    id: root

    color: Style.clear

    signal create

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 16
        anchors.bottomMargin: 14
        spacing: 16

        TextButton {
            Layout.fillWidth: true
            text: "New event"
            glyph: "plus"
            filled: true
            onActivated: root.create()
        }

        MiniMonth {
            Layout.fillWidth: true
        }

        Text {
            Layout.topMargin: 4
            Layout.leftMargin: 4
            text: "Calendars"
            font.family: Style.family
            font.pixelSize: Style.body
            font.weight: Font.DemiBold
            color: Theme.kind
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
                    height: 34
                    radius: Style.r(9)
                    color: hover.hovered ? Style.hover : Style.clear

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
                        radius: Style.r(4)
                        color: cal.on ? cal.tint : Style.clear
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

        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: Cal.writing ? "Saving" : (Cal.syncing ? "Syncing" : Cal.stampAgo(Cal.updated).replace(/^./, c => c.toUpperCase()))
                elide: Text.ElideRight
                font.family: Style.family
                font.pixelSize: Style.small
                color: Cal.writing || Cal.syncing ? Theme.accent : Style.faint
            }

            IconButton {
                glyph: "refresh-cw"
                spinning: Cal.syncing
                onActivated: Cal.sync()
            }
        }
    }
}
