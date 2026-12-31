import QtQuick
import QtQuick.Layouts
import "root:/singletons"
import "root:/components"
import "root:/store"

Rectangle {
    id: root

    signal stirred

    readonly property var m: Mail.message
    readonly property var head: Mail.current
    readonly property bool ready: Mail.messageReady && Mail.message.uid === Mail.uid

    color: Style.clear

    ColumnLayout {
        anchors.fill: parent
        visible: !!root.head
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 62
            Layout.leftMargin: 22
            Layout.rightMargin: 14
            spacing: 2

            Item {
                Layout.fillWidth: true
            }

            IconButton {
                visible: root.ready && !!Mail.folder && Mail.folder.role === "drafts"
                glyph: "pencil"
                onActivated: Mail.compose("draft")
            }

            IconButton {
                glyph: "reply"
                onActivated: Mail.compose("reply")
            }

            IconButton {
                glyph: "reply-all"
                onActivated: Mail.compose("all")
            }

            IconButton {
                glyph: "forward"
                onActivated: Mail.compose("forward")
            }

            Item {
                Layout.preferredWidth: 10
            }

            IconButton {
                visible: root.ready && root.m.kind === "web"
                glyph: "file-text"
                active: Mail.simple
                onActivated: Mail.simple = !Mail.simple
            }

            IconButton {
                glyph: root.head && root.head.seen ? "mail" : "mail-open"
                onActivated: Mail.toggleSeen()
            }

            IconButton {
                glyph: "flag"
                active: !!root.head && root.head.flagged
                onActivated: Mail.toggleFlag()
            }

            IconButton {
                visible: Mail.folderPath !== "INBOX"
                glyph: "inbox"
                onActivated: Mail.toInbox()
            }

            IconButton {
                visible: !!Mail.archive && Mail.folderPath !== Mail.archive.path
                glyph: "archive"
                onActivated: Mail.file()
            }

            IconButton {
                glyph: "trash-2"
                onActivated: Mail.remove()
            }
        }

        ColumnLayout {
            id: page

            Layout.fillWidth: true
            Layout.leftMargin: 22
            Layout.rightMargin: 22
            Layout.maximumWidth: 900
            spacing: 14
            Text {
                Layout.fillWidth: true
                text: root.head ? root.head.subject : ""
                wrapMode: Text.Wrap
                font.family: Style.family
                font.pixelSize: Math.round(Style.title * 1.15)
                font.weight: Font.DemiBold
                color: Style.text
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    Layout.alignment: Qt.AlignTop
                    color: Theme.alpha(Theme.accent, 0.18)

                    Text {
                        anchors.centerIn: parent
                        text: root.head ? (root.head.name.match(/[A-Za-zÀ-ÿ0-9]/)?.[0] ?? "?").toUpperCase() : ""
                        font.family: Style.family
                        font.pixelSize: Style.row
                        font.weight: Font.DemiBold
                        color: Theme.accent
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: root.head ? root.head.name : ""
                            font.family: Style.family
                            font.pixelSize: Style.row
                            font.weight: Font.DemiBold
                            color: Theme.named
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: !!root.head && root.head.name !== root.head.addr
                            text: root.head ? root.head.addr : ""
                            elide: Text.ElideRight
                            font.family: Style.family
                            font.pixelSize: Style.small
                            color: Style.muted
                        }

                        Text {
                            text: root.head ? Mail.longStamp(root.head.ts) : ""
                            font.family: Style.family
                            font.pixelSize: Style.small
                            color: Theme.time
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.head ? "To " + (Mail.people(root.head.to) || "undisclosed recipients") + (root.head.cc && root.head.cc.length ? `, cc ${Mail.people(root.head.cc)}` : "") : ""
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        font.family: Style.family
                        font.pixelSize: Style.small
                        color: Style.dim
                    }
                }
            }

            Flow {
                Layout.fillWidth: true
                visible: root.ready && root.m.attachments.length > 0
                spacing: 8

                Repeater {
                    model: root.ready ? root.m.attachments : []

                    delegate: Rectangle {
                        id: chip

                        required property var modelData

                        width: Math.min(page.width, chipRow.implicitWidth + 20)
                        height: 46
                        radius: Style.r(10)
                        color: chipHover.hovered ? Theme.bgAlt : Style.well

                        HoverHandler {
                            id: chipHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: Mail.openFile(chip.modelData.path)
                        }

                        RowLayout {
                            id: chipRow
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 6
                            spacing: 10

                            Icon {
                                text: chip.modelData.type.startsWith("image/") ? "image" : chip.modelData.type === "application/pdf" ? "file-text" : "file-text"
                                size: 20
                                color: Theme.kind
                            }

                            Column {
                                Layout.fillWidth: true

                                Text {
                                    width: Math.min(implicitWidth, 260)
                                    text: chip.modelData.name
                                    elide: Text.ElideMiddle
                                    font.family: Style.family
                                    font.pixelSize: Style.body
                                    color: Style.text
                                }

                                Text {
                                    text: Mail.size(chip.modelData.size)
                                    font.family: Style.family
                                    font.pixelSize: Style.tiny
                                    color: Theme.number
                                }
                            }

                            IconButton {
                                glyph: "download"
                                onActivated: Mail.saveFile(chip.modelData.path)
                            }
                        }
                    }
                }
            }


        }

        Item {
            id: bodyArea

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: 12

            readonly property bool web: root.ready && root.m.kind === "web" && !Mail.simple
            property bool webUsed: false

            onWebChanged: if (web)
                webUsed = true

            Connections {
                target: root
                enabled: !bodyArea.webUsed
                function onStirred(): void {
                    warmup.restart();
                }
            }

            Timer {
                id: warmup
                interval: 2000
                running: !bodyArea.webUsed
                onTriggered: bodyArea.webUsed = true
            }

            Connections {
                target: Mail
                enabled: !bodyArea.webUsed
                function onUidChanged(): void {
                    warmup.restart();
                }
                function onFolderPathChanged(): void {
                    warmup.restart();
                }
                function onQueryChanged(): void {
                    warmup.restart();
                }
                function onDraftChanged(): void {
                    warmup.restart();
                }
            }

            Skeleton {
                x: 10
                width: Math.min(parent.width - 20, 860)
                rowHeight: 46
                count: 5
                loading: Mail.uid !== 0 && !root.ready && !Mail.failed
            }

            Column {
                x: 22
                y: 4
                visible: !root.ready && Mail.failed
                spacing: 8

                Text {
                    text: "Couldn't load this message."
                    font.family: Style.family
                    font.pixelSize: Style.body
                    color: Theme.warning
                }

                Text {
                    text: "Retry"
                    font.family: Style.family
                    font.pixelSize: Style.body
                    font.underline: true
                    color: Theme.accent

                    TapHandler {
                        onTapped: Mail.fetch()
                    }

                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                    }
                }
            }

            Loader {
                anchors.fill: parent
                active: bodyArea.webUsed
                asynchronous: true
                visible: bodyArea.web
                source: "WebBody.qml"
                onLoaded: item.page = Qt.binding(() => bodyArea.web ? root.m.web : "")
            }

            Flickable {
                id: flick

                anchors.fill: parent
                visible: root.ready && !bodyArea.web
                clip: true
                contentWidth: width
                contentHeight: bodyText.implicitHeight + 40
                boundsBehavior: Flickable.StopAtBounds

                TextEdit {
                    id: bodyText

                    x: 22
                    width: Math.min(flick.width - 44, 860)
                    readOnly: true
                    selectByMouse: true
                    textFormat: root.ready && root.m.kind === "markdown" && !Mail.simple ? TextEdit.MarkdownText : TextEdit.RichText
                    wrapMode: TextEdit.Wrap
                    text: !root.ready ? "" : root.m.kind === "markdown" && !Mail.simple ? root.m.markdown : root.m.html
                    font.family: Style.family
                    font.pixelSize: Style.row
                    color: Style.text
                    selectionColor: Theme.accent
                    selectedTextColor: Style.onAccent
                    onLinkActivated: link => Qt.openUrlExternally(link)

                    HoverHandler {
                        cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor
                    }
                }
            }
        }
    }
}
