import QtQuick
import QtQuick.Layouts
import "root:/singletons"
import "root:/components"
import "root:/store"

Rectangle {
    id: root

    signal done

    function focusSearch(): void {
        field.forceActiveFocus();
    }

    color: Style.clear

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 76

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 14
                spacing: 8

                Text {
                    text: Mail.folder ? Mail.folder.name : ""
                    font.family: Style.family
                    font.pixelSize: Style.display
                    font.weight: Font.DemiBold
                    color: Style.text
                }

                Text {
                    Layout.fillWidth: true
                    text: Mail.folder && Mail.folder.total ? `${Mail.folder.total}` : ""
                    font.family: Style.family
                    font.pixelSize: Style.small
                    color: Style.muted
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.leftMargin: 14
            Layout.rightMargin: 14
            Layout.preferredHeight: 36
            Layout.bottomMargin: 8
            radius: Style.r(10)
            color: field.activeFocus ? Style.picked : Style.well

            Behavior on color {
                ColorAnimation {
                    duration: 140
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                spacing: 6

                Icon {
                    text: "search"
                    size: 15
                    color: Style.muted
                }

                TextInput {
                    id: field
                    Layout.fillWidth: true
                    text: Mail.query
                    onTextChanged: Mail.query = text
                    font.family: Style.family
                    font.pixelSize: Style.body
                    color: Style.text
                    selectionColor: Theme.accent
                    selectedTextColor: Style.onAccent
                    clip: true
                    verticalAlignment: TextInput.AlignVCenter
                    Keys.onEscapePressed: {
                        Mail.query = "";
                        root.done();
                    }
                    Keys.onReturnPressed: {
                        if (Mail.shown.length)
                            Mail.open(Mail.shown[0].uid);
                        root.done();
                    }
                    Keys.onDownPressed: root.done()

                    Text {
                        anchors.fill: parent
                        visible: !field.text
                        text: "Search sender or subject"
                        font: field.font
                        color: Style.faint
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }

        Item {
            Layout.preferredHeight: 10
        }

        ListView {
            id: view

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: Mail.shown
            currentIndex: Mail.shown.findIndex(m => m.uid === Mail.uid)
            onCurrentIndexChanged: if (currentIndex >= 0)
                positionViewAtIndex(currentIndex, ListView.Contain)
            reuseItems: true

            delegate: Rectangle {
                id: row

                required property var modelData
                readonly property bool current: row.modelData.uid === Mail.uid
                readonly property bool unread: !row.modelData.seen
                readonly property bool outgoing: Mail.folder && (Mail.folder.role === "sent" || Mail.folder.role === "drafts")

                x: 8
                width: ListView.view.width - 16
                height: 70
                radius: Style.r(12)
                color: row.current ? Style.picked : (hover.hovered ? Style.hover : Style.clear)

                HoverHandler {
                    id: hover
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: {
                        Mail.open(row.modelData.uid);
                        root.done();
                    }
                }

                Rectangle {
                    visible: row.unread
                    x: 6
                    y: 17
                    width: 6
                    height: 6
                    radius: 3
                    color: Theme.accent
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 14
                    anchors.topMargin: 10
                    anchors.bottomMargin: 10
                    spacing: 3

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: row.outgoing ? `To ${Mail.people(row.modelData.to) || "(no recipient)"}` : row.modelData.name
                            elide: Text.ElideRight
                            font.family: Style.family
                            font.pixelSize: Style.row
                            font.weight: row.unread ? Font.DemiBold : Font.Medium
                            color: Style.text
                        }

                        Icon {
                            visible: row.modelData.answered
                            text: "reply"
                            size: 13
                            color: Style.muted
                        }

                        Icon {
                            visible: row.modelData.attach
                            text: "paperclip"
                            size: 13
                            color: Style.muted
                        }

                        Icon {
                            visible: row.modelData.flagged
                            text: "flag"
                            size: 13
                            color: Theme.warning
                        }

                        Text {
                            text: Mail.stamp(row.modelData.ts)
                            font.family: Style.family
                            font.pixelSize: Style.tiny
                            color: row.unread ? Theme.accent : Style.muted
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: row.modelData.subject
                        elide: Text.ElideRight
                        font.family: Style.family
                        font.pixelSize: Style.body
                        font.weight: row.unread ? Font.Medium : Font.Normal
                        color: row.unread ? Style.text : Style.dim
                    }
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !Mail.shown.length

            Empty {
                anchors.centerIn: parent
                glyph: Mail.query ? "search-x" : "inbox"
                title: Mail.query ? "No matches" : Mail.syncing ? "Syncing…" : "Nothing here"
            }
        }
    }
}
