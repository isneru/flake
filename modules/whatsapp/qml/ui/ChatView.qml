import QtQuick
import QtQuick.Layouts
import Quickshell
import "root:/singletons"
import "root:/components"
import "root:/store"

Item {
    id: root

    property alias list: view

    signal leave

    function write(): void {
        input.forceActiveFocus();
    }

    function submit(): void {
        if (Chats.editing)
            Chats.commitEdit(input.text);
        else
            Chats.send(input.text);
        input.text = "";
    }

    function openFind(): void {
        if (!Chats.chat)
            return;
        finding.open = true;
        findField.forceActiveFocus();
        findField.selectAll();
    }

    function toEnd(): void {
        view.stick = true;
        view.positionViewAtEnd();
    }

    readonly property bool linked: Chats.state !== "logged-out" && (Chats.state !== "" || Chats.chats.length > 0)

    readonly property var token: {
        const pos = input.cursorPosition;
        const m = input.text.slice(0, pos).match(/(?:^|[\s(])@([^@\n]{0,40})$/);
        return m ? {
            start: pos - m[1].length - 1,
            query: m[1].toLowerCase()
        } : null;
    }
    readonly property var matches: {
        if (!root.token)
            return [];
        const q = root.token.query;
        const digits = /^\+?\d+$/.test(q) ? q.replace("+", "") : "";
        const hits = Chats.members.filter(m => m.name.toLowerCase().includes(q) || (digits && m.number.includes(digits)));
        return hits.filter(m => m.name.toLowerCase().startsWith(q)).concat(hits.filter(m => !m.name.toLowerCase().startsWith(q)));
    }
    property int dismissed: -1
    property int choice: 0
    readonly property bool tagging: input.activeFocus && root.matches.length > 0 && root.token.start !== root.dismissed

    onTokenChanged: if (!root.token)
        root.dismissed = -1
    onMatchesChanged: root.choice = 0

    function tag(m): void {
        const start = root.token.start;
        const s = `@${m.name} `;
        input.remove(start, input.cursorPosition);
        input.insert(start, s);
        input.cursorPosition = start + s.length;
    }

    Connections {
        target: Chats
        function onJidChanged(): void {
            view.stick = true;
            input.text = "";
            finding.open = false;
        }
        function onDividerChanged(): void {
            if (!Chats.divider)
                return;
            view.stick = false;
            Qt.callLater(() => {
                const i = Chats.indexOf(Chats.divider);
                if (i >= 0)
                    view.positionViewAtIndex(i, ListView.Beginning);
            });
        }
        function onSeek(key: string): void {
            const i = Chats.indexOf(key);
            if (i < 0)
                return;
            view.stick = false;
            view.positionViewAtIndex(i, ListView.Center);
        }
        function onEditingChanged(): void {
            if (Chats.editing) {
                input.text = Chats.editing.text;
                input.cursorPosition = input.length;
                input.forceActiveFocus();
            }
        }
        function onDoomedChanged(): void {
            if (Chats.doomed)
                confirm.forceActiveFocus();
            else if (confirm.activeFocus)
                root.leave();
        }
        function onSent(): void {
            view.stick = true;
            view.positionViewAtEnd();
        }
        function onCompose(): void {
            input.forceActiveFocus();
        }
        function onTextPaste(): void {
            input.paste();
        }
        function onUnsent(jid: string, text: string): void {
            if (jid === Chats.jid && input.text === "")
                input.text = text;
        }
        function onAttachmentsChanged(): void {
            if (Chats.attachments.length)
                prompt.forceActiveFocus();
            else if (prompt.activeFocus)
                root.leave();
        }
    }

    Item {
        anchors.fill: parent
        visible: !root.linked || !Chats.chat

        Column {
            anchors.centerIn: parent
            spacing: 14

            Empty {
                glyph: !Chats.ready ? "" : root.linked ? "messages-square" : "unlink"
                title: !Chats.ready ? "" : root.linked ? "No chats yet" : "Not linked"
                detail: root.linked || !Chats.ready ? "" : "Link this computer as a WhatsApp device"
            }

            Rectangle {
                visible: Chats.ready && !root.linked
                anchors.horizontalCenter: parent.horizontalCenter
                width: linkLabel.implicitWidth + 24
                height: 30
                radius: Style.r(8)
                color: linkHover.hovered ? Theme.accent : Style.picked

                HoverHandler {
                    id: linkHover
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: Quickshell.execDetached(["kitty", "--title", "WhatsApp login", "-e", "system-manager", "whatsapp", "login"])
                }

                Text {
                    id: linkLabel
                    anchors.centerIn: parent
                    text: "Link device"
                    font.family: Style.family
                    font.pixelSize: Style.body
                    font.weight: Font.Medium
                    color: linkHover.hovered ? Style.onAccent : Style.text
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        visible: root.linked && !!Chats.chat
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            Layout.leftMargin: 18
            Layout.rightMargin: 12
            spacing: 10

            IconButton {
                visible: !Chats.sidebar
                glyph: "panel-left-open"
                onActivated: Chats.sidebar = true
            }

            Avatar {
                size: 40
                name: Chats.chat ? Chats.chat.name : ""
                source: Chats.chat ? Chats.chat.avatar ?? "" : ""
                group: !!Chats.chat && Chats.chat.group
            }

            Column {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    width: parent.width
                    text: Chats.chat ? Chats.chat.name : ""
                    elide: Text.ElideRight
                    font.family: Style.family
                    font.pixelSize: Style.title
                    font.weight: Font.DemiBold
                    color: Style.text
                }

                Text {
                    width: parent.width
                    text: Chats.seenLine(Chats.chat)
                    elide: Text.ElideRight
                    font.family: Style.family
                    font.pixelSize: Style.small
                    font.italic: !!Chats.chat && !!Chats.chat.typing
                    color: Chats.chat && (Chats.chat.typing || Chats.chat.online) ? Theme.success : Style.muted
                }
            }

            Icon {
                visible: !!Chats.chat && Chats.chat.muted
                text: "bell-off"
                size: 16
                color: Style.muted
            }

            IconButton {
                glyph: "search"
                active: finding.open
                onActivated: finding.open ? (finding.open = false, Chats.find = "") : root.openFind()
            }

            IconButton {
                glyph: "folder-open"
                onActivated: Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && xdg-open "$1"', "sh", `${Quickshell.env("XDG_RUNTIME_DIR")}/whatsapp-media/${Chats.jid.split("@")[0]}`])
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.border
        }

        Rectangle {
            id: finding

            property bool open: false

            visible: finding.open
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            color: Theme.bgDim

            onOpenChanged: if (!finding.open)
                Chats.find = ""

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 10
                spacing: 8

                Icon {
                    text: "search"
                    size: 16
                    color: findField.activeFocus ? Theme.accent : Style.muted
                }

                TextInput {
                    id: findField
                    Layout.fillWidth: true
                    text: Chats.find
                    onTextChanged: Chats.find = text
                    font.family: Style.family
                    font.pixelSize: Style.body
                    color: Style.text
                    selectionColor: Theme.accent
                    selectedTextColor: Style.onAccent
                    clip: true
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape) {
                            finding.open = false;
                            root.leave();
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            if (event.modifiers & Qt.ShiftModifier)
                                Chats.step(-1);
                            else
                                root.leave();
                        } else if (event.key === Qt.Key_Up || (event.key === Qt.Key_P && (event.modifiers & Qt.ControlModifier))) {
                            Chats.step(1);
                        } else if (event.key === Qt.Key_Down || (event.key === Qt.Key_N && (event.modifiers & Qt.ControlModifier))) {
                            Chats.step(-1);
                        } else {
                            return;
                        }
                        event.accepted = true;
                    }

                    Text {
                        anchors.fill: parent
                        visible: !findField.text
                        text: "Find in chat"
                        font: findField.font
                        color: Style.faint
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                Text {
                    visible: !!Chats.find
                    text: Chats.hits.length ? `${Chats.hit + 1} of ${Chats.hits.length}` : "no matches"
                    font.family: Style.family
                    font.pixelSize: Style.small
                    color: Chats.hits.length ? Theme.number : Theme.warning
                }

                IconButton {
                    glyph: "chevron-up"
                    onActivated: Chats.step(1)
                }

                IconButton {
                    glyph: "chevron-down"
                    onActivated: Chats.step(-1)
                }

                IconButton {
                    glyph: "x"
                    onActivated: {
                        finding.open = false;
                        root.leave();
                    }
                }
            }
        }

        ListView {
            id: view

            property bool stick: true
            property real lastY: 0
            property int seenCount: 0

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            topMargin: 8
            bottomMargin: 8
            boundsBehavior: Flickable.StopAtBounds
            model: Chats.thread
            cacheBuffer: 1200
            reuseItems: true

            delegate: Bubble {}

            function pin(): void {
                if (view.stick)
                    view.positionViewAtEnd();
            }

            onContentYChanged: {
                if (view.moving && view.contentY < view.lastY - 0.5)
                    view.stick = false;
                else if (view.contentY + view.height >= view.originY + view.contentHeight - 4)
                    view.stick = true;
                view.lastY = view.contentY;
            }
            onStickChanged: view.seenCount = view.count

            Skeleton {
                parent: view
                y: 8
                width: Math.min(view.width, 560)
                face: true
                loading: Chats.jid !== "" && !Chats.threadReady
            }

            Rectangle {
                id: jump

                readonly property int fresh: Math.max(0, view.count - view.seenCount)

                visible: !view.stick && view.contentHeight > view.height
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 16
                width: jumpRow.implicitWidth + 16
                height: 34
                color: jumpHover.hovered ? Theme.accent : jump.fresh ? Theme.alpha(Theme.accent, 0.25) : Theme.bgAlt
                border.width: 1
                border.color: Theme.edge

                HoverHandler {
                    id: jumpHover
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: root.toEnd()
                }

                Row {
                    id: jumpRow
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        visible: jump.fresh > 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: jump.fresh === 1 ? "1 new" : `${jump.fresh} new`
                        font.family: Style.family
                        font.pixelSize: Style.small
                        font.weight: Font.DemiBold
                        color: jumpHover.hovered ? Style.onAccent : Theme.accent
                    }

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "chevrons-down"
                        size: 18
                        color: jumpHover.hovered ? Style.onAccent : Style.text
                    }
                }
            }
            onCountChanged: Qt.callLater(view.pin)
            onContentHeightChanged: Qt.callLater(view.pin)
        }

        Text {
            visible: !!Chats.error || !!Chats.notice
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            text: Chats.notice || Chats.error
            elide: Text.ElideRight
            font.family: Style.family
            font.pixelSize: Style.small
            color: Chats.notice ? Theme.accent : Theme.error
        }

        Rectangle {
            visible: !!Chats.editing
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            color: Theme.bgDim

            Rectangle {
                width: 2
                height: parent.height
                color: Theme.warning
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 10
                spacing: 8

                Icon {
                    text: "pencil"
                    size: 16
                    color: Theme.warning
                }

                Column {
                    Layout.fillWidth: true

                    Text {
                        text: "Editing"
                        font.family: Style.family
                        font.pixelSize: Style.tiny
                        font.weight: Font.DemiBold
                        color: Theme.warning
                    }

                    Text {
                        width: parent.width
                        text: Chats.editing ? Chats.editing.text.replace(/\s+/g, " ") : ""
                        elide: Text.ElideRight
                        font.family: Style.family
                        font.pixelSize: Style.small
                        color: Style.dim
                    }
                }

                IconButton {
                    glyph: "x"
                    onActivated: {
                        Chats.editing = null;
                        input.text = "";
                    }
                }
            }
        }

        Item {
            visible: !!Chats.reply
            Layout.fillWidth: true
            Layout.preferredHeight: replyRow.implicitHeight + 6

            Rectangle {
                id: replyCard

                readonly property color tint: Style.tint(Chats.reply ? Chats.reply.who : "")

                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                anchors.topMargin: 6
                radius: Style.r(14)
                color: Style.surface

                RowLayout {
                    id: replyRow
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 6
                    spacing: 8

                    Column {
                        Layout.fillWidth: true
                        Layout.topMargin: 7
                        Layout.bottomMargin: 7
                        spacing: 1

                        Text {
                            width: parent.width
                            text: Chats.reply ? Chats.reply.who : ""
                            elide: Text.ElideRight
                            font.family: Style.family
                            font.pixelSize: Style.tiny
                            font.weight: Font.DemiBold
                            color: replyCard.tint
                        }

                        Text {
                            width: parent.width
                            text: Chats.reply ? Chats.reply.text.replace(/\s+/g, " ") : ""
                            elide: Text.ElideRight
                            font.family: Style.family
                            font.pixelSize: Style.small
                            color: Style.dim
                        }
                    }

                    IconButton {
                        glyph: "x"
                        onActivated: Chats.reply = null
                    }
                }
            }
        }

        ListView {
            id: tags
            visible: root.tagging
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(count, 5) * 32
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.tagging ? root.matches : []
            currentIndex: root.choice
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

            delegate: Rectangle {
                id: tagRow

                required property var modelData
                required property int index

                readonly property bool chosen: tagRow.index === root.choice

                width: tags.width
                height: 32
                radius: Style.r(9)
                color: tagRow.chosen ? Theme.accent : tagHover.hovered ? Theme.bgAlt : Theme.bgDim

                HoverHandler {
                    id: tagHover
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: root.tag(tagRow.modelData)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        text: `@${tagRow.modelData.name}`
                        elide: Text.ElideRight
                        font.family: Style.family
                        font.pixelSize: Style.body
                        font.weight: Font.Medium
                        color: tagRow.chosen ? Style.onAccent : Style.text
                    }

                    Text {
                        visible: !!tagRow.modelData.number && tagRow.modelData.name !== `+${tagRow.modelData.number}`
                        Layout.maximumWidth: tags.width / 3
                        text: `+${tagRow.modelData.number}`
                        elide: Text.ElideLeft
                        font.family: Style.family
                        font.pixelSize: Style.small
                        color: tagRow.chosen ? Style.onAccent : Theme.number
                    }
                }
            }
        }

        Rectangle {
            id: composer

            readonly property bool ready: input.text.trim().length > 0

            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(input.contentHeight, 120) + 38
            color: Style.clear

            Rectangle {
                anchors.fill: parent
                anchors.margins: 10
                anchors.topMargin: 4
                radius: Style.r(14)
                color: input.activeFocus ? Style.picked : Style.well

                IconButton {
                    id: attach
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "paperclip"
                    onActivated: Chats.pick()
                }

                Rectangle {
                    id: send
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34
                    height: 34
                    radius: Style.r(10)
                    color: composer.ready ? (sendHover.hovered ? Theme.alpha(Theme.accent, 0.8) : Theme.accent) : Style.clear

                    HoverHandler {
                        id: sendHover
                        cursorShape: composer.ready ? Qt.PointingHandCursor : Qt.ArrowCursor
                    }

                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: if (composer.ready)
                            root.submit()
                    }

                    Icon {
                        anchors.centerIn: parent
                        text: Chats.editing ? "check" : "send"
                        size: 18
                        color: composer.ready ? Style.onAccent : Style.faint
                    }
                }

                Flickable {
                    id: scroller
                    anchors.fill: parent
                    anchors.leftMargin: 46
                    anchors.rightMargin: 50
                    anchors.topMargin: 12
                    anchors.bottomMargin: 12
                    contentHeight: input.contentHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    TextEdit {
                        id: input
                        width: scroller.width
                        wrapMode: TextEdit.Wrap
                        font.family: Style.family
                        font.pixelSize: Style.row
                        color: Style.text
                        selectionColor: Theme.accent
                        selectedTextColor: Style.onAccent
                        onCursorRectangleChanged: {
                            if (cursorRectangle.y < scroller.contentY)
                                scroller.contentY = cursorRectangle.y;
                            else if (cursorRectangle.y + cursorRectangle.height > scroller.contentY + scroller.height)
                                scroller.contentY = cursorRectangle.y + cursorRectangle.height - scroller.height;
                        }
                        onTextChanged: if (activeFocus && text && !Chats.editing)
                            Chats.typing(true)

                        Keys.onPressed: event => {
                            if (root.tagging) {
                                const n = root.matches.length;
                                event.accepted = true;
                                if (event.key === Qt.Key_Down || (event.key === Qt.Key_N && (event.modifiers & Qt.ControlModifier)))
                                    root.choice = (root.choice + 1) % n;
                                else if (event.key === Qt.Key_Up || (event.key === Qt.Key_P && (event.modifiers & Qt.ControlModifier)))
                                    root.choice = (root.choice - 1 + n) % n;
                                else if (event.key === Qt.Key_Tab || ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)))
                                    root.tag(root.matches[root.choice]);
                                else if (event.key === Qt.Key_Escape)
                                    root.dismissed = root.token.start;
                                else
                                    event.accepted = false;
                                if (event.accepted)
                                    return;
                            }
                            if (event.key === Qt.Key_Escape) {
                                if (Chats.editing) {
                                    Chats.editing = null;
                                    input.text = "";
                                }
                                root.leave();
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Up && !input.text) {
                                const last = Chats.lastEditable();
                                if (last)
                                    Chats.edit(last);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_V && (event.modifiers & Qt.ControlModifier)) {
                                Chats.paste();
                                event.accepted = true;
                            } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                                root.submit();
                                event.accepted = true;
                            }
                        }

                        Text {
                            anchors.fill: parent
                            visible: !input.text
                            text: "Message"
                            elide: Text.ElideRight
                            font: input.font
                            color: Style.faint
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: !!Chats.doomed
        color: Theme.alpha(Theme.bg, 0.75)
        z: 10

        TapHandler {
            onTapped: Chats.doomed = null
        }

        Rectangle {
            id: confirm

            anchors.centerIn: parent
            width: Math.min(parent.width - 60, 420)
            height: confirmCard.implicitHeight + 36
            color: Theme.bgAlt
            border.color: Theme.edge
            border.width: 1

            TapHandler {
                onTapped: {}
            }

            Keys.onPressed: event => {
                event.accepted = true;
                if (event.key === Qt.Key_Escape || event.text === "n")
                    Chats.doomed = null;
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.text === "y")
                    Chats.remove();
            }

            ColumnLayout {
                id: confirmCard
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 18
                spacing: 12

                Text {
                    text: "Delete for everyone?"
                    font.family: Style.family
                    font.pixelSize: Style.row
                    font.weight: Font.DemiBold
                    color: Style.text
                }

                Text {
                    Layout.fillWidth: true
                    text: Chats.doomed ? Chats.doomed.text.replace(/\s+/g, " ") : ""
                    maximumLineCount: 3
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                    font.family: Style.family
                    font.pixelSize: Style.body
                    color: Style.dim
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Repeater {
                        model: [
                            {
                                label: "Delete - y",
                                danger: true
                            },
                            {
                                label: "Keep - n",
                                danger: false
                            }
                        ]

                        delegate: Rectangle {
                            id: button

                            required property var modelData

                            Layout.fillWidth: true
                            implicitHeight: 34
                            radius: Style.r(9)
                            color: buttonHover.hovered ? (button.modelData.danger ? Theme.error : Theme.accent) : Style.picked

                            HoverHandler {
                                id: buttonHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: button.modelData.danger ? Chats.remove() : (Chats.doomed = null)
                            }

                            Text {
                                anchors.centerIn: parent
                                text: button.modelData.label
                                font.family: Style.family
                                font.pixelSize: Style.body
                                font.weight: Font.Medium
                                color: buttonHover.hovered ? Style.onAccent : button.modelData.danger ? Theme.error : Style.text
                            }
                        }
                    }
                }
            }
        }
    }

    DropArea {
        id: drop
        anchors.fill: parent
        enabled: !!Chats.chat
        keys: ["text/uri-list"]
        onDropped: event => {
            for (const url of event.urls) {
                const s = url.toString();
                if (s.startsWith("file://"))
                    Chats.attach(decodeURIComponent(s.slice(7)));
            }
            event.accept(Qt.CopyAction);
        }
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: 12
        visible: drop.containsDrag
        z: 11
        color: Theme.alpha(Theme.bg, 0.8)

        Text {
            anchors.centerIn: parent
            text: `Drop to send to ${Chats.chat ? Chats.chat.name : ""}`
            font.family: Style.family
            font.pixelSize: Style.title
            font.weight: Font.DemiBold
            color: Theme.accent
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: Chats.attachments.length > 0
        color: Theme.alpha(Theme.bg, 0.75)

        TapHandler {
            onTapped: {}
        }

        Rectangle {
            id: prompt

            readonly property string path: Chats.attachments.length ? Chats.attachments[0] : ""
            readonly property bool image: Chats.isImage(prompt.path)
            readonly property var choices: prompt.image ? [
                {
                    key: "s",
                    as: "sticker",
                    label: "Sticker"
                },
                {
                    key: "f",
                    as: "photo",
                    label: "Photo"
                },
                {
                    key: "d",
                    as: "document",
                    label: "File"
                }
            ] : [
                {
                    key: "↵",
                    as: "auto",
                    label: "Send"
                }
            ]

            anchors.centerIn: parent
            width: Math.min(parent.width - 60, 440)
            height: card.implicitHeight + 36
            radius: Style.r(12)
            color: Theme.bgAlt
            border.color: Theme.edge
            border.width: 1

            Keys.onPressed: event => {
                event.accepted = true;
                if (event.key === Qt.Key_Escape) {
                    Chats.attachments = Chats.attachments.slice(1);
                    return;
                }
                const enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
                const hit = prompt.choices.find(c => enter ? c.key === "↵" : c.key === event.text);
                if (hit)
                    Chats.sendFile(prompt.path, hit.as);
            }

            ColumnLayout {
                id: card
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 18
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    text: Chats.attachments.length > 1 ? `Send to ${Chats.chat ? Chats.chat.name : ""} - ${Chats.attachments.length} files` : `Send to ${Chats.chat ? Chats.chat.name : ""}`
                    elide: Text.ElideRight
                    font.family: Style.family
                    font.pixelSize: Style.row
                    font.weight: Font.DemiBold
                    color: Style.text
                }

                AnimatedImage {
                    visible: prompt.image && status === Image.Ready
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Math.min(card.width, 260)
                    Layout.preferredHeight: implicitWidth > 0 ? Math.min(220, Layout.preferredWidth * implicitHeight / implicitWidth) : 0
                    source: prompt.image ? `file://${prompt.path}` : ""
                    fillMode: Image.PreserveAspectFit
                    playing: visible
                }

                RowLayout {
                    visible: !prompt.image
                    Layout.fillWidth: true
                    spacing: 8

                    Icon {
                        text: "file-text"
                        size: 22
                        color: Theme.kind
                    }

                    Text {
                        Layout.fillWidth: true
                        text: prompt.path.split("/").pop()
                        elide: Text.ElideMiddle
                        font.family: Style.family
                        font.pixelSize: Style.body
                        color: Style.text
                    }
                }

                Text {
                    visible: !!Chats.reply
                    Layout.fillWidth: true
                    text: Chats.reply ? `Replying to ${Chats.reply.who}` : ""
                    elide: Text.ElideRight
                    font.family: Style.family
                    font.pixelSize: Style.small
                    color: Theme.accent
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Repeater {
                        model: prompt.choices

                        delegate: Rectangle {
                            id: choice

                            required property var modelData

                            Layout.fillWidth: true
                            implicitHeight: 34
                            radius: Style.r(8)
                            color: choiceHover.hovered ? Theme.accent : Style.picked

                            HoverHandler {
                                id: choiceHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: Chats.sendFile(prompt.path, choice.modelData.as)
                            }

                            Text {
                                anchors.centerIn: parent
                                text: `${choice.modelData.label} - ${choice.modelData.key}`
                                font.family: Style.family
                                font.pixelSize: Style.body
                                font.weight: Font.Medium
                                color: choiceHover.hovered ? Style.onAccent : Style.text
                            }
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: "Esc to skip"
                    horizontalAlignment: Text.AlignRight
                    font.family: Style.family
                    font.pixelSize: Style.tiny
                    color: Style.faint
                }
            }
        }
    }
}
