import QtQuick
import QtQuick.Layouts
import Quickshell
import "root:/singletons"
import "root:/components"
import "root:/store"

Rectangle {
    id: root

    color: Style.clear

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Column {
                Layout.fillWidth: true

                Text {
                    width: parent.width
                    text: Mail.name || "Mail"
                    elide: Text.ElideRight
                    font.family: Style.family
                    font.pixelSize: Style.row
                    font.weight: Font.DemiBold
                    color: Style.text
                }

                Text {
                    width: parent.width
                    text: Mail.status === "offline" ? "Offline" : Mail.syncing ? "Syncing…" : Mail.updated ? `Synced ${Mail.stamp(Mail.updated)}` : ""
                    elide: Text.ElideRight
                    font.family: Style.family
                    font.pixelSize: Style.small
                    color: Mail.status === "offline" ? Theme.warning : Style.muted
                }
            }

            IconButton {
                glyph: "refresh-cw"
                spinning: Mail.syncing
                onActivated: Mail.sync()
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            radius: Style.r(10)
            color: newHover.hovered ? Qt.lighter(Theme.accent, 1.1) : Theme.accent

            HoverHandler {
                id: newHover
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: Mail.compose("new")
            }

            Row {
                anchors.centerIn: parent
                spacing: 6

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "square-pen"
                    size: 16
                    color: Style.onAccent
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "New message"
                    font.family: Style.family
                    font.pixelSize: Style.body
                    font.weight: Font.DemiBold
                    color: Style.onAccent
                }
            }
        }

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            boundsBehavior: Flickable.StopAtBounds
            model: ScriptModel {
                values: Mail.folders
                objectProp: "path"
            }

            delegate: Rectangle {
                id: row

                required property var modelData
                readonly property bool current: row.modelData.path === Mail.folderPath

                width: ListView.view.width
                height: 36
                radius: Style.r(10)
                color: row.current ? Style.picked : (hover.hovered ? Style.hover : Style.clear)

                HoverHandler {
                    id: hover
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: Mail.selectFolder(row.modelData.path)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10 + row.modelData.depth * 14
                    anchors.rightMargin: 8
                    spacing: 10

                    Icon {
                        text: Mail.glyph(row.modelData.role)
                        size: 16
                        color: row.current ? Theme.accent : Theme.kind
                    }

                    Text {
                        Layout.fillWidth: true
                        text: row.modelData.name
                        elide: Text.ElideRight
                        font.family: Style.family
                        font.pixelSize: Style.body
                        font.weight: row.current || row.modelData.unread ? Font.DemiBold : Font.Normal
                        color: row.current ? Style.text : Style.dim
                    }

                    Count {
                        visible: (row.modelData.unread ?? 0) > 0 && row.modelData.role !== "sent" && row.modelData.role !== "trash"
                        text: row.modelData.unread ?? 0
                        tint: row.modelData.role === "inbox" ? Theme.accent : Style.muted
                    }
                }
            }
        }
    }
}
