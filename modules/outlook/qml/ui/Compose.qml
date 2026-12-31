import QtQuick
import QtQuick.Layouts
import "root:/singletons"
import "root:/components"
import "root:/store"

Rectangle {
    id: root

    signal done

    readonly property var d: Mail.draft

    function focusStart(): void {
        Qt.callLater(() => to.input.forceActiveFocus());
    }

    function focusBody(): void {
        Qt.callLater(() => {
            body.forceActiveFocus();
            body.cursorPosition = 0;
        });
    }

    function leave(): void {
        Mail.discard();
        root.done();
    }

    color: Style.clear

    Keys.onPressed: event => {
        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && event.modifiers & Qt.ControlModifier) {
            Mail.send();
            event.accepted = true;
        } else if (event.key === Qt.Key_Escape) {
            root.done();
            event.accepted = true;
        }
    }

    Connections {
        target: Mail
        function onDraftChanged(): void {
            if (!body.activeFocus && body.text !== (Mail.draft.body ?? ""))
                body.text = Mail.draft.body ?? "";
        }
    }

    DropArea {
        id: drop
        anchors.fill: parent
        keys: ["text/uri-list"]
        onDropped: event => {
            for (const url of event.urls)
                Mail.attach(String(url));
            event.accept();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 22
        anchors.rightMargin: 14
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 62
            spacing: 6

            Text {
                Layout.fillWidth: true
                text: root.d.draft ? "Draft" : !root.d.reply ? "New message" : root.d.reply.mode === "forward" ? "Forward" : "Reply"
                font.family: Style.family
                font.pixelSize: Style.title
                font.weight: Font.DemiBold
                color: Style.text
            }

            IconButton {
                glyph: "paperclip"
                onActivated: Mail.pick()
            }

            IconButton {
                glyph: "trash-2"
                onActivated: root.leave()
            }

            Rectangle {
                Layout.preferredWidth: sendRow.implicitWidth + 24
                Layout.preferredHeight: 34
                radius: Style.r(10)
                color: Mail.sending ? Style.well : (sendHover.hovered ? Qt.lighter(Theme.accent, 1.1) : Theme.accent)

                HoverHandler {
                    id: sendHover
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: Mail.send()
                }

                Row {
                    id: sendRow
                    anchors.centerIn: parent
                    spacing: 6

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "send"
                        size: 15
                        color: Mail.sending ? Style.muted : Style.onAccent
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Mail.sending ? "Sending…" : "Send"
                        font.family: Style.family
                        font.pixelSize: Style.body
                        font.weight: Font.DemiBold
                        color: Mail.sending ? Style.muted : Style.onAccent
                    }
                }
            }
        }

        Field {
            id: to
            Layout.fillWidth: true
            label: "To"
            value: root.d.to ?? ""
            onEdited: text => Mail.edit("to", text)
            KeyNavigation.tab: cc.input
        }

        Field {
            id: cc
            Layout.fillWidth: true
            label: "Cc"
            value: root.d.cc ?? ""
            onEdited: text => Mail.edit("cc", text)
            KeyNavigation.tab: subject.input
        }

        Field {
            id: subject
            Layout.fillWidth: true
            label: "Subject"
            value: root.d.subject ?? ""
            suggests: false
            onEdited: text => Mail.edit("subject", text)
            KeyNavigation.tab: body
        }

        Flow {
            Layout.fillWidth: true
            Layout.topMargin: 10
            visible: (root.d.attachments ?? []).length > 0
            spacing: 6

            Repeater {
                model: root.d.attachments ?? []

                delegate: Rectangle {
                    id: chip

                    required property string modelData

                    width: chipRow.implicitWidth + 16
                    height: 30
                    radius: Style.r(8)
                    color: Style.well

                    Row {
                        id: chipRow
                        anchors.verticalCenter: parent.verticalCenter
                        x: 10
                        spacing: 6

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "paperclip"
                            size: 14
                            color: Theme.kind
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, 260)
                            text: chip.modelData.split("/").pop()
                            elide: Text.ElideMiddle
                            font.family: Style.family
                            font.pixelSize: Style.small
                            color: Style.text
                        }

                        IconButton {
                            anchors.verticalCenter: parent.verticalCenter
                            implicitWidth: 22
                            implicitHeight: 22
                            glyph: "x"
                            onActivated: Mail.detach(chip.modelData)
                        }
                    }
                }
            }
        }

        Flickable {
            id: flick

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: 12
            Layout.bottomMargin: 12
            clip: true
            contentWidth: width
            contentHeight: body.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            function follow(r): void {
                if (contentY >= r.y)
                    contentY = r.y;
                else if (contentY + height <= r.y + r.height)
                    contentY = r.y + r.height - height;
            }

            TextEdit {
                id: body

                width: Math.min(flick.width - 8, 860)
                onTextChanged: if (activeFocus)
                    Mail.edit("body", text)
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                selectByMouse: true
                font.family: Style.family
                font.pixelSize: Style.row
                color: Style.text
                selectionColor: Theme.accent
                selectedTextColor: Style.onAccent
                onCursorRectangleChanged: flick.follow(cursorRectangle)

                Text {
                    visible: !body.text
                    text: "Message"
                    font: body.font
                    color: Style.faint
                }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: drop.containsDrag
        color: Theme.alpha(Theme.accent, 0.12)

        Text {
            anchors.centerIn: parent
            text: "Drop to attach"
            font.family: Style.family
            font.pixelSize: Style.title
            color: Theme.accent
        }
    }
}
