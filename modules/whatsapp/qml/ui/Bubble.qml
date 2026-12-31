import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import "root:/singletons"
import "root:/components"
import "root:/store"

Item {
    id: root

    required property int index
    required property string key
    required property bool me
    required property string who
    required property real ts
    required property string kind
    required property string text
    required property string file
    required property string name
    required property real size
    required property string status
    required property bool edited
    required property bool deleted
    required property string quoteWho
    required property string quoteText
    required property string thumb
    required property real w
    required property real h
    required property real secs
    required property string wave
    required property string avatar
    required property string reacts

    readonly property Item box: bubble
    readonly property bool group: !!Chats.chat && Chats.chat.group
    readonly property var prev: root.index > 0 ? Chats.thread.get(root.index - 1) : null
    readonly property bool newDay: !root.prev || new Date(root.prev.ts).toDateString() !== new Date(root.ts).toDateString()
    readonly property bool head: root.newDay || root.prev.me !== root.me || root.prev.who !== root.who || root.ts - root.prev.ts > 5 * 60000 || Chats.divider === root.key
    readonly property string author: root.me ? "You" : (root.who || (Chats.chat ? Chats.chat.name : ""))
    readonly property string face: root.me ? Chats.meAvatar : root.group ? root.avatar : (Chats.chat ? Chats.chat.avatar ?? "" : "")
    readonly property color nameTint: root.me ? Theme.accent : Style.tint(root.author)
    readonly property real gutter: 62
    readonly property real cap: Math.max(200, root.width - root.gutter - 120)
    readonly property var reactions: {
        try {
            return JSON.parse(root.reacts || "[]");
        } catch (e) {
            return [];
        }
    }
    readonly property bool visual: (root.kind === "image" || root.kind === "sticker") && !root.deleted
    readonly property bool voice: root.kind === "audio" && !root.deleted
    readonly property bool attached: (root.kind === "video" || root.kind === "document") && !root.deleted
    readonly property bool loading: !root.file && !!Chats.loading[root.key]
    readonly property bool media: !root.deleted && ["image", "sticker", "video", "audio", "document"].includes(root.kind)
    readonly property bool found: Chats.hitKey === root.key

    width: ListView.view.width
    height: column.implicitHeight
    z: rowHover.hovered ? 2 : 0

    HoverHandler {
        id: rowHover
    }

    function can(action: string): bool {
        switch (action) {
        case "save":
            return root.media;
        case "edit":
            return root.me && !root.deleted && root.kind === "text" && root.status !== "pending" && root.status !== "failed" && Date.now() - root.ts < 20 * 60000;
        case "remove":
            return root.me && !root.deleted && root.status !== "pending";
        case "copy":
            return !root.deleted && !!root.text;
        }
        return !root.deleted;
    }

    function reply(): void {
        Chats.quote({
            key: root.key,
            me: root.me,
            who: root.who,
            kind: root.kind,
            text: root.text,
            name: root.name,
            deleted: root.deleted
        });
    }

    function react(): void {
        if (root.can("react"))
            Chats.choose(root);
    }

    function edit(): void {
        if (root.can("edit"))
            Chats.edit({
                key: root.key,
                me: root.me,
                kind: root.kind,
                text: root.text,
                ts: root.ts,
                deleted: root.deleted
            });
    }

    function remove(): void {
        if (root.can("remove"))
            Chats.doomed = {
                key: root.key,
                text: Chats.label(root.kind, root.text, root.name)
            };
    }

    function copy(): void {
        if (root.can("copy"))
            Chats.copy(root.text);
    }

    function save(): void {
        if (root.media)
            Chats.save(root.key);
    }

    function open(): void {
        if (root.visual && !root.file)
            Chats.load(root.key);
        else
            root.view();
    }

    function view(): void {
        Chats.openMedia({
            key: root.key,
            file: root.file
        });
    }

    function plain(s: string): string {
        return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    function render(s: string): string {
        const q = Chats.find.trim();
        const pattern = q ? new RegExp(root.plain(q).replace(/[.*+?^${}()|[\]\\]/g, "\\$&"), "gi") : null;
        return s.split(/(https?:\/\/[^\s]+)/g).map((part, i) => {
            const safe = root.plain(part);
            if (i % 2)
                return `<a href="${safe}" style="color:${Theme.accent}">${safe}</a>`;
            return pattern ? safe.replace(pattern, m => `<span style="background-color:${Theme.accent};color:${Style.onAccent}">${m}</span>`) : safe;
        }).join("").replace(/\n/g, "<br>");
    }

    Column {
        id: column
        width: parent.width
        topPadding: root.head ? 10 : 1
        bottomPadding: 1
        spacing: 6

        Loader {
            active: root.newDay
            visible: active
            width: parent.width
            height: active ? 30 : 0

            sourceComponent: Item {

            Item {
                anchors.centerIn: parent
                width: dayLabel.implicitWidth + 16
                height: 20

                Text {
                    id: dayLabel
                    anchors.centerIn: parent
                    text: Chats.stampDay(root.ts)
                    font.family: Style.family
                    font.pixelSize: Style.tiny
                    font.weight: Font.Medium
                    color: Theme.kind
                }
            }
        }
        }

        Loader {
            active: Chats.divider === root.key
            visible: active
            width: parent.width
            height: active ? 26 : 0

            sourceComponent: Item {

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: 18
                width: parent.width - 36
                height: 1
                color: Theme.accent
            }

            Rectangle {
                anchors.centerIn: parent
                width: unreadLabel.implicitWidth + 18
                height: 22
                radius: Style.r(11)
                color: Theme.accent

                Text {
                    id: unreadLabel
                    anchors.centerIn: parent
                    text: Chats.unreadAt === 1 ? "1 unread message" : `${Chats.unreadAt} unread messages`
                    font.family: Style.family
                    font.pixelSize: Style.tiny
                    font.weight: Font.DemiBold
                    color: Style.onAccent
                }
            }
        }
        }

        Item {
            id: line
            width: parent.width
            height: bubble.height + (chips.visible ? chips.height + 4 : 0)

            Rectangle {
                anchors.fill: parent
                anchors.leftMargin: Style.inset
                anchors.rightMargin: Style.inset
                anchors.topMargin: -2
                anchors.bottomMargin: -2
                radius: Style.r(9)
                color: root.found ? Theme.alpha(Theme.accent, 0.12) : rowHover.hovered ? Theme.alpha(Theme.bgAlt, 0.6) : Style.clear
            }

            Loader {
                active: root.head
                x: 18
                y: 3

                sourceComponent: Avatar {
                    size: 32
                    name: root.author
                    source: root.face
                }
            }

            Text {
                visible: !root.head && rowHover.hovered
                x: 18
                width: 32
                y: 4
                text: Qt.formatDateTime(new Date(root.ts), "HH:mm")
                horizontalAlignment: Text.AlignHCenter
                font.family: Style.monoFamily
                font.pixelSize: Style.tiny
                color: Theme.time
            }

            Rectangle {
                id: bubble
                x: root.gutter - 10
                width: parent.width - root.gutter - 8
                height: content.implicitHeight + 4
                color: Style.clear

                ColumnLayout {
                    id: content
                    x: 10
                    y: 2
                    width: bubble.width - 20
                    spacing: 4

                    RowLayout {
                        visible: root.head
                        spacing: 8
                        Layout.bottomMargin: (root.kind === "text" || root.deleted) && !root.quoteText ? -content.spacing : 0

                        Text {
                            Layout.maximumWidth: root.cap - 120
                            text: root.author
                            elide: Text.ElideRight
                            font.family: Style.family
                            font.pixelSize: Style.row
                            font.weight: Font.DemiBold
                            color: root.nameTint
                        }

                        Text {
                            text: Qt.formatDateTime(new Date(root.ts), "HH:mm")
                            font.family: Style.family
                            font.pixelSize: Style.tiny
                            color: Theme.time
                        }

                        Icon {
                            visible: root.me
                            Layout.topMargin: 4
                            text: Chats.tick(root.status)
                            size: 13
                            color: root.status === "read" ? Theme.named : root.status === "failed" ? Theme.error : Style.muted
                        }
                    }

                    Loader {
                        active: !!root.quoteText
                        visible: active
                        Layout.preferredWidth: item ? item.implicitWidth : 0
                        Layout.maximumWidth: root.cap - 20
                        Layout.preferredHeight: item ? item.implicitHeight : 0

                        sourceComponent: Rectangle {
                        implicitWidth: Math.max(quoteWhoProbe.implicitWidth, quoteProbe.implicitWidth) + 24
                        implicitHeight: quote.implicitHeight + 14
                        radius: Style.r(9)
                        color: Style.surface

                        Text {
                            id: quoteWhoProbe
                            visible: false
                            text: quoteWho.text
                            font: quoteWho.font
                        }

                        Text {
                            id: quoteProbe
                            visible: false
                            text: quoteBody.text
                            font: quoteBody.font
                        }

                        Column {
                            id: quote
                            x: 12
                            y: 7
                            width: parent.width - 24
                            spacing: 1

                            Text {
                                id: quoteWho
                                width: parent.width
                                text: root.quoteWho
                                elide: Text.ElideRight
                                font.family: Style.family
                                font.pixelSize: Style.tiny
                                font.weight: Font.DemiBold
                                color: Style.tint(root.quoteWho)
                            }

                            Text {
                                id: quoteBody
                                width: parent.width
                                text: root.quoteText
                                maximumLineCount: 2
                                wrapMode: Text.Wrap
                                elide: Text.ElideRight
                                font.family: Style.family
                                font.pixelSize: Style.small
                                color: Style.dim
                            }
                        }
                    }
                    }

                    Loader {
                        active: root.visual
                        visible: root.visual
                        Layout.preferredWidth: item ? item.implicitWidth : 0
                        Layout.preferredHeight: item ? item.implicitHeight : 0

                        sourceComponent: Item {
                        id: media
                        readonly property real limit: root.kind === "sticker" ? 160 : Math.min(320, root.cap - 20)
                        readonly property Image shown: root.kind === "sticker" ? motion : picture
                        readonly property bool ready: shown.status === Image.Ready && shown.implicitWidth > 0
                        readonly property real ratio: ready ? shown.implicitHeight / shown.implicitWidth : root.w > 0 && root.h > 0 ? root.h / root.w : 0.66
                        implicitWidth: Math.min(ready ? Math.min(limit, shown.implicitWidth) : root.w > 0 ? Math.min(limit, root.w) : limit, 420 / ratio)
                        implicitHeight: Math.min(implicitWidth * ratio, 420)

                        Item {
                            id: frame
                            anchors.fill: parent
                            layer.enabled: root.kind !== "sticker"
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: photoShape
                                maskThresholdMin: 0.5
                                maskSpreadAtMin: 1
                            }

                            Image {
                                id: picture
                                anchors.fill: parent
                                visible: root.kind !== "sticker"
                                source: root.visual && root.kind !== "sticker" && root.file ? `file://${root.file}` : ""
                                sourceSize.width: 640
                                asynchronous: true
                                fillMode: Image.PreserveAspectFit
                            }

                            Rectangle {
                                anchors.fill: parent
                                visible: !media.ready
                                color: Theme.alpha(Theme.bgDim, 0.6)
                                clip: true

                                Image {
                                    anchors.fill: parent
                                    visible: !!root.thumb
                                    source: root.thumb
                                    fillMode: Image.PreserveAspectCrop
                                    smooth: true
                                }

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 64
                                    height: 52
                                    color: Theme.alpha(Theme.bg, 0.7)
                                }

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Icon {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: root.loading || root.file ? "hourglass" : "download"
                                        size: 22
                                        color: Style.muted
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: root.loading || root.file ? "Loading" : root.size > 0 ? Chats.bytes(root.size) : "View"
                                        font.family: Style.family
                                        font.pixelSize: Style.tiny
                                        color: Theme.number
                                    }
                                }
                            }
                        }

                        Rectangle {
                            id: photoShape
                            width: parent.width
                            height: parent.height
                            radius: Style.r(12)
                            visible: false
                            layer.enabled: true
                        }

                        AnimatedImage {
                            id: motion
                            anchors.fill: parent
                            visible: root.kind === "sticker"
                            source: root.kind === "sticker" && !root.deleted && root.file ? `file://${root.file}` : ""
                            fillMode: Image.PreserveAspectFit
                            playing: visible
                        }

                        HoverHandler {
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: root.open()
                        }
                    }
                    }

                    Loader {
                        active: root.voice
                        visible: root.voice
                        Layout.preferredWidth: Math.min(root.cap - 20, 300)
                        Layout.maximumWidth: Math.min(root.cap - 20, 300)

                        sourceComponent: Voice {
                            key: root.key
                            file: root.file
                            secs: root.secs
                            wave: root.wave
                        }
                    }

                    Loader {
                        active: root.attached
                        visible: root.attached
                        Layout.preferredWidth: item ? item.implicitWidth : 0
                        Layout.preferredHeight: 44

                        sourceComponent: Rectangle {
                        implicitWidth: Math.min(root.cap - 20, Math.max(fileName.implicitWidth, 120) + 72)
                        implicitHeight: 44
                        radius: Style.r(9)
                        color: fileHover.hovered ? Theme.bgAlt : Theme.alpha(Theme.bgDim, 0.6)

                        HoverHandler {
                            id: fileHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: root.open()
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 8

                            Icon {
                                text: Chats.glyph(root.kind)
                                size: 20
                                color: Theme.kind
                            }

                            Column {
                                Layout.fillWidth: true

                                Text {
                                    id: fileName
                                    width: parent.width
                                    text: root.name || Chats.label(root.kind, "", "")
                                    elide: Text.ElideMiddle
                                    font.family: Style.family
                                    font.pixelSize: Style.body
                                    color: Style.text
                                }

                                Text {
                                    text: [root.secs > 0 ? Style.duration(root.secs) : "", root.size > 0 ? Chats.bytes(root.size) : ""].filter(s => s).join("  ")
                                    font.family: Style.family
                                    font.pixelSize: Style.tiny
                                    color: Theme.number
                                }
                            }

                            Icon {
                                text: root.loading ? "hourglass" : root.file ? "external-link" : "download"
                                size: 16
                                color: Style.dim
                            }
                        }
                    }
                    }

                    Row {
                        visible: !root.attached && !root.visual && !root.voice && Chats.glyph(root.kind) !== "" && !root.deleted
                        spacing: 6

                        Icon {
                            text: Chats.glyph(root.kind)
                            size: 15
                            color: Style.dim
                        }

                        Text {
                            text: Chats.label(root.kind, "", "")
                            font.family: Style.family
                            font.pixelSize: Style.small
                            color: Style.dim
                        }
                    }

                    TextEdit {
                        id: body
                        visible: !!root.text || root.deleted
                        Layout.fillWidth: true
                        Layout.maximumWidth: root.cap - 20
                        text: root.deleted ? "This message was deleted" : root.render(root.text)
                        textFormat: TextEdit.RichText
                        wrapMode: TextEdit.Wrap
                        readOnly: true
                        selectByMouse: true
                        font.family: Style.family
                        font.pixelSize: Style.row
                        font.italic: root.deleted
                        color: root.deleted ? Style.muted : Style.text
                        selectionColor: Theme.accent
                        selectedTextColor: Style.onAccent
                        onLinkActivated: link => Qt.openUrlExternally(link)

                        HoverHandler {
                            cursorShape: body.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor
                        }
                    }

                    Row {
                        visible: !root.head && (root.edited || (root.me && (root.status === "pending" || root.status === "failed")))
                        spacing: 4

                        Text {
                            text: root.edited ? "edited" : ""
                            font.family: Style.family
                            font.pixelSize: Style.tiny
                            color: Style.muted
                        }

                        Icon {
                            visible: root.me
                            text: Chats.tick(root.status)
                            size: 13
                            color: root.status === "read" ? Theme.named : root.status === "failed" ? Theme.error : Style.muted
                        }
                    }

                    Text {
                        visible: root.head && root.edited
                        text: "edited"
                        font.family: Style.family
                        font.pixelSize: Style.tiny
                        color: Style.muted
                    }
                }
            }

            Loader {
                id: chips
                active: root.reactions.length > 0
                visible: active
                x: root.gutter
                y: bubble.height + 4

                sourceComponent: Row {
                spacing: 4

                Repeater {
                    model: root.reactions

                    delegate: Rectangle {
                        id: chip

                        required property var modelData

                        width: chipLabel.implicitWidth + 12
                        height: 22
                        radius: Style.r(9)
                        color: chip.modelData.me ? Theme.alpha(Theme.accent, 0.22) : chipHover.hovered ? Theme.bgAlt : Theme.bgAlt

                        HoverHandler {
                            id: chipHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: Chats.react(root.key, chip.modelData.e)
                        }

                        Text {
                            id: chipLabel
                            anchors.centerIn: parent
                            text: chipHover.hovered ? `${chip.modelData.e} ${chip.modelData.who}` : chip.modelData.n > 1 ? `${chip.modelData.e} ${chip.modelData.n}` : chip.modelData.e
                            font.family: Style.family
                            font.pixelSize: Style.small
                            color: Style.text
                        }
                    }
                }
            }
            }

            Loader {
                active: rowHover.hovered && !root.deleted
                x: parent.width - width - 14

                sourceComponent: Rectangle {
                    width: tools.implicitWidth + 6
                    height: tools.implicitHeight + 6
                    radius: Style.r(12)
                    color: Theme.bgAlt
                    border.width: 1
                    border.color: Theme.edge

                    Row {
                        id: tools
                        x: 3
                        y: 3
                        spacing: 2

                        IconButton {
                            hoverFill: Style.surfaceActive
                            glyph: "smile-plus"
                            onActivated: root.react()
                        }

                        IconButton {
                            hoverFill: Style.surfaceActive
                            glyph: "reply"
                            onActivated: root.reply()
                        }

                        IconButton {
                            hoverFill: Style.surfaceActive
                            visible: root.can("copy")
                            glyph: "copy"
                            onActivated: root.copy()
                        }

                        IconButton {
                            hoverFill: Style.surfaceActive
                            visible: root.can("edit")
                            glyph: "pencil"
                            onActivated: root.edit()
                        }

                        IconButton {
                            hoverFill: Style.surfaceActive
                            visible: root.can("remove")
                            glyph: "trash-2"
                            onActivated: root.remove()
                        }

                        IconButton {
                            hoverFill: Style.surfaceActive
                            visible: root.media
                            glyph: "download"
                            onActivated: root.save()
                        }
                    }
                }
            }
        }
    }
}
