import QtQuick
import QtQuick.Layouts
import Quickshell
import "root:/singletons"
import "root:/components"
import "root:/store"

Item {
    id: root

    signal done

    function focusSearch(): void {
        field.forceActiveFocus();
    }

    function dueCount(id: int): int {
        const now = Date.now() / 1000;
        return Moodle.deadlines.filter(d => d.courseId === id && d.when > now && d.when < now + 1209600).length;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 16
        anchors.bottomMargin: 14
        spacing: 14

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            radius: Style.r(10)
            color: field.activeFocus ? Style.picked : Style.well

            Behavior on color {
                ColorAnimation {
                    duration: 140
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                spacing: 8

                Icon {
                    text: "search"
                    size: 16
                    color: field.activeFocus ? Theme.accent : Style.muted
                }

                TextInput {
                    id: field
                    Layout.fillWidth: true
                    text: Moodle.query
                    onTextChanged: Moodle.query = text
                    font.family: Style.family
                    font.pixelSize: Style.body
                    color: Style.text
                    selectionColor: Theme.accent
                    selectedTextColor: Style.onAccent
                    clip: true
                    verticalAlignment: TextInput.AlignVCenter
                    Keys.onEscapePressed: {
                        Moodle.query = "";
                        root.done();
                    }
                    Keys.onReturnPressed: root.done()
                    Keys.onEnterPressed: root.done()

                    Text {
                        anchors.fill: parent
                        visible: !field.text
                        text: "Search everything"
                        font: field.font
                        color: Style.faint
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }

        Row {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: [
                    {
                        key: "current",
                        label: "Current"
                    },
                    {
                        key: "past",
                        label: "Past"
                    },
                    {
                        key: "all",
                        label: "All"
                    }
                ]

                delegate: Rectangle {
                    id: seg

                    required property var modelData
                    readonly property bool on: Moodle.filter === seg.modelData.key

                    width: segLabel.implicitWidth + 22
                    height: 28
                    radius: Style.r(8)
                    color: seg.on ? Style.picked : segHover.hovered ? Theme.alpha(Theme.bgAlt, 0.5) : Theme.alpha(Theme.bgAlt, 0)

                    Behavior on color {
                        ColorAnimation {
                            duration: 140
                        }
                    }

                    HoverHandler {
                        id: segHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: Moodle.filter = seg.modelData.key
                    }

                    Hint {
                        onActivated: Moodle.filter = seg.modelData.key
                    }

                    Text {
                        id: segLabel
                        anchors.centerIn: parent
                        text: seg.modelData.label
                        font.family: Style.family
                        font.pixelSize: Style.body
                        font.weight: Font.Medium
                        color: seg.on ? Style.text : segHover.hovered ? Style.dim : Style.muted
                    }
                }
            }
        }

        ListView {
            id: courses
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            model: ScriptModel {
                values: Moodle.shown
                objectProp: "id"
            }
            boundsBehavior: Flickable.StopAtBounds
            currentIndex: Moodle.shown.findIndex(c => c.id === Moodle.courseId)
            onCurrentIndexChanged: if (currentIndex >= 0)
                positionViewAtIndex(currentIndex, ListView.Contain)

            header: Item {
                width: ListView.view.width
                height: 48

                Rectangle {
                    id: home
                    readonly property bool on: Moodle.courseId === 0 && !Moodle.query
                    width: parent.width
                    height: 40
                    radius: Style.r(10)
                    color: home.on ? Style.picked : homeHover.hovered ? Theme.alpha(Theme.bgAlt, 0.5) : Theme.alpha(Theme.bgAlt, 0)

                    Behavior on color {
                        ColorAnimation {
                            duration: 140
                        }
                    }

                    HoverHandler {
                        id: homeHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        onTapped: {
                            Moodle.query = "";
                            Moodle.courseId = 0;
                        }
                    }

                    Hint {
                        onActivated: {
                            Moodle.query = "";
                            Moodle.courseId = 0;
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        Icon {
                            text: "layout-dashboard"
                            size: 18
                            color: home.on ? Theme.accent : Style.muted
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Overview"
                            font.family: Style.family
                            font.pixelSize: Style.row
                            font.weight: Font.Medium
                            color: home.on ? Style.text : Style.dim
                        }
                    }
                }
            }

            delegate: Rectangle {
                id: entry

                required property var modelData
                readonly property bool active: Moodle.courseId === entry.modelData.id
                readonly property int pending: root.dueCount(entry.modelData.id)

                width: ListView.view.width
                height: 54
                radius: Style.r(10)
                color: entry.active ? Style.picked : hover.hovered ? Theme.alpha(Theme.bgAlt, 0.5) : Theme.alpha(Theme.bgAlt, 0)

                Behavior on color {
                    ColorAnimation {
                        duration: 140
                    }
                }

                HoverHandler {
                    id: hover
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    onTapped: Moodle.select(entry.modelData.id)
                }

                Hint {
                    onActivated: Moodle.select(entry.modelData.id)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8
                    opacity: entry.modelData.hidden ? 0.5 : 1

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: Moodle.code(entry.modelData.shortname)
                                font.family: Style.monoFamily
                                font.pixelSize: Style.tiny
                                font.letterSpacing: 0.6
                                color: entry.active ? Theme.accent : Theme.named
                            }

                            Icon {
                                visible: entry.modelData.pinned
                                text: "pin"
                                size: 11
                                color: Style.muted
                            }

                            Icon {
                                visible: entry.modelData.hidden
                                text: "eye-off"
                                size: 11
                                color: Style.faint
                            }

                            Item {
                                Layout.fillWidth: true
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: Moodle.title(entry.modelData.fullname)
                            elide: Text.ElideRight
                            font.family: Style.family
                            font.pixelSize: Style.row
                            font.weight: entry.active ? Font.DemiBold : Font.Medium
                            color: entry.active ? Style.text : Style.dim
                        }
                    }

                    Row {
                        visible: entry.pending > 0
                        spacing: 3

                        Repeater {
                            model: Math.min(entry.pending, 4)

                            Rectangle {
                                width: 6
                                height: 6
                                radius: Style.r(3)
                                color: Theme.warning
                            }
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                visible: Moodle.user !== ""
                text: Moodle.user
                elide: Text.ElideRight
                font.family: Style.family
                font.pixelSize: Style.small
                font.weight: Font.Medium
                color: Style.dim
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    text: Moodle.syncing ? "Syncing" : (Moodle.updated ? "Synced " + Moodle.stamp(Moodle.updated) : "Never synced")
                    elide: Text.ElideRight
                    font.family: Style.family
                    font.pixelSize: Style.small
                    color: Moodle.syncing ? Theme.accent : Style.faint
                }

                IconButton {
                    glyph: "refresh-cw"
                    spinning: Moodle.syncing
                    onActivated: Moodle.sync()
                }

                IconButton {
                    glyph: "external-link"
                    onActivated: Moodle.browse("")
                }
            }
        }
    }
}
