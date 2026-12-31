import QtQuick
import QtQuick.Layouts
import Quickshell
import "root:/singletons"
import "root:/components"
import "root:/store"

Item {
    id: root

    readonly property Flickable list: page
    readonly property var pending: Moodle.deadlines.filter(d => d.when > Date.now() / 1000 - 86400)
    readonly property int unread: Moodle.notices.filter(n => !n.read).length
    readonly property int step: 12
    readonly property int weeks: 5
    readonly property int colW: 7 * root.step + 86
    readonly property int fits: Math.max(1, Math.floor((page.width + 28) / (root.colW + 28)))
    readonly property var board: root.pending.slice(0, root.fits)
    readonly property var later: root.pending.slice(root.fits)

    function tint(when: int): color {
        const h = (when - Date.now() / 1000) / 3600;
        return h < 0 ? Theme.error : h < 24 ? Theme.error : h < 72 ? Theme.warning : Theme.accent;
    }

    function summary(): string {
        const soon = root.pending.filter(d => d.when < Date.now() / 1000 + 1209600).length;
        const parts = [];
        parts.push(soon === 0 ? "Nothing due in the next two weeks" : soon === 1 ? "1 deadline in the next two weeks" : `${soon} deadlines in the next two weeks`);
        if (root.unread)
            parts.push(root.unread === 1 ? "1 unread notification" : `${root.unread} unread notifications`);
        return parts.join(", ");
    }

    Empty {
        anchors.centerIn: parent
        visible: Moodle.missing
        glyph: "cloud-off"
        title: "Nothing synced yet"
        detail: "Run system-manager moodle login in a terminal."
    }

    Flickable {
        id: page
        anchors.fill: parent
        anchors.margins: 32
        anchors.rightMargin: 24
        visible: Moodle.ready
        contentHeight: body.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: body
            width: page.width
            spacing: 0

            Text {
                Layout.fillWidth: true
                text: Qt.formatDate(new Date(), "dddd, d MMMM")
                elide: Text.ElideRight
                font.family: Style.family
                font.pixelSize: Style.display
                font.weight: Font.DemiBold
                color: Style.text
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: 4
                text: root.summary()
                elide: Text.ElideRight
                font.family: Style.family
                font.pixelSize: Style.row
                color: Style.dim
            }

            Heading {
                Layout.topMargin: 36
                visible: root.board.length > 0
                text: "Due soon"
            }

            Row {
                Layout.topMargin: 14
                visible: root.board.length > 0
                spacing: 28

                Repeater {
                    model: root.board

                    delegate: Item {
                        id: col

                        required property var modelData
                        readonly property int days: Moodle.days(col.modelData.when)
                        readonly property color tint: root.tint(col.modelData.when)

                        width: root.colW
                        height: colBody.implicitHeight

                        HoverHandler {
                            id: colHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: Moodle.browse(col.modelData.url)
                        }

                        Hint {
                            onActivated: Moodle.browse(col.modelData.url)
                        }

                        Column {
                            id: colBody
                            width: parent.width
                            spacing: 6

                            Item {
                                width: 7 * root.step
                                height: root.weeks * root.step

                                Repeater {
                                    model: 7 * root.weeks

                                    Rectangle {
                                        required property int index
                                        x: (index % 7) * root.step
                                        y: (root.weeks - 1 - Math.floor(index / 7)) * root.step
                                        width: root.step - 4
                                        height: root.step - 4
                                        radius: Style.r(3)
                                        color: index < col.days ? col.tint : Theme.alpha(Theme.fg, colHover.hovered ? 0.16 : 0.08)
                                    }
                                }
                            }

                            Item {
                                width: 1
                                height: 4
                            }

                            Text {
                                width: parent.width
                                text: Moodle.code(col.modelData.course)
                                elide: Text.ElideRight
                                font.family: Style.monoFamily
                                font.pixelSize: Style.tiny
                                font.letterSpacing: 0.6
                                color: col.tint
                            }

                            Text {
                                width: parent.width
                                text: Moodle.tidy(col.modelData.name)
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                font.family: Style.family
                                font.pixelSize: Style.body
                                font.weight: Font.Medium
                                color: colHover.hovered ? Theme.accent : Style.text
                            }

                            Text {
                                width: parent.width
                                text: Moodle.until(col.modelData.when) + ", " + Qt.formatDateTime(new Date(col.modelData.when * 1000), "ddd d MMM")
                                elide: Text.ElideRight
                                font.family: Style.family
                                font.pixelSize: Style.small
                                color: Theme.time
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 40
                spacing: 32

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 2
                    Layout.alignment: Qt.AlignTop
                    visible: root.later.length > 0
                    spacing: 4

                    Heading {
                        text: "Later"
                    }

                    Repeater {
                        model: root.later

                        delegate: DeadlineRow {
                            required property var modelData
                            Layout.fillWidth: true
                            event: modelData
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 3
                    Layout.alignment: Qt.AlignTop
                    visible: Moodle.notices.length > 0
                    spacing: 8

                    Heading {
                        text: "Notifications"
                    }

                    Repeater {
                        model: ScriptModel {
                            values: Moodle.notices
                            objectProp: "id"
                        }

                        delegate: Rectangle {
                            id: notice

                            required property var modelData
                            readonly property var head: Moodle.subject(notice.modelData.subject)
                            readonly property string preview: Moodle.preview(notice.modelData.text, notice.head.text)

                            Layout.fillWidth: true
                            implicitHeight: noticeBody.implicitHeight + 26
                            radius: Style.r(12)
                            color: noticeHover.hovered ? Theme.bgAlt : Style.well

                            Behavior on color {
                                ColorAnimation {
                                    duration: 140
                                }
                            }

                            HoverHandler {
                                id: noticeHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: Moodle.browse(notice.modelData.url)
                            }

                            Hint {
                                onActivated: Moodle.browse(notice.modelData.url)
                            }

                            ColumnLayout {
                                id: noticeBody
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 4

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle {
                                        visible: !notice.modelData.read
                                        Layout.preferredWidth: 7
                                        Layout.preferredHeight: 7
                                        radius: Style.r(4)
                                        color: Theme.accent
                                    }

                                    Text {
                                        visible: notice.head.code !== ""
                                        text: notice.head.code
                                        font.family: Style.monoFamily
                                        font.pixelSize: Style.tiny
                                        font.letterSpacing: 0.6
                                        color: Theme.named
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: notice.head.text
                                        elide: Text.ElideRight
                                        font.family: Style.family
                                        font.pixelSize: Style.row
                                        font.weight: Font.Medium
                                        color: Style.text
                                    }

                                    Text {
                                        text: Moodle.stamp(notice.modelData.time)
                                        font.family: Style.family
                                        font.pixelSize: Style.small
                                        color: Theme.time
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    visible: notice.preview !== ""
                                    text: notice.preview
                                    maximumLineCount: 2
                                    wrapMode: Text.WordWrap
                                    elide: Text.ElideRight
                                    font.family: Style.family
                                    font.pixelSize: Style.body
                                    color: Style.muted
                                }
                            }
                        }
                    }
                }
            }

            Item {
                Layout.preferredHeight: 24
            }
        }
    }

    FastScroll {
        view: page
    }
}
